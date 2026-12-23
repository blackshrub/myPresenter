import type { Page } from "@playwright/test";
import { api, button, expect, open, scenario, test } from "./site";

// Let the booth write the change, but keep its reply out of the editor.
async function holdSave(page: Page, origin: string, run: () => Promise<void>) {
  const ack = Promise.withResolvers<void>();
  let held = false;
  await page.route(origin + api, async (route) => {
    if (route.request().method() !== "POST" || held) return route.continue();
    held = true;
    const response = await route.fetch();
    await ack.promise;
    await route.fulfill({ response });
  });
  try {
    await run();
    expect(held).toBe(true);
  } finally {
    ack.resolve();
  }
}

for (const reduced of [false, true]) {
  test(`Move by pointer and keyboard, cancel with Escape and keep the order after Ctrl+Z (reduced motion: ${reduced})`, async ({
    page,
    origin,
    change,
  }) => {
    await page.emulateMedia({ reducedMotion: reduced ? "reduce" : "no-preference" });
    await page.setViewportSize({ width: reduced ? 320 : 390, height: 844 });
    await open(page, origin);
    if (reduced)
      await page.evaluate(() => {
        document.documentElement.style.fontSize = "23px";
      });
    const drag = page.getByTestId("drag-welcome");
    const dest = page.getByTestId("drag-prayer");
    const order = async () => (await change()).document.segments[0].items.map((i) => i.id);
    const before = ["welcome", "praise", "prayer"];
    const after = ["praise", "prayer", "welcome"];
    const mouse = page.mouse;
    const start = async () => {
      await expect(drag).toBeInViewport();
      const a = await drag.boundingBox();
      const b = await dest.boundingBox();
      if (!a || !b) throw Error("Missing handle");
      await mouse.move(a.x + 20, a.y + 20);
      await mouse.down();
      await mouse.move(a.x + 20, a.y + 35, { steps: 4 });
      await mouse.move(b.x + 20, b.y + 33, { steps: 10 });
      const top = async () => Math.round((await drag.boundingBox())?.y ?? 0);
      if (reduced) expect(Math.abs((await top()) - a.y)).toBeLessThan(2);
      else await expect.poll(top).toBeGreaterThan(b.y - 8);
      // Check actual painted hit testing. A translated but clipped cell has
      // a bounding box and could otherwise pass with invisible content.
      await expect
        .poll(() =>
          drag.evaluate((el) => {
            const box = el.getBoundingClientRect();
            return document.elementsFromPoint(box.x + 20, box.y + 20).some((n) => el === n || el.contains(n));
          }),
        )
        .toBe(true);
    };
    await start();
    await page.keyboard.press("Escape");
    await mouse.up();
    await expect(page.getByTestId("save-status")).toHaveText("Saved");
    expect(await order()).toEqual(before);
    await holdSave(page, origin, async () => {
      await start();
      const header = page.getByTestId("editor-header");
      await header.evaluate((el) => {
        const initial = el.getBoundingClientRect().height;
        new ResizeObserver(() => {
          if (Math.abs(el.getBoundingClientRect().height - initial) > 1)
            el.setAttribute("data-jumped", "true");
        }).observe(el);
      });
      await mouse.up();
      await expect.poll(order).toEqual(after);
      await expect(header).not.toHaveAttribute("data-jumped", "true");
      await page.keyboard.press("Control+z");
      expect((await change()).writes).toBe(1);
    });
    await expect(page.getByTestId("save-status")).toHaveText("Saved");
    await expect(button(page, "Undo")).toHaveCount(0);
    expect(await order()).toEqual(after);
    await page.getByTestId("readiness").click();
    await expect(button(page, "09:00 · Pujian · Choose a song")).toBeVisible();
    await page.keyboard.press("Escape");
    await expect(page.getByTestId("readiness")).toBeFocused();
    const select = button(page, "Details for Selamat datang");
    await select.press("Enter");
    await button(page, "Card actions").press("Enter");
    await button(page, "Move card").press("Enter");
    await button(page, "First in Pembukaan").press("Enter");
    await expect(select).toBeFocused();
    await expect.poll(order).toEqual(before);
    expect((await change()).writes).toBe(2);
  });
}

for (const early of [true, false]) {
  test(`Correct a second edit ${early ? "before" : "after"} the first save replies`, async ({
    page,
    origin,
    change,
  }) => {
    await open(page, origin);
    await button(page, "Details for Firman").click();
    const correct = async () => {
      await button(page, "Edit segment Nama kedua").click();
      await page.getByRole("textbox", { name: "Segment name" }).fill("Pembahasan");
      await button(page, "Save segment").click();
    };
    const saved = page.getByTestId("save-status");
    await holdSave(page, origin, async () => {
      await page.getByTestId("card-title").fill("Judul pertama");
      await expect.poll(async () => (await change()).writes).toBe(1);
      await button(page, "Edit segment Pelayanan firman").click();
      await page.getByRole("textbox", { name: "Segment name" }).fill("Nama kedua");
      await button(page, "Save segment").click();
      await expect(button(page, "Edit segment Nama kedua")).toBeVisible();
      if (early) await correct();
    });
    await expect(saved).toHaveText("Rundown saved");
    if (!early) {
      await correct();
      await expect.poll(async () => (await change()).writes).toBe(3);
      await expect(saved).toHaveText("Rundown saved");
    }
    await expect(button(page, "Edit segment Pembahasan")).toBeVisible();
    const { document, writes } = await change();
    expect(writes).toBe(early ? 2 : 3);
    expect(document.segments[1].name).toBe("Pembahasan");
    expect(document.segments[1].items[1].placeholder).toBe("Judul pertama");
  });
}

for (const interruption of ["Live", "another revision"]) {
  test(`Ctrl+Z never overwrites a change after ${interruption}`, async ({ page, origin, change }) => {
    await open(page, origin);
    const mine = "Nama pilihan PIC";
    const other = "Nama dari operator";
    const undo = button(page, "Undo");
    await holdSave(page, origin, async () => {
      await button(page, "Edit segment Pelayanan firman").click();
      await page.getByRole("textbox", { name: "Segment name" }).fill(mine);
      await button(page, "Save segment").click();
      await expect.poll(async () => (await change()).writes).toBe(1);
      await expect(undo).toHaveCount(0);
      await page.keyboard.press("Control+z");
      if (interruption === "Live") {
        await change({ live: scenario.document });
        await expect(button(page, "Add segment")).toHaveCount(0);
        await change({ live: "" });
        await expect(button(page, "Add segment")).toBeVisible();
      } else {
        const next = page.waitForResponse(
          async (reply) =>
            reply.url() === origin + api &&
            reply.request().method() === "GET" &&
            (await reply.text()).includes(other),
        );
        await change({ section: { name: other } });
        await next;
      }
    });
    await expect(page.getByTestId("save-status")).toHaveText("Rundown saved");
    const title = interruption === "Live" ? mine : other;
    await expect(button(page, `Edit segment ${title}`)).toBeVisible();
    await expect(undo).toHaveCount(0);
    expect((await change()).writes).toBe(1);
  });
}

test("Keyboard edits use autosave, revert just one value and respect Live", async ({
  page,
  origin,
  change,
}) => {
  await page.setViewportSize({ width: 1366, height: 768 });
  await open(page, origin);
  const row = button(page, "Details for Selamat datang");
  const field = page.getByTestId("edit-in-place");
  const read = async () => (await change()).document.segments[0].items[0];
  await expect(row).toHaveAttribute("aria-keyshortcuts", /F2/);
  await row.press("F2");
  await expect(field).toBeFocused();
  await field.fill("Selamat pagi");
  await field.press("Control+s");
  await expect.poll(async () => (await read()).placeholder).toEqual("Selamat pagi");
  await field.press("Escape");
  await expect(row).toBeFocused();
  await expect.poll(async () => (await read()).placeholder).toEqual("Selamat datang");

  const estimate = page.getByTestId("end-estimate").first();
  await expect(estimate).toHaveText("Ends 09:55 · 20 min to spare");
  const duration = page.getByTestId("time-welcome");
  await duration.click();
  await expect(field).toHaveAccessibleName("Duration in minutes");
  await expect(field).toHaveAttribute("inputmode", "numeric");
  await expect(field).toHaveValue("2");
  await field.fill("");
  await expect(estimate).toHaveText("1 card needs a duration");
  await field.fill("22");
  await expect(estimate).toHaveText("Ends 10:15 · On target");
  await field.fill("3");
  await expect(estimate).toHaveText("Ends 09:56 · 19 min to spare");
  await expect.poll(async () => (await read()).durationSeconds).toEqual(180);
  await field.fill("4:30");
  await field.press("Enter");
  await expect(field).toBeFocused();
  await expect(field).toHaveAttribute("aria-invalid", "true");
  await expect.poll(async () => (await read()).durationSeconds).toEqual(120);
  await field.fill("90");
  await expect(estimate).toHaveText("Ends 11:23 · 68 min over target");
  await field.press("Enter");
  await expect(duration).toBeFocused();
  await expect(duration).toContainText("90 min");
  await expect.poll(async () => (await read()).durationSeconds).toEqual(5400);
  await duration.click();
  await expect(field).toHaveValue("90");
  await field.press("Escape");
  // A later booth edit supersedes the completed save even if focus never moved.
  await button(page, "Details for Firman").press("F2");
  await field.fill("Perubahan PIC");
  await field.press("Control+s");
  await expect
    .poll(async () => (await change()).document.segments[1].items[1].placeholder)
    .toBe("Perubahan PIC");
  await expect(page.getByTestId("save-status")).toHaveText("Rundown saved");
  await change({ patch: { placeholder: "Pengganti dari booth" } });
  await expect(field).toHaveValue("Pengganti dari booth");
  await field.press("Escape");
  await expect(button(page, "Details for Pengganti dari booth")).toBeFocused();

  await row.press("Control+p");
  await expect(page.getByTestId("print-preview")).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(page.getByRole("dialog")).toHaveCount(0);

  const last = button(page, "Details for Doa bersama");
  await last.press("Alt+ArrowDown");
  await expect(last).toBeFocused();
  await expect.poll(async () => (await change()).document.segments[1].items[0].id).toEqual("prayer");
  await page.keyboard.press("Alt+ArrowUp");
  await expect.poll(async () => (await change()).document.segments[0].items.at(-1)?.id).toEqual("prayer");
  await expect(last).toBeFocused();
  await page.keyboard.press("Escape");
  await expect(page.getByTestId("card-title")).toHaveCount(0);

  expect((await change()).document.segments[1].items[1].placeholder).toBe("Pengganti dari booth");
  await change({ live: scenario.document });
  await expect(duration).toHaveCount(0);
  const before = await change();
  await row.press("F2");
  await row.press("Alt+ArrowDown");
  await expect(field).toHaveCount(0);
  await expect(row).not.toHaveAttribute("aria-keyshortcuts");
  await expect(page.getByTestId("chosen-card")).toHaveCount(0);
  expect((await change()).writes).toBe(before.writes);
});

test("Planning in minutes preserves older booth timings until the PIC changes them", async ({
  page,
  origin,
  change,
}) => {
  await change({ patch: { durationSeconds: 270 }, section: { media: { stageTimerSeconds: 75 } } });
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  const timing = page.getByTestId("time-talk");
  await expect(timing).toContainText("≈5 min");
  await timing.click();
  const quick = page.getByTestId("edit-in-place");
  await quick.press("Enter");
  await expect(timing).toBeFocused();
  await button(page, "Edit segment Pelayanan firman").click();
  const timer = page.getByRole("textbox", { name: "Timer duration in minutes" });
  await expect(timer).toHaveValue("≈1");
  await page.getByRole("textbox", { name: "Segment name" }).fill("Firman");
  await button(page, "Save segment").click();
  const section = async () => (await change()).document.segments[1];
  await expect.poll(section).toMatchObject({ name: "Firman", media: { stageTimerSeconds: 75 } });
  expect((await section()).items.find((i) => i.id === scenario.item)?.durationSeconds).toEqual(270);
  await button(page, "Add card to Firman").click();
  await button(page, "Presentation").click();
  await page.getByTestId("new-card-title").fill("Closing");
  await button(page, "Duration and operator note").click();
  const value = page.getByRole("textbox", { name: "Duration in minutes" });
  for (const text of ["0", "1.5", "1441", "4:30"]) {
    await value.fill(text);
    await expect(page.getByTestId("insert")).toBeDisabled();
  }
  await value.fill("1");
  await page.getByTestId("insert").click();
  await expect
    .poll(async () => (await section()).items.at(-1))
    .toMatchObject({ placeholder: "Closing", durationSeconds: 60 });
  await expect(page.getByTestId("duration")).toHaveValue("1");
});

test("Place a segment by the name of the one before it", async ({ page, origin, change }) => {
  await open(page, origin);
  const names = async () => (await change()).document.segments.map(({ name }) => name);
  expect(await names()).toEqual(["Pembukaan", "Pelayanan firman"]);
  await button(page, "Edit segment Pembukaan").click();
  await button(page, "Segment position, First segment").click();
  await button(page, "After Pelayanan firman").click();
  await expect(button(page, "Segment position, After Pelayanan firman")).toHaveAttribute(
    "aria-expanded",
    "false",
  );
  await button(page, "Save segment").click();
  await expect.poll(names).toEqual(["Pelayanan firman", "Pembukaan"]);
});
