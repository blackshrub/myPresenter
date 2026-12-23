import { type ReactNode, useLayoutEffect, useReducer, useRef } from "react";
import type { StyleProp, View, ViewStyle } from "react-native";
import { Gesture, GestureDetector } from "react-native-gesture-handler";
import Animated, {
  useAnimatedStyle,
  useDerivedValue,
  useSharedValue,
  withTiming,
} from "react-native-reanimated";
import { scheduleOnRN } from "react-native-worklets";
import { feedback } from "@/platform/haptics";
import { useDragCancel } from "@/platform/keyboard";
import { useDisplay } from "@/theme/display";
import { color, motion, radius } from "@/theme/tokens";
import { DotsSixVertical } from "./icons";

type Target = { id: string; after: boolean };
type Node = React.ComponentRef<typeof View>;
type Bounds = { id: string; left: number; right: number; top: number; bottom: number; afterOnly: boolean };
type Layout = { rows: Bounds[]; index: Record<string, number> };
function locate(rows: Bounds[], { x, y }: { x: number; y: number }) {
  "worklet";
  const row = rows.find((r) => x >= r.left && x <= r.right && y >= r.top && y <= r.bottom);
  if (row) return { id: row.id, after: row.afterOnly || y > (row.top + row.bottom) / 2 };
}

export function useReorder(onDrop: (id: string, target: Target) => void) {
  const nodes = useRef(new Map<string, { node: Node; afterOnly: boolean }>());
  const layout = useSharedValue<Layout>({ rows: [], index: {} });
  const source = useSharedValue("");
  const pointer = useSharedValue({ x: 0, y: 0 });
  const travel = useSharedValue(0);
  // Keep projected rows in place until React commits their new order.
  // Also reset after a no-op (for example, a drop in the same slot).
  const [commit, settle] = useReducer((n: number) => n + 1, 0);
  useLayoutEffect(() => {
    if (commit) {
      source.value = "";
      travel.value = 0;
    }
  }, [commit, source, travel]);
  function drop(id: string, target: Target) {
    onDrop(id, target);
    settle();
  }
  const slot = useDerivedValue(() => (source.value ? locate(layout.value.rows, pointer.value) : undefined));
  useDragCancel(() => {
    if (!source.value) return false;
    source.value = "";
    travel.value = 0;
    return true;
  });
  function register(id: string, node: Node | null, afterOnly: boolean) {
    if (node) nodes.current.set(id, { node, afterOnly });
    else nodes.current.delete(id);
  }
  // Snapshot untransformed row bounds once on touch down. Only the final
  // drop crosses back to React. Highlighting and motion stay on the UI thread.
  function measure() {
    const rows: Bounds[] = [];
    for (const [id, { node, afterOnly }] of nodes.current) {
      const box = node.getBoundingClientRect();
      if (box.height)
        rows.push({
          id,
          left: box.x,
          right: box.x + box.width,
          top: box.y,
          bottom: box.y + box.height,
          afterOnly,
        });
    }
    rows.sort((a, b) => a.top - b.top);
    for (let i = 1; i < rows.length; i++) {
      const edge = (rows[i - 1].bottom + rows[i].top) / 2;
      rows[i - 1].bottom = edge;
      rows[i].top = edge;
    }
    layout.value = { rows, index: Object.fromEntries(rows.map((r, i) => [r.id, i])) };
  }
  const row = (id: string) => nodes.current.get(id)?.node;
  return { row, register, measure, source, pointer, travel, layout, slot, drop };
}

type DragProps = { id: string; drag: ReturnType<typeof useReorder> };

export function ReorderRow({
  id,
  drag,
  children,
  style,
  afterOnly = false,
}: DragProps & { children: ReactNode; style?: StyleProp<ViewStyle>; afterOnly?: boolean }) {
  const { source, layout, slot, travel } = drag;
  const { reduced } = useDisplay();
  const projected = useAnimatedStyle(() => {
    const active = source.value === id;
    const destination = slot.value;
    const marker = !!destination && destination.id === id && !active;
    let shift = 0;
    if (!reduced && destination && !active) {
      const { rows, index } = layout.value;
      const from = index[source.value];
      const row = rows[from];
      const to = index[destination.id] + Number(destination.after);
      const at = index[id];
      if (row && at > from && at < to) shift = row.top - row.bottom;
      if (row && at < from && at >= to) shift = row.bottom - row.top;
    }
    return {
      zIndex: active ? 2 : 0,
      opacity: active ? 0.86 : 1,
      backgroundColor: active ? color.page : "transparent",
      borderTopColor: marker && !destination.after ? color.focus : "transparent",
      borderBottomColor: marker && destination.after ? color.focus : "transparent",
      transform: [
        {
          translateY:
            active && !reduced
              ? travel.value
              : source.value && !reduced
                ? withTiming(shift, { duration: motion.transition })
                : 0,
        },
      ],
    };
  });
  return (
    <Animated.View
      testID="reorder-row"
      ref={(node: Node | null) => drag.register(id, node, afterOnly)}
      collapsable={false}
      style={[style, { borderTopWidth: 2, borderBottomWidth: 2 }, projected]}
    >
      {children}
    </Animated.View>
  );
}

export function Drag({ id, drag }: DragProps) {
  const { measure, source, travel, pointer, layout, drop } = drag;
  const { reduced } = useDisplay();
  const pan = Gesture.Pan()
    .minDistance(4)
    .activeCursor("grabbing")
    .onBegin(() => scheduleOnRN(measure))
    .onStart((e) => {
      scheduleOnRN(feedback, "drag");
      pointer.value = { x: e.absoluteX, y: e.absoluteY };
      travel.value = e.translationY;
      source.value = id;
    })
    .onUpdate((e) => {
      pointer.value = { x: e.absoluteX, y: e.absoluteY };
      travel.value = e.translationY;
    })
    .onFinalize((e, ok) => {
      const target = locate(layout.value.rows, { x: e.absoluteX, y: e.absoluteY });
      if (ok && source.value === id && target && target.id !== id) {
        scheduleOnRN(drop, id, target);
        return;
      }
      source.value = "";
      travel.value = 0;
    });
  const lift = useAnimatedStyle(() => ({
    opacity: source.value === id ? 1 : 0.7,
    backgroundColor: source.value === id ? color.selected : "transparent",
    transform: [
      { scale: reduced ? 1 : withTiming(source.value === id ? 1.08 : 1, { duration: motion.press }) },
    ],
  }));
  return (
    <GestureDetector gesture={pan} touchAction="none">
      <Animated.View
        accessible={false}
        testID={`drag-${id}`}
        style={[
          {
            width: 44,
            minHeight: 44,
            alignItems: "center",
            justifyContent: "center",
            borderRadius: radius.control,
          },
          lift,
        ]}
      >
        <DotsSixVertical size={20} color={color.body} weight="bold" />
      </Animated.View>
    </GestureDetector>
  );
}
