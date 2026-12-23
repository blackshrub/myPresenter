import * as Updates from "expo-updates";
import { useEffect, useRef, useState } from "react";
import { AppState, Image, Keyboard } from "react-native";
import { reportUpdateFailure } from "@/services/diagnostics";
import { held, useUI } from "@/stores/ui";
import { color } from "@/theme/tokens";
import { createOtaStartup, OTA_RECHECK_INTERVAL_MS, type OtaStartupState } from "./ota-startup";

const mark = require("../../assets/foreground.png");
// Never restart over typing, an open sheet, an unsaved draft, a transfer or a Live service.
const safe = () => !held() && !Keyboard.isVisible();

async function reload(canReload: () => boolean) {
  // Paint the message before the restart.
  await new Promise<void>((done) => requestAnimationFrame(() => requestAnimationFrame(() => done())));
  if (!canReload()) return false;
  const source = Image.resolveAssetSource(mark);
  await Updates.reloadAsync({
    reloadScreenOptions: {
      backgroundColor: color.ink,
      image: source && { url: source.uri, width: 120, height: 120, scale: 1 },
      imageResizeMode: "contain",
      spinner: { enabled: false },
      fade: true,
    },
  });
  return true;
}

// Updates go in as in myGKBJ and myPastoral: behind the launch screen, on
// return to the app, or when the PIC accepts. ota-startup.ts holds the rules.
export function useShell() {
  const updates = Updates.useUpdates();
  const enabled = !__DEV__ && Updates.isEnabled && !Updates.isEmergencyLaunch;
  const [state, setState] = useState<OtaStartupState>(() => ({
    phase: enabled && updates.restartCount === 0 ? "checking" : "idle",
    canContinue: false,
  }));
  const startup = useRef<ReturnType<typeof createOtaStartup>>(undefined);
  const latest = useRef(updates);
  useEffect(() => {
    latest.current = updates;
    startup.current?.observe(updates);
  }, [updates]);
  useEffect(() => {
    const controller = createOtaStartup({
      enabled,
      appState: AppState.currentState === "active" ? "active" : "unknown",
      onChange: setState,
      check: Updates.checkForUpdateAsync,
      fetch: Updates.fetchUpdateAsync,
      reload,
      onError: reportUpdateFailure,
      canAutoApply: safe,
      canApplyNow: safe,
    });
    startup.current = controller;
    controller.start(latest.current);
    const change = AppState.addEventListener("change", controller.onAppState);
    const timer = enabled ? setInterval(controller.checkInBackground, OTA_RECHECK_INTERVAL_MS) : undefined;
    return () => {
      controller.dispose();
      startup.current = undefined;
      change.remove();
      clearInterval(timer);
    };
  }, [enabled]);
  const waiting = state.phase === "idle" && !!state.updateReady;
  useEffect(() => {
    useUI.setState({
      update: waiting
        ? { apply: () => startup.current?.applyUpdate(), later: () => startup.current?.deferUpdate() }
        : undefined,
    });
  }, [waiting]);
  return {
    phase: state.phase,
    canContinue: state.canContinue,
    skip: () => startup.current?.continueToApp(),
  };
}

export const launchMarkVisible = false;
export const launchSeen = false;
