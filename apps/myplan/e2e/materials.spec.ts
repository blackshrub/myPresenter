import { button, expect, open, scenario, test } from "./site";

test("Scrolling reveals slide thumbnails without selecting or fetching the whole deck", async ({
  page,
  origin,
  change,
}) => {
  const deck = "sermon";
  const tiles = Array.from({ length: 40 }, (_, index) => ({ index, page: index + 1, enabled: true }));
  const assets = ["Welcome", "Sermon", "Closing"].map((name) => ({ name, key: name, video: true }));
  const { document } = await change({
    patch: { presentation: { presentationId: deck, name: scenario.card } },
  });
  let inserted = false;
  await page.route("**/materials", (route) => {
    const action = route.request().postDataJSON();
    if (action.action === "insert") {
      expect(action.to).toBe(5);
      inserted = true;
      return route.fulfill({ json: { root: scenario.item, document } });
    }
    const clip = { clip: "intro", name: "Welcome", advance: true };
    return route.fulfill({
      json: {
        root: scenario.item,
        deck,
        deckRevision: "1",
        screens: [{ id: "main" }],
        assets,
        tiles: inserted ? [...tiles.slice(0, 5), clip, ...tiles.slice(5)] : tiles,
      },
    });
  });
  const requested: number[] = [];
  await page.route("**/preview-slide", async (route) => {
    requested.push(route.request().postDataJSON().index);
    await route.fulfill({ contentType: "image/png", path: "assets/formats/pdf.png" });
  });
  await page.setViewportSize({ width: 390, height: 844 });
  await open(page, origin);
  await button(page, "Details for Firman").click();
  await button(page, "Slides and videos").click();
  const slide = (n: number) => button(page, `Slide ${n}, position ${n}`);
  await expect(slide(6)).toBeInViewport();
  await expect(slide(6).locator("img")).toHaveCount(1);
  expect(requested).not.toContain(39);
  await slide(40).scrollIntoViewIfNeeded();
  await expect(slide(40).locator("img")).toHaveCount(1);
  expect(requested).not.toContain(20);
  await expect(slide(1)).toHaveAttribute("aria-pressed", "true");
  await slide(1).scrollIntoViewIfNeeded();
  await expect(slide(1).locator("img")).toHaveCount(1);
  expect(requested.filter((index) => index === 0)).toHaveLength(1);
  await button(page, "Add video").click();
  await button(page, "Welcome").waitFor();
  await slide(18).evaluate((el) => el.scrollIntoView({ block: "start" }));
  await expect(slide(18)).toBeInViewport();
  await expect(slide(18).locator("img")).toHaveCount(1);
  expect((await change()).writes).toBe(0);

  // A clip shifts the position of slide 6 without remounting its source row.
  await button(page, "Welcome").click();
  await button(page, "Insert video after Slide 5, position 5").click();
  const sixth = button(page, "Slide 6, position 7");
  await sixth.evaluate((el) => el.scrollIntoView({ block: "end" }));
  await expect(sixth).toBeInViewport();
  await expect(sixth.locator("img")).toHaveCount(1);
});

test("Select a booth poster while the PC is off and apply only after Live ends", async ({
  page,
  origin,
  change,
}) => {
  await open(page, origin);
  await change({ media: ["Selamat datang"], online: false });
  await expect(page.getByTestId("save-status")).toHaveText("Saved in myPlan");
  await button(page, "Details for Pengumuman").click();
  await button(page, "Choose from booth library").click();
  await button(page, "Selamat datang").press("Enter");
  await expect(button(page, "Cancel selection")).toBeVisible();
  await page.goto("about:blank");
  const live = await change({ live: scenario.document, online: true });
  expect((await change()).writes).toBe(live.writes);
  await change({ live: "" });
  await expect.poll(async () => (await change()).writes).toBe(live.writes + 1);
  const current = await change();
  expect(current.document.segments[1].items?.find((item) => item.id === "announcements")).toMatchObject({
    media: { name: "Selamat datang", standalone: true },
  });
});
