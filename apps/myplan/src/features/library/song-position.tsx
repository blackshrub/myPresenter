import { View } from "react-native";
import { Text } from "@/components/controls";
import { useLayout } from "@/components/layout";
import { color } from "@/theme/tokens";

export function SongPosition({
  value,
  active = false,
  size: fixed,
}: {
  value: number;
  active?: boolean;
  size?: number;
}) {
  const { scale } = useLayout();
  const size = fixed ?? Math.round((value > 99 ? 30 : 24) * scale);
  return (
    <View
      style={{
        minHeight: size,
        minWidth: size,
        borderWidth: 1,
        borderColor: active ? color.brand : color.edge,
        backgroundColor: fixed ? (active ? color.brand : color.page) : undefined,
        borderRadius: size / 2,
        alignItems: "center",
        justifyContent: "center",
      }}
    >
      <Text
        variant="caption"
        tone={active ? (fixed ? color.page : color.brand) : color.muted}
        style={{ fontVariant: ["tabular-nums"] }}
      >
        {value}
      </Text>
    </View>
  );
}
