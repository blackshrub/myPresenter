import type { Page } from "@playwright/test";
import { api, button, expect, open, scenario, signin, test } from "./site";

test("Offline restart keeps the chosen card, verifies access and merges a different field", async ({
  origin,
  page,
  change,
}) => {
  await open(page, origin);
  await page.evaluate(() => navigator.serviceWorker.ready.then(() => true));
  await expect.poll(() => page.evaluate(() => !!navigator.serviceWorker.controller)).toBe(true);
  const paths = await page.evaluate(async () =>
    (
      await Promise.all(
        (
          await caches.keys()
        ).map(async (key) =>
          (await caches.open(key)).keys().then((reqs) => reqs.map((req) => new URL(req.url).pathname)),
        ),
      )
    ).flat(),
  );
  expect(paths).toContain("/");
  expect(paths.some((p) => p.startsWith("/plan/"))).toBeFalsy();
  await button(page, "Details for Firman").click();
  await page.context().setOffline(true);
  await page.getByTestId("card-title").fill("Renungan besok");
  await expect(page.getByTestId("save-status")).toHaveText("Saved on this device only");
  await page.reload({ waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("card-title")).toHaveValue("Renungan besok");
  await change({ patch: { operatorNote: "Show the opening slide" } });
  const actions: string[] = [];
  page.on("request", (req) => {
    const path = new URL(req.url()).pathname;
    if (path.endsWith("/me") || path === api) actions.push(`${req.method()} ${path}`);
  });
  await page.context().setOffline(false);
  await expect
    .poll(async () => (await change()).document.segments[1].items[1].placeholder, { timeout: 20000 })
    .toBe("Renungan besok");
  await expect(page.getByTestId("operator-note")).toHaveValue("Show the opening slide");
  const savedAt = actions.indexOf(`POST ${api}`);
  expect(savedAt).toBeGreaterThan(0);
  expect(actions.slice(0, savedAt)).toContain("GET /plan/api/me");
  await expect(page.getByTestId("save-status")).toHaveText("Rundown saved");
});
test("Restarted booth updates an untouched timer and asks about a name conflict", async ({
  page,
  origin,
  change,
}) => {
  await open(page, origin);
  await button(page, "Edit segment Pelayanan firman").click();
  const field = page.getByRole("textbox", { name: "Segment name" });
  await field.fill("Nama pilihan PIC");
  await change({ restart: true, section: { media: { stageTimerSeconds: 900 } } });
  await expect(page.getByRole("textbox", { name: "Timer duration" })).toHaveValue("15");
  await button(page, "Save segment").click();
  await expect
    .poll(async () => (await change()).document.segments[1])
    .toMatchObject({ name: "Nama pilihan PIC", media: { stageTimerSeconds: 900 } });
  await button(page, "Edit segment Nama pilihan PIC").click();
  await field.fill("pilihan PIC kedua");
  await change({ section: { name: "pilihan operator", media: { stageTimerSeconds: 1500 } } });
  await expect(button(page, "Booth copy, pilihan operator")).toBeVisible();
  await expect(button(page, "Save segment")).toBeDisabled();
  await button(page, "My draft, pilihan PIC kedua").click();
  await button(page, "Save segment").click();
  await expect
    .poll(async () => (await change()).document.segments[1])
    .toMatchObject({ name: "pilihan PIC kedua", media: { stageTimerSeconds: 1500 } });
  await expect(button(page, "Undo")).toHaveCount(0);
  await change({ restart: true, section: { name: "after restart" } });
  await expect(button(page, "Edit segment after restart")).toBeVisible();
  await expect(button(page, "Undo")).toHaveCount(0);
});
test("A lost save acknowledgement replays the same operation only once", async ({ page, origin, change }) => {
  await open(page, origin);
  await button(page, "Details for Firman").click();
  const operations: string[] = [];
  await page.route("**/plans", async (route) => {
    const request = route.request();
    if (request.method() !== "POST") return route.continue();
    operations.push(request.headers()["idempotency-key"]);
    if (operations.length === 1) {
      const receipt = await route.fetch();
      expect(receipt.ok()).toBeTruthy();
      return route.abort("failed");
    }
    return route.continue();
  });
  await page.getByTestId("card-title").fill("Pesan Minggu");
  await expect.poll(() => operations.length).toBe(2);
  await expect(page.getByTestId("save-status")).toHaveText("Rundown saved");
  expect(operations[0]).toBeTruthy();
  expect(operations[0]).toBe(operations[1]);
  expect((await change()).writes).toBe(1);
});
test("Edits and a restart respect the gateway retry time and preserve the save operation", async ({
  page,
  origin,
  change,
}) => {
  await open(page, origin);
  await button(page, "Details for Firman").click();
  const attempts: { key: string; at: number }[] = [];
  await page.route("**/plans", async (route) => {
    const request = route.request();
    if (request.method() !== "POST") return route.continue();
    attempts.push({ key: request.headers()["idempotency-key"], at: Date.now() });
    if (attempts.length === 1) return route.fulfill({ status: 429, headers: { "Retry-After": "5" } });
    return route.continue();
  });
  const title = page.getByTestId("card-title");
  const status = page.getByTestId("save-status");
  await title.fill("Bahasan");
  await expect(status).toHaveText(/myPlan will retry at \d\d:\d\d:\d\d WIB\./);
  await expect(button(page, "Try again")).toHaveCount(0);
  await title.fill("Bahasan Minggu pagi");
  await expect(status).toContainText("myPlan will retry");
  await page.context().setOffline(true);
  // Chromium's network override can change onLine without notifying the page.
  await page.evaluate(() => window.dispatchEvent(new Event("offline")));
  await expect(status).toHaveText("Saved on this device only");
  await page.context().setOffline(false);
  await page.reload({ waitUntil: "domcontentloaded" });
  await expect(title).toHaveValue("Bahasan Minggu pagi");
  await expect.poll(() => attempts.length).toBe(3);
  await expect(status).toHaveText("Rundown saved");
  expect(attempts[1].at - attempts[0].at).toBeGreaterThanOrEqual(5000);
  expect(attempts[0].key).toBeTruthy();
  expect(attempts[1].key).toBe(attempts[0].key);
  expect(attempts[2].key).not.toBe(attempts[0].key);
  const result = await change();
  expect(result.writes).toBe(2);
  expect(result.document.segments[1].items[1].placeholder).toBe("Bahasan Minggu pagi");
});
// Older browsers can still contain unfinished work. Keep the original
// localStorage format in the test without booting a second frontend.
async function previousCopy(page: Page, origin: string, type: "form" | "plan", value: object) {
  const { draftKey, epoch } = await (await page.request.get(origin + api)).json();
  const prefix = `myplan:draft:${draftKey}:${type}:`;
  return page.evaluate(
    ({ prefix, value }) => {
      const key = `${prefix}older`;
      localStorage.setItem(key, JSON.stringify({ at: Date.now(), value }));
      sessionStorage.setItem(prefix, key);
      return key;
    },
    { prefix, value: { tab: "rundowns", epoch, pendingToken: "", ...value } },
  );
}

test("An interrupted rundown names its draft. Closing the resumed form clears it before returning", async ({
  page,
  origin,
  change,
}) => {
  await signin(page, origin);
  await page.getByTestId("new-document").click();
  const title = page.getByRole("textbox", { name: "Rundown name" });
  await title.fill("Ibadah Natal");
  // The per-tab pointer is written only after the local transaction commits.
  await page.waitForFunction(() => Object.keys(sessionStorage).some((key) => key.endsWith(":form:form:")));
  await page.reload();
  const notice = page.getByText(/New rundown draft · Ibadah Natal/);
  await expect(notice).toBeVisible();
  await button(page, "Discard draft").click();
  await button(page, "Cancel").click();
  await button(page, "Continue").click();
  await expect(title).toHaveValue("Ibadah Natal");
  await title.fill("Natal keluarga");
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("new-document")).toBeFocused();
  await expect(button(page, "Continue")).toHaveCount(0);
  await page.reload();
  await expect(page.getByTestId("new-document")).toBeVisible();
  await expect(button(page, "Continue")).toHaveCount(0);
  expect((await change()).writes).toBe(0);
});

test("Two PICs using the same device and booth only see their own rundown drafts", async ({
  page,
  origin,
  change,
}) => {
  await change({ secondPic: true });
  const draft = page.getByText(/New rundown draft · Ibadah sore/);
  const home = page.getByTestId("new-document");
  async function signOut() {
    await page.goto(`${origin}/account`);
    await button(page, "Sign out").click();
    await page.getByRole("dialog").getByRole("button", { name: "Sign out", exact: true }).click();
    await expect(page.getByTestId("phone")).toBeVisible();
  }
  await signin(page, origin);
  await home.click();
  await page.getByRole("textbox", { name: "Rundown name" }).fill("Ibadah sore");
  await page.waitForFunction(() => Object.keys(sessionStorage).some((key) => key.endsWith(":form:form:")));
  await page.reload();
  await expect(draft).toBeVisible();
  const first = await (await page.request.get(origin + api)).json();
  await signOut();

  await signin(page, origin, "081299998877");
  await expect(page.getByText(scenario.name, { exact: true }).first()).toBeVisible();
  const second = await (await page.request.get(origin + api)).json();
  expect(second.draftKey).toBeTruthy();
  expect(second.draftKey).not.toBe(first.draftKey);
  await expect(draft).toHaveCount(0);
  await expect(button(page, "Continue")).toHaveCount(0);
  await home.click();
  await expect(page.getByRole("textbox", { name: "Rundown name" })).toHaveValue("");
  await page.keyboard.press("Escape");
  await signOut();

  await signin(page, origin);
  await expect(draft).toBeVisible();
  await button(page, "Continue").click();
  await expect(page.getByRole("textbox", { name: "Rundown name" })).toHaveValue("Ibadah sore");
  expect((await change()).writes).toBe(0);
});

test("Keep the previous Bible setting and only search available translations", async ({
  page,
  origin,
  change,
}) => {
  const tb = { abbreviation: "TB", name: "Terjemahan Baru", books: 66 };
  const bis = { abbreviation: "BIS", name: "Bahasa Indonesia Sehari-hari", books: 66 };
  const kjv = { abbreviation: "KJV", name: "King James Version", books: 66 };
  let translations = [tb, bis, kjv];
  await page.route("**/bibles", (route) => route.fulfill({ json: translations }));
  await page.route("**/scripture", (route) => route.fulfill({ json: { hits: [] } }));
  await open(page, origin);
  await page.evaluate(() => localStorage.setItem("myplan-bible", "BIS"));
  await page.reload();
  const reading = button(page, "Details for Pembacaan Alkitab");
  await reading.click();
  await button(page, "Choose passage").click();
  await expect(button(page, "BIS")).toBeVisible();
  await page.getByRole("textbox", { name: "Reference or words" }).fill("Kasih");
  const search = page.waitForRequest("**/scripture");
  await button(page, "Search Bible").click();
  expect((await search).postDataJSON().bible).toBe("BIS");
  await button(page, "BIS").click();
  await button(page, kjv.name).click();
  await expect(button(page, "KJV")).toBeVisible();

  await page.reload();
  await reading.click();
  await button(page, "Choose passage").click();
  await expect(button(page, "KJV")).toBeVisible();

  translations = [bis, tb];
  await page.reload();
  await expect(reading).toBeVisible();
  await reading.click();
  await button(page, "Choose passage").click();
  await expect(button(page, "TB")).toBeVisible();
  expect(await page.evaluate(() => localStorage.getItem("myplan-bible"))).toBe("KJV");
  expect((await change()).writes).toBe(0);
});

test("Review each change from an older form that did not store original fields", async ({
  page,
  origin,
  change,
}) => {
  const before = await change();
  await open(page, origin);
  const title = "Firman dan pengutusan";
  const { id: document, revision, segments } = before.document;
  const key = await previousCopy(page, origin, "form", {
    document,
    revision,
    segment: segments[1].id,
    form: "section",
    title,
    position: 2,
    timed: true,
    timer: "40:00",
    epoch: undefined,
    pendingToken: undefined,
  });
  await page.setViewportSize({ width: 390, height: 844 });
  await page.reload();
  await button(page, "Continue").click();
  await expect(page.getByText("Form restored. Choose which values to keep.")).toBeVisible();
  const save = button(page, "Save segment");
  await expect(save).toBeDisabled();
  await expect(button(page, "Booth copy, Pelayanan firman")).toBeVisible();
  await expect(button(page, "Booth copy, Off")).toBeVisible();
  await expect(button(page, "My draft, 40 min")).toBeVisible();
  expect((await change()).writes).toBe(before.writes);
  await button(page, `My draft, ${title}`).click();
  await expect(save).toBeDisabled();
  await button(page, "My draft, 40 min").click();
  await expect(save).toBeEnabled();
  await change({ section: { name: "Versi booth" } });
  await expect(button(page, "Booth copy, Versi booth")).toBeVisible();
  await expect(save).toBeDisabled();
  await expect(button(page, "My draft, 40 min")).toHaveCount(0);
  await button(page, `My draft, ${title}`).click();
  await expect(save).toBeEnabled();
  expect((await change()).writes).toBe(before.writes);
  await save.click();
  await expect
    .poll(async () => (await change()).document.segments[1])
    .toMatchObject({ name: title, media: { stageTimerSeconds: 2400 } });
  expect((await change()).writes).toBe(before.writes + 1);
  await expect.poll(() => page.evaluate((k) => localStorage.getItem(k), key)).toBeNull();
});

test("Recover a segment and timer with field history and review only a new conflict", async ({
  page,
  origin,
  change,
}) => {
  const before = await change();
  await open(page, origin);
  const title = "Firman dan pengutusan";
  const { id: document, revision, segments } = before.document;
  const key = await previousCopy(page, origin, "form", {
    document,
    revision,
    form: "section",
    segment: segments[1].id,
    position: 2,
    title,
    timer: "40:00",
    timed: true,
    base: { title: segments[1].name, position: "2", timer: null },
    edited: { title: true, position: false, timer: true },
  });
  await page.setViewportSize({ width: 390, height: 844 });
  await page.reload();
  await button(page, "Continue").click();
  await expect(page.getByText("Form restored on this device")).toBeVisible();
  const save = button(page, "Save segment");
  await expect(save).toBeEnabled();
  await change({ section: { name: "Versi booth" } });
  await expect(page.getByText("Form restored. Choose which values to keep.")).toBeVisible();
  await expect(save).toBeDisabled();
  await expect(button(page, "My draft, 40 min")).toHaveCount(0);
  await button(page, `My draft, ${title}`).click();
  const timer = page.getByRole("switch", { name: "Stage timer" });
  const duration = page.getByRole("textbox", { name: "Timer duration" });
  await expect(timer).toBeChecked();
  await timer.press("Space");
  await expect(timer).toBeFocused();
  await expect(duration).toHaveCount(0);
  await timer.press("Space");
  await expect(timer).toBeInViewport({ ratio: 1 });
  await expect(duration).toHaveValue("40");
  expect((await change()).writes).toBe(before.writes);
  await save.click();
  await expect
    .poll(async () => (await change()).document.segments[1])
    .toMatchObject({ name: title, media: { stageTimerSeconds: 2400 } });
  expect((await change()).writes).toBe(before.writes + 1);
  await expect.poll(() => page.evaluate((k) => localStorage.getItem(k), key)).toBeNull();
  await button(page, `Edit segment ${title}`).click();
  await expect(duration).toHaveValue("40");
});
test("Restore an older unsent edit with the same PIC, card and one confirmed save", async ({
  page,
  origin,
  change,
}) => {
  const before = await change();
  await open(page, origin);
  const title = "Firman untuk jemaat yang belum tersimpan";
  const draft = structuredClone(before.document);
  draft.segments[1].items[1].placeholder = title;
  const key = await previousCopy(page, origin, "plan", {
    base: before.document,
    draft,
    selected: scenario.item,
    pane: "details",
  });
  await page.reload();
  await expect(button(page, "Apply draft")).toBeVisible();
  expect((await change()).writes).toBe(before.writes);
  await button(page, "Apply draft").click();
  await expect(page.getByTestId("card-title")).toHaveValue(title);
  await expect(page.getByTestId("save-status")).toHaveText("Rundown saved");
  await page.reload();
  await expect(button(page, `Details for ${title}`)).toBeVisible();
  await expect(button(page, "Apply draft")).toHaveCount(0);
  expect((await change()).writes).toBe(before.writes + 1);
  expect(await page.evaluate((k) => localStorage.getItem(k), key)).toBeNull();
});

if (process.env.MYPLAN_TEST_UPDATES === "1") {
  test("Rollback preserves an unsent edit, a concurrent note and a session on the same URL", async ({
    page,
    origin,
    change,
  }) => {
    await open(page, origin);
    await page.waitForFunction(() => navigator.serviceWorker.controller?.state === "activated");
    await button(page, "Details for Firman").click();
    const url = page.url();
    const title = "Rencana awal PIC";
    const note = "Periksa mikrofon pembicara terlebih dahulu";
    const scripts = () => page.evaluate(() => Array.from(document.scripts, (s) => s.src).filter(Boolean));
    const current = await scripts();
    expect(current.length).toBeGreaterThan(0);
    await page.route(origin + api, (r) =>
      r.request().method() === "POST" ? r.abort("internetdisconnected") : r.continue(),
    );
    const failed = page.waitForEvent(
      "requestfailed",
      (r) => r.method() === "POST" && r.url() === origin + api,
    );
    await page.getByTestId("card-title").fill(title);
    await failed;
    expect((await change({ baseline: true })).writes).toBe(0);
    expect(await scripts()).toEqual(current);
    await page.reload();
    expect(page.url()).toBe(url);
    expect(await scripts()).not.toEqual(current);
    await expect(page.getByTestId("card-title")).toHaveValue(title);
    await change({ patch: { operatorNote: note } });
    await change({ baseline: false });
    await page.unroute(origin + api);
    await page.reload();
    expect(await scripts()).toEqual(current);
    await expect(page.getByTestId("operator-note")).toHaveValue(note);
    await expect(page.getByTestId("card-title")).toHaveValue(title);
    await expect(page.getByTestId("save-status")).toHaveText("Rundown saved");
    const result = await change();
    expect(result.document.segments[1].items[1]).toMatchObject({ placeholder: title, operatorNote: note });
    expect(result.writes).toBe(1);
  });
  test("A rollback preserves the offline editor and older unreviewed drafts", async ({
    page,
    origin,
    change,
  }) => {
    await open(page, origin);
    await page.waitForFunction(() => navigator.serviceWorker.controller?.state === "activated");
    const key = await previousCopy(page, origin, "plan", { base: scenario.rundown, draft: scenario.rundown });
    await change({ baseline: true });
    await page.reload();
    await expect(button(page, "Apply draft")).toBeVisible();
    // Let the new worker take control without forcing a reload on a PIC.
    await page.goto("about:blank");
    await page.goto(`${origin}/rundowns`);
    await expect(button(page, "Apply draft")).toBeVisible();
    await page.context().setOffline(true);
    await page.reload({ waitUntil: "domcontentloaded" });
    await expect(button(page, "Apply draft")).toBeVisible();
    expect(await page.evaluate((k) => localStorage.getItem(k), key)).toBeTruthy();
    await page.context().setOffline(false);
    await change({ baseline: false });
    await page.goto(`${origin}/rundowns`);
    await expect(button(page, "Apply draft")).toBeVisible();
    expect((await change()).writes).toBe(0);
  });
}
test("Older tabs keep independent drafts, prefer this tab and discard only the reviewed copy", async ({
  origin,
  page,
  change,
}) => {
  await open(page, origin);
  const snapshot = await (await page.request.get(origin + api)).json();
  const prefix = `myplan:draft:${snapshot.draftKey}:plan:`;
  await page.evaluate(
    ({ doc, prefix }) => {
      for (const index of [1, 2]) {
        const draft = structuredClone(doc);
        draft.segments[1].items[1].placeholder = `Draf ${index}`;
        localStorage.setItem(
          prefix + index,
          JSON.stringify({
            at: Date.now() - 3000 + index * 900,
            value: { tab: "rundowns", base: doc, draft, selected: "talk", pane: "details" },
          }),
        );
      }
      sessionStorage.setItem(prefix, `${prefix}1`);
      localStorage.setItem("myplan:draft:other:plan:hidden", localStorage.getItem(`${prefix}2`) || "");
    },
    { doc: snapshot.rundowns[0], prefix },
  );
  await page.reload();
  await expect(page.getByText(/Unsent rundown changes/)).toBeVisible();
  await button(page, "Apply draft").click();
  await expect(page.getByTestId("card-title")).toHaveValue("Draf 1");
  await expect.poll(async () => (await change()).document.segments[1].items[1].placeholder).toBe("Draf 1");
  await expect(page.getByText(/Unsent rundown changes/)).toBeVisible();
  expect(await page.evaluate((k) => !!localStorage.getItem(k), `${prefix}2`)).toBe(true);
  await button(page, "Discard draft").click();
  await page.getByRole("dialog").getByRole("button", { name: "Discard draft", exact: true }).click();
  await expect(button(page, "Apply draft")).toHaveCount(0);
  expect(await page.evaluate((k) => !!localStorage.getItem(k), `${prefix}2`)).toBe(false);
  expect(await page.evaluate(() => !!localStorage.getItem("myplan:draft:other:plan:hidden"))).toBe(true);
});
test("Revoke PIC access before reconnecting and retain unsent work only for the same account", async ({
  page,
  origin,
  change,
}) => {
  await open(page, origin);
  await button(page, "Details for Firman").click();
  const writes: string[] = [];
  page.on("request", (r) => {
    if (r.method() === "POST" && r.url() === origin + api) writes.push(r.url());
  });
  await page.context().setOffline(true);
  await page.getByTestId("card-title").fill("Draf terbatas");
  await expect(page.getByTestId("save-status")).toHaveText("Saved on this device only");
  await change({ access: false });
  await page.context().setOffline(false);
  await expect(page.getByTestId("phone")).toBeVisible();
  expect(writes.length).toBe(0);
  expect((await change()).writes).toBe(0);
  await change({ access: true });
  await page.getByTestId("phone").fill(scenario.phone);
  await page.getByTestId("submit-login").click();
  await page.getByTestId("otp").fill(scenario.otp);
  await page.getByTestId("submit-login").click();
  // A new grant needs fresh consent before the saved local draft can leave this device.
  const accept = button(page, "Agree and continue");
  await expect(accept).toBeVisible();
  expect(writes).toHaveLength(0);
  expect((await change()).writes).toBe(0);
  await accept.click();
  await expect
    .poll(async () => (await change()).document.segments[1].items[1].placeholder)
    .toBe("Draf terbatas");
  expect(writes.length).toBe(1);
});
for (const reason of ["expiry on resume", "sign-out in another tab"]) {
  test(`Offline ${reason} closes the editor and preserves the PIC's draft`, async ({
    page,
    origin,
    change,
  }) => {
    await open(page, origin);
    await button(page, "Details for Firman").click();
    const { expires } = await (await page.request.get(`${origin}/plan/api/me`)).json();
    const title = page.getByTestId("card-title");
    const status = page.getByTestId("save-status");
    await page.route("**/plan/api/**", (route) => route.abort("internetdisconnected"));
    await page.evaluate(() => window.dispatchEvent(new Event("offline")));
    await expect(status).toContainText("Device offline");
    await title.fill("Draf untuk PIC pertama");
    await expect(status).toHaveText("Saved on this device only");
    if (reason === "expiry on resume") {
      await page.clock.setFixedTime(new Date(expires * 1000 + 1));
      await page.evaluate(() => window.dispatchEvent(new Event("pageshow")));
    } else {
      const other = await page.context().newPage();
      await other.goto(`${origin}/account`);
      await button(other, "Sign out").click();
      await other.getByRole("dialog").getByRole("button", { name: "Sign out", exact: true }).click();
      await expect(other.getByTestId("phone")).toBeVisible();
      await other.close();
    }
    await expect(page.getByTestId("phone")).toBeVisible();
    await expect(title).toHaveCount(0);
    expect((await change()).writes).toBe(0);
    await page.unroute("**/plan/api/**");
    if (reason === "expiry on resume") await page.clock.setFixedTime(new Date());
    await page.getByTestId("phone").fill(scenario.phone);
    await page.getByTestId("submit-login").click();
    await page.getByTestId("otp").fill(scenario.otp);
    await page.getByTestId("submit-login").click();
    await expect.poll(async () => (await change()).writes).toBe(1);
    expect((await change()).document.segments[1].items[1].placeholder).toBe("Draf untuk PIC pertama");
  });
}
test("Another editor changes the same field while the review is open", async ({ page, origin, change }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  await button(page, "Details for Firman").click();
  await page.context().setOffline(true);
  await page.getByTestId("card-title").fill("Versi lokal");
  await expect(page.getByRole("dialog").getByTestId("save-status")).toHaveText("Device only");
  await button(page, "Close").click();
  await change({ patch: { placeholder: "Versi booth" } });
  await page.context().setOffline(false);
  await button(page, "Review changes").first().click();
  await button(page, "My draft, Versi lokal").click();
  await expect(button(page, "Save choices")).toBeEnabled();
  await change({ patch: { placeholder: "Versi terbaru" } });
  await expect(button(page, "Booth copy, Versi terbaru")).toBeVisible();
  await expect(button(page, "Save choices")).toBeDisabled();
  await expect(button(page, "My draft, Versi lokal")).toBeFocused();
  await button(page, "My draft, Versi lokal").click();
  await button(page, "Save choices").click();
  await expect(button(page, "Details for Versi lokal")).toBeFocused();
  expect((await change()).document.segments[1].items[1].placeholder).toBe("Versi lokal");
});

test("A queued edit invalidates the last rehearsal before the next snapshot arrives", async ({
  page,
  origin,
  change,
}) => {
  let sending = false;
  let resume!: () => void;
  const paused = new Promise<void>((resolve) => {
    resume = resolve;
  });
  await page.route(origin + api, async (route) => {
    if (route.request().method() !== "GET") {
      sending = true;
      await route.continue();
      return;
    }
    if (sending) await paused;
    const response = await route.fetch();
    const json = await response.json();
    // Give the saved version an identifiable proof. A pending edit keeps
    // the same booth revision until it is actually accepted by the booth.
    if (!json.pending.length)
      Object.assign(json.rehearsals[scenario.document], { total: 1, checked: 1, pages: 37 });
    await route.fulfill({ response, json });
  });
  try {
    await open(page, origin);
    await change({ online: false });
    await expect(page.getByTestId("save-status")).toHaveText("Saved in myPlan");
    await page.getByTestId("readiness").click();
    const checks = page.getByRole("button", { name: /^File checks ·/ });
    await checks.click();
    const rendered = page.getByText("Previews ready · 37");
    await expect(rendered).toBeVisible();
    await page.keyboard.press("Escape");
    await button(page, "Details for Firman").click();
    await page.getByTestId("card-title").fill("Ibadah gabungan");
    await expect(page.getByTestId("save-status")).toHaveText("Saved in myPlan · Waiting for the booth");
    await page.getByTestId("readiness").click();
    await checks.click();
    await expect(rendered).toHaveCount(0);
  } finally {
    resume();
    await page.unrouteAll({ behavior: "wait" });
  }
});

test("Reconnect checks the same revision again after both success and failure", async ({
  page,
  origin,
  change,
}) => {
  let requests = 0;
  await page.route("**/check-files", async (route) => {
    requests++;
    if (requests === 2) await route.fulfill({ status: 409, body: "Connect the booth." });
    else await route.continue();
  });
  await open(page, origin);
  const status = page.getByTestId("save-status");
  await expect.poll(() => requests).toBe(1);
  await expect(status).toHaveText("Rundown saved");
  const headerBottom = await page
    .getByTestId("readiness")
    .evaluate((el) => el.getBoundingClientRect().bottom);
  for (const count of [2, 3]) {
    await change({ online: false });
    await expect(status).toHaveText("Saved in myPlan");
    await expect(page.getByTestId("review-transfer")).toHaveCount(0);
    // A sleeping booth leaves the status under the title, without a separate warning row.
    expect(await status.evaluate((el) => el.getBoundingClientRect().top)).toBeLessThan(headerBottom);
    await change({ online: true });
    await expect(status).toHaveText("Rundown saved");
    await expect.poll(() => requests).toBe(count);
  }
});
