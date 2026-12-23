import { LegendList, type LegendListRef } from "@legendapp/list/react-native";
import { type ReactNode, useEffect, useEffectEvent, useRef, useState } from "react";
import { View } from "react-native";
import { Button, Row, styles, Text } from "@/components/controls";
import { FormatMark } from "@/components/format-mark";
import {
  CaretRight,
  Lock,
  Paperclip,
  PencilLine,
  PencilSimple,
  Plus,
  PushPin,
  Timer,
  WarningCircle,
} from "@/components/icons";
import { useLayout } from "@/components/layout";
import { Drag, ReorderRow, useReorder } from "@/components/reorder";
import { PendingSlide, transferName } from "@/features/attachments/activity";
import { useTransfers } from "@/features/attachments/provider";
import { receiptLabel, transferLabel } from "@/features/attachments/receipt";
import type { Readiness } from "@/features/readiness/readiness";
import { useT } from "@/i18n";
import { rowKeys } from "@/platform/keyboard";
import { getPref, setPref } from "@/platform/preferences";
import type { Item, Segment } from "@/services/api/routes";
import { useService } from "@/services/sync/connection";
import { color } from "@/theme/tokens";
import { CardField, type CardProperty } from "./card-field";
import { CategoryMark, cardAppearance } from "./category-mark";
import { usePlan } from "./edit";
import { EndEstimate } from "./minute-field";
import {
  attachmentsFor,
  cardTime,
  categoryOf,
  clock,
  dateLabel,
  details,
  duration,
  itemLabels,
  locked,
  titleOf,
} from "./model";
import { ServiceClock } from "./service-clock";

type Line = { id: string; segment: Segment; card?: Item };
export function Timeline({ recovery, readiness }: { recovery: ReactNode; readiness: Readiness }) {
  const {
    doc,
    data,
    live,
    booth,
    reachable,
    selected,
    selectedRow,
    choose,
    editable,
    move,
    add,
    segment,
    job,
    pending,
    show,
    pref,
    cards,
    tab,
  } = usePlan();

  const t = useT();
  const uploads = useTransfers();
  const transfers = new Map<string, { label: string; failed: boolean }>();
  for (const row of uploads.imports)
    if (row.doc === doc.id)
      transfers.set(row.item, {
        label: t(row.error ? "Import failed" : "Importing"),
        failed: !!row.error,
      });
  for (const row of uploads.jobs)
    if (row.doc === doc.id)
      transfers.set(row.item, {
        label: transferLabel(row.step),
        failed: row.step === "error" || row.step === "missing",
      });
  const { editorWidth, scale, gutter } = useLayout();
  const compact = editorWidth < 610 * scale;
  const narrow = editorWidth < 365 * scale;
  const [offset] = useState(() => Math.max(0, Number(getPref(`${pref}scroll`)) || 0));
  const list = useRef<LegendListRef>(null);
  const mounted = useRef(new Map<string, React.ComponentRef<typeof View>>());
  const [quick, setQuick] = useState<{ id: string; field: CardProperty }>();
  const [invalid, warn] = useState<{ id: string; message: string }>();
  useEffect(() => {
    if (quick && (!editable || !cards.some((c) => c.id === quick.id && !locked(c)))) setQuick(undefined);
  }, [quick, editable, cards]);
  const last = useRef(selected);
  const focused = useRef<string | undefined>(undefined);
  const focusProps = (id: string) => ({
    onFocus: () => {
      focused.current = id;
    },
    onBlur: () => {
      if (focused.current === id) focused.current = undefined;
    },
  });
  // Reflow can put a focused control below the visible rows. Preserve its
  // place, without disturbing someone who scrolled away from a selection.
  const revealFocused = useEffectEvent(() => {
    const current = focused.current;
    if (!current) return;
    const index = rows.findIndex((r) => r.card?.id === current);
    if (index >= 0) void list.current?.scrollIndexIntoView({ index, animated: false });
  });
  const rows: Line[] = doc.segments.flatMap((section) => [
    { id: `s:${section.id}`, segment: section },
    ...(section.items ?? []).map((card) => ({ id: card.id, segment: section, card })),
  ]);
  const timing = details(doc);
  const date = tab === "templates" ? t("Template") : dateLabel(doc.date) || t("No date");
  const schedule = [date, doc.startMinute != null ? clock(doc.startMinute) : ""].filter(Boolean).join(" · ");
  const onAir = useService(booth.id, (visit) => {
    if (
      !live ||
      job ||
      pending ||
      !reachable ||
      !data.confirmed ||
      !visit ||
      "stale" in visit ||
      visit.document !== doc.id ||
      visit.revision !== String(doc.revision) ||
      visit.skipped.includes(visit.item)
    )
      return null;
    const group = doc.segments.find((g) => g.id === visit.segment);
    return group?.items?.some((i) => i.id === visit.item) ? visit.item : null;
  });
  const errors = (job?.comparison ?? pending)?.conflicts ?? [];
  useEffect(() => {
    if (last.current === selected) return;
    last.current = selected;
    const index = rows.findIndex((r) => r.card?.id === selected);
    if (index >= 0) list.current?.scrollIndexIntoView({ index, animated: false });
  }, [selected, rows]);
  useEffect(() => {
    if (!editorWidth || !scale || !focused.current) return;
    const frame = requestAnimationFrame(revealFocused);
    return () => cancelAnimationFrame(frame);
  }, [editorWidth, scale]);
  const drag = useReorder((source, destination) => {
    const card = cards.find((c) => c.id === source);
    const target = rows.find((line) => line.id === destination.id);
    if (card && target) {
      // A pointer drop is already visible. A second scroll to the new selection
      // would move the list underneath the released card.
      last.current = card.id;
      move(card, target.segment, target.card?.id, target.card ? destination.after : false);
    }
  });
  function render({ item: line }: { item: Line }) {
    const { card, segment: section } = line;
    const timer = section.media?.stageTimerSeconds;
    if (!card)
      return (
        <ReorderRow drag={drag} id={line.id} afterOnly>
          <View
            style={[
              styles.row,
              {
                marginTop: 8,
                paddingVertical: 2,
                paddingLeft: 10,
                paddingRight: 2,
                minHeight: 44,
                backgroundColor: color.panel,
                borderRadius: 12,
                gap: 0,
              },
            ]}
          >
            <View style={styles.fill}>
              <Text variant={compact ? "subheading" : "heading"} accessibilityRole="header">
                {section.name}
              </Text>
              {!!timer && (
                <View style={styles.row}>
                  <Timer size={16} />
                  <Text muted variant="small">
                    {t("Stage timer")} · {duration(timer)}
                  </Text>
                </View>
              )}
            </View>
            {editable && (
              <>
                <Button
                  small
                  onlyIcon
                  tone="quiet"
                  label={t("Edit segment {{name}}", { name: section.name })}
                  icon={PencilSimple}
                  onPress={() => segment(section)}
                />
                <Button
                  small
                  onlyIcon={compact}
                  style={{ minHeight: 44, minWidth: 44 }}
                  tone="quiet"
                  label={t("Add card")}
                  accessibilityLabel={t("Add card to {{name}}", { name: section.name })}
                  icon={Plus}
                  onPress={() => add(section)}
                />
              </>
            )}
          </View>
        </ReorderRow>
      );
    const name = titleOf(card, data.presentations);
    const files = attachmentsFor(data, doc, card);
    const slot = timing.rows.get(card.id);
    const group = categoryOf(card, data.presentations);
    const { type, sync, activeFiles, logo } = cardAppearance(card, data, files);
    const chosen = selected === card.id;
    const conflict = errors.some((issue) => issue.key.startsWith(`card/${card.id}/`));
    const transfer = transfers.get(card.id);
    const failed = files.find((f) => f.downloadFailed && !f.arrived);
    const waiting = failed || files.find((f) => !f.arrived);
    const queued =
      card.placeholder !== undefined &&
      data.placements?.find((p) => p.document === doc.id && p.item === card.id && !p.issue);
    const fileStatus =
      transfer?.label ??
      (failed
        ? t("Booth download failed")
        : queued
          ? t("Selected for this card")
          : waiting
            ? t("Saved in myPlan")
            : "");
    const fileTone =
      failed || transfer?.failed ? color.danger : queued ? color.info : fileStatus ? color.wait : color.body;
    const fileKey = `files-${card.id}`;
    const stacked = narrow && editorWidth < 320 * scale;
    const task = readiness.byCard.get(card.id);
    const fileTask = task?.pane === "materials";
    const source =
      activeFiles.length > 1 ? t("{{count}} slides", { count: activeFiles.length }) : activeFiles[0]?.name;
    const issue = task?.blocked;
    const cue = issue && !conflict ? t(fileTask ? "Check file" : "Review card") : "";
    const fileName = source && source !== name && source.length <= (compact ? 24 : 48) ? source : "";
    const talk = [card.speaker, card.topic]
      .map((v) => v?.trim())
      .filter(Boolean)
      .join(" · ");
    const info = queued
      ? transferName(queued.name, compact ? 22 : 46)
      : sync && !issue
        ? `Canva · ${sync}`
        : cue || talk || fileName || t(group?.label ?? itemLabels[type]);
    const tone = cue && cue === info ? color.danger : color.muted;
    const when = cardTime(slot);
    const writable = editable && !locked(card);
    const inline = quick?.id === card.id && writable ? quick.field : undefined;
    const start = doc.startMinute != null && (
      <View
        style={
          stacked ? styles.wrap : { minWidth: (compact ? 55 : 54) * scale, alignItems: "flex-start", gap: 2 }
        }
      >
        <Text variant={compact ? "label" : "metric"} style={{ fontVariant: ["tabular-nums"] }}>
          {when}
        </Text>
        {compact && (
          <Text muted variant="small" style={{ fontVariant: ["tabular-nums"] }}>
            {duration(card.durationSeconds)}
          </Text>
        )}
      </View>
    );
    const timeFirst = stacked || (compact && doc.startMinute != null);
    const timeKey = `time-${card.id}`;
    function begin(field: CardProperty) {
      warn(undefined);
      setQuick({ id: line.id, field });
    }
    const rename =
      writable && (card.placeholder !== undefined || data.planCategories) ? () => begin("title") : undefined;
    const timingText =
      timeFirst && start ? (
        start
      ) : (
        <Text variant="small" muted={card.durationSeconds == null} style={{ fontVariant: ["tabular-nums"] }}>
          {duration(card.durationSeconds)}
        </Text>
      );
    const timeStyle = { paddingHorizontal: 8, ...(stacked && { width: "100%" as const }) };
    const clockButton = writable ? (
      <Row
        {...focusProps(card.id)}
        ref={(node) => {
          if (node) mounted.current.set(timeKey, node);
          else mounted.current.delete(timeKey);
        }}
        testID={timeKey}
        label={t("Edit duration for {{name}}", { name })}
        accessibilityHint={duration(card.durationSeconds)}
        onPress={() => begin("duration")}
        style={{ ...timeStyle, minWidth: 44, justifyContent: stacked ? "flex-start" : "center" }}
      >
        {timingText}
      </Row>
    ) : (
      <View style={timeStyle}>{timingText}</View>
    );
    return (
      <ReorderRow drag={drag} id={line.id}>
        <View
          nativeID={editable && !locked(card) ? `drop-card-${card.id}` : undefined}
          style={[
            styles.row,
            {
              gap: 0,
              flexWrap: stacked && !inline ? "wrap" : "nowrap",
              borderTopWidth: 1,
              borderTopColor: color.line,
              paddingTop: 2,
              borderRadius: chosen ? 12 : 0,
              backgroundColor: chosen ? color.selected : color.page,
            },
          ]}
        >
          {chosen && (
            <View
              pointerEvents="none"
              style={{
                position: "absolute",
                left: 0,
                zIndex: 1,
                top: 11,
                bottom: 11,
                width: 3,
                borderRadius: 2,
                backgroundColor: color.brand,
              }}
            />
          )}
          {inline ? (
            <View
              style={[
                styles.row,
                styles.fill,
                {
                  padding: 8,
                  minHeight: compact ? 66 : 72,
                  flexDirection:
                    inline === "duration" && stacked
                      ? "column"
                      : inline === "duration" && timeFirst
                        ? "row-reverse"
                        : "row",
                  ...(inline === "duration" && stacked && { alignItems: "flex-start" as const }),
                },
              ]}
            >
              {inline === "title" && !stacked && start}
              {inline === "duration" && (
                <Text style={stacked ? undefined : styles.fill} variant="label">
                  {name}
                </Text>
              )}
              <View style={inline === "duration" ? { maxWidth: "100%" } : styles.fill}>
                <CardField
                  key={card.id + inline}
                  item={card}
                  field={inline}
                  finish={(restore, message) => {
                    setQuick(undefined);
                    if (message) warn({ id: card.id, message });
                    if (restore)
                      requestAnimationFrame(() =>
                        mounted.current.get(inline === "duration" ? timeKey : card.id)?.focus(),
                      );
                  }}
                />
              </View>
            </View>
          ) : (
            <>
              {timeFirst && clockButton}
              <Row
                style={{
                  flex: 1,
                  gap: stacked ? 2 : compact ? 12 : 14,
                  ...(stacked ? { flexDirection: "column" as const, alignItems: "stretch" as const } : {}),
                  paddingHorizontal: 8,
                  paddingVertical: compact ? 9 : 12,
                }}
                label={t("Details for {{name}}", { name })}
                accessibilityHint={[
                  onAir === card.id ? t("Live") : "",
                  doc.startMinute != null ? when : "",
                  queued ? queued.name : info,
                  duration(card.durationSeconds),
                  card.operatorNote ? t("Operator note") : "",
                  card.placement ? t("File placement note") : "",
                  fileStatus,
                  conflict ? t("Review changes") : "",
                ]
                  .filter(Boolean)
                  .join(", ")}
                {...focusProps(card.id)}
                {...(writable &&
                  rowKeys((by) => {
                    const items = section.items ?? [];
                    const target = items[items.indexOf(card) + by];
                    if (target) move(card, section, target.id, by > 0);
                    else {
                      const adjacent = doc.segments[doc.segments.indexOf(section) + by];
                      if (!adjacent) return;
                      move(card, adjacent, undefined, by < 0);
                    }
                    requestAnimationFrame(() => {
                      selectedRow.current = mounted.current.get(card.id) ?? null;
                      selectedRow.current?.focus();
                    });
                  }, rename))}
                onLongPress={rename}
                selected={chosen}
                ref={(node) => {
                  if (node) mounted.current.set(card.id, node);
                  else mounted.current.delete(card.id);
                }}
                onPress={() => {
                  warn(undefined);
                  choose(card.id, transfer ? "materials" : task?.pane, mounted.current.get(card.id));
                }}
                testID={chosen ? "chosen-card" : `card-${card.id}`}
              >
                {!timeFirst && start}
                {queued ? <PendingSlide /> : !narrow && <CategoryMark kind={type} format={logo} />}
                <View style={[!stacked && styles.fill, { gap: 2 }]}>
                  <Text variant={compact ? "item" : "subheading"}>{name}</Text>
                  <View style={[styles.wrap, { gap: 5 }]}>
                    {onAir === card.id && (
                      <Text tone={color.good} variant="label">
                        {t("Live")}
                      </Text>
                    )}
                    {narrow && !queued && logo && <FormatMark kind={logo} size={16} />}
                    <Text tone={tone} variant="small" style={styles.shrink}>
                      {info}
                    </Text>
                    {locked(card) && <Lock size={13} />}
                    {!!card.placement && <PushPin size={15} color={color.body} />}
                    {!!card.operatorNote?.trim() && <PencilLine size={15} color={color.body} />}
                    {!!fileStatus && fileStatus !== info && (
                      <Text variant="caption" tone={fileTone}>
                        {fileStatus}
                      </Text>
                    )}
                    {invalid?.id === card.id && (
                      <Text tone={color.danger} variant="small">
                        {invalid.message}
                      </Text>
                    )}
                    {conflict && (
                      <>
                        <WarningCircle size={14} color={color.danger} />
                        <Text variant="caption" tone={color.danger}>
                          {t("Review changes")}
                        </Text>
                      </>
                    )}
                  </View>
                </View>
                {!writable && <CaretRight size={16} color={color.muted} />}
              </Row>
              {!timeFirst && clockButton}
            </>
          )}
          {(files.length > 0 || transfer) && (
            <Row
              ref={(node) => {
                if (node) mounted.current.set(fileKey, node);
                else mounted.current.delete(fileKey);
              }}
              {...focusProps(card.id)}
              testID={fileKey}
              label={t("Files for {{name}}", { name })}
              accessibilityHint={[files.length, fileStatus || (files[0] && receiptLabel(files[0]))].join(
                ", ",
              )}
              onPress={() => choose(card.id, "materials", mounted.current.get(fileKey))}
              style={{ minWidth: 44, paddingHorizontal: 5, justifyContent: "center", gap: 4 }}
            >
              <Paperclip size={18} color={fileTone} />
              {files.length > 0 && (
                <Text variant="caption" tone={fileTone}>
                  {files.length}
                </Text>
              )}
            </Row>
          )}
          {editable && !locked(card) && <Drag id={card.id} drag={drag} />}
        </View>
      </ReorderRow>
    );
  }
  return (
    <View style={[styles.fill, { paddingHorizontal: Math.max(6, gutter - 8) }]}>
      <LegendList
        recycleItems={false}
        ref={list}
        data={rows}
        keyExtractor={(r) => r.id}
        renderItem={render}
        estimatedItemSize={compact ? 64 : 75}
        ListHeaderComponent={
          <View style={{ paddingTop: 6 }}>
            {recovery}
            {live && (
              <View style={{ paddingHorizontal: 8, paddingTop: 4, paddingBottom: 4 }}>
                <ServiceClock />
              </View>
            )}
            <Row
              label={t(tab === "templates" ? "Template details" : "Service details")}
              onPress={() => show("details")}
              style={{
                gap: 4,
                paddingHorizontal: 8,
                paddingVertical: 8,
                minHeight: 44,
                flexWrap: "wrap",
                justifyContent: "space-between",
              }}
              accessibilityHint={schedule}
            >
              <Text variant="small" muted style={{ maxWidth: "100%", fontVariant: ["tabular-nums"] }}>
                {schedule}
              </Text>
              {!live && tab === "rundowns" && <EndEstimate timing={timing} />}
            </Row>
          </View>
        }
        initialScrollOffset={offset}
        keyboardShouldPersistTaps="handled"
        extraData={{
          quick,
          invalid,
          selected,
          onAir,
          editable,
          errors,
          checks: readiness.byCard,
          files: data.attachments,
          compact,
          narrow,
          scale,
          t,
        }}
        onScroll={(e) => setPref(`${pref}scroll`, String(Math.max(0, e.nativeEvent.contentOffset.y)))}
        scrollEventThrottle={125}
        ListFooterComponent={
          <View style={{ paddingVertical: 12, gap: 12, alignItems: "flex-start" }}>
            {editable && !cards.length && (
              <>
                <Text muted>
                  {t(
                    doc.segments.length > 1
                      ? "Use + next to a segment to add a card."
                      : doc.segments.length
                        ? "One card per song, reading or presentation."
                        : "Start with a segment, such as Opening.",
                  )}
                </Text>
                {doc.segments.length === 1 && (
                  <Button
                    label={t("Add the first card")}
                    icon={Plus}
                    tone="primary"
                    onPress={() => add(doc.segments[0])}
                  />
                )}
              </>
            )}
            {editable && doc.segments.length < 90 && (
              <Button
                label={t("Add segment")}
                icon={Plus}
                tone={doc.segments.length ? "quiet" : "primary"}
                onPress={() => segment()}
              />
            )}
            {!doc.segments.length && !editable && (
              <Button label={t("Details")} onPress={() => show("details")} />
            )}
          </View>
        }
      />
    </View>
  );
}
