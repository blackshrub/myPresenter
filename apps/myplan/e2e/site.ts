import { spawn } from "node:child_process";
import { once } from "node:events";
import { setTimeout as delay } from "node:timers/promises";
import { test as base, expect, type Page } from "@playwright/test";
import scenario from "../tests/service.json";

export { expect, scenario };

type State = { document: typeof scenario.rundown; writes: number };
type Fixture = {
  origin: string;
  change: (data?: Record<string, unknown>) => Promise<State>;
  extra: number;
  pair: boolean;
  sources: boolean;
  core: string;
};
export const test = base.extend<Fixture>({
  extra: [0, { option: true }],
  sources: [true, { option: true }],
  pair: [false, { option: true }],
  core: ["", { option: true }],
  origin: async ({ page, extra, pair, core, sources }, use) => {
    const args = ["-u", "tests/server.py", "--port", "0", "--extra", String(extra)];
    args.push("--check-contract");
    if (sources) args.push("--sources");
    if (pair) args.push("--pair");
    if (core) args.push("--core", core);
    const server = spawn(process.env.PYTHON || "python3", args, { stdio: ["ignore", "pipe", "pipe"] });
    const done = once(server, "exit");
    let log = "";
    server.stderr.on("data", (s) => {
      log = (log + String(s)).slice(-2500);
    });
    server.stdout.on("data", (s) => {
      if (String(s).includes("Contract failure:")) faults.push(String(s).trim());
      log = (log + String(s)).slice(-2500);
    });
    const faults: string[] = [];
    let origin = "";
    page.on("pageerror", (error) => faults.push(error.message));
    page.on("console", (msg) => {
      if (/violates.*content security policy|Refused to (execute|apply)/i.test(msg.text()))
        faults.push(msg.text().slice(0, 200));
    });
    try {
      await expect
        .poll(
          async () => {
            if (server.exitCode !== null) throw Error(log);
            const port = /Loopback (\d+)/.exec(log)?.[1];
            if (!port) return 0;
            origin = `http://127.0.0.1:${port}`;
            try {
              return (await fetch(origin)).status;
            } catch {
              return 0;
            }
          },
          { timeout: 10000 },
        )
        .toBe(200);
      await use(origin);
      expect(faults).toEqual([]);
    } finally {
      // A final save or SSE invalidation may still be in an intercepted GET.
      await page.unrouteAll({ behavior: "wait" });
      if (server.exitCode === null) {
        server.kill("SIGINT");
        await Promise.race([done, delay(4500)]);
        if (server.exitCode === null) server.kill("SIGTERM");
      }
    }
    if (log.includes("Traceback (most recent call last)")) throw Error(log);
  },
  change: async ({ request, origin, core }, use) => {
    await use(async (data = {}) => {
      if (core) throw Error("A real booth has no fixture controller.");
      const result = await request.post(`${origin}/fixture`, { data });
      expect(result.ok()).toBe(true);
      return result.json();
    });
  },
});
export const button = (p: Page, name: string) => p.getByRole("button", { name, exact: true });
export async function signin(page: Page, origin: string, phone = scenario.phone) {
  await page.goto(origin);
  await page.getByTestId("phone").fill(phone);
  await page.getByTestId("submit-login").click();
  await page.getByTestId("otp").fill(scenario.otp);
  await page.getByTestId("submit-login").click();
}
export async function open(page: Page, origin: string) {
  await signin(page, origin);
  await page.getByText(scenario.name, { exact: true }).first().click();
  await expect(button(page, `Details for ${scenario.card}`)).toBeVisible();
}
export const api = `/plan/api/booths/${scenario.accessId}/plans`;
