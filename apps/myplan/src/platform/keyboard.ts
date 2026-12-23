import { useEffect, useEffectEvent, useId } from "react";
import { type KeyDownEvent, Platform, ScrollView } from "react-native";
import { KeyboardAwareScrollView } from "react-native-keyboard-controller";

export const FormScroll = Platform.OS === "web" ? ScrollView : KeyboardAwareScrollView;
export const keyboardSpace = (space: number) => (Platform.OS === "web" ? {} : { bottomOffset: space });
export const otpHint = (sms: boolean) => (Platform.OS === "android" && sms ? "sms-otp" : "one-time-code");

export function useDragCancel(cancel: () => boolean) {
  const stop = useEffectEvent(cancel);
  useEffect(() => {
    if (Platform.OS !== "web") return;
    const key = (event: KeyboardEvent) => {
      if (event.key === "Escape" && !event.defaultPrevented && stop()) event.preventDefault();
    };
    window.addEventListener("keydown", key, true);
    return () => window.removeEventListener("keydown", key, true);
  }, []);
}

// Keep navigation keys on the focused row. The keyboard adapter only
// translates the keystroke. Dragging and the buttons own the same actions.
type Step = (by: -1 | 1) => void;
export function rowKeys(move: Step, rename?: () => void) {
  return {
    ...(Platform.OS === "web" && { "aria-keyshortcuts": `${rename ? "F2 " : ""}Alt+ArrowUp Alt+ArrowDown` }),
    onKeyDown(event: KeyDownEvent) {
      const e = event.nativeEvent;
      if (event.defaultPrevented || e.isComposing || e.metaKey || e.ctrlKey || e.shiftKey) return;
      if (!e.altKey && e.key === "F2" && rename) {
        event.preventDefault();
        rename();
      } else if (e.altKey && (e.key === "ArrowUp" || e.key === "ArrowDown")) {
        event.preventDefault();
        move(e.key === "ArrowUp" ? -1 : 1);
      }
    },
  };
}

export function useDocumentKeys(actions: { save?: () => void; print?: () => void; close?: () => void }) {
  const command = useEffectEvent((e: KeyboardEvent) => {
    if (e.defaultPrevented || e.isComposing || e.shiftKey || e.altKey) return;
    const modal = document.querySelector("dialog[open]");
    if (e.metaKey || e.ctrlKey) {
      const key = e.key.toLowerCase();
      const action = key === "s" ? actions.save : key === "p" && !modal ? actions.print : undefined;
      if (action) {
        e.preventDefault();
        if (!e.repeat) action();
      }
    } else if (
      e.key === "Escape" &&
      !modal &&
      actions.close &&
      e.target instanceof HTMLElement &&
      !e.target.closest("input,textarea,[contenteditable=true]")
    ) {
      e.preventDefault();
      actions.close();
    }
  });
  useEffect(() => {
    if (Platform.OS !== "web") return;
    // RN Web's text inputs stop bubbling. Catch Save while typing.
    const key = (event: KeyboardEvent) => command(event);
    window.addEventListener("keydown", key, true);
    return () => window.removeEventListener("keydown", key, true);
  }, []);
}

export function usePageKeys(turn: Step) {
  const id = useId();
  const change = useEffectEvent(turn);
  useEffect(() => {
    if (Platform.OS !== "web") return;
    const key = (e: KeyboardEvent) => {
      if (
        e.defaultPrevented ||
        e.isComposing ||
        e.altKey ||
        e.ctrlKey ||
        e.metaKey ||
        e.shiftKey ||
        (e.key !== "ArrowLeft" && e.key !== "ArrowRight") ||
        !(e.target instanceof HTMLElement) ||
        e.target.closest("input,textarea,select,video,[contenteditable=true],[role=radio],[role=slider]")
      )
        return;
      // Only the preview in the focused sheet can turn, including zoom.
      if (!e.target.closest("dialog[open]")?.querySelector(`[data-pages="${id}"]`)) return;
      e.preventDefault();
      change(e.key === "ArrowLeft" ? -1 : 1);
    };
    window.addEventListener("keydown", key);
    return () => window.removeEventListener("keydown", key);
  }, [id]);
  return Platform.OS === "web" ? { dataSet: { pages: id } } : {};
}
