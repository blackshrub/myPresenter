import { tva } from "@gluestack-ui/utils/nativewind-utils";
import type { Icon } from "phosphor-react-native";
import { type ReactNode, type Ref, useContext, useEffect, useId, useState } from "react";
import {
  Image,
  Switch as NativeSwitch,
  Text as NativeText,
  Platform,
  Pressable,
  type PressableProps,
  StyleSheet,
  type SwitchProps,
  TextInput,
  type TextInputProps,
  type TextProps,
  type TextStyle,
  View,
  type ViewStyle,
} from "react-native";
import { useDisplay } from "@/theme/display";
import { color, font, radius, space } from "@/theme/tokens";
import { BusyMark, LaunchTarget } from "./brand";
import { CheckCircle, Info, PencilSimple, WarningCircle } from "./icons";

const typography = {
  title: [28, 35, "700", -0.9],
  heading: [21, 28, "650", -0.52],
  subheading: [17, 23, "600", -0.24],
  item: [16, 21, "600", -0.18],
  body: [15, 22, "400", -0.13],
  label: [14, 20, "600", -0.1],
  small: [13, 19, "400", -0.03],
  caption: [12, 17, "550", 0],
  action: [14, 20, "600", -0.12],
  metric: [15, 21, "550", -0.18],
} as const;
export function Text({
  variant = "body",
  muted,
  tone,
  style,
  ...props
}: TextProps & { variant?: keyof typeof typography; muted?: boolean; tone?: string }) {
  const { textScale } = useDisplay();
  const [size, lineHeight, weight, letterSpacing] = typography[variant];
  return (
    <NativeText
      {...props}
      style={[
        {
          fontSize: size * textScale,
          lineHeight: lineHeight * textScale,
          fontFamily: font,
          letterSpacing,
          flexShrink: 1,
          color: tone ?? (muted ? color.muted : color.ink),
          fontWeight: (Platform.OS === "web"
            ? weight
            : String(Math.round(Number(weight) / 100) * 100)) as TextStyle["fontWeight"],
        },
        style,
      ]}
    />
  );
}
export const styles = StyleSheet.create({
  fill: { flex: 1, minHeight: 0, minWidth: 0 },
  row: { flexDirection: "row", alignItems: "center", gap: space.sm },
  wrap: { flexDirection: "row", alignItems: "center", gap: space.sm, flexWrap: "wrap" },
  between: { flexDirection: "row", alignItems: "center", justifyContent: "space-between", gap: space.sm },
  stack: { gap: space.lg },
  tight: { gap: space.sm },
  grow: { flexGrow: 1, minWidth: 0 },
  shrink: { flexShrink: 1, minWidth: 0 },
  line: { height: 1, backgroundColor: color.line },
  panel: { borderWidth: 1, borderColor: color.line, borderRadius: radius.panel, padding: space.lg },
  center: { flex: 1, alignItems: "center", justifyContent: "center", padding: space.xl, gap: space.md },
});

// Set both track colors explicitly. With an empty color map React Native
// Web draws a transparent track. It also uses a separate active thumb prop.
const webSwitch = Platform.OS === "web" ? { activeThumbColor: color.page } : {};
export function Switch(props: SwitchProps) {
  return (
    <NativeSwitch
      {...props}
      {...webSwitch}
      trackColor={{ true: color.ink, false: color.field }}
      thumbColor={color.page}
      style={[Platform.OS === "web" && { height: 26 }, props.disabled && { opacity: 0.55 }, props.style]}
    />
  );
}

export function Mark({ large = false }: { large?: boolean }) {
  const { textScale } = useDisplay();
  const target = useContext(LaunchTarget);
  const side = large ? 37 : 30;
  return (
    <View style={styles.row} accessible accessibilityLabel="myPlan">
      <View ref={target} collapsable={false} style={{ opacity: target ? 0 : 1 }}>
        <Image
          source={require("../../assets/icon.png")}
          style={{ width: side, height: side, borderRadius: side * 0.23 }}
        />
      </View>
      <Text
        style={{
          fontSize: (large ? 28 : 22) * textScale,
          lineHeight: (large ? 36 : 30) * textScale,
          fontWeight: "500",
          letterSpacing: -1.3,
        }}
      >
        my<NativeText style={{ fontWeight: "800" }}>Plan</NativeText>
      </Text>
    </View>
  );
}

type Tone = "primary" | "secondary" | "quiet" | "danger" | "active";
type ControlProps = Omit<PressableProps, "children" | "style" | "onPress"> & {
  label: string;
  icon?: Icon;
  end?: Icon;
  onlyIcon?: boolean;
  busy?: boolean;
  selected?: boolean;
  tone?: Tone;
  small?: boolean;
  stretch?: boolean;
  onPress: () => void;
  style?: ViewStyle;
  ref?: Ref<React.ComponentRef<typeof View>>;
};
const action = tva({
  base: "flex-row items-center justify-center gap-2",
  variants: { small: { true: "py-1", false: "py-2" } },
});
// React Native Web maps ARIA attributes directly. A toggle button exposes
// pressed on the Web, whereas a tab exposes selected on every platform.
function selectionProps(role: PressableProps["accessibilityRole"], selected?: boolean) {
  if (selected == null || Platform.OS !== "web") return {};
  return role === "tab" ? { "aria-selected": selected } : { "aria-pressed": selected };
}
export function Button({
  label,
  onPress,
  icon: Glyph,
  end: End,
  onlyIcon,
  busy = false,
  selected,
  small = false,
  disabled,
  tone = "secondary",
  style,
  stretch = false,
  ref,
  ...props
}: ControlProps) {
  const [over, setOver] = useState(false);
  const filled = tone === "primary" || tone === "danger";
  const fg = filled ? "white" : color.ink;
  const bg =
    tone === "primary"
      ? color.brand
      : tone === "danger"
        ? color.danger
        : tone === "active" || selected
          ? color.selected
          : tone === "quiet"
            ? "transparent"
            : color.page;
  const side = small && Platform.OS === "web" ? 34 : 44;
  const off = disabled === true || busy;
  const hint = onlyIcon && Platform.OS === "web" ? { title: label } : {};
  return (
    <Pressable
      ref={ref}
      accessibilityRole="button"
      accessibilityLabel={label}
      disabled={off}
      {...hint}
      {...props}
      accessibilityState={{ ...props.accessibilityState, disabled: off, busy, selected }}
      aria-expanded={props.accessibilityState?.expanded}
      aria-busy={busy || undefined}
      {...selectionProps(props.accessibilityRole, selected)}
      onPress={onPress}
      onHoverIn={() => setOver(true)}
      onHoverOut={() => setOver(false)}
      className={action({ small })}
      style={({ pressed }) => [
        {
          minHeight: side,
          maxWidth: "100%",
          minWidth: side,
          alignSelf: stretch ? "stretch" : undefined,
          borderWidth: tone === "secondary" ? 1 : 0,
          borderColor: color.edge,
          borderRadius: radius.control,
          paddingHorizontal: onlyIcon ? 6 : small ? 10 : 15,
          backgroundColor: filled ? bg : pressed ? color.selected : over && !off ? color.hover : bg,
          opacity: busy ? 1 : off ? 0.48 : filled ? (pressed ? 0.75 : over ? 0.88 : 1) : 1,
        },
        style,
      ]}
    >
      {busy ? (
        <BusyMark ink={fg} />
      ) : Glyph ? (
        <Glyph
          color={fg}
          size={onlyIcon ? (small ? 19 : 23) : small ? 17 : 20}
          weight={selected ? "fill" : onlyIcon && filled ? "bold" : "regular"}
        />
      ) : null}
      {!onlyIcon && (
        <Text variant="action" tone={fg} style={{ textAlign: "center" }}>
          {label}
        </Text>
      )}
      {End && !busy && <End size={16} color={fg} />}
    </Pressable>
  );
}

export function Row({
  children,
  onPress,
  label,
  selected,
  disabled,
  style,
  ...rest
}: Omit<PressableProps, "children" | "style"> & {
  label: string;
  children: ReactNode;
  selected?: boolean;
  style?: ViewStyle;
  ref?: Ref<React.ComponentRef<typeof View>>;
}) {
  const [over, setOver] = useState(false);
  const id = useId();
  const describe = Platform.OS === "web" && rest.accessibilityHint;
  return (
    <Pressable
      aria-describedby={describe ? id : undefined}
      accessibilityRole="button"
      accessibilityLabel={label}
      {...rest}
      onPress={onPress}
      disabled={disabled}
      accessibilityState={{ ...rest.accessibilityState, selected, disabled: !!disabled }}
      aria-expanded={rest.accessibilityState?.expanded}
      {...selectionProps(rest.accessibilityRole, selected)}
      onHoverIn={() => setOver(true)}
      onHoverOut={() => setOver(false)}
      style={({ pressed }) => [
        styles.row,
        {
          minHeight: 44,
          paddingVertical: 9,
          paddingHorizontal: 10,
          borderRadius: radius.field,
          backgroundColor:
            selected || pressed ? color.selected : over && !disabled ? color.hover : "transparent",
          opacity: disabled ? 0.52 : 1,
        },
        style,
      ]}
    >
      {children}
      {!!describe && (
        <NativeText nativeID={id} style={{ display: "none" }}>
          {describe}
        </NativeText>
      )}
    </Pressable>
  );
}
export function Field({
  label,
  error,
  helper,
  hiddenLabel,
  labelMark,
  prefix,
  trailing,
  wrapValue,
  inlineEdit,
  ref,
  style,
  ...input
}: TextInputProps & {
  label: string;
  error?: string;
  helper?: string;
  hiddenLabel?: boolean;
  labelMark?: ReactNode;
  prefix?: string;
  trailing?: ReactNode;
  wrapValue?: boolean;
  inlineEdit?: boolean | "lines";
  ref?: Ref<React.ComponentRef<typeof TextInput>>;
}) {
  const { textScale } = useDisplay();
  const id = useId();
  const [focused, setFocused] = useState(false);
  // An empty prefix keeps the same text input mounted when a dial code disappears.
  const grouped = prefix !== undefined || trailing !== undefined;
  const resting = inlineEdit && !!input.value?.trim() && !focused && !error;
  const pencil = inlineEdit === true && !grouped;
  const borderColor = error ? color.danger : focused ? color.focus : resting ? "transparent" : color.field;
  const backgroundColor = resting || input.editable === false ? color.panel : color.page;
  // Wrapped titles use a multiline native control. Fit exactly one line and
  // two equal insets before it grows, including the group border only once.
  const lineHeight = 24 * textScale;
  const border = grouped ? 0 : 1;
  const longText = input.multiline && !wrapValue;
  const ring = focused && Platform.OS !== "web" ? { boxShadow: `0 0 0 1px ${borderColor}` } : undefined;
  const control = (
    <TextInput
      ref={ref}
      accessibilityLabel={label}
      accessibilityHint={error ?? helper}
      aria-describedby={error || helper ? `${id}-hint` : undefined}
      aria-invalid={!!error}
      placeholderTextColor={color.muted}
      autoCapitalize="sentences"
      {...input}
      {...(wrapValue && {
        multiline: true,
        scrollEnabled: false,
        returnKeyType: input.returnKeyType ?? "done",
        submitBehavior: "blurAndSubmit",
        ...(Platform.OS === "web" && {
          numberOfLines: 1,
          blurOnSubmit: true,
          onSubmitEditing: input.onSubmitEditing ?? (() => {}),
        }),
        onChangeText: (value: string) => input.onChangeText?.(value.replace(/\r?\n/g, " ")),
      })}
      onFocus={(e) => {
        setFocused(true);
        input.onFocus?.(e);
      }}
      onBlur={(e) => {
        setFocused(false);
        input.onBlur?.(e);
      }}
      style={[
        {
          color: color.ink,
          backgroundColor,
          fontSize: 16 * textScale,
          fontFamily: font,
          minHeight: longText ? 100 : lineHeight + 20 + 2 * border,
          ...(wrapValue && { lineHeight }),
          includeFontPadding: false,
          borderColor,
          borderWidth: border,
          borderRadius: radius.field,
          paddingVertical: 10,
          paddingHorizontal: 12,
          textAlignVertical: longText ? "top" : "center",
        },
        grouped ? { flex: 1, minWidth: 0, paddingRight: trailing ? 0 : 12 } : undefined,
        style,
        pencil && { paddingLeft: 12, paddingRight: 38 },
        !grouped && ring,
      ]}
    />
  );
  return (
    <View style={{ gap: 6, minWidth: 0 }}>
      {!hiddenLabel && (
        <View style={styles.row}>
          {labelMark}
          <Text variant="label" nativeID={id} style={styles.shrink}>
            {label}
          </Text>
        </View>
      )}
      {grouped ? (
        <View
          {...(Platform.OS === "web" && { dataSet: { fieldGroup: "true" } })}
          style={{
            flexDirection: "row",
            alignItems: "center",
            borderRadius: radius.field,
            borderColor,
            borderWidth: 1,
            backgroundColor,
            ...ring,
          }}
        >
          {prefix ? (
            <View
              aria-hidden
              pointerEvents="none"
              style={{ paddingHorizontal: 12, borderRightWidth: 1, borderColor: color.edge }}
            >
              <Text variant="metric" style={{ fontVariant: ["tabular-nums"] }}>
                {prefix}
              </Text>
            </View>
          ) : null}
          {control}
          {trailing}
        </View>
      ) : pencil ? (
        <View style={{ justifyContent: "center" }}>
          {control}
          {resting && input.editable !== false && (
            <View
              pointerEvents="none"
              aria-hidden
              style={{ position: "absolute", right: 12, ...(longText && { top: 14 }) }}
            >
              <PencilSimple size={16} color={color.muted} />
            </View>
          )}
        </View>
      ) : (
        control
      )}
      {error ? (
        <Text nativeID={`${id}-hint`} accessibilityRole="alert" tone={color.danger} variant="small">
          {error}
        </Text>
      ) : helper ? (
        <Text nativeID={`${id}-hint`} muted variant="small">
          {helper}
        </Text>
      ) : null}
    </View>
  );
}
export function Notice({
  children,
  tone = "info",
  action,
}: {
  children: ReactNode;
  tone?: "fault" | "ok" | "info" | "wait";
  action?: ReactNode;
}) {
  const [foreground, backgroundColor] =
    tone === "fault"
      ? [color.danger, color.dangerBg]
      : tone === "ok"
        ? [color.good, color.goodBg]
        : tone === "wait"
          ? [color.wait, color.waitBg]
          : [color.body, color.panel];
  const Glyph = tone === "fault" ? WarningCircle : tone === "ok" ? CheckCircle : Info;
  return (
    <View style={[styles.tight, { backgroundColor, padding: 12, borderRadius: radius.field }]}>
      <View style={[styles.row, { alignItems: "flex-start" }]}>
        <View>
          <Glyph size={18} color={foreground} />
        </View>
        <Text
          accessibilityLiveRegion="polite"
          accessibilityRole={tone === "fault" ? "alert" : undefined}
          variant="small"
          tone={foreground}
        >
          {children}
        </Text>
      </View>
      {action}
    </View>
  );
}
export function Waiting({ label }: { label: string }) {
  // Avoid flashing several stage names on a fast connection.
  const [explain, setExplain] = useState(false);
  useEffect(() => {
    const timer = setTimeout(() => setExplain(true), 480);
    return () => clearTimeout(timer);
  }, []);
  return (
    <View style={[styles.center, { gap: 16, backgroundColor: color.page }]}>
      <View style={{ backgroundColor: color.ink, borderRadius: 13 }}>
        <BusyMark size={56} />
      </View>
      <Text
        accessibilityLiveRegion="polite"
        muted
        style={{ opacity: explain ? 1 : 0 }}
        aria-hidden={!explain}
      >
        {label}
      </Text>
    </View>
  );
}
