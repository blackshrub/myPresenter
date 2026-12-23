import type { Checkpoint } from "@/services/sync/checkpoints";
import { lifetime } from "@/services/sync/keys";

export function supportsLocks() {
  return Boolean(navigator.locks);
}
export function previousTab(prefix: string) {
  try {
    return sessionStorage.getItem(prefix);
  } catch {
    return null;
  }
}
export function markTab(prefix: string, key: string) {
  try {
    sessionStorage.setItem(prefix, key);
  } catch {
    /* A fresh tab can still recover a saved copy. */
  }
}

// Acquire before reading, including when the browser duplicates a tab with its
// sessionStorage. Locks are released by the browser on process termination.
export async function own(key: string, fallback: boolean): Promise<(() => void) | undefined> {
  if (!navigator.locks) return fallback ? () => {} : undefined;
  return new Promise((resolve, reject) => {
    void navigator.locks
      .request(`myplan:${key}`, { ifAvailable: true }, (lock) => {
        if (!lock) {
          resolve(undefined);
          return;
        }
        return new Promise<void>((release) => resolve(release));
      })
      .catch(reject);
  });
}
export function legacy<T>(scope: string, type: string): Checkpoint<T>[] {
  const prefix = `myplan:draft:${scope}:${type}:`;
  const result: Checkpoint<T>[] = [];
  try {
    for (const key of Object.keys(localStorage)) {
      if (!key.startsWith(prefix)) continue;
      const entry = legacyValue<T>(key);
      if (entry?.value && entry.at > Date.now() - lifetime)
        result.push({ ...entry, key, legacy: true, sameTab: previousTab(prefix) === key });
    }
  } catch {
    /* Missing browser storage does not prevent an online save. */
  }
  return result;
}
export function legacyValue<T>(key: string): { at: number; value: T } | undefined {
  try {
    return JSON.parse(localStorage.getItem(key) || "null") ?? undefined;
  } catch {
    return undefined;
  }
}
export function clearLegacy(key: string, at: number) {
  if (!key.startsWith("myplan:draft:") || legacyValue(key)?.at !== at) return;
  try {
    localStorage.removeItem(key);
  } catch {
    /* Preserve the source if blocked. */
  }
}
export function protectUnsaved() {
  const warn = (e: BeforeUnloadEvent) => {
    e.preventDefault();
    e.returnValue = true;
  };
  window.addEventListener("beforeunload", warn);
  return () => window.removeEventListener("beforeunload", warn);
}
