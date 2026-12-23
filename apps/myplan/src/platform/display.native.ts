import { useEffect, useState } from "react";
import { AccessibilityInfo } from "react-native";
import { useReducedMotion } from "react-native-reanimated";

export function useDisplayPreferences() {
  const initial = useReducedMotion();
  const [reduced, set] = useState(initial);
  useEffect(() => {
    const subscription = AccessibilityInfo.addEventListener("reduceMotionChanged", set);
    return () => subscription.remove();
  }, []);
  return { textScale: 1, reduced };
}
