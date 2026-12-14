import { test, expect, type APIRequestContext } from "@playwright/test";
import { execSync } from "node:child_process";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { createHash } from "node:crypto";

// The Keycloak discovery lab, run as the guide describes: steps 3 to 6 in a browser, against a lab started with
// `docker compose up -d --wait`. Synthetic data only.

const LAB = join(__dirname, "..");
const CONSOLE = "http://localhost:8080";
const MAILPIT = "http://localhost:8025";
const KEYCLOAK = "http://localhost:8088";
const EMAIL = `tester+${Date.now()}@lab.example`;
const PASSWORD = "Lab-only-Console-Passw0rd!";

type Person = { username: string; privileged: boolean; console_reason?: string };
type Expected = {
  dataset: {
    people: Person[];
    service_accounts: { client_id: string; privileged: boolean; console_reason?: string }[];
    master_realm: { people: Person[] };
    totals_with_master: { identities: number };
  };
};
const expected: Expected = JSON.parse(readFileSync(join(LAB, "samples", "expected-results.json"), "utf-8"));

function compose(args: string): void {
  execSync(`docker compose ${args}`, { cwd: LAB, stdio: "inherit" });
}

async function poll<T>(what: string, fn: () => Promise<T | undefined>, timeoutMs = 300_000): Promise<T> {
  const end = Date.now() + timeoutMs;
  for (;;) {
    const v = await fn().catch(() => undefined);
    if (v !== undefined) return v;
    if (Date.now() > end) throw new Error(`timed out waiting for ${what}`);
    await new Promise((r) => setTimeout(r, 3_000));
  }
}

async function registrationLink(request: APIRequestContext): Promise<string> {
  return poll("the registration e-mail", async () => {
    const list = await (await request.get(`${MAILPIT}/api/v1/search?query=${encodeURIComponent(`to:"${EMAIL}"`)}`)).json();
    const id = list.messages?.[0]?.ID;
    if (!id) return undefined;
    const message = await (await request.get(`${MAILPIT}/api/v1/message/${id}`)).json();
    return String(message.Text ?? "").match(/http:\/\/localhost:8080\/register\/[A-Za-z0-9_-]+/)?.[0];
  });
}

// what the run found, for the run's summary (written by the steps, read once at the end)
const facts: Record<string, unknown> = {};

test("the Keycloak discovery lab, from registration to the privileged identities", async ({ page, request }, testInfo) => {
  await test.step("step 3: create the Humifortis organisation", async () => {
    await page.goto("/register");
    await page.locator("#email").fill(EMAIL);
    await page.locator("#organisation").fill("Lab Corp");
    await page.locator("#password").fill(PASSWORD);
    await page.getByRole("button", { name: "Create account" }).click();
    await expect(page.getByText("Check your inbox")).toBeVisible();

    await page.goto(await registrationLink(request));
    await page.getByTestId("register-confirm-submit").click();
    await expect(page).not.toHaveURL(/\/register/);
  });

  let key = "";
  await test.step("step 4: create the connector key and restart Keycloak with it", async () => {
    await page.goto("/getting-started");
    await page.getByTestId("source-make-key").click();
    const settings = await page.getByTestId("source-env-text").innerText();
    key = settings.match(/HUMIFORTIS_API_KEY=([^\s\\"]+)/)?.[1] ?? "";
    expect(key, "the console shows the key once").not.toBe("");

    const envPath = join(LAB, ".env");
    writeFileSync(envPath, readFileSync(envPath, "utf-8").replace(/^HUMIFORTIS_API_KEY=.*$/m, `HUMIFORTIS_API_KEY=${key}`));
    compose("up -d --wait keycloak");
    await poll("the connector's health", async () => ((await request.get(`${KEYCLOAK}/realms/lab-corp/humifortis/health`)).ok() ? true : undefined));
    // the guide: in Getting started, the connector's step turns done by itself within a minute
    const auth = { Authorization: `Bearer ${await page.evaluate(() => localStorage.getItem("token"))}` };
    await poll("the connector's step done", async () => {
      const setup = await (await request.get(`${CONSOLE}/api/v1/setup`, { headers: auth })).json();
      return setup.steps?.find((st: { id: string; state: string }) => st.id === "connector_installed")?.state === "done" ? true : undefined;
    }, 180_000);
    await page.reload();
    await expect(page.getByText("Install the Keycloak connector")).toBeVisible();
  });

  await test.step("step 5: send the realm's inventory now", async () => {
    const out = execSync("sh scripts/export-now.sh", { cwd: LAB, encoding: "utf-8" });
    expect(out).toContain("HTTP 202");
  });

  await test.step("step 6: every identity of the realm is discovered, privileged as expected", async () => {
    const token = await page.evaluate(() => localStorage.getItem("token"));
    const auth = { Authorization: `Bearer ${token}` };
    type Identity = { name: string; entity_type: string; privileged: boolean | null; declared_privileged: boolean | null; privileged_via: string[] | null };
    // a service account may be listed under a prefixed name; the master realm's administrator is matched exactly
    // ("admin" would also end "dave.admin")
    const wanted = [
      ...expected.dataset.people.map((p) => ({ name: p.username, privileged: p.privileged, reason: p.console_reason, exact: false })),
      ...expected.dataset.service_accounts.map((s) => ({ name: s.client_id, privileged: s.privileged, reason: s.console_reason, exact: false })),
      ...expected.dataset.master_realm.people.map((p) => ({ name: p.username, privileged: p.privileged, reason: p.console_reason, exact: true })),
    ];
    const found = await poll("the identities in the inventory", async () => {
      await request.post(`${CONSOLE}/api/v1/inventory/refresh`, { headers: auth });
      const body = await (await request.get(`${CONSOLE}/api/v1/inventory/identities?limit=100`, { headers: auth })).json();
      const list: Identity[] = body.identities ?? [];
      const match = wanted.map((w) => ({ w, id: list.find((i) => i.name === w.name || (!w.exact && i.name.endsWith(w.name))) }));
      return match.every((m) => m.id) ? { match, total: body.total as number } : undefined;
    });
    expect(found.total, "every identity of both realms, and nothing else").toBe(expected.dataset.totals_with_master.identities);
    facts.identities = found.total;
    facts.privileged = found.match.filter((m) => Boolean(m.id!.declared_privileged ?? m.id!.privileged)).map((m) => m.w.name);
    for (const { w, id } of found.match) {
      expect(Boolean(id!.declared_privileged ?? id!.privileged), `${w.name} privileged`).toBe(w.privileged);
      // the reason the guide shows for it, as the console shows it
      if (w.reason) expect(id!.privileged_via ?? [], `${w.name}: why privileged`).toContain(w.reason);
    }

    await page.goto("/kyi/privileged");
    for (const w of wanted.filter((x) => x.privileged)) {
      await expect(page.getByText(w.name, { exact: false }).first()).toBeVisible();
    }
    await testInfo.attach("privileged-identities.png", { body: await page.screenshot({ fullPage: true }), contentType: "image/png" });
  });

  await test.step("the Know Your Identities report, as a PDF", async () => {
    const token = await page.evaluate(() => localStorage.getItem("token"));
    const res = await request.get(`${CONSOLE}/api/v1/inventory/report/export?format=pdf`, { headers: { Authorization: `Bearer ${token}` } });
    expect(res.status(), "the report is exported").toBe(200);
    const pdf = await res.body();
    expect(pdf.subarray(0, 5).toString("latin1"), "a PDF document").toBe("%PDF-");
    // Humifortis names the report and keeps its fingerprint in its audit trail: the file is the one it issued
    const sha256 = createHash("sha256").update(pdf).digest("hex");
    expect(sha256, "the fingerprint Humifortis gave for the report").toBe(res.headers()["x-report-sha256"]);
    const results = join(__dirname, "results");
    mkdirSync(results, { recursive: true });
    writeFileSync(join(results, "kyi-report.pdf"), pdf);
    Object.assign(facts, { report_id: res.headers()["x-report-id"], sha256, bytes: pdf.length, generated_at: new Date().toISOString() });
    writeFileSync(join(results, "summary.json"), JSON.stringify(facts, null, 2) + "\n");
    await testInfo.attach("kyi-report.pdf", { body: pdf, contentType: "application/pdf" });
  });
});
