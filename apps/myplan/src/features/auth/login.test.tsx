import { fireEvent, render, screen } from "@testing-library/react-native";
import { call } from "@/services/api/client";
import scenario from "../../../tests/service.json";
import { Login, phoneSchema } from "./login";

jest.mock("expo-router", () => ({ useRouter: () => ({ push: jest.fn() }) }));
jest.mock("@/services/api/client", () => ({ call: jest.fn() }));

test("myPlan sign-in uses the same label, validation and radius", async () => {
  const api = jest.mocked(call);
  api.mockResolvedValueOnce({ sent: true }).mockResolvedValueOnce({ name: scenario.member });
  const signedIn = jest.fn();
  await render(<Login onSignIn={signedIn} />);
  const action = screen.getByRole("button", { name: scenario.label });
  expect(action).toHaveStyle({ borderRadius: scenario.buttonRadius, minHeight: scenario.buttonHeight });
  const phone = screen.getByLabelText("Phone number, Indonesia +62");
  // A non-default return key adds a second submit button above iOS number pads.
  expect(phone.props.returnKeyType ?? "default").toBe("default");
  await fireEvent.changeText(phone, "12345678");
  await fireEvent.press(action);
  expect(await screen.findByText(scenario.invalidPhone)).toBeTruthy();
  expect(api).not.toHaveBeenCalled();
  expect(phoneSchema.safeParse("+62 812-1234-5678").success).toBe(true);
  expect(screen.getByText("+62", { includeHiddenElements: true })).toBeOnTheScreen();
  await fireEvent.changeText(phone, scenario.phone.slice(1));
  await fireEvent.press(action);
  const otp = await screen.findByLabelText("Verification code");
  expect(otp.props.returnKeyType ?? "default").toBe("default");
  await fireEvent.changeText(otp, scenario.otp);
  await fireEvent.press(screen.getByRole("button", { name: "Sign in" }));
  expect(signedIn).toHaveBeenCalledWith({ name: scenario.member });
});

test.each(["sms", "whatsapp"] as const)("OTP via %s shows the actual delivery channel", async (channel) => {
  const api = jest.mocked(call);
  api.mockReset();
  api.mockResolvedValueOnce({ sent: true, channel: "sms" });
  await render(<Login onSignIn={jest.fn()} />);
  await fireEvent.changeText(screen.getByLabelText("Phone number, Indonesia +62"), scenario.phone);
  await fireEvent.press(screen.getByRole("button", { name: channel === "sms" ? "SMS" : "WhatsApp" }));
  await fireEvent.press(screen.getByRole("button", { name: scenario.label }));
  expect(
    await screen.findByText(`Enter the code sent via SMS to ${scenario.phone.replace(/^0/, "+62")}.`),
  ).toBeOnTheScreen();
  expect(api).toHaveBeenCalledTimes(1);
  expect(api).toHaveBeenCalledWith("authenticate", {
    path: { stage: "send" },
    body: { phone: scenario.phone.replace(/^0/, "+62"), channel },
  });
  await fireEvent.press(screen.getByRole("button", { name: "Change number or delivery method" }));
  await fireEvent.press(screen.getByRole("button", { name: "WhatsApp" }));
  expect(screen.getByTestId("submit-login")).toBeDisabled();
  await fireEvent.changeText(
    screen.getByLabelText("Phone number, Indonesia +62"),
    scenario.phone.replace(/^0/, "+62"),
  );
  expect(screen.getByTestId("submit-login")).toBeDisabled();
  await fireEvent.press(screen.getByRole("button", { name: "Enter code from SMS" }));
  expect(
    await screen.findByText(`Enter the code sent via SMS to ${scenario.phone.replace(/^0/, "+62")}.`),
  ).toBeOnTheScreen();
  expect(api).toHaveBeenCalledTimes(1);
  await fireEvent.press(screen.getByRole("button", { name: "Change number or delivery method" }));
  await fireEvent.changeText(screen.getByLabelText("Phone number, Indonesia +62"), "081200000002");
  expect(screen.getByTestId("submit-login")).toBeEnabled();
  expect(screen.queryByRole("button", { name: "Enter code from SMS" })).toBeNull();
});

test.each(["81200000001", "081200000001", "62 812 0000 0001", "+62 (0)812-0000-0001"])(
  "normalizes %s to a single country prefix",
  (phone) => {
    expect(phoneSchema.parse(phone)).toBe("+6281200000001");
  },
);
test("does not send incomplete or foreign phone numbers", () => {
  for (const phone of ["+62", "80001", "+65 8123 4567", "62812A12345678", "62812123456789123"])
    expect(phoneSchema.safeParse(phone).success).toBe(false);
});
