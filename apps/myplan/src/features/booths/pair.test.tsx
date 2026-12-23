import { fireEvent, render, screen } from "@testing-library/react-native";
import { call } from "@/services/api/client";
import scenario from "../../../tests/service.json";
import { Pair, pairSchema } from "./pair";

jest.mock("../auth/session", () => ({ revalidate: jest.fn() }));
jest.mock("@/services/api/client", () => ({ call: jest.fn() }));

test("a six-character access ID selects the matched booth and keeps PIN leading zeroes", async () => {
  const booths = [
    { id: "other", name: "Studio", enabled: true, online: true },
    { id: scenario.accessId, name: scenario.booth, enabled: true, online: true, paired: true },
  ];
  jest.mocked(call).mockResolvedValueOnce(booths);
  const picked = jest.fn();
  await render(<Pair onPair={picked} />);
  await fireEvent.changeText(screen.getByTestId("access-id"), " a2b-c34 ");
  await fireEvent.changeText(screen.getByTestId("passcode"), "0042");
  await fireEvent.press(screen.getByRole("button", { name: "Connect booth" }));
  expect(call).toHaveBeenCalledWith("pair", { body: { accessId: "A2BC34", passcode: "0042" } });
  expect(picked).toHaveBeenCalledWith(booths, scenario.accessId);
});

test("older booths still pair and malformed short credentials stay on the device", () => {
  expect(pairSchema.safeParse(scenario).success).toBe(true);
  for (const [accessId, passcode] of [
    ["A2BC3", "1234"],
    ["A2BC34", "012"],
    ["A2BC34", "12345"],
    ["A2BC34", "00ab"],
  ]) {
    expect(pairSchema.safeParse({ accessId, passcode }).success).toBe(false);
  }
});
