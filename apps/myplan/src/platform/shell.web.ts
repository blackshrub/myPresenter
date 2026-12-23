import { useEffect } from "react";

const idle = { phase: "idle", canContinue: false, skip: () => {} } as const;
export function useShell() {
  useEffect(() => {
    if (!__DEV__ && "serviceWorker" in navigator && window.isSecureContext) {
      void navigator.serviceWorker.register("/myplan-sw.js", { updateViaCache: "none" }).catch(() => {});
    }
  }, []);
  return idle;
}

/** The export has already introduced the mark while Metro was loading. */
export const launchMarkVisible =
  typeof document !== "undefined" && !!document.getElementById("myplan-launch");

/** A reload in the same tab goes to the work as soon as it is loaded. */
export const launchSeen = (() => {
  try {
    const seen = sessionStorage.getItem("myplan-launched") === "1";
    sessionStorage.setItem("myplan-launched", "1");
    return seen;
  } catch {
    return false;
  }
})();
