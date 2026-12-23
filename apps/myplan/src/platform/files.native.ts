import { randomUUID } from "expo-crypto";
import { getDocumentAsync } from "expo-document-picker";
import { Directory, File, FileMode, Paths } from "expo-file-system";
import { shareAsync, useIncomingShare } from "expo-sharing";
import { credentials } from "./credentials";
export type Source = { name: string; bytes: number; uri: string };
// Native file delivery uses the system picker and the share sheet.
export function useFileDrop(_receive: (item: string, files: Source[]) => void) {}
const mime: Record<string, string> = {
  jpg: "image/jpeg",
  jpeg: "image/jpeg",
  png: "image/png",
  webp: "image/webp",
  pdf: "application/pdf",
  pptx: "application/vnd.openxmlformats-officedocument.presentationml.presentation",
  mp4: "video/mp4",
};
export async function pick(multiple = true, extensions = Object.keys(mime)): Promise<Source[]> {
  const result = await getDocumentAsync({
    multiple,
    copyToCacheDirectory: true,
    type: [...new Set(extensions.map((ext) => mime[ext]))],
  });
  return (
    result.assets?.map((a) => ({ name: a.name, bytes: a.size ?? new File(a.uri).size, uri: a.uri })) ?? []
  );
}
const folder = new Directory(Paths.document, "pending");
function local(key: string) {
  return new File(folder, encodeURIComponent(key));
}
export async function keep(key: string, source: Source) {
  if (!folder.exists) folder.create({ idempotent: true });
  const file = local(key);
  if (source.uri !== file.uri) await new File(source.uri).copy(file, { overwrite: true });
  if (file.size !== source.bytes) throw Error("Incomplete local file");
  return { ...source, uri: file.uri };
}
export async function restoreFile(key: string) {
  const file = local(key);
  if (file.exists) return { uri: file.uri, name: file.name, bytes: file.size };
}
export async function release(key: string) {
  const file = local(key);
  if (file.exists) file.delete();
}
export async function bytes(source: Source, start: number, count: number) {
  const handle = new File(source.uri).open(FileMode.ReadOnly);
  try {
    handle.offset = start;
    return await handle.readBytes(count);
  } finally {
    handle.close();
  }
}
// Android can signal that a recipient was chosen before that app reads
// the file. One private folder per share keeps two exports independent.
export function exportFile(name: string) {
  const folder = new Directory(Paths.cache, "exports");
  if (!folder.exists) folder.create({ idempotent: true });
  const cutoff = Date.now() - 24 * 60 * 60 * 1000;
  for (const old of folder.list()) {
    try {
      const modified = old instanceof Directory ? old.info().modificationTime : old.modificationTime;
      if (modified && modified < cutoff) old.delete();
    } catch {
      // A recipient can still have a file open. Retry at the next export.
    }
  }
  const batch = new Directory(folder, randomUUID());
  batch.create();
  return new File(batch, name.replace(/[\\/\p{Cc}]/gu, "-").replace(/^\.+/, "-"));
}
export async function download(url: string, name: string, account: string) {
  const file = exportFile(name);
  const headers = { ...(await credentials()), "X-MyPlan-Account": account };
  const copy = await File.downloadFileAsync(url, file, { headers, idempotent: true });
  await shareAsync(copy.uri);
}
export async function shareFile(data: string | Uint8Array<ArrayBuffer>, name: string, mime: string) {
  const file = exportFile(name);
  await file.write(data);
  await shareAsync(file.uri, { mimeType: mime });
}
export function useSharedFiles() {
  const { resolvedSharedPayloads, clearSharedPayloads, error } = useIncomingShare();
  const files = resolvedSharedPayloads.flatMap((p) => {
    if (!p.contentUri?.startsWith("file:") || !["file", "image", "video"].includes(p.contentType ?? ""))
      return [];
    const file = new File(p.contentUri);
    if (!file.exists || !file.size) return [];
    return [{ id: file.uri, uri: file.uri, name: p.originalName || file.name, bytes: file.size }];
  });
  return {
    files,
    clear: clearSharedPayloads,
    error: !!error || resolvedSharedPayloads.length !== files.length,
  };
}
