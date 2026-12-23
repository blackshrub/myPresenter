// Reuse the browser's existing Bible choice in both directions during a rollout.
function storageKey(key: string) {
  return key === "bible" ? "myplan-bible" : `myplan:pref:${key}`;
}
export function watchPref(key: string, changed: () => void) {
  const update = (event: StorageEvent) => {
    if (event.key === null || event.key === storageKey(key)) changed();
  };
  window.addEventListener("storage", update);
  return () => window.removeEventListener("storage", update);
}
export function getPref(key: string) {
  try {
    return globalThis.localStorage?.getItem(storageKey(key)) ?? undefined;
  } catch {
    return undefined;
  }
}
export function setPref(key: string, value?: string) {
  try {
    if (value === undefined) localStorage.removeItem(storageKey(key));
    else localStorage.setItem(storageKey(key), value);
  } catch {
    /* Preferences are optional. Draft persistence reports its own failures. */
  }
}
