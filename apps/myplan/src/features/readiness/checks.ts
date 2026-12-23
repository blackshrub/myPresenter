import { useQuery } from "@tanstack/react-query";
import { useEffect, useState } from "react";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { ApiError, call } from "@/services/api/client";
import { useTransfers } from "../attachments/provider";
import type { useEdit } from "../rundowns/edit";
import { readiness } from "./readiness";

// A booth restart can reuse revision numbers. Recheck the exact session and
// file versions, including inherited template files and speaker submissions.
export function useChecks(
  editor: Pick<
    ReturnType<typeof useEdit>,
    "doc" | "tab" | "data" | "booth" | "reachable" | "live" | "pending" | "job" | "cards" | "reload" | "queue"
  >,
  autoCheck = true,
) {
  const { doc, tab, data, booth, reachable, live, pending, job, cards, reload, queue } = editor;
  const uploads = useTransfers();
  const t = useT();
  const template = tab === "templates";
  const path = { id: booth.id, doc: doc.id };
  const revision = doc.revision;
  const current = data.rehearsals?.[doc.id];
  const report = !template && !job && !pending?.issue && current?.revision === revision ? current : undefined;
  const ids = new Set(cards.map((c) => c.presentation?.presentationId));
  const versions = [
    ...data.attachments
      .filter((f) => f.document === doc.id || f.document === doc.templateId)
      .map((f) => [f.item, f.version, !!f.arrived]),
    ...data.presentations.filter((p) => ids.has(p.id)).map((p) => [p.id, p.revision]),
    ...data.speakers.filter((s) => s.document === doc.id && s.canva).map((s) => [s.item, s.canva?.id]),
  ];
  // Local files can change while the booth is disconnected even if the
  // document epoch and revision do not. Detach both successes and failures.
  const connected = reachable && data.confirmed;
  const target = JSON.stringify([
    data.epoch,
    tab,
    doc.id,
    revision,
    pending?.pendingToken,
    versions,
    connected,
  ]);
  const [work, setWork] = useState<{ key: string; error?: string }>();
  const check = useQuery({
    queryKey: ["booth-files", queue.account, booth.id, target],
    enabled: false,
    retry: false,
    networkMode: "always",
    gcTime: 0,
    queryFn: async ({ signal }) => {
      const result = await call("checkFiles", {
        path,
        signal,
        timeout: 30000,
        body: { revision },
        account: queue.account,
      });
      if (result.revision !== revision || !Array.isArray(result.issues))
        throw new ApiError(409, t("The file check did not finish."));
      return result;
    },
  });
  const transfers = [...uploads.jobs, ...uploads.imports].filter(
    (row) => row.tab === tab && row.doc === doc.id,
  );
  const stopped = transfers.find((row) =>
    "step" in row ? ["paused", "missing", "error"].includes(row.step) : !!row.error,
  );
  const transfer = stopped ?? transfers[0];
  const checking = check.isFetching;
  const fault = check.isError ? problem(check.error) : "";
  const result = readiness(doc, data, {
    template,
    connected,
    online: connected,
    saving: !!job,
    pending,
    rehearsal: report,
    transfers: transfers.map((row) => row.item),
    stopped: stopped?.name,
    comparison: !!job?.comparison,
    checking,
    checked: check.data,
    fault,
    live,
    offline: !reachable,
  });
  const automatic =
    autoCheck && result.canCheck && !report?.waiting && !check.isFetched && !checking && !live
      ? target
      : undefined;
  const refetch = check.refetch;
  useEffect(() => {
    if (!connected) setWork(undefined);
    if (!automatic) return;
    const id = setTimeout(() => void refetch(), 300);
    return () => clearTimeout(id);
  }, [automatic, connected, refetch]);
  const busy = work?.key === target && work.error === undefined;
  const running = checking || !!report?.waiting || busy;
  const canRepeat =
    reachable &&
    !live &&
    !doc.archived &&
    !pending &&
    !job &&
    !transfer &&
    (!!report?.total || result.canCheck);
  async function repeat() {
    if (!canRepeat || running) return;
    setWork({ key: target });
    try {
      const local = !!fault || result.booth.some((step) => step.blocked);
      const failed = report?.issues.some(
        (i) => i.kind === "file" || i.kind === "embedded" || i.kind === "interrupted",
      );
      if (result.canCheck && (!failed || local)) await refetch();
      if (report?.total && (failed || !local)) {
        await call("rehearse", { path, query: failed ? { failed: "1" } : undefined, account: queue.account });
        await reload();
      }
      setWork(undefined);
    } catch (e) {
      setWork({ key: target, error: problem(e) });
    }
  }
  return {
    result,
    report,
    canRepeat,
    repeat,
    running,
    transfer,
    error: fault || (work?.key === target ? work.error : undefined),
  };
}
