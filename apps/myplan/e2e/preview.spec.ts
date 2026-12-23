import { button, expect, open, scenario, test } from "./site";

test("Service preview preserves the editor selection across resize and never writes during Live", async ({
  page,
  origin,
  change,
}) => {
  const note = "Siapkan video kesaksian setelah poin kelima.";
  const initial = await change({ patch: { operatorNote: note } });
  await open(page, origin);
  await button(page, "Details for Firman").click();
  await button(page, "More actions").press("Enter");
  await button(page, "Preview service").press("Enter");
  const preview = page.getByRole("dialog", { name: "Preview service" });
  const heading = (name: string) => preview.getByRole("heading", { name, exact: true });
  await expect(heading("Selamat datang")).toBeVisible();
  await expect(preview.getByText("Waiting for material")).toHaveCount(0);
  await expect(button(page, "Previous card")).toBeDisabled();
  await page.keyboard.press("ArrowRight");
  await expect(heading("Pujian")).toBeVisible();
  await page.keyboard.press("ArrowLeft");
  await expect(heading("Selamat datang")).toBeVisible();
  await button(page, "Next card").press("Enter");
  await page.setViewportSize({ width: 390, height: 844 });
  await expect(heading("Pujian")).toBeVisible();
  await expect(preview.getByText("Waiting for material")).toBeVisible();
  await expect(page.getByRole("dialog")).toHaveCount(1);
  await button(page, "Jump to card, 2 / 6").click();
  await button(page, "09:07, Pembukaan, Doa bersama").click();
  await expect(preview.getByText("Next segment", { exact: true })).toBeVisible();
  await change({ live: scenario.document });
  await expect(button(page, "Add segment")).toHaveCount(0);
  await button(page, "Play overview").click();
  await expect(heading("Pembacaan Alkitab")).toBeVisible();
  await button(page, "Next card").click();
  await expect(button(page, "Play overview")).toBeVisible();
  await expect(preview.getByText(note)).toBeVisible();
  await page.setViewportSize({ width: 320, height: 640 });
  await page.evaluate(() => {
    document.documentElement.style.fontSize = "21px";
  });
  await expect(button(page, "Next card")).toBeInViewport({ ratio: 1 });
  await button(page, "Next card").click();
  await expect(preview.getByText("End of service")).toBeVisible();
  await expect(button(page, "Next card")).toBeDisabled();
  await button(page, "Play overview").click();
  await expect(heading("Selamat datang")).toBeVisible();
  await page.evaluate(() => {
    Object.defineProperty(document, "visibilityState", { configurable: true, value: "hidden" });
    document.dispatchEvent(new Event("visibilitychange", { bubbles: true }));
  });
  await expect(button(page, "Play overview")).toBeVisible();
  await page.evaluate(() => {
    Reflect.deleteProperty(document, "visibilityState");
    document.dispatchEvent(new Event("visibilitychange", { bubbles: true }));
  });
  await expect(heading("Selamat datang")).toBeVisible();
  await change({ live: "" });
  await expect(button(page, "Add segment")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(preview).toHaveCount(0);
  await expect(page.getByTestId("card-title")).toHaveValue(scenario.card);
  expect(await change()).toEqual(initial);
});

test("Choose a missing song from the service preview and keep its inspector across layouts", async ({
  page,
  origin,
  change,
}) => {
  await page.setViewportSize({ width: 820, height: 1060 });
  await open(page, origin);
  await button(page, "Details for Firman").click();
  await button(page, "More actions").click();
  await button(page, "Preview service").click();
  await button(page, "Next card").click();
  await page.setViewportSize({ width: 390, height: 844 });
  await button(page, "Choose a song").press("Enter");
  await expect(page.getByRole("dialog")).toHaveCount(1);
  await expect(button(page, "Add lyrics")).toBeVisible();
  await button(page, "Choose from booth library").click();
  await button(page, "Nyanyian harapan").click();
  await expect(button(page, "Open lyrics")).toBeVisible();
  await expect.poll(async () => (await change()).writes).toBe(1);
  for (const width of [820, 1366]) {
    await page.setViewportSize({ width, height: 910 });
    await expect(page.getByRole("dialog")).toHaveCount(0);
    await expect(button(page, "Open lyrics")).toBeInViewport();
    await expect(page.getByTestId("chosen-card")).toHaveAccessibleName("Details for Pujian");
  }
  expect((await change()).writes).toBe(1);
});

test("Keyboard song order and playback follow the same sections", async ({ page, origin }) => {
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Choose from booth library").click();
  await button(page, "Nyanyian harapan").click();
  await expect(page.getByTestId("save-status")).toHaveText("Rundown saved");
  await button(page, "Song order").press("Enter");
  const sheet = page.getByRole("dialog");
  await button(page, "1. Verse").press("Alt+ArrowDown");
  await expect(button(page, "2. Verse")).toBeFocused();
  await expect(sheet.getByTestId("save-status")).toHaveText("Rundown saved");
  await page.keyboard.press("Escape");
  await expect(sheet).toHaveCount(0);
  await button(page, "Preview").press("Enter");
  await expect(sheet).toHaveAccessibleName("Lyrics in the library");
  await expect(sheet.getByTestId("lyric-tabs")).toBeVisible();
  await expect(sheet.getByTestId("lyric-frame")).toBeVisible();
  await expect(sheet.getByTestId("slide-section")).toHaveText("Chorus");
  await expect(sheet.getByText("Bersama kembali", { exact: true })).toBeVisible();
  await page.keyboard.press("ArrowRight");
  await expect(sheet.getByTestId("lyric-frame")).toHaveText("Harapan baru");
  await button(page, "Edit this slide").click();
  await expect(sheet.getByRole("textbox", { name: "Verse · 1" })).toBeFocused();
  await sheet.getByRole("button", { name: "Preview", exact: true }).click();
  await expect(sheet.getByTestId("lyric-frame")).toHaveText("Harapan baru");
  await page.keyboard.press("Escape");
  await expect(sheet).toHaveCount(0);
  await button(page, "Song order").press("Enter");
  await expect(button(page, "2. Verse")).toBeVisible();
  await expect(button(page, "Undo")).toHaveCount(0);
  await button(page, "2. Verse").press("Alt+ArrowUp");
  await expect(button(page, "1. Verse")).toBeVisible();
});
