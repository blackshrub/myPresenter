import { LegendList } from "@legendapp/list/react-native";
import { useLocalSearchParams, useRouter } from "expo-router";
import { type ReactNode, startTransition, useState } from "react";
import { View } from "react-native";
import { Choices } from "@/components/choices";
import { Button, Field, Notice, Row, styles, Text } from "@/components/controls";
import {
  ArrowRight,
  CalendarBlank,
  CaretDown,
  CaretRight,
  Check,
  MagnifyingGlass,
  Plus,
  Stack,
  X,
} from "@/components/icons";
import { Landscape } from "@/components/landscape";
import { useLayout } from "@/components/layout";
import { Reveal } from "@/components/motion";
import { Sheet, useSheetExit } from "@/components/sheet";
import { useT } from "@/i18n";
import { focusAction } from "@/platform/focus";
import { getPref, setPref } from "@/platform/preferences";
import type { PlanDoc } from "@/services/api/routes";
import type { Checkpoint } from "@/services/sync/checkpoints";
import { documentKey } from "@/services/sync/drafts";
import { useDraftRecord, useDrafts } from "@/services/sync/workspace";
import { useUI } from "@/stores/ui";
import { color } from "@/theme/tokens";
import { BoothButton, useBooth } from "../booths/workspace";
import { useChecks } from "../readiness/checks";
import { UpcomingReadiness } from "../readiness/panel";
import type { Form } from "../templates/create-document";
import { copyForm, NewDocument, rejectedForm } from "../templates/create-document";
import { SharedTitle, useTitleTransition } from "./document-title";
import { Editor } from "./editor";
import { QuickHelp } from "./help";
import { clock, dateLabel, documents, items, kind, numericDate, type Tab, today, weekday } from "./model";
import { type FormCopy, Recovery } from "./recovery";

type Dates = "upcoming" | "past" | "all";
function DateFilter({ value, onChange }: { value: Dates; onChange: (next: Dates) => void }) {
  const t = useT();
  const { compact, width, scale } = useLayout();
  const [exit, leave] = useSheetExit();
  const [open, show] = useState(false);
  const options = [
    { id: "upcoming", label: t("Upcoming") },
    { id: "past", label: t("Past") },
    { id: "all", label: t("All") },
  ] as const;
  if (width >= 335 * scale)
    return (
      <Choices
        label={t("Service dates")}
        fill={compact}
        options={options}
        value={value}
        onChange={onChange}
      />
    );
  const selected = options.find((o) => o.id === value) ?? options[0];
  return (
    <>
      <Button
        icon={CalendarBlank}
        label={selected.label}
        accessibilityLabel={`${t("Service dates")}, ${selected.label}`}
        end={CaretDown}
        onPress={() => show(true)}
      />
      {open && (
        <Sheet exitRef={exit} title={t("Service dates")} onDismiss={() => show(false)}>
          <View>
            {options.map((o) => (
              <Row
                key={o.id}
                label={o.label}
                selected={value === o.id}
                onPress={() => {
                  leave(() => {
                    onChange(o.id);
                    show(false);
                  });
                }}
              >
                <Text style={styles.fill}>{o.label}</Text>
                {value === o.id && <Check size={20} />}
              </Row>
            ))}
          </View>
        </Sheet>
      )}
    </>
  );
}
// Keep the same source of truth as the editor. Scrolling a long list of
// future services must not start a file scan on the booth for every row.
function UpcomingScore({
  plan,
  open,
  summary,
  expanded = true,
  toggle,
  autoCheck = true,
}: {
  plan: PlanDoc;
  open: (item?: string) => void;
  summary?: ReactNode;
  expanded?: boolean;
  toggle?: () => void;
  autoCheck?: boolean;
}) {
  const { data, booth, reachable, reload } = useBooth();
  const queue = useDrafts();
  const job = queue.jobs.get(documentKey("rundowns", plan.id));
  const doc = job?.record.draft ?? plan;
  const { result } = useChecks(
    {
      doc,
      tab: "rundowns",
      data,
      booth,
      reachable,
      reload,
      queue,
      job,
      cards: items(doc),
      live: data.liveRundown === doc.id,
      pending: data.pending.find((p) => p.kind === kind("rundowns") && p.id === doc.id),
    },
    autoCheck,
  );
  return (
    <UpcomingReadiness
      doc={doc}
      result={result}
      open={open}
      summary={summary}
      expanded={expanded}
      toggle={toggle}
      live={data.liveRundown === doc.id}
    />
  );
}

export function Plans({ tab }: { tab: Tab }) {
  const { data, reachable, storage } = useBooth();
  const { doc } = useLocalSearchParams<{ doc?: string }>();
  const router = useRouter();
  const pref = `${data.draftKey}:${tab}`;
  const queue = useDrafts();
  const [last, setSelected] = useState(() => getPref(pref));
  const selected = doc ?? last;
  const [initialReadiness, setInitialReadiness] = useState<{ id: string; item?: string }>();
  const [fromTemplate, setTemplateSource] = useState<Form>();
  const [create, setCreate] = useState(false);
  const [form, setForm] = useState<FormCopy>();
  const [recovered, reselect] = useState(0);
  const [expandedId, expand] = useState<string>();
  const [query, setQuery] = useState("");
  const [searching, toggleSearch] = useState(false);
  const [filter, setFilter] = useState<Dates>("upcoming");
  const { rail, gutter, compact, scale, width } = useLayout();
  const t = useT();
  const all = documents(data, tab);
  for (const { record } of queue.jobs.values())
    if (record.tab === tab && !all.some((d) => d.id === record.draft.id)) all.unshift(record.draft);
  const travel = useTitleTransition();
  const update = useUI((s) => s.update);
  const current = all.find((d) => d.id === selected);
  const retry = rejectedForm(useDraftRecord(queue, selected ? documentKey(tab, selected) : undefined));
  if (current && !retry)
    return (
      <Editor
        key={tab + current.id + recovered}
        travel={travel}
        initialReadiness={initialReadiness?.id === current.id ? initialReadiness : undefined}
        confirmed={current}
        tab={tab}
        back={() => open()}
        initial={form}
        clear={() => setForm(undefined)}
        recover={() => reselect(recovered + 1)}
      />
    );
  const template = tab === "templates";
  const label = template ? t("Templates") : t("Rundowns");
  const search = template ? t("Find a template") : t("Find a rundown");
  const add = template ? t("Add template") : t("Add rundown");
  const first = !all.length && !query;
  const waitingForData = first && !data.epoch;
  const narrow = width < 365 * scale;
  const now = today();
  const filtered = all.filter((row) => {
    const past = !!row.archived || (!!row.date && row.date < now);
    return (
      (template || filter === "all" || past === (filter === "past")) &&
      [
        row.name,
        row.date,
        dateLabel(row.date),
        row.date && numericDate(row.date),
        row.date && dateLabel(row.date) && weekday(row.date),
      ]
        .join(" ")
        .toLocaleLowerCase()
        .includes(query.trim().toLocaleLowerCase())
    );
  });
  const expanded =
    expandedId === "" || filtered.some((p) => p.id === expandedId) ? expandedId : filtered[0]?.id;
  function open(id?: string, readiness?: { id: string; item?: string }) {
    // Let the press paint before mounting the full timeline and inspector.
    startTransition(() => {
      setInitialReadiness(readiness);
      travel.depart(id ?? selected, !!id);
      setSelected(id);
      setCreate(false);
      setForm(undefined);
      setPref(pref, id);
      router.setParams({ doc: id ?? "" });
    });
  }
  function render({ item: plan, index }: { item: PlanDoc; index: number }) {
    const cards = items(plan);
    const total = cards.length;
    const pending = data.pending.find((p) => p.kind === kind(tab) && p.id === plan.id);
    const pendingTone = pending?.issue ? color.wait : color.muted;
    const live = !template && data.liveRundown === plan.id;
    const stacked = width < 335 * scale;
    const meta = template ? t("Template") : dateLabel(plan.date) || t("No date");
    if (!template && !query && filter === "upcoming") {
      const subtitle = t(total === 1 ? "1 card" : "{{count}} cards", { count: total });
      const status = live
        ? t("Live")
        : pending
          ? pending.issue
            ? t("Review changes")
            : t("Waiting for the booth")
          : plan.deleteRequestedBy
            ? t("Delete requested")
            : "";
      const date = plan.startMinute == null ? meta : `${meta}  ·  ${clock(plan.startMinute)}`;
      const review = (item?: string) => open(plan.id, { id: plan.id, item });
      if (filtered.length > 1) {
        const active = expanded === plan.id;
        return (
          <View
            style={{ paddingVertical: 8, borderBottomWidth: 1, borderColor: color.line }}
            testID={`upcoming-${plan.id}`}
          >
            <UpcomingScore
              plan={plan}
              open={review}
              expanded={active}
              toggle={() => expand(active ? "" : plan.id)}
              autoCheck={active || index < 3}
              summary={
                <Row
                  label={[plan.name, meta].join(", ")}
                  accessibilityHint={[date, status, t("Open rundown")].filter(Boolean).join(". ")}
                  style={{ flexGrow: 1, flexBasis: stacked ? "100%" : 0, paddingHorizontal: 6, gap: 6 }}
                  onPress={() => open(plan.id)}
                >
                  <View style={[styles.fill, { gap: 3 }]}>
                    <Text variant="label" tone={color.brand}>
                      {date}
                    </Text>
                    <SharedTitle id={plan.id} travel={travel}>
                      <Text variant="subheading">{plan.name}</Text>
                    </SharedTitle>
                    {!!status && (
                      <Text variant="small" tone={live ? color.danger : pending ? pendingTone : color.wait}>
                        {status}
                      </Text>
                    )}
                  </View>
                  <CaretRight size={16} color={color.muted} />
                </Row>
              }
            />
          </View>
        );
      }
      const side = width - (rail ? 242 : 0) - 2 * gutter >= 930 * scale;
      const wide = width >= 770 * scale;
      return (
        <View style={{ marginBottom: 14, gap: side ? 32 : 12, flexDirection: side ? "row" : "column" }}>
          <View style={{ borderRadius: 20, backgroundColor: color.mist, ...(side && { flex: 1.35 }) }}>
            <Row
              label={`${plan.name}, ${meta}`}
              accessibilityHint={[date, status || subtitle, t("Open rundown")].join(". ")}
              onPress={() => open(plan.id)}
              style={{
                flexDirection: stacked ? "row" : "column",
                alignItems: stacked ? "center" : "stretch",
                gap: 0,
                borderRadius: 20,
                overflow: "hidden",
                ...(side && { flexGrow: 1, justifyContent: "center" as const }),
                paddingVertical: 0,
                paddingHorizontal: 0,
              }}
            >
              {!stacked && (
                <View
                  pointerEvents="none"
                  style={{
                    position: "absolute",
                    right: 0,
                    bottom: 0,
                    width: wide ? "56%" : "69%",
                    height: wide ? 216 : 103,
                  }}
                >
                  <Landscape fade />
                </View>
              )}
              <View
                style={{
                  gap: 6,
                  ...(stacked && { flex: 1 }),
                  padding: stacked ? 14 : wide ? 28 : 18,
                  paddingRight: stacked ? 14 : wide ? "52%" : 18,
                }}
              >
                <View style={[styles.row, { gap: 7 }]}>
                  {!stacked && <CalendarBlank size={17} color={color.brand} weight="bold" />}
                  <Text variant={stacked ? "small" : "label"} style={styles.shrink} tone={color.brand}>
                    {date}
                  </Text>
                </View>
                <SharedTitle id={plan.id} travel={travel}>
                  <Text variant={stacked ? "subheading" : wide ? "title" : "heading"}>{plan.name}</Text>
                </SharedTitle>
                <Text variant="small" tone={live ? color.danger : pending ? pendingTone : color.body}>
                  {status || subtitle}
                </Text>
                {!stacked && (
                  <View
                    style={[
                      styles.row,
                      {
                        alignSelf: "flex-start",
                        borderRadius: 12,
                        marginTop: wide ? 16 : 22,
                        backgroundColor: color.brand,
                        paddingHorizontal: 15,
                        paddingVertical: 11,
                        maxWidth: "100%",
                      },
                    ]}
                  >
                    <Text variant="action" tone={color.page}>
                      {t("Open rundown")}
                    </Text>
                    <ArrowRight size={17} color={color.page} weight="bold" />
                  </View>
                )}
              </View>
              {stacked && (
                <View style={{ paddingRight: 14 }}>
                  <ArrowRight size={19} color={color.brand} weight="bold" />
                </View>
              )}
            </Row>
          </View>
          <View style={side ? styles.fill : undefined}>
            <UpcomingScore plan={plan} open={review} />
          </View>
        </View>
      );
    }
    if (template)
      return (
        <View style={[styles.wrap, { paddingVertical: 10, borderBottomWidth: 1, borderColor: color.line }]}>
          <Row
            label={`${plan.name}, ${meta}`}
            onPress={() => open(plan.id)}
            style={{ flexBasis: 210 * scale, flexGrow: 1, maxWidth: "100%" }}
          >
            {!stacked && <Stack size={23} color={color.brand} />}
            <View style={[styles.fill, { gap: 3 }]}>
              <SharedTitle id={plan.id} travel={travel}>
                <Text variant="subheading">{plan.name}</Text>
              </SharedTitle>
              <Text muted variant="small">
                {t(plan.segments.length === 1 ? "1 segment" : "{{count}} segments", {
                  count: plan.segments.length,
                })}{" "}
                · {t(total === 1 ? "1 card" : "{{count}} cards", { count: total })}
              </Text>
              {pending && (
                <Text tone={pendingTone} variant="small">
                  {t(pending.issue ? "Review changes" : "Waiting for the booth")}
                </Text>
              )}
            </View>
            <CaretRight color={color.muted} size={18} />
          </Row>
          <Button
            label={t("Use template")}
            icon={Plus}
            disabled={!reachable || !!pending || !!queue.jobs.get(documentKey(tab, plan.id))}
            onPress={() => setTemplateSource(copyForm(plan, tab, "rundowns", data.epoch))}
          />
        </View>
      );
    return (
      <View style={{ borderBottomWidth: 1, borderColor: color.line }}>
        <Row
          label={`${plan.name}, ${meta}`}
          onPress={() => open(plan.id)}
          style={{
            paddingVertical: compact ? 14 : 17,
            paddingHorizontal: compact ? 2 : 10,
            gap: compact ? 12 : 16,
          }}
        >
          {!stacked && <CalendarBlank size={23} color={color.brand} />}
          <View style={[styles.fill, { gap: 3 }]}>
            <SharedTitle id={plan.id} travel={travel}>
              <Text variant="subheading">{plan.name}</Text>
            </SharedTitle>
            {stacked && (
              <Text muted variant="small">
                {meta}
              </Text>
            )}
            <Text muted variant="small">
              {[
                stacked ? "" : meta,
                clock(plan.startMinute) !== "—" ? clock(plan.startMinute) : "",
                t(total === 1 ? "1 card" : "{{count}} cards", { count: total }),
              ]
                .filter(Boolean)
                .join(" · ")}
            </Text>
            {live ? (
              <Text tone={color.danger} variant="label">
                {t("Live")}
              </Text>
            ) : pending ? (
              <Text tone={pendingTone} variant="small">
                {pending.issue ? t("Review changes") : t("Waiting for the booth")}
              </Text>
            ) : plan.deleteRequestedBy ? (
              <Text tone={color.wait} variant="small">
                {t("Delete requested")}
              </Text>
            ) : null}
          </View>
          <CaretRight color={color.muted} size={18} />
        </Row>
      </View>
    );
  }
  const switchSearch = () => {
    if (searching) {
      setQuery("");
      focusAction("find-document", true);
    }
    toggleSearch(!searching);
  };
  const searchField = (
    <Field
      label={search}
      testID="document-search"
      placeholder={search}
      value={query}
      onChangeText={setQuery}
      hiddenLabel
      autoCapitalize="none"
      returnKeyType="search"
      autoFocus={compact && searching}
      onKeyPress={(e) => {
        if (compact && e.nativeEvent.key === "Escape") switchSearch();
      }}
      style={{ minHeight: 44, paddingVertical: 8 }}
    />
  );
  return (
    <View style={[styles.fill, { backgroundColor: color.page, paddingHorizontal: gutter }]}>
      <View
        style={[
          styles.row,
          { gap: compact ? 4 : 16, paddingTop: rail ? 24 : 6, paddingBottom: compact ? 4 : 12 },
        ]}
        testID="plans-header"
      >
        <Text
          variant={width < 215 * scale ? "subheading" : width < 340 * scale ? "heading" : "title"}
          accessibilityRole="header"
          style={styles.fill}
        >
          {label}
        </Text>
        {!narrow && <QuickHelp compact />}
        {compact && !first && (
          <Button
            label={searching ? t("Close search") : search}
            testID="find-document"
            icon={searching ? X : MagnifyingGlass}
            tone="quiet"
            onlyIcon
            onPress={switchSearch}
            accessibilityState={{ expanded: searching }}
          />
        )}
        {!first && (
          <Button
            icon={Plus}
            label={compact && !narrow ? t("Add") : add}
            accessibilityLabel={add}
            tone={compact && !narrow ? "secondary" : "primary"}
            testID="new-document"
            onPress={() => setCreate(true)}
            onlyIcon={narrow}
            style={narrow ? { borderRadius: 22 } : undefined}
            disabled={!data.epoch}
          />
        )}
      </View>
      {compact && searching && <View style={{ paddingVertical: 6 }}>{searchField}</View>}
      <Reveal
        style={styles.fill}
        distance={travel.origin ? 0 : 18}
        delay={travel.origin ? 0 : 55}
        duration={travel.origin ? 145 : 310}
      >
        <LegendList
          recycleItems={false}
          data={filtered}
          extraData={{ compact, scale, expanded, searching, query, filter, create, storage, reachable, t }}
          renderItem={render}
          keyExtractor={(p) => p.id}
          estimatedItemSize={86}
          keyboardShouldPersistTaps="handled"
          ListHeaderComponent={
            <View
              style={{
                gap: compact ? 8 : 16,
                paddingBottom: 12,
                borderBottomWidth: template || filter !== "upcoming" || query ? 1 : 0,
                borderColor: color.line,
              }}
            >
              {!rail && (
                <View style={styles.row}>
                  <View style={styles.fill}>
                    <BoothButton compact />
                  </View>
                  {narrow && <QuickHelp compact />}
                </View>
              )}
              {!create && (
                <Recovery
                  tab={tab}
                  open={open}
                  onResume={(copy) => {
                    if (copy.value.form === "new") setCreate(true);
                    else if (copy.value.document) open(copy.value.document);
                    setForm(copy);
                  }}
                />
              )}
              {update && (
                <Notice
                  action={
                    <View style={styles.wrap}>
                      <Button small label={t("Open it now")} onPress={update.apply} />
                      <Button small tone="quiet" label={t("Later")} onPress={update.later} />
                    </View>
                  }
                >
                  {t("A new version of myPlan is ready.")}
                </Notice>
              )}
              {!storage && (
                <Notice tone="wait">
                  {t("Local storage is full. Keep this page open until your changes are confirmed.")}
                </Notice>
              )}
              {!reachable && !waitingForData && (
                <Notice tone="wait">{t("Device offline. Changes stay on this device.")}</Notice>
              )}
              {!first && (!template || !compact) && (
                <View style={[styles.wrap, { justifyContent: "space-between", gap: 12 }]}>
                  {!template && <DateFilter value={filter} onChange={setFilter} />}
                  {!compact && <View style={{ width: 290 }}>{searchField}</View>}
                </View>
              )}
            </View>
          }
          ListEmptyComponent={
            <View style={styles.center}>
              <Text variant="subheading" style={{ textAlign: "center" }}>
                {waitingForData
                  ? t(reachable ? "Waiting for the booth" : "Device offline")
                  : query
                    ? t("No matches. Try a different search.")
                    : template
                      ? t("No templates yet.")
                      : first
                        ? t("Plan your first service")
                        : t("No services in this view.")}
              </Text>
              {first && (
                <Text muted style={{ maxWidth: 360, textAlign: "center" }}>
                  {t(
                    waitingForData
                      ? reachable
                        ? "Ask the operator to open myPresenter on the booth computer. myPlan will load the rundowns and templates automatically."
                        : "Check your internet connection and try again."
                      : template
                        ? "Create reusable service segments and cards here."
                        : "Start with a date and a name. You can add songs, readings and slides later.",
                  )}
                </Text>
              )}
              {query ? (
                <Button
                  label={t("Clear search")}
                  onPress={() => {
                    setQuery("");
                    focusAction("document-search", true);
                  }}
                />
              ) : !first && !template && filter !== "all" ? (
                <Button label={t("Show all dates")} onPress={() => setFilter("all")} />
              ) : (
                first &&
                !waitingForData && (
                  <Button
                    icon={Plus}
                    label={add}
                    tone="primary"
                    testID="new-document"
                    onPress={() => setCreate(true)}
                  />
                )
              )}
            </View>
          }
        />
      </Reveal>
      {fromTemplate && (
        <NewDocument
          tab="rundowns"
          initial={fromTemplate}
          onDismiss={() => setTemplateSource(undefined)}
          open={(id) => {
            setTemplateSource(undefined);
            router.navigate({ pathname: "/rundowns", params: { doc: id } });
          }}
        />
      )}
      {(create || retry) && (
        <NewDocument
          tab={tab}
          initial={retry}
          recovered={form as Checkpoint<Form> | undefined}
          open={open}
          onDismiss={() => {
            if (retry && selected) {
              void queue.discard(documentKey(tab, selected));
              open();
              return;
            }
            setCreate(false);
            setForm(undefined);
          }}
        />
      )}
    </View>
  );
}
