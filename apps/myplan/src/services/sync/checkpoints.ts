import { useLayoutEffect, useRef, useState } from "react";
import { entries, put, read, remove } from "@/platform/offline";
import { clearLegacy, legacy, legacyValue, markTab, previousTab, protectUnsaved } from "@/platform/recovery";
import { lifetime, uid } from "./keys";

export type Checkpoint<T> = { key: string; at: number; value: T; legacy?: boolean; sameTab: boolean };
export const newest = <T>(a: Checkpoint<T>, b: Checkpoint<T>) =>
  Number(b.sameTab) - Number(a.sameTab) || b.at - a.at;
type Stored<T> = { at: number; value: T };
export function prefix(scope: string, type: string) {
  return `${scope}:form:${type}:`;
}
export async function copies<T>(scope: string, type: string) {
  const name = prefix(scope, type);
  const result = legacy<T>(scope, type);
  const lyrics = type.startsWith("lyrics:");
  const saved = await entries<Stored<T>>("work", name).catch(() => []);
  for (const [key, row] of saved) {
    // A long lyric can take several rehearsals to finish. After the automatic
    // recovery window only offer it for explicit review in the same account.
    const recent = row?.at > Date.now() - lifetime;
    if (!row?.value || (!recent && !lyrics)) {
      void remove("work", key, row?.at).catch(() => {});
      continue;
    }
    result.push({ ...row, key, sameTab: recent && previousTab(name) === key });
  }
  return result.sort(newest);
}
export async function currentCopy<T>(copy: Checkpoint<T>) {
  const row = copy.legacy ? legacyValue<T>(copy.key) : await read<Stored<T>>("work", copy.key);
  const lyrics = !copy.legacy && copy.key.includes(":form:lyrics:");
  return row?.at === copy.at && (lyrics || row.at > Date.now() - lifetime) ? row.value : undefined;
}
export async function discardCopy<T>(copy: Checkpoint<T>) {
  if (copy.legacy) clearLegacy(copy.key, copy.at);
  else await remove("work", copy.key, copy.at);
}

// Forms are never submitted on recovery. Write to a new key so a second
// browser tab cannot overwrite the original or erase a newer edit.
export function useCheckpoint<T>(scope: string, type: string, copy?: Checkpoint<T>) {
  const name = prefix(scope, type);
  const [key] = useState(() => name + uid());
  const [failed, setFailed] = useState(false);
  const [pending, setPending] = useState(false);
  const at = useRef(0);
  const write = useRef(Promise.resolve(true));
  const lyrics = type.startsWith("lyrics:");
  useLayoutEffect(() => {
    if (failed || pending) return protectUnsaved();
  }, [failed, pending]);
  function save(value: T) {
    const stamp = Math.max(at.current + 1, Date.now());
    at.current = stamp;
    if (lyrics) setPending(true);
    write.current = write.current.then(async () => {
      // Let a slow device commit the in-flight snapshot, then write the
      // newest edit without queuing a complete song for every keystroke.
      if (lyrics && stamp !== at.current) return false;
      let saved = false;
      try {
        await put("work", key, { at: stamp, value });
        markTab(name, key);
        saved = true;
        if (copy?.sameTab) await discardCopy(copy).catch(() => {});
      } catch {
        // Never discard the original when its replacement failed.
      }
      if (at.current === stamp) {
        setFailed(!saved);
        if (lyrics) setPending(false);
      }
      return saved;
    });
  }
  async function flush() {
    const last = write.current;
    const saved = await last;
    return last === write.current && saved;
  }
  async function clear() {
    await write.current;
    await remove("work", key).catch(() => {});
    if (copy) await discardCopy(copy).catch(() => {});
  }
  // Explicit discard must report a storage failure. Wait for the current
  // write and leave a newer edit or another tab's independent copy alone.
  async function discard() {
    const last = write.current;
    await last;
    if (last !== write.current) return false;
    if (copy) await discardCopy(copy);
    if (last !== write.current) return false;
    await remove("work", key);
    return last === write.current;
  }
  return { save, clear, discard, failed, pending, flush };
}
