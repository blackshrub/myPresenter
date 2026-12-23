import { useEffect, useEffectEvent } from "react";
import { put, read, remove } from "./offline";

export type Source = { name: string; bytes: number; file: Blob };
function sources(files: FileList | null) {
  return Array.from(files ?? [], (file) => ({ name: file.name, bytes: file.size, file }));
}

// A file dragged outside a valid card must not navigate away from an open draft.
export function useFileDrop(receive: (item: string, files: Source[]) => void) {
  const deliver = useEffectEvent(receive);
  useEffect(() => {
    let over: HTMLElement | null = null;
    function mark(node: HTMLElement | null) {
      if (over === node) return;
      over?.removeAttribute("data-file-drop");
      node?.setAttribute("data-file-drop", "true");
      over = node;
    }
    function handle(event: DragEvent) {
      const data = event.dataTransfer;
      if (!data?.types.includes("Files")) return;
      event.preventDefault();
      const node =
        event.target instanceof Element
          ? event.target.closest<HTMLElement>('[id^="drop-card-"],[id^="drop-button-"]')
          : null;
      const dialogs = document.querySelectorAll("dialog[open]");
      const top = dialogs.item(dialogs.length - 1);
      const target = node && (!top || top.contains(node)) ? node : null;
      if (event.type === "dragover") {
        data.dropEffect = target ? "copy" : "none";
        mark(target);
        return;
      }
      mark(null);
      if (target && data.files.length)
        deliver(target.id.replace(/^drop-(card|button)-/, ""), sources(data.files));
    }
    function leave(event: DragEvent) {
      if (!(event.relatedTarget instanceof Node && over?.contains(event.relatedTarget))) mark(null);
    }
    window.addEventListener("dragover", handle);
    window.addEventListener("drop", handle);
    window.addEventListener("dragleave", leave);
    window.addEventListener("dragend", leave);
    return () => {
      mark(null);
      window.removeEventListener("dragover", handle);
      window.removeEventListener("drop", handle);
      window.removeEventListener("dragleave", leave);
      window.removeEventListener("dragend", leave);
    };
  }, []);
}
export function pick(multiple = true, extensions?: string[]): Promise<Source[]> {
  return new Promise((resolve) => {
    const input = document.createElement("input");
    input.type = "file";
    input.multiple = multiple;
    input.accept = extensions?.map((ext) => `.${ext}`).join(",") ?? ".png,.jpg,.jpeg,.webp,.pdf,.pptx,.mp4";
    input.onchange = () => resolve(sources(input.files));
    input.oncancel = () => resolve([]);
    input.click();
  });
}
export async function keep(key: string, source: Source) {
  await put("files", key, source);
  return source;
}
export const restoreFile = (key: string) => read<Source>("files", key);
export const release = (key: string) => remove("files", key);
export async function bytes(source: Source, start: number, count: number) {
  return new Uint8Array(await source.file.slice(start, start + count).arrayBuffer());
}
export async function download(url: string, name: string, _account: string) {
  const a = document.createElement("a");
  a.href = url;
  a.download = name;
  a.click();
}
export async function shareFile(data: string | Uint8Array<ArrayBuffer>, name: string, mime: string) {
  const url = URL.createObjectURL(new Blob([data], { type: mime }));
  try {
    await download(url, name, "");
  } finally {
    setTimeout(() => URL.revokeObjectURL(url), 30000);
  }
}
export function useSharedFiles() {
  return { files: [] as (Source & { id: string })[], clear: () => {}, error: false };
}
