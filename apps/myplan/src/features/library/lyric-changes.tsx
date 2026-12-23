import { useRef } from "react";
import { View } from "react-native";
import { Button, styles, Text } from "@/components/controls";
import { Sheet, type SheetExit } from "@/components/sheet";
import { useT } from "@/i18n";
import type { Song } from "@/services/api/routes";
import { color } from "@/theme/tokens";
import { languageNames } from "./lyric-lines";

export function LyricChanges({ rows }: { rows: { before: string; after: string }[] }) {
  const t = useT();
  const cell = { flex: 1, minWidth: 0, paddingVertical: 9, paddingHorizontal: 10 };
  const right = { borderLeftWidth: 1, borderColor: color.line };
  return (
    <View
      role="table"
      accessibilityLabel={t("Lyric changes")}
      style={{ overflow: "hidden", borderRadius: 12, borderWidth: 1, borderColor: color.line }}
    >
      <View role="row" style={{ flexDirection: "row", backgroundColor: color.panel }}>
        <View role="columnheader" style={cell}>
          <Text variant="caption" muted>
            {t("Before")}
          </Text>
        </View>
        <View role="columnheader" style={[cell, right]}>
          <Text variant="caption" tone={color.brand}>
            {t("After")}
          </Text>
        </View>
      </View>
      {rows.map(({ before, after }, i) => (
        <View
          key={[i, before, after].join("/")}
          role="row"
          style={{ flexDirection: "row", borderTopWidth: 1, borderColor: color.line }}
        >
          <View role="cell" style={cell}>
            <Text variant="small" muted selectable>
              {before}
            </Text>
          </View>
          <View role="cell" style={[cell, right]}>
            <Text variant="small" style={{ fontWeight: "600" }} selectable>
              {after}
            </Text>
          </View>
        </View>
      ))}
    </View>
  );
}

// Match by cue ID so inserting a section never marks later lyrics as changed.
// Compare the actual words, separately
// from the service-specific order, before updating the shared library.
export function LibraryChanges({
  before,
  deleted,
  after,
  cancel,
  save,
  disabled,
}: {
  before: Song;
  deleted: string[];
  after: Song;
  cancel: () => void;
  save: () => void;
  disabled: boolean;
}) {
  const t = useT();
  const exit = useRef<SheetExit>(null);
  const changes: { label: string; before: string; after: string }[] = [];
  function add(label: string, from = "", to = "") {
    if (from !== to) changes.push({ label, before: from || "—", after: to || "—" });
  }
  add(t("Song title"), before.name, after.name);
  after.groups.forEach((group) => {
    const prior = before.groups.find((g) => g.id === group.id);
    add(t(prior ? "Lyric heading" : "New song part"), prior?.name, group.name);
    const kept = new Set(group.slides.map((s) => s.id));
    prior?.slides.forEach((slide, n) => {
      if (deleted.includes(slide.id))
        add(
          [group.name, t("Remove slide {{page}}", { page: n + 1 })].join(" · "),
          slide.elements.map((e) => e.text?.text).join("\n"),
          "",
        );
    });
    group.slides.forEach((slide, j) => {
      const pos = prior?.slides.findIndex((p) => p.id === slide.id) ?? -1;
      const original = prior?.slides[pos];
      if (prior && original) {
        let end = pos + 1;
        while (end < prior.slides.length && !kept.has(prior.slides[end].id)) end++;
        const merged = prior.slides.slice(pos, end).filter((s) => !deleted.includes(s.id));
        if (merged.length > 1) {
          const label = [
            group.name,
            t("Merge slides {{pages}}", {
              pages:
                merged.length === end - pos
                  ? [pos + 1, end].join("–")
                  : merged.map((s) => prior.slides.indexOf(s) + 1).join(", "),
            }),
          ].join(" · ");
          const from = merged.map((s) => s.elements[0]?.text?.text).join("\n\n");
          add(label, from, slide.elements[0]?.text?.text);
          return;
        }
      }
      const label = [group.name, t(original ? "Slide {{page}}" : "New slide {{page}}", { page: j + 1 })]
        .filter(Boolean)
        .join(" · ");
      slide.elements.forEach((element, k) => {
        add(label, original?.elements[k]?.text?.text, element.text?.text);
      });
      for (const col of slide.lyricLanguages?.translations ?? []) {
        const prev = original?.lyricLanguages?.translations.find((v) => v.language === col.language);
        add([label, t(languageNames[col.language])].join(" · "), prev?.text, col.text);
      }
    });
  });
  return (
    <Sheet
      exitRef={exit}
      title={t("Update library lyrics?")}
      onDismiss={cancel}
      footer={
        <View style={styles.wrap}>
          <Button label={t("Cancel")} onPress={() => exit.current?.(cancel)} tone="quiet" />
          <Button
            label={t("Update library")}
            disabled={disabled}
            onPress={() => exit.current?.(save)}
            tone="primary"
            style={styles.grow}
          />
        </View>
      }
    >
      <Text>{t("All services that use “{{song}}” will show these changes.", { song: before.name })}</Text>
      {changes.map((row, index) => (
        <View key={[row.label, index].join("/")} style={styles.tight}>
          <Text variant="label">{row.label}</Text>
          <LyricChanges rows={[row]} />
        </View>
      ))}
    </Sheet>
  );
}
