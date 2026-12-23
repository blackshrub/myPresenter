export type Segment = { name: string; mine: boolean; skipped?: boolean; done?: boolean };
export type EventInfo = {
  code: string; name: string; date: string; start: number | null; booth: string;
  locked: boolean; finished: boolean; getReady?: boolean; segments: Segment[];
};
export type RemoteTarget = EventInfo | { kind: 'slides'; code: string };
export type Timer = [number, boolean];
export type Frame = {
  version: string; n: number; step?: number; movie?: boolean; video?: boolean; name?: string;
};
export type Clip = {
  playing: boolean; elapsed?: number; duration?: number; timer?: Timer; next?: Frame;
};
export type Standby = {
  standby: true; getReady?: boolean; locked?: boolean; stale?: boolean; current?: number; segments?: Segment[];
  before?: number; after?: string; segmentElapsed?: number; remaining?: number; video?: Clip;
  progress?: { kind: 'card' | 'song' | 'announcement'; number: number; total: number; title?: string };
};
export type Position = {
  seq: number; page: number; pages: number; prev: boolean; next: boolean;
  album?: string; labels?: string; step?: number; after?: number; handoff?: boolean;
};
export type Wire = { pulse: true; watch?: boolean } | Position | Standby | { timer: Timer | null } | { videoCue: Clip | null };
export type Session = {
  reconnecting?: boolean; wait?: Standby; position?: Position; timer?: Timer | null; cue?: Clip | null; pending?: boolean;
};

export function invitation(value: string) {
  return /^(?:https:\/\/presenter\.gkbj\.org\/([a-z]\d{3})\/?|([a-z]\d{3}))$/
    .exec(value.trim().toLowerCase())?.slice(1).find(Boolean);
}

export function kind(event: EventInfo, today: string) {
  return event.locked ? 0 : event.finished || (event.date && event.date < today) ? 2 : 1;
}

export function clock(seconds: number) {
  const n = Math.floor(Math.abs(seconds));
  const two = (v: number) => String(v).padStart(2, '0');
  return (seconds < 0 ? '−' : '') + (n >= 3600 ? Math.floor(n / 3600) + ':' : '') +
    two(Math.floor(n / 60) % 60) + ':' + two(n % 60);
}

export function receive(state: Session, msg: Wire): Session {
  if ('pulse' in msg) return state;
  if ('standby' in msg) return { wait: msg };
  if ('timer' in msg) return { ...state, timer: msg.timer };
  if ('videoCue' in msg) {
    if (msg.videoCue?.playing) return { wait: { standby: true, locked: true, video: msg.videoCue } };
    return { ...state, cue: msg.videoCue };
  }
  if (!Number.isSafeInteger(msg.seq) || msg.seq < 1 || !Number.isSafeInteger(msg.page) ||
      !Number.isSafeInteger(msg.pages) || msg.page < 1 || msg.pages < msg.page)
    throw new Error('Invalid slide');
  if (!state.reconnecting && state.position && msg.seq <= state.position.seq) return state;
  return { position: msg, timer: state.timer, cue: state.cue };
}

// The control socket owns the sequence. A new route needs a fresh position,
// even on the same slide. Keep the last frame for display only.
export function disconnected(state: Session): Session {
  if (state.position) return { reconnecting: true, position: state.position };
  const wait = state.wait?.locked ? { ...state.wait, video: undefined, stale: true } : undefined;
  return { reconnecting: true, wait };
}

export function command(state: Session, direction: 'prev' | 'next', seen = state.position) {
  if (seen !== state.position || state.reconnecting || state.pending || !state.position?.[direction]) return;
  return direction + ' ' + state.position.seq;
}

export type Check = { state: string; pages?: number; hidden?: number[]; builds?: boolean[][] };
export type Material = {
  name: string; version: string; kind: string; after?: number; arrived: boolean; check: Check;
  placed?: boolean; reference?: boolean;
};
export type Presentation = {
  files: Material[]; locked: boolean; uploadScope?: string; timer?: number; minutes?: number; order?: Frame[]; orderPending?: boolean;
  driveAvailable: boolean; canvaAvailable: boolean; preparing?: object; problem?: string;
  upload?: { batch: string; total: number; received: string[]; checked: number; failed: boolean };
  canva?: { name: string; id: string; check: Check };
};
export function decks(info: Presentation) {
  return info.canva ? [{ ...info.canva, version: info.canva.id }] : info.files.filter(f => f.kind !== 'video');
}

export function rehearsal(info: Presentation) {
  if (info.order?.length) return info.order;
  const slides: Frame[] = [];
  let index = 0;
  for (const file of decks(info)) {
    for (let n = 1; n <= (file.check.pages ?? 0); n++) {
      index++;
      if (file.check.hidden?.includes(n)) continue;
      const steps = file.check.builds?.[n - 1];
      if (steps) steps.forEach((movie, i) => slides.push({ version: file.version, n, step: i + 1, movie }));
      else slides.push({ version: file.version, n });
      for (const f of info.files) {
        if (f.after === index && !f.reference && f.check.state === 'ok')
          slides.push({ version: f.version, n: 0, video: true, name: f.name });
      }
    }
  }
  return slides;
}

// The same ordered file hashes identify an upload in both frontends.
export function resumeIndex(pending: Presentation['upload'], batch: string, hashes: string[]) {
  if (!pending || pending.failed || pending.batch !== batch || pending.total !== hashes.length) return 0;
  return pending.received.every((hash, index) => hashes[index] === hash) ? pending.received.length : 0;
}

export type SlideDraft = {
  scope?: string; created: number; batch: string; hashes: string[]; names: string[];
  before?: string; previous?: string;
};
export const draftLifetime = 60 * 60 * 1000;
export function freshDraft(draft: SlideDraft, now = Date.now()) {
  return now >= draft.created && now - draft.created < draftLifetime &&
    draft.names.length > 0 && draft.names.length <= 24 && draft.names.length === draft.hashes.length;
}

// Never reinterpret an inconsistent prefix as permission to replace the first slide.
export function uploadStart(info: Presentation, draft: SlideDraft, restoring: boolean) {
  if (info.locked || info.preparing || !freshDraft(draft) || info.uploadScope !== draft.scope ||
      (restoring && !draft.scope)) return;
  const pending = info.upload;
  if (!pending) return draft.before ? undefined : 0;
  const start = resumeIndex(pending, draft.batch, draft.hashes);
  if (start) return start;
  if (!restoring && draft.before === pending.batch + ':' + pending.received.length &&
      (pending.failed || pending.batch !== draft.batch)) return 0;
}
