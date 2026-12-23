import { useRef } from "react";
import { View } from "react-native";
import type { PickerProps } from "./picker-types";

// Keep the editable field as the sole tab stop for typing. The adjacent
// button opens the browser's calendar or clock with a real user gesture.
export function Picker({ mode, value, onChoose, trigger }: PickerProps) {
  const field = useRef<HTMLInputElement>(null);
  if (typeof HTMLInputElement === "undefined" || !HTMLInputElement.prototype.showPicker) return null;
  return (
    <View>
      <input
        ref={field}
        type={mode}
        aria-hidden="true"
        tabIndex={-1}
        style={{ position: "absolute", inset: 0, width: "100%", opacity: 0, pointerEvents: "none" }}
        value={value}
        onChange={(event) => onChoose(event.currentTarget.value)}
      />
      {trigger(() => field.current?.showPicker())}
    </View>
  );
}
