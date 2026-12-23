import { useRef, useState } from "react";
import { View } from "react-native";
import { Button, Row, styles, Text } from "@/components/controls";
import { CheckCircle } from "@/components/icons";
import { useLayout } from "@/components/layout";
import { Sheet, type SheetExit } from "@/components/sheet";
import { useT } from "@/i18n";
import type { Language, Song } from "@/services/api/routes";
import { color, radius } from "@/theme/tokens";
import { languageNames } from "./lyric-lines";

type Difference = {
  section?: string;
  slide?: number;
  line?: number;
  language?: Language;
  booth: string;
  draft: string;
};
type Side = "booth" | "draft";

// Key sections and cues by identity, never by their position in a repeated order.
// Only rebuild the words. Settings and any newly published slides stay with the booth.
export function mergeLyrics(current: Song, draft: Song, choices: Record<number, Side>) {
  const rows: Difference[] = [];
  const result: Song = JSON.parse(JSON.stringify(current));
  function pick(row: Difference) {
    if (row.booth === row.draft) return row.booth;
    const index = rows.push(row) - 1;
    return row[choices[index] ?? "booth"];
  }
  if (current.id !== draft.id) return;
  result.name = pick({ booth: current.name, draft: draft.name });
  for (const group of draft.groups) {
    const dest = result.groups.find((g) => g.id === group.id);
    if (!dest) return;
    const section = dest.name;
    dest.name = pick({ section, booth: section, draft: group.name });
    for (const slide of group.slides) {
      const index = dest.slides.findIndex((s) => s.id === slide.id);
      const page = dest.slides[index];
      if (!page || slide.elements.length !== page.elements.length) return;
      const a = page.lyricLanguages,
        b = slide.lyricLanguages;
      if (a && b && a.source !== b.source) return;
      const pair = a ?? b;
      const at = { section, slide: index + 1 };
      function lines(booth: string, mine: string, language?: Language) {
        const left = booth.split("\n"),
          right = mine.split("\n");
        return Array.from({ length: Math.max(left.length, right.length) }, (_, n) =>
          pick({ ...at, language, line: n + 1, booth: left[n] ?? "", draft: right[n] ?? "" }),
        )
          .filter((v, n) => v !== "" || (n < left.length && n < right.length))
          .join("\n");
      }
      for (const [i, element] of page.elements.entries()) {
        const old = slide.elements[i].text;
        if (!old || !element.text) return;
        if (pair && old.text.split("\n").length !== element.text.text.split("\n").length) return;
        element.text.text = lines(element.text.text, old.text, pair?.source);
      }
      if (!pair) continue;
      // A PIC can be halfway through adding a column when the operator corrects
      // the source. Retain its empty cells, so the editor can still guide completion.
      const translations = (a?.translations ?? []).map((c) => ({ ...c }));
      for (const column of b?.translations ?? []) {
        const other = translations.find((c) => c.language === column.language);
        if (other) {
          if (other.text.split("\n").length !== column.text.split("\n").length) return;
          other.text = lines(other.text, column.text, column.language);
        } else translations.push({ ...column });
      }
      page.lyricLanguages = { ...pair, translations };
    }
  }
  return { rows, result };
}

export function LyricMerge({
  current,
  draft,
  queued,
  close,
  apply,
}: {
  current: Song;
  draft: Song;
  queued: boolean;
  close: () => void;
  apply: (song: Song) => void;
}) {
  const t = useT();
  const exit = useRef<SheetExit>(null);
  const [chosen, choose] = useState<Record<number, Side>>({});
  const { width, scale } = useLayout();
  const narrow = width < 340 * scale;
  const merged = mergeLyrics(current, draft, chosen);
  const rows = merged?.rows ?? [];
  const done = Object.keys(chosen).length;
  return (
    <Sheet
      exitRef={exit}
      wide
      expanded={rows.length > 3}
      title={t("Compare lyrics")}
      onDismiss={close}
      footer={
        merged && (
          <View style={styles.tight}>
            {rows.length > 0 && (
              <Text variant="caption" muted accessibilityLiveRegion="polite">
                {t("{{done}} of {{total}} selected", { done, total: rows.length })}
              </Text>
            )}
            <Button
              tone="primary"
              disabled={done !== rows.length}
              label={t(queued ? "Update library" : "Use selected lines")}
              onPress={() => exit.current?.(() => apply(merged.result))}
            />
          </View>
        )
      }
    >
      {!merged ? (
        <Text>{t("The slide structure changed. Copy your draft before editing the new version.")}</Text>
      ) : (
        <>
          <Text muted>
            {queued
              ? t("These choices update the library for all services.")
              : rows.length
                ? t("Choose which text to keep in your draft.")
                : t("Your lyrics match. New translation lines will stay in your draft.")}
          </Text>
          {rows.map((row, i) => {
            const title = row.slide
              ? [
                  row.section,
                  t("Slide {{page}}", { page: row.slide }),
                  row.language && t(languageNames[row.language]),
                  t("Line {{number}}", { number: row.line ?? 1 }),
                ]
                  .filter(Boolean)
                  .join(" · ")
              : row.section === undefined
                ? t("Song title")
                : t("Lyric heading");
            return (
              <View key={[i, title].join("/")} style={styles.tight}>
                <Text variant="label">{title}</Text>
                <View style={{ flexDirection: narrow ? "column" : "row", gap: 6 }}>
                  {(["booth", "draft"] as const).map((side) => {
                    const active = chosen[i] === side;
                    const label = side === "booth" ? t("Booth") : t("My draft");
                    const text = row[side] || t("Empty line");
                    return (
                      <Row
                        key={side}
                        label={[label, title, text].join(" · ")}
                        selected={active}
                        onPress={() => choose({ ...chosen, [i]: side })}
                        style={{
                          flex: narrow ? undefined : 1,
                          alignItems: "stretch",
                          flexDirection: "column",
                          gap: 4,
                          borderWidth: 1,
                          borderRadius: radius.field,
                          borderColor: active ? color.brand : color.edge,
                          backgroundColor: active ? color.selected : color.page,
                        }}
                      >
                        <View style={styles.between}>
                          <Text variant="caption" tone={active ? color.brand : color.muted}>
                            {label}
                          </Text>
                          {active && <CheckCircle size={16} color={color.brand} weight="fill" />}
                        </View>
                        <Text>{text}</Text>
                      </Row>
                    );
                  })}
                </View>
              </View>
            );
          })}
        </>
      )}
    </Sheet>
  );
}
