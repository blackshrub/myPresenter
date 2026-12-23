import { useImperativeHandle, useLayoutEffect, useRef, useState } from "react";
import { Keyboard, type TextInput, View } from "react-native";
import { Choices } from "@/components/choices";
import { Button, Field, Row, styles, Text } from "@/components/controls";
import { Copy, Plus, Rows, Scissors } from "@/components/icons";
import { useLayout } from "@/components/layout";
import { Disclosure, Reveal } from "@/components/motion";
import { useT } from "@/i18n";
import { color } from "@/theme/tokens";
import { NewSection } from "./lyric-section";
import { parseLyrics } from "./lyric-text";

// Match the gateway limit in Unicode code points without truncating a paste.
export const tooLong = (text: string) => text.length > 32000 && Array.from(text).length > 32000;

export type TextActions = { add: () => void; split: () => void };
export function TextToolbar({
  actions,
  disabled,
  canSplit = true,
}: {
  actions: React.RefObject<TextActions | null>;
  disabled: boolean;
  canSplit?: boolean;
}) {
  const t = useT();
  return (
    <View style={[styles.wrap, { justifyContent: "space-between", gap: 2 }]}>
      <Button
        small
        icon={Plus}
        tone="quiet"
        label={t("Song part")}
        disabled={disabled}
        onPress={() => actions.current?.add()}
      />
      <Button
        small
        icon={Scissors}
        tone="quiet"
        label={t("Split slide")}
        disabled={disabled || !canSplit}
        onPress={() => actions.current?.split()}
      />
    </View>
  );
}

export function LyricInput({
  actions,
  input,
  value,
  disabled,
  busy,
  lines,
  full,
  change,
  split,
  copy,
}: {
  actions?: React.RefObject<TextActions | null>;
  input: React.RefObject<React.ComponentRef<typeof TextInput> | null>;
  value: string;
  disabled: boolean;
  busy: boolean;
  lines?: number;
  full?: boolean;
  change: (raw: string, auto: boolean) => void;
  split: (n: number) => void;
  copy: () => void;
}) {
  const t = useT();
  const { scale, height } = useLayout();
  const [picker, pick] = useState(false);
  const sections = picker ? parseLyrics(value) : [];
  const [options, show] = useState(false);
  const cursor = useRef(value.length);
  const [caret, move] = useState<number | undefined>(full ? 0 : undefined);
  useLayoutEffect(() => {
    if (caret === undefined) return;
    if (caret !== 0) input.current?.focus();
    cursor.current = caret;
    move(undefined);
  }, [caret, input]);
  // Mark the current line without deleting the selection or cutting a word.
  function insert(label: string) {
    const at = Math.min(cursor.current, value.length);
    const start =
      at === value.length || value[at] === "\n" ? at : at ? value.lastIndexOf("\n", at - 1) + 1 : 0;
    const before = value.slice(0, start);
    const gap = before && !before.endsWith("\n") ? "\n\n" : "";
    const head = [before, gap, "[", label, "]\n"].join("");
    change(head + value.slice(start), false);
    move(head.length);
  }
  function splitSlide() {
    if (!value.trim()) return;
    const at = Math.min(cursor.current, value.length);
    const before = value.slice(0, at);
    const head = `${before.trimEnd()}\n\n`;
    change(head + value.slice(at).trimStart(), false);
    move(head.length);
  }
  const local = useRef<TextActions>(null);
  useImperativeHandle(actions ?? local, () => ({
    add: () => {
      Keyboard.dismiss();
      pick(true);
    },
    split: splitSlide,
  }));
  return (
    <View style={{ gap: 10 }}>
      {picker && (
        <NewSection
          groups={sections.map(({ name }, i) => ({ id: String(i), name, slides: [] }))}
          close={() => pick(false)}
          add={(label) => {
            pick(false);
            insert(label);
          }}
        />
      )}
      {!full && (
        <View style={[styles.between, { minHeight: 36 }]}>
          <Text variant="label">{t("Lyrics")}</Text>
          {!!value.trim() && (
            <Button
              small
              onlyIcon
              icon={Copy}
              tone="quiet"
              label={t("Copy lyrics")}
              disabled={disabled}
              onPress={copy}
            />
          )}
        </View>
      )}
      <Field
        ref={input}
        autoCorrect={false}
        spellCheck={false}
        autoCapitalize={full ? "none" : "sentences"}
        label={t("Lyrics")}
        hiddenLabel
        inlineEdit="lines"
        testID="raw-lyrics"
        multiline
        editable={!disabled}
        value={value}
        selection={caret === undefined ? undefined : { start: caret, end: caret }}
        onSelectionChange={(e) => {
          cursor.current = e.nativeEvent.selection.start;
        }}
        error={
          !full && tooLong(value)
            ? t("The full text is here. Shorten it to 32,000 characters before processing.")
            : undefined
        }
        placeholder={t("Paste the entire song or type a verse…")}
        style={{
          minHeight: full
            ? Math.max(190, Math.min(460, height * 0.41))
            : Math.max(180, Math.min(310, height * 0.29)),
          maxHeight: full ? Math.max(260, height * 0.55) : Math.max(310, height * 0.41),
          lineHeight: 24 * scale,
          paddingHorizontal: 14,
          paddingVertical: 14,
        }}
        onChangeText={(raw) => change(raw, !value.trim() && raw.trim().includes("\n"))}
      />
      {full ? (
        <Text variant="caption" muted>
          {t("A blank line starts a new slide.")}
        </Text>
      ) : (
        <>
          <TextToolbar actions={local} disabled={disabled || busy} canSplit={!!value.trim()} />
          <View style={styles.line} />
          <Row
            label={t("Lines per slide")}
            accessibilityHint={lines ? String(lines) : t("Auto")}
            accessibilityState={{ expanded: options }}
            disabled={disabled || busy}
            onPress={() => show(!options)}
            style={{ paddingHorizontal: 2 }}
          >
            <Rows size={20} color={color.body} />
            <View style={[styles.fill, styles.wrap, { justifyContent: "space-between", rowGap: 1 }]}>
              <Text variant="label">{t("Lines per slide")}</Text>
              <Text variant="label" tone={color.brand}>
                {lines || t("Auto")}
              </Text>
            </View>
            <Disclosure open={options} />
          </Row>
          {options && (
            <Reveal distance={5} fromOpacity={0.58}>
              <Choices
                fill
                label={t("Lines per slide")}
                value={String(lines ?? 0)}
                options={["0", "1", "2", "3", "4"].map((id) => ({ id, label: id === "0" ? t("Auto") : id }))}
                onChange={(n) => {
                  split(Number(n));
                  show(false);
                }}
                disabled={disabled || busy}
              />
            </Reveal>
          )}
        </>
      )}
    </View>
  );
}
