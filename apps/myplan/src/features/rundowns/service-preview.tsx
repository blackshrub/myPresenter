import { LegendList, type LegendListRef } from "@legendapp/list/react-native";
import { useEffect, useRef, useState } from "react";
import { ScrollView, View } from "react-native";
import { Button, Row, styles, Text } from "@/components/controls";
import { ArrowLeft, ArrowRight, CaretDown, ListNumbers, Pause, Play } from "@/components/icons";
import { useLayout } from "@/components/layout";
import { Reveal } from "@/components/motion";
import { Sheet, useSheetExit } from "@/components/sheet";
import { useOpenCardStep } from "@/features/readiness/panel";
import type { Readiness } from "@/features/readiness/readiness";
import { useT } from "@/i18n";
import { usePageKeys } from "@/platform/keyboard";
import type { Item, Segment } from "@/services/api/routes";
import { useUI } from "@/stores/ui";
import { color, radius } from "@/theme/tokens";
import { CategoryMark } from "./category-mark";
import { usePlan } from "./edit";
import {
  categoryOf,
  clock,
  details,
  duration,
  itemLabels,
  itemType,
  locked,
  missingMaterial,
  titleOf,
} from "./model";
import { ServiceMaterial } from "./service-material";

type Cue = { item: Item; group: Segment; title: string; time: string };
function Order({ rows, at, jump }: { rows: Cue[]; at: number; jump: (id: string) => void }) {
  const list = useRef<LegendListRef>(null);
  useEffect(() => {
    list.current?.scrollIndexIntoView({ index: at, animated: false });
  }, [at]);
  return (
    <LegendList
      recycleItems={false}
      ref={list}
      data={rows}
      extraData={at}
      keyExtractor={(row) => row.item.id}
      estimatedItemSize={58}
      nestedScrollEnabled
      contentContainerStyle={{ padding: 4 }}
      renderItem={({ item: row, index }) => {
        const current = at === index;
        return (
          <View>
            {rows[index - 1]?.group !== row.group && (
              <Text
                variant="caption"
                muted
                style={{ marginTop: index ? 16 : 4, marginHorizontal: 10, marginBottom: 5 }}
              >
                {row.group.name}
              </Text>
            )}
            <Row
              label={[row.time, row.group.name, row.title].join(", ")}
              selected={current}
              onPress={() => jump(row.item.id)}
            >
              <Text
                variant="caption"
                tone={current ? color.info : color.muted}
                style={{ fontVariant: ["tabular-nums"], flexShrink: 0 }}
              >
                {row.time}
              </Text>
              <Text variant="label" style={styles.fill}>
                {row.title}
              </Text>
            </Row>
          </View>
        );
      }}
    />
  );
}

export function ServicePreview({ readiness }: { readiness: Readiness }) {
  const { doc, data, show, editable } = usePlan();
  const open = useOpenCardStep();
  const t = useT();
  const { width, height, scale } = useLayout();
  const wide = width >= 760 * scale;
  const active = useUI((s) => s.active);
  const plan = details(doc);
  const rows = doc.segments.flatMap((group) =>
    (group.items ?? []).map((item) => {
      const timing = plan.rows.get(item.id);
      return {
        item,
        group,
        title: titleOf(item, data.presentations),
        time: (timing?.uncertain && timing.time != null ? "≈ " : "") + clock(timing?.time, true),
      };
    }),
  );
  // Keep the preview position separate from the editing selection and Live.
  const [id, select] = useState(rows[0]?.item.id);
  const [playing, play] = useState(false);
  const [exit, leave] = useSheetExit();
  const [picker, pick] = useState(false);
  const at = Math.max(
    0,
    rows.findIndex((row) => row.item.id === id),
  );
  const current = rows[at];
  const next = rows[at + 1];
  const after = next?.item.id;
  useEffect(() => {
    if (!playing) return;
    if (!active || current?.item.id !== id || !after) {
      play(false);
      return;
    }
    const timer = setTimeout(() => select(after), 4000);
    return () => clearTimeout(timer);
  }, [playing, active, current?.item.id, id, after]);
  function jump(target: string) {
    play(false);
    leave(() => {
      select(target);
      pick(false);
    });
  }
  const keys = usePageKeys((by) => {
    if (!picker && rows[at + by]) jump(rows[at + by].item.id);
  });
  const title = t("Preview service");
  const close = () => show("");
  if (!current)
    return (
      <Sheet title={title} onDismiss={close}>
        <Text muted>{t("Add the first card to a segment.")}</Text>
      </Sheet>
    );
  const { item, group } = current;
  const task = readiness.byCard.get(item.id);
  const offer = missingMaterial(item) && task && !task.blocked && !task.action && !task.field;
  const cue = !item.presentation && !item.media && !item.stageNote && !item.liturgyText;
  const category = categoryOf(item, data.presentations);
  const type = itemType(item, data.presentations);
  const total = `${t(plan.uncertain ? "Known duration" : "Total duration")} · ${plan.total}`;
  const position = `${at + 1} / ${rows.length}`;
  // Leave room for one landscape slide and the controls. Keep the top
  // buttons steady as the next card loads, including short and empty cards.
  const hasVisuals =
    rows.some(
      ({ item }) =>
        item.presentation || item.media || item.liturgyText || item.stageNote || item.operatorNote,
    ) || data.speakers?.some((s) => s.document === doc.id && s.order?.length);
  const block = Math.max(
    224,
    Math.min(
      wide ? 480 : hasVisuals ? Math.min(480, (width * 9) / 16 + 195) : 286 * scale,
      height * 0.92 - 194 * scale,
    ),
  );
  const jumpLabel = t("Jump to card");
  const order = <Order rows={rows} at={at} jump={jump} />;
  return (
    <Sheet
      wide
      title={title}
      onDismiss={close}
      status={
        <Text muted variant="small">
          {t("Preview only · Live unchanged")}
        </Text>
      }
      action={
        rows.length > 1 && (
          <Button
            icon={playing ? Pause : Play}
            tone="primary"
            onlyIcon={!wide}
            label={t(playing ? "Pause" : "Play overview")}
            onPress={() => {
              if (!playing && !next) select(rows[0].item.id);
              play(!playing);
            }}
          />
        )
      }
    >
      <View style={{ flexDirection: "row", gap: 20 }}>
        {wide && (
          <View
            style={{
              width: "32%",
              height: block + 76,
              paddingRight: 12,
              borderRightWidth: 1,
              borderColor: color.line,
            }}
          >
            {order}
          </View>
        )}
        <View style={[styles.fill, { gap: 12 }]}>
          <View {...keys} style={styles.between}>
            <Button
              onlyIcon
              label={t("Previous card")}
              icon={ArrowLeft}
              disabled={!at}
              onPress={() => jump(rows[at - 1].item.id)}
            />
            {wide ? (
              <Text variant="label" muted>
                {t("Card {{n}} of {{count}}", { n: at + 1, count: rows.length })}
              </Text>
            ) : (
              <Button
                icon={ListNumbers}
                end={CaretDown}
                label={position}
                accessibilityLabel={`${jumpLabel}, ${position}`}
                tone="quiet"
                style={{ flexShrink: 1 }}
                onPress={() => {
                  play(false);
                  pick(true);
                }}
              />
            )}
            <Button
              onlyIcon
              label={t("Next card")}
              icon={ArrowRight}
              disabled={!next}
              onPress={() => next && jump(next.item.id)}
            />
          </View>
          <ScrollView
            key={item.id}
            nestedScrollEnabled
            style={{ height: block - 62, backgroundColor: color.panel, borderRadius: radius.panel }}
            contentContainerStyle={{
              flexGrow: 1,
              justifyContent: cue ? "center" : "flex-start",
              padding: wide ? 20 : 14,
            }}
            onPointerDownCapture={() => play(false)}
            onFocusCapture={() => play(false)}
          >
            <Reveal style={{ gap: 14 }}>
              <View style={{ gap: 6 }} accessibilityLiveRegion="polite">
                {cue && (
                  <View style={[styles.row, { gap: 7 }]}>
                    <View>
                      <CategoryMark kind={type} />
                    </View>
                    <Text muted variant="caption" style={styles.shrink}>
                      {t(category?.label ?? itemLabels[type])}
                    </Text>
                  </View>
                )}
                <Text variant="small" muted>
                  {[current.time, group.name, item.durationSeconds ? duration(item.durationSeconds) : ""]
                    .filter(Boolean)
                    .join(" · ")}
                </Text>
                <Text
                  variant={width < 380 * scale ? "subheading" : "heading"}
                  accessibilityRole="header"
                  selectable
                >
                  {current.title}
                </Text>
              </View>
              {active && !picker && <ServiceMaterial item={item} title={current.title} playing={playing} />}
              {offer && editable && !locked(item) && !playing && (
                <Button label={task.label} style={{ alignSelf: "flex-start" }} onPress={() => open(task)} />
              )}
              {!!item.operatorNote && (
                <View style={{ gap: 4, borderTopColor: color.line, borderTopWidth: 1, paddingTop: 12 }}>
                  <Text variant="caption" muted>
                    {t("Operator note")}
                  </Text>
                  <Text selectable>{item.operatorNote}</Text>
                </View>
              )}
            </Reveal>
          </ScrollView>
          <View style={{ gap: 2, minHeight: 45 }}>
            <Text variant="small" muted>
              {t(!next ? "End of service" : group !== next.group ? "Next segment" : "Up next")}
            </Text>
            {next && (
              <Text variant="label">
                {(group !== next.group ? `${next.group.name} · ` : "") + next.title}
              </Text>
            )}
          </View>
        </View>
      </View>
      <Text variant="small" muted style={{ textAlign: "center" }}>
        {rows.length > 1 ? `${total} · ${t("4 seconds per card")}` : total}
      </Text>
      {picker && (
        <Sheet exitRef={exit} title={jumpLabel} onDismiss={() => pick(false)}>
          <View
            style={{
              height: Math.min(height * 0.65, (rows.length * 61 + doc.segments.length * 33 + 16) * scale),
            }}
          >
            {order}
          </View>
        </Sheet>
      )}
    </Sheet>
  );
}
