import { usePathname, useRouter } from "expo-router";
import { View } from "react-native";
import { useT } from "@/i18n";
import { color } from "@/theme/tokens";
import { Button, Row, Text } from "./controls";
import { CalendarBlank, Stack, User } from "./icons";
import { useLayout } from "./layout";

export const sections = [
  {
    name: "rundowns",
    path: "/rundowns",
    label: "Rundowns",
    icon: CalendarBlank,
    sf: "calendar",
    md: "calendar_month",
  },
  {
    name: "templates",
    path: "/templates",
    label: "Templates",
    icon: Stack,
    sf: "square.stack",
    md: "layers",
  },
  {
    name: "account",
    path: "/account",
    label: "Account",
    icon: User,
    sf: "person.crop.circle",
    md: "account_circle",
  },
] as const;
export function Navigation({ rail }: { rail: boolean }) {
  const router = useRouter();
  const path = usePathname();
  const t = useT();
  const { width, scale } = useLayout();
  return (
    <View accessibilityRole="tablist" style={{ flexDirection: rail ? "column" : "row", gap: 4 }}>
      {sections.map(({ path: destination, label, icon: Icon }) => {
        const selected = path === destination;
        const navigate = () => {
          if (!selected) router.navigate(destination);
        };
        if (!rail && width < 205 * scale)
          return (
            <Button
              key={destination}
              accessibilityRole="tab"
              label={t(label)}
              icon={Icon}
              selected={selected}
              onlyIcon={!selected}
              tone="quiet"
              style={selected ? { flex: 1, paddingHorizontal: 4 } : undefined}
              onPress={navigate}
            />
          );
        return (
          <Row
            key={destination}
            accessibilityRole="tab"
            selected={selected}
            label={t(label)}
            onPress={navigate}
            style={
              rail
                ? { gap: 12, paddingHorizontal: 14 }
                : {
                    flex: 1,
                    flexDirection: "column",
                    gap: 3,
                    paddingHorizontal: 2,
                    backgroundColor: "transparent",
                  }
            }
          >
            <Icon
              size={rail ? 20 : 22}
              weight={selected ? "fill" : "regular"}
              color={selected ? color.brand : color.muted}
            />
            <Text
              variant={rail ? "label" : "caption"}
              tone={selected ? color.brand : color.muted}
              style={{ fontWeight: selected ? "700" : "500", textAlign: "center" }}
            >
              {t(label)}
            </Text>
          </Row>
        );
      })}
    </View>
  );
}
