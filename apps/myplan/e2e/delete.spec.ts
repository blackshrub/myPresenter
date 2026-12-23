import { button, expect, open, scenario, test } from "./site";

test("A PIC deletes a rundown made by mistake, and asks the operator for any other", async ({
  page,
  origin,
  change,
}) => {
  await open(page, origin);
  await button(page, "More actions").click();
  await expect(button(page, "Delete rundown")).toHaveCount(0);
  await button(page, "Ask to delete").click();
  const question = page.getByRole("dialog", { name: "Ask the operator to delete?" });
  await expect(question).toContainText("stays at the booth until the operator decides");
  await question.getByRole("button", { name: "Cancel" }).click();
  expect((await change()).document).not.toHaveProperty("deleteRequestedBy");

  await button(page, "More actions").click();
  await button(page, "Ask to delete").click();
  await question.getByRole("button", { name: "Ask to delete" }).click();
  const notice = page.getByText(`${scenario.member} asked the operator to delete this rundown.`);
  await expect(notice).toBeVisible();
  await expect
    .poll(async () => (await change()).document)
    .toMatchObject({ deleteRequestedBy: scenario.member });
  await button(page, "More actions").click();
  await expect(button(page, "Print and export")).toBeVisible();
  await expect(button(page, "Ask to delete")).toHaveCount(0);
  await page.keyboard.press("Escape");
  await button(page, "Cancel request").click();
  await expect(notice).toHaveCount(0);
  await expect
    .poll(async () => JSON.stringify((await change()).document))
    .not.toContain(`"deleteRequestedBy":"${scenario.member}"`);

  await button(page, "Back to rundowns").click();
  await page.getByTestId("new-document").click();
  await page.getByRole("textbox", { name: "Rundown name" }).fill("Salah tanggal");
  await button(page, "Create").click();
  await expect(page.getByTestId("save-status").first()).toHaveText("Rundown saved");
  await button(page, "More actions").click();
  await button(page, "Delete rundown").click();
  await page
    .getByRole("dialog", { name: "Delete this rundown?" })
    .getByRole("button", { name: "Delete rundown" })
    .click();
  await expect(page.getByTestId("plans-header")).toBeVisible();
  await expect(page.getByText("Salah tanggal")).toHaveCount(0);
  await expect(page.getByText(scenario.name, { exact: true }).first()).toBeVisible();
});
