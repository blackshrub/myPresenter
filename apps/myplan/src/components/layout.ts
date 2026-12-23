import { createContext } from "react";
import { type ScrollView, useWindowDimensions } from "react-native";
import type { AnimatedRef } from "react-native-reanimated";
import { useDisplay } from "@/theme/display";
import { breakpoint } from "@/theme/tokens";

export const SheetViewport = createContext<{ scroll?: AnimatedRef<ScrollView>; bottom: number }>({
  bottom: 0,
});

export function useLayout() {
  const { width, height, fontScale } = useWindowDimensions();
  const { textScale } = useDisplay();
  const scale = Math.max(fontScale, textScale, 1);
  const rail = width >= breakpoint.rail * scale;
  const split = width >= breakpoint.inspector * scale;
  const workspace = width - (rail ? 242 : 0);
  const editorWidth = workspace - (split ? Math.min(478, Math.max(365, workspace * 0.37)) : 0);
  return {
    width,
    scale,
    editorWidth,
    height,
    compact: width < breakpoint.compact * scale,
    rail,
    split,
    gutter: width < 380 ? 14 : width < 640 ? 18 : width > 1330 ? 32 : 24,
  };
}
