import * as Crypto from 'expo-crypto';
import * as SecureStore from 'expo-secure-store';
import { File } from 'expo-file-system';
import type { DocumentPickerAsset } from 'expo-document-picker';
import { draftFile, pruneDrafts } from './drafts';
import { freshDraft, type SlideDraft, type EventInfo, type Frame, type Presentation, type RemoteTarget } from './protocol';

const local = __DEV__ && process.env.EXPO_PUBLIC_LOCAL_GATEWAY === '1';
export const origin = local ? 'http://127.0.0.1:18371' : 'https://presenter.gkbj.org';
const prefix = local ? 'test.' : 'remote.';
export type Language = 'en' | 'id';
export let language: Language = 'en';

export function selectLanguage(value: Language) {
  SecureStore.setItem(prefix + 'language', value);
  language = value;
}
const toHex = (bytes: Uint8Array) => Array.from(bytes, b => b.toString(16).padStart(2, '0')).join('');

const hex = (n: number) => toHex(Crypto.getRandomBytes(n));

export function readPrivate(key: string) {
  try { return SecureStore.getItem(prefix + key) ?? ''; }
  catch { return ''; }
}

export function writePrivate(key: string, text: string) {
  SecureStore.setItem(prefix + key, text, { keychainAccessible: SecureStore.WHEN_UNLOCKED_THIS_DEVICE_ONLY });
}

export async function openDevice() {
  pruneDrafts();
  language = await SecureStore.getItemAsync(prefix + 'language').catch(() => null) === 'id' ? 'id' : 'en';
  const key = prefix + 'device';
  let secret = await SecureStore.getItemAsync(key);
  if (!secret) {
    secret = hex(32);
    await SecureStore.setItemAsync(key, secret, { keychainAccessible: SecureStore.WHEN_UNLOCKED_THIS_DEVICE_ONLY });
  }
  return new Gateway(secret);
}

// Offline copies contain only the invitation and segment outline. Never infer
// a live position or permission to upload or control from a stored event.
export async function saved(): Promise<EventInfo[]> {
  const data = await SecureStore.getItemAsync(prefix + 'events');
  return data ? JSON.parse(data) : [];
}

export function remember(events: EventInfo[]) {
  pruneDrafts(events);
  return SecureStore.setItemAsync(prefix + 'events',
    JSON.stringify(events.map(event => ({ ...event, getReady: undefined, locked: false }))),
    { keychainAccessible: SecureStore.WHEN_UNLOCKED_THIS_DEVICE_ONLY });
}

export class RequestError extends Error {
  status: number;
  constructor(status: number) {
    super(String(status));
    this.status = status;
  }
}

export class Gateway {
  headers: Record<string, string>;
  private eventTag: string | null = null;
  constructor(secret: string) {
    this.headers = { Origin: origin, Authorization: 'Bearer ' + secret };
  }

  private async request<T>(path: string, method = 'GET', data?: object, previous?: string, watch?: AbortSignal): Promise<T> {
    const controller = new AbortController();
    const cancel = () => controller.abort();
    if (watch?.aborted) cancel();
    else watch?.addEventListener('abort', cancel);
    const timeout = setTimeout(cancel, method === 'POST' && data ? 120000 : 12000);
    try {
      const res = await fetch(origin + '/remote/speaker/' + path, {
        method, signal: controller.signal, credentials: 'omit',
        headers: { ...this.headers, ...(path === 'events' && watch && this.eventTag && { 'If-None-Match': this.eventTag }),
          ...(data && { 'Content-Type': 'application/json' }),
          ...(previous && { 'If-Match': '"' + previous + '"' }) },
        body: data ? JSON.stringify(data) : undefined,
      });
      if (!res.ok) throw new RequestError(res.status);
      const result = await res.json();
      if (path === 'events' && !controller.signal.aborted) this.eventTag = res.headers.get('ETag');
      return result;
    } finally {
      watch?.removeEventListener('abort', cancel);
      clearTimeout(timeout);
    }
  }

  async events(watch?: AbortSignal) {
    try { return await this.request<EventInfo[]>('events', 'GET', undefined, undefined, watch); }
    catch (error) {
      if (watch && error instanceof RequestError && error.status === 304) return null;
      if (!watch?.aborted) this.eventTag = null;
      // The original booth gateway has only the slide socket, no event API.
      if (error instanceof RequestError && error.status === 404) return undefined;
      throw error;
    }
  }
  async join(code: string): Promise<RemoteTarget> {
    try { return await this.request<RemoteTarget>(code + '/device', 'POST'); }
    catch (error) {
      if (error instanceof RequestError && [404, 405].includes(error.status) && await this.events() === undefined)
        return { kind: 'slides', code };
      throw error;
    }
  }
  notifications(token: string | null) {
    return this.request('push', 'POST', { token, language });
  }
  remove(code: string) { return this.request(code + '/device', 'DELETE'); }
  status(code: string, signal?: AbortSignal) { return this.request<Presentation>(code, 'GET', undefined, undefined, signal); }
  options(code: string, data: object) { return this.request(code + '/options', 'POST', data); }
  link(code: string, link: string, prior?: string) {
    return this.request(code + '/link' + (prior ? '/' + prior : ''), 'POST', { link }, prior);
  }

  // One temporary QR can reconnect only from the same session.
  connection(code: string) {
    const device = hex(16);
    return () => this.connect(code, device);
  }

  private connect(code: string, device: string) {
    const socket = new WebSocket(origin.replace(/^http/, 'ws') + '/remote/step?pulse=1&watch=1', null, { headers: this.headers });
    socket.onopen = () => socket.send(code + ' ' + device);
    return socket;
  }

  preview(code: string, slide: Frame, movie = false) {
    const path = slide.video ? '0' : slide.n + (slide.step ? '?step=' + slide.step + (movie ? '&movie=1' : '') : '');
    return { uri: origin + '/remote/speaker/' + code + '/' + slide.version + '/' + path, headers: this.headers };
  }

  async upload(code: string, signal: AbortSignal, progress: (i: number, percent: number) => void,
    input: { clip: DocumentPickerAsset; after: number } | { draft: SlideDraft; start: number; restoring: boolean }) {
    const draft = 'draft' in input ? input.draft : undefined;
    const names = 'clip' in input ? [input.clip.name] : input.draft.names;
    const start = 'start' in input ? input.start : 0;
    if ('draft' in input && input.restoring) {
      // Check every copy before posting the first missing file.
      for (const [i, hash] of input.draft.hashes.entries()) {
        if (signal.aborted) return;
        if (hash !== await draftFile(code, i).digest('SHA-256').catch(() => '')) throw new RequestError(410);
      }
    }
    const previous = draft?.previous;
    const path = code + '/file' + (previous ? '/' + previous : '');
    for (let i = start; i < names.length; i++) {
      if (signal.aborted) return;
      const headers: Record<string, string> = { ...this.headers, 'X-File-Name': encodeURIComponent(names[i]) };
      if ('clip' in input) headers['X-After-Slide'] = String(input.after);
      else {
        if (!freshDraft(input.draft)) throw new RequestError(410);
        Object.assign(headers, { 'X-Slide-Batch': input.draft.batch, 'X-Slide-Index': String(i),
          'X-Slide-Count': String(names.length), 'X-Slide-Digest': input.draft.hashes[i] });
        if (input.draft.scope) headers['X-Slide-Scope'] = input.draft.scope;
        if (!i && input.draft.before) headers['X-Slide-Before'] = input.draft.before;
      }
      if (previous) headers['If-Match'] = '"' + previous + '"';
      const file = 'clip' in input ? new File(input.clip.uri) : draftFile(code, i);
      let sent = -1;
      const result = await file.upload(origin + '/remote/speaker/' + path, {
        httpMethod: 'POST', headers, signal,
        onProgress: ({ bytesSent, totalBytes }) => {
          const percent = totalBytes ? Math.floor(bytesSent * 100 / totalBytes) : 0;
          if (!signal.aborted && percent !== sent) progress(i, sent = percent);
        },
      });
      if (result.status < 200 || result.status >= 300) throw new RequestError(result.status);
    }
  }
}
