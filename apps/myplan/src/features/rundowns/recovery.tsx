import { useEffect, useState } from "react";
import { View } from "react-native";
import { Button, Notice, styles, Text } from "@/components/controls";
import { Confirm, useSheetExit } from "@/components/sheet";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { setPref } from "@/platform/preferences";
import { type Checkpoint, copies, currentCopy, discardCopy } from "@/services/sync/checkpoints";
import { documentKey } from "@/services/sync/drafts";
import { useDrafts } from "@/services/sync/workspace";
import { useBooth } from "../booths/workspace";
import type { Form, FormVersion } from "../templates/create-document";
import { type ItemDraft, kind, localTimestamp, type Tab } from "./model";

export type CardForm = FormVersion & {
  tab: Tab;
  document: string;
  revision: string;
  form: "section" | "add";
  item?: ItemDraft;
  segment?: string;
  anchor?: string;
  title: string;
  position?: number;
  timer?: string;
  timed?: boolean;
};
type LegacyForm = CardForm | (Form & { document?: string; revision?: string; template?: boolean });
export type FormCopy = Checkpoint<LegacyForm>;
function destination(value: LegacyForm) {
  return value.form === "new" && value.template !== undefined
    ? value.template
      ? "templates"
      : "rundowns"
    : value.tab;
}
export function Recovery({
  tab,
  doc,
  open,
  onResume,
}: {
  tab: Tab;
  doc?: string;
  open: (id: string) => void;
  onResume: (copy: FormCopy) => void;
}) {
  const { data } = useBooth();
  const queue = useDrafts();
  const [forms, list] = useState<FormCopy[]>([]);
  const [error, setError] = useState("");
  const [exit, leave] = useSheetExit();
  const [discard, ask] = useState(false);
  const t = useT();
  const documents = data[tab];
  useEffect(() => {
    let mounted = true;
    void copies<LegacyForm>(data.draftKey, "form").then((result) => {
      if (mounted)
        list(
          result.filter((row) => {
            const v = row.value;
            return (
              destination(v) === tab &&
              ["new", "add", "section", "details"].includes(v.form) &&
              (doc
                ? v.document === doc && v.form !== "new"
                : v.form === "new" || documents.some((d) => d.id === v.document))
            );
          }),
        );
    });
    return () => {
      mounted = false;
    };
  }, [tab, doc, data.draftKey, documents]);
  const plan = queue.recovery.find((c) => c.value.tab === tab && (!doc || c.value.draft.id === doc));
  const form = forms[0];
  if (!plan && !form) return null;
  const id = plan?.value.draft.id ?? form?.value.document;
  const target = data[tab].find((d) => d.id === id);
  const canRecover =
    !plan ||
    (!!target &&
      !target.archived &&
      data.liveRundown !== id &&
      !queue.jobs.has(documentKey(tab, target.id)) &&
      !data.pending.some((p) => p.id === id && p.kind === kind(tab) && p.issue));
  const info = plan ?? form;
  const name = plan?.value.draft.name || form?.value.title?.trim() || target?.name;
  const template = tab === "templates";
  const subject = plan
    ? t(template ? "Unsent template changes" : "Unsent rundown changes")
    : form.value.form === "new"
      ? t(template ? "New template draft" : "New rundown draft")
      : form.value.form === "add"
        ? t("New card draft")
        : form.value.form === "section"
          ? t("Segment draft")
          : t(template ? "Template details draft" : "Service details draft");
  const description = [subject, name].filter(Boolean).join(" · ");
  async function respond(remove = false) {
    setError("");
    ask(false);
    try {
      if (plan) {
        const record = await queue.recover(plan, remove);
        if (!remove) {
          const key = `${data.draftKey}:${documentKey(tab, record.draft.id)}:`;
          setPref(`${key}card`, record.selected);
          setPref(`${key}pane`, record.pane);
          if (record.selected) setPref(`${key}open`, "1");
          open(record.draft.id);
        }
      } else if (form) {
        if (remove) await discardCopy(form);
        else {
          const value = await currentCopy(form);
          if (!value) {
            setError(t("This draft is no longer available. Reopen the list."));
            return;
          }
          if (value.form === "new" && value.creationId && data[tab].some((d) => d.id === value.creationId)) {
            await discardCopy(form);
            open(value.creationId);
          } else onResume({ ...form, value: { ...value, tab } });
        }
        list(forms.slice(1));
      }
    } catch (e) {
      setError(problem(e));
    }
  }
  return (
    <View style={styles.tight}>
      <Notice
        tone={plan ? "wait" : "info"}
        action={
          <View style={styles.wrap}>
            <Button
              small
              label={t(plan ? "Apply draft" : "Continue")}
              disabled={!canRecover}
              onPress={() => void respond()}
            />
            <Button small tone="quiet" label={t("Discard draft")} onPress={() => ask(true)} />
          </View>
        }
      >
        {[description, t("Saved here on {{date}}", { date: localTimestamp(info.at) })].join("\n")}
      </Notice>
      {!canRecover && (
        <Text muted variant="small">
          {t("Check access and save any open draft before restoring.")}
        </Text>
      )}
      {!!error && <Notice tone="fault">{error}</Notice>}
      {discard && (
        <Confirm
          exitRef={exit}
          action={t("Discard draft")}
          title={t("Discard this draft?")}
          onConfirm={() => leave(() => void respond(true))}
          onCancel={() => ask(false)}
        >
          {[description, t("Only the draft on this device will be deleted.")].join("\n")}
        </Confirm>
      )}
    </View>
  );
}
