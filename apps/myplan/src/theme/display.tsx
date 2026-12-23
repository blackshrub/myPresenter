import { createContext, type ReactNode, useContext } from "react";
import { useDisplayPreferences } from "@/platform/display";

// Native Text applies Dynamic Type itself. Web sizes follow the browser's
// base font size, including changes while a document is open.
const Display = createContext({ textScale: 1, reduced: false });
export function DisplayProvider({ children }: { children: ReactNode }) {
  return <Display.Provider value={useDisplayPreferences()}>{children}</Display.Provider>;
}
export const useDisplay = () => useContext(Display);
