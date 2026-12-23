import { Slot } from "expo-router";
import { View } from "react-native";
import { styles } from "@/components/controls";
import { Navigation } from "@/components/navigation";
import { color } from "@/theme/tokens";

export function TabContent({ children }: { children: React.ReactNode }) {
  return <>{children}</>;
}
export function Tabs({ rail }: { rail: boolean }) {
  return (
    <>
      <View style={styles.fill}>
        <Slot />
      </View>
      {!rail && (
        <View
          style={{
            paddingHorizontal: 6,
            borderTopWidth: 1,
            borderColor: color.line,
            backgroundColor: color.page,
          }}
        >
          <Navigation rail={false} />
        </View>
      )}
    </>
  );
}
