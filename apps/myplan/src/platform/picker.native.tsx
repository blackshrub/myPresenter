import DateTimePicker from "@expo/ui/community/datetime-picker";
import { useState } from "react";
import { Keyboard, Modal, Platform, Pressable, ScrollView, StyleSheet, View } from "react-native";
import { Button, styles, Text } from "@/components/controls";
import { useLocale, useT } from "@/i18n";
import { useDisplay } from "@/theme/display";
import { color, radius } from "@/theme/tokens";
import type { PickerProps } from "./picker-types";

const two = (n: number) => String(n).padStart(2, "0");

export function Picker({ trigger, ...props }: PickerProps) {
  const [open, setOpen] = useState(false);
  return (
    <>
      {trigger(() => {
        Keyboard.dismiss();
        setOpen(true);
      })}
      {open && <SystemPicker {...props} onDismiss={() => setOpen(false)} />}
    </>
  );
}
function SystemPicker({
  mode,
  label,
  value,
  suggested,
  onChoose,
  onDismiss,
}: Omit<PickerProps, "trigger"> & { onDismiss: () => void }) {
  const initial = value || suggested;

  const t = useT();
  const locale = useLocale();
  const { reduced } = useDisplay();
  const [date, set] = useState(
    () => new Date(mode === "date" ? `${initial}T12:00:00` : `2000-01-01T${initial}:00`),
  );
  const dialog = Platform.OS === "android" && mode === "time";
  function commit(d: Date) {
    onDismiss();
    onChoose(
      mode === "date"
        ? [String(d.getFullYear()).padStart(4, "0"), two(d.getMonth() + 1), two(d.getDate())].join("-")
        : `${two(d.getHours())}:${two(d.getMinutes())}`,
    );
  }
  const control = (
    <DateTimePicker
      value={date}
      mode={mode}
      display={dialog ? "default" : mode === "time" ? "spinner" : "inline"}
      themeVariant="light"
      accentColor={color.focus}
      positiveButton={{ label: t("Done") }}
      negativeButton={{ label: t("Cancel") }}
      is24Hour
      locale={locale.replace("-", "_")}
      presentation={dialog ? "dialog" : "inline"}
      onDismiss={onDismiss}
      onValueChange={(_, next) => (dialog ? commit(next) : set(next))}
    />
  );
  if (dialog) return control;
  // Keep the form in place. A second auto-sized sheet first hides the
  // form, then resizes as SwiftUI reports the calendar's intrinsic height.
  return (
    <Modal
      transparent
      presentationStyle="overFullScreen"
      animationType={reduced ? "none" : "fade"}
      onRequestClose={onDismiss}
    >
      <View style={{ flex: 1, justifyContent: "center", alignItems: "center", padding: 12 }}>
        <Pressable
          accessible={false}
          style={[StyleSheet.absoluteFill, { backgroundColor: "rgba(0,0,0,0.35)" }]}
          onPress={onDismiss}
        />
        <View
          accessibilityViewIsModal
          onAccessibilityEscape={onDismiss}
          style={{
            width: "100%",
            maxWidth: 390,
            maxHeight: "90%",
            backgroundColor: color.page,
            borderRadius: radius.panel,
            padding: 12,
          }}
        >
          <View style={styles.between}>
            <Button label={t("Cancel")} tone="quiet" onPress={onDismiss} />
            <Text accessibilityRole="header" variant="label">
              {label}
            </Text>
            <Button label={t("Done")} tone="primary" small onPress={() => commit(date)} />
          </View>
          <ScrollView
            bounces={false}
            contentContainerStyle={{ minHeight: mode === "date" ? 360 : 216, justifyContent: "center" }}
          >
            {control}
          </ScrollView>
        </View>
      </View>
    </Modal>
  );
}
