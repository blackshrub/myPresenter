import "@/theme/global.css";
import "@/i18n";
import { QueryClientProvider } from "@tanstack/react-query";
import { Slot } from "expo-router";
import { GestureHandlerRootView } from "react-native-gesture-handler";
import { KeyboardProvider } from "react-native-keyboard-controller";
import { SafeAreaProvider } from "react-native-safe-area-context";
import { Launch } from "@/components/launch";
import { queries } from "@/features/auth/session";
import { outsideFieldTaps } from "@/platform/focus";
import { useShell } from "@/platform/shell";
import { startDiagnostics } from "@/services/diagnostics";
import { DisplayProvider } from "@/theme/display";

// A blocked diagnostics endpoint must leave the editor available.
void startDiagnostics().catch(() => {});

export default function Layout() {
  const update = useShell();
  return (
    <GestureHandlerRootView {...outsideFieldTaps} style={{ flex: 1 }}>
      <SafeAreaProvider>
        <DisplayProvider>
          <KeyboardProvider>
            <QueryClientProvider client={queries}>
              <Launch update={update}>
                <Slot />
              </Launch>
            </QueryClientProvider>
          </KeyboardProvider>
        </DisplayProvider>
      </SafeAreaProvider>
    </GestureHandlerRootView>
  );
}
