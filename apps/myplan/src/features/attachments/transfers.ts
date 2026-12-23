import { sha256 } from "@noble/hashes/sha2.js";
import { bytesToHex } from "@noble/hashes/utils.js";
import { notifyManager } from "@tanstack/react-query";
import { queries, revalidate, verify } from "@/features/auth/session";
import { items, kind, locked, type Tab } from "@/features/rundowns/model";
import { t } from "@/i18n";
import { problem } from "@/i18n/problem";
import { bytes, keep, pick, release, restoreFile, type Source } from "@/platform/files";
import { entries, put, read, remove } from "@/platform/offline";
import { own } from "@/platform/recovery";
import {
  ApiError,
  boundAccount,
  call,
  isUnauthorized,
  retryDeadline,
  temporary,
} from "@/services/api/client";
import type { Attachment, Progress, Snapshot, Transfer, Upload } from "@/services/api/routes";
import { refresh, snapshotKey } from "@/services/sync/connection";
import { lifetime, uid } from "@/services/sync/keys";

export const MiB = 1048576;
export function size(bytes: number) {
  return bytes < 1024
    ? `${bytes} B`
    : bytes < MiB
      ? `${Math.ceil(bytes / 1024)} KB`
      : `${(bytes / MiB).toFixed(1)} MB`;
}
export type Destination = {
  tab: Tab;
  doc: string;
  item: string;
  useFor?: { category: "PPT" | "Media"; epoch: string };
};
export type Step =
  | "preparing"
  | "ready"
  | "sending"
  | "checking"
  | "waiting"
  | "paused"
  | "cancel"
  | "missing"
  | "error";
export interface UploadJob extends Destination, Upload {
  at: number;
  offset: number;
  step: Step;
  retryAt?: number;
  expires?: number;
  check?: Progress;
  error?: string;
  local?: boolean;
}
function aborted(signal: AbortSignal) {
  if (signal.aborted) throw new TypeError("Cancelled");
}

async function digest(file: Source, signal?: AbortSignal) {
  const hash = sha256.create();
  for (let i = 0; i < file.bytes; ) {
    if (signal) aborted(signal);
    const part = await bytes(file, i, Math.min(file.bytes - i, MiB));
    if (!part.byteLength) throw new ApiError(422);
    hash.update(part);
    i += part.byteLength;
    if (i < file.bytes) await new Promise<void>((r) => setTimeout(r, 0));
  }
  return bytesToHex(hash.digest());
}
export function checkFormat(name: string, category: string | undefined, features: string[]) {
  if (category === "Media" && /\.(pptx|pdf)$/i.test(name))
    throw new ApiError(422, t("Use a Presentation card for PDF or PPTX files."));
  if (/\.pptx$/i.test(name) && !features.includes("pptx"))
    throw new ApiError(422, t("This booth needs a PDF copy of the slides."));
}
export async function pickFiles(
  category: string | undefined,
  features: string[],
  multiple: boolean,
  creating = false,
) {
  const types = ["jpg", "jpeg", "png", "webp"];
  if (category !== "Media") {
    types.push("pdf");
    if (features.includes("pptx")) types.push("pptx");
  }
  const slides = creating && category === "PPT";
  if (!slides) types.push("mp4");
  const files = await pick(multiple, types);
  for (const file of files) {
    validFile(file);
    checkFormat(file.name, category, features);
    if (slides && /\.mp4$/i.test(file.name))
      throw new ApiError(
        422,
        t("For a video, choose Announcements and media. You can also add videos in Files later."),
      );
  }
  if (slides && files.length > 1 && files.some((file) => /\.(pptx|pdf)$/i.test(file.name)))
    throw new ApiError(422, t("Choose one presentation or a set of images."));
  if (slides && files.length > 24) throw new ApiError(422, t("Choose up to 24 images."));
  return files;
}
export function validFile(file: Source) {
  const ext = file.name.split(".").pop()?.toLowerCase() ?? "";
  const max =
    ext === "mp4"
      ? 512
      : ["pdf", "pptx"].includes(ext)
        ? 64
        : ["png", "jpg", "jpeg", "webp"].includes(ext)
          ? 24
          : 0;
  if (!max) throw new ApiError(415);
  if (file.bytes < 1) throw new ApiError(415, t("This file is empty. Choose another copy."));
  if (file.bytes > max * MiB) throw new ApiError(413, t("Choose a file up to {{max}} MB.", { max }));
}
export function confirmed(job: UploadJob, result: Transfer) {
  const file = result.attachment;
  if (
    result.upload !== job.upload ||
    result.sha256 !== job.sha256 ||
    result.bytes !== job.bytes ||
    result.offset < 0 ||
    result.offset > job.bytes ||
    (file && (file.document !== job.doc || file.item !== job.item || (job.asset && file.id !== job.asset))) ||
    result.chunkBytes < 1
  )
    throw new ApiError(409, t("Check this upload before continuing."));
  job.offset = result.offset;
  job.expires = result.expires;
  job.check = result.checking;
}
type FileState = { job: UploadJob; source?: Source; unlock?: () => void; pending: Promise<void> };
const retained = new Set<Step>(["paused", "missing", "error", "cancel"]);
export type ImportFile = {
  name: string;
  source: import("@/services/api/routes").CanvaSource | import("@/services/api/routes").DriveSource;
};
export type ImportJob = Destination &
  ImportFile & { replace?: Attachment; controller: AbortController; error?: string };

export class Transfers {
  // A Drive link can include a resource key. It is kept only for the open
  // session. The gateway fetches and checks this file without a device upload.
  imports = new Set<ImportJob>();
  selecting = new Set<string>();
  unselected = new Set<string>();

  // The first file on an empty card is the one to show, whether it comes from
  // this device, Drive or the Share menu. Images on a presentation card wait:
  // the PIC may be collecting a whole set.
  private firstUse({ doc, item, tab }: Destination, name: string): Destination["useFor"] {
    const state = this.state;
    const here = (row: { doc: string; item: string }) => row.doc === doc && row.item === item;
    const plan =
      state?.pending.find((p) => p.id === doc && p.kind === kind(tab))?.draft ??
      state?.[tab].find((d) => d.id === doc);
    const card = plan && items(plan).find((c) => c.id === item);
    const category = card?.libraryCategory;
    if (
      !state?.epoch ||
      card?.placeholder === undefined ||
      (category !== "Media" && !(category === "PPT" && /\.(pdf|pptx)$/i.test(name))) ||
      state.attachments.some((f) => f.document === doc && f.item === item) ||
      this.jobs.some(here) ||
      [...this.imports].some(here)
    )
      return;
    return { category, epoch: state.epoch };
  }
  // A file for an empty or a new card carries this intent. A receipt remains
  // valid even when a concurrent edit prevents the selection.
  private async afterReceipt(target: Destination, file: Attachment, signal: AbortSignal) {
    const { doc, item, tab, useFor } = target;
    if (signal.aborted || this.stopped) return;
    if (!useFor) return refresh(this.account, this.booth);
    this.selecting.add(file.version);
    this.emit();
    try {
      await refresh(this.account, this.booth);
      const state = this.state;
      if (
        !state ||
        state.epoch !== useFor.epoch ||
        signal.aborted ||
        this.stopped ||
        state.liveRundown === doc ||
        !state.features.includes("planMaterials") ||
        !state.placements ||
        state.placements.some((p) => p.document === doc && p.item === item) ||
        state.speakers.some((p) => p.document === doc && p.item === item)
      )
        return;
      const pending = state.pending.find((p) => p.id === doc && p.kind === kind(tab));
      const current = pending?.draft ?? state[tab].find((d) => d.id === doc);
      if (!current || current.archived || pending?.issue) return;
      const card = items(current).find((c) => c.id === item);
      if (
        !card ||
        locked(card) ||
        card.libraryCategory !== useFor.category ||
        card.placeholder === undefined ||
        card.presentation ||
        card.sequenceId ||
        card.placement
      )
        return;
      const files = state.attachments.filter((f) => f.document === doc && f.item === item);
      if (files.length !== 1 || files[0].id !== file.id || files[0].version !== file.version) return;
      await call("materials", {
        path: { id: this.booth },
        account: this.account,
        signal,
        body: {
          action: "queue",
          doc,
          item,
          epoch: useFor.epoch,
          revision: current.revision ?? "0",
          kind: kind(tab),
          pendingToken: pending?.pendingToken,
          files: [{ id: file.id, version: file.version }],
        },
      });
    } catch (e) {
      if (isUnauthorized(e)) void revalidate();
      if (!signal.aborted) this.unselected.add(file.version);
    } finally {
      if (!signal.aborted && !this.stopped) await refresh(this.account, this.booth);
      this.selecting.delete(file.version);
      this.emit();
    }
  }
  async importFile(
    target: Destination,
    file: ImportFile,
    flush: () => Promise<boolean>,
    replace?: Attachment,
  ) {
    const controller = new AbortController();
    const { tab, doc, item } = target;
    const useFor = target.useFor ?? (replace ? undefined : this.firstUse(target, file.name));
    const row: ImportJob = {
      tab,
      doc,
      item,
      useFor,
      name: file.name,
      source: file.source,
      replace,
      controller,
    };
    this.imports.add(row);
    this.emit();
    const { signal } = controller;
    try {
      if (!(await flush())) throw new ApiError(409, t("Save this card before importing the file."));
      await verify(this.account, signal);
      aborted(signal);
      const path = { id: this.booth, doc: target.doc, item: target.item };
      const options = { path, signal, account: this.account, timeout: 900000 };
      const body = file.source;
      const existing = replace && {
        ...options,
        path: { ...path, asset: replace.id },
        header: { "If-Match": `"${replace.version}"` },
      };
      let saved: Attachment | undefined;
      if (existing) {
        if ("link" in body) await call("replaceDrive", { ...existing, body });
        else await call("replaceCanva", { ...existing, body });
      } else {
        saved =
          "link" in body
            ? await call("attachDrive", { ...options, body })
            : await call("attachCanva", { ...options, body });
      }
      this.imports.delete(row);
      if (saved) await this.afterReceipt(row, saved, signal);
    } catch (e) {
      if (!signal.aborted)
        row.error = temporary(e)
          ? t("Import unconfirmed. Check the file list before trying again.")
          : problem(e);
      if (isUnauthorized(e)) void revalidate();
    } finally {
      if (!this.stopped && (row.error || replace || signal.aborted)) await refresh(this.account, this.booth);
      this.emit();
    }
  }
  cancelImport(row: ImportJob) {
    row.controller.abort();
    this.imports.delete(row);
    this.emit();
  }
  files = new Map<string, FileState>();
  lastUpload?: string;
  private prefix: string;
  private callbacks = new Set<() => void>();
  private number = 0;
  private stopped = false;
  private active = false;
  private generation = -1;
  private running?: { job: UploadJob; controller: AbortController };
  private timer?: ReturnType<typeof setTimeout>;
  constructor(
    readonly account: string,
    readonly booth: string,
    scope: string,
  ) {
    this.prefix = `${scope}:upload:`;
  }
  private get state() {
    return queries.getQueryData<Snapshot>(snapshotKey(this.account, this.booth));
  }
  subscribe = (fn: () => void) => {
    this.callbacks.add(fn);
    return () => {
      this.callbacks.delete(fn);
    };
  };
  getVersion = () => this.number;
  private emit() {
    this.number++;
    for (const fn of this.callbacks) fn();
  }
  get jobs() {
    return Array.from(this.files.values(), (row) => row.job);
  }
  private save(job: UploadJob) {
    const slot = this.files.get(job.upload);
    if (!slot) return Promise.resolve();
    const record = { ...job };
    slot.pending = slot.pending
      .then(() => put("work", this.prefix + job.upload, record))
      .catch(() => {
        job.local = false;
        this.emit();
      });
    return slot.pending;
  }
  private update(job: UploadJob, step: Step, error?: string) {
    job.step = step;
    job.error = error;
    this.emit();
    return this.save(job);
  }
  private async finish(job: UploadJob, saved?: Attachment) {
    const slot = this.files.get(job.upload);
    if (!slot) return;
    this.files.delete(job.upload);
    if (saved) {
      this.lastUpload = saved.version;
      // Deliver the updated snapshot before dropping the meter from the UI.
      // Otherwise a synchronous queue notification briefly shows an empty card.
      notifyManager.schedule(() => this.emit());
    } else this.emit();
    const key = this.prefix + job.upload;
    await slot.pending;
    await remove("work", key).catch(() => {});
    await release(key).catch(() => {});
    slot.unlock?.();
  }
  async start() {
    this.stopped = false;
    for (const [key] of await entries<UploadJob>("work", this.prefix).catch(() => [])) {
      const unlock = await own(key, true);
      if (!unlock) continue;
      const job = await read<UploadJob>("work", key).catch(() => undefined);
      if (!job || this.stopped || this.files.has(job.upload)) {
        unlock();
        continue;
      }
      if (job.at < Date.now() - lifetime && (!job.expires || job.expires * 1000 < Date.now())) {
        await release(key).catch(() => {});
        await remove("work", key).catch(() => {});
        unlock();
        continue;
      }
      const source = await restoreFile(key).catch(() => undefined);
      if (this.stopped) {
        unlock();
        return;
      }
      if (job.step === "waiting") job.retryAt = undefined;
      if (!retained.has(job.step)) job.step = "ready";
      this.files.set(job.upload, { job, unlock, source, pending: Promise.resolve() });
    }
    this.emit();
    this.pump();
  }
  stop() {
    this.stopped = true;
    for (const row of this.imports) row.controller.abort();
    this.imports.clear();
    this.active = false;
    this.running?.controller.abort();
    clearTimeout(this.timer);
    for (const slot of this.files.values()) void slot.pending.then(slot.unlock);
  }
  connect(active: boolean, generation: number) {
    if (this.generation !== generation || !active) this.running?.controller.abort();
    this.generation = generation;
    this.active = active;
    if (!active) return clearTimeout(this.timer);
    // Reconnection can shorten a network backoff, never a server deadline.
    for (const job of this.jobs) if (job.step === "waiting") job.retryAt = undefined;
    this.pump();
  }
  async add(target: Destination, files: Source[], replace?: Attachment) {
    if (files.length > 24 || (replace && files.length > 1)) throw new ApiError(413);
    for (const file of files) validFile(file);
    if (!target.useFor && !replace && files.length === 1)
      target = { ...target, useFor: this.firstUse(target, files[0].name) };
    for (const file of files) {
      const upload = uid(),
        key = this.prefix + upload;
      const job: UploadJob = {
        ...target,
        at: Date.now(),
        name: file.name,
        bytes: file.bytes,
        sha256: "",
        upload,
        step: "preparing",
        offset: 0,
        asset: replace?.id,
        version: replace?.version,
      };
      const unlock = await own(key, true);
      if (this.stopped) {
        unlock?.();
        throw new TypeError("inactive");
      }
      const entry: FileState = { job, unlock, pending: Promise.resolve() };
      this.files.set(upload, entry);
      this.emit();
      await this.save(job);
      try {
        entry.source = await keep(key, file);
        job.local = true;
      } catch {
        entry.source = file;
        job.local = false;
      }
      await this.update(job, "ready");
      this.pump();
    }
  }
  pause(job: UploadJob) {
    if (this.running?.job === job) this.running.controller.abort();
    if (job.step === "waiting") job.retryAt = undefined;
    void this.update(job, "paused");
  }
  async resume(job: UploadJob, replacement?: Source) {
    const slot = this.files.get(job.upload);
    if (!slot) return;
    if (replacement) {
      validFile(replacement);
      if (
        replacement.bytes !== job.bytes ||
        (!job.sha256 && replacement.name !== job.name) ||
        (job.sha256 && (await digest(replacement)) !== job.sha256)
      )
        throw new ApiError(409, t("Choose the original file. Its contents must match."));
      try {
        slot.source = await keep(this.prefix + job.upload, replacement);
        job.local = true;
      } catch {
        slot.source = replacement;
        job.local = false;
      }
    }
    await this.update(job, "ready");
    this.pump();
  }
  async cancel(job: UploadJob) {
    if (this.running?.job === job) this.running.controller.abort();
    if (!job.sha256) {
      await this.finish(job);
      return;
    }
    job.retryAt = undefined;
    await this.update(job, "cancel");
    this.pump();
  }
  private pump() {
    if (this.stopped || this.running || !this.active) return;
    clearTimeout(this.timer);
    let next: number | undefined;
    const slot = Array.from(this.files.values()).find(({ job }) => {
      if (job.step !== "cancel" && job.step !== "ready" && job.step !== "waiting") return false;
      const until = retryDeadline(job.retryAt);
      if (!until) return true;
      next = Math.min(next ?? until, until);
      return false;
    });
    if (!slot) {
      if (next) this.timer = setTimeout(() => this.pump(), Math.max(0, next - Date.now()));
      return;
    }
    const { job } = slot;
    if (job.step === "waiting") job.step = "ready";
    job.retryAt = undefined;
    job.error = undefined;
    const controller = new AbortController();
    this.running = { job, controller };
    this.emit();
    void this.run(slot, controller.signal)
      .catch(async (e) => {
        if (this.stopped || !this.files.has(job.upload)) return;
        if (controller.signal.aborted) {
          if (!retained.has(job.step)) await this.update(job, "ready");
          return;
        }
        if (isUnauthorized(e)) void revalidate();
        if (e instanceof ApiError && e.status === 403)
          void queries.invalidateQueries({ queryKey: ["booths", this.account] });
        if (temporary(e) || isUnauthorized(e)) {
          const until = e instanceof ApiError ? e.retryAt : undefined;
          job.retryAt = until ?? Date.now() + 3000;
          const step = job.step === "cancel" ? "cancel" : until ? "ready" : "waiting";
          await this.update(job, step, until ? undefined : problem(e));
        } else {
          await this.update(job, "error", problem(e));
          void refresh(this.account, this.booth);
        }
      })
      .finally(() => {
        this.running = undefined;
        this.pump();
      });
  }
  private async run({ job, source }: FileState, signal: AbortSignal) {
    const options = { account: this.account, signal };
    const target = { id: this.booth, doc: job.doc, item: job.item };
    const path = { ...target, upload: job.upload };
    await verify(this.account, signal);
    aborted(signal);
    if (boundAccount() !== this.account) throw new ApiError(401);
    if (job.step === "cancel") {
      try {
        await call("cancelUpload", { path, ...options });
      } catch (e) {
        if (e instanceof ApiError && e.status === 409) {
          // Completion can commit before its reply is lost. Retire only the
          // local transfer after checking its receipt, never delete the file.
          const receipt = await call("upload", { path, ...options });
          aborted(signal);
          confirmed(job, receipt);
          if (!receipt.attachment) throw e;
          await refresh(this.account, this.booth);
        } else if (!(e instanceof ApiError && e.status === 404)) throw e;
      }
      await this.finish(job);
      return;
    }
    await refresh(this.account, this.booth);
    aborted(signal);
    const latest = this.state;
    if (!latest) throw new TypeError("offline");
    const queued = latest.pending.find((p) => p.id === job.doc && p.kind === kind(job.tab));
    const draft = !latest.confirmed && !queued?.issue && queued?.draft;
    const doc = draft || latest[job.tab].find((d) => d.id === job.doc);
    if (!doc || !items(doc).some((i) => i.id === job.item)) {
      if (latest.pending.some((p) => p.id === job.doc))
        throw new ApiError(503, t("Waiting for the booth to receive the card."));
      throw new ApiError(404);
    }
    if (doc.archived || latest.liveRundown === job.doc) throw new ApiError(423);
    if (!job.sha256) {
      if (!source) return this.update(job, "missing");
      await this.update(job, "preparing");
      job.sha256 = await digest(source, signal);
      aborted(signal);
      await this.save(job);
      aborted(signal);
    }
    const { name, upload, bytes: total, sha256: hash, asset, version } = job;
    const duplicate = latest.attachments.find(
      (f) => f.document === job.doc && f.item === job.item && f.digest === hash && (!asset || f.id === asset),
    );
    if (duplicate) {
      await Promise.all([this.finish(job, duplicate), this.afterReceipt(job, duplicate, signal)]);
      return;
    }
    const body = { name, upload, bytes: total, sha256: hash, asset, version };
    let progress = await call("startUpload", { ...options, path: target, body });
    confirmed(job, progress);
    aborted(signal);
    if (!progress.attachment && job.offset < total) {
      if (!source) return this.update(job, "missing");
      await this.update(job, "sending");
      while (job.offset < total) {
        aborted(signal);
        const start = job.offset;
        let part: Uint8Array<ArrayBuffer>;
        try {
          part = await bytes(source, start, Math.min(progress.chunkBytes, MiB, total - start));
        } catch {
          aborted(signal);
          return this.update(job, "missing");
        }
        aborted(signal);
        if (!part.byteLength) return this.update(job, "missing");
        try {
          progress = await call("sendChunk", {
            ...options,
            path,
            timeout: 90000,
            binary: part.buffer,
            header: { "Upload-Offset": start, "X-Chunk-SHA256": bytesToHex(sha256(part)) },
          });
        } catch (e) {
          if (!(e instanceof ApiError && e.status === 409)) throw e;
          progress = await call("upload", { ...options, path });
          if (progress.offset === start && !progress.attachment) throw e;
        }
        aborted(signal);
        confirmed(job, progress);
        if (job.offset === start) throw new ApiError(409);
        this.emit();
        await this.save(job);
        // Pause or cancel can arrive while the final offset is being stored.
        // Do not overwrite that decision with "checking" or finalize the file.
        aborted(signal);
      }
    }
    if (!progress.attachment) {
      await this.update(job, "checking");
      const poll = new AbortController();
      let timer: ReturnType<typeof setTimeout>;
      const check = async () => {
        if (signal.aborted || poll.signal.aborted) return;
        try {
          const progress = await call("upload", { path, account: this.account, signal: poll.signal });
          if (!poll.signal.aborted) {
            confirmed(job, progress);
            this.emit();
          }
        } catch {
          /* The final request or idempotent retry owns the result. */
        }
        if (!poll.signal.aborted) timer = setTimeout(check, 1300);
      };
      timer = setTimeout(check, 1200);
      try {
        progress = await call("completeUpload", { path, ...options, timeout: 210000 });
      } finally {
        clearTimeout(timer);
        poll.abort();
      }
      confirmed(job, progress);
    }
    aborted(signal);
    const file = progress.attachment;
    if (!file) throw new ApiError(409);
    const queryKey = snapshotKey(this.account, this.booth);
    queries.setQueryData<Snapshot>(queryKey, (data) =>
      data ? { ...data, attachments: [...data.attachments.filter((f) => f.id !== file.id), file] } : data,
    );
    await Promise.all([this.finish(job, file), this.afterReceipt(job, file, signal)]);
  }
}
