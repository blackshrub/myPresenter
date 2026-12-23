import { type ReactNode, useRef, useState } from "react";
import { View } from "react-native";
import { Button, Notice, Row, styles, Text } from "@/components/controls";
import { ArrowsClockwise, CaretRight, CheckCircle, DownloadSimple, WarningCircle } from "@/components/icons";

import { useLayout } from "@/components/layout";
import { Disclosure, Reveal } from "@/components/motion";
import { Progress } from "@/components/progress";
import { Sheet, SheetRoute, type SheetSource } from "@/components/sheet";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { download, pick } from "@/platform/files";
import { focusAction } from "@/platform/focus";
import { endpoint } from "@/services/api/client";
import type { PlanDoc } from "@/services/api/routes";
import { color } from "@/theme/tokens";
import { validFile } from "../attachments/transfers";
import { usePlan } from "../rundowns/edit";
import { cardTime, details, locked } from "../rundowns/model";
import type { useChecks } from "./checks";
import type { Step } from "./readiness";
import { Revision, Transition } from "./transition";

function Group({
  label,
  count,
  hint,
  complete,
  children,
  blocked = false,
  expanded = false,
}: {
  label: string;
  count: string;
  hint?: string;
  complete?: boolean;
  children: ReactNode;
  blocked?: boolean;
  expanded?: boolean;
}) {
  const [toggleState, toggle] = useState<boolean>();
  const open = toggleState ?? expanded;
  return (
    <View style={styles.tight}>
      <Row
        label={[label, hint || count].join(" · ")}
        accessibilityState={{ expanded: open }}
        onPress={() => toggle(!open)}
      >
        {blocked && <WarningCircle color={color.danger} size={20} />}
        <View style={styles.fill}>
          <Text variant="label">{label}</Text>
          {!!hint && (
            <Text variant="small" muted>
              {hint}
            </Text>
          )}
        </View>
        {complete && !blocked ? (
          <CheckCircle color={color.good} size={19} />
        ) : (
          !hint && (
            <Text variant="metric" muted={!blocked} tone={blocked ? color.danger : undefined}>
              {count}
            </Text>
          )
        )}
        <Disclosure open={open} />
      </Row>
      {open && <Reveal style={{ gap: 8, paddingHorizontal: 10, paddingBottom: 8 }}>{children}</Reveal>}
    </View>
  );
}

type Checks = ReturnType<typeof useChecks>;
const readinessTone = {
  blocked: color.danger,
  complete: color.good,
  progress: color.info,
  waiting: color.muted,
} as const;
export function useOpenCardStep() {
  const { show, choose, editable, leavePanel } = usePlan();
  return (step: Step) => {
    const item = step.item;
    if (!item) return;
    // Match a tap on the timeline. Only the user chooses a source for missing content.
    leavePanel(() => {
      choose(item.id, step.pane);
      if (!editable || locked(item)) return;
      if (step.field === "reference-item") show("placement");
      else if (step.field === "duration" || step.field === "card-title") focusAction(step.field, true);
      else focusAction("chosen-card");
    });
  };
}
function useStepAction({ result, transfer, canRepeat, repeat }: Checks) {
  const { show, choose, editable, doc, segment, add } = usePlan();
  const open = useOpenCardStep();
  return (step: Step) => {
    if (step.action === "review") return () => show("compare");
    if (step.action === "check") return canRepeat ? () => void repeat() : undefined;
    if (step.action === "add" && editable) return () => add();
    if (step.action === "schedule" && editable) return () => show("details");
    if (step.item) return () => open(step);
    if (step.section && editable) return () => segment(doc.segments.find((s) => s.id === step.section));
    if (transfer && step === result.sync) return () => choose(transfer.item, "materials");
  };
}

function Finding({
  step,
  doc,
  rows,
  open,
  running = false,
}: {
  step: Step;
  doc: PlanDoc;
  rows: ReturnType<typeof details>["rows"];
  open?: () => void;
  running?: boolean;
}) {
  const { width, scale } = useLayout();
  const time = step.item && cardTime(rows.get(step.item.id));
  const segment =
    step.item && !time
      ? doc.segments.find((s) => s.items?.some((item) => item.id === step.item?.id))?.name
      : "";
  const location = time || segment;
  const stacked = !time || width < 300 * scale;
  const contents = (
    <View style={[styles.fill, { flexDirection: stacked ? "column" : "row", gap: stacked ? 2 : 12 }]}>
      {!!location && (
        <Text
          variant={time ? "label" : "caption"}
          tone={time ? color.brand : color.muted}
          style={{ fontVariant: ["tabular-nums"], minWidth: stacked ? undefined : 52 * scale }}
        >
          {location}
        </Text>
      )}
      <View style={stacked ? undefined : styles.fill}>
        {!!step.name && <Text variant="label">{step.name}</Text>}
        <Text variant="small" muted={!step.blocked} tone={step.blocked ? color.danger : undefined}>
          {step.label}
        </Text>
      </View>
    </View>
  );
  if (!open) return <View style={[styles.row, { padding: 8 }]}>{contents}</View>;
  return (
    <Row
      label={[location, step.name, step.label].filter(Boolean).join(" · ")}
      onPress={open}
      style={{
        justifyContent: "space-between",
      }}
      disabled={step.action === "check" && running}
    >
      {contents}
      {step.action === "check" ? <ArrowsClockwise size={20} /> : <CaretRight size={17} />}
    </Row>
  );
}

export function UpcomingReadiness({
  doc,
  result,
  open,
  summary,
  expanded,
  toggle,
  live,
}: {
  doc: PlanDoc;
  result: Checks["result"];
  open: (item?: string) => void;
  summary?: ReactNode;
  expanded: boolean;
  toggle?: () => void;
  live: boolean;
}) {
  const t = useT();
  const { width, scale } = useLayout();
  const { rows } = details(doc);
  const tint = readinessTone[result.status];
  const list = live
    ? []
    : Array.from(rows.keys()).flatMap((id) => {
        const step = result.byCard.get(id);
        return step?.item && step.action !== "wait" && !locked(step.item) ? [step] : [];
      });
  const compact = width < 255 * scale;
  const stacked = width < 335 * scale;
  const limit = summary ? 2 : 4;
  const label = t("Readiness");
  const score = `${result.percent}%`;
  const tasks = list
    .slice(0, limit)
    .map((step) => (
      <Finding
        key={step.item?.id}
        step={step}
        doc={doc}
        rows={rows}
        open={() => open(step.file ? undefined : step.item?.id)}
      />
    ));
  if (summary)
    return (
      <View style={{ gap: 4 }}>
        <View style={[styles.wrap, { gap: 6 }]}>
          {summary}
          <Row
            label={[label, doc.name, score].join(" · ")}
            testID={`readiness-${doc.id}`}
            accessibilityState={{ expanded }}
            onPress={toggle}
            style={{
              gap: 8,
              paddingHorizontal: 6,
              ...(stacked
                ? { flexGrow: 1, justifyContent: "space-between" as const }
                : { borderLeftWidth: 1, borderColor: color.line, borderRadius: 0, paddingLeft: 14 }),
            }}
          >
            <View
              style={
                stacked
                  ? [styles.wrap, { flex: 1, justifyContent: "space-between" }]
                  : { alignItems: "flex-end" }
              }
            >
              <Text variant="caption" muted>
                {label}
              </Text>
              <Text variant="heading" tone={tint} style={{ fontVariant: ["tabular-nums"] }}>
                {score}
              </Text>
            </View>
            <Disclosure open={expanded} />
          </Row>
        </View>
        {expanded && (
          <Reveal style={{ gap: 4, paddingHorizontal: 6, paddingBottom: 4 }} distance={4} duration={150}>
            <Progress value={result.percent} tint={tint} />
            {tasks}
            <Button
              label={t("View readiness details")}
              tone="quiet"
              small
              end={CaretRight}
              style={{ alignSelf: "flex-start", paddingHorizontal: 8 }}
              onPress={() => open()}
            />
          </Reveal>
        )}
      </View>
    );
  return (
    <View style={{ gap: 4, minWidth: 0 }}>
      <Row
        label={`${label} · ${score}`}
        accessibilityHint={t("View readiness details")}
        testID="readiness"
        onPress={() => open()}
        style={{
          flexDirection: "column",
          alignItems: "stretch",
          gap: 7,
          paddingHorizontal: 6,
          paddingVertical: 8,
        }}
      >
        <View style={[styles.wrap, { justifyContent: "space-between", gap: 6 }]}>
          <Text variant={compact ? "label" : "subheading"}>{label}</Text>
          <View style={[styles.row, { gap: 5 }]}>
            <Text
              variant={compact ? "heading" : "title"}
              tone={tint}
              style={{ fontVariant: ["tabular-nums"] }}
            >
              {score}
            </Text>
            <CaretRight size={18} weight="bold" color={tint} />
          </View>
        </View>
        <Progress value={result.percent} tint={tint} />
      </Row>
      {tasks}
      {list.length > limit && (
        <Button label={t("View all tasks")} tone="quiet" small onPress={() => open()} />
      )}
    </View>
  );
}

function Panel(checks: Checks & { source: SheetSource }) {
  const { result, running, repeat, canRepeat, report, transfer, error, source } = checks;
  const action = useStepAction(checks);
  const { width, scale } = useLayout();
  const stacked = Math.min(width, 496) < 300 * scale;
  const t = useT();
  const { show, editable, reachable, tab, queue, booth, doc } = usePlan();
  const { rows } = details(doc);
  const { sync, percent } = result;
  const [fileError, fail] = useState("");
  const [busy, wait] = useState(false);
  const template = tab === "templates";
  const tone = readinessTone[result.status];
  async function copy(file: Step["file"], replace: boolean) {
    if (!file || busy) return;
    fail("");
    wait(true);
    try {
      if (replace) {
        const [source] = await pick(false);
        if (source) {
          validFile(source);
          show({ item: file.item, source, replace: file });
        }
      } else {
        const path = { id: booth.id, doc: file.document, item: file.item, asset: file.id };
        await download(
          `${endpoint("download", path)}?version=${encodeURIComponent(file.version)}`,
          file.name,
          queue.account,
        );
      }
    } catch (e) {
      fail(problem(e));
    } finally {
      wait(false);
    }
  }
  function stepRow(step: Step) {
    return <Finding step={step} doc={doc} rows={rows} open={action(step)} running={running} />;
  }
  function steps(list: Step[]) {
    return list.map((step, i) => (
      <View key={JSON.stringify([step.item?.id, step.file?.version, step.field, step.label, i])}>
        {stepRow(step)}
        {step.file && step.item && reachable && (
          <View style={styles.tight}>
            {!step.mediaAdvice && (
              <Text variant="small">
                {t(
                  "Open this copy. If it fails, replace it. If it works, ask the operator to test it in myPresenter.",
                )}
              </Text>
            )}
            <View style={styles.wrap}>
              <Button
                label={t("Download file")}
                small
                icon={DownloadSimple}
                disabled={busy}
                onPress={() => void copy(step.file, false)}
              />
              {editable && !locked(step.item) && (
                <Button
                  label={t("Replace file")}
                  small
                  disabled={busy || !!transfer}
                  onPress={() => void copy(step.file, true)}
                />
              )}
            </View>
          </View>
        )}
      </View>
    ));
  }
  const issues = [...result.media, ...result.booth];
  return (
    <Sheet source={source} title={t("Readiness")} onDismiss={() => show("")}>
      <View style={styles.tight} accessibilityLiveRegion="polite">
        <View style={stacked ? styles.tight : styles.between}>
          <View style={!stacked && styles.fill}>
            <Text
              variant={stacked ? "subheading" : "heading"}
              tone={result.status === "progress" ? color.ink : tone}
            >
              {result.heading}
            </Text>
            <Text variant="small" muted>
              {result.summary}
            </Text>
          </View>
          <Text variant="title" tone={tone}>
            {percent}%
          </Text>
        </View>
        <Progress value={percent} label={t("Readiness")} tint={tone} />
      </View>
      {sync && !result.plan.includes(sync) && stepRow(sync)}
      {!!(fileError || error) && <Notice tone="fault">{fileError || error}</Notice>}
      {!!result.roles.length && (
        <View style={styles.tight}>
          {result.roles.map(([role, status]) => (
            <View key={role} style={[styles.wrap, { justifyContent: "space-between" }]}>
              <Text variant="small" muted>
                {role}
              </Text>
              <Text variant="label" style={{ textAlign: "right" }}>
                {status}
              </Text>
            </View>
          ))}
        </View>
      )}
      <View>
        <Group
          label={t(template ? "Template" : "Rundown")}
          count={`${result.planDone} / ${result.planTotal}`}
          hint={
            result.cards
              ? t("Cards ready · {{ready}} of {{total}}", { ready: result.readyCards, total: result.cards })
              : t("Start with one card.")
          }
          expanded={!!result.plan.length}
          complete={result.planDone === result.planTotal}
          blocked={result.plan.some((s) => s.blocked)}
        >
          {!template && !result.plan.length && <Text variant="small">{t("Service time set")}</Text>}
          {template && !result.plan.length && (
            <Text muted variant="small">
              {t("Checks complete")}
            </Text>
          )}
          {steps(result.plan)}
        </Group>
        {(!!report?.joins?.length || !!report?.revisions?.length) && (
          <>
            <View style={styles.line} />
            <Group
              label={t("Slides and transitions")}
              count={
                report.joins?.length
                  ? `${report.joins.filter((j) => j.watched).length} / ${report.joins.length}`
                  : String(report.revisions?.length ?? 0)
              }
            >
              {report.revisions?.map((delta) => (
                <Revision value={delta} key={delta.version ?? delta.file} />
              ))}
              {report.joins?.map((clip) => (
                <Transition clip={clip} key={clip.token} />
              ))}
            </Group>
          </>
        )}
        {(result.filesTotal > 0 || !!issues.length || !!transfer) && (
          <>
            <View style={styles.line} />
            <Group
              label={t("File checks")}
              count={`${result.filesDone} / ${result.filesTotal}`}
              hint={
                result.attached
                  ? t("Files received · {{done}} of {{total}}", {
                      done: result.delivered,
                      total: result.attached,
                    })
                  : running
                    ? t("Checking files…")
                    : result.verified && result.checkedAt
                      ? t("Last checked · {{time}}", { time: result.checkedAt })
                      : undefined
              }
              complete={result.filesTotal > 0 && result.filesDone === result.filesTotal}
              expanded={!!issues.length || !!checks.error}
              blocked={issues.some((s) => s.blocked)}
            >
              {!!report?.pages && (
                <Text variant="small">{t("Previews ready · {{count}}", { count: report.pages })}</Text>
              )}
              {!!report?.clips && (
                <Text variant="small">{t("Media clips checked · {{count}}", { count: report.clips })}</Text>
              )}
              {running && (!!result.attached || report?.retrying) ? (
                <Text variant="small">
                  {t(report?.retrying ? "Checking again automatically…" : "Checking files…")}
                </Text>
              ) : result.attached && result.checkedAt && result.verified ? (
                <Text variant="small">{t("Last checked · {{time}}", { time: result.checkedAt })}</Text>
              ) : null}
              {!!report?.boothOnly && (
                <Text variant="small">{t("Ask the operator to test files that need myPresenter.")}</Text>
              )}
              {steps(issues)}
              {canRepeat && (
                <Button
                  icon={ArrowsClockwise}
                  label={t("Check again")}
                  small
                  disabled={running}
                  onPress={() => void repeat()}
                />
              )}
              {!template && (
                <Text variant="small" muted>
                  {t("The operator checks the room sound and screens separately.")}
                </Text>
              )}
            </Group>
          </>
        )}
        {!!result.timing.length && (
          <>
            <View style={styles.line} />
            <Group label={t("Time estimates")} count={t("Optional")}>
              <Text variant="small" muted>
                {t("Add durations for a more accurate end time.")}
              </Text>
              {steps(result.timing)}
            </Group>
          </>
        )}
      </View>
    </Sheet>
  );
}
function ReadinessScore({
  result,
  onPress,
  source,
}: {
  result: Checks["result"];
  onPress: () => void;
  source?: SheetSource;
}) {
  const t = useT();
  const { editorWidth, scale } = useLayout();
  const compact = editorWidth < 560 * scale;
  return (
    <Row
      label={`${t("Readiness")} · ${result.percent}%`}
      accessibilityHint={t("View readiness details")}
      ref={source}
      testID="readiness"
      onPress={onPress}
      style={{
        flexDirection: compact ? "column" : "row",
        gap: compact ? 0 : 6,
        justifyContent: "center",
        paddingHorizontal: compact ? 4 : 8,
        paddingVertical: 2,
      }}
    >
      <Text variant={compact ? "caption" : "label"} muted>
        {t("Readiness")}
      </Text>
      <Text variant="metric" tone={readinessTone[result.status]} style={{ fontVariant: ["tabular-nums"] }}>
        {result.percent}%
      </Text>
    </Row>
  );
}

export function ReadinessButton({ checks }: { checks: Checks }) {
  const source = useRef<React.ComponentRef<typeof View>>(null);
  const { panel, panelExit, show } = usePlan();
  return (
    <>
      <ReadinessScore result={checks.result} onPress={() => show("readiness")} source={source} />
      {panel === "readiness" && (
        <SheetRoute.Provider value={panelExit}>
          <Panel {...checks} source={source} />
        </SheetRoute.Provider>
      )}
    </>
  );
}
