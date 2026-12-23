import { type ReactNode, useLayoutEffect, useRef, useState } from "react";
import type { LayoutRectangle, StyleProp, ViewStyle } from "react-native";
import Animated, {
  Easing,
  useAnimatedStyle,
  useSharedValue,
  withDelay,
  withSpring,
  withTiming,
} from "react-native-reanimated";
import { useDisplay } from "@/theme/display";
import { color, motion, radius } from "@/theme/tokens";
import { CaretRight } from "./icons";

const easing = Easing.bezier(0.22, 0.72, 0.22, 1);

// Both edges follow the measured targets. A new press redirects them from
// their current position. A reflow onto another line moves without travel.
export function useSelection(active: string, underline = false) {
  const { reduced } = useDisplay();
  const [frames, save] = useState<Record<string, LayoutRectangle>>({});
  const last = useRef<{ id: string; box: LayoutRectangle } | undefined>(undefined);
  const left = useSharedValue(0);
  const right = useSharedValue(0);
  const current = frames[active];
  function measure(id: string, box: LayoutRectangle) {
    save((prev) => {
      const a = prev[id];
      if (a && a.x === box.x && a.y === box.y && a.width === box.width && a.height === box.height)
        return prev;
      return { ...prev, [id]: box };
    });
  }
  useLayoutEffect(() => {
    if (!current) return;
    const prev = last.current;
    last.current = { id: active, box: current };
    const edge = current.x + current.width;
    if (!prev || prev.id === active || reduced || Math.abs(prev.box.y - current.y) > 2) {
      left.value = current.x;
      right.value = edge;
      return;
    }
    const forward = current.x > prev.box.x;
    // The nearer edge follows the finger. The far edge catches up without
    // ever crossing the adjacent segment or playing an old tap to completion.
    const lead = { mass: 1, stiffness: 1200, damping: 64, overshootClamping: true };
    const tail = { mass: 1, stiffness: 780, damping: 53, overshootClamping: true };
    left.value = withSpring(current.x, forward ? tail : lead);
    right.value = withSpring(edge, forward ? lead : tail);
  }, [current, active, reduced, left, right]);
  const indicator = useAnimatedStyle(() => ({
    width: Math.max(0, right.value - left.value),
    transform: [{ translateX: left.value }],
  }));
  const marker = current ? (
    <Animated.View
      pointerEvents="none"
      accessible={false}
      testID="selection-marker"
      style={[
        {
          position: "absolute",
          top: underline ? current.y + current.height - 3 : current.y,
          left: 0,
          height: underline ? 3 : current.height,
          borderRadius: radius.control,
          backgroundColor: underline ? color.brand : color.page,
          boxShadow: underline ? undefined : "0 1px 3px #00000019",
        },
        indicator,
      ]}
    />
  ) : null;
  return { marker, measure };
}

// A confirmed transition gets one small accent. Reopening a saved card,
// scrolling a row back into view and a repeated ack stay still.
export function StatusMark({ confirmed, children }: { confirmed: boolean; children: ReactNode }) {
  const { reduced } = useDisplay();
  const prior = useRef(confirmed);
  const scale = useSharedValue(1);
  useLayoutEffect(() => {
    if (confirmed && !prior.current && !reduced) {
      scale.value = 0.74;
      scale.value = withSpring(1, { stiffness: 780, damping: 34, mass: 0.8 });
    } else if (reduced || !confirmed) scale.value = 1;
    prior.current = confirmed;
  }, [confirmed, reduced, scale]);
  const feedback = useAnimatedStyle(() => ({ transform: [{ scale: scale.value }] }));
  return (
    <Animated.View accessible={false} aria-hidden style={feedback}>
      {children}
    </Animated.View>
  );
}

export function Disclosure({ open }: { open: boolean }) {
  const { reduced } = useDisplay();
  const turn = useSharedValue(open ? 1 : 0);
  useLayoutEffect(() => {
    turn.value = reduced ? Number(open) : withTiming(Number(open), { duration: motion.transition, easing });
  }, [open, turn, reduced]);
  const direction = useAnimatedStyle(() => ({ transform: [{ rotate: `${90 * turn.value}deg` }] }));
  return (
    <Animated.View style={direction}>
      <CaretRight size={16} color={color.muted} />
    </Animated.View>
  );
}

// Replay a step in place without remounting a focused input.
export function Reveal({
  children,
  style,
  delay = 0,
  distance = 10,
  fromOpacity = 0,
  scene,
  horizontal = false,
  duration = motion.reveal,
}: {
  children: ReactNode;
  style?: StyleProp<ViewStyle>;
  delay?: number;
  distance?: number;
  fromOpacity?: number;
  scene?: string;
  horizontal?: boolean;
  duration?: number;
}) {
  const { reduced } = useDisplay();
  const progress = useSharedValue(reduced ? 1 : 0);
  const previous = useRef(scene);
  useLayoutEffect(() => {
    const changed = previous.current !== scene;
    previous.current = scene;
    if (reduced) {
      progress.value = 1;
      return;
    }
    if (changed) progress.value = 0;
    const frame = requestAnimationFrame(() => {
      progress.value = withDelay(delay, withTiming(1, { duration, easing }));
    });
    return () => cancelAnimationFrame(frame);
  }, [progress, scene, delay, duration, reduced]);
  const open = useAnimatedStyle(() => ({
    opacity: fromOpacity + (1 - fromOpacity) * progress.value,
    transform: horizontal
      ? [{ translateX: (1 - progress.value) * distance }]
      : [{ translateY: (1 - progress.value) * distance }],
  }));
  return <Animated.View style={[style, open]}>{children}</Animated.View>;
}
