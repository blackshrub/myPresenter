import { useEffect, useEffectEvent, useRef, useState } from "react";
import { queries } from "@/features/auth/session";
import { usePlan } from "@/features/rundowns/edit";
import { items, kind } from "@/features/rundowns/model";
import { useT } from "@/i18n";
import { problem } from "@/i18n/problem";
import { focusAction } from "@/platform/focus";
import { ApiError, call } from "@/services/api/client";
import type { MaterialAsset, MaterialRequest, MaterialResult, Snapshot } from "@/services/api/routes";
import { snapshotKey } from "@/services/sync/connection";

type Action = MaterialRequest["action"];
type Request = Pick<MaterialRequest, "action" | "files" | "from" | "to" | "key" | "advance" | "choices">;
type View = Omit<MaterialResult, "document" | "restore"> & { revision: string; epoch: string };
export function useMaterials() {
  const {
    active,
    data,
    booth,
    doc,
    queue,
    tab,
    pending,
    job,
    editable,
    materialFiles,
    cachedMedia,
    chooseMaterial,
    switchPane,
    show,
    reachable,
    flush,
    reload,
    select,
  } = usePlan();
  const t = useT();
  const [initial] = useState(() => ({ id: active?.id, revision: doc.revision, epoch: data.epoch }));
  const guest = data.speakers.find((s) => s.document === doc.id && s.item === initial.id);
  const [revision] = useState(() =>
    guest?.target &&
    active?.presentation?.presentationId &&
    guest.target !== active.presentation.presentationId
      ? { previous: active.presentation.presentationId, target: guest.target }
      : undefined,
  );
  const [view, set] = useState<View>();
  const [at, choose] = useState(0);
  const [chosen, place] = useState<MaterialAsset>();
  const [choices, resolve] = useState<Record<string, number>>({});
  const [busy, work] = useState<Action>();
  const [error, report] = useState("");
  const [status, notify] = useState("");
  const request = useRef<AbortController | undefined>(undefined);
  const tiles = view?.tiles ?? [];
  const current = Math.min(at, Math.max(0, tiles.length - 1));
  const unresolved = view?.resolve?.[0];
  const blocked =
    !editable ||
    !reachable ||
    (!cachedMedia && (!data.confirmed || !!pending)) ||
    (view &&
      (data.epoch !== view.epoch ||
        view.revision !== doc.revision ||
        (!!job && !cachedMedia) ||
        (!!view.deck &&
          !!view.deckRevision &&
          !unresolved &&
          data.presentations.some(
            (p) => p.id === view.deck && p.revision && String(p.revision) !== view.deckRevision,
          ))));
  const disabled = !!blocked || !!busy;
  const target = initial.id;
  async function perform(input: Request, next = current, focus = false) {
    if (!target || request.current || blocked) return;
    const controller = new AbortController();
    request.current = controller;
    const signal = controller.signal;
    const { action } = input;
    work(action);
    report("");
    notify("");
    try {
      if (cachedMedia && action === "view") {
        set({
          root: target,
          epoch: data.epoch ?? "",
          revision: doc.revision ?? "0",
          assets: data.mediaCatalog,
        });
        return;
      }
      if (cachedMedia && action === "assign" && input.key) {
        await chooseMaterial(input.key);
        if (!signal.aborted) {
          switchPane("materials");
          show("");
        }
        return;
      }
      if (job && !(await flush())) throw new ApiError(409);
      const state = queue.snapshot;
      const latest = state?.[tab].find((d) => d.id === doc.id);
      if (
        !state?.epoch ||
        !latest ||
        !state.confirmed ||
        state.epoch !== initial.epoch ||
        state.liveRundown === doc.id ||
        state.pending.some((p) => p.id === doc.id) ||
        (!job && latest.revision !== (view?.revision ?? initial.revision))
      )
        throw new ApiError(409);
      const base = {
        epoch: state.epoch,
        kind: kind(tab),
        doc: doc.id,
        item: view?.root ?? target,
        revision: latest.revision,
      };
      const run = (payload: MaterialRequest) =>
        call("materials", {
          path: { id: booth.id },
          account: queue.account,
          signal,
          body: payload,
          timeout: ["revision", "attach", "insert"].includes(payload.action) ? 335000 : 60000,
        });
      const response = await run({
        ...base,
        deck: view?.deck,
        deckRevision: view?.deckRevision ?? undefined,
        ...input,
        ...(action === "revision" ? revision : {}),
      });
      if (signal.aborted) return;
      const { document: accepted, restore: _, ...change } = response;
      if (change.resolve?.length) {
        set({ ...change, revision: base.revision, epoch: base.epoch });
        resolve(input.choices ?? {});
        focusAction(change.resolve[0]?.candidates?.length ? "matching-tile" : "material-tile", true);
        notify(t("Choose where the video belongs. The current slides remain in place."));
        return;
      }
      const stamp = { epoch: base.epoch, revision: accepted?.revision ?? base.revision };
      if (accepted) {
        const queryKey = snapshotKey(queue.account, booth.id);
        await queries.cancelQueries({ queryKey });
        if (signal.aborted) return;
        queries.setQueryData<Snapshot>(queryKey, (s) =>
          s && s.epoch === stamp.epoch
            ? {
                ...s,
                [tab]: s[tab].map((d) =>
                  d.id === accepted.id && d.revision === base.revision ? accepted : d,
                ),
              }
            : s,
        );
        if (!items(accepted).some((i) => i.id === active?.id)) select(change.root);
        // Stay on the originating tab so the chosen file and its receipt remain visible.
        place(undefined);
        notify(t("Saved in myPresenter"));
        void reload();
      }
      if (change.assets) {
        const catalog = new Map(state.mediaCatalog?.map((asset) => [asset.key, asset.original]));
        change.assets = change.assets.map((asset) => ({ ...asset, original: catalog.get(asset.key) }));
      }
      let updated = { ...view, ...change, ...stamp };
      if (accepted && ["attach", "assign", "insert", "revision", "remove"].includes(action)) {
        const root = items(accepted).find((i) => i.id === change.root);
        updated = { ...change, ...stamp };
        set(updated);
        if (root?.presentation || (root?.placeholder !== undefined && root.libraryCategory === "Media")) {
          const {
            document: _,
            restore: __,
            ...loaded
          } = await run({ ...base, action: "view", item: change.root, revision: stamp.revision });
          if (signal.aborted) return;
          updated = { ...loaded, ...stamp };
        }
      }
      set(updated);
      choose(next);
      if (focus) focusAction("selected-material", true);
    } catch (e) {
      if (!signal.aborted) {
        report(problem(e));
        if (action !== "view") void reload();
      }
    } finally {
      if (request.current === controller) {
        request.current = undefined;
        work(undefined);
      }
    }
  }
  const open = useEffectEvent(() => {
    if (revision) void perform({ action: "revision" });
    else if (materialFiles.length)
      void perform({ action: "attach", files: materialFiles.map(({ id, version }) => ({ id, version })) });
    else void perform({ action: "view" });
  });
  useEffect(() => {
    open();
    return () => {
      request.current?.abort();
      request.current = undefined;
    };
  }, []);
  function move(from: number, to: number) {
    if (from !== to && to >= 0 && to < tiles.length) void perform({ action: "move", from, to }, to, true);
  }
  function insert(asset: MaterialAsset, to: number) {
    void perform({ action: "insert", key: asset.key, advance: true, to }, to, true);
  }
  return {
    view,
    tiles,
    current,
    choose,
    chosen,
    place,
    choices,
    guest,
    unresolved,
    perform,
    disabled,
    busy,
    blocked,
    error,
    status,
    move,
    insert,
  };
}
