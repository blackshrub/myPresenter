import type { ComponentProps } from "react";
import { View } from "react-native";
import { Field, styles, Text } from "@/components/controls";
import { useLayout } from "@/components/layout";
import { Reveal } from "@/components/motion";
import { useT } from "@/i18n";
import { color } from "@/theme/tokens";
import { clock, type details } from "./model";

export function EndEstimate({ timing }: { timing: ReturnType<typeof details> }) {
  const t = useT();
  const { missing, end, target, over } = timing;
  if (!missing && end == null) return null;
  const finish = missing
    ? t(missing === 1 ? "1 card needs a duration" : "{{count}} cards need a duration", { count: missing })
    : t("Ends {{time}}", { time: clock(end, true) });
  // An incomplete plan can already exceed its target, but cannot promise time to spare.
  const difference = over
    ? t("{{minutes}} min over target", { minutes: over })
    : missing || end == null || target == null
      ? ""
      : target === end
        ? t("On target")
        : t("{{minutes}} min to spare", { minutes: target - end });
  const summary = [finish, difference].filter(Boolean).join(" · ");
  return (
    <Reveal scene={summary} duration={130} distance={2} style={{ maxWidth: "100%" }}>
      <Text
        testID="end-estimate"
        variant="small"
        tone={over ? color.wait : color.body}
        accessibilityLiveRegion="polite"
        style={{ fontVariant: ["tabular-nums"] }}
      >
        {summary}
      </Text>
    </Reveal>
  );
}

export function MinuteField({
  label,
  beside,
  hiddenLabel,
  ...input
}: ComponentProps<typeof Field> & { beside?: boolean }) {
  const t = useT();
  const { scale } = useLayout();
  const control = (
    <View style={{ width: 112 * scale, maxWidth: "100%" }}>
      <Field
        {...input}
        label={label}
        hiddenLabel={beside || hiddenLabel}
        accessibilityLabel={t("{{label}} in minutes", { label })}
        keyboardType="number-pad"
        inputMode="numeric"
        selectTextOnFocus
        autoCorrect={false}
        returnKeyType="done"
        placeholder="—"
        style={{ textAlign: "center", paddingLeft: 6, fontVariant: ["tabular-nums"] }}
        trailing={
          <Text aria-hidden muted variant="small" style={{ paddingRight: 10 }}>
            {t("min")}
          </Text>
        }
      />
    </View>
  );
  return beside ? (
    <View style={[styles.wrap, { justifyContent: "space-between" }]}>
      <Text variant="label" style={styles.shrink}>
        {label}
      </Text>
      {control}
    </View>
  ) : (
    control
  );
}
