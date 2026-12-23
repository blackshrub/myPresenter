import { NativeTabs } from "expo-router/native-tabs";
import type { ReactNode } from "react";
import { Platform } from "react-native";
import { SafeAreaView } from "react-native-screens/experimental";
import { sections } from "@/components/navigation";
import { useT } from "@/i18n";
import { color } from "@/theme/tokens";

export function TabContent({ children }: { children: ReactNode }) {
  return (
    // iPadOS can place the tab bar above the content. Only the tab screen
    // knows that inset when the window switches between tabs and the rail.
    <SafeAreaView edges={{ top: Platform.OS === "ios" && Platform.isPad, bottom: true }} style={{ flex: 1 }}>
      {children}
    </SafeAreaView>
  );
}
export function Tabs({ rail }: { rail: boolean }) {
  const t = useT();
  return (
    <NativeTabs
      hidden={rail}
      tintColor={color.brand}
      backgroundColor={color.page}
      indicatorColor={color.selected}
    >
      {sections.map(({ name, label, sf, md }) => (
        <NativeTabs.Trigger
          disableAutomaticContentInsets
          contentStyle={{ backgroundColor: color.page }}
          key={name}
          name={name}
        >
          <NativeTabs.Trigger.Icon sf={sf} md={md} />
          <NativeTabs.Trigger.Label>{t(label)}</NativeTabs.Trigger.Label>
        </NativeTabs.Trigger>
      ))}
    </NativeTabs>
  );
}
