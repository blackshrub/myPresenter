import type { Page } from "@playwright/test";
import { button, expect, open, test } from "./site";

const orderTab = (page: Page) =>
  page.getByTestId("lyric-tabs").getByRole("button", { name: "Song order", exact: true });

test("Check lyrics reports both reference formats and clears an earlier result on failure", async ({
  origin,
  page,
  change,
}) => {
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Choose from booth library").click();
  await button(page, "Nyanyian harapan").click();
  await expect(page.getByTestId("save-status")).toHaveText("Rundown saved");
  await button(page, "Open lyrics").click();
  const review = button(page, "Check lyrics");
  const initial = await change();
  // The local booth uses numeric protobuf values. Older responses can also use enum names.
  await review.click();
  const matched = page.getByText("Reference matched. Spelling checked.", { exact: true });
  const other = page.getByText("No matching reference. Spelling checked.", { exact: true });
  await expect(matched).toBeVisible();
  await expect(page.getByText("No changes suggested", { exact: true })).toBeVisible();
  const path = "**/lyrics";
  for (const status of [2, "LYRIC_REFERENCE_STATUS_MATCHED", "LYRIC_REFERENCE_STATUS_NO_MATCH"]) {
    await page.route(path, (r) => r.fulfill({ json: { status } }), { times: 1 });
    await review.click();
    await expect(status === "LYRIC_REFERENCE_STATUS_MATCHED" ? matched : other).toBeVisible();
  }
  const warning = "The online lyric service is unavailable. Try again.";
  await page.route(path, (r) => r.fulfill({ status: 503, body: warning }), { times: 1 });
  await review.click();
  await expect(page.getByText(warning, { exact: true })).toBeVisible();
  await expect(other).toHaveCount(0);
  await expect(review).toBeEnabled();
  await review.click();
  await expect(matched).toBeVisible();
  await expect(page.getByText(warning, { exact: true })).toHaveCount(0);
  await page.keyboard.press("Escape");
  await expect(page.getByRole("dialog")).toHaveCount(0);
  expect(await change()).toEqual(initial);
});

test("One lyric check explains the chorus and applies each suggestion to its own verse", async ({
  origin,
  page,
  change,
}) => {
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Add lyrics").click();
  const act = (label: string) => button(page, label);
  await page.route(
    "**/lyrics",
    async (route) => {
      const response = await route.fetch();
      const data = await response.json();
      data.presentation.groups[1].name = "Verse 2";
      data.presentation.selectedArrangement = "original";
      data.presentation.arrangements = [{ id: "original", groups: ["v", "c", "c", "c"] }];
      data.itemGroupOrder = ["c", "v", "c"];
      await route.fulfill({ response, json: data });
    },
    { times: 1 },
  );
  await page.getByTestId("raw-lyrics").fill("Pagii baru\n[Chorus]\nBersama kembali");
  await expect(act("Verse 2")).toBeVisible();
  await act("Lyric tools").click();
  await expect(act("Rename “Verse”")).toBeVisible();
  await expect(act("Check song parts")).toHaveCount(0);
  await expect(act("Check wording")).toHaveCount(0);
  await page.keyboard.press("Escape");
  await page.route("**/lyrics", (route) =>
    route.fulfill({
      json: {
        suggestions: [{ slideId: "v", before: "Pagii", after: "Pagi" }],
        sectionRenames: [{ groupId: "c", before: "Verse 2", after: "Chorus" }],
      },
    }),
  );
  const request = page.waitForRequest("**/lyrics");
  await act("Check lyrics").click();
  expect((await request).postDataJSON()).toMatchObject({ wording: true, songMap: true });
  await expect(page.getByText("These lyrics appear 3 times in the song. Is this the chorus?")).toBeVisible();
  await act("Keep heading").click();
  await expect(act("Verse 2")).toBeVisible();
  await act("Check lyrics").click();
  await act("Verse").click();
  await act("Mark as Chorus").click();
  await expect(act("Chorus")).toBeVisible();
  await act("Apply").click();
  await expect(page.getByRole("textbox", { name: "Verse · 1" })).toHaveValue("Pagi baru");
  await expect(page.getByRole("textbox", { name: "Chorus · 1" })).toHaveValue("Bersama kembali");
  await act("Song order").click();
  for (const name of ["1. Chorus", "2. Verse", "3. Chorus"]) await expect(act(name)).toBeVisible();
  await expect(act("4. Chorus")).toHaveCount(0);
  expect((await change()).writes).toBe(0);
});

test("Draft slides split, merge and follow the repeated song order before a bilingual save", async ({
  page,
  origin,
  change,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Add lyrics").click();
  const sheet = page.getByRole("dialog").last();
  const action = (name: string) => sheet.getByRole("button", { name, exact: true });
  await page.getByTestId("song-title").fill("Pagi baru");
  await action("Lines per slide").click();
  await action("2").click();
  const prepared = page.waitForRequest((r) => r.url().endsWith("/lyrics"));
  await page.getByTestId("raw-lyrics").fill("Pagi mulai terang\nKami berjalan\n[Chorus]\nBersama kembali");
  expect((await prepared).postDataJSON()).toMatchObject({ linesPerSlide: 2 });
  await action("Arrange slides").click();
  const slides = page.getByRole("dialog", { name: "Verse", exact: true });
  const split = slides.getByRole("button", { name: "Split here" });
  const apply = slides.getByRole("button", { name: "Apply" });
  await expect(apply).toBeDisabled();
  await split.click();
  await expect(slides.getByText("Slide 2", { exact: true })).toBeVisible();
  await slides.getByRole("button", { name: "Cancel" }).click();
  await expect(sheet.getByRole("textbox", { name: "Verse · 1" })).toHaveValue(
    "Pagi mulai terang\nKami berjalan",
  );
  await action("Arrange slides").click();
  await split.click();
  await apply.click();
  const next = action("Next slide");
  await action("Preview").click();
  const frame = page.getByTestId("lyric-frame");
  await expect(frame).toContainText("Pagi mulai terang");
  await expect(frame).not.toContainText("Kami berjalan");
  await next.press("ArrowRight");
  await expect(frame).toContainText("Kami berjalan");
  await action("Edit this slide").click();
  await expect(sheet.getByRole("textbox", { name: "Verse · 2" })).toBeFocused();
  await action("Arrange slides").click();
  await slides.getByRole("button", { name: "Merge slides" }).click();
  await apply.click();
  await expect(sheet.getByRole("textbox", { name: "Verse · 1" })).toHaveValue(
    "Pagi mulai terang\nKami berjalan",
  );
  await action("Song order").click();
  await action("2. Chorus").click();
  await action("Repeat").click();
  await action("Lyrics").click();
  await action("Add translation").click();
  const chooser = page.getByRole("dialog", { name: "Translation language" });
  await expect(chooser.getByRole("button", { name: "Indonesian" })).toHaveCount(0);
  await expect(chooser.getByRole("textbox")).toHaveCount(0);
  await chooser.getByRole("button", { name: "English" }).click();
  const original = page.getByTestId("pair-v-id-0");
  const target = page.getByTestId("pair-v-en-0");
  await expect(target).toBeFocused();
  const left = await original.boundingBox(),
    right = await target.boundingBox();
  expect(left?.y).toEqual(right?.y);
  expect(right?.x).toBeGreaterThan(left?.x ?? 0);
  await target.fill("A new day");
  await target.press("Enter");
  await page.getByTestId("pair-v-en-1").fill("We walk");
  await page.getByTestId("pair-v-en-1").press("Enter");
  await expect(page.getByTestId("pair-c-en-0")).toBeFocused();
  await page.getByTestId("pair-c-en-0").fill("Together again");
  await action("Verse").click();
  await expect(page.getByTestId("translation-progress")).toContainText("3 of 3 lines");
  await action("Arrange slides").click();
  await split.click();
  await apply.click();
  const second = sheet.getByRole("textbox", { name: "English · Verse · 2.1" });
  await expect(second).toHaveValue("We walk");
  await expect(sheet.getByRole("textbox", { name: "Indonesian · Verse · 2.1" })).toHaveValue("Kami berjalan");
  await second.focus();
  await action("Preview").click();
  await expect(frame).toContainText("(We walk)");
  await expect(frame).not.toContainText("A new day");
  await action("Edit this slide").click();
  await action("Arrange slides").click();
  await slides.getByRole("button", { name: "Merge slides" }).click();
  await apply.click();
  await expect(page.getByTestId("pair-v-en-1")).toHaveValue("We walk");
  await action("Preview").click();
  await expect(frame).toContainText("(We walk)");
  await next.click();
  await expect(page.getByTestId("slide-section")).toHaveText("Chorus");
  await next.click();
  await expect(frame).toContainText("(Together again)");
  await expect(next).toBeDisabled();
  await action("Edit this slide").click();
  await action("Preview").click();
  await expect(sheet.getByText("Slide 3 of 3")).toBeVisible();
  expect((await change()).writes).toBe(0);
  await action("Save and use song").click();
  await expect
    .poll(async () => (await change()).document.segments[0].items[1])
    .toMatchObject({ sungLanguage: "id", presentation: { groupOrder: ["v", "c", "c"] } });
  await button(page, "Open lyrics").click();
  await expect(page.getByTestId("pair-v-en-1")).toHaveValue("We walk");
  await action("Preview").click();
  await expect(sheet.getByText("Slide 1 of 3")).toBeVisible();
  await next.click();
  await expect(frame).toContainText("(Together again)");
});

test("A new translation can be filled in one pair at a time and restored before the first save", async ({
  page,
  origin,
}) => {
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Add lyrics").click();
  await page.getByTestId("song-title").fill("Baris baru");
  await page.getByTestId("raw-lyrics").fill("Doa pertama\nDoa kedua\n[Chorus]\nBersama lagi");
  await button(page, "Add translation").click();
  await page
    .getByRole("dialog", { name: "Translation language" })
    .getByRole("button", { name: "English" })
    .click();
  const first = page.getByTestId("pair-v-en-0");
  await expect(first).toBeFocused();
  await first.fill("First line");
  await first.press("Enter");
  const second = page.getByRole("textbox", { name: "English · Verse · 1.2" });
  await expect(second).toBeFocused();
  await second.fill("Second line");
  await button(page, "Go to missing line").click();
  await expect(page.getByTestId("pair-c-en-0")).toBeFocused();
  await page.getByTestId("pair-c-en-0").fill("Together");
  await expect(button(page, "Add translation")).toHaveCount(0);
  await button(page, "Lyric tools").click();
  await expect(button(page, "Copy lyrics")).toHaveCount(0);
  await expect(button(page, "Remove English translation")).toHaveCount(0);
  await button(page, "Manage translations").click();
  await expect(button(page, "Discard draft")).toHaveCount(0);
  await button(page, "Add translation").click();
  const third = page.getByRole("dialog", { name: "Translation language" });
  await expect(third.getByRole("button", { name: "Chinese" })).toBeVisible();
  await expect(third.getByRole("button", { name: "English" })).toHaveCount(0);
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("lyric-tools")).toBeFocused();
  await page.keyboard.press("Escape");
  await expect(page.getByRole("dialog")).toHaveCount(0);
  await button(page, "Continue lyric draft").click();
  await expect(page.getByTestId("pair-c-en-0")).toHaveValue("Together");
  await button(page, "Save and use song").click();
  await button(page, "Open lyrics").click();
  await expect(first).toHaveValue("First line");
  await expect(second).toHaveValue("Second line");
});

test("Initial changes stay separate from a new lyric review", async ({ page, origin }) => {
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Add lyrics").click();
  await page.route(
    "**/lyrics",
    async (route) => {
      const response = await route.fetch();
      const data = await response.json();
      await route.fulfill({
        response,
        json: { ...data, corrections: [{ slideId: "v", auto: true, before: "Pagii", after: "Pagi" }] },
      });
    },
    { times: 1 },
  );
  await page.getByTestId("raw-lyrics").fill("Pagi baru\nHari ini");
  await button(page, "Automatic corrections · 1").click();
  const table = page.getByRole("table", { name: "Lyric changes" });
  await expect(table.getByRole("columnheader")).toHaveText(["Before", "After"]);
  await expect(table.getByRole("cell")).toHaveText(["Pagii", "Pagi"]);
  await button(page, "Check lyrics").click();
  await expect(page.getByText("No changes suggested", { exact: true })).toBeVisible();
  await expect(table).toHaveCount(0);
  await button(page, "Lyric tools").click();
  await button(page, "Initial corrections").click();
  await expect(table).toBeVisible();
});

test("Song cards record a language on edit, keep a manual choice, and detect a new title", async ({
  page,
  origin,
  change,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  const song = async () => (await change()).document.segments[0].items[1];
  await expect(button(page, "Unspecified")).toHaveCount(0);
  const field = page.getByTestId("sung-language");
  await expect(field).toContainText("Indonesian");
  await field.click();
  const languages = page.getByRole("dialog", { name: "Sung language" });
  await expect(languages.getByRole("button", { name: "Indonesian", exact: true })).toHaveAttribute(
    "aria-pressed",
    "true",
  );
  await page.keyboard.press("Escape");
  await expect(field).toBeFocused();
  expect((await change()).writes).toBe(0);
  await page.getByTestId("operator-note").fill("Rehearsal");
  await expect.poll(song).toMatchObject({ sungLanguage: "id" });
  await field.click();
  await languages.getByRole("button", { name: "English", exact: true }).click();
  await expect(field).toContainText("English");
  await expect.poll(song).toMatchObject({ sungLanguage: "en" });
  await button(page, "Choose from booth library").click();
  await button(page, "Nyanyian harapan").click();
  await expect.poll(song).toMatchObject({ sungLanguage: "en", presentation: { presentationId: "song" } });
  await field.click();
  await languages.getByRole("searchbox", { name: "Search languages" }).fill("span");
  await languages.getByRole("button", { name: "Spanish", exact: true }).click();
  await expect(field).toContainText("Spanish");
  await expect.poll(song).toMatchObject({ sungLanguage: "es" });
  await page.keyboard.press("Escape");
  await button(page, "Add card to Pembukaan").click();
  await button(page, "Song").click();
  await page.getByTestId("new-card-title").fill("奇異恩典");
  await expect(page.getByTestId("new-sung-language")).toContainText("Chinese");
  await page.getByTestId("insert").click();
  await expect
    .poll(async () => (await change()).document.segments[0].items.at(-1))
    .toMatchObject({ sungLanguage: "zh" });
});

test("Detect English lyrics and keep the singing language separate from the translation target", async ({
  page,
  origin,
  change,
}) => {
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Add lyrics").click();
  await page.getByTestId("song-title").fill("Hari ini");
  await page.getByTestId("raw-lyrics").fill("Every morning we sing\nWe walk in the light");
  await button(page, "Add translation").click();
  const chooser = page.getByRole("dialog", { name: "Translation language" });
  await expect(chooser.getByRole("button", { name: "English" })).toHaveCount(0);
  await chooser.getByRole("button", { name: "Indonesian" }).click();
  await page.getByTestId("pair-v-id-0").fill("Setiap pagi");
  await page.getByTestId("pair-v-id-1").fill("Dalam terang");
  await button(page, "Save and use song").click();
  await expect
    .poll(async () => (await change()).document.segments[0].items[1])
    .toMatchObject({ sungLanguage: "en" });
});

test("A long translation survives interrupted editing, reload, offline use and a failed save", async ({
  page,
  origin,
  change,
}) => {
  test.setTimeout(100000);
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Add lyrics").click();
  const lines = Array.from({ length: 20 }, (_, i) => `Di jalan ini kami berjalan ${i + 1}`);
  const translated = lines.map((_, i) => `We walk together in the morning light, line ${i + 1}`);
  await page.getByTestId("song-title").fill("Catatan pagi");
  await page.getByTestId("raw-lyrics").fill(`${lines.join("\n")}\n[Chorus]\nTetap bersama`);
  await button(page, "Add translation").click();
  await button(page, "English").click();
  const fields = page.getByRole("textbox", { name: /English · Verse ·/ });
  await expect(fields).toHaveCount(lines.length);
  for (const [i, line] of translated.entries()) await fields.nth(i).fill(line);
  await expect(page.getByTestId("lyric-draft-local")).toBeVisible();
  const verify = async () =>
    expect(await fields.evaluateAll((rows) => rows.map((e) => (e as HTMLTextAreaElement).value))).toEqual(
      translated,
    );
  await verify();
  await button(page, "Lyric tools").click();
  await expect(button(page, "Copy lyrics")).toHaveCount(0);
  await expect(button(page, "Remove English translation")).toHaveCount(0);
  await button(page, "Manage translations").click();
  await expect(button(page, "Discard draft")).toHaveCount(0);
  await button(page, "Remove English translation").click();
  await expect(page.getByText(/deletes 20 translated lines/)).toBeVisible();
  await button(page, "Cancel").click();
  await verify();
  await page.reload();
  await button(page, "Details for Pujian").click();
  await button(page, "Continue lyric draft").click();
  await expect(fields.first()).toBeVisible();
  await verify();
  await page.context().setOffline(true);
  await page.evaluate(() => window.dispatchEvent(new Event("offline")));
  const last = "Together — even without a connection";
  await button(page, "Go to missing line").click();
  const chorus = page.getByTestId("pair-c-en-0");
  await chorus.fill(last);
  await expect(page.getByTestId("lyric-draft-local")).toBeVisible();
  await page.keyboard.press("Escape");
  await button(page, "Continue lyric draft").click();
  await expect(chorus).toHaveValue(last);
  await page.context().setOffline(false);
  await page.evaluate(() => window.dispatchEvent(new Event("online")));
  await page.route("**/songs", (r) => r.fulfill({ status: 422, body: "This draft could not be saved." }));
  await button(page, "Save and use song").click();
  await expect(page.getByText("This draft could not be saved.", { exact: true })).toBeVisible();
  await expect(chorus).toHaveValue(last);
  await page.keyboard.press("Escape");
  await button(page, "Details for Doa bersama").click();
  await button(page, "Details for Pujian").click();
  await button(page, "Continue lyric draft").click();
  await expect(chorus).toHaveValue(last);
  await button(page, "Verse").click();
  await verify();
  expect((await change()).writes).toBe(0);
});

test("Open a desktop arrangement, edit a translation, and reopen the same repeated cues", async ({
  page,
  origin,
  change,
}) => {
  await change({ desktopLyrics: true });
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Choose from booth library").click();
  await button(page, "Nyanyian harapan").click();
  await expect(page.getByTestId("save-status").first()).toHaveText("Saved");
  await button(page, "Open lyrics").click();
  const sheet = page.getByRole("dialog", { name: "Lyrics in the library" });
  const action = (name: string) => sheet.getByRole("button", { name, exact: true });
  const translation = page.getByTestId("pair-v2-en-0");
  await expect(page.getByTestId("pair-v1-id-0")).toHaveValue("Pagi baru");
  await expect(page.getByTestId("pair-v1-zh-0")).toHaveValue("新的早晨");
  await expect(translation).toHaveValue("Light comes");
  await translation.fill("Here comes the light");
  await action("Save lyrics").click();
  await button(page, "Update library").click();
  await expect(sheet).toHaveCount(0);
  await button(page, "Open lyrics").click();
  await expect(translation).toHaveValue("Here comes the light");
  await action("Song order").click();
  await expect(action("3. Verse")).toContainText("Slides 5–6");
  await action("Preview").click();
  const frame = page.getByTestId("lyric-frame");
  await expect(frame).toContainText("新的早晨(New morning)(Pagi baru)");
  for (const text of [
    "光来了(Here comes the light)(Terang datang)",
    "一起(Together)(Bersama)",
    "",
    "新的早晨(New morning)(Pagi baru)",
    "光来了(Here comes the light)(Terang datang)",
  ]) {
    await action("Next slide").click();
    await expect(frame).toHaveText(text);
  }
  await expect(action("Next slide")).toBeDisabled();
});

test("When device storage fails, closing cannot silently discard the last translation", async ({
  page,
  origin,
}) => {
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Add lyrics").click();
  await page.getByTestId("raw-lyrics").fill("Pagi ini\nKita bersama");
  await button(page, "Add translation").click();
  await button(page, "English").click();
  const first = page.getByTestId("pair-v-en-0"),
    second = page.getByTestId("pair-v-en-1");
  await first.fill("This morning");
  await expect(page.getByTestId("lyric-draft-local")).toBeVisible();
  await page.evaluate(() => {
    const put = IDBObjectStore.prototype.put;
    IDBObjectStore.prototype.put = function (value, key) {
      if (this.name === "work" && String(key).includes(":form:lyrics:"))
        throw new DOMException("Storage full", "QuotaExceededError");
      return put.call(this, value, key);
    };
    window.addEventListener(
      "restore-storage",
      () => {
        IDBObjectStore.prototype.put = put;
      },
      { once: true },
    );
  });
  await second.fill("We stand together");
  await expect(page.getByTestId("lyric-draft-failed")).toBeVisible();
  await page.keyboard.press("Escape");
  const alert = page.getByRole("dialog", { name: "Draft not saved" });
  await expect(alert).toBeVisible();
  await page.evaluate(() => {
    navigator.clipboard.writeText = async (value) => {
      document.body.dataset.copied = value;
    };
  });
  await alert.getByRole("button", { name: "Copy draft" }).click();
  const backup = await page.evaluate(() => document.body.dataset.copied);
  expect(backup).toContain("This morning");
  expect(backup).toContain("We stand together");
  expect(backup).toContain("Kita bersama");
  await alert.getByRole("button", { name: "Discard unsaved lyrics", exact: true }).click();
  await button(page, "Cancel").click();
  await expect(second).toHaveValue("We stand together");
  await page.evaluate(() => window.dispatchEvent(new Event("restore-storage")));
  await button(page, "Try again").click();
  await expect(page.getByTestId("lyric-draft-local")).toBeVisible();
  await page.keyboard.press("Escape");
  await button(page, "Continue lyric draft").click();
  await expect(first).toHaveValue("This morning");
  await expect(second).toHaveValue("We stand together");
});

test("After 72 hours a lyric draft still needs review and can be resumed", async ({ page, origin }) => {
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Add lyrics").click();
  await page.getByTestId("raw-lyrics").fill("Lagu belum selesai");
  await expect(page.getByTestId("lyric-draft-local")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(page.getByRole("dialog")).toHaveCount(0);
  await page.evaluate(
    () =>
      new Promise<void>((resolve, reject) => {
        const key = Object.keys(sessionStorage).find((k) => k.includes(":form:lyrics:"));
        if (!key) return reject(Error("Missing local draft"));
        const id = sessionStorage.getItem(key) as string;
        const req = indexedDB.open("myplan");
        req.onsuccess = () => {
          const tx = req.result.transaction("work", "readwrite");
          const store = tx.objectStore("work"),
            read = store.get(id);
          read.onsuccess = () => store.put({ ...read.result, at: Date.now() - 7 * 86400000 }, id);
          tx.oncomplete = () => {
            req.result.close();
            resolve();
          };
          tx.onabort = () => reject(tx.error);
        };
      }),
  );
  await page.reload();
  await button(page, "Details for Pujian").click();
  await button(page, "Review lyric draft").click();
  await expect(page.getByTestId("raw-lyrics")).toHaveValue("");
  await expect(page.getByText("Lagu belum selesai", { exact: true }).last()).toBeVisible();
  await button(page, "Resume draft").click();
  await expect(page.getByTestId("raw-lyrics")).toHaveValue("Lagu belum selesai");
});

test("Closing waits for the latest committed lyric, even with a slow local database", async ({
  page,
  origin,
}) => {
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Add lyrics").click();
  await page.evaluate(() => {
    const put = IDBObjectStore.prototype.put;
    IDBObjectStore.prototype.put = function (value, key) {
      if (this.name === "work" && String(key).includes(":form:lyrics:")) {
        IDBObjectStore.prototype.put = put;
        const tx = this.transaction,
          committed = tx.oncomplete;
        tx.oncomplete = (event) =>
          window.addEventListener("release-commit", () => committed?.call(tx, event), { once: true });
      }
      return put.call(this, value, key);
    };
  });
  const words = page.getByTestId("raw-lyrics");
  await words.fill("Awal");
  await expect(page.getByTestId("lyric-draft-pending")).toBeVisible();
  await words.fill("Awal sampai baris terakhir");
  await page.keyboard.press("Escape");
  await expect(words).toBeVisible();
  await page.evaluate(() => window.dispatchEvent(new Event("release-commit")));
  await expect(page.getByRole("dialog")).toHaveCount(0);
  await button(page, "Continue lyric draft").click();
  await expect(words).toHaveValue("Awal sampai baris terakhir");
});

test("A paste above the server limit is kept intact in the local draft", async ({ page, origin }) => {
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Add lyrics").click();
  const text = `${"Kami bernyanyi\n".repeat(2150)}Akhir`;
  const field = page.getByTestId("raw-lyrics");
  await field.fill(text);
  await expect(button(page, "Process lyrics")).toBeDisabled();
  await expect(page.getByText(/Shorten it to 32,000/)).toBeVisible();
  await expect(page.getByTestId("lyric-draft-local")).toBeVisible();
  await page.keyboard.press("Escape");
  await button(page, "Continue lyric draft").click();
  await expect(field).toHaveValue(text);
});

test("Section shortcuts keep typed lines and full text edits can return to a custom order after reload", async ({
  page,
  origin,
  change,
}) => {
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Add lyrics").click();
  const field = page.getByTestId("raw-lyrics");
  await button(page, "Song part").click();
  await button(page, "Verse").click();
  await expect(field).toHaveValue("[Verse]\n");
  await field.pressSequentially("Pagi baru");
  await field.press("Enter");
  await field.pressSequentially("Kita berjalan");
  await field.press("ArrowLeft");
  await button(page, "Song part").click();
  await button(page, "Chorus").click();
  await expect(field).toHaveValue("[Verse]\nPagi baru\n[Chorus]\nKita berjalan");
  await page.getByTestId("song-title").fill("Pagi baru");
  await button(page, "Process lyrics").click();
  const act = (name: string) => page.getByRole("dialog").last().getByRole("button", { name, exact: true });
  await act("Edit song title").click();
  await page.getByTestId("title-input").fill("");
  await act("Song order").click();
  await act("Enter song title").click();
  await expect(page.getByTestId("title-input")).toBeFocused();
  await page.getByTestId("title-input").fill("Pagi baru");
  await act("Song order").click();
  await act("1. Verse").click();
  await act("Insert here").click();
  const picker = page.getByRole("dialog", { name: "Choose a song part" });
  await expect(picker.getByLabel("Position 2 · Between Verse and Chorus")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(act("Insert here")).toBeFocused();
  await act("Insert here").click();
  await act("Chorus").click();
  await expect(act("3. Chorus")).toBeVisible();
  await expect(act("2. Chorus")).toBeFocused();
  await act("Insert here").click();
  await expect(picker.getByLabel("Position 3 · Between Chorus and Chorus")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(act("Insert here")).toBeFocused();
  await act("Lyrics").click();
  await act("Lyric tools").click();
  await act("Rebuild slides from text").click();
  await expect(field).toBeVisible();
  const text = await field.inputValue();
  expect(text.match(/Kita berjalan/g)).toHaveLength(1);
  await field.fill(`${text}\nPenutup`);
  await expect(page.getByTestId("lyric-draft-local")).toBeVisible();
  await page.reload();
  await button(page, "Details for Pujian").click();
  await button(page, "Continue lyric draft").click();
  await act("Return to slides").click();
  await act("Cancel").click();
  await expect(field).toHaveValue(`${text}\nPenutup`);
  await act("Return to slides").click();
  await act("Discard").click();
  await act("Song order").click();
  await expect(act("3. Chorus")).toBeVisible();
  expect((await change()).writes).toBe(0);
});

test("Drag past a repeated verse in an open order, reverse it, then cancel a move", async ({
  page,
  origin,
  change,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Add lyrics").click();
  await page.getByTestId("song-title").fill("Pagi baru");
  await page.getByTestId("raw-lyrics").fill("Pagi mulai terang\n[Chorus]\nBersama kembali");
  const sheet = page.getByRole("dialog").last();
  const action = (name: string) => sheet.getByRole("button", { name, exact: true });
  await action("Song order").click();
  await action("1. Verse").click();
  await action("Repeat").click();
  await action("1. Verse").click();
  const chorus = sheet.getByTestId("drag-2");
  const verse = sheet.getByTestId("drag-1");
  const box = async (handle: typeof chorus) => {
    const bounds = await handle.boundingBox();
    if (!bounds) throw Error("Missing song section");
    return bounds;
  };
  const start = async (pageNumber: number) => {
    const a = await box(chorus);
    const b = await box(verse);
    await page.mouse.move(a.x + 20, a.y + 20);
    await page.mouse.down();
    await page.mouse.move(b.x + 20, b.y + 20, { steps: 12 });
    const row = page.getByTestId("reorder-row").filter({ has: page.getByTestId("drag-2") });
    await expect(row).toContainText(`Slide ${pageNumber}`);
    await expect.poll(async () => Math.abs((await box(verse)).y - a.y)).toBeLessThan(2);
    const insert = await box(action("Insert here"));
    expect((await box(verse)).y).toBeGreaterThanOrEqual(insert.y + insert.height);
  };
  const drop = async (position: number) => {
    await page.mouse.up();
    await expect(action(`${position}. Chorus`)).toBeVisible();
    // The projected position changes before the lifted row has settled.
    await expect.poll(async () => (await box(chorus)).width).toBe(44);
  };
  await expect(chorus).toBeInViewport();
  await start(2);
  await drop(2);
  await start(3);
  await drop(3);
  await start(2);
  await page.keyboard.press("Escape");
  await page.mouse.up();
  await expect(action("3. Chorus")).toContainText("Slide 3");
  await expect(action("1. Verse")).toHaveAttribute("aria-expanded", "true");
  await action("Preview").click();
  await expect(page.getByTestId("lyric-frame")).toContainText("Pagi mulai terang");
  expect((await change()).writes).toBe(0);
});

test("Discard a resumed new song only after confirmation, including translations and order", async ({
  page,
  origin,
  change,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Add lyrics").click();
  await page.getByTestId("song-title").fill("Draf lagu pagi");
  await page.getByTestId("raw-lyrics").fill("Pagi yang baru\n[Chorus]\nTerang datang");
  await button(page, "Add translation").click();
  await button(page, "English").click();
  await page.getByTestId("pair-v-en-0").fill("A new morning");
  await orderTab(page).click();
  await button(page, "1. Verse").click();
  await button(page, "Repeat").click();
  await expect(button(page, "2. Verse")).toBeVisible();
  await page.keyboard.press("Escape");
  await button(page, "Continue lyric draft").click();
  await expect(page.getByTestId("pair-v-en-0")).toHaveValue("A new morning");
  await button(page, "Preview").click();
  const discard = async () => {
    await button(page, "Lyric tools").click();
    await button(page, "Discard draft").click();
    const dialog = page.getByRole("dialog", { name: "Discard this draft?" });
    await expect(dialog).toContainText("Draf lagu pagi");
    return dialog;
  };
  await (await discard()).getByRole("button", { name: "Cancel" }).click();
  await expect(page.getByTestId("lyric-tools")).toBeFocused();
  await orderTab(page).click();
  await expect(button(page, "2. Verse")).toBeVisible();
  const prompt = await discard();
  const remove = prompt.getByRole("button", { name: "Discard draft" });
  await page.evaluate(() => {
    const del = IDBObjectStore.prototype.delete;
    IDBObjectStore.prototype.delete = function (key) {
      const request = del.call(this, key);
      if (this.name === "work" && String(key).includes(":form:lyrics:")) {
        IDBObjectStore.prototype.delete = del;
        this.transaction.abort();
      }
      return request;
    };
  });
  await remove.click();
  await expect(prompt).toContainText("Could not discard this draft. Try again.");
  await remove.click();
  await expect(button(page, "Add lyrics")).toBeVisible();
  await page.reload();
  // On a phone the selected card opens again after a refresh.
  await button(page, "Add lyrics").click();
  await expect(page.getByTestId("raw-lyrics")).toHaveValue("");
  await expect(button(page, "Discard earlier draft")).toHaveCount(0);
  expect((await change()).writes).toBe(0);
});

test("Discard only local library edits and keep the linked song, words and order", async ({
  page,
  origin,
  change,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Choose from booth library").click();
  await button(page, "Nyanyian harapan").click();
  await expect(page.getByTestId("save-status").first()).toHaveText("Saved");
  const before = await change();
  await button(page, "Open lyrics").click();
  const verse = page.getByRole("textbox", { name: "Verse · 1" });
  await verse.fill("Unsaved words");
  await orderTab(page).click();
  await button(page, "1. Verse").click();
  await button(page, "Repeat").click();
  await button(page, "Lyric tools").click();
  await expect(button(page, "Discard draft")).toHaveCount(0);
  await button(page, "Discard changes").click();
  const dialog = page.getByRole("dialog", { name: "Discard changes to this song?" });
  await expect(dialog).toContainText("Nyanyian harapan");
  await dialog.getByRole("button", { name: "Discard changes" }).click();
  await button(page, "Open lyrics").click();
  await expect(verse).toHaveValue("Harapan baru");
  await orderTab(page).click();
  await expect(button(page, "2. Chorus")).toBeVisible();
  expect(await change()).toEqual(before);
});

test("Discarding one card's lyric draft keeps the other card's words and order for the same song", async ({
  page,
  origin,
  change,
}) => {
  const card = (id: string, planningTitle: string) => ({
    id,
    planningTitle,
    libraryCategory: "Song",
    presentation: { presentationId: "song", name: "Nyanyian harapan" },
  });
  await change({
    section: {
      items: [
        ...(await change()).document.segments[1].items,
        card("one", "Lagu pembuka"),
        card("two", "Lagu penutup"),
      ],
    },
  });
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  const click = (name: string) => button(page, name).click();
  const verse = page.getByRole("textbox", { name: "Verse · 1" });
  await click("Details for Lagu pembuka");
  await click("Open lyrics");
  await verse.fill("Draf pembuka");
  await orderTab(page).click();
  await click("1. Verse");
  await click("Repeat");
  await expect(button(page, "2. Verse")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(button(page, "Continue lyric draft")).toBeVisible();
  await page.keyboard.press("Escape");
  await click("Details for Lagu penutup");
  await click("Open lyrics");
  await expect(verse).toHaveValue("Harapan baru");
  await expect(page.getByTestId("earlier-copy")).toHaveCount(0);
  await verse.fill("Draf penutup");
  await page.keyboard.press("Escape");
  await click("Continue lyric draft");
  await expect(verse).toHaveValue("Draf penutup");
  await click("Lyric tools");
  await click("Discard changes");
  await page
    .getByRole("dialog", { name: "Discard changes to this song?" })
    .getByRole("button", { name: "Discard changes" })
    .click();
  await expect(button(page, "Open lyrics")).toBeVisible();
  await page.keyboard.press("Escape");
  await click("Details for Lagu pembuka");
  await click("Continue lyric draft");
  await expect(verse).toHaveValue("Draf pembuka");
  await orderTab(page).click();
  await expect(button(page, "2. Verse")).toBeVisible();
  expect((await change()).writes).toBe(0);
});

test("An outside tap leaves the field and a pending lyric review blocks edits until canceled", async ({
  page,
  origin,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  const title = page.getByTestId("card-title");
  await title.fill("Lagu pembuka");
  const active = await title.evaluate((e) => getComputedStyle(e).borderColor);
  const bounds = () => title.evaluate((e) => [e.clientHeight, e.clientWidth, (e as HTMLElement).offsetTop]);
  const focused = await bounds();
  await page.getByText("Duration", { exact: true }).last().click();
  await expect(title).not.toBeFocused();
  await expect(page.getByRole("dialog").getByTestId("save-status")).toHaveText("Saved automatically");
  await expect(title).not.toHaveCSS("border-color", active);
  expect(await bounds()).toEqual(focused);
  await button(page, "Add lyrics").click();
  const raw = page.getByTestId("raw-lyrics");
  await raw.fill("Draf menunggu pemeriksaan");
  await expect(page.getByTestId("lyric-draft-local")).toHaveText("Draft saved on this device");
  let release = () => {};
  const gate = new Promise<void>((resolve) => {
    release = resolve;
  });
  await page.route(
    "**/lyrics",
    async (route) => {
      await gate;
      await route.abort().catch(() => {});
    },
    { times: 1 },
  );
  try {
    await button(page, "Process lyrics").click();
    await expect(page.getByTestId("lyric-review-cover")).toBeVisible();
    await expect(raw).not.toBeEditable();
    await expect(page.getByTestId("song-title")).not.toBeEditable();
    const box = await raw.boundingBox();
    if (!box) throw Error("Missing draft");
    await page.mouse.click(box.x + 18, box.y + 30);
    await page.keyboard.type("x");
    await expect(raw).not.toBeFocused();
    await button(page, "Cancel review").click();
    await expect(raw).toBeEditable();
    await expect(raw).toHaveValue("Draf menunggu pemeriksaan");
  } finally {
    release();
  }
});

test("Resume the translated line and compare a newer booth edit without losing the local translation", async ({
  page,
  origin,
  change,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Choose from booth library").click();
  await button(page, "Nyanyian harapan").click();
  await expect(page.getByTestId("save-status").first()).toHaveText("Saved");
  await button(page, "Open lyrics").click();
  const before = await change();
  await button(page, "Add translation").click();
  await button(page, "English").click();
  await page.getByTestId("pair-v-en-0").fill("Keep this translation");
  await button(page, "Chorus").click();
  const last = page.getByTestId("pair-c-en-0");
  await last.fill("Last line");
  await page.keyboard.press("Escape");
  await button(page, "Continue lyric draft").click();
  await expect(last).toBeFocused();
  await page.keyboard.press("Escape");
  await page.route("**/songs/song", async (route) => {
    const response = await route.fetch();
    const version = await response.json();
    version.revision = "2";
    version.presentation.groups[0].slides[0].elements[0].text.text = "Kata dari booth";
    version.presentation.groups[1].slides[0].elements[0].text.text = "Bait dari booth";
    await route.fulfill({ json: version });
  });
  await button(page, "Continue lyric draft").click();
  await button(page, "Compare lyrics").click();
  const apply = button(page, "Use selected lines");
  await expect(apply).toBeDisabled();
  await page.getByRole("button", { name: /^Booth .*Kata dari booth/ }).click();
  await page.getByRole("button", { name: /^My draft .*Bersama kembali/ }).click();
  await apply.click();
  await expect(last).toHaveValue("Last line");
  await expect(page.getByTestId("pair-c-id-0")).toHaveValue("Bersama kembali");
  await button(page, "Verse").click();
  await expect(page.getByTestId("pair-v-id-0")).toHaveValue("Kata dari booth");
  await expect(page.getByTestId("pair-v-en-0")).toHaveValue("Keep this translation");
  expect((await change()).writes).toBe(before.writes);
});

test("Removing a translation returns to the current verse and keeps the original across a reload", async ({
  page,
  origin,
  change,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  const click = (label: string) => button(page, label).click();
  await click("Details for Pujian");
  await click("Add lyrics");
  await page.getByTestId("raw-lyrics").fill("Pagi baru\n[Chorus]\nTetap berjalan");
  await click("Add translation");
  await click("English");
  await page.getByTestId("pair-v-en-0").fill("A new day");
  await click("Chorus");
  const target = page.getByTestId("pair-c-en-0");
  await target.fill("Keep walking");
  await click("Lyric tools");
  await click("Manage translations");
  const remove = button(page, "Remove English translation");
  await remove.click();
  await click("Cancel");
  await expect(remove).toBeFocused();
  await expect(target).toHaveValue("Keep walking");
  await remove.click();
  await click("Remove");
  await expect(page.getByTestId("selected-section")).toBeFocused();
  await expect(page.getByRole("textbox", { name: "Chorus · 1" })).toHaveValue("Tetap berjalan");
  await expect(page.getByTestId("lyric-draft-local")).toBeVisible();
  await page.reload();
  await expect(page.getByRole("dialog", { name: "Pujian" })).toBeVisible();
  await click("Continue lyric draft");
  await expect(page.getByRole("textbox", { name: "Chorus · 1" })).toHaveValue("Tetap berjalan");
  await expect(page.getByTestId("translation-progress")).toHaveCount(0);
  await click("Verse");
  await expect(page.getByRole("textbox", { name: "Verse · 1" })).toHaveValue("Pagi baru");
  expect((await change()).writes).toBe(0);
});

test("Move a library break with scissors, cancel a merge and reopen the same two cues", async ({
  page,
  origin,
  change,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  const tap = (name: string) => button(page, name).click();
  await tap("Details for Pujian");
  await tap("Choose from booth library");
  await tap("Nyanyian harapan");
  await expect(page.getByTestId("save-status").first()).toHaveText("Saved");
  const saved = await change();
  await page.route("**/songs/song", async (route) => {
    const response = await route.fetch();
    const version = await response.json();
    const verse = version.presentation.groups[0];
    verse.slides[0].elements[0].text.text = "Satu\nDua";
    verse.slides.push({ ...verse.slides[0], id: "v2", elements: [{ text: { text: "Tiga\nEmpat" } }] });
    await route.fulfill({ response, json: version });
  });
  await tap("Open lyrics");
  await tap("Arrange slides");
  const editor = page.getByRole("dialog", { name: "Verse", exact: true });
  const cut = editor.getByRole("button", { name: "Split here" });
  await expect(cut).toHaveCount(2);
  await tap("Merge slides");
  await expect(button(page, "Apply")).toBeEnabled();
  await expect(editor.getByText("Arrange slides · 1 slide")).toBeVisible();
  await expect(cut).toHaveCount(3);
  await expect(cut.nth(1)).toBeFocused();
  await cut.nth(1).press("Enter");
  await expect(cut).toHaveCount(2);
  await expect(button(page, "Apply")).toBeDisabled();
  await cut.first().click();
  await tap("Cancel");
  await expect(editor).toHaveCount(0);
  const left = page.getByRole("textbox", { name: "Verse · 1" });
  const right = page.getByRole("textbox", { name: "Verse · 2" });
  await expect(left).toHaveValue("Satu\nDua");
  await expect(right).toHaveValue("Tiga\nEmpat");
  await tap("Arrange slides");
  await tap("Merge slides");
  await cut.first().click();
  await tap("Apply");
  await expect(page.getByTestId("arrange")).toBeFocused();
  await expect(left).toHaveValue("Satu");
  await expect(right).toHaveValue("Dua\nTiga\nEmpat");
  await expect(page.getByTestId("lyric-draft-local")).toBeVisible();
  await page.keyboard.press("Escape");
  await tap("Continue lyric draft");
  await expect(left).toHaveValue("Satu");
  await expect(right).toHaveValue("Dua\nTiga\nEmpat");
  expect((await change()).writes).toEqual(saved.writes);
});

test("Add a section and the third chorus slide, keep a local draft and reopen library lyrics", async ({
  page,
  origin,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Choose from booth library").click();
  await button(page, "Nyanyian harapan").click();
  await expect(page.getByTestId("save-status").first()).toHaveText("Saved");
  await button(page, "Open lyrics").click();
  const act = (label: string) =>
    page.getByRole("dialog").last().getByRole("button", { name: label, exact: true });
  const box = (name: string) => page.getByRole("textbox", { name, exact: true });
  await act("Add song part").press("Enter");
  await expect(page.getByRole("dialog", { name: "New song part" })).toBeVisible();
  await act("Pre-Chorus").click();
  await expect(box("Pre-Chorus · 1")).toBeFocused();
  await box("Pre-Chorus · 1").fill("Langit terang");
  await act("Chorus").click();
  await act("Add slide").click();
  await expect(box("Chorus · 2")).toBeFocused();
  await box("Chorus · 2").fill("Mari bernyanyi");
  await act("Add slide").click();
  await expect(box("Chorus · 3")).toBeFocused();
  await box("Chorus · 3").fill("Bersama lagi");
  await expect(page.getByRole("dialog").last().getByText("Slide 3", { exact: true })).toHaveCount(0);
  await expect(act("Remove slide 3")).toHaveCount(0);
  await act("Arrange slides").click();
  await act("Slide 3 options").click();
  await expect(page.getByRole("dialog").last().getByText("Bersama lagi")).toBeVisible();
  await act("Cancel").click();
  await expect(page.getByRole("dialog", { name: "Remove slide 3?" })).toHaveCount(0);
  await act("Cancel").click();
  await expect(page.getByTestId("slide-options-0")).toHaveCount(0);
  await expect(box("Chorus · 3")).toHaveValue("Bersama lagi");
  await expect(page.getByTestId("lyric-draft-local")).toBeVisible();
  await page.keyboard.press("Escape");
  await button(page, "Continue lyric draft").click();
  await expect(box("Chorus · 3")).toHaveValue("Bersama lagi");
  await act("Song order").click();
  await expect(act("3. Pre-Chorus")).toBeVisible();
  await expect(act("2. Chorus")).toContainText("Slides 2–4");
  await act("Preview").click();
  await expect(page.getByTestId("lyric-frame")).toHaveText("Bersama lagi");
  await act("Save lyrics").click();
  const review = page.getByRole("dialog").last();
  await expect(review.getByText("Chorus · New slide 3")).toBeVisible();
  await expect(review.getByText("Bersama kembali")).toHaveCount(0);
  await act("Update library").click();
  await button(page, "Open lyrics").click();
  await act("Chorus").click();
  await expect(box("Chorus · 3")).toHaveValue("Bersama lagi");
  await expect(act("Remove slide 3")).toHaveCount(0);
  await act("Pre-Chorus").click();
  await expect(box("Pre-Chorus · 1")).toHaveValue("Langit terang");
});

test("Review removal of a saved slide before updating the library and keep the last cue", async ({
  page,
  origin,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  const act = (name: string) => button(page, name);
  const box = (name: string) => page.getByRole("textbox", { name, exact: true });
  const review = page.getByRole("dialog").last();
  await act("Details for Pujian").click();
  await act("Choose from booth library").click();
  await act("Nyanyian harapan").click();
  await expect(page.getByTestId("save-status").first()).toHaveText("Saved");
  await act("Open lyrics").click();
  await act("Full text").click();
  await page
    .getByTestId("raw-lyrics")
    .fill("[Verse]\nHarapan baru\n\n[Chorus]\nBersama kembali\n\nMari bernyanyi\n\nBersama lagi");
  await act("Slides").click();
  await act("Save lyrics").click();
  await act("Update library").click();
  await act("Open lyrics").click();
  await act("Chorus").click();
  await act("Arrange slides").click();
  await act("Slide 1 options").press("Enter");
  await act("Remove slide").click();
  await expect(page.getByRole("dialog", { name: "Remove slide 1?" })).toHaveCount(0);
  await act("Cancel").click();
  await expect(page.getByTestId("slide-options-0")).toHaveCount(0);
  await expect(box("Chorus · 3")).toHaveValue("Bersama lagi");
  await act("Arrange slides").click();
  await act("Slide 1 options").click();
  await act("Remove slide").click();
  await expect(page.getByRole("dialog", { name: "Remove slide 1?" })).toHaveCount(0);
  await act("Apply").click();
  await expect(page.getByTestId("slide-options-0")).toHaveCount(0);
  await expect(box("Chorus · 1")).toHaveValue("Mari bernyanyi");
  await expect(page.getByTestId("lyric-draft-local")).toBeVisible();
  await page.keyboard.press("Escape");
  await button(page, "Continue lyric draft").click();
  await act("Save lyrics").click();
  await expect(review.getByText("Chorus · Remove slide 1")).toBeVisible();
  await act("Update library").click();
  await button(page, "Open lyrics").click();
  await act("Chorus").click();
  await expect(box("Chorus · 1")).toHaveValue("Mari bernyanyi");
  await expect(box("Chorus · 2")).toHaveValue("Bersama lagi");
  await expect(box("Chorus · 3")).toHaveCount(0);
  await act("Verse").click();
  await act("Arrange slides").click();
  await act("Slide 1 options").click();
  await expect(page.getByText("Keep at least one saved slide in each song part.")).toBeVisible();
  await expect(act("Remove slide")).toHaveCount(0);
});

test("Bracketed desktop lyrics survive an incomplete draft, then split at a blank line and save", async ({
  page,
  origin,
}) => {
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Choose from booth library").click();
  await button(page, "Nyanyian harapan").click();
  await expect(page.getByTestId("save-status")).toHaveText("Rundown saved");
  await button(page, "Open lyrics").click();
  const act = (label: string) =>
    page.getByRole("dialog").last().getByRole("button", { name: label, exact: true });
  await expect(act("Slides")).toHaveAttribute("aria-pressed", "true");
  await act("Full text").click();
  const field = page.getByTestId("raw-lyrics");
  const original = "[Verse]\nHarapan baru\n\n[Chorus]\nBersama kembali";
  await expect(field).toHaveValue(original);
  await field.press("Control+Home");
  await field.press("ArrowDown");
  await field.press("End");
  await act("Song part").click();
  await act("Pre-Chorus").click();
  const incomplete = original.replace("\n\n[Chorus]", "\n\n[Pre-Chorus]\n\n\n[Chorus]");
  await expect(field).toHaveValue(incomplete);
  await act("Slides").click();
  await expect(page.getByText("Enter lyrics under [Pre-Chorus].")).toBeVisible();
  await expect(page.getByTestId("lyric-draft-local")).toBeVisible();
  await page.keyboard.press("Escape");
  await button(page, "Continue lyric draft").click();
  await expect(field).toHaveValue(incomplete);
  await expect(act("Full text")).toHaveAttribute("aria-pressed", "true");
  const next = `${original.replace("[Chorus]", "[Pre-Chorus]\nDamai\n\n[Chorus]")}\n\nHari baru`;
  await field.fill(next);
  await field.press("Control+End");
  await act("Split slide").click();
  await field.pressSequentially("Terang");
  await expect(field).toHaveValue(`${next}\n\nTerang`);
  await expect(page.getByText("3 parts · 5 slides")).toBeVisible();
  await expect(act("Full text")).toHaveAttribute("aria-pressed", "true");
  await expect(page.getByTestId("lyric-draft-local")).toBeVisible();
  const completed = await field.inputValue();
  await page.keyboard.press("Escape");
  await button(page, "Continue lyric draft").click();
  await expect(act("Slides")).toHaveAttribute("aria-pressed", "true");
  await expect(page.getByRole("textbox", { name: "Pre-Chorus · 1" })).toHaveValue("Damai");
  await act("Full text").click();
  await expect(field).toHaveValue(completed);
  await act("Song order").click();
  await expect(act("2. Pre-Chorus")).toBeVisible();
  await act("Save lyrics").click();
  await act("Update library").click();
  await button(page, "Open lyrics").click();
  await act("Full text").click();
  await expect(field).toHaveValue(`${next}\n\nTerang`);
});

test("A translated booth song can gain a complete trilingual slide before its final blackout", async ({
  page,
  origin,
  change,
}) => {
  await change({ desktopLyrics: true });
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Choose from booth library").click();
  await button(page, "Nyanyian harapan").click();
  await expect(page.getByTestId("save-status")).toHaveText("Rundown saved");
  await button(page, "Open lyrics").click();
  const act = (label: string) =>
    page.getByRole("dialog").last().getByRole("button", { name: label, exact: true });
  await act("Chorus").click();
  await act("Add slide").click();
  const line = (lang: string) => page.getByRole("textbox", { name: `${lang} · Chorus · 2.1`, exact: true });
  await expect(line("Indonesian")).toBeFocused();
  await line("Indonesian").fill("Pagi baru");
  await line("English").fill("New dawn");
  await expect(act("Go to missing line")).toBeVisible();
  await line("Chinese").fill("新的早晨");
  await act("Save lyrics").click();
  await act("Update library").click();
  await button(page, "Open lyrics").click();
  await act("Chorus").click();
  await expect(line("English")).toHaveValue("New dawn");
  await expect(line("Chinese")).toHaveValue("新的早晨");
  await expect(line("Indonesian")).toHaveValue("Pagi baru");
  await act("Song order").click();
  await expect(act("3. Verse")).toContainText("Slides 6–7");
});

test("One definition per song part, independent repeats on the card and no implicit insertion into its order", async ({
  page,
  origin,
}) => {
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Choose from booth library").click();
  await button(page, "Nyanyian harapan").click();
  await expect(page.getByTestId("save-status")).toHaveText("Rundown saved");
  await button(page, "Open lyrics").click();
  const act = (label: string) =>
    page.getByRole("dialog").last().getByRole("button", { name: label, exact: true });
  await act("Song order").click();
  await act("2. Chorus").click();
  await act("Repeat").click();
  await expect(act("3. Chorus")).toBeVisible();
  await act("Lyrics").click();
  await expect(act("Chorus")).toHaveCount(1);
  await expect(page.getByTestId("song-part-c")).toHaveCount(1);
  await page.getByRole("textbox", { name: "Chorus · 1" }).fill("Bersama lagi");
  await act("Add song part").click();
  await act("Pre-Chorus").click();
  await page.getByRole("textbox", { name: "Pre-Chorus · 1" }).fill("Langit cerah");
  await act("Song order").click();
  await expect(act("2. Chorus")).toContainText("Bersama lagi");
  await expect(act("3. Chorus")).toContainText("Bersama lagi");
  await expect(page.getByText("Not in this order", { exact: true })).toBeVisible();
  await expect(act("4. Pre-Chorus")).toHaveCount(0);
  await act("1. Verse").click();
  await act("Insert here").click();
  await act("Pre-Chorus").click();
  await expect(act("2. Pre-Chorus")).toBeVisible();
  await expect(act("4. Chorus")).toBeVisible();
  await act("Save lyrics").click();
  await act("Update library").click();
  await button(page, "Open lyrics").click();
  await expect(act("Chorus")).toHaveCount(1);
  await act("Song order").click();
  await expect(act("2. Pre-Chorus")).toBeVisible();
  await expect(act("4. Chorus")).toContainText("Bersama lagi");
});

test("Apply a library split from two to three slides and a merge to one, then reopen both", async ({
  page,
  origin,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  const tap = (name: string) => button(page, name).click();
  const field = (name: string) => page.getByRole("textbox", { name, exact: true });
  await tap("Details for Pujian");
  await tap("Choose from booth library");
  await tap("Nyanyian harapan");
  await expect(page.getByTestId("save-status").first()).toHaveText("Saved");
  await tap("Open lyrics");
  await tap("Full text");
  await page.getByTestId("raw-lyrics").fill("[Verse]\nSatu\nDua\n\nTiga\nEmpat\n\n[Chorus]\nBersama kembali");
  await tap("Slides");
  const update = async () => {
    await tap("Save lyrics");
    await tap("Update library");
    await tap("Open lyrics");
  };
  await update();
  await tap("Arrange slides");
  const cuts = page.getByRole("button", { name: "Split here", exact: true });
  await cuts.first().click();
  await expect(page.getByText("Arrange slides · 3 slides")).toBeVisible();
  await tap("Apply");
  await expect(field("Verse · 1")).toHaveValue("Satu");
  await expect(field("Verse · 2")).toHaveValue("Dua");
  await expect(field("Verse · 3")).toHaveValue("Tiga\nEmpat");
  await update();
  await expect(field("Verse · 3")).toHaveValue("Tiga\nEmpat");
  await tap("Arrange slides");
  await page.getByRole("button", { name: "Merge slides", exact: true }).first().click();
  await tap("Merge slides");
  await expect(page.getByText("Arrange slides · 1 slide")).toBeVisible();
  await tap("Apply");
  const all = "Satu\nDua\nTiga\nEmpat";
  await expect(field("Verse · 1")).toHaveValue(all);
  await expect(field("Verse · 2")).toHaveCount(0);
  await expect(page.getByTestId("lyric-draft-local")).toBeVisible();
  await page.keyboard.press("Escape");
  await tap("Continue lyric draft");
  await expect(field("Verse · 1")).toHaveValue(all);
  await tap("Save lyrics");
  await expect(page.getByText("Verse · Merge slides 1–3")).toBeVisible();
  await tap("Update library");
  await tap("Open lyrics");
  await expect(field("Verse · 1")).toHaveValue(all);
  await expect(field("Verse · 2")).toHaveCount(0);
  await expect(field("Chorus · 1")).toHaveValue("Bersama kembali");
});
