import { type GestureResponderEvent, TextInput } from "react-native";

// ScrollView only dismisses a visible software keyboard. A hardware keyboard
// leaves the field focused. Observe taps without taking over the responder.
let tap:
  | { field: NonNullable<ReturnType<typeof TextInput.State.currentlyFocusedInput>>; x: number; y: number }
  | undefined;
function cancelTap() {
  tap = undefined;
}
export const outsideFieldTaps = {
  onTouchStart(event: GestureResponderEvent) {
    const field = TextInput.State.currentlyFocusedInput();
    const { pageX, pageY, touches } = event.nativeEvent;
    tap = field && touches.length === 1 && event.target !== field ? { field, x: pageX, y: pageY } : undefined;
  },
  onTouchMove({ nativeEvent: e }: GestureResponderEvent) {
    if (tap && Math.hypot(e.pageX - tap.x, e.pageY - tap.y) > 8) cancelTap();
  },
  onTouchCancel: cancelTap,
  onTouchEnd() {
    const field = tap?.field;
    cancelTap();
    if (field && TextInput.State.currentlyFocusedInput() === field) field.blur();
  },
};

// Native navigation and the sheet controller restore accessibility focus.
// A background refresh must not summon the software keyboard.
export function focusAction(_testID: string, _force = false, _revealFrom?: string) {}
export function restorePanel() {}
