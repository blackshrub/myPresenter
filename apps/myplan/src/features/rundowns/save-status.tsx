import { useEffect, useState } from "react";
import { View } from "react-native";
import { Button, Notice, Row, styles, Text } from "@/components/controls";
import {
  Check,
  CheckCircle,
  CloudArrowUp,
  CloudCheck,
  Lock,
  WarningCircle,
  WifiSlash,
} from "@/components/icons";
import { useLayout } from "@/components/layout";
import { StatusMark } from "@/components/motion";
import { Confirm, Sheet } from "@/components/sheet";
import { useT } from "@/i18n";
import { problem, retryNotice } from "@/i18n/problem";
import { focusAction, restorePanel } from "@/platform/focus";
import { call, retryDeadline } from "@/services/api/client";
import type { Choices, Conflict } from "@/services/api/routes";
import { color } from "@/theme/tokens";
import { usePlan } from "./edit";
import { dateLabel, items, playbackSections, titleOf } from "./model";

export function SaveStatus({
  mode = "full",
  brief = false,
  autosave = false,
}: {
  mode?: "inline" | "alert" | "full";
  brief?: boolean;
  autosave?: boolean;
}) {
  const { job, queue, live, doc, reachable, pending, data, tab, show, flush } = usePlan();
  const t = useT();
  const { editorWidth, scale } = useLayout();
  const conflict = !!job?.comparison || !!pending?.issue;
  const until = retryDeadline(job?.record.retryAt);
  // Local storage is the first phase of a save. Only report failure when
  // that write fails, and distinguish a local copy from server confirmation.
  const saving = job && !job.storageFailed && (!job.saved || job.saving);
  const local = brief && mode === "inline" && editorWidth < 320 * scale;
  const fault = until ? undefined : job?.fault;
  const notice = until && reachable ? retryNotice(until) : fault;
  useEffect(() => {
    if (mode !== "inline" && (conflict || pending)) return () => restorePanel();
  }, [conflict, pending, mode]);
  const alert = !!(
    conflict ||
    notice ||
    pending ||
    job?.storageFailed ||
    queue.storageError ||
    (!job && !live && !doc.archived && !reachable)
  );
  if ((mode === "inline" && alert) || (mode === "alert" && !alert)) return null;
  // Two complete lines fit next to the transfer action within its touch height.
  const waiting = brief
    ? t("Waiting for the booth")
    : editorWidth < 440 * scale
      ? `${t("Saved in myPlan")}\n${t("Waiting for the booth")}`
      : t("Saved in myPlan · Waiting for the booth");
  const text = live
    ? t(brief ? "Live" : "Live · Editing locked")
    : doc.archived
      ? t("Archived")
      : conflict
        ? t("Transfer paused")
        : notice
          ? notice
          : saving
            ? t("Saving…")
            : job?.storageFailed
              ? t("Changes not saved")
              : job
                ? t(brief ? "Device only" : "Saved on this device only")
                : !reachable
                  ? t("Device offline · Last saved copy")
                  : pending
                    ? waiting
                    : !data.confirmed
                      ? t("Saved in myPlan")
                      : brief
                        ? t(autosave && !local ? "Saved automatically" : "Saved")
                        : t(tab === "templates" ? "Template saved" : "Rundown saved");
  const Glyph = live
    ? Lock
    : conflict || fault
      ? WarningCircle
      : job
        ? CloudArrowUp
        : !reachable
          ? WifiSlash
          : pending || !data.confirmed
            ? CloudCheck
            : CheckCircle;
  const tone =
    conflict || live || fault
      ? color.danger
      : job || !reachable || queue.storageError
        ? color.wait
        : pending || !data.confirmed
          ? color.muted
          : color.good;
  return (
    <View
      style={[
        styles.wrap,
        { gap: 6 },
        mode === "alert" && {
          paddingHorizontal: 14,
          paddingVertical: 5,
          backgroundColor:
            tone === color.danger ? color.dangerBg : tone === color.wait ? color.waitBg : undefined,
        },
      ]}
    >
      <View
        style={[
          styles.row,
          conflict || pending ? styles.fill : styles.shrink,
          { gap: 4, minHeight: mode === "inline" ? 18 : 20 },
        ]}
      >
        <StatusMark confirmed={tone === color.good}>
          <Glyph size={15} color={tone} />
        </StatusMark>
        <Text
          tone={tone}
          style={styles.shrink}
          accessibilityLabel={
            live
              ? t("Live · Editing locked")
              : brief && job?.saved && !saving && !alert
                ? t("Saved on this device only")
                : undefined
          }
          testID="save-status"
          variant={mode === "inline" ? "caption" : "small"}
          accessibilityLiveRegion="polite"
        >
          {text}
        </Text>
      </View>
      {conflict || pending ? (
        <Button
          testID="review-transfer"
          style={editorWidth < 360 * scale ? { paddingHorizontal: 4 } : undefined}
          small
          tone="quiet"
          label={conflict ? t("Review changes") : t("View transfer")}
          onPress={() => show("compare")}
        />
      ) : fault && reachable && !live ? (
        <Button small label={t("Try again")} onPress={() => void flush()} />
      ) : null}
      {(job?.storageFailed || queue.storageError) && (
        <Text variant="small" tone={color.wait}>
          {t("Local storage is full. Keep this page open until your changes are confirmed.")}
        </Text>
      )}
    </View>
  );
}

// Only the field name is gateway copy. Preserve the operator's text verbatim.
export function conflictLabel(label: string, translate: (key: string) => string) {
  const at = label.indexOf(" · ");
  return at < 0 ? translate(label) : translate(label.slice(0, at)) + label.slice(at);
}

export function Difference({
  conflict,
  value,
  onPick,
  first,
}: {
  first?: boolean;
  conflict: Conflict;
  value?: string;
  onPick: (choice: "booth" | "draft") => void;
}) {
  const { data, job, pending, booth, doc, tab } = usePlan();
  const t = useT();
  const [order, setOrder] = useState<ChoicesText>();
  const key = conflict.key;
  const item = key.startsWith("card/") ? key.slice(5, key.lastIndexOf("/")) : "";
  const mine = items(job?.comparison ? doc : (pending?.draft ?? doc)).find((i) => i.id === item);
  const base = job?.comparison?.base ?? data[tab].find((p) => p.id === doc.id);
  const a = mine?.presentation;
  const b = (base ? items(base) : []).find((i) => i.id === item)?.presentation;
  useEffect(() => {
    if (
      !key.endsWith("/groupOrder") ||
      !a?.presentationId ||
      a.presentationId !== b?.presentationId ||
      !data.confirmed
    )
      return;
    const request = new AbortController();
    void call("libraryPreview", {
      path: { id: booth.id, item: a.presentationId },
      signal: request.signal,
    }).then(
      (song) => {
        const order = (link: typeof a) =>
          playbackSections(song, link)
            .map((group) => group.name)
            .join(" → ");
        if (!request.signal.aborted) setOrder({ draft: order(a), booth: order(b) });
      },
      () => {},
    );
    return () => request.abort();
  }, [a, b, key, booth.id, data.confirmed]);
  type ChoicesText = { booth: string; draft: string };
  const title = mine ? titleOf(mine, data.presentations) : "";
  return (
    <View style={styles.tight}>
      {title && !conflict.label.includes(title) && (
        <Text muted variant="small">
          {title}
        </Text>
      )}
      <Text variant="subheading">{conflictLabel(conflict.label, t)}</Text>
      {(["draft", "booth"] as const).map((side) => {
        const label = t(side === "draft" ? "My draft" : "Booth copy");
        const raw = order?.[side] || conflict[side] || t("Empty");
        const description = key === "date" || key.endsWith("/date") ? dateLabel(raw) || raw : raw;
        return (
          <Row
            style={{ borderColor: value === side ? color.ink : color.edge, borderWidth: 1 }}
            selected={value === side}
            key={side}
            testID={first && side === "draft" ? "conflict-start" : undefined}
            label={`${label}, ${description}`}
            onPress={() => onPick(side)}
          >
            <View style={styles.fill}>
              <Text variant="label">{label}</Text>
              <Text>{description}</Text>
            </View>
            {value === side && <Check size={18} />}
          </Row>
        );
      })}
    </View>
  );
}
export function Review() {
  const { job, pending, queue, booth, id, show, reload, data, reachable, live, confirmed, leavePanel } =
    usePlan();
  const t = useT();
  const [selection, pick] = useState<{ version?: string; choices: Choices }>({ choices: {} });
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [discard, ask] = useState<string>();
  const conflicts = job?.comparison?.conflicts ?? pending?.conflicts ?? [];
  const close = () => show("");
  const version = JSON.stringify([
    data.epoch,
    pending?.pendingToken,
    pending?.conflictToken,
    job?.comparison?.token,
  ]);
  const stale = (!!selection.version && selection.version !== version) || (!!discard && discard !== version);
  useEffect(() => {
    if (stale) focusAction("conflict-start");
  }, [stale]);
  const choices = version === selection.version ? selection.choices : {};
  const outdated =
    !!job?.comparison &&
    (job.comparison.epoch !== data.epoch || job.comparison.base.revision !== confirmed.revision);
  useEffect(() => {
    if (!outdated || !reachable || !data.confirmed || busy) return;
    const controller = new AbortController();
    void queue.refreshComparison(id, controller.signal);
    return () => controller.abort();
  }, [outdated, reachable, data.confirmed, busy, id, queue]);
  useEffect(() => {
    if (!job?.comparison && !pending && !busy) show("");
  }, [pending, job?.comparison, busy, show]);
  async function resolve(remove = false) {
    setBusy(true);
    setError("");
    try {
      if (job?.comparison) {
        if (remove) await queue.discard(id);
        else if (!(await queue.flush(id, choices))) {
          setError(queue.jobs.get(id)?.fault || t("The booth copy changed. Review the latest version."));
          return;
        }
      } else if (pending) {
        const path = { id: booth.id, kind: pending.kind, document: pending.id };
        if (remove) await call("discard", { path, query: { version: pending.pendingToken } });
        else if (pending.conflictToken)
          await call("resolve", { path, body: { choices, conflictToken: pending.conflictToken } });
      }
      await reload();
      close();
    } catch (e) {
      setError(problem(e));
      await reload();
    } finally {
      setBusy(false);
      if (remove) leavePanel(() => ask(undefined));
    }
  }
  if (discard === version || (busy && discard !== undefined))
    return (
      <Confirm
        title={t("Discard these changes?")}
        action={t("Discard changes")}
        busy={busy}
        onConfirm={() => void resolve(true)}
        onCancel={() => ask(undefined)}
      >
        {t("The booth copy will remain unchanged. You cannot undo this action.")}
      </Confirm>
    );
  return (
    <Sheet title={t(conflicts.length ? "Review changes" : "Booth transfer")} onDismiss={close} locked={busy}>
      <Text>
        {conflicts.length
          ? t("Choose a version for each field. Other edits are combined automatically.")
          : pending?.issue
            ? t(pending.issue)
            : t("myPlan will send this version when the booth reconnects.")}
      </Text>
      {stale && <Notice tone="wait">{t("The booth copy changed. Review the latest version.")}</Notice>}
      {conflicts.map((c, i) => (
        <Difference
          key={version + c.key}
          conflict={c}
          first={i === 0}
          value={choices[c.key]}
          onPick={(value) => pick({ version, choices: { ...choices, [c.key]: value } })}
        />
      ))}
      {!!(error || job?.fault) && <Notice tone="fault">{error || job?.fault}</Notice>}
      {!!conflicts.length && (
        <Button
          tone="primary"
          label={t("Save choices")}
          busy={busy}
          disabled={
            outdated || live || !data.confirmed || !reachable || conflicts.some((c) => !choices[c.key])
          }
          onPress={() => void resolve()}
        />
      )}
      <Button
        label={t("Discard changes")}
        testID={conflicts.length ? undefined : "conflict-start"}
        disabled={busy || !reachable || live}
        tone="quiet"
        onPress={() => leavePanel(() => ask(version))}
      />
    </Sheet>
  );
}
