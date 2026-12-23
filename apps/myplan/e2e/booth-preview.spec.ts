import { button, expect, open, scenario, test } from "./site";

test("Read-only song slides use the booth picture and the saved card in playback order", async ({
  page,
  origin,
  change,
}) => {
  await open(page, origin);
  await button(page, "Details for Pujian").click();
  await button(page, "Choose from booth library").click();
  await button(page, "Nyanyian harapan").click();
  await expect(page.getByTestId("save-status")).toHaveText("Rundown saved");
  // No editable lyric document. The booth can still render its saved slides.
  await page.route("**/songs/song", (route) => route.fulfill({ status: 404 }));
  await page.route("**/library/song/preview", async (route) => {
    const response = await route.fetch();
    const song = await response.json();
    const screens = [{ id: "screen", name: "Jemaat", width: 1920, height: 1080 }];
    await route.fulfill({ response, json: { ...song, screens } });
  });
  const requests: unknown[] = [];
  await page.route("**/preview-slide", async (route) => {
    requests.push(route.request().postDataJSON());
    await route.fulfill({ contentType: "image/png", path: "assets/icon.png" });
  });
  await button(page, "Song order").click();
  await button(page, "1. Verse").press("Alt+ArrowDown");
  const sheet = page.getByRole("dialog");
  await expect(sheet.getByTestId("save-status")).toHaveText("Rundown saved");
  const revision = (await change()).document.revision;
  await sheet.getByRole("button", { name: "Preview", exact: true }).click();
  await expect(sheet.getByTestId("lyric-render-source")).toContainText("Jemaat");
  const expected = {
    presentation: "song",
    revision: "1",
    card: { documentId: scenario.document, itemId: "praise", revision },
    screen: "screen",
  };
  expect(requests).toEqual([{ ...expected, index: 1 }]);
  await button(page, "Next slide").click();
  await expect(sheet.getByTestId("lyric-render-source")).toContainText("Jemaat");
  await button(page, "Previous slide").click();
  await expect(sheet.getByTestId("lyric-render-source")).toContainText("Jemaat");
  expect(requests).toEqual([
    { ...expected, index: 1 },
    { ...expected, index: 0 },
  ]);
  await change({ live: scenario.document });
  await expect(sheet.getByTestId("booth-lyric-frame")).toHaveCount(0);
});
