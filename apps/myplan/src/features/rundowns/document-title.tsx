import { type ReactNode, useLayoutEffect, useRef, useState } from "react";
import type { View } from "react-native";
import Animated, { Easing, useAnimatedStyle, useSharedValue, withTiming } from "react-native-reanimated";
import { useDisplay } from "@/theme/display";
import { motion } from "@/theme/tokens";

type Node = React.ComponentRef<typeof View>;
type Origin = { editor: boolean; id: string; x: number; y: number; at: number };

// Only direct navigation carries a title across screens. Deep links, restored
// drafts and remote updates render in place. The destination is the actual
// accessible title, never a second copy layered over the new screen.
export function useTitleTransition() {
  const nodes = useRef(new Map<string, Node>());
  const [origin, set] = useState<Origin>();
  const { reduced } = useDisplay();
  function depart(id: string | undefined, editor: boolean) {
    const box = !reduced && id ? nodes.current.get(id)?.getBoundingClientRect() : undefined;
    set(box?.height && id ? { id, editor, x: box.x, y: box.y, at: Date.now() } : undefined);
  }
  function attach(id: string, node: Node | null) {
    if (node) nodes.current.set(id, node);
    else nodes.current.delete(id);
  }
  return { attach, depart, origin };
}
export type Transition = ReturnType<typeof useTitleTransition>;

export function SharedTitle({
  id,
  editor = false,
  travel,
  children,
}: {
  id: string;
  editor?: boolean;
  travel: Transition;
  children: ReactNode;
}) {
  const node = useRef<Node>(null);
  const { reduced } = useDisplay();
  const { origin } = travel;
  const [start] = useState(() =>
    !reduced && origin?.id === id && origin.editor === editor ? origin : undefined,
  );
  const progress = useSharedValue(start ? 0 : 1);
  const delta = useSharedValue({ x: 0, y: 0 });
  useLayoutEffect(() => {
    if (reduced) {
      progress.value = 1;
      return;
    }
    if (!start || start.id !== id || Date.now() - start.at > 600) {
      progress.value = 1;
      return;
    }
    const target = node.current?.getBoundingClientRect();
    if (!target?.height) {
      progress.value = 1;
      return;
    }
    delta.value = { x: start.x - target.x, y: start.y - target.y };
    const frame = requestAnimationFrame(() => {
      progress.value = withTiming(1, { duration: motion.title, easing: Easing.bezier(0.22, 0.72, 0.22, 1) });
    });
    return () => cancelAnimationFrame(frame);
  }, [id, start, reduced, progress, delta]);
  const position = useAnimatedStyle(() => {
    const rest = 1 - progress.value;
    return {
      opacity: progress.value > 0 ? 1 : 0,
      transformOrigin: "left center",
      transform: [
        { translateX: delta.value.x * rest },
        { translateY: delta.value.y * rest },
        { scale: 1 - 0.06 * rest },
      ],
    };
  });
  return (
    <Animated.View
      ref={(el: Node | null) => {
        node.current = el;
        travel.attach(id, el);
      }}
      collapsable={false}
      testID={start?.id === id ? "shared-title" : undefined}
      style={position}
    >
      {children}
    </Animated.View>
  );
}
