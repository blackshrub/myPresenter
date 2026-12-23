import { useIsFetching } from "@tanstack/react-query";
import * as SplashScreen from "expo-splash-screen";
import { StatusBar } from "expo-status-bar";
import { type ReactNode, useCallback, useContext, useEffect, useLayoutEffect, useRef, useState } from "react";
import { StyleSheet, Text, useWindowDimensions, View } from "react-native";
import Animated, {
  Easing,
  interpolate,
  useAnimatedStyle,
  useFrameCallback,
  useSharedValue,
  withTiming,
} from "react-native-reanimated";
import { scheduleOnRN } from "react-native-worklets";
import { useT } from "@/i18n";
import type { OtaStartupState } from "@/platform/ota-startup";
import { launchMarkVisible, launchSeen } from "@/platform/shell";
import { useDisplay } from "@/theme/display";
import { color, font } from "@/theme/tokens";
import { BusyMark, ease, LaunchTarget, PlanSymbol } from "./brand";
import { Button, Text as Message } from "./controls";

void SplashScreen.preventAutoHideAsync().catch(() => {});

// Match foreground.png on the OS launch surface. Geometry is the original
// 40-unit myplan-mark.svg scaled to the 120-point native image.
const logo = 120;
const revealNameAt = 365;
const writtenAt = 975;

type Update = { phase: OtaStartupState["phase"]; canContinue: boolean; skip: () => void };
// Say what a longer opening is for. After 8 seconds the PIC can go on without it.
function UpdateMessage({ update }: { update: Update }) {
  const t = useT();
  if (update.phase !== "downloading" && update.phase !== "applying") return null;
  return (
    <View style={{ alignItems: "center", gap: 12, paddingHorizontal: 24 }}>
      <Message tone={color.page} accessibilityLiveRegion="polite" style={{ textAlign: "center" }}>
        {t(update.phase === "downloading" ? "Downloading the new version…" : "Opening the new version…")}
      </Message>
      {update.canContinue && <Button label={t("Continue without it")} onPress={update.skip} />}
    </View>
  );
}

function Opening({ done, update }: { done: () => void; update: Update }) {
  const { reduced } = useDisplay();
  const target = useContext(LaunchTarget);
  const { width, height } = useWindowDimensions();
  const landing = useSharedValue({ x: 0, y: 0, scale: 1 });
  const pending = useIsFetching({
    predicate: (q) =>
      q.state.status === "pending" && ["identity", "booths", "snapshot"].includes(String(q.queryKey[0])),
  });
  const [written, setWritten] = useState(reduced || launchSeen);
  const [slow, setSlow] = useState(false);
  const clock = useSharedValue(reduced ? writtenAt : launchMarkVisible ? revealNameAt : 0);
  const updating = update.phase !== "idle";
  const settled = useSharedValue(launchMarkVisible ? 3 : 0);
  const revealed = useSharedValue(false);
  const exit = useSharedValue(0);

  useLayoutEffect(() => {
    SplashScreen.setOptions({ fade: false });
    const frame = requestAnimationFrame(() => {
      SplashScreen.hide();
      revealed.value = true;
    });
    return () => cancelAnimationFrame(frame);
  }, [revealed]);
  useEffect(() => {
    // Never keep an error, an offline recovery action or a slow sign-in check
    // underneath the launch surface.
    const timeout = setTimeout(() => setSlow(true), 1800);
    return () => clearTimeout(timeout);
  }, []);
  useFrameCallback(({ timeSincePreviousFrame: dt, timeSinceFirstFrame: elapsed }) => {
    if (launchSeen || !revealed.value || clock.value >= writtenAt) return;
    if (settled.value < 3 && elapsed < 350) {
      settled.value = dt != null && dt < 34 ? settled.value + 1 : 0;
      return;
    }
    // Don't skip over a stroke if the device missed a frame while starting.
    clock.value = Math.min(writtenAt, clock.value + Math.min(dt ?? 16, 32));
    if (clock.value === writtenAt) scheduleOnRN(setWritten, true);
  });
  useEffect(() => {
    if (updating || (!slow && !reduced && (!written || pending > 0))) return;
    if (reduced) {
      SplashScreen.hide();
      done();
      return;
    }
    // Meet the actual icon in the loaded view. The phone rundown and
    // recovery screens have no icon, so their title takes over in place.
    const box = target?.current?.getBoundingClientRect();
    if (box?.width && box.top >= 0 && box.bottom <= height) {
      landing.value = {
        x: box.x + box.width / 2 - width / 2,
        y: box.y + box.height / 2 - height / 2,
        scale: box.width / logo,
      };
    }
    exit.value = withTiming(
      1,
      { duration: launchSeen ? 180 : 445, easing: Easing.bezier(0.35, 0, 0.25, 1) },
      (finished) => {
        if (finished) scheduleOnRN(done);
      },
    );
  }, [slow, updating, pending, written, reduced, done, exit, target, landing, height, width]);
  const screen = useAnimatedStyle(() => ({
    opacity: interpolate(exit.value, [0, 0.5, 1], [1, 1, 0]),
  }));
  const symbol = useAnimatedStyle(() => {
    const { x, y, scale } = landing.value;
    const t = exit.value;
    return {
      opacity: scale < 1 ? 1 : 1 - t,
      transform: [
        { translateX: x * t },
        { translateY: (scale < 1 ? y : -20) * t },
        { scale: 1 - t * (scale < 1 ? 1 - scale : 0.15) },
      ],
    };
  });
  const name = useAnimatedStyle(() => {
    const enter = ease((clock.value - revealNameAt) / 320);
    return {
      opacity: enter * Math.max(0, 1 - exit.value * 3),
      transform: [{ translateY: 15 * (1 - enter) - 10 * exit.value }],
    };
  });
  return (
    <View
      testID="launch"
      accessible
      accessibilityLabel="myPlan"
      style={[StyleSheet.absoluteFill, { zIndex: 10, justifyContent: "center", alignItems: "center" }]}
    >
      <Animated.View style={[StyleSheet.absoluteFill, { backgroundColor: color.ink }, screen]} />
      <View style={{ width: logo, height: logo }}>
        <Animated.View style={[{ backgroundColor: color.ink, borderRadius: logo * 0.23 }, symbol]}>
          <PlanSymbol time={clock} size={logo} ink={color.page} />
        </Animated.View>
        <Animated.View
          style={[{ position: "absolute", left: -40, right: -40, top: logo - 6, alignItems: "center" }, name]}
        >
          <Text
            allowFontScaling={false}
            style={{
              fontSize: 35,
              fontFamily: font,
              fontWeight: "500",
              letterSpacing: -1.4,
              color: color.page,
            }}
          >
            my<Text style={{ fontWeight: "800" }}>Plan</Text>
          </Text>
        </Animated.View>
      </View>
      <View style={{ position: "absolute", left: 0, right: 0, top: height / 2 + 130 }}>
        <UpdateMessage update={update} />
      </View>
    </View>
  );
}

export function Launch({ children, update }: { children: ReactNode; update: Update }) {
  const target = useRef<React.ComponentRef<typeof View>>(null);
  const [opening, show] = useState(true);
  const done = useCallback(() => show(false), []);
  // Back from the background with an update, the same dark screen covers the restart.
  const covered = !opening && (update.phase === "downloading" || update.phase === "applying");
  const dark = opening || covered;
  return (
    <LaunchTarget.Provider value={opening ? target : null}>
      <StatusBar style={dark ? "light" : "dark"} />
      <View
        aria-hidden={dark}
        accessibilityElementsHidden={dark}
        importantForAccessibility={dark ? "no-hide-descendants" : "auto"}
        style={{ flex: 1 }}
      >
        {children}
      </View>
      {opening && <Opening done={done} update={update} />}
      {covered && (
        <View
          style={[
            StyleSheet.absoluteFill,
            {
              zIndex: 10,
              backgroundColor: color.ink,
              alignItems: "center",
              justifyContent: "center",
              gap: 20,
            },
          ]}
        >
          <BusyMark size={logo} />
          <UpdateMessage update={update} />
        </View>
      )}
    </LaunchTarget.Provider>
  );
}
