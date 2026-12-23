import { api, button, expect, open, test } from "./site";

test("When the PC is off, find a song by lyric, set its order, print and deliver once", async ({
  page,
  origin,
  change,
}) => {
  test.setTimeout(60000);
  page.setDefaultTimeout(12000);
  await open(page, origin);
  await change({ online: false, waitForSongs: true });
  const plans = async () => (await page.request.get(origin + api)).json();
  await expect.poll(async () => (await plans()).presentations[0].savedSlides).toBe(true);
  await page.reload();
  await button(page, "Details for Pujian").click();
  await button(page, "Choose from booth library").click();
  const input = page.getByRole("textbox", { name: "Search titles and saved lyrics" });
  await input.fill("bersama");
  const song = button(page, "Nyanyian harapan");
  await expect(song.getByText("Bersama kembali", { exact: true }).filter({ visible: true })).toBeVisible();
  await expect(song).toHaveAccessibleDescription("Bersama kembali");
  await button(page, "Preview Nyanyian harapan").click();
  await expect(page.getByText("Harapan baru", { exact: true })).toBeVisible();
  await button(page, "Use this song").click();
  await expect.poll(async () => (await plans()).pending.length).toBe(1);
  await button(page, "Song order").click();
  await button(page, "1. Verse").press("Alt+ArrowDown");
  await expect(button(page, "2. Verse")).toBeFocused();
  await expect
    .poll(async () => JSON.stringify((await plans()).pending[0].draft))
    .toContain('"groupOrder":["c","v"]');
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("lyric-tabs")).toHaveCount(0);
  await button(page, "Preview").click();
  await expect(page.getByTestId("lyric-frame")).toHaveText("Bersama kembali");
  await page.keyboard.press("Escape");
  await button(page, "More actions").click();
  await button(page, "Print and export").click();
  await button(page, "Detailed").click();
  await page.getByText("Include song lyrics", { exact: true }).click();
  await expect(page.getByRole("checkbox", { name: "Include song lyrics" })).toBeChecked();
  const printed = page.getByTestId("print-preview");
  await expect(printed).toContainText(/Bersama kembali.*Harapan baru/s);
  await page.keyboard.press("Escape");
  expect((await change()).writes).toBe(0);
  await change({ online: true });
  await expect.poll(async () => (await plans()).pending.length, { timeout: 15000 }).toBe(0);
  const state = await change();
  expect(state.writes).toBe(1);
  expect(JSON.stringify(state.document)).toContain('"groupOrder":["c","v"]');
});

test("Keep the lyric editor on the linked song across a queued card receipt", async ({
  page,
  origin,
  change,
}) => {
  await open(page, origin);
  await change({ online: false, waitForSongs: true });
  await page.reload();
  const plans = async () => (await page.request.get(origin + api)).json();
  await button(page, "Details for Pujian").click();
  await button(page, "Choose from booth library").click();
  let release!: () => void;
  const hold = new Promise<void>((done) => {
    release = done;
  });
  await page.route("**/plans", async (route) => {
    if (route.request().method() === "POST") await hold;
    await route.continue();
  });
  let deliver!: () => void;
  const loading = new Promise<void>((done) => {
    deliver = done;
  });
  try {
    await button(page, "Nyanyian harapan").click();
    await page.route(
      "**/songs/*",
      async (route) => {
        await loading;
        await route.continue();
      },
      { times: 1 },
    );
    await button(page, "Open lyrics").click();
    const sheet = page.getByRole("dialog", { name: "Lyrics in the library" });
    await expect(sheet.getByText("Opening lyrics…")).toBeVisible();
    const original = await sheet.elementHandle();
    deliver();
    const words = page.getByRole("textbox", { name: "Verse · 1" });
    await expect(words).toBeVisible();
    expect(await original?.evaluate((dialog) => dialog.isConnected)).toBe(true);
    await expect(page.getByTestId("song-title")).toBeFocused();
    await words.fill("Lirik dari myPlan");
    await button(page, "Add translation").click();
    await expect(page.getByRole("dialog", { name: "Translation language" })).toBeVisible();
    await page.keyboard.press("Escape");
    await expect(button(page, "Add translation")).toBeFocused();
    await expect(sheet).toHaveCSS("opacity", "1");
    await expect(words).toHaveValue("Lirik dari myPlan");
    release();
    await expect.poll(async () => (await plans()).pending.length).toBe(1);
    await expect(words).toHaveValue("Lirik dari myPlan");
    await button(page, "Save lyrics").click();
    const review = page.getByRole("dialog", { name: "Update library lyrics?" });
    await expect(review.getByRole("cell").last()).toContainText("Lirik dari myPlan");
    await review.getByRole("button", { name: "Cancel" }).click();
    await expect(words).toHaveValue("Lirik dari myPlan");
    await button(page, "Save lyrics").click();
    await review.getByRole("button", { name: "Update library" }).click();
    await expect(page.getByRole("dialog")).toHaveCount(0);
    await expect.poll(async () => (await plans()).presentations[0].queued).toBe(true);
    await page.reload();
    await button(page, "Details for Pujian").click();
    await button(page, "Open lyrics").click();
    await expect(words).toHaveValue("Lirik dari myPlan");
    await page.keyboard.press("Escape");
    expect((await change()).writes).toBe(0);
    await change({ online: true });
    await expect.poll(async () => (await plans()).pending.length, { timeout: 15000 }).toBe(0);
    await button(page, "Open lyrics").click();
    await expect(words).toHaveValue("Lirik dari myPlan");
  } finally {
    deliver();
    release();
  }
});

test("Make a service from a template and keep editing it while the booth is off", async ({
  page,
  origin,
  change,
}) => {
  test.setTimeout(60000);
  await open(page, origin);
  const plans = async () => (await page.request.get(origin + api)).json();
  await change({ online: false, waitForSongs: true });
  await page.reload();
  await page.getByRole("tab", { name: "Templates" }).click();
  await button(page, "Minggu pagi, Template").click();
  await button(page, "More actions").click();
  await button(page, "Use template").click();
  await page.getByRole("textbox", { name: "Rundown name" }).fill("Ibadah keluarga");
  await page.locator("input[type=date]").fill("2032-07-11");
  const copying = page.waitForRequest((req) => req.method() === "POST" && req.url() === origin + api);
  await button(page, "Create").click();
  const id = (await copying).postDataJSON().edit.id;
  await expect(page).toHaveURL(`${origin}/rundowns?doc=${id}`);
  await button(page, "Details for Firman").click();
  await page.getByTestId("card-title").fill("Renungan anak");
  const draft = async () => JSON.stringify((await plans()).pending[0]?.draft);
  await expect.poll(draft).toContain("Renungan anak");
  await page.reload();
  await expect(button(page, "Details for Renungan anak")).toBeVisible();
  await button(page, "Details for Pujian").click();
  await button(page, "Choose from booth library").click();
  await button(page, "Nyanyian harapan").click();
  await expect.poll(draft).toContain('"presentationId":"song"');
  expect((await change()).writes).toBe(0);
  await change({ online: true });
  await expect.poll(async () => (await plans()).pending.length, { timeout: 15000 }).toBe(0);
  const data = await plans();
  const copy = data.rundowns.find((doc: { id: string }) => doc.id === id);
  expect(copy.name).toBe("Ibadah keluarga");
  expect(copy.segments[1].items[1].placeholder).toBe("Renungan anak");
  expect(JSON.stringify(copy)).toContain('"presentationId":"song"');
  expect(data.templates[0].segments[1].items[1].placeholder).toBe("Firman");
  expect((await change()).writes).toBe(1);
});
