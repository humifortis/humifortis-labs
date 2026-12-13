import { test, expect, type APIRequestContext } from "@playwright/test";
import { execSync } from "node:child_process";
import { readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";

// The Keycloak discovery lab, run as the guide describes: steps 3 to 6 in a browser, against a lab started with
// `docker compose up -d --wait`. Synthetic data only.

const LAB = join(__dirname, "..");
const CONSOLE = "http://localhost:8080";
const MAILPIT = "http://localhost:8025";
const KEYCLOAK = "http://localhost:8088";
const EMAIL = `tester+${Date.now()}@lab.example`;
const PASSWORD = "Lab-only-Console-Passw0rd!";

type Expected = { dataset: { people: { username: string; privileged: boolean }[]; service_accounts: { client_id: string; privileged: boolean }[] } };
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

test("the Keycloak discovery lab, from registration to the privileged identities", async ({ page, request }) => {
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
  });

  await test.step("step 5: send the realm's inventory now", async () => {
    const out = execSync("sh scripts/export-now.sh", { cwd: LAB, encoding: "utf-8" });
    expect(out).toContain("HTTP 202");
  });

  await test.step("step 6: every identity of the realm is discovered, privileged as expected", async () => {
    const token = await page.evaluate(() => localStorage.getItem("token"));
    const auth = { Authorization: `Bearer ${token}` };
    type Identity = { name: string; entity_type: string; privileged: boolean | null; declared_privileged: boolean | null };
    const wanted = [
      ...expected.dataset.people.map((p) => ({ name: p.username, privileged: p.privileged })),
      ...expected.dataset.service_accounts.map((s) => ({ name: s.client_id, privileged: s.privileged })),
    ];
    const found = await poll("the identities in the inventory", async () => {
      await request.post(`${CONSOLE}/api/v1/inventory/refresh`, { headers: auth });
      const body = await (await request.get(`${CONSOLE}/api/v1/inventory/identities?limit=200`, { headers: auth })).json();
      const list: Identity[] = body.identities ?? [];
      const match = wanted.map((w) => ({ w, id: list.find((i) => i.name === w.name || i.name.endsWith(w.name)) }));
      return match.every((m) => m.id) ? match : undefined;
    });
    for (const { w, id } of found) {
      expect(Boolean(id!.declared_privileged ?? id!.privileged), `${w.name} privileged`).toBe(w.privileged);
    }

    await page.goto("/kyi/privileged");
    for (const w of wanted.filter((x) => x.privileged)) {
      await expect(page.getByText(w.name, { exact: false }).first()).toBeVisible();
    }
  });
});
