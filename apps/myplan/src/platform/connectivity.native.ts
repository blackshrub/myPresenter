import NetInfo from "@react-native-community/netinfo";
import { AppState } from "react-native";
export function onConnectivity(change: (active: boolean) => void) {
  let active = AppState.currentState !== "background";
  const state = AppState.addEventListener("change", (s) => {
    active = s === "active";
    change(active);
  });
  const unsubscribe = NetInfo.addEventListener(() => {
    change(active);
  });
  change(active);
  return () => {
    state.remove();
    unsubscribe();
  };
}
