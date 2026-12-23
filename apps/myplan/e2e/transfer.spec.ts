import { execFileSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import type { Page } from "@playwright/test";
import { api, button, expect, open, scenario, test } from "./site";

async function files(page: Page, origin: string) {
  await open(page, origin);
  await button(page, "Details for Firman").click();
  await page
    .getByRole("button", { name: /^Files(?: · [0-9]+)?$/ })
    .first()
    .click();
}
const bytes = readFileSync(`tests/${scenario.file}`);
const mb = 1048576;
const longName =
  "Bahan renungan untuk ibadah Minggu bersama keluarga dan pelayanan anak tanpa ruang tambahan 20261225.pdf";
async function upload(page: Page, buffer: Buffer, name: string, replace = false) {
  const chooser = page.waitForEvent("filechooser");
  await button(page, replace ? "Replace file" : "Upload files").click();
  await (await chooser).setFiles({ name, mimeType: "application/pdf", buffer });
}
function large(padding = 2097152) {
  return execFileSync(
    process.env.PYTHON || "python3",
    ["-c", `import sys; from test_plan_uploads import pdf; sys.stdout.buffer.write(pdf(padding=${padding}))`],
    { cwd: "../../gateway", maxBuffer: 4 * mb },
  );
}

test("Resume an interrupted replacement after process loss and a missing final reply", async ({
  origin,
  page,
  change,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await files(page, origin);
  await upload(page, bytes, scenario.file);
  await expect(page.getByText(scenario.receipt, { exact: true })).toBeVisible();
  const attachments = async () => (await (await page.request.get(origin + api)).json()).attachments;
  const [original] = await attachments();
  await change({ hold: true });
  const next = large();
  const offsets: number[] = [];
  const ids = new Set<string>();
  const resume = Promise.withResolvers<void>();
  let lost = false;
  await page.route("**/uploads/**", async (route) => {
    const req = route.request();
    if (req.method() === "PATCH") {
      const offset = Number(req.headers()["upload-offset"]);
      offsets.push(offset);
      ids.add(req.url());
      if (offsets.length === 2) {
        await resume.promise;
        return route.abort("internetdisconnected").catch(() => {});
      }
    }
    if (req.url().endsWith("/complete") && !lost) {
      const confirmed = await route.fetch();
      expect(confirmed.ok()).toBeTruthy();
      lost = true;
      return route.abort("failed");
    }
    return route.continue();
  });
  await button(page, `File actions for ${scenario.file}`).click();
  await upload(page, next, longName, true);
  await expect.poll(() => offsets).toEqual([0, mb]);
  await button(page, "Pause").click();
  resume.resolve();
  await expect(button(page, "Resume")).toBeVisible();
  expect(await attachments()).toMatchObject([{ version: original.version }]);
  await page.context().setOffline(true);
  await page.reload({ waitUntil: "domcontentloaded" });
  await expect(button(page, "Resume")).toBeVisible();
  await page.context().setOffline(false);
  await button(page, "Resume").click();
  await expect.poll(() => lost, { timeout: 20000 }).toBe(true);
  await expect(page.getByText("Saved in myPlan · Waiting for the booth", { exact: true })).toBeVisible();
  await expect(page.getByText(longName, { exact: true })).toHaveCount(1);
  expect(offsets).toEqual([0, mb, mb, mb * 2]);
  expect(ids.size).toEqual(1);
  const [result] = await attachments();
  expect(result.id).toBe(original.id);
  expect(result.version).not.toBe(original.version);
  expect(result.digest).toBe(createHash("sha256").update(next).digest("hex"));
  await change({ hold: false });
  await expect(page.getByText("Booth received this version", { exact: true })).toBeVisible();
  expect(await attachments()).toHaveLength(1);
});
test("Canceling as the final chunk arrives never attaches the file", async ({ page, origin }) => {
  await files(page, origin);
  // Click as soon as React displays the final receipt, while the local
  // offset is still being committed. A normal Playwright click waits for paint.
  await page.evaluate(() => {
    const watcher = new MutationObserver(() => {
      if (!/Received ([\d.]+ [KM]?B) of \1/.test(document.body.textContent ?? "")) return;
      const cancel = document.querySelector<HTMLElement>('[aria-label="Cancel upload"]');
      if (!cancel) return;
      watcher.disconnect();
      cancel.click();
    });
    watcher.observe(document.body, { childList: true, subtree: true, characterData: true });
  });
  const requests: string[] = [];
  page.on("request", (req) => {
    if (req.url().includes("/uploads") && req.method() !== "GET") requests.push(req.method());
  });
  await upload(page, bytes, scenario.file);
  await expect.poll(() => requests.length).toBeGreaterThanOrEqual(3);
  expect(requests).toEqual(["POST", "PATCH", "DELETE"]);
  await expect(page.getByText(scenario.file, { exact: true })).toHaveCount(0);
  expect((await (await page.request.get(origin + api)).json()).attachments).toHaveLength(0);
});
test("Cancel after a lost completion reply keeps the confirmed file and retires its transfer", async ({
  page,
  origin,
}) => {
  await files(page, origin);
  await page.route(
    "**/uploads/*/complete",
    async (route) => {
      const receipt = await route.fetch();
      expect(receipt.ok()).toBeTruthy();
      return route.abort("failed");
    },
    { times: 1 },
  );
  await upload(page, bytes, scenario.file);
  await expect(page.getByText("Waiting to reconnect", { exact: true }).first()).toBeVisible();
  await button(page, "Cancel upload").click();
  await expect(page.getByText(scenario.receipt, { exact: true })).toBeVisible();
  await expect(button(page, "Cancel upload")).toHaveCount(0);
  await expect(button(page, "Try again")).toHaveCount(0);
  await expect(page.getByText(scenario.file, { exact: true })).toHaveCount(1);
  expect((await (await page.request.get(origin + api)).json()).attachments).toHaveLength(1);
});
test("Each upload keeps its own retry time and identity across focus and a restart", async ({
  page,
  origin,
}) => {
  await files(page, origin);
  const attempts: { name: string; upload: string; at: number }[] = [];
  await page.route("**/uploads", (route) => {
    const req = route.request();
    if (req.method() !== "POST") return route.continue();
    const { name, upload } = req.postDataJSON();
    const first = !attempts.some((a) => a.name === name);
    attempts.push({ name, upload, at: Date.now() });
    if (first)
      return route.fulfill({ status: 429, headers: { "Retry-After": name === "Pagi.pdf" ? "8" : "3" } });
    return route.continue();
  });
  const chooser = page.waitForEvent("filechooser");
  await button(page, "Upload files").click();
  await (await chooser).setFiles([
    { name: "Pagi.pdf", mimeType: "application/pdf", buffer: bytes },
    { name: "Sore.pdf", mimeType: "application/pdf", buffer: large(128) },
  ]);
  const notice = page.getByText(/myPlan will retry at \d\d:\d\d:\d\d WIB\./);
  await expect(notice).toHaveCount(2);
  await page.evaluate(() => window.dispatchEvent(new Event("focus")));
  await page.reload({ waitUntil: "domcontentloaded" });
  await expect(notice.first()).toBeVisible();
  await expect(page.getByText(scenario.receipt, { exact: true })).toHaveCount(2, { timeout: 20000 });
  expect(attempts.map((a) => a.name)).toEqual(["Pagi.pdf", "Sore.pdf", "Sore.pdf", "Pagi.pdf"]);
  for (const [first, retry, delay] of [
    [0, 3, 8000],
    [1, 2, 3000],
  ]) {
    expect(attempts[retry].upload).toBe(attempts[first].upload);
    expect(attempts[retry].at - attempts[first].at).toBeGreaterThanOrEqual(delay);
  }
});
test("Dropping a desktop file selects the card, shares the upload review and respects Live", async ({
  page,
  origin,
  change,
}) => {
  await open(page, origin);
  const dataTransfer = await page.evaluateHandle(
    ({ data, name }) => {
      const transfer = new DataTransfer();
      transfer.items.add(new File([new Uint8Array(data)], name, { type: "application/pdf" }));
      return transfer;
    },
    { data: Array.from(bytes), name: scenario.file },
  );
  let writes = 0;
  page.on("request", (req) => {
    if (req.method() === "POST" && req.url().endsWith("/uploads")) writes++;
  });
  const card = button(page, "Details for Firman");
  await card.dispatchEvent("dragover", { dataTransfer });
  await expect(page.locator("[data-file-drop]")).toContainText("Firman");
  await card.dispatchEvent("drop", { dataTransfer });
  await expect(page.locator("[data-file-drop]")).toHaveCount(0);
  await expect(page.getByText(scenario.receipt, { exact: true })).toBeVisible();
  const attach = page.getByTestId("attach");
  await attach.dispatchEvent("dragover", { dataTransfer });
  await expect(attach).toHaveAttribute("data-file-drop", "true");
  await attach.dispatchEvent("drop", { dataTransfer });
  await expect(page.getByTestId("save-as")).toHaveAccessibleName(`Replace ${scenario.file}`);
  await page.keyboard.press("Escape");
  await expect(attach).toBeFocused();
  await change({ live: scenario.document });
  await expect(attach).toHaveCount(0);
  const other = button(page, "Details for Pengumuman");
  await other.dispatchEvent("dragover", { dataTransfer });
  await expect(page.locator("[data-file-drop]")).toHaveCount(0);
  await other.dispatchEvent("drop", { dataTransfer });
  await expect(page.getByTestId("chosen-card")).toContainText("Firman");
  expect(writes).toBe(1);
  expect((await (await page.request.get(origin + api)).json()).attachments).toMatchObject([
    { item: scenario.item, name: scenario.file },
  ]);
  await dataTransfer.dispose();
});

test("Readiness pins the failed revision and blocks replacement when a newer copy arrives", async ({
  page,
  origin,
}) => {
  // Inject only the rehearsal finding. Upload, replacement, session and SSE use the real gateway.
  await page.route(origin + api, async (route) => {
    const response = await route.fetch();
    const json = await response.json();
    const file = json.attachments.find((f: { name: string }) => f.name === scenario.file);
    if (file)
      json.rehearsals[scenario.document].issues = [
        {
          item: scenario.item,
          kind: "file",
          offset: 0,
          message: "Check this file.",
          file: file.name,
          version: file.version,
        },
      ];
    await route.fulfill({ response, json });
  });
  await files(page, origin);
  await upload(page, bytes, scenario.file);
  await expect(page.getByText(scenario.receipt, { exact: true })).toBeVisible();
  const attachments = async () => (await (await page.request.get(origin + api)).json()).attachments;
  const [original] = await attachments();
  const starts: string[] = [];
  page.on("request", (r) => {
    if (r.url().endsWith("/uploads") && r.method() === "POST") starts.push(r.url());
  });
  await page.getByTestId("readiness").press("Enter");
  await upload(page, large(15), longName, true);
  const target = page.getByTestId("save-as");
  await expect(target).toBeFocused();
  await expect(target).toHaveAccessibleName(`Replace ${scenario.file}`);
  const update = await page.request.put(
    `${origin}/plan/api/booths/${scenario.accessId}/documents/${scenario.document}/items/${scenario.item}/attachments/${original.id}`,
    {
      data: large(9),
      headers: { Origin: origin, "X-File-Name": "newer.pdf", "If-Match": `"${original.version}"` },
    },
  );
  expect(update.ok()).toBeTruthy();
  await expect(page.getByText("This file changed. Select a destination again.")).toBeVisible();
  await expect(button(page, "Replace file")).toBeDisabled();
  await page.setViewportSize({ width: 320, height: 640 });
  await page.evaluate(() => {
    document.documentElement.style.fontSize = "23px";
  });
  await target.press("Enter");
  await button(page, "newer.pdf").press("Enter");
  await expect(target).toHaveAccessibleName("Replace newer.pdf");
  await expect(button(page, "Replace file")).toBeEnabled();
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("attach")).toBeFocused();
  await expect(page.getByTestId("attach")).toBeInViewport({ ratio: 1 });
  expect(starts).toHaveLength(0);
  expect(await attachments()).toMatchObject([{ name: "newer.pdf", id: original.id }]);
});

test("A new attachment stays separate and an explicit update keeps its identity", async ({
  page,
  origin,
}) => {
  await files(page, origin);
  await upload(page, bytes, scenario.file);
  await expect(page.getByText(scenario.receipt, { exact: true })).toBeVisible();
  const attachments = async () => (await (await page.request.get(origin + api)).json()).attachments;
  const [first] = await attachments();
  await upload(page, large(12), "second.pdf");
  const target = page.getByTestId("save-as");
  await expect(target).toHaveAccessibleName("New attachment");
  await button(page, "Attach file").click();
  await expect(page.getByText(scenario.receipt, { exact: true })).toHaveCount(2);
  await upload(page, large(18), scenario.file);
  await expect(target).toHaveAccessibleName(`Replace ${scenario.file}`);
  await button(page, "Replace file").click();
  await expect(page.getByText("Booth received this version", { exact: true })).toBeVisible();
  const latest = await attachments();
  expect(latest).toHaveLength(2);
  expect(latest).toContainEqual(
    expect.objectContaining({
      id: first.id,
      version: expect.not.stringMatching(first.version),
      name: scenario.file,
    }),
  );
});

test("Validate source permissions and accept only a prepared presentation", async ({ origin, page }) => {
  await files(page, origin);
  const source = button(page, scenario.sourcesLabel);
  await source.click();
  const input = page.getByTestId("import-url");
  await input.fill("https://www.canva.com/design/a/b/edit");
  await button(page, "Verify and prepare slides").click();
  await expect(page.getByText(/Collaboration links/)).toBeVisible();
  await input.fill("https://drive.google.com/file/d/private-file/view");
  await expect(page.getByText(/Open Share in Google Drive/)).toBeVisible();
  await input.fill("https://drive.google.com/file/d/valid-file-12345/view?resourcekey=0-not-for-storage");
  await page.getByTestId("use-source").click();
  await expect(page.getByText(scenario.receipt, { exact: true })).toBeVisible();
  await source.click();
  await input.fill("https://canva.link/verify");
  await button(page, "Verify and prepare slides").click();
  await button(page, "Use presentation").click();
  await expect
    .poll(async () => (await (await page.request.get(origin + api)).json()).rundowns[0].segments[1].items[1])
    .toMatchObject({ planningTitle: scenario.card, presentation: { presentationId: "canva-imported" } });
  expect(await page.evaluate(() => JSON.stringify(localStorage))).not.toContain("not-for-storage");
});

test("A held transfer updates both directions without losing the selected card or keyboard focus", async ({
  page,
  origin,
  change,
}) => {
  await change({ hold: true });
  await files(page, origin);
  await upload(page, bytes, longName);
  const cancel = button(page, "Cancel selection");
  await expect(cancel).toBeVisible();
  const { attachments, placements } = await (await page.request.get(origin + api)).json();
  const [{ id, version, bytes: size }] = attachments;
  expect(placements[0].files[0]).toMatchObject({ id, version });
  const download = { id, version, transferred: Math.floor(size / 2) };
  const uploadTick = { name: "Poster.png", bytes: 100, transferred: 25 };
  await change({ activity: { upload: uploadTick, download: { ...download, version: "old" } } });
  await expect(page.getByText("Booth to myPlan · 25%")).toBeAttached();
  await expect(page.getByText(/Booth download ·/)).toHaveCount(0);
  await cancel.focus();
  await change({ activity: { download, upload: uploadTick } });
  const progress = `Booth download · ${Math.floor((download.transferred * 100) / size)}%`;
  await expect(page.getByText(progress, { exact: true })).toHaveCount(2);
  await expect(page.getByRole("progressbar")).toHaveCount(0);
  await expect(cancel).toBeFocused();
  await page.setViewportSize({ width: 390, height: 844 });
  const panel = page.getByRole("dialog").last();
  await expect(panel.getByText(progress, { exact: true })).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(panel).toHaveCount(0);
  const header = page.getByTestId("editor-header");
  await expect(header.getByText(progress, { exact: true })).toBeVisible();
  await expect(header.getByText("Booth to myPlan · 25%")).toBeVisible();
  await expect(header.getByText(/Bahan.*….*pdf/)).toBeVisible();
  await change({ activity: { download: { ...download, transferred: size } } });
  await expect(page.getByText("Booth is checking the file", { exact: true })).toBeVisible();
  await expect(page.getByText("Booth to myPlan · 25%")).toHaveCount(0);
  await change({ activity: {}, hold: false });
  await expect(page.getByText("Booth is checking the file", { exact: true })).toHaveCount(0);
});

test("New presentation uploads once to myPlan before the booth connects", async ({
  origin,
  page,
  change,
  browser,
}) => {
  await open(page, origin);
  await change({ online: false });
  await expect(page.getByTestId("save-status")).toHaveText("Saved in myPlan");
  await button(page, "Add card to Pelayanan firman").click();
  await button(page, "Presentation").press("Enter");
  const device = button(page, "Upload from this device");
  const library = button(page, "Choose from booth library");
  await expect(device).toBeFocused();
  await library.press("Enter");
  await expect(page.getByText("No items of this type in the booth library.")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(library).toBeFocused();
  const chooser = page.waitForEvent("filechooser");
  await device.press("Enter");
  const dialog = await chooser;
  const accept = await dialog.element().getAttribute("accept");
  expect(accept).toContain(".pdf");
  expect(accept).toContain(".pptx");
  const content = large();
  const name = "01. Firman.pdf";
  await dialog.setFiles({ name, mimeType: "application/pdf", buffer: content });
  await expect(page.getByTestId("new-card-title")).toHaveValue("01. Firman");
  expect((await change()).writes).toBe(0);
  const finish = Promise.withResolvers<void>();
  const offsets: number[] = [];
  await page.route("**/uploads/**", async (route) => {
    const req = route.request();
    if (req.method() === "PATCH") offsets.push(Number(req.headers()["upload-offset"]));
    if (req.url().endsWith("/complete")) await finish.promise;
    if (req.method() === "GET") {
      const response = await route.fetch();
      return route.fulfill({
        response,
        json: { ...(await response.json()), checking: { done: 2, total: 10 } },
      });
    }
    return route.continue();
  });
  const meter = page.getByRole("progressbar", { name: `Upload to myPlan · ${name}` });
  try {
    await button(page, "Add card and use file").click();
    await expect(page.getByText("Pages checked · 2 of 10")).toBeVisible();
    await expect(meter).toHaveAttribute("aria-valuenow", "99");
    expect((await (await page.request.get(origin + api)).json()).attachments).toHaveLength(0);
  } finally {
    finish.resolve();
  }
  await expect(page.getByText(/Upload 100% · Saved in myPlan$/)).toBeVisible();
  await expect(meter).toHaveCount(0);
  expect(offsets).toEqual([0, mb, mb * 2]);
  await expect(button(page, `Use ${name} on this card`)).toHaveCount(0);
  await expect(button(page, "Cancel selection")).toBeVisible();
  await page.goto("about:blank");
  const other = await browser.newPage();
  try {
    await open(other, origin);
    const state = await (await other.request.get(origin + api)).json();
    expect(state.attachments).toHaveLength(1);
    const [file] = state.attachments;
    expect(file.arrived).toBeFalsy();
    expect(state.placements[0].files[0].version).toBe(file.version);
    const download = await other.request.get(
      `${origin}/plan/api/booths/${scenario.accessId}/documents/${file.document}/items/${file.item}/attachments/${file.id}`,
    );
    expect(download.ok()).toBe(true);
    expect((await download.body()).equals(content)).toBe(true);
    await change({ online: true });
    await expect
      .poll(async () => (await (await other.request.get(origin + api)).json()).attachments[0].usedBy, {
        timeout: 20000,
      })
      .toBe(file.item);
  } finally {
    await other.close();
  }
});

test("Device selection preserves custom titles and cancel leaves the rundown unchanged", async ({
  origin,
  page,
  change,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  await button(page, "Add card to Pelayanan firman").click();
  await button(page, "Presentation").click();
  const title = page.getByTestId("new-card-title");
  const device = button(page, "Upload from this device");
  await title.fill("Sunday");
  await button(page, "Choose from booth library").click();
  await expect(page.getByRole("dialog", { name: "Booth library" })).toBeVisible();
  const empty = page.waitForEvent("filechooser");
  await device.click();
  await (await empty).setFiles({ name: "Empty.pdf", mimeType: "application/pdf", buffer: Buffer.alloc(0) });
  await expect(page.getByText("This file is empty. Choose another copy.")).toBeVisible();
  await expect(title).toHaveValue("Sunday");
  const chooser = page.waitForEvent("filechooser");
  await device.click();
  await (await chooser).setFiles("../../tools/pptx-bench/decks/church30.pptx");
  await expect(page.getByText("church30.pptx")).toBeVisible();
  await expect(title).toHaveValue("Sunday");
  await button(page, "Remove selection").click();
  await expect(title).toHaveValue("Sunday");
  await expect(button(page, "Add title only")).toBeEnabled();
  const details = button(page, "Duration and operator note");
  await expect(details).toHaveAttribute("aria-expanded", "false");
  await details.click();
  const duration = page.getByRole("textbox", { name: "Duration in minutes", exact: true });
  await duration.fill("90");
  await details.click();
  await expect(duration).toHaveCount(0);
  await details.click();
  await expect(duration).toHaveValue("90");
  await button(page, "Change").click();
  await button(page, "Announcements and media").click();
  const media = page.waitForEvent("filechooser");
  await device.click();
  const picker = await media;
  expect(await picker.element().getAttribute("accept")).not.toContain(".pdf");
  await picker.setFiles("tests/renungan.pdf");
  await expect(page.getByText("Use a Presentation card for PDF or PPTX files.")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(page.getByRole("dialog")).toHaveCount(0);
  expect((await change()).writes).toBe(0);
  expect((await (await page.request.get(origin + api)).json()).attachments).toHaveLength(0);
});

test("A new Drive card keeps the selected version while the booth and browser are closed", async ({
  page,
  origin,
  change,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  await change({ online: false });
  await expect(page.getByTestId("save-status")).toHaveText("Saved in myPlan");
  await button(page, "Add card to Pelayanan firman").click();
  await button(page, "Presentation").click();
  await button(page, scenario.sourcesLabel).click();
  await page.getByTestId("import-url").fill(scenario.driveLink);
  await page.getByTestId("use-source").click();
  await page.getByTestId("insert").click();
  const panel = page.getByRole("dialog").last();
  await expect(panel.getByTestId("save-status")).toHaveText("Waiting for the booth");
  await page.context().setOffline(true);
  await expect(panel.getByTestId("save-status")).toContainText("Device offline");
  await page.context().setOffline(false);
  await expect(panel.getByTestId("save-status")).toHaveText("Waiting for the booth");
  await expect(panel.getByText(/Waiting for the booth/i)).toHaveCount(1);
  await expect(panel.getByText(/· Saved in myPlan$/)).toBeVisible();
  const assurance = panel.getByTestId("safe-to-close");
  await expect(assurance).toContainText("You can close myPlan");
  const transfer = panel.getByTestId("review-transfer");
  await transfer.press("Enter");
  await expect(page.getByRole("dialog")).toHaveCount(2);
  await page.keyboard.press("Escape");
  await expect(page.getByRole("dialog")).toHaveCount(1);
  await expect(transfer).toBeFocused();
  const apply = button(page, `Use ${scenario.driveFile} on this card`);
  await expect(panel.getByText("Selected for this card", { exact: true })).toBeVisible();
  await button(page, "Cancel selection").click();
  await expect(apply).toBeEnabled();
  await expect(assurance).toHaveCount(0);
  await apply.click();
  await expect(button(page, "Cancel selection")).toBeVisible();
  const state = await (await page.request.get(origin + api)).json();
  expect(state.pending).toHaveLength(1);
  expect(state.attachments).toHaveLength(1);
  expect(state.attachments[0].arrived).toBeFalsy();
  expect(state.placements[0].files[0].version).toBe(state.attachments[0].version);
  const context = page.context();
  await page.goto("about:blank");
  await change({ online: true });
  await expect
    .poll(
      async () => {
        const latest = await (await context.request.get(origin + api)).json();
        return [latest.pending.length, latest.placements.length, latest.attachments[0].usedBy];
      },
      { timeout: 20000 },
    )
    .toEqual([0, 0, state.attachments[0].item]);
  await page.goto(origin);
  await expect(page.getByText("In use on this card", { exact: true })).toBeVisible();
});

test.describe("When a gateway cannot fetch a public Drive link", () => {
  test.use({ sources: false });
  test("Keep Drive discoverable, explain the limit and accept a copy from Files", async ({
    page,
    origin,
  }) => {
    await page.setViewportSize({ width: 390, height: 844 });
    const calls: string[] = [];
    page.on("request", (r) => {
      if (r.url().endsWith("/drive")) calls.push(r.url());
    });
    await files(page, origin);
    const source = button(page, scenario.sourcesLabel);
    await source.click();
    const picker = page.getByTestId("drive-picker");
    await expect(picker).toBeVisible();
    await page.getByTestId("import-url").fill(scenario.driveLink);
    await expect(page.getByText("This server cannot open Drive links.")).toBeVisible();
    await expect(page.getByTestId("use-source")).toHaveCount(0);
    const chooser = page.waitForEvent("filechooser");
    await picker.click();
    const dialog = await chooser;
    expect(dialog.isMultiple()).toBe(false);
    await dialog.setFiles(`tests/${scenario.file}`);
    await expect(page.getByText(scenario.receipt, { exact: true })).toBeVisible();
    expect(calls).toEqual([]);
    expect((await (await page.request.get(origin + api)).json()).attachments).toMatchObject([
      { name: scenario.file, item: scenario.item },
    ]);
  });
});

test("A selection conflict after upload keeps one saved file and offers manual selection", async ({
  page,
  origin,
  change,
}) => {
  await open(page, origin);
  await change({ online: false });
  await expect(page.getByTestId("save-status")).toHaveText("Saved in myPlan");
  await button(page, "Add card to Pelayanan firman").click();
  await button(page, "Presentation").click();
  const chooser = page.waitForEvent("filechooser");
  await button(page, "Upload from this device").click();
  await (await chooser).setFiles({ name: "Materi.pdf", mimeType: "application/pdf", buffer: bytes });
  await page.route("**/booths/*/materials", (r) => r.fulfill({ status: 409 }), { times: 1 });
  await page.getByTestId("insert").click();
  await expect(page.getByText("File saved. Select it below to use it on this card.")).toBeVisible();
  await button(page, "Use Materi.pdf on this card").click();
  await expect(button(page, "Cancel selection")).toBeVisible();
  const state = await (await page.request.get(origin + api)).json();
  expect(state.attachments).toHaveLength(1);
  expect(state.placements[0].files[0].version).toBe(state.attachments[0].version);
});
