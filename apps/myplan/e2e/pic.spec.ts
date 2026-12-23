import { execFileSync } from "node:child_process";
import { mkdirSync, writeFileSync } from "node:fs";
import { api, button, expect, scenario, test } from "./site";

test.use({ core: process.env.MYPLAN_BOOTH_BIN || "" });

test("PIC journey from SMS to saved card, print and two distinct booth receipts", async ({
  page,
  origin,
  core,
}) => {
  test.setTimeout(120_000);
  if (core)
    execFileSync(process.env.PYTHON || "python3", ["tests/seed-core.py", "--port", new URL(origin).port]);
  const folder = `artifacts/${core ? "booth" : "web"}`;
  mkdirSync(`${folder}/screenshots`, { recursive: true });
  const capture = async (name: string) => {
    await page.evaluate(async () => {
      const motions = document.getAnimations().filter((a) => a.effect?.getTiming().iterations === 1);
      await Promise.allSettled(motions.map((a) => a.finished));
      await document.fonts.ready;
    });
    await page.screenshot({ path: `${folder}/screenshots/${name}.png` });
  };
  const press = (name: string) => button(page, name).press("Enter");
  const close = async () => {
    await page.keyboard.press("Escape");
    await expect(page.getByRole("dialog")).toHaveCount(0);
  };
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto(origin);
  await expect(page).toHaveTitle("myPlan: Worship & Service");
  const phone = page.getByTestId("phone");
  const submit = button(page, scenario.label);
  await expect(submit).toHaveCSS("border-top-left-radius", `${scenario.buttonRadius}px`);
  await expect(page.getByText("+62", { exact: true })).toBeVisible();
  await phone.fill("1");
  await submit.click();
  await expect(page.getByText(scenario.invalidPhone)).toBeVisible();
  await capture("validation");
  await phone.fill(scenario.phone.slice(1));
  await press("SMS");
  await expect(button(page, "SMS")).toHaveAttribute("aria-pressed", "true");
  await expect(button(page, "WhatsApp")).toHaveAttribute("aria-pressed", "false");
  const sent = page.waitForRequest((r) => r.url().endsWith("/otp/send"));
  await submit.click();
  expect((await sent).postDataJSON()).toEqual({ phone: scenario.phone.replace(/^0/, "+62"), channel: "sms" });
  await expect(page.getByText(/via SMS/)).toBeVisible();
  await capture("sms-code");
  await page.getByTestId("otp").fill(scenario.otp);
  await page.getByTestId("submit-login").click();
  await page.getByText(scenario.name, { exact: true }).first().click();
  await expect(button(page, `Details for ${scenario.card}`)).toBeVisible();
  await expect(page.getByTestId("readiness")).toContainText("Readiness");
  await capture("timeline");
  await press(`Details for ${scenario.card}`);
  const title = page.getByTestId("card-title");
  await title.fill(scenario.newTitle);
  await expect(button(page, `Details for ${scenario.newTitle}`)).toBeVisible();
  await expect(page.getByTestId("save-status").first()).toHaveText("Saved");
  await capture("card-saved");
  await close();
  await page.getByTestId("readiness").click();
  await expect(page.getByRole("dialog", { name: "Readiness" })).toBeVisible();
  await capture("readiness");
  await close();
  await press("More actions");
  await press("Preview service");
  await press("Next card");
  await expect(button(page, "Previous card")).toBeEnabled();
  await capture("service-preview");
  await close();
  await press("More actions");
  await press("Print and export");
  await press("Summary");
  await capture("print-preview");
  const rejectPrint = () =>
    page.evaluate(() => {
      const print = window.print;
      window.print = () => {
        window.print = print;
        throw new Error("Dialog unavailable");
      };
    });
  await rejectPrint();
  await press("Print");
  await expect(page.getByText("Could not start printing. Try again.")).toBeVisible();
  await expect(button(page, "Print")).toBeFocused();
  await press("Export");
  await expect(button(page, "Export CSV")).toBeVisible();
  await expect(button(page, "Export PDF")).toBeVisible();
  await capture("export-options");
  // A rejected print dialog must leave the sheet usable. The second attempt
  // uses the browser print flow and restores the original page title.
  const beforePrint = await page.title();
  await rejectPrint();
  await press("Export PDF");
  await expect(page.getByText("Could not prepare the file. Try again.")).toBeVisible();
  await expect(page).toHaveTitle(beforePrint);
  await expect(button(page, "Export PDF")).toBeEnabled();
  await expect(button(page, "Export PDF")).toBeFocused();
  await capture("export-retry");
  await press("Export PDF");
  await expect(button(page, "Export")).toBeEnabled();
  await expect(page).toHaveTitle(beforePrint);
  await press("Export");
  await page.evaluate(() => {
    const click = HTMLAnchorElement.prototype.click;
    HTMLAnchorElement.prototype.click = () => {
      HTMLAnchorElement.prototype.click = click;
      throw new Error("Download unavailable");
    };
  });
  await press("Export CSV");
  await expect(page.getByText("Could not prepare the file. Try again.")).toBeVisible();
  await expect(button(page, "Export CSV")).toBeFocused();
  const download = page.waitForEvent("download");
  await press("Export CSV");
  const csv = await download;
  expect(csv.suggestedFilename()).toBe(`${scenario.name}.csv`);
  const summary = (await (await csv.createReadStream()).toArray()).join("");
  expect(summary).toContain(scenario.newTitle);
  expect(summary).not.toMatch(/Operator note|Attachments|Reading text|Speaker name/);
  await expect(button(page, "Export")).toBeFocused();
  await close();
  await press(`Details for ${scenario.newTitle}`);
  await press("Files");
  const chooser = page.waitForEvent("filechooser");
  await button(page, "Upload files").click();
  await (await chooser).setFiles(`tests/${scenario.file}`);
  const receipts = page.getByText(scenario.receipt, { exact: true });
  await expect(receipts).toBeVisible();
  await capture("booth-receipt");
  const source = button(page, scenario.sourcesLabel);
  for (const mark of ["drive", "canva"]) await expect(source.getByTestId(`format-${mark}`)).toBeVisible();
  await capture("drive-available");
  const inspector = page.locator("dialog[open]").first();
  await source.click();
  await expect(inspector).toHaveCSS("opacity", "0");
  await page.keyboard.press("Escape");
  await expect(inspector).toHaveCSS("opacity", "1");
  await expect(source).toBeFocused();
  await source.press("Enter");
  const input = page.getByTestId("import-url");
  const help = button(page, "Sharing settings");
  await expect(help).toHaveAttribute("aria-expanded", "false");
  await help.press("Enter");
  await expect(help).toHaveAttribute("aria-expanded", "true");
  await help.press("Enter");
  await input.fill(scenario.canvaEditLink);
  await press("Verify and prepare slides");
  await expect(page.getByText(/Collaboration links/)).toBeVisible();
  await capture("canva-invalid");
  await button(page, "Clear link").press("Enter");
  await expect(input).toHaveValue("");
  await expect(input).toBeFocused();
  await expect(page.getByText(/Collaboration links/)).toHaveCount(0);
  await input.fill(scenario.driveLink);
  await expect(page.getByText(scenario.driveFile, { exact: true })).toBeVisible();
  await expect(page.getByTestId("use-source")).toBeEnabled();
  await capture("drive-checked");
  await page.getByTestId("use-source").click();
  await expect(receipts).toHaveCount(2);
  await capture("drive-received");
  await close();
  const files = button(page, `Files for ${scenario.newTitle}`);
  await files.focus();
  await page.setViewportSize({ width: 320, height: 690 });
  await page.evaluate(() => {
    document.documentElement.style.fontSize = "23px";
  });
  await expect(page.getByTestId(`drag-${scenario.item}`)).toBeInViewport({ ratio: 1 });
  await expect(files).toBeInViewport({ ratio: 1 });
  await expect(files).toHaveAccessibleDescription(/Booth received/);
  await files.press("Enter");
  await expect(button(page, "Files · 2")).toHaveAttribute("aria-pressed", "true");
  await expect(receipts).toHaveCount(2);
  await capture("files-return");
  await close();
  await expect(files).toBeFocused();
  await expect(page.getByTestId(`drag-${scenario.item}`)).toBeInViewport({ ratio: 1 });
  expect(
    await files.evaluate((n) => {
      for (let el: Element | null = n; el; el = el.parentElement) if (el.scrollLeft) return true;
      return false;
    }),
  ).toBe(false);
  const snapshot = await (await page.request.get(origin + api)).json();
  expect(snapshot.confirmed).toBe(true);
  expect(snapshot.attachments).toHaveLength(2);
  for (const name of [scenario.file, scenario.driveFile])
    expect(snapshot.attachments).toContainEqual(
      expect.objectContaining({ name, item: scenario.item, arrived: expect.any(Number) }),
    );
  await page.reload();
  await page.getByTestId(`files-${scenario.item}`).click();
  await expect(receipts).toHaveCount(2);
  await press("Details");
  await expect(page.getByTestId("card-title")).toHaveValue(scenario.newTitle);
  await page.setViewportSize({ width: 390, height: 844 });
  await page.evaluate(() => {
    document.documentElement.style.fontSize = "";
  });
  await press("Files · 2");
  // The first file went on the empty card by itself. The second one stays beside it.
  await expect(page.getByText("Select a file for this card", { exact: true })).toHaveCount(0);
  await expect(page.getByText("In use on this card")).toHaveCount(1, { timeout: 45000 });
  await expect(button(page, "Files · 2")).toHaveAttribute("aria-pressed", "true");
  await capture("presentation-selected");
  if (core) {
    await press("Details");
    const image = page.waitForResponse(
      (r) => r.url().endsWith("/preview-slide") && !!r.request().postDataJSON().card,
    );
    await press("Preview");
    const response = await image;
    expect(response.status()).toBe(200);
    expect(response.headers()["content-type"]).toContain("image/png");
    expect(response.request().postDataJSON().card).toEqual({
      documentId: scenario.document,
      itemId: scenario.item,
      revision: expect.stringMatching(/^\d+$/),
    });
    await expect(button(page, "Enlarge preview")).toBeVisible();
    await capture("card-output");
    await page.keyboard.press("Escape");
  }
  writeFileSync(
    `${folder}/journey.json`,
    await (await page.request.get(`${origin}/fixture/evidence`)).body(),
  );
});
