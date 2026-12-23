import { useEffect, useRef, useState } from "react";
import { type TextInput, View } from "react-native";
import { Choices } from "@/components/choices";
import { Button, Field, Notice, Row, styles, Text } from "@/components/controls";
import { DetailAction } from "@/components/detail-action";
import { CalendarBlank, Check, Clock, Stack } from "@/components/icons";
import { useLayout } from "@/components/layout";
import { Reveal } from "@/components/motion";
import { Sheet, useSheetExit } from "@/components/sheet";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { feedback } from "@/platform/haptics";
import { Picker } from "@/platform/picker";
import type { PlanDoc, Save } from "@/services/api/routes";
import { type Checkpoint, useCheckpoint } from "@/services/sync/checkpoints";
import { documentKey, type Job } from "@/services/sync/drafts";
import { uid } from "@/services/sync/keys";
import { useDraftRecord, useDrafts } from "@/services/sync/workspace";
import { color } from "@/theme/tokens";
import { useBooth } from "../booths/workspace";
import {
  clock,
  dateLabel,
  items,
  kind,
  numericDate,
  parseClock,
  type Tab,
  today,
  typedDate,
  validDate,
  weekday,
} from "../rundowns/model";

const inlineSourceLimit = 3;

export type FieldKey = "title" | "position" | "timer" | "date" | "start" | "target";
export type FormVersion = {
  epoch?: string;
  pendingToken?: string;
  edited?: Partial<Record<FieldKey, boolean>>;
  base?: Partial<Record<FieldKey, string | null>>;
};
export type Form = FormVersion & {
  form: "new" | "details";
  tab: Tab;
  title: string;
  date?: string;
  start?: string;
  target?: string;
  source?: { tab: Tab; id: string; revision?: string; epoch?: string };
  creation?: "blank" | "template" | "copy";
  creationId?: string;
};
export function schedule(doc?: PlanDoc) {
  return {
    title: doc?.name ?? "",
    date: doc?.date ?? today(),
    start: doc?.startMinute == null ? "" : clock(doc.startMinute),
    target: doc?.targetEndMinute == null ? "" : clock(doc.targetEndMinute),
  };
}
export function copyForm(doc: PlanDoc, tab: Tab, destination: Tab, epoch?: string): Form {
  return {
    ...schedule(doc),
    form: "new",
    tab: destination,
    source: { id: doc.id, tab, revision: doc.revision, epoch },
    creation: tab === "templates" && destination === "rundowns" ? "template" : "copy",
  };
}
export function rejectedForm(record?: Job["record"]): Form | undefined {
  if (!record?.reviewCreation) return;
  const { tab, draft, operation } = record;
  const from = operation?.body.edit.copyFrom;
  return {
    ...schedule(draft),
    form: "new",
    tab,
    creationId: draft.id,
    creation: from ? "copy" : "blank",
    source: from
      ? {
          tab: from.kind === "editTemplate" ? "templates" : "rundowns",
          id: from.id,
          revision: from.revision,
          epoch: operation?.body.epoch,
        }
      : undefined,
  };
}
function ScheduleInput({
  field,
  form,
  update,
  validate,
}: ScheduleProps & { field: "date" | "start" | "target" }) {
  const t = useT();
  const [touched, touch] = useState(false);
  const [typing, setTyping] = useState(false);
  const value = form[field] ?? "";
  const day = field === "date";
  const start = parseClock(form.start ?? "");
  const minutes = parseClock(value);
  const valid = day ? validDate(value) : !Number.isNaN(minutes);
  const normalized = day ? value : minutes == null ? "" : clock(minutes);
  const suggested = day
    ? today()
    : field === "target" && start != null && Number.isFinite(start)
      ? clock(start + 90)
      : field === "start"
        ? "09:00"
        : "10:30";
  const change = (text: string) => update({ ...form, [field]: text });
  const copyDate = day && form.form === "new" && form.creation === "copy" && form.source?.tab !== "templates";
  const label = t(
    copyDate ? "Date for the copy:" : day ? "Date" : field === "start" ? "Start time" : "Target end",
  );
  const choose = t(
    day ? "Set the service date" : field === "start" ? "Set the start time" : "Set the target end time",
  );
  return (
    <Field
      label={label}
      placeholder={day ? "DD/MM/YYYY" : "––:––"}
      keyboardType={day ? "number-pad" : "default"}
      value={day ? (typing || !valid ? numericDate(value) : dateLabel(value)) : value}
      maxLength={day ? (typing ? 10 : undefined) : 5}
      selectTextOnFocus
      autoCorrect={false}
      autoCapitalize="none"
      onChangeText={(text) => change(day ? typedDate(text) : text)}
      onFocus={() => setTyping(day)}
      onBlur={() => {
        setTyping(false);
        touch(true);
      }}
      helper={day && valid && value ? weekday(value) : undefined}
      error={
        (touched || validate) && !valid
          ? t(day ? "Use DD/MM/YYYY, for example 25/12/2026." : "Use a 24-hour time, for example 09:30.")
          : undefined
      }
      trailing={
        <Picker
          label={label}
          mode={day ? "date" : "time"}
          value={valid ? normalized : ""}
          suggested={suggested}
          onChoose={change}
          trigger={(show) => (
            <Button label={choose} tone="quiet" onlyIcon icon={day ? CalendarBlank : Clock} onPress={show} />
          )}
        />
      }
    />
  );
}
type ScheduleProps = { form: Form; update: (next: Form) => void; validate: boolean };
export function ScheduleFields(props: ScheduleProps) {
  const { form, update, validate } = props;
  const t = useT();
  const { scale } = useLayout();
  const title = useRef<React.ComponentRef<typeof TextInput>>(null);
  const missing = validate && !form.title.trim();
  useEffect(() => {
    if (missing) title.current?.focus();
  }, [missing]);
  const start = parseClock(form.start ?? ""),
    target = parseClock(form.target ?? "");
  return (
    <>
      <Field
        ref={title}
        wrapValue
        label={t(form.tab === "rundowns" ? "Rundown name" : "Template name")}
        value={form.title}
        maxLength={160}
        error={missing ? t("Enter a name.") : undefined}
        onChangeText={(next) => update({ ...form, title: next })}
      />
      {form.tab === "rundowns" && (
        <>
          <ScheduleInput {...props} field="date" />
          <View style={[styles.wrap, { alignItems: "flex-start" }]}>
            {(["start", "target"] as const).map((field) => (
              <View key={field} style={{ flex: 1, minWidth: Math.min(188, 72 + 60 * scale) }}>
                <ScheduleInput {...props} field={field} />
              </View>
            ))}
          </View>
          {target != null && start != null && target <= start && (
            <Text muted variant="small">
              {t("The service ends the next day.")}
            </Text>
          )}
        </>
      )}
    </>
  );
}
export function values(form: Form) {
  const name = form.title.trim(),
    date = form.date ?? "";
  if (!name) return;
  if (form.tab === "templates") return { name };
  const startMinute = parseClock(form.start ?? ""),
    targetEndMinute = parseClock(form.target ?? "");
  if (!validDate(date) || Number.isNaN(startMinute) || Number.isNaN(targetEndMinute)) return;
  return { name, date, startMinute, targetEndMinute };
}
export function NewDocument({
  tab,
  onDismiss,
  open,
  initial,
  recovered,
}: {
  tab: Tab;
  onDismiss: () => void;
  open: (id: string) => void;
  initial?: Form;
  recovered?: Checkpoint<Form>;
}) {
  const t = useT();
  const { data, reachable } = useBooth();
  const queue = useDrafts();
  const copy = useCheckpoint<Form>(data.draftKey, "form", recovered);
  const [form, setValue] = useState<Form & { creationId: string }>(() => {
    const saved = recovered?.value ?? initial;
    return {
      form: "new",
      tab,
      creation: "blank",
      ...schedule(),
      ...saved,
      creationId: saved?.creationId ?? uid(),
    };
  });
  function setForm(value: Form) {
    setError("");
    const draft = { ...value, creationId: form.creationId };
    setValue(draft);
    copy.save(draft);
  }
  async function dismiss() {
    // The list reads recoverable forms as soon as the sheet closes.
    await copy.clear();
    onDismiss();
  }
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState("");
  const [search, setSearch] = useState("");
  const [exit, leave] = useSheetExit();
  const [sourcesExit, leaveSources] = useSheetExit();
  const [browsing, browse] = useState(false);
  const [validate, check] = useState(false);
  const source =
    form.source && data[form.source.tab].find((doc) => doc.id === form.source?.id && !doc.archived);
  const mode =
    tab === "rundowns" && form.creation === "copy" && form.source?.tab === "templates"
      ? "template"
      : (form.creation ?? "blank");
  const selected = form.source;
  const sourceDraft = useDraftRecord(queue, selected ? documentKey(selected.tab, selected.id) : undefined);
  const unconfirmed =
    selected &&
    (!!sourceDraft || data.pending.some((p) => p.id === selected.id && p.kind === kind(selected.tab)));
  const changed =
    source &&
    selected &&
    ((selected.revision != null && selected.revision !== source.revision) ||
      (selected.epoch != null && selected.epoch !== data.epoch));
  const blocked = mode !== "blank" && (!source || unconfirmed || changed);
  const heading = tab === "rundowns" ? t("Add rundown") : t("Add template");
  function sources(creation: Form["creation"]) {
    if (creation === "blank") return [];
    const tabs: Tab[] = creation === "template" ? ["templates"] : ["rundowns"];
    if (creation === "copy" && tab === "templates") tabs.push("templates");
    return tabs.flatMap((type) => data[type].filter((doc) => !doc.archived).map((doc) => ({ type, doc })));
  }
  const all = sources(mode);
  const options = [
    { id: "blank" as const, label: t("Blank") },
    ...(tab === "rundowns" && (mode === "template" || sources("template").length)
      ? [{ id: "template" as const, label: t("Template") }]
      : []),
    ...(mode === "copy" || sources("copy").length ? [{ id: "copy" as const, label: t("Copy") }] : []),
  ];
  const matches = all.filter(({ doc }) => doc.name.toLowerCase().includes(search.trim().toLowerCase()));
  const chooseLabel = mode === "template" ? t("Choose a template") : t("Copy from");
  function select(creation: Form["creation"], selected?: (typeof all)[number]) {
    const doc = selected?.doc;
    const original = schedule(source);
    const auto = schedule(doc);
    setForm({
      ...form,
      creation,
      source: selected
        ? { tab: selected.type, id: selected.doc.id, revision: selected.doc.revision, epoch: data.epoch }
        : undefined,
      title: !form.title || form.title === original.title ? auto.title : form.title,
      start: !form.start || form.start === original.start ? auto.start : form.start,
      target: !form.target || form.target === original.target ? auto.target : form.target,
    });
    browse(false);
    setSearch("");
  }
  function sourceInfo({ type, doc }: (typeof all)[number]) {
    const count = items(doc).length;
    const kind = type === "rundowns" ? dateLabel(doc.date) || t("Rundown") : t("Template");
    return [kind, t(count === 1 ? "1 card" : "{{count}} cards", { count })].join(" · ");
  }
  function sourceRow(option: (typeof all)[number]) {
    const { type, doc } = option;
    const info = sourceInfo(option);
    const active = !changed && source === doc;
    const Icon = type === "templates" ? Stack : CalendarBlank;
    return (
      <Row
        label={doc.name}
        accessibilityHint={info}
        key={type + doc.id}
        selected={active}
        onPress={() => leaveSources(() => select(mode, option))}
      >
        <Icon size={19} color={active ? color.brand : color.muted} />
        <View style={styles.fill}>
          <Text variant="label">{doc.name}</Text>
          <Text muted variant="small">
            {info}
          </Text>
        </View>
        {active && <Check size={20} weight="bold" color={color.brand} />}
      </Row>
    );
  }
  async function submit() {
    if (busy || blocked) return;
    const fields = values(form);
    if (!fields) {
      check(true);
      return;
    }
    if (!data.epoch) {
      setError(t("Connect the booth and try again."));
      return;
    }
    const id = form.creationId;
    const body: Save = {
      kind: kind(tab),
      epoch: data.epoch,
      edit: {
        id,
        baseRevision: "0",
        // A service owns editable copies of its cards. Legacy linked cards
        // remain read-only, but new services always pin the source revision.
        ...(mode !== "blank" && source && form.source
          ? {
              copyFrom: {
                id: source.id,
                kind: kind(form.source.tab),
                revision: source.revision,
                ...fields,
              },
            }
          : {
              replace: {
                id,
                revision: "0",
                segments: [{ id: uid(), name: t("Service"), items: [] }],
                ...fields,
              },
            }),
      },
    };
    setBusy(true);
    setError("");
    try {
      const provisional: PlanDoc = body.edit.replace ?? { id, revision: "0", segments: [], ...fields };
      const job = queue.edit({ tab, epoch: data.epoch, draft: provisional, base: provisional }, body);
      const key = documentKey(tab, id);
      if (reachable) await queue.flush(key);
      if (job.record.reviewCreation) {
        if (!initial?.creationId) {
          // Keep this sheet open when the rejection arrives during Create.
          // A later offline rejection is reviewed from the saved job instead.
          setForm(form);
          await queue.discard(key);
          setError(job.fault ?? t("The booth copy changed. Review the latest version."));
        }
        return;
      }
      if (job.fault && queue.jobs.has(key) && !job.saved) {
        setError(job.fault);
        return;
      }
      await copy.clear();
      if (!queue.jobs.has(key)) feedback("success");
      leave(() => open(id));
    } catch (e) {
      setError(problem(e));
    } finally {
      setBusy(false);
    }
  }
  return (
    <Sheet
      exitRef={exit}
      title={heading}
      onDismiss={dismiss}
      locked={busy}
      footer={
        <Button
          label={t("Create")}
          tone="primary"
          busy={busy}
          disabled={busy || blocked}
          onPress={() => void submit()}
        />
      }
    >
      {!!recovered && <Notice>{t("Form restored on this device")}</Notice>}
      {copy.failed && (
        <Notice tone="wait">
          {t("Local storage is full. Keep this page open until your changes are confirmed.")}
        </Notice>
      )}
      {options.length > 1 && (
        <View style={styles.tight}>
          <Text variant="label">{t("Start from")}</Text>
          <Choices
            label={t("Start from")}
            options={options}
            value={mode}
            onChange={(creation) => {
              if (creation === mode) return;
              const available = sources(creation);
              select(creation, available.length === 1 ? available[0] : undefined);
              if (available.length > inlineSourceLimit) browse(true);
            }}
          />
        </View>
      )}
      {mode !== "blank" && (
        <Reveal key={mode} style={styles.tight}>
          {!all.length ? (
            <Text muted>{t("No sources available.")}</Text>
          ) : (
            <>
              {all.length <= inlineSourceLimit ? (
                all.map(sourceRow)
              ) : (
                <DetailAction
                  icon={mode === "template" ? Stack : CalendarBlank}
                  label={source?.name ?? chooseLabel}
                  hint={source && selected ? sourceInfo({ type: selected.tab, doc: source }) : undefined}
                  action={() => browse(true)}
                />
              )}
              {unconfirmed ? (
                <Notice tone="wait">{t("Wait for the booth to save the original before copying.")}</Notice>
              ) : changed ? (
                <Notice tone="wait">
                  {t("The original changed. Select it again to copy the latest version.")}
                </Notice>
              ) : (
                <Text variant="small" muted>
                  {t("Cards are copied without attachments.")}
                </Text>
              )}
            </>
          )}
          {browsing && (
            <Sheet
              exitRef={sourcesExit}
              title={chooseLabel}
              onDismiss={() => {
                browse(false);
                setSearch("");
              }}
            >
              {(all.length > 5 || !!search) && (
                <Field label={t("Find a source")} value={search} onChangeText={setSearch} />
              )}
              {matches.map(sourceRow)}
              {!matches.length && <Text muted>{t("No matches. Try a different search.")}</Text>}
            </Sheet>
          )}
        </Reveal>
      )}
      <ScheduleFields form={form} update={setForm} validate={validate} />
      {error && !changed ? <Notice tone="fault">{error}</Notice> : null}
      {!reachable ? <Notice tone="wait">{t("Device offline. Changes stay on this device.")}</Notice> : null}
    </Sheet>
  );
}
