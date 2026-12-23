import * as Haptics from "expo-haptics";
import { Platform } from "react-native";

// Haptics are optional on simulators, in browsers and on older development clients.
export function feedback(event: "drag" | "select" | "success") {
  if (Platform.OS === "web") return;
  const response =
    Platform.OS === "android"
      ? Haptics.performAndroidHapticsAsync(
          event === "drag"
            ? Haptics.AndroidHaptics.Drag_Start
            : event === "select"
              ? Haptics.AndroidHaptics.Segment_Tick
              : Haptics.AndroidHaptics.Confirm,
        )
      : event === "drag"
        ? Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light)
        : event === "select"
          ? Haptics.selectionAsync()
          : Haptics.notificationAsync();
  void response.catch(() => {});
}
