import { defineConfig } from "@playwright/test";
export default defineConfig({
  testDir: "e2e",
  testMatch: "**/*.spec.ts",
  timeout: 55000,
  expect: { timeout: 12000 },
  workers: process.env.CI ? 2 : 1,
  forbidOnly: !!process.env.CI,
  use: {
    browserName: "chromium",
    locale: "en-GB",
    viewport: { width: 1366, height: 768 },
    launchOptions: { executablePath: process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH },
    screenshot: "only-on-failure",
  },
  reporter: [["line"], ["json", { outputFile: "artifacts/browser.json" }]],
});
