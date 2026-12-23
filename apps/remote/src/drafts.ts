import { Directory, File, Paths } from 'expo-file-system';
import * as Crypto from 'expo-crypto';
import type { DocumentPickerAsset } from 'expo-document-picker';
import { freshDraft, type EventInfo, type Presentation, type SlideDraft } from './protocol';

// Use only picker copies in this app's private, purgeable cache. Never store
// credentials or resolve file URIs from a persisted manifest.
const root = new Directory(Paths.cache, 'remote-slides');
const folder = (code: string) => new Directory(root, code);
export const draftFile = (code: string, index: number) => new File(folder(code), String(index));

export function forgetDraft(code: string) {
  try {
    const dir = folder(code);
    if (dir.exists) dir.delete();
  } catch { /* The OS may have purged a picker copy already. */ }
}

export function readDraft(code: string): SlideDraft | undefined {
  try {
    if (!folder(code).exists) return;
    const draft: SlideDraft = JSON.parse(new File(folder(code), 'draft.json').textSync());
    if (draft.scope && freshDraft(draft)) return draft;
  } catch { /* Discard incomplete writes, including an interrupted file move. */ }
  forgetDraft(code);
}

export function pruneDrafts(events?: EventInfo[]) {
  try {
    if (!root.exists) return;
    for (const child of root.list()) {
      if (events && !events.some(e => e.code === child.name && !e.locked)) forgetDraft(child.name);
      else readDraft(child.name);
    }
  } catch { /* A missing cache must not block access to Live. */ }
}

export async function stageSlides(code: string, assets: DocumentPickerAsset[], info: Presentation,
  signal: AbortSignal, previous?: string) {
  const hashes: string[] = [];
  const dir = folder(code);
  forgetDraft(code);
  dir.create({ intermediates: true });
  try {
    for (const [i, asset] of assets.entries()) {
      if (signal.aborted) return;
      const file = new File(asset.uri);
      if (!file.uri.startsWith(Paths.cache.uri.replace(/\/$/, '') + '/'))
        throw new Error('Expected a picker copy');
      const copy = draftFile(code, i);
      await file.move(copy);
      hashes.push(await copy.digest('SHA-256'));
    }
    const batch = await Crypto.digestStringAsync(Crypto.CryptoDigestAlgorithm.SHA256, JSON.stringify(hashes));
    if (signal.aborted) return;
    const draft: SlideDraft = { scope: info.uploadScope, hashes, batch, previous, created: Date.now(),
      names: assets.map(a => a.name), before: info.upload && info.upload.batch + ':' + info.upload.received.length };
    if (draft.scope) await new File(dir, 'draft.json').write(JSON.stringify(draft));
    return draft;
  } catch (error) {
    forgetDraft(code);
    throw error;
  } finally {
    if (signal.aborted) forgetDraft(code);
  }
}
