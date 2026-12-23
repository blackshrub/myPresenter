import { View } from "react-native";
import { color, radius } from "@/theme/tokens";
import { Button } from "./controls";
import { useSelection } from "./motion";
export function Choices<K extends string>({
  options,
  value,
  onChange,
  label,
  disabled,
  fill = false,
  underline = false,
}: {
  options: readonly { id: K; label: string }[];
  value: K;
  onChange: (k: K) => void;
  label: string;
  disabled?: boolean;
  fill?: boolean;
  underline?: boolean;
}) {
  const { marker, measure } = useSelection(value, underline);
  return (
    <View
      accessibilityLabel={label}
      style={{
        flexDirection: "row",
        alignSelf: fill ? "stretch" : "flex-start",
        flexGrow: fill ? 1 : 0,
        flexWrap: "wrap",
        maxWidth: "100%",
        flexShrink: 1,
        backgroundColor: color.hover,
        padding: 3,
        borderRadius: radius.control + 3,
        gap: 1,
        ...(underline
          ? {
              padding: 0,
              borderRadius: 0,
              backgroundColor: color.page,
              borderBottomWidth: 1,
              borderColor: color.line,
            }
          : {}),
      }}
    >
      {marker}
      {options.map((option) => (
        <Button
          key={option.id}
          label={option.label}
          onLayout={(e) => measure(option.id, e.nativeEvent.layout)}
          small
          selected={option.id === value}
          tone="quiet"
          disabled={disabled}
          style={{
            maxWidth: "100%",
            ...(underline
              ? {
                  minHeight: 44,
                  minWidth: "30%" as const,
                  paddingHorizontal: 2,
                  backgroundColor: "transparent",
                }
              : {}),
            ...(fill ? { flexGrow: 1 } : {}),
            ...(!underline && option.id === value
              ? { backgroundColor: marker ? "transparent" : "white" }
              : {}),
          }}
          onPress={() => onChange(option.id)}
        />
      ))}
    </View>
  );
}
