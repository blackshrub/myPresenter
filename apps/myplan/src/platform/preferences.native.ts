import { createMMKV } from "react-native-mmkv";

const preferences = createMMKV({ id: "myplan-preferences" });
export const getPref = (key: string) => preferences.getString(key);
export function watchPref(key: string, changed: () => void) {
  const listener = preferences.addOnValueChangedListener((name) => {
    if (key === name) changed();
  });
  return () => listener.remove();
}
export function setPref(key: string, value?: string) {
  if (value === undefined) preferences.remove(key);
  else preferences.set(key, value);
}
