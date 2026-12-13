import { defineConfig } from "@playwright/test";

// One worker, one browser: the test walks the lab's steps in order against the running lab.
export default defineConfig({
  testDir: ".",
  timeout: 15 * 60_000,
  expect: { timeout: 30_000 },
  workers: 1,
  retries: 0,
  reporter: [["list"], ["html", { open: "never" }]],
  use: {
    baseURL: "http://localhost:8080",
    trace: "retain-on-failure",
    screenshot: "only-on-failure",
  },
});
