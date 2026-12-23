import { useState } from "react";
import { View } from "react-native";
import { Button, Notice, styles, Text } from "@/components/controls";
import { DetailAction } from "@/components/detail-action";
import { Trash } from "@/components/icons";
import { Confirm } from "@/components/sheet";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { call } from "@/services/api/client";
import { color } from "@/theme/tokens";
import { useSession } from "../auth/session";
import { usePlan } from "./edit";

// A rundown that only waits in myPlan, or that the operator never touched, is
// the PIC's to delete. The gateway checks this again. For any other rundown the
// operator decides, so work at the booth never disappears from a distance.
function useDeletion() {
  const { doc, tab, data, editable, pending, reachable } = usePlan();
  if (tab !== "rundowns" || !editable) return;
  if (doc.revision === "0") return pending && reachable ? "queued" : undefined;
  if (reachable && data.confirmed && !pending && data.removable?.includes(doc.id)) return "own";
  return (data.planProtocol ?? 0) >= 73 && !doc.deleteRequestedBy ? "ask" : undefined;
}
export function DeleteAction() {
  const t = useT();
  const { show } = usePlan();
  const way = useDeletion();
  if (!way) return null;
  return (
    <DetailAction
      icon={Trash}
      danger
      label={t(way === "ask" ? "Ask to delete" : "Delete rundown")}
      hint={way === "ask" ? t("The operator decides.") : undefined}
      action={() => show("delete")}
    />
  );
}
export function DeleteRundown() {
  const t = useT();
  const { me } = useSession();
  const { doc, booth, queue, pending, edit, flush, show, back, reload, leavePanel } = usePlan();
  // The answer must not change its meaning while the question is open.
  const [way] = useState(useDeletion());
  const [busy, setBusy] = useState(false);
  const [error, report] = useState("");
  const ask = way === "ask";
  async function remove() {
    setBusy(true);
    report("");
    try {
      if (way === "queued" && pending)
        await call("discard", {
          path: { id: booth.id, kind: "editRundown", document: doc.id },
          query: { version: pending.pendingToken },
          account: queue.account,
        });
      else {
        if (!(await flush())) throw Error();
        const latest = queue.snapshot?.rundowns.find((d) => d.id === doc.id) ?? doc;
        await call("deleteRundown", {
          path: { id: booth.id, doc: doc.id },
          header: { "If-Match": `"${latest.revision}"` },
          account: queue.account,
        });
      }
      await reload();
      leavePanel(back);
    } catch (e) {
      report(problem(e));
      setBusy(false);
    }
  }
  return (
    <Confirm
      title={t(ask ? "Ask the operator to delete?" : "Delete this rundown?")}
      action={t(ask ? "Ask to delete" : "Delete rundown")}
      danger={!ask}
      busy={busy}
      onCancel={() => show("")}
      onConfirm={() => {
        if (!ask) return void remove();
        leavePanel(() => {
          edit({ ...doc, deleteRequestedBy: me.name });
          show("");
        });
      }}
    >
      {[
        doc.name,
        t(
          ask
            ? "The rundown stays at the booth until the operator decides. Songs, slides and media stay in the library."
            : "The operator has not changed it and it has no files. You cannot undo this.",
        ),
      ].join("\n\n")}
      {!!error && (
        <Text tone={color.danger} accessibilityRole="alert">
          {`\n\n${error}`}
        </Text>
      )}
    </Confirm>
  );
}
export function DeleteRequested() {
  const t = useT();
  const { doc, editable, edit } = usePlan();
  if (!doc.deleteRequestedBy) return null;
  return (
    <Notice
      tone="wait"
      action={
        <View style={styles.wrap}>
          <Button
            small
            label={t("Cancel request")}
            disabled={!editable}
            onPress={() => edit({ ...doc, deleteRequestedBy: "" })}
          />
        </View>
      }
    >
      {t("{{name}} asked the operator to delete this rundown.", { name: doc.deleteRequestedBy })}
    </Notice>
  );
}
