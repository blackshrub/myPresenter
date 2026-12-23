import { button, expect, scenario, test } from "./site";

// The CI job exports both versions from one commit, changing only the shared
// radius. An already open editor must not reload when a new Web build appears.
if (process.env.MYPLAN_TEST_UPDATES === "1") {
  test("Shared theme on Web updates and rolls back at one origin", async ({ page, origin, change }) => {
    const submit = button(page, scenario.label);
    const phone = page.getByTestId("phone");
    for (const [i, expected] of [8, scenario.buttonRadius, 8, scenario.buttonRadius].entries()) {
      await change({ baseline: i % 2 === 0 });
      if (i) {
        await expect(phone).toHaveValue("81");
        await expect(submit).toHaveCSS(
          "border-top-left-radius",
          i % 2 ? "8px" : `${scenario.buttonRadius}px`,
        );
      }
      await page.goto(origin);
      await expect(submit).toHaveCSS("border-top-left-radius", `${expected}px`);
      await page.evaluate(() => navigator.serviceWorker.ready.then(() => true));
      await submit.screenshot({ path: `artifacts/web-button-${i}.png` });
      await phone.fill("81");
    }
  });
}
