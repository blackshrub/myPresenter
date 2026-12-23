import { useState } from "react";
import { View } from "react-native";
import { Button, Field, Notice, Row, Switch, styles, Text } from "@/components/controls";
import { CaretDown, Check, Trash } from "@/components/icons";
import { Confirm, Sheet } from "@/components/sheet";
import { t, useT } from "@/i18n";
import { focusAction } from "@/platform/focus";
import type { Segment } from "@/services/api/routes";
import { useCheckpoint } from "@/services/sync/checkpoints";
import { uid } from "@/services/sync/keys";
import { color, radius } from "@/theme/tokens";
import { useTransfers } from "../attachments/provider";
import {
  type FieldKey,
  type Form,
  type FormVersion,
  ScheduleFields,
  schedule,
  values,
} from "../templates/create-document";
import { usePlan } from "./edit";
import { MinuteField } from "./minute-field";
import {
  dateLabel,
  duration,
  durationError,
  insertionLabel,
  locked,
  minuteValue,
  parseDuration,
  restoredMinutes,
  titleOf,
} from "./model";
import type { CardForm, FormCopy } from "./recovery";
import { Difference } from "./save-status";

// The same field can change again while the comparison is open. A choice
// accepts only the latest value for that field, never the whole old record.
type Values = NonNullable<FormVersion["base"]>;
function conflicts(form: FormVersion, latest: Values, proposed: Values) {
  return (Object.keys(latest) as FieldKey[]).filter(
    (key) =>
      (!form.edited || form.edited[key]) && proposed[key] !== latest[key] && form.base?.[key] !== latest[key],
  );
}
function conflictRows(
  keys: FieldKey[],
  latest: Values,
  proposed: Values,
  title: string,
  apply: (key: FieldKey, keep: boolean) => void,
) {
  return keys.map((key, i) => {
    const labels = {
      title,
      position: "Segment position",
      timer: "Stage timer",
      date: "Date",
      start: "Start time",
      target: "Target end",
    };
    const format = (v?: string | null) => {
      if (v === null) return t("Off");
      if (!v) return t("Empty");
      if (key === "date") return dateLabel(v) || v;
      if (key !== "timer") return v;
      const seconds = Number(v);
      return Number.isFinite(seconds) ? duration(seconds) : durationError();
    };
    return (
      <Difference
        key={JSON.stringify([key, latest[key]])}
        first={i === 0}
        conflict={{
          key: `form/${key}`,
          label: labels[key],
          draft: format(proposed[key]),
          booth: format(latest[key]),
        }}
        onPick={(side) => {
          apply(key, side === "draft");
          focusAction(keys.length > 1 ? "conflict-start" : "save-form");
        }}
      />
    );
  });
}
type Context = { copy?: FormCopy; dismiss: () => void };
export function CheckpointNotice({
  copy,
  failed,
  needsReview,
}: {
  copy?: FormCopy;
  failed: boolean;
  needsReview?: boolean;
}) {
  const t = useT();
  const { doc, data, pending } = usePlan();
  if (failed)
    return (
      <Notice tone="wait">
        {t("Local storage is full. Keep this page open until your changes are confirmed.")}
      </Notice>
    );
  if (!copy) return null;
  if (needsReview) return <Notice>{t("Form restored. Choose which values to keep.")}</Notice>;
  const { revision, epoch, pendingToken } = copy.value;
  const changed =
    revision &&
    (revision !== doc.revision ||
      (epoch !== undefined && epoch !== data.epoch) ||
      (pendingToken ?? "") !== (pending?.pendingToken ?? ""));
  return (
    <Notice>
      {t(
        changed
          ? "Form restored. Check the details against the latest version."
          : "Form restored on this device",
      )}
    </Notice>
  );
}
export function DocumentDetails({ copy, dismiss }: Context) {
  const t = useT();
  const { data, tab, doc, editable, edit, pending } = usePlan();
  const latest = { ...schedule(doc), date: doc.date ?? "" };
  const [draft, set] = useState<Form>(() =>
    copy?.value.form === "details" ? copy.value : { form: "details", tab, ...latest, edited: {} },
  );
  // Older forms predate per-field tracking. Show their original
  // values for explicit review. Newer forms follow every untouched field.
  const fields = ["title", "start", "target", "date"] as const;
  const form = { ...draft };
  for (const field of fields) if (draft.edited && !draft.edited[field]) form[field] = latest[field];
  const checkpoint = useCheckpoint(data.draftKey, "form", copy);
  const [invalid, warn] = useState(false);
  const diff = conflicts(form, tab === "templates" ? { title: latest.title } : latest, form);
  function resolve(key: FieldKey, keep: boolean) {
    if (key === "timer" || key === "position") return;
    const next = { ...form, base: { ...form.base, [key]: latest[key] } };
    if (!keep) next[key] = latest[key];
    update(next);
  }
  function update(next: Form) {
    if (draft.edited) {
      next.edited = { ...draft.edited };
      next.base = { ...next.base };
      for (const field of fields)
        if (next[field] !== form[field]) {
          if (!draft.edited[field]) next.base[field] = latest[field];
          next.edited[field] = next[field] !== latest[field];
        }
    }
    set(next);
    checkpoint.save({
      ...next,
      document: doc.id,
      revision: doc.revision,
      epoch: data.epoch,
      pendingToken: pending?.pendingToken,
    });
  }
  function done() {
    void checkpoint.clear();
    dismiss();
  }
  const heading = t(tab === "templates" ? "Template details" : "Service details");
  if (!editable)
    return (
      <Sheet title={heading} onDismiss={dismiss}>
        <Text variant="heading">{doc.name}</Text>
        <Text>{[dateLabel(doc.date), form.start, form.target].filter(Boolean).join(" · ")}</Text>
      </Sheet>
    );
  function submit() {
    if (diff.length) return;
    const next = values(form);
    if (!next) {
      warn(true);
      return;
    }
    edit({ ...doc, ...next });
    done();
  }
  return (
    <Sheet
      title={heading}
      onDismiss={done}
      footer={
        <Button
          testID="save-form"
          label={t("Save details")}
          disabled={!!diff.length}
          tone="primary"
          onPress={submit}
        />
      }
    >
      <CheckpointNotice copy={copy} failed={checkpoint.failed} needsReview={diff.length > 0} />
      <ScheduleFields form={form} update={update} validate={invalid} />
      {conflictRows(diff, latest, form, tab === "templates" ? "Template name" : "Rundown name", resolve)}
    </Sheet>
  );
}
export function SegmentDialog({ copy, dismiss }: Context) {
  const { tab, doc, data, target, editable, edit, pending, leavePanel } = usePlan();
  const t = useT();
  const checkpoint = useCheckpoint(data.draftKey, "form", copy);
  const base = target?.media?.stageTimerSeconds;
  const initial = minuteValue(base ?? 1800);
  const at = target ? doc.segments.indexOf(target) : doc.segments.length;
  const [draft, set] = useState<CardForm>(() =>
    copy?.value.form === "section"
      ? { ...copy.value, timer: restoredMinutes(copy.value.timer ?? "") }
      : {
          tab,
          document: doc.id,
          revision: doc.revision,
          form: "section",
          edited: {},
          epoch: data.epoch,
          pendingToken: pending?.pendingToken,
          segment: target?.id,
          title: target?.name ?? "",
          timer: initial,
          timed: !!base,
          position: at + 1,
        },
  );
  const form = { ...draft };
  const oldTimer = /^(\d{1,4}):([0-5]\d)$/.exec(form.base?.timer ?? "");
  if (oldTimer) form.base = { ...form.base, timer: String(Number(oldTimer[1]) * 60 + Number(oldTimer[2])) };
  if (target && draft.edited) {
    if (!draft.edited.title) form.title = target.name;
    if (!draft.edited.timer) {
      form.timed = !!base;
      form.timer = initial;
    }
    if (!draft.edited.position) form.position = at + 1;
  }
  const removed = !!draft.segment && !target;
  const [remove, ask] = useState(false);
  const [placing, place] = useState(false);
  const supports = (data.planProtocol ?? 0) >= 56;
  const move = !!target && !target.fromTemplate && !target.items?.some(locked);
  const seconds = !form.timed
    ? null
    : base && form.timer === initial
      ? base
      : parseDuration(form.timer ?? "");
  const invalid = !!form.timed && !seconds;
  // A restored form can name a place that no longer exists.
  const position = move ? Math.min(Math.max(Number(form.position) || 1, 1), doc.segments.length) - 1 : at;
  const places = [
    t("First segment"),
    ...doc.segments.filter((row) => row !== target).map(({ name }) => t("After {{card}}", { card: name })),
  ];
  // Compare exact seconds across booth edits, even when two times round to the same minute.
  const latest = { title: target?.name, timer: base ? String(base) : null, position: String(at + 1) };
  const proposed = {
    title: form.title,
    timer: form.timed ? String(seconds ?? "") : null,
    position: String(form.position ?? ""),
  };
  const diff = target
    ? conflicts(form, latest, proposed).filter(
        (k) => (k !== "position" || move) && (k !== "timer" || supports),
      )
    : [];
  function resolve(key: FieldKey, keep: boolean) {
    if (key !== "title" && key !== "timer" && key !== "position") return;
    const next: Partial<CardForm> = { base: { ...form.base, [key]: latest[key] } };
    if (!keep) {
      if (key === "title") next.title = latest.title;
      if (key === "position") next.position = at + 1;
      if (key === "timer") {
        next.timed = !!base;
        next.timer = initial;
      }
    }
    change(next);
  }
  function change(value: Partial<CardForm>) {
    const next = {
      ...form,
      ...value,
      epoch: data.epoch,
      pendingToken: pending?.pendingToken,
      revision: doc.revision,
    };
    if (draft.edited && target) {
      next.edited = { ...draft.edited };
      next.base = { ...next.base };
      if (!draft.edited.title) next.base.title = latest.title;
      if (!draft.edited.timer) next.base.timer = latest.timer;
      if (!draft.edited.position) next.base.position = latest.position;
      if ("title" in value) next.edited.title = next.title !== target.name;
      if ("position" in value) next.edited.position = next.position !== at + 1;
      if ("timer" in value || "timed" in value)
        next.edited.timer = next.timed !== !!base || next.timer !== initial;
    }
    set(next);
    checkpoint.save(next);
  }
  function done() {
    void checkpoint.clear();
    dismiss();
  }
  function submit() {
    if (diff.length || !editable || !form.title.trim() || invalid) return;
    const value: Segment = { ...(target ?? { id: uid(), items: [] }), name: form.title.trim() };
    if (supports && seconds !== (base ?? null)) value.media = { ...value.media, stageTimerSeconds: seconds };
    const segments = doc.segments.filter((row) => row !== target);
    segments.splice(position, 0, value);
    edit({ ...doc, segments });
    done();
  }
  if (removed || !editable)
    return (
      <Sheet title={t("Edit segment")} onDismiss={dismiss}>
        <Notice tone="wait">
          {t(
            removed
              ? "This segment was removed. Your draft is still on this device."
              : "This rundown is locked.",
          )}
        </Notice>
      </Sheet>
    );
  const canRemove = move && !target?.items?.length && doc.segments.length > 1;
  if (remove && target && canRemove)
    return (
      <Confirm
        title={t("Remove segment?")}
        action={t("Remove segment")}
        onCancel={() => ask(false)}
        onConfirm={() =>
          leavePanel(() => {
            edit({ ...doc, segments: doc.segments.filter((s) => s !== target) });
            done();
          })
        }
      >
        {target.name}
      </Confirm>
    );
  return (
    <Sheet title={t(target ? "Edit segment" : "Add segment")} onDismiss={done}>
      <CheckpointNotice copy={copy} failed={checkpoint.failed} needsReview={diff.length > 0} />
      <Field
        wrapValue
        label={t("Segment name")}
        value={form.title}
        maxLength={160}
        onChangeText={(title) => change({ title })}
      />
      {move && doc.segments.length > 1 && (
        <View style={{ gap: 6 }}>
          <Text variant="label">{t("Segment position")}</Text>
          <Row
            label={`${t("Segment position")}, ${places[position]}`}
            accessibilityState={{ expanded: placing }}
            onPress={() => place(!placing)}
            style={{
              borderWidth: 1,
              borderColor: color.field,
              borderRadius: radius.field,
              paddingHorizontal: 12,
            }}
          >
            <Text style={styles.fill}>{places[position]}</Text>
            <CaretDown size={16} color={color.muted} />
          </Row>
          {placing && (
            <View>
              {places.map((name, i) => (
                <Row
                  key={name + String(i)}
                  label={name}
                  selected={i === position}
                  onPress={() => {
                    change({ position: i + 1 });
                    place(false);
                  }}
                >
                  <Text style={styles.fill}>{name}</Text>
                  {i === position && <Check size={18} />}
                </Row>
              ))}
            </View>
          )}
        </View>
      )}
      {supports && (
        <>
          <View style={styles.between}>
            <View style={styles.fill}>
              <Text variant="label">{t("Stage timer")}</Text>
              <Text variant="small" muted>
                {t("The timer starts when this segment goes Live.")}
              </Text>
            </View>
            <Switch
              accessibilityLabel={t("Stage timer")}
              value={!!form.timed}
              onValueChange={(timed) => change({ timed })}
            />
          </View>
          {form.timed && (
            <MinuteField
              beside
              label={t("Timer duration")}
              value={form.timer}
              onChangeText={(timer) => change({ timer })}
              error={invalid ? durationError() : undefined}
            />
          )}
        </>
      )}
      {conflictRows(diff, latest, proposed, "Segment name", resolve)}
      <Button
        testID="save-form"
        label={t(target ? "Save segment" : "Add segment")}
        tone="primary"
        disabled={
          !!diff.length ||
          !editable ||
          invalid ||
          !form.title.trim() ||
          (!target && doc.segments.length >= 90)
        }
        onPress={submit}
      />
      {canRemove && (
        <Button
          icon={Trash}
          tone="quiet"
          label={t("Remove segment")}
          onPress={() => leavePanel(() => ask(true))}
        />
      )}
    </Sheet>
  );
}
export function Remove() {
  const { doc, title, active, removeCard, show, editable, leavePanel } = usePlan();
  const uploads = useTransfers();
  const t = useT();
  const blocked = [...uploads.jobs, ...uploads.imports].some(
    (job) => job.item === active?.id && job.doc === doc.id,
  );
  if (!editable || !active || locked(active) || blocked)
    return (
      <Sheet title={t("Remove card")} onDismiss={() => show("")}>
        <Notice tone="wait">
          {t(blocked ? "Finish or cancel the upload first." : "This card is locked.")}
        </Notice>
      </Sheet>
    );
  return (
    <Confirm
      title={t("Remove this card?")}
      onConfirm={() => leavePanel(removeCard)}
      onCancel={() => show("")}
      action={t("Remove card")}
    >
      {title}
    </Confirm>
  );
}
export function Move() {
  const { title, active, doc, data, move, show } = usePlan();
  const t = useT();
  const [q, search] = useState("");
  const match = (name: string) => name.toLowerCase().includes(q.trim().toLowerCase());
  return (
    <Sheet title={t("Move card")} onDismiss={() => show("")}>
      <Text variant="label">{title}</Text>
      <Field label={t("Find a segment or card")} value={q} onChangeText={search} />
      {active &&
        doc.segments.map((section) => {
          const list = (section.items ?? []).filter((i) => i !== active);
          const rows = list.filter(
            (card, i) =>
              (!locked(card) || list.findLastIndex(locked) === i) &&
              (match(section.name) || match(titleOf(card, data.presentations))),
          );
          if (!match(section.name) && !rows.length) return null;
          return (
            <View key={section.id} style={styles.tight}>
              <Text variant="subheading">{section.name}</Text>
              <Row
                label={t("First in {{name}}", { name: section.name })}
                onPress={() => move(active, section, undefined, false)}
              >
                <Text>{t("First in this segment")}</Text>
              </Row>
              {rows.map((card) => {
                const after = t("After {{card}}", { card: titleOf(card, data.presentations) });
                return (
                  <Row key={card.id} label={after} onPress={() => move(active, section, card.id)}>
                    <Text>{after}</Text>
                  </Row>
                );
              })}
            </View>
          );
        })}
    </Sheet>
  );
}
export function InsertionInstruction() {
  const { active, cards, data, show, editable, patch, live } = usePlan();
  const t = useT();
  const close = () => show("");
  const link = active?.placement;
  const anchor = cards.find((c) => c.id === link?.anchorItemId);
  return (
    <Sheet title={t("File placement note")} onDismiss={close}>
      {link && <Text variant="subheading">{insertionLabel(link, anchor, data.presentations)}</Text>}
      <Text muted>
        {t("This tells the operator where to insert the attachment. The card stays in the rundown.")}
      </Text>
      {active && link && editable && !live && !locked(active) && (
        <Button
          label={t("Remove placement note")}
          icon={Trash}
          onPress={() => {
            patch({ placement: null });
            close();
          }}
        />
      )}
    </Sheet>
  );
}
