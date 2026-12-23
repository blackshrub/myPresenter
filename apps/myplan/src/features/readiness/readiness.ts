import { t } from "@/i18n";
import type {
  Attachment,
  FileReport,
  Item,
  Pending,
  PlanDoc,
  Presentation,
  Rehearsal,
  Snapshot,
} from "@/services/api/routes";
import { receiptTime } from "../attachments/receipt";
import { details, items, locked, missingMaterial, plannedDuration, titleOf } from "../rundowns/model";

export type Step = {
  label: string;
  name?: string;
  item?: Item;
  file?: Attachment;
  pane?: "materials" | "details";
  field?: string;
  action?: "add" | "schedule" | "check" | "review" | "wait";
  section?: string;
  blocked?: boolean;
  mediaAdvice?: string;
};
type Context = {
  template: boolean;
  connected: boolean;
  online: boolean;
  saving: boolean;
  pending?: Pending;
  offline?: boolean;
  live?: boolean;
  transfers?: string[];
  stopped?: string;
  comparison?: boolean;
  checking: boolean;
  checked?: FileReport;
  fault: string;
  rehearsal?: Rehearsal;
};

function fileIssue(kind: string) {
  if (kind === "CHECK_KIND_MEDIA_RANGE")
    return t("Ask the operator to adjust the clip length in myPresenter.");
  if (kind === "CHECK_KIND_MEDIA_DECODE") return t("Ask the operator to test this file in myPresenter.");
  return t("Ask the operator to reconnect this file in myPresenter.");
}

function contentStep(
  item: Item,
  references: Map<string, Item>,
  library: Map<string, Presentation>,
  template: boolean,
  missing: boolean,
): Step | undefined {
  const link = item.placement && references.get(item.placement.anchorItemId);
  const pid = item.presentation?.presentationId;
  if (
    item.placement &&
    (!link || (item.placement.slideIndex != null && !link.presentation?.presentationId))
  ) {
    return {
      label: t("Review the insertion instruction"),
      field: "reference-item",
      blocked: true,
    };
  }
  if (pid) {
    const deck = library.get(pid);
    if (!deck && (missing || !pid.startsWith("canva-p"))) {
      return { label: t("Replace the missing presentation"), blocked: true };
    }
    if (!deck || deck.syncing) return { label: t("Waiting for the slides to sync"), action: "wait" };
  }
  if (item.placeholder !== undefined) {
    if (!item.placeholder.trim()) return { label: t("Add a card title"), field: "card-title" };
    if (template) return;
    const label = missingMaterial(item);
    if (label) return { label };
  }
}

// Each card earns one check, even if more than one field needs work.
// Durations refine time estimates and do not determine whether a card can play.
export function readiness(doc: PlanDoc, data: Snapshot, context: Context) {
  const { template, connected, online, saving, pending, checking, checked, fault, rehearsal } = context;
  const cards = items(doc);
  const references = new Map(cards.map((card) => [card.id, card]));
  const library = new Map(data.presentations.map((p) => [p.id, p]));
  const missing = new Set(rehearsal?.issues.filter((i) => i.kind === "reference").map((i) => i.item));
  const plan: Step[] = [],
    media: Step[] = [],
    booth: Step[] = [],
    timing: Step[] = [];
  const livePlan = !template && !doc.archived;
  const cardFiles = new Map<string, typeof data.attachments>();
  for (const file of data.attachments ?? []) {
    const card = references.get(file.item);
    if (!card || file.document !== (locked(card) ? doc.templateId : doc.id)) continue;
    const list = cardFiles.get(card.id) ?? [];
    list.push(file);
    cardFiles.set(card.id, list);
  }
  const guests = (data.speakers ?? []).filter((g) => g.document === doc.id && references.has(g.item));
  let speakerReady = true,
    orderReady = true;
  let delivered = 0,
    attached = 0;
  if (!cards.length)
    plan.push({
      label: !doc.segments.length
        ? t("Add segment")
        : template
          ? t("Add a template card")
          : t("Add the first card"),
      action: doc.segments.length > 1 ? undefined : "add",
    });
  for (const item of cards) {
    const name = titleOf(item, data.presentations);
    const guest = guests.find((g) => g.item === item.id);
    const files = (cardFiles.get(item.id) ?? []).filter(
      (file) => !guest?.files.some((f) => f.version === file.version && f.reference && !f.placed),
    );
    const waiting = files.filter((f) => !f.arrived);
    attached += files.length;
    delivered += files.length - waiting.length;
    if (waiting.length) {
      const failed = waiting.some((f) => f.downloadFailed);
      booth.push({
        name,
        item,
        pane: "materials",
        blocked: failed,
        action: failed ? undefined : "wait",
        label: failed
          ? t("Ask the operator to retry the download in myPresenter.")
          : online
            ? t("Transferring files to the booth")
            : t("The files will transfer when the booth reconnects."),
      });
    }
    let step = contentStep(item, references, library, template, missing.has(item.id));
    if (guest) {
      const video = guest.files.find((f) => f.after != null && !f.placed && !f.reference);
      const selected = guest.target ? item.presentation?.presentationId === guest.target : !!guest.assigned;
      const complete = !!(guest.target || guest.assigned) && !guest.upload;
      speakerReady &&= complete;
      orderReady &&= selected && !video && !guest.orderPending;
      if (!step?.blocked) {
        if (guest.upload)
          step = {
            label: guest.upload.failed
              ? t("Ask the speaker to resend the file")
              : t("Waiting for the complete submission"),
            action: "wait",
            blocked: guest.upload.failed,
          };
        else if (!complete) step = { label: t("Waiting for the speaker’s slides"), action: "wait" };
        // Both slide placement and the speaker's reference-only choice live in Details.
        else if (guest.target && !selected && item.presentation)
          step = {
            label: t("Review the latest slides and video positions"),
            field: "speaker-revision",
            blocked: true,
          };
        else if (selected && video)
          step = {
            label: video.after
              ? t("Place {{name}} after slide {{page}} or keep it for reference", {
                  name: video.name,
                  page: video.after,
                })
              : t("Choose a slide for {{name}}", { name: video.name }),
            field: "speaker-video",
          };
        else if (guest.orderPending) step = { label: t("Review the slide order"), field: "speaker-video" };
      }
    }
    const choice = data.placements?.find(
      (p) =>
        p.document === doc.id && p.item === item.id && p.kind === (template ? "editTemplate" : "editRundown"),
    );
    if (choice) {
      plan.push({
        name,
        item,
        pane: "materials",
        label: choice.issue ? t("Review the file selection") : t("Selected for this card"),
        blocked: !!choice.issue,
        action: choice.issue ? undefined : "wait",
      });
    } else if (step) {
      const selectable = files.filter(
        (file) =>
          file.mime.startsWith("image/") ||
          (item.libraryCategory === "PPT" ? /\.(pdf|pptx)$/i.test(file.name) : file.mime === "video/mp4"),
      );
      if (
        !step.blocked &&
        !guest?.upload &&
        selectable.length &&
        item.placeholder?.trim() &&
        ["Media", "PPT"].includes(item.libraryCategory ?? "")
      ) {
        const wait = !data.placements && selectable.every((file) => !file.arrived);
        plan.push({
          name,
          item,
          pane: "materials",
          label: wait ? t("Waiting for the booth to receive the files") : t("Select a file for this card"),
          action: wait ? "wait" : undefined,
        });
      } else plan.push({ ...step, name, item });
    }
    if (plannedDuration(item) == null) timing.push({ item, label: name, field: "duration" });
  }
  const readyCards = Math.max(0, cards.length - plan.length);
  const over = details(doc).over;
  if (!template && cards.length) {
    if (!doc.date || doc.startMinute == null) {
      plan.push({
        label: doc.date
          ? t("Set the start time")
          : doc.startMinute == null
            ? t("Set the service date and time")
            : t("Set the service date"),
        action: "schedule",
      });
    } else if (over)
      plan.push({
        label: t("Review the end time · {{minutes}} min over target", { minutes: over }),
        action: "schedule",
      });
  }
  // The same missing reference is already actionable on its card.
  for (const issue of rehearsal?.issues ?? []) {
    if (issue.kind === "reference") continue;
    const item = references.get(issue.item);
    const name = item && titleOf(item, data.presentations);
    if (issue.kind === "interrupted") {
      media.push({
        name: issue.file || name,
        label: t("The check was interrupted. Your file is still here."),
        action: "check",
      });
    } else if (issue.kind === "file" || issue.kind === "embedded") {
      // Only offer a replacement for the exact upload that failed, never a name match.
      const file = cardFiles.get(issue.item)?.find((f) => f.version === issue.version);
      const mediaAdvice = issue.kind === "embedded" ? t(issue.message) : undefined;
      const label = mediaAdvice
        ? (file ? `${file.name} · ` : "") + mediaAdvice
        : file
          ? `${/\.mp4$/i.test(file.name) ? t("Test the video") : t("Open the file")} · ${file.name}`
          : issue.version?.startsWith("canva-p")
            ? t("Open the Canva presentation and check the public link.")
            : t("Open this card and check the latest file.");
      media.push({
        item,
        name,
        file,
        label,
        mediaAdvice,
        pane: file || !issue.version?.startsWith("canva-p") ? "materials" : "details",
        blocked: true,
      });
    } else {
      media.push({
        item,
        name,
        label: issue.file ? `${issue.file} · ${t(issue.message)}` : t(issue.message),
        pane: "materials",
      });
    }
  }
  // One task for a checked submission, independent of its page count or file format.
  const checkable = rehearsal ? rehearsal.total - (rehearsal.boothOnly ?? 0) : 0;
  const serverTotal = Number(checkable > 0);
  const serverDone = Number(
    checkable > 0 &&
      rehearsal?.checked === checkable &&
      !media.some((s) => s.blocked || s.action === "check"),
  );
  const waiting = rehearsal?.waiting ?? 0;
  const verify = livePlan && !!cards.length;
  const stale = verify && !!data.rehearsals && !rehearsal;
  const saved = connected && !context.transfers?.length && !pending && !saving && !stale;
  const canCheck =
    verify && !context.live && saved && !!data.features?.includes("rundownFiles") && attached === delivered;
  const verified = canCheck && !!checked && !checking && !fault && !checked.issues.length;
  if (canCheck && checked && !checking) {
    for (const issue of checked.issues) {
      const item = issue.item ? references.get(issue.item) : undefined;
      const group = doc.segments.find((s) => s.id === issue.section);
      booth.push({
        item,
        section: group?.id,
        name: item ? titleOf(item, data.presentations) : group?.name || t("Rundown"),
        label: (issue.file ? `${issue.file} · ` : "") + fileIssue(issue.kind),
        pane: "materials",
        blocked: true,
      });
    }
  }
  const sync: Step | undefined =
    pending?.issue || context.comparison
      ? { label: t("Review the changes from the booth"), action: "review", blocked: true }
      : context.stopped
        ? { name: context.stopped, label: t("Open Files to continue the transfer"), blocked: true }
        : context.transfers?.length
          ? { label: t("Keep myPlan open until the transfer finishes."), action: "wait" }
          : saving
            ? { label: t("Waiting for myPlan to save your work…"), action: "wait" }
            : pending
              ? { label: online ? t("Waiting for confirmation") : t("Waiting for the booth"), action: "wait" }
              : verify && context.live
                ? { label: t("File checks pause during Live."), action: "wait" }
                : verify && context.offline
                  ? { label: t("Device offline · Last saved copy"), action: "wait" }
                  : verify && !connected
                    ? {
                        label: online
                          ? t("Connecting to the booth…")
                          : t("Waiting for the booth to reconnect. You can keep editing."),
                        action: "wait",
                      }
                    : stale
                      ? { label: t("Updating checks for the latest revision…"), action: "wait" }
                      : verify && !data.features?.includes("rundownFiles")
                        ? {
                            label: t("Ask the operator to update myPresenter to finish the check."),
                            action: "wait",
                          }
                        : undefined;

  if (template && cards.length && sync) plan.push(sync);
  const planTotal = cards.length ? cards.length + Number(!template || !!sync) : 1;
  // File delivery and the booth's revision-specific file check are separate results.
  const boothTotal = Number(attached > 0) + Number(verify);
  const boothDone = Number(!!attached && attached === delivered) + Number(verified);
  const total = planTotal + serverTotal + boothTotal;
  const done = planTotal - plan.length + serverDone + boothDone;
  // A hard failure takes priority on a card.
  const findings = [...plan, ...media, ...booth];
  const byCard = new Map<string, Step>();
  // Optional media advice belongs in Readiness. It must not replace the
  // selected source with a request to select a file again.
  for (const step of [...plan, ...media.filter((s) => s.blocked), ...booth]) {
    if (!step.item) continue;
    const previous = byCard.get(step.item.id);
    if (!previous || (step.blocked && !previous.blocked)) byCard.set(step.item.id, step);
  }
  const problem = findings.find((step) => step.blocked);
  const complete =
    done === total &&
    !sync &&
    !problem &&
    !waiting &&
    !plan.length &&
    !booth.length &&
    !media.some((s) => s.action === "check") &&
    !context.transfers?.length;
  const awaitingBooth = !!pending || (verify && (!connected || attached > delivered));
  const status: "blocked" | "complete" | "progress" | "waiting" = complete
    ? "complete"
    : sync?.blocked || problem
      ? "blocked"
      : awaitingBooth
        ? "waiting"
        : "progress";
  // Rounding a large plan with one outstanding check up to 100% would be misleading.
  const percent = complete ? 100 : Math.min(99, Math.floor((100 * done) / total));
  const heading = complete
    ? t("Checks complete")
    : status === "blocked"
      ? t("Needs attention")
      : context.offline
        ? t("Device offline")
        : status === "waiting"
          ? t("Waiting for the booth")
          : !cards.length
            ? t("Getting started")
            : t("In progress");
  const summary = !cards.length
    ? t("Start with one card.")
    : complete
      ? t(readyCards === 1 ? "One card ready" : "{{count}} cards ready", { count: readyCards }) +
        (delivered
          ? ` · ${t(delivered === 1 ? "One file received" : "{{count}} files received", { count: delivered })}`
          : "")
      : t(total === 1 ? "{{done}} of {{total}} check complete" : "{{done}} of {{total}} checks complete", {
          done,
          total,
        });
  const roles = !guests.length
    ? []
    : [
        [t("Speaker"), speakerReady ? t("Material received") : t("Waiting for material")],
        [
          t("Organiser"),
          !plan.some((s) => s.action !== "wait") && !problem && !saving && !pending
            ? t("Preparation complete")
            : t("Review rundown"),
        ],
        [
          t("Booth"),
          !connected ? t("Waiting for connection") : verified ? t("Files confirmed") : t("Checking files"),
        ],
        [t("Playback order"), orderReady ? t("Slides and videos placed") : t("Placement pending")],
      ];
  return {
    status,
    byCard,
    roles,
    heading,
    percent,
    summary,
    plan,
    media,
    booth,
    timing,
    sync,
    canCheck,
    verified,
    readyCards,
    cards: cards.length,
    planTotal,
    planDone: planTotal - plan.length,
    filesDone: serverDone + boothDone,
    filesTotal: serverTotal + boothTotal,
    attached,
    delivered,
    checkedAt: checked && receiptTime(checked.checkedAt),
  };
}
export type Readiness = ReturnType<typeof readiness>;
