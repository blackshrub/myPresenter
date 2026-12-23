import { mkdir, readFile } from "node:fs/promises";
import { chromium } from "@playwright/test";

const example = JSON.parse(await readFile(new URL("../tests/service.json", import.meta.url)));
await mkdir("output/playwright", { recursive: true });
const port = process.env.MYPLAN_QA_PORT ?? 18745;
const site = `http://127.0.0.1:${port}/`;
const browser = await chromium.launch({ executablePath: process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE_PATH });
try {
  for (let run = 0; run < 3; run++) {
    const page = await browser.newPage({ viewport: { width: 1366, height: 768 }, locale: "en-GB" });
    page.setDefaultTimeout(10000);
    const cdp = await page.context().newCDPSession(page);
    await cdp.send("Performance.enable");
    page.on("pageerror", (e) => console.error(e.message));
    try {
      await page.goto(site);
      const field = page.getByRole("textbox", { name: "Phone number" });
      await field.waitFor();
      const openMs = await page.evaluate(() => Math.round(performance.now()));
      await field.fill(example.phone);
      await page.getByRole("button", { name: example.label }).click();
      await page.getByLabel("Verification code", { exact: true }).fill(example.otp);
      await page.getByRole("button", { name: "Sign in", exact: true }).click();
      const row = page.getByRole("button", { name: new RegExp(example.name) }).first();
      await row.waitFor();
      const click = () =>
        document.addEventListener("click", () => performance.mark("clicked"), { capture: true, once: true });
      const elapsed = () => page.evaluate(() => Math.round(performance.measure("ready", "clicked").duration));
      await page.evaluate(click);
      await row.click();
      const card = page.getByRole("button", { name: `Details for ${example.card}`, exact: true });
      await card.waitFor();
      const editorMs = await elapsed();
      await page.evaluate(click);
      await card.click();
      await page.getByLabel("Card title", { exact: true }).first().waitFor();
      const detailsMs = await elapsed();
      await cdp.send("HeapProfiler.collectGarbage");
      const { metrics } = await cdp.send("Performance.getMetrics");
      const heapMiB = metrics.find((m) => m.name === "JSHeapUsedSize").value / 2 ** 20;
      console.log({ openMs, editorMs, detailsMs, heapMiB: +heapMiB.toFixed(1) });
      if (!run) await page.screenshot({ path: "output/playwright/expo.png" });
    } catch (err) {
      console.error((await page.locator("body").textContent()).slice(0, 600));
      throw err;
    } finally {
      await page.close();
    }
  }
} finally {
  await browser.close();
}
