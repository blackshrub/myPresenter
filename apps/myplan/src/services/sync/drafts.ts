import { queries, revalidate, verify } from "@/features/auth/session";
import { kind, type Tab } from "@/features/rundowns/model";
import { t } from "@/i18n";
import { problem } from "@/i18n/problem";
import { entries, put, read, remove } from "@/platform/offline";
import { legacy, markTab, own, previousTab, protectUnsaved, supportsLocks } from "@/platform/recovery";
import {
  ApiError,
  boundAccount,
  call,
  isUnauthorized,
  retryDeadline,
  temporary,
} from "@/services/api/client";
import type { Choices, Comparison, Done, PlanDoc, Restore, Save, Snapshot } from "@/services/api/routes";
import { type Checkpoint, currentCopy, discardCopy, newest } from "./checkpoints";
import { refresh, snapshotKey } from "./connection";
import { type Draft, replaceBody, untitled, validDraft } from "./draft-body";
import { lifetime, uid, visit } from "./keys";

export { type Draft, replaceBody, validDraft } from "./draft-body";

type Operation = { id: string; body: Save; at: number };
interface RecordDraft extends Draft {
  at: number;
  operation?: Operation;
  reviewCreation?: boolean;
  retryAt?: number;
}
export type LocalCopy = Checkpoint<Draft>;
export interface Job {
  key: string;
  record: RecordDraft;
  // Keep the identity of this local edit when an earlier save advances its revision.
  authored?: PlanDoc;
  saved: boolean;
  storageFailed?: boolean;
  saving: boolean;
  fault?: string;
  comparison?: Comparison;
}
export const documentKey = (tab: Tab, id: string) => `${tab}:${id}`;
const failedStorage = "Local storage is full. Keep this page open until your changes are confirmed.";

function accepted(data: Snapshot, tab: Tab, done: Done, doc: PlanDoc): Snapshot {
  const pending = data.pending.filter((p) => p.id !== doc.id || p.kind !== kind(tab));
  if (done.queued) {
    pending.push({
      id: doc.id,
      kind: kind(tab),
      draft: doc,
      issue: "",
      pendingToken: done.pendingToken ?? "",
    });
    // A queued edit keeps its base revision. The previous report therefore
    // still matches by revision until the gateway sends the new snapshot.
    const rehearsals = { ...data.rehearsals };
    if (tab === "rundowns") delete rehearsals[doc.id];
    return { ...data, confirmed: false, pending, rehearsals };
  }
  return { ...data, pending, [tab]: [...data[tab].filter((d) => d.id !== doc.id), doc] };
}

// A job contains only unsent changes. Confirmed documents live in the snapshot
// query. Persist the exact wire operation before sending it, even if typing
// continues while the response is in flight.
export class DraftQueue {
  readonly jobs = new Map<string, Job>();
  readonly receipts = new Map<
    string,
    {
      submitted?: PlanDoc;
      before: PlanDoc;
      after: PlanDoc;
      restore?: Restore;
      epoch?: string;
      pendingToken?: string;
    }
  >();
  private requests = new Map<string, Promise<boolean>>();
  private writes = new Map<string, Promise<void>>();
  private timers = new Map<string, ReturnType<typeof setTimeout>>();
  private locks = new Map<string, () => void>();
  private listeners = new Set<() => void>();
  private version = 0;
  private protection?: () => void;
  private active = false;
  private abort?: AbortController;
  private generation = -1;
  private verified = -1;
  private ready = false;
  private prefix: string;
  recovery: LocalCopy[] = [];
  storageError = false;

  constructor(
    readonly account: string,
    readonly booth: string,
    readonly scope: string,
  ) {
    this.prefix = `${scope}:plan:`;
  }
  get snapshot() {
    return queries.getQueryData<Snapshot>(snapshotKey(this.account, this.booth));
  }
  subscribe = (listener: () => void) => {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  };
  state = () => this.version;
  private emit() {
    if ([...this.jobs.values()].some((job) => !job.saved)) {
      this.protection ??= protectUnsaved();
    } else {
      this.protection?.();
      this.protection = undefined;
    }
    this.version++;
    for (const listener of this.listeners) listener();
  }
  private schedule(id: string, delay = 850) {
    clearTimeout(this.timers.get(id));
    const until = retryDeadline(this.jobs.get(id)?.record.retryAt);
    if (this.active && this.ready)
      this.timers.set(
        id,
        setTimeout(
          () => {
            void this.flush(id);
          },
          until ? until - Date.now() : delay,
        ),
      );
  }
  private async acquire(key: string, sameTab: boolean) {
    if (this.locks.has(key)) return true;
    const lock = await own(key, sameTab);
    if (!lock) return false;
    if (!this.abort || this.abort.signal.aborted) {
      lock();
      return false;
    }
    this.locks.set(key, lock);
    return true;
  }
  async start() {
    const controller = new AbortController();
    this.abort = controller;
    const found = legacy<Draft>(this.scope, "plan").filter((c) => validDraft(c.value));
    try {
      const existing = await entries<RecordDraft>("work", this.prefix);
      const priority = ([key, row]: [string, RecordDraft]) =>
        Number(validDraft(row) && previousTab(this.prefix + documentKey(row.tab, row.draft.id)) === key);
      for (const [key, row] of existing.sort((a, b) => priority(b) - priority(a) || b[1].at - a[1].at)) {
        if (controller.signal.aborted) return;
        if (!validDraft(row)) continue;
        const id = documentKey(row.tab, row.draft.id);
        const sameTab = previousTab(this.prefix + id) === key;
        if (!(await this.acquire(key, sameTab))) {
          if (!sameTab && !supportsLocks()) found.push({ key, value: row, at: row.at, sameTab });
          continue;
        }
        const current = await read<RecordDraft>("work", key);
        if (!current || controller.signal.aborted) continue;
        if (this.jobs.has(id) || current.at < Date.now() - lifetime) {
          found.push({ key, value: current, at: current.at, sameTab });
        } else {
          markTab(this.prefix + id, key);
          this.jobs.set(id, { key, record: current, saved: true, saving: false });
        }
      }
    } catch {
      this.storageError = true;
    }
    if (controller.signal.aborted) return;
    this.recovery = found.sort(newest);
    this.ready = true;
    this.emit();
    for (const id of this.jobs.keys()) this.schedule(id, 0);
  }
  stop() {
    this.active = false;
    this.abort?.abort();
    this.protection?.();
    this.protection = undefined;
    for (const timer of this.timers.values()) clearTimeout(timer);
    for (const [key, release] of this.locks) void (this.writes.get(key) ?? Promise.resolve()).then(release);
    this.locks.clear();
  }
  connect(available: boolean, generation: number) {
    const resume = available && (!this.active || generation !== this.generation);
    this.active = available;
    this.generation = generation;
    if (!available) this.verified = -1;
    if (resume) for (const id of this.jobs.keys()) this.schedule(id, 0);
  }
  private write(job: Job) {
    const { key, record } = job;
    job.saved = false;
    const id = documentKey(record.tab, record.draft.id);
    const next = (this.writes.get(key) ?? Promise.resolve())
      .then(async () => {
        if (!this.locks.has(key) && !(await this.acquire(key, true))) throw Error("Draft already open");
        await put("work", key, record);
        markTab(this.prefix + id, key);
        if (this.jobs.get(id)?.record === record) {
          job.storageFailed = false;
          job.saved = true;
          this.emit();
        }
      })
      .catch(() => {
        if (this.jobs.get(id)?.record === record) {
          job.saved = false;
          job.storageFailed = true;
          this.emit();
        }
      });
    this.writes.set(key, next);
    return next;
  }
  edit(value: Draft, create?: Save) {
    const id = documentKey(value.tab, value.draft.id);
    const prev = this.jobs.get(id);
    const record: RecordDraft = prev
      ? {
          ...prev.record,
          draft: value.draft,
          selected: value.selected,
          pane: value.pane,
          restore: value.restore ?? prev.record.restore,
          at: Math.max(Date.now(), prev.record.at + 1),
        }
      : { ...value, at: Date.now() };
    if (create) {
      record.reviewCreation = undefined;
      record.operation = { id: uid(), body: create, at: record.at };
    }
    const job: Job = prev ?? { key: `${this.prefix + id}:${visit}`, record, saved: false, saving: false };
    job.record = record;
    job.authored = value.draft;
    job.fault = undefined;
    this.jobs.set(id, job);
    void this.write(job);
    this.emit();
    this.schedule(id, create ? 0 : 850);
    return job;
  }
  async recover(copy: LocalCopy, discard = false) {
    if (!copy.legacy && !(await this.acquire(copy.key, true)))
      throw new ApiError(409, t("Close the other tab before restoring this draft."));
    const record = copy.legacy ? await currentCopy(copy) : await read<RecordDraft>("work", copy.key);
    if (!record || ("at" in record && record.at !== copy.at) || !validDraft(record)) throw new ApiError(409);
    const id = documentKey(record.tab, record.draft.id);
    if (!discard) {
      if (this.jobs.has(id)) throw new ApiError(409, t("Save your current draft first."));
      // Never assign today's epoch to an old tab. The gateway must compare
      // its base with the current booth, even if the revision is reused.
      const job = this.edit({ ...record, epoch: record.epoch || "" });
      await this.writes.get(job.key);
      if (!job.saved) throw Error(t(failedStorage));
    }
    await discardCopy(copy);
    this.recovery = this.recovery.filter((row) => row.key !== copy.key);
    this.emit();
    return record;
  }
  async discard(id: string) {
    const job = this.jobs.get(id);
    if (!job || job.saving) return;
    await this.finish(id, job);
  }
  private async finish(id: string, job: Job) {
    clearTimeout(this.timers.get(id));
    this.jobs.delete(id);
    const last = this.writes.get(job.key) ?? Promise.resolve();
    const task = last
      .then(() => remove("work", job.key))
      .catch(() => {
        this.storageError = true;
      });
    this.writes.set(job.key, task);
    this.emit();
    await task;
  }
  private async check(signal: AbortSignal) {
    if (this.verified !== this.generation) {
      const generation = this.generation;
      await verify(this.account, signal);
      await refresh(this.account, this.booth);
      if (generation !== this.generation || signal.aborted) throw new TypeError("offline");
      this.verified = generation;
    }
    if (!this.active || signal.aborted || boundAccount() !== this.account) throw new TypeError("offline");
  }
  async flush(id: string, choices?: Choices): Promise<boolean> {
    clearTimeout(this.timers.get(id));
    const running = this.requests.get(id);
    if (running) return running;
    const job = this.jobs.get(id);
    if (!job) return true;
    if (
      job.record.reviewCreation ||
      !this.active ||
      !this.ready ||
      !this.abort ||
      (!choices && job.comparison)
    )
      return false;
    if (retryDeadline(job.record.retryAt)) {
      this.schedule(id, 0);
      return false;
    }
    job.saving = true;
    job.fault = undefined;
    this.emit();
    const started = job.record;
    const result = this.send(id, job, this.abort.signal, choices)
      .catch((error) => {
        if (this.abort?.signal.aborted || this.jobs.get(id) !== job) return false;
        if (isUnauthorized(error)) void revalidate();
        if (error instanceof ApiError && error.status === 403)
          void queries.invalidateQueries({ queryKey: ["booths", this.account] });
        job.fault = problem(error);
        if (temporary(error) || isUnauthorized(error)) {
          this.verified = -1;
          if (error instanceof ApiError && error.retryAt) {
            // Keep the same operation and its deadline through edits, reconnects and restarts.
            job.record = { ...job.record, retryAt: error.retryAt };
            void this.write(job);
          }
          this.schedule(id, 5000);
        } else if (
          job.record.at !== started.at &&
          !job.comparison &&
          !(error instanceof ApiError && error.status === 409)
        )
          this.schedule(id);
        return false;
      })
      .finally(() => {
        this.requests.delete(id);
        job.saving = false;
        this.emit();
      });
    this.requests.set(id, result);
    return result;
  }
  private async reconcile(job: Job, signal: AbortSignal, choices?: Choices) {
    const record = job.record;
    const { tab, base, draft } = record;
    const compare = (choices?: Choices) =>
      call("compare", {
        path: { id: this.booth },
        signal,
        account: this.account,
        body: { kind: kind(tab), base, draft, choices, token: choices ? job.comparison?.token : undefined },
      });
    let result: Comparison;
    try {
      result = await compare(choices);
    } catch (e) {
      if (!choices || !(e instanceof ApiError && e.status === 409)) throw e;
      result = await compare();
      choices = undefined;
    }
    if (job.record !== record || signal.aborted) return false;
    if (!choices && result.conflicts.length) {
      job.comparison = result;
      return false;
    }
    job.comparison = undefined;
    job.authored = undefined;
    job.record = {
      ...record,
      epoch: result.epoch,
      base: result.base,
      draft: { ...result.draft, revision: result.base.revision },
      restore: undefined,
      pendingToken: undefined,
      operation: undefined,
    };
    await this.write(job);
    return true;
  }
  async refreshComparison(id: string, signal: AbortSignal) {
    const job = this.jobs.get(id);
    if (!job?.comparison || job.saving || !this.active) return;
    try {
      await this.check(signal);
      if (signal.aborted || this.jobs.get(id) !== job) return;
      if (await this.reconcile(job, signal)) this.schedule(id, 0);
    } catch (error) {
      if (!signal.aborted) job.fault = problem(error);
    } finally {
      if (!signal.aborted) this.emit();
    }
  }
  private async send(id: string, job: Job, signal: AbortSignal, choices?: Choices) {
    await this.check(signal);
    const needsCompare = !!choices || (!job.record.epoch && !job.record.operation);
    if (needsCompare && !(await this.reconcile(job, signal, choices))) {
      if (!job.comparison) this.schedule(id);
      return false;
    }
    let compared = needsCompare;
    for (;;) {
      if (signal.aborted || !this.active || !this.snapshot) return false;
      const { tab, draft, base } = job.record;
      const live = tab === "rundowns" && draft.id === this.snapshot.liveRundown;
      if (live || draft.archived) throw new ApiError(live ? 423 : 409);
      if (!job.record.operation) {
        if (untitled(base, draft)) {
          job.fault = t("Enter a title for each card.");
          return false;
        }
        if (compared && JSON.stringify(base) === JSON.stringify(draft)) {
          await refresh(this.account, this.booth);
          if (job.record.draft !== draft) continue;
          await this.finish(id, job);
          return true;
        }
        job.record = {
          ...job.record,
          operation: { id: uid(), body: replaceBody(job.record), at: job.record.at },
        };
        await this.write(job);
      }
      const operation = job.record.operation;
      if (!operation || signal.aborted || boundAccount() !== this.account) return false;
      const submitted = operation.at === job.record.at ? job.authored : undefined;
      const path = { id: this.booth };
      let done: Done;
      try {
        done = await call("save", {
          path,
          body: operation.body,
          header: { "Idempotency-Key": operation.id },
          account: this.account,
          signal,
          timeout: 30000,
        });
      } catch (e) {
        if (temporary(e) || isUnauthorized(e) || signal.aborted) throw e;
        // A definitive rejection did not write. The next attempt may carry new edits.
        if (operation.body.edit.baseRevision === "0" && !operation.body.pendingToken) {
          if (e instanceof ApiError && e.status === 409) {
            // A new copy has no shared base to merge. Never resubmit its
            // rejected source revision on reconnect or after a restart.
            job.record = { ...job.record, reviewCreation: true };
            await this.write(job);
            await refresh(this.account, this.booth).catch(() => {});
          }
          throw e;
        }
        job.record = { ...job.record, operation: undefined };
        await this.write(job);
        if (!(e instanceof ApiError && e.status === 409) || compared) throw e;
        await refresh(this.account, this.booth);
        const latest = this.snapshot;
        if (!latest?.confirmed || latest.pending.some((p) => p.id === draft.id && p.kind === kind(tab))) {
          this.schedule(id, 12000);
          throw e;
        }
        if (!(await this.reconcile(job, signal))) {
          if (!job.comparison) this.schedule(id);
          return false;
        }
        compared = true;
        continue;
      }
      if (signal.aborted || boundAccount() !== this.account) return false;
      const doc = done.draft ?? operation.body.edit.replace ?? draft;
      const after = { ...doc, revision: done.revision ?? doc.revision };
      this.receipts.set(id, {
        submitted,
        before: base,
        after,
        restore: done.restore,
        epoch: job.record.epoch,
        pendingToken: done.pendingToken,
      });
      const queryKey = snapshotKey(this.account, this.booth);
      await queries.cancelQueries({ queryKey });
      queries.setQueryData<Snapshot>(queryKey, (current) =>
        current &&
        current.epoch === job.record.epoch &&
        !current[tab].some((row) => row.id === after.id && BigInt(row.revision) > BigInt(after.revision)) &&
        !current.pending.some(
          (p) => p.id === after.id && p.kind === kind(tab) && p.pendingToken !== job.record.pendingToken,
        )
          ? accepted(current, tab, done, after)
          : current,
      );
      if (operation.at === job.record.at || (submitted && job.record.draft === submitted)) {
        await this.finish(id, job);
        void refresh(this.account, this.booth);
        return true;
      }
      job.record = {
        ...job.record,
        base: after,
        draft: { ...job.record.draft, revision: after.revision },
        operation: undefined,
        pendingToken: done.pendingToken,
        restore: done.queued ? job.record.restore : undefined,
      };
      await this.write(job);
      this.emit();
      compared = false;
    }
  }
}
