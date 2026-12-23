import type { Item } from "../src/services/api/routes";
import { api, button, expect, open, scenario, signin, test } from "./site";

test("Only a booth with no saved copy needs to connect before planning", async ({ page, origin, change }) => {
  await page.setViewportSize({ width: 320, height: 640 });
  await change({ online: false });
  await signin(page, origin);
  const instructions = page.getByText(/^Ask the operator to open myPresenter/);
  await expect(instructions).toBeVisible();
  await expect(page.getByTestId("new-document")).toHaveCount(0);
  await page.getByRole("tab", { name: "Templates" }).click();
  await expect(instructions).toBeVisible();
  await expect(page.getByTestId("new-document")).toHaveCount(0);
  await page.getByRole("tab", { name: "Rundowns" }).click();
  await change({ online: true });
  const rundown = page.getByText(scenario.name, { exact: true }).first();
  await expect(rundown).toBeVisible();
  await change({ online: false });
  await expect(page.getByRole("button", { name: /Choose booth, .*Booth offline/ })).toBeVisible();
  await expect(rundown).toBeVisible();
  await expect(instructions).toHaveCount(0);
  await expect(page.getByTestId("new-document")).toBeEnabled();
});

test("The readiness score opens the checklist", async ({ page, origin, change }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await signin(page, origin);
  const help = button(page, "Quick help");
  await help.press("Enter");
  const topic = button(page, "Can I close myPlan if the booth is offline?");
  await expect(topic).toHaveAttribute("aria-expanded", "false");
  await topic.press("Enter");
  await expect(page.getByText(/save your files and confirm the selection/)).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(help).toBeFocused();
  const search = page.getByTestId("document-search");
  await page.getByTestId("find-document").click();
  await search.fill("zzz");
  await button(page, "Clear search").click();
  await expect(search).toBeFocused();
  await page.getByText(scenario.name, { exact: true }).first().click();
  const score = page.getByTestId("readiness");
  await expect(score).toHaveText(/^Readiness\s+\d+%$/, { useInnerText: true });
  await expect(score).toHaveAccessibleName(/^Readiness · \d+%$/);
  await expect(page.getByTestId("next-step")).toHaveCount(0);
  await score.press("Enter");
  await button(page, "09:02 · Pujian · Choose a song").click();
  await expect(button(page, "Add lyrics")).toBeVisible();
  await button(page, "Choose from booth library").click();
  await expect(page.getByRole("dialog", { name: "Booth library" })).toBeVisible();
  await button(page, "Nyanyian harapan").click();
  await expect(button(page, "Open lyrics")).toBeVisible();
  await expect(button(page, "Change song")).toBeFocused();
  await page.keyboard.press("Escape");
  await expect(page.getByText("Choose a Bible passage")).toHaveCount(0);
  await score.click();
  await button(page, "09:09 · Pembacaan Alkitab · Choose a Bible passage").click();
  await expect(button(page, "Choose from booth library")).toBeVisible();
  await expect(page.getByRole("textbox", { name: "Reference or words" })).toHaveCount(0);
  await button(page, "Choose passage").click();
  await expect(page.getByRole("textbox", { name: "Reference or words" })).toBeVisible();
  await expect.poll(async () => (await change()).writes).toBe(1);
});

test("Live visits update time without invalidating the plan or sending simulated skips", async ({
  page,
  origin,
  change,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  const visit = {
    document: scenario.document,
    revision: "1",
    run: 1,
    item: "welcome",
    segment: "opening",
    second: 32410,
    elapsed: 10,
    estimate: 120,
    skipped: [],
  };
  const initial = await change({ live: scenario.document, visit });
  await expect(page.getByText("Estimated end 09:55:00", { exact: true })).toBeVisible();
  await expect(button(page, "Add segment")).toHaveCount(0);
  await button(page, "What if we skip a card?").click();
  await button(page, "Estimate without Firman").click();
  await expect(page.getByText("Estimated end 09:15:00 · Rundown unchanged")).toBeVisible();
  let reads = 0;
  page.on("request", (r) => {
    if (r.url().endsWith(api)) reads++;
  });
  await change({ visit: { ...visit, second: 32477 } });
  await expect(page.getByText("Estimated end 09:56:07", { exact: true })).toBeVisible();
  await expect(page.getByText("Estimated end 09:16:07 · Rundown unchanged")).toBeVisible();
  await change({ visit: { ...visit, revision: "2" } });
  await expect(page.getByText("Waiting for the matching rundown.")).toBeVisible();
  await expect(page.getByText(/Estimated end/)).toHaveCount(0);
  await change({ visit: {} });
  await expect(page.getByText(/Last update 09:00/)).toBeVisible();
  await expect(button(page, "Add segment")).toHaveCount(0);
  expect(reads).toBe(0);
  expect(await change()).toEqual(initial);
  await change({ live: "" });
  await expect(button(page, "Add segment")).toBeVisible();
  await expect(page.getByTestId("service-clock")).toHaveCount(0);
});

test("Schedule picks local dates and overnight times, validates edits and reopens the saved values", async ({
  page,
  origin,
  change,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  const details = async () => {
    await button(page, "Service details").press("Enter");
  };
  await details();
  const dialog = page.getByRole("dialog", { name: "Service details" });
  const input = (name: string) => dialog.getByRole("textbox", { name, exact: true });
  await expect(input("Date")).toHaveValue("4 Jul 2032");
  await input("Date").focus();
  await expect(input("Date")).toHaveValue("04/07/2032");
  await input("Date").fill("");
  await input("Date").pressSequentially("30022032");
  await expect(input("Date")).toHaveValue("30/02/2032");
  await button(page, "Save details").click();
  await expect(input("Date")).toHaveAttribute("aria-invalid", "true");
  await expect(dialog.getByText(/Use DD/)).toBeVisible();
  expect((await change()).writes).toBe(0);
  // Drive the browser's date and time controls and check both directions.
  await dialog.locator("input[type=date]").fill("2032-02-29");
  await dialog.locator("input[type=time]").first().fill("23:35");
  await input("Target end").fill("00:25");
  await expect(dialog.locator("input[type=time]").last()).toHaveValue("00:25");
  await expect(dialog.getByText("The service ends the next day.")).toBeVisible();
  await page.setViewportSize({ width: 820, height: 992 });
  await button(page, "Save details").click();
  await expect(dialog).toHaveCount(0);
  await expect
    .poll(async () => (await change()).document)
    .toMatchObject({ date: "2032-02-29", startMinute: 1415, targetEndMinute: 25 });
  await page.reload();
  await details();
  await expect(input("Date")).toHaveValue("29 Feb 2032");
  await expect(input("Start time")).toHaveValue("23:35");
  await expect(input("Target end")).toHaveValue("00:25");
  await page.keyboard.press("Escape");
  await button(page, "Back to rundowns").click();
  await page.getByTestId("new-document").click();
  await button(page, "Template").click();
  await expect(page.getByRole("textbox", { name: "Rundown name" })).toHaveValue("Minggu pagi");
  await expect(button(page, "Minggu pagi")).toHaveAttribute("aria-pressed", "true");
  await expect(button(page, "Minggu pagi")).toHaveAccessibleDescription("Template · 6 cards");
  await expect(page.getByRole("textbox", { name: "Find a source" })).toHaveCount(0);
  await button(page, "Copy").click();
  await expect(page.getByRole("textbox", { name: "Date for the copy:" })).toBeVisible();
  const original = page.getByRole("dialog").getByRole("button", { name: scenario.name, exact: true });
  await expect(original).toHaveAttribute("aria-pressed", "true");
  await expect(original).toHaveAccessibleDescription("29 Feb 2032 · 6 cards");
  await expect(page.getByRole("textbox", { name: "Rundown name" })).toHaveValue(scenario.name);
  await button(page, "Blank").click();
  await expect(original).toHaveCount(0);
  await expect(page.getByRole("textbox", { name: "Rundown name" })).toHaveValue("");
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("new-document")).toBeFocused();
  await expect(button(page, "Continue")).toHaveCount(0);
  expect((await change()).writes).toBe(1);
});

test("Use template creates an independent, editable service at the chosen date", async ({ page, origin }) => {
  await open(page, origin);
  await page.getByRole("tab", { name: "Templates" }).click();
  await button(page, "Use template").click();
  const title = page.getByRole("textbox", { name: "Rundown name" });
  await expect(title).toHaveValue("Minggu pagi");
  await title.fill("Ibadah keluarga");
  await page.setViewportSize({ width: 390, height: 844 });
  await page.locator("input[type=date]").fill("2032-07-11");
  const copying = page.waitForRequest((req) => req.method() === "POST" && req.url() === origin + api);
  await button(page, "Create").click();
  const edit = (await copying).postDataJSON().edit;
  expect(edit.copyFrom).toMatchObject({
    id: "template",
    kind: "editTemplate",
    revision: "1",
    date: "2032-07-11",
  });
  expect(edit.create).toBeUndefined();
  await expect(page).toHaveURL(`${origin}/rundowns?doc=${edit.id}`);
  await button(page, "Details for Firman").click();
  await page.getByTestId("card-title").fill("Renungan anak");
  await expect(page.getByRole("dialog").getByTestId("save-status")).toHaveText("Saved automatically");
  await button(page, "Close").click();
  await expect(page.getByRole("dialog")).toHaveCount(0);
  await page.reload();
  await expect(button(page, "Details for Renungan anak")).toBeVisible();
  const data = await (await page.request.get(origin + api)).json();
  const copy = data.rundowns.find((doc: { id: string }) => doc.id === edit.id);
  expect(copy.name).toBe("Ibadah keluarga");
  expect(copy.segments[1].items[1].id).not.toBe(scenario.item);
  expect(copy.segments[1].items[1].placeholder).toBe("Renungan anak");
  expect(data.templates[0].segments[1].items[1].placeholder).toBe("Firman");
  await button(page, "Back to rundowns").click();
  const first = page.getByTestId(`readiness-${scenario.document}`);
  const second = page.getByTestId(`readiness-${edit.id}`);
  await expect(first).toHaveAttribute("aria-expanded", "true");
  await expect(second).toHaveAttribute("aria-expanded", "false");
  await second.press("Enter");
  await expect(first).toHaveAttribute("aria-expanded", "false");
  await expect(second).toHaveAttribute("aria-expanded", "true");
  await expect(page.getByTestId(`upcoming-${scenario.document}`).getByText("Pujian")).toHaveCount(0);
  await button(page, "View readiness details").click();
  await expect(page.getByRole("dialog").getByText("Renungan anak")).toBeVisible();
});

test("Save as template requires a fresh selection after the operator changes the source", async ({
  page,
  origin,
  change,
}) => {
  await open(page, origin);
  await button(page, "More actions").click();
  await button(page, "Save as template").click();
  const name = page.getByRole("textbox", { name: "Template name" });
  await name.fill("Keluarga");
  const create = button(page, "Create");
  await expect(create).toBeEnabled();
  const updated = await change({ patch: { placeholder: "Firman baru" } });
  await expect(
    page.getByText("The original changed. Select it again to copy the latest version."),
  ).toBeVisible();
  await expect(create).toBeDisabled();
  await button(page, updated.document.name).last().click();
  await expect(button(page, updated.document.name).last()).toHaveAttribute("aria-pressed", "true");
  await expect(name).toHaveValue("Keluarga");
  const copying = page.waitForRequest((req) => req.method() === "POST" && req.url() === origin + api);
  await create.click();
  const edit = (await copying).postDataJSON().edit;
  expect(edit.copyFrom).toMatchObject({
    id: scenario.document,
    kind: "editRundown",
    revision: updated.document.revision,
    name: "Keluarga",
  });
  await expect(page).toHaveURL(`${origin}/templates?doc=${edit.id}`);
  await expect(button(page, "Details for Firman baru")).toBeVisible();
  expect((await change()).writes).toBe(1);
});

for (const offline of [false, true]) {
  test(`A rejected copy returns to the named form ${offline ? "after offline replay and reload" : "while Create is open"}`, async ({
    page,
    origin,
    change,
  }) => {
    await open(page, origin);
    await button(page, "More actions").click();
    await button(page, "Save as template").click();
    const title = page.getByRole("textbox", { name: "Template name" });
    await title.fill("Keluarga Pagi");
    const writes: { id: string; revision: string; key: string }[] = [];
    await page.route(origin + api, async (route) => {
      const request = route.request();
      if (request.method() !== "POST") return route.continue();
      const edit = request.postDataJSON().edit;
      writes.push({
        id: edit.id,
        revision: edit.copyFrom.revision,
        key: request.headers()["idempotency-key"],
      });
      if (writes.length === 1) await change({ patch: { placeholder: "Firman keluarga" } });
      await route.continue();
    });
    const create = button(page, "Create");
    if (offline) {
      await page.context().setOffline(true);
      await page.evaluate(() => window.dispatchEvent(new Event("offline")));
      await expect(page.getByText("Device offline. Changes stay on this device.").last()).toBeVisible();
    }
    await create.click();
    if (offline) {
      await expect(page).toHaveURL(/templates\?doc=/);
      expect(writes).toHaveLength(0);
      await page.context().setOffline(false);
      await page.evaluate(() => window.dispatchEvent(new Event("online")));
    }
    const notice = page.getByText("The original changed. Select it again to copy the latest version.");
    await expect(notice).toBeVisible();
    if (offline) {
      await page.reload();
      await expect(notice).toBeVisible();
    }
    await expect(title).toHaveValue("Keluarga Pagi");
    await expect(create).toBeDisabled();
    expect(writes).toHaveLength(1);
    expect((await change()).writes).toBe(0);
    await button(page, scenario.name).last().click();
    await button(page, scenario.name).last().click();
    await expect(notice).toHaveCount(0);
    await create.click();
    await expect(button(page, "Details for Firman keluarga")).toBeVisible();
    expect(writes.map((w) => w.revision)).toEqual(["1", "2"]);
    expect(writes[0].key).not.toBe(writes[1].key);
    expect(writes[0].id).toBe(writes[1].id);
    expect((await change()).writes).toBe(1);
  });
}

test("The home percentage opens the same readiness panel without changing card order", async ({
  page,
  origin,
  change,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await signin(page, origin);
  await expect(button(page, "09:02 · Pujian · Choose a song")).toBeVisible();
  await page.getByTestId("readiness").press("Enter");
  const readiness = page.getByRole("dialog", { name: "Readiness" });
  await expect(readiness).toBeVisible();
  await button(page, "09:02 · Pujian · Choose a song").press("Enter");
  const library = page.getByRole("dialog", { name: "Booth library" });
  await expect(library).toHaveCount(0);
  await expect(button(page, "Choose from booth library")).toBeVisible();
  await expect(button(page, "Add lyrics")).toBeVisible();
  await expect(button(page, "Placement")).toHaveCount(0);
  await expect(page.getByTestId("operator-note")).toBeVisible();
  await page.keyboard.press("Escape");
  await button(page, "Back to rundowns").click();
  await button(page, "09:12 · Firman · Choose a presentation").click();
  await expect(button(page, "Choose from booth library")).toBeVisible();
  await expect(button(page, "Upload files")).toHaveCount(0);
  await button(page, "Upload or import files").click();
  await expect(button(page, "Upload files")).toBeVisible();
  await page.keyboard.press("Escape");
  await button(page, "Back to rundowns").click();
  await button(page, "09:52 · Pengumuman · Choose a poster or video").click();
  await expect(button(page, "Upload or import files")).toBeVisible();
  await expect(button(page, "Choose from booth library")).toBeVisible();
  await expect(button(page, "Upload files")).toHaveCount(0);
  expect((await change()).writes).toBe(0);
});

test("The segment owns Add card and a previous insertion instruction can be removed without moving it", async ({
  page,
  origin,
  change,
}) => {
  await change({ patch: { placement: { anchorItemId: "welcome", position: "PLAN_POSITION_AFTER" } } });
  await open(page, origin);
  await expect(page.getByTestId("editor-header").getByRole("button", { name: "Add card" })).toHaveCount(0);
  await button(page, "Add card to Pembukaan").press("Enter");
  await expect(page.getByRole("dialog").getByText("Pembukaan", { exact: true })).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(button(page, "Add card to Pembukaan")).toBeFocused();
  await button(page, "Details for Firman").click();
  await button(page, "File placement note").click();
  await expect(page.getByRole("dialog").getByText("After “Selamat datang”", { exact: true })).toBeVisible();
  await expect(button(page, "Before")).toHaveCount(0);
  await button(page, "Remove placement note").press("Enter");
  await expect(button(page, "File placement note")).toHaveCount(0);
  await expect.poll(async () => (await change()).writes).toBe(1);
  const items = (await change()).document.segments[1].items;
  expect(items[1].id).toBe(scenario.item);
  expect(items[1]).toHaveProperty("placement", null);
  await page.reload();
  await expect(button(page, "Details for Firman")).toBeVisible();
  await expect(button(page, "File placement note")).toHaveCount(0);
});

test("Card search keeps the same icons, segment and time when filtering", async ({
  page,
  origin,
  change,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await change({ patch: { operatorNote: "Siapkan mikrofon" } });
  await open(page, origin);
  const find = button(page, "Find card");
  await find.press("Enter");
  const sheet = page.getByRole("dialog", { name: "Find card" });
  const field = sheet.getByTestId("find-card-query");
  const match = sheet.getByRole("button", { name: "Firman", exact: true });
  await expect(match.locator("svg")).toBeVisible();
  const mark = await match.locator("svg").innerHTML();
  await expect(sheet.getByRole("button", { name: "Pujian", exact: true }).locator("svg")).toBeVisible();
  await field.fill("mikrofon");
  await expect(sheet.getByRole("button", { name: "Pujian", exact: true })).toHaveCount(0);
  await expect(sheet.getByText("Pelayanan firman", { exact: true })).toBeVisible();
  await expect(match).toContainText("09:12");
  expect(await match.locator("svg").innerHTML()).toBe(mark);
  await field.fill("xyz");
  await expect(sheet.getByText(/No matches/)).toBeVisible();
  await button(page, "Clear search").click();
  await expect(field).toBeFocused();
  await field.fill("Pembukaan");
  await expect(sheet.getByRole("button", { name: "Pujian" })).toBeVisible();
  await expect(match).toHaveCount(0);
  await page.keyboard.press("Escape");
  await expect(find).toBeFocused();
  await page.setViewportSize({ width: 320, height: 760 });
  await button(page, "More actions").click();
  await find.click();
  await field.fill("fir");
  await expect(sheet.getByRole("button", { name: "Pengumuman" })).toHaveCount(0);
  await match.click();
  await expect(page.getByTestId("card-title")).toHaveValue("Firman");
  expect((await change()).writes).toBe(0);
});

test("The editor menu never adds or reverts a card. Removing a card confirms its name", async ({
  page,
  origin,
  change,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  await button(page, "More actions").click();
  await expect(button(page, "Undo")).toHaveCount(0);
  await expect(button(page, "Add card")).toHaveCount(0);
  await page.keyboard.press("Escape");
  await expect(button(page, "More actions")).toBeFocused();
  const remove = async () => {
    await button(page, "Card actions").click();
    await button(page, "Remove card").click();
    const dialog = page.getByRole("dialog", { name: "Remove this card?" });
    await expect(dialog.getByText("Firman", { exact: true })).toBeVisible();
    return dialog;
  };
  await button(page, "Details for Firman").click();
  await (await remove()).getByRole("button", { name: "Cancel" }).click();
  expect((await change()).writes).toBe(0);
  await (await remove()).getByRole("button", { name: "Remove card", exact: true }).click();
  await expect
    .poll(async () => (await change()).document.segments[1].items.map((i) => i.id))
    .not.toContain(scenario.item);
  await expect(button(page, "Details for Firman")).toHaveCount(0);
});

test("A presentation card asks who speaks and about what, and shows both on the card", async ({
  page,
  origin,
  change,
}) => {
  await open(page, origin);
  await button(page, "Add card to Pelayanan firman").click();
  await button(page, "Presentation").click();
  await page.getByTestId("new-card-title").fill("Khotbah");
  await page.getByTestId("new-speaker").fill("Pdt. Yohanes");
  await page.getByTestId("new-topic").fill("Hidup dalam kasih");
  await page.getByTestId("insert").click();
  await expect.poll(async () => (await change()).writes).toBe(1);
  // The scenario's own cards have no speaker, so its JSON type lacks the fields.
  const talks = async () => ((await change()).document.segments[1].items as Item[]).filter((c) => c.speaker);
  expect((await talks()).map((c) => [c.speaker, c.topic])).toEqual([["Pdt. Yohanes", "Hidup dalam kasih"]]);
  const line = page.getByText("Pdt. Yohanes · Hidup dalam kasih", { exact: true });
  await expect(line).toBeVisible();
  await page.getByTestId("topic").fill("Kasih yang memulihkan");
  await expect.poll(async () => (await talks())[0]?.topic).toBe("Kasih yang memulihkan");
  await page.reload();
  await expect(page.getByText("Pdt. Yohanes · Kasih yang memulihkan", { exact: true })).toBeVisible();
  await button(page, "More actions").click();
  await button(page, "Print and export").click();
  await button(page, "Export").click();
  const download = page.waitForEvent("download");
  await button(page, "Export CSV").click();
  const csv = await (await download).createReadStream();
  expect((await csv.toArray()).join("")).toContain('"Pdt. Yohanes","Kasih yang memulihkan"');
});

test("A PIC adds the speaker's laptop as a card with no file, and renames it", async ({
  page,
  origin,
  change,
}) => {
  await open(page, origin);
  await button(page, "Add card to Pelayanan firman").click();
  await button(page, "Presentation").click();
  await page.getByTestId("card-laptop").click();
  await expect(page.getByTestId("new-card-title")).toHaveValue("Speaker's laptop");
  await page.getByTestId("new-speaker").fill("Ibu Maria");
  await page.getByTestId("insert").click();
  await expect.poll(async () => (await change()).writes).toBe(1);
  const laptops = async () => ((await change()).document.segments[1].items as Item[]).filter((c) => c.laptop);
  expect((await laptops()).map((c) => [c.laptop, c.speaker, c.libraryCategory])).toEqual([
    ["Speaker's laptop", "Ibu Maria", undefined],
  ]);
  await expect(
    page.getByText("At the church, the operator gives the speaker a code to connect the laptop."),
  ).toBeVisible();
  await page.getByTestId("card-title").fill("Laptop Ibu Maria");
  await expect.poll(async () => (await laptops())[0]?.laptop).toBe("Laptop Ibu Maria");
  await page.reload();
  await expect(page.getByText("Laptop Ibu Maria", { exact: true }).first()).toBeVisible();
});
