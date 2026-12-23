import { useEffect } from "react";
import { View } from "react-native";
import Animated, { Easing, useAnimatedStyle, useSharedValue, withTiming } from "react-native-reanimated";
import { useDisplay } from "@/theme/display";
import { color, motion } from "@/theme/tokens";

// Keep the leading edge anchored. Only confirmed values move the fill.
export function Progress({
  value,
  label,
  tint = color.ink,
  thin = false,
}: {
  value: number;
  label?: string;
  tint?: string;
  thin?: boolean;
}) {
  const height = thin ? 3 : 6;
  const fraction = Math.min(Math.max(0, value / 100), 1);
  const progress = useSharedValue(fraction);
  const { reduced } = useDisplay();
  useEffect(() => {
    progress.value = reduced
      ? fraction
      : withTiming(fraction, { duration: motion.transition, easing: Easing.out(Easing.cubic) });
  }, [fraction, progress, reduced]);
  const fill = useAnimatedStyle(() => ({ transform: [{ scaleX: progress.value }] }));
  return (
    <View
      accessible={!!label}
      accessibilityRole={label ? "progressbar" : undefined}
      accessibilityLabel={label}
      aria-valuemin={label ? 0 : undefined}
      aria-valuemax={label ? 100 : undefined}
      aria-valuenow={label ? value : undefined}
      accessibilityValue={label ? { min: 0, max: 100, now: value } : undefined}
      style={{
        height,
        alignSelf: "stretch",
        backgroundColor: color.line,
        borderRadius: height,
        overflow: "hidden",
      }}
    >
      <Animated.View style={[{ height, backgroundColor: tint, transformOrigin: "left center" }, fill]} />
    </View>
  );
}
