import { button, expect, scenario, test } from "./site";

test("A first launch without a network recovers sign-in when the gateway returns", async ({
  page,
  origin,
}) => {
  let probes = 0;
  let sends = 0;
  page.on("request", (r) => {
    if (r.url().endsWith("/otp/send")) sends++;
  });
  await page.route("**/plan/api/me", (route) =>
    ++probes === 1 ? route.abort("internetdisconnected") : route.continue(),
  );
  await page.goto(origin);
  await expect(button(page, "Try again")).toBeVisible();
  await page.evaluate(() => window.dispatchEvent(new Event("online")));
  const phone = page.getByTestId("phone");
  await expect(phone).toBeVisible();
  await phone.fill(scenario.phone);
  await page.evaluate(() => window.dispatchEvent(new Event("online")));
  await expect(phone).toHaveValue(/812/);
  expect(probes).toBe(2);
  expect(sends).toBe(0);
});

test("Both delivery methods respect the gateway wait for the same +62 number", async ({
  page,
  request,
  origin,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto(origin);
  for (const channel of ["sms", "whatsapp", "sms", "whatsapp"]) {
    const sent = await request.post(`${origin}/plan/api/otp/send`, {
      headers: { Origin: origin },
      data: { phone: scenario.phone, channel },
    });
    expect(sent.status()).toBe(200);
  }
  const phone = page.getByTestId("phone");
  const submit = page.getByTestId("submit-login");
  await phone.fill(scenario.phone.slice(1));
  const denied = page.waitForResponse((r) => r.url().endsWith("/otp/send"));
  await submit.click();
  const response = await denied;
  expect(response.status()).toBe(429);
  const delay = Number(response.headers()["retry-after"]);
  expect(delay).toBeGreaterThan(60);
  await expect(submit).toBeDisabled();
  await expect(page.getByText("Too many code requests for this number.")).toBeVisible();
  await expect(button(page, "Enter code from WhatsApp")).toHaveCount(0);
  const remaining = /Try again in (\d+):(\d\d)/.exec((await submit.textContent()) ?? "");
  expect(Math.abs(Number(remaining?.[1]) * 60 + Number(remaining?.[2]) - delay)).toBeLessThan(3);
  await button(page, "SMS").click();
  await phone.fill(`+62 ${scenario.phone.slice(1)}`);
  await expect(submit).toBeDisabled();
  await phone.fill("081200000002");
  await expect(submit).toBeEnabled();
  await expect(page.getByText("Too many code requests for this number.")).toHaveCount(0);
  await submit.click();
  await expect(page.getByText(/via SMS/)).toBeVisible();
});

test("Changing the delivery method keeps the original code available for that number", async ({
  page,
  origin,
}) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto(origin);
  let sends = 0;
  page.on("request", (r) => {
    if (r.url().endsWith("/otp/send")) sends++;
  });
  const phone = page.getByTestId("phone");
  const submit = page.getByTestId("submit-login");
  const code = page.getByTestId("otp");
  const resume = button(page, "Enter code from WhatsApp");
  const sending = Promise.withResolvers<void>();
  await page.route("**/plan/api/otp/send", async (route) => {
    await sending.promise;
    await route.continue();
  });
  await phone.fill(scenario.phone);
  await submit.click();
  try {
    await expect(submit).toHaveAccessibleName("Sending code…");
    await expect(submit).toHaveAttribute("aria-busy", "true");
    await expect(submit).toBeDisabled();
  } finally {
    sending.resolve();
  }
  await expect(code).toBeFocused();
  await expect(code).toHaveValue("");
  await code.fill("12");
  await button(page, "Change number or delivery method").click();
  await expect(phone).toBeFocused();
  await expect(phone).toHaveValue(scenario.phone.slice(1));
  await button(page, "SMS").click();
  await expect(submit).toBeDisabled();
  await phone.fill("081200000002");
  await expect(resume).toHaveCount(0);
  await phone.fill(`+62 ${scenario.phone.slice(1)}`);
  await resume.press("Enter");
  await expect(code).toBeFocused();
  await expect(code).toHaveValue("");
  await expect(page.getByText(/via WhatsApp/)).toBeVisible();
  await code.fill(scenario.otp);
  await submit.click();
  await expect(page.getByText(scenario.name, { exact: true }).first()).toBeVisible();
  expect(sends).toBe(1);
});
