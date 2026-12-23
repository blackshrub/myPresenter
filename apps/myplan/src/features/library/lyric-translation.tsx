import { type TextInput, View } from "react-native";
import { Field, styles } from "@/components/controls";
import { useLayout } from "@/components/layout";
import { useT } from "@/i18n";
import type { Language, SongGroup, SongSlide } from "@/services/api/routes";
import { type Counts, columns, languageNames, setLine } from "./lyric-lines";

export function PairedSlide({
  group,
  slide,
  index,
  counts,
  disabled,
  change,
  report,
  inputs,
  advance,
  onFocus,
}: {
  group: SongGroup;
  slide: SongSlide;
  index: number;
  counts: Counts;
  disabled: boolean;
  onFocus: (id: string) => void;
  advance: (language: Language) => void;
  inputs: Map<string, React.ComponentRef<typeof TextInput>>;
  change: (group: SongGroup) => void;
  report: (message: string) => void;
}) {
  const t = useT();
  const { width, scale } = useLayout();
  // Editing always puts the source first, even if the booth projects a translation first.
  const fields = columns(slide, counts);
  const source = fields.findIndex((c) => c.language === slide.lyricLanguages?.source);
  if (source > 0) fields.unshift(fields.splice(source, 1)[0]);
  const vertical = width < (fields.length === 3 ? 540 : 310) * scale;
  return (
    <View style={styles.tight}>
      {fields[0]?.rows.map((_, n) => {
        const position = [group.name, `${index + 1}.${n + 1}`].join(" · ");
        return (
          <View key={position} style={{ flexDirection: vertical ? "column" : "row", gap: 8 }}>
            {fields.map((col, i) => {
              const name = t(languageNames[col.language]);
              const value = col.rows[n];
              const label = `${name} · ${position}`;
              const id = `pair-${slide.id}-${col.language}-${n}`;
              return (
                <View
                  key={col.language}
                  testID={value.trim() ? undefined : "lyric-gap"}
                  style={vertical ? undefined : styles.fill}
                >
                  <Field
                    inlineEdit="lines"
                    label={name}
                    hiddenLabel={!vertical && (n > 0 || index > 0)}
                    accessibilityLabel={label}
                    placeholder={i === 0 ? name : t("Translation")}
                    value={value}
                    editable={!disabled}
                    spellCheck={false}
                    style={{
                      minHeight: 22 * scale + 24,
                      fontSize: 15 * scale,
                      lineHeight: 22 * scale,
                      paddingVertical: 11,
                      paddingHorizontal: 10,
                    }}
                    onFocus={() => onFocus(id)}
                    scrollEnabled={false}
                    multiline
                    testID={id}
                    ref={(node) => {
                      if (node) inputs.set(id, node);
                      else inputs.delete(id);
                    }}
                    returnKeyType="next"
                    submitBehavior="submit"
                    // React Native Web still uses blurOnSubmit for multiline Enter.
                    blurOnSubmit
                    onSubmitEditing={() => {
                      const same = n + 1 < col.rows.length;
                      const next = same ? slide : group.slides.slice(index + 1).find((s) => s.lyricLanguages);
                      if (!next) advance(col.language);
                      else inputs.get(["pair", next.id, col.language, same ? n + 1 : 0].join("-"))?.focus();
                    }}
                    onChangeText={(v) => {
                      const result = setLine(group, counts, slide, col.language, n, v);
                      if (result) change(result);
                      else
                        report(t("Paste one line here, or fill all remaining empty lines in this section."));
                    }}
                  />
                </View>
              );
            })}
          </View>
        );
      })}
    </View>
  );
}
