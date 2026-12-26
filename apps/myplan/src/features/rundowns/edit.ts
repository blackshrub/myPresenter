import { createContext, useCallback, useContext, useRef, useState } from "react";
import type { View } from "react-native";
import { useLayout } from "@/components/layout";
import { useSheetExit } from "@/components/sheet";
import { type Source, useFileDrop } from "@/platform/files";
import { getPref, setPref } from "@/platform/preferences";
import { ApiError, call } from "@/services/api/client";
import type { Attachment, Item, PlanDoc, Presentation, Segment } from "@/services/api/routes";
import { documentKey } from "@/services/sync/drafts";
import { useDrafts } from "@/services/sync/workspace";
import type { Destination } from "../attachments/transfers";
import { useBooth } from "../booths/workspace";
import { guess } from "../library/lyric-lines";
import { categoryOf, items, kind, locked, type Tab, titleOf, withItem } from "./model";

export function insertCards(doc: PlanDoc, cards: Item[], to: string, anchor?: string, after = true): PlanDoc {
  if (!doc.segments.some((s) => s.id === to) || cards.some((i) => i.id === anchor || locked(i))) return doc;
  const ids = new Set(cards.map((c) => c.id));
  return {
    ...doc,
    segments: doc.segments.map((segment) => {
      const list = (segment.items ?? []).filter((i) => !ids.has(i.id));
      if (segment.id === to) {
        const index = list.findIndex((i) => i.id === anchor);
        const at =
          index < 0
            ? after
              ? list.length
              : 0
            : locked(list[index])
              ? after
                ? list.findLastIndex(locked) + 1
                : list.findIndex(locked)
              : index + Number(after);
        list.splice(at, 0, ...cards);
      }
      return { ...segment, items: list };
    }),
  };
}
export function assign(
  item: Item,
  library: Presentation[],
  source?: Presentation,
  groupOrder?: string[],
  sungLanguage?: Item["sungLanguage"],
): Item {
  const next = { ...item, libraryCategory: categoryOf(item, library)?.id };
  if (sungLanguage && next.libraryCategory === "Song") next.sungLanguage = sungLanguage;
  const name = (item.placeholder ?? item.planningTitle ?? "").trim();
  if (source) {
    delete next.placeholder;
    next.presentation = { name: source.name, presentationId: source.id, groupOrder };
    next.planningTitle = name === source.name ? "" : name;
  } else {
    next.placeholder = titleOf(item, library).slice(0, 160);
    delete next.presentation;
    next.planningTitle = "";
  }
  return next;
}
export type FileReview = { item: string; source: Source; replace?: Attachment };
export type Panel =
  | FileReview
  | ""
  | "more"
  | "card-actions"
  | "details"
  | "readiness"
  | "compare"
  | "add"
  | "section"
  | "move"
  | "remove"
  | "assign"
  | "lyrics"
  | "order"
  | "sequence"
  | "preview"
  | "report"
  | "service-preview"
  | "print"
  | "speaker"
  | "copy"
  | "delete"
  | "template-copy"
  | "placement"
  | "passage"
  | "search"
  | "category";
type Pane = "details" | "materials";
export function useEdit(tab: Tab, snapshot: PlanDoc, back: () => void, initialPanel: Panel = "") {
  // DraftQueue publishes version changes but mutates the active job in place.
  // Read its current values on every notification, including an offline write.
  "use no memo";
  const { data, booth, reachable, reload } = useBooth();
  const queue = useDrafts();
  const { split } = useLayout();
  const id = documentKey(tab, snapshot.id);
  const current = queue.jobs.get(id);
  const job = current && { ...current };
  const receipt = queue.receipts.get(id);
  const shown = data.pending.find((p) => p.id === snapshot.id && p.kind === kind(tab));
  // A queued save has no new revision. Keep the selected library link while
  // React catches up with the acknowledged draft already in the query cache.
  const handoff =
    receipt?.pendingToken && receipt.epoch === data.epoch && shown?.pendingToken !== receipt.pendingToken
      ? queue.snapshot?.pending.find(
          (p) => p.id === snapshot.id && p.kind === kind(tab) && p.pendingToken === receipt.pendingToken,
        )
      : undefined;
  const pending = handoff ?? shown;
  // The queue emits synchronously. React Query can still be rendering the
  // preceding revision. Keep the accepted value visible during that handoff.
  const catchingUp =
    !!receipt &&
    !pending &&
    !receipt.pendingToken &&
    receipt.epoch === data.epoch &&
    snapshot.revision === receipt.before.revision &&
    BigInt(receipt.after.revision) > BigInt(snapshot.revision);
  const confirmed = handoff?.draft ?? (catchingUp ? receipt.after : snapshot);
  const doc = job?.record.draft ?? confirmed;
  const live = tab === "rundowns" && data.liveRundown === doc.id;
  const waiting =
    !!pending &&
    (!!pending.issue || data.confirmed || (!!job && pending.pendingToken !== job.record.pendingToken));
  const queuedCreation = !!pending?.pendingToken && !doc.templateId && data.features.includes("editNewDraft");
  const editable =
    !!data.epoch &&
    !doc.archived &&
    !live &&
    !job?.comparison &&
    !waiting &&
    (doc.revision !== "0" || queuedCreation);
  const pref = `${data.draftKey}:${id}:`;
  const [selected, setSelected] = useState<string | undefined>(
    () => job?.record.selected ?? getPref(`${pref}card`),
  );
  const [pane, setPane] = useState<Pane>(
    () => job?.record.pane ?? (getPref(`${pref}pane`) === "materials" ? "materials" : "details"),
  );
  const selectedRow = useRef<React.ComponentRef<typeof View>>(null);
  const [inspecting, inspect] = useState(() => getPref(`${pref}open`) === "1");
  const [materialFiles, setMaterialFiles] = useState<Attachment[]>([]);
  function arrange(files: Attachment[] = []) {
    if (!editable || !reachable || !active || locked(active)) return;
    if ((!data.confirmed || pending) && !cachedMedia) return;
    setMaterialFiles(files);
    show("sequence");
  }
  const [panel, setPanel] = useState<Panel>(initialPanel);
  const [panelExit, leavePanel] = useSheetExit();
  const destination = useRef<Panel>(initialPanel);
  const show = useCallback(
    (next: Panel) => {
      destination.current = next;
      const menu = (p: Panel) => p === "more" || p === "search" || p === "print";
      if (!panel || panel === next || (menu(panel) && menu(next))) setPanel(next);
      else leavePanel(() => setPanel(destination.current));
    },
    [panel, leavePanel],
  );
  const [segmentId, setSegmentId] = useState<string>();
  const [anchor, setAnchor] = useState<string>();
  const cards = items(doc);
  const active = cards.find((i) => i.id === selected);
  const section = doc.segments.find((s) => s.items?.some((i) => i.id === selected));
  const target = doc.segments.find((s) => s.id === segmentId);
  const title = active ? titleOf(active, data.presentations) : "";
  function select(id?: string, open = true) {
    setSelected(id);
    setPref(`${pref}card`, id);
    inspect(open);
    setPref(`${pref}open`, open ? "1" : "0");
  }
  function switchPane(value: Pane) {
    setPane(value);
    setPref(`${pref}pane`, value);
  }
  function choose(id: string, next: Pane = "details", source?: React.ComponentRef<typeof View>) {
    selectedRow.current = source ?? null;
    switchPane(next);
    select(id);
    show("");
  }
  // The inspector can mount after a drop on a different row. Consume its
  // files once, even when React replays the mounting effect.
  const [drop, setDrop] = useState<{ item: string; useFor?: Destination["useFor"]; take: () => Source[] }>();
  function receive(id: string, files: Source[], useFor?: Destination["useFor"]) {
    choose(id, "materials");
    setDrop({ item: id, useFor, take: () => files.splice(0) });
  }
  useFileDrop((id, files) => {
    const item = cards.find((card) => card.id === id);
    if (!item || !editable || locked(item) || panel) return;
    receive(id, files);
  });
  function close() {
    selectedRow.current = null;
    select(split ? undefined : selected, false);
    show("");
  }
  function edit(next: PlanDoc, nextId = selected) {
    if (!editable || next === doc) return;
    queue.edit({
      tab,
      epoch: data.epoch ?? "",
      base: confirmed,
      draft: next,
      pendingToken: pending?.pendingToken,
      selected: nextId,
      pane,
    });
  }
  function patchItem(item: Item, change: Partial<Item>) {
    if (locked(item)) return;
    const latest = queue.jobs.get(id)?.record.draft ?? doc;
    edit(
      withItem(latest, item.id, (current) => {
        const next = { ...current, ...change };
        if (
          (data.planProtocol ?? 0) >= 42 &&
          data.planCategories &&
          !next.sungLanguage &&
          categoryOf(next, data.presentations)?.id === "Song"
        ) {
          next.libraryCategory = "Song";
          next.sungLanguage = guess(next.presentation?.name || next.placeholder || "", data.planProtocol);
        }
        return next;
      }),
    );
  }
  function patch(change: Partial<Item>) {
    if (active) patchItem(active, change);
  }
  function move(card: Item, to: Segment, anchor?: string, after = true) {
    if (!editable || locked(card) || anchor === card.id) return;
    const next = insertCards(doc, [card], to.id, anchor, after);
    edit(next, card.id);
    select(card.id, split);
    show("");
  }
  function add(to = section ?? doc.segments.at(-1), after?: string) {
    setSegmentId(to?.id);
    setAnchor(after);
    show(to ? "add" : "section");
  }
  function resume(form: "details" | "add" | "section", target?: string, after?: string) {
    setSegmentId(target);
    setAnchor(after);
    show(form);
  }
  function segment(value?: Segment) {
    setSegmentId(value?.id);
    show("section");
  }
  function removeCard() {
    if (!active || !editable || locked(active)) return;
    const at = cards.indexOf(active);
    const next = cards[at + 1] ?? cards[at - 1];
    edit(
      {
        ...doc,
        segments: doc.segments.map((s) => ({ ...s, items: s.items?.filter((i) => i.id !== active.id) })),
      },
      next?.id,
    );
    select(next?.id, false);
    switchPane("details");
    show("");
  }
  const fileChoice = data.placements?.find(
    (p) => p.kind === kind(tab) && p.document === doc.id && p.item === active?.id,
  );
  const cachedMedia = !!(
    active?.libraryCategory === "Media" &&
    active.placeholder !== undefined &&
    data.mediaCatalog &&
    (!data.confirmed || pending || fileChoice)
  );
  const flush = () => queue.flush(id);
  async function chooseMaterial(selection?: Attachment[] | string) {
    if (!active || !editable || !reachable || !(await flush())) throw new ApiError(409);
    const state = queue.snapshot;
    const waiting = state?.pending.find((p) => p.id === doc.id && p.kind === kind(tab));
    const latest = waiting?.draft ?? state?.[tab].find((d) => d.id === doc.id);
    if (
      !state?.epoch ||
      !latest ||
      state.epoch !== data.epoch ||
      waiting?.issue ||
      state.liveRundown === doc.id
    )
      throw new ApiError(409);
    await call("materials", {
      path: { id: booth.id },
      account: queue.account,
      body: {
        action: selection ? "queue" : "cancel",
        doc: doc.id,
        item: active.id,
        epoch: state.epoch,
        revision: latest.revision ?? "0",
        kind: kind(tab),
        token: fileChoice?.token,
        pendingToken: waiting?.pendingToken,
        ...(typeof selection === "string"
          ? { key: selection }
          : { files: selection?.map(({ id, version }) => ({ id, version })) }),
      },
    });
    await reload();
  }
  const saved = reachable && data.confirmed && !pending && !job;
  return {
    data,
    booth,
    queue,
    job,
    doc,
    confirmed,
    tab,
    id,
    pending,
    live,
    waiting,
    editable,
    reachable,
    reload,
    back,
    selected,
    active,
    section,
    target,
    anchor,
    title,
    cards,
    split,
    pref,
    pane,
    switchPane,
    inspecting,
    selectedRow,
    drop,
    receive,
    panel,
    panelExit,
    leavePanel,
    show,
    choose,
    close,
    select,
    edit,
    patch,
    patchItem,
    materialFiles,
    fileChoice,
    chooseMaterial,
    cachedMedia,
    arrange,
    move,
    add,
    segment,
    resume,
    removeCard,
    flush,
    saved,
  };
}
export const EditContext = createContext<ReturnType<typeof useEdit> | null>(null);
export function usePlan() {
  const state = useContext(EditContext);
  if (!state) throw Error("No active rundown");
  return state;
}
