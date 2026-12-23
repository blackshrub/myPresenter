import { useRef, useState } from "react";
import { View } from "react-native";
import { Button, Row, styles, Text } from "@/components/controls";
import { DotsThree, Rows, Scissors, Trash } from "@/components/icons";
import { Reveal } from "@/components/motion";
import { Sheet, type SheetExit, useSheetExit } from "@/components/sheet";
import { useT } from "@/i18n";
import { focusAction } from "@/platform/focus";
import type { SongGroup } from "@/services/api/routes";
import { color } from "@/theme/tokens";
import { columns, gap } from "./lyric-lines";
import { breakAt, canMerge, removeLyricSlide, savedBlock, slideLines } from "./lyric-pages";

export function SlideEditor({
  group,
  original,
  deleted,
  protectedIds,
  canDropPart,
  close,
  apply,
}: {
  group: SongGroup;
  original?: SongGroup;
  deleted: string[];
  protectedIds?: string[];
  canDropPart: boolean;
  close: () => void;
  apply: (value: SongGroup, deleted: string[]) => void;
}) {
  const t = useT();
  const exit = useRef<SheetExit>(null);
  const [draft, set] = useState(group);
  const [removed, markRemoved] = useState(deleted);
  const [index, options] = useState<number>();
  const [optionExit, leave] = useSheetExit();
  const total = draft.slides.length;
  const allowBreaks = !gap(draft, {}) && !original?.slides.some((s) => s.lyricLanguages);
  const saved = original && { ...original, slides: original.slides.filter((s) => !removed.includes(s.id)) };
  const target = index === undefined ? undefined : draft.slides[index];
  const ids = target ? savedBlock(draft, target, saved) : [];
  const drop = total === 1 && canDropPart;
  const locked =
    ids.some((id) => protectedIds?.includes(id)) ||
    (ids.length > 0 && (target?.lyricLanguages || target?.elements.length !== 1));
  const needsSlide =
    !drop &&
    (total === 1 ||
      (ids.length > 0 &&
        !draft.slides.some(
          (s) => s !== target && saved?.slides.some((p) => p.id === s.id) && slideLines(s).join("").trim(),
        )));
  const reason = locked
    ? t("This slide has booth settings or references. Remove it in myPresenter.")
    : needsSlide
      ? t(
          ids.length
            ? "Keep at least one saved slide in each song part."
            : "Keep at least one slide in each song part.",
        )
      : "";
  function dismiss() {
    options(undefined);
    focusAction(["slide-options", index].join("-"), true);
  }
  function remove() {
    if (index === undefined || reason) return;
    const next = removeLyricSlide(draft, index);
    const deletedIds = [...removed, ...ids];
    options(undefined);
    if (drop) {
      exit.current?.(() => apply(next, deletedIds));
      return;
    }
    set(next);
    markRemoved(deletedIds);
    focusAction(["slide-options", Math.min(index, next.slides.length - 1)].join("-"), true);
  }
  const changed = JSON.stringify(draft.slides) !== JSON.stringify(group.slides);
  function boundary(i: number, at: number, line?: string) {
    const label = at ? t("Split here") : t("Merge slides");
    const Icon = at ? Scissors : Rows;
    function press() {
      const next = breakAt(draft, i, at, saved);
      if (next === draft) return;
      set(next);
      focusAction(
        at ? ["merge", i].join("-") : ["split", i, slideLines(draft.slides[i]).length].join("-"),
        true,
      );
    }
    return (
      <Row
        label={label}
        testID={at ? ["split", i, at].join("-") : ["merge", i].join("-")}
        accessibilityHint={
          line
            ? [t("Start the next slide with"), line].join(" ")
            : t("Slide {{page}}", { page: [i + 1, i + 2].join(" + ") })
        }
        style={{ paddingHorizontal: 6, paddingVertical: 4, gap: 8 }}
        onPress={press}
      >
        <View style={[styles.line, { flexGrow: 1 }]} />
        <Icon size={16} color={color.brand} />
        <Text variant="small" style={{ fontWeight: "600", flexShrink: 1 }} tone={color.brand}>
          {label}
        </Text>
        <View style={[styles.line, { flexGrow: 1 }]} />
      </Row>
    );
  }
  return (
    <Sheet
      exitRef={exit}
      title={group.name || t("Arrange slides")}
      status={
        <Text muted variant="small" accessibilityLiveRegion="polite">
          {[
            group.name ? t("Arrange slides") : "",
            t(total === 1 ? "1 slide" : "{{count}} slides", { count: total }),
          ]
            .filter(Boolean)
            .join(" · ")}
        </Text>
      }
      onDismiss={close}
      expanded={group.slides.length > 4}
      footer={
        <View style={styles.wrap}>
          <Button label={t("Cancel")} tone="quiet" onPress={() => exit.current?.(close)} />
          <Button
            style={styles.grow}
            label={t("Apply")}
            disabled={!changed}
            tone="primary"
            onPress={() => exit.current?.(() => apply(draft, removed))}
          />
        </View>
      }
    >
      <Reveal scene={draft.slides.map((s) => slideLines(s).length).join("-")} distance={3} fromOpacity={0.68}>
        {draft.slides.map((slide, i) => {
          const lines = slideLines(slide);
          if (!slide.elements.length) return null;
          const merge = allowBreaks && canMerge(slide, draft.slides[i + 1]);
          const translations = columns(slide).filter((c) => c.language !== slide.lyricLanguages?.source);
          return (
            <View key={slide.id}>
              <View style={{ padding: 14, gap: 6, backgroundColor: color.panel, borderRadius: 14 }}>
                <View style={[styles.between, { marginTop: -10, marginBottom: -6, marginRight: -10 }]}>
                  <Text variant="caption" tone={color.brand} style={styles.shrink}>
                    {t("Slide {{page}}", { page: i + 1 })}
                  </Text>
                  <Button
                    onlyIcon
                    small
                    tone="quiet"
                    icon={DotsThree}
                    testID={["slide-options", i].join("-")}
                    label={t("Slide {{page}} options", { page: i + 1 })}
                    onPress={() => options(i)}
                  />
                </View>
                {!lines.length &&
                  slide.elements.map((e, k) => <Text key={[slide.id, k].join("-")}>{e.text?.text}</Text>)}
                {lines.length === 1 && !lines[0] && <Text muted>{t("Empty slide")}</Text>}
                {lines.map((line, n) => (
                  <View key={[slide.id, n].join("-")}>
                    {allowBreaks &&
                      n > 0 &&
                      !!line.trim() &&
                      !!lines.slice(0, n).join("").trim() &&
                      boundary(i, n, line)}
                    {(!!line || lines.length > 1) && <Text>{line}</Text>}
                    {translations.map((col) => (
                      <Text key={col.language} variant="small" muted>
                        {col.rows[n]}
                      </Text>
                    ))}
                  </View>
                ))}
              </View>
              {i + 1 < total && (merge ? boundary(i, 0) : <View style={{ height: 12 }} />)}
            </View>
          );
        })}
      </Reveal>
      {target && index !== undefined && (
        <Sheet
          exitRef={optionExit}
          title={
            reason
              ? t("Slide {{page}}", { page: index + 1 })
              : drop
                ? t("Remove {{section}}?", { section: group.name || t("Unlabeled lyrics") })
                : t("Remove slide {{page}}?", { page: index + 1 })
          }
          onDismiss={dismiss}
          footer={
            <View style={styles.wrap}>
              <Button label={t(reason ? "Close" : "Cancel")} tone="quiet" onPress={() => leave(dismiss)} />
              {!reason && (
                <Button
                  style={styles.grow}
                  tone="danger"
                  icon={Trash}
                  label={t(drop ? "Remove song part" : "Remove slide")}
                  onPress={() => leave(remove)}
                />
              )}
            </View>
          }
        >
          <View style={[styles.tight, { padding: 14, backgroundColor: color.panel, borderRadius: 14 }]}>
            <Text variant="caption" tone={color.brand}>
              {[group.name, t("Slide {{page}}", { page: index + 1 })].filter(Boolean).join(" · ")}
            </Text>
            <Text>
              {target.elements
                .map((e) => e.text?.text)
                .join("\n")
                .trim() || t("Empty slide")}
            </Text>
            {target.lyricLanguages?.translations.map((c) =>
              c.text.trim() ? (
                <Text muted key={c.language}>
                  {c.text}
                </Text>
              ) : null,
            )}
          </View>
          {!!reason && <Text>{reason}</Text>}
        </Sheet>
      )}
    </Sheet>
  );
}
