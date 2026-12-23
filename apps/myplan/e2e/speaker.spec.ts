import { button, expect, open, scenario, test } from "./site";

test("A pending confirmation cannot disable a replacement speaker link", async ({ page, origin }) => {
  await open(page, origin);
  await button(page, "Details for Firman").click();
  await button(page, "Speaker link").click();
  const created = page.waitForResponse(
    (r) => r.url().endsWith("/speaker") && r.request().method() === "POST",
  );
  await button(page, "Create and copy link").click();
  const response = await created;
  const { code } = await response.json();
  await button(page, "Disable speaker link").click();
  await expect(button(page, "Disable link")).toBeVisible();

  // Another organiser replaces the invitation while this PIC is deciding.
  const remove = await page.request.delete(response.url(), { headers: { Origin: origin, "If-Match": code } });
  expect(remove.ok()).toBe(true);
  const { url } = await (await page.request.post(response.url(), { headers: { Origin: origin } })).json();
  await expect(page.getByText(url, { exact: true })).toBeVisible();
  await expect(button(page, "Disable link")).toHaveCount(0);
  await button(page, "Disable speaker link").click();
  await button(page, "Disable link").click();
  await expect(button(page, "Create and copy link")).toBeEnabled();
  await expect(page.getByText(url, { exact: true })).toHaveCount(0);
});

test("An anonymous speaker keeps one URL and the PIC can share its QR again during Live", async ({
  page,
  browser,
  origin,
  change,
}) => {
  await page.context().grantPermissions(["clipboard-read", "clipboard-write"], { origin });
  await open(page, origin);
  await button(page, "Details for Firman").click();
  await button(page, "Speaker link").click();
  let mutations = 0;
  page.on("request", (req) => {
    if (req.url().endsWith("/speaker") && req.method() !== "GET") mutations++;
  });
  const response = page.waitForResponse(
    (r) => r.url().endsWith("/speaker") && r.request().method() === "POST",
  );
  await expect(page.getByRole("dialog").getByText(scenario.card, { exact: true })).toBeVisible();
  await button(page, "Create and copy link").click();
  const { code, url } = await (await response).json();
  expect(code).toMatch(/^[a-z]\d{3}$/);
  expect(url).toBe(`${origin}/${code}`);
  const qr = page.getByRole("img", { name: "QR code for the speaker link" });
  await expect(qr).toBeVisible();
  await expect(page.getByText(url, { exact: true })).toBeVisible();
  await button(page, "Disable speaker link").press("Enter");
  await expect(page.getByText("Disable this speaker link?", { exact: true })).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(qr).toBeVisible();

  // A separate context must not inherit the organiser's login.
  const guest = await browser.newPage({ locale: "id-ID", viewport: { width: 390, height: 760 } });
  try {
    await guest.goto(url);
    const chooser = guest.waitForEvent("filechooser");
    await guest.locator("#gfile").click();
    await (await chooser).setFiles(`tests/${scenario.file}`);
    await guest.locator("#gmore").click();
    await guest.locator("#gminutes").fill("40");
    await guest.locator("#gfinish").click();
    await button(page, "Set Stage timer to 40 min").click();
    await expect
      .poll(async () => (await change()).document.segments[1])
      .toMatchObject({ media: { stageTimerSeconds: 2400 } });
    await change({ live: scenario.document });
    await expect(guest.locator("#gstandbyTitle")).toBeVisible();
    await expect(guest.locator("#greplace")).toBeHidden();
    await expect(page.getByText("Live · Editing locked").first()).toBeVisible();
    await page.reload();
    await button(page, "Speaker link").click();
    await expect(qr).toBeVisible();
    await expect(page.getByText(url, { exact: true })).toBeVisible();
    await expect(button(page, "Disable speaker link")).toHaveCount(0);
    await page.bringToFront();
    await page.evaluate(() => navigator.clipboard.writeText(""));
    await button(page, "Copy speaker link").click();
    await expect(button(page, "Link copied")).toBeVisible();
    expect(await page.evaluate(() => navigator.clipboard.readText())).toBe(url);
    expect(mutations).toBe(1);
    expect(guest.url()).toBe(url);
    expect((await change()).writes).toBe(1);
  } finally {
    await guest.close();
  }
});
