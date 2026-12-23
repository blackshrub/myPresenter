import type { Checkpoint } from "@/services/sync/checkpoints";
import { getPref, setPref } from "./preferences";
export function supportsLocks() {
  return true;
}
export const previousTab = getPref;
export const markTab = setPref;
export async function own(_key: string, _fallback: boolean) {
  return () => {};
}
export function legacy<T>(_scope: string, _type: string): Checkpoint<T>[] {
  return [];
}
export function legacyValue<T>(_key: string): { at: number; value: T } | undefined {
  return undefined;
}
export function clearLegacy(_key: string, _at: number) {}
export function protectUnsaved() {
  return () => {};
}
