import { button, expect, scenario, signin, test } from "./site";

test.use({ pair: true });

test("A short ID survives reload and only a new pairing restores a disconnected device", async ({
  page,
  origin,
  change,
}) => {
  await signin(page, origin);
  const connect = async () => {
    await page.getByTestId("access-id").fill("a2b-c34");
    await page.getByTestId("passcode").fill("0042");
    await button(page, "Connect booth").press("Enter");
    await expect(page.getByRole("button", { name: /^Choose booth, .*Booth online$/ }).first()).toBeVisible();
  };
  await connect();
  await page.reload();
  await expect(page.getByRole("button", { name: /^Choose booth, .*Booth online$/ }).first()).toBeVisible();
  await change({ disconnect: true });
  await expect(page.getByTestId("access-id")).toBeVisible();
  await page.reload();
  await expect(page.getByTestId("access-id")).toBeVisible();
  await connect();
  expect((await change()).writes).toBe(0);
});

test("A long booth name, admin access review and confirmation stay usable at large text", async ({
  page,
  origin,
  change,
}) => {
  await signin(page, origin);
  await page.getByTestId("access-id").fill(scenario.accessId);
  await page.getByTestId("passcode").fill(scenario.passcode);
  await button(page, "Connect booth").click();
  const booth = page.getByRole("button", { name: /^Choose booth,/ }).first();
  await booth.press("Enter");
  await page
    .getByRole("button", { name: /^Rename booth / })
    .first()
    .press("Enter");
  const alias = "Aula utama lantai 3 dan ruangan serbaguna untuk ibadah keluarga GKBJ";
  await page.getByRole("dialog").getByRole("textbox").fill(alias);
  await button(page, "Save name").click();
  await expect(page.getByRole("dialog", { name: "Choose booth" })).toBeVisible();
  await page.reload();
  await page.setViewportSize({ width: 320, height: 640 });
  await page.evaluate(() => {
    document.documentElement.style.fontSize = "23px";
  });
  await expect(booth).toHaveAccessibleName(`Choose booth, ${alias}, Booth online`);
  await change({ online: false });
  await expect(booth).toHaveAccessibleName(`Choose booth, ${alias}, Booth offline`);
  await expect(page.getByText(/^Booth offline\./)).toHaveCount(0);
  await expect(booth).toBeInViewport({ ratio: 1 });
  await expect(booth.locator("svg")).toHaveCount(2);
  for (const icon of await booth.locator("svg").all())
    expect((await icon.boundingBox())?.width).toBeGreaterThanOrEqual(13);
  await change({ online: true });
  await page.getByLabel("Account", { exact: true }).first().click();
  await button(page, "Admin access").click();
  await expect(button(page, "Bahasa Indonesia")).toBeInViewport({ ratio: 1 });
  await page.getByRole("textbox", { name: "Email address" }).fill("admin@example.test");
  await page.getByLabel("Password", { exact: true }).last().fill("test");
  await button(page, "Sign in").click();
  await expect(page.getByText("Superadmin", { exact: true })).toBeVisible();
  await page.getByRole("textbox", { name: "Find a member" }).fill(scenario.member);
  await button(page, "Search").click();
  await button(page, "Revoke access").press("Enter");
  const confirm = page.getByRole("dialog", { name: "Revoke access?" });
  await expect(confirm).toBeVisible();
  await page.keyboard.press("Escape");
  await expect(confirm).toHaveCount(0);
  await expect(button(page, "Revoke access")).toBeFocused();
  await button(page, "Revoke access").click();
  await confirm.getByRole("button", { name: "Revoke access", exact: true }).click();
  await button(page, "Grant access").click();
  await expect(page.getByText(`Access granted to ${scenario.member}.`)).toBeVisible();
  await button(page, "Bahasa Indonesia").press("Enter");
  await expect(page.getByText(`Akses diberikan kepada ${scenario.member}.`)).toBeVisible();
  await button(page, "Keluar").click();
  await expect(button(page, "Masuk")).toBeVisible();
  expect((await change()).writes).toBe(0);
});
