import { createContext, type RefObject, useEffect } from "react";
import { View } from "react-native";
import Animated, {
  interpolate,
  type SharedValue,
  useAnimatedStyle,
  useFrameCallback,
  useSharedValue,
} from "react-native-reanimated";
import Svg, { Path } from "react-native-svg";
import { useDisplay } from "@/theme/display";
import { color } from "@/theme/tokens";

export const LaunchTarget = createContext<RefObject<React.ComponentRef<typeof View> | null> | null>(null);

export function ease(t: number) {
  "worklet";
  return 1 - (1 - Math.max(0, Math.min(t, 1))) ** 3;
}

// The three rows and the cue follow the 40-unit drawing in myplan-mark.svg.
type Drawing = { time: SharedValue<number>; size: number; ink: string; busy?: boolean };
function Stroke({ time, size, ink, busy, line }: Drawing & { line: number }) {
  const unit = size / 40;
  const stroke = useAnimatedStyle(() => {
    const idle = busy
      ? Math.min(1, Math.abs(time.value - line))
      : ease(time.value / 135) - ease((time.value - 142 - line * 80) / 285);
    return {
      transformOrigin: "left center",
      opacity: 1 - (busy ? 0.58 : 0.93) * idle,
      transform: [{ scaleX: 1 - (busy ? 0.26 : 0.87) * idle }],
    };
  });
  return (
    <Animated.View
      style={[
        {
          position: "absolute",
          left: 14.75 * unit,
          top: (10.75 + line * 8) * unit,
          width: (line === 2 ? 11.5 : 15.5) * unit,
          height: Math.max(1.6, 2.5 * unit),
          borderRadius: unit * 1.5,
          backgroundColor: ink,
        },
        stroke,
      ]}
    />
  );
}

export function PlanSymbol(props: Drawing) {
  const { time, size, ink, busy } = props;
  const pointer = useAnimatedStyle(() => ({
    transform: [
      { translateX: busy ? 0 : interpolate(time.value, [0, 135, 300, 405, 472], [0, -5, -3, 4, 0], "clamp") },
      {
        translateY: busy
          ? ((time.value - 1) * size) / 5
          : -24 * (ease(time.value / 150) - ease((time.value - 272) / 223)),
      },
    ],
  }));
  return (
    <View aria-hidden accessible={false} style={{ width: size, height: size }}>
      {[0, 1, 2].map((line) => (
        <Stroke {...props} line={line} key={line} />
      ))}
      <Animated.View style={pointer}>
        <Svg viewBox="0 0 40 40" width={size} height={size}>
          <Path
            d="m8 17 3 3-3 3"
            stroke={ink}
            fill="none"
            strokeWidth={size < 32 ? 3 : 2.5}
            strokeLinecap="round"
            strokeLinejoin="round"
          />
        </Svg>
      </Animated.View>
    </View>
  );
}

export function BusyMark({ ink = color.page, size = 24 }: { ink?: string; size?: number }) {
  const { reduced } = useDisplay();
  const row = useSharedValue(1);
  // The handoff from booths to rundowns to drafts can cross three mounts.
  // Sample the same frame clock so the cue never jumps back to row one.
  const sweep = useFrameCallback(({ timestamp }) => {
    row.value = 1 - Math.cos((timestamp * Math.PI) / 680);
  }, false);
  useEffect(() => {
    if (reduced) row.value = 1;
    sweep.setActive(!reduced);
  }, [reduced, row, sweep]);
  return <PlanSymbol time={row} size={size} ink={ink} busy />;
}
