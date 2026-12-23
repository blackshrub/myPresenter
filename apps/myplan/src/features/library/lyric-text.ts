// Same text notation as ui/lib/edit/lyrics.dart. Keep the saved presentation
// as the baseline until the user leaves the field, even during a partial paste.
import type { Song, SongGroup, SongSlide } from "@/services/api/routes";
import { uid } from "@/services/sync/keys";
import { changeText, textBox } from "./lyric-lines";
import { blankLyric, insertSection } from "./lyric-pages";

const marker = /^\s*\[(.*)\]\s*$/;
const visible = (s: SongSlide) => !!textBox(s)?.text.trim();

export function fullLyrics(song: Song) {
  const parts: string[] = [];
  for (const group of song.groups) {
    const pages: string[] = [];
    for (const slide of group.slides) {
      // Never flatten parallel languages, secondary boxes or literal marker lines.
      if (slide.lyricLanguages || slide.elements.length > 1) return;
      const text = textBox(slide)?.text;
      if (!text?.trim()) continue;
      if (text.split(/\r?\n/).some((l) => !l.trim() || marker.test(l))) return;
      pages.push(text);
    }
    if (pages.length) parts.push(`[${group.name}]\n${pages.join("\n\n")}`);
  }
  return parts.length ? parts.join("\n\n") : undefined;
}

export function parseLyrics(raw: string) {
  const sections: { name: string; pages: string[] }[] = [];
  let lines: string[] = [];
  function flush() {
    if (!lines.length) return;
    if (!sections.length) sections.push({ name: "", pages: [] });
    sections[sections.length - 1].pages.push(lines.join("\n"));
    lines = [];
  }
  for (const line of raw.split(/\r?\n/)) {
    const header = marker.exec(line);
    if (header || !line.trim()) flush();
    else lines.push(line);
    if (header) sections.push({ name: header[1].trim(), pages: [] });
  }
  flush();
  return sections;
}

// Old cues must remain in order. An exact match further on anchors an
// insertion. Otherwise the next slot is an edit. Do not align across a cut.
function matchSlots(old: string[], next: string[]) {
  let slack = next.length - old.length;
  let pos = 0;
  const slots = new Map<number, number>();
  for (let i = 0; i < old.length; i++) {
    for (let skip = 0; skip <= slack; skip++) {
      if (old[i].trim() !== next[pos + skip].trim()) continue;
      pos += skip;
      slack -= skip;
      break;
    }
    slots.set(pos++, i);
  }
  return slots;
}

export function applyLyrics(song: Song, raw: string, earlierAdditions: string[] = []) {
  const sections = parseLyrics(raw);
  const shown = song.groups.filter((g) => g.slides.some(visible));
  const added: string[] = [];
  let next = song;
  if (sections.length < shown.length || !sections.length)
    return { error: "Keep the library lyrics in place. Use Song order to skip or repeat them." } as const;
  const matched = matchSlots(
    shown.map((g) => g.name),
    sections.map((s) => s.name),
  );
  if (song.groups.length + sections.length - shown.length > 120)
    return { error: "A song can have up to 120 parts." } as const;
  let at = 0;
  for (const [i, section] of sections.entries()) {
    const index = matched.get(i);
    const prior = index === undefined ? undefined : shown[index];
    const name = section.name || (i === 0 && !raw.trimStart().startsWith("[") ? prior?.name : undefined);
    if (!name || name.length > 80)
      return { error: "Add a heading such as [Verse 1] or [Chorus] above the lyrics." } as const;
    if (
      name !== prior?.name &&
      sections.some((part, n) => n !== i && part.name.toLowerCase() === name.toLowerCase())
    )
      return {
        error: "To repeat {{section}}, use Song order. For different lyrics, use a different heading.",
        section: name,
      } as const;
    if (!section.pages.length) return { error: "Enter lyrics under [{{section}}].", section: name } as const;
    const old = prior?.slides.filter(visible) ?? [];
    if (old.length > section.pages.length)
      return { error: "Keep a blank line between the saved slides in {{section}}.", section: name } as const;
    if (name !== prior?.name && shown.some((g) => g.name === name))
      return { error: "Keep the library lyrics in place. Use Song order to skip or repeat them." } as const;
    const slots = matchSlots(
      old.map((s) => textBox(s)?.text ?? ""),
      section.pages,
    );
    const slides: SongSlide[] = [];
    let from = 0;
    for (const [j, words] of section.pages.entries()) {
      const slot = slots.get(j);
      if (slot === undefined) {
        const page = blankLyric();
        added.push(page.id);
        slides.push(changeText(page, 0, words));
      } else if (prior) {
        const page = old[slot];
        const pos = prior.slides.indexOf(page, from);
        slides.push(...prior.slides.slice(from, pos), changeText(page, 0, words));
        from = pos + 1;
      }
    }
    if (prior) {
      slides.push(...prior.slides.slice(from));
      const pos = next.groups.indexOf(prior);
      const groups = [...next.groups];
      groups[pos] = { ...prior, name, slides };
      next = { ...next, groups };
      at = pos + 1;
    } else {
      const group: SongGroup = { id: uid(), name, slides };
      added.push(group.id);
      next = insertSection(next, at++, group);
    }
  }
  // The booth rebuilds from the last saved song. If the editor was opened
  // twice, append all unsaved parts in definition order, even if the last
  // one was typed above the first. Leave repeats and other maps untouched.
  if (earlierAdditions.length && added.length && next.selectedArrangement) {
    const pending = new Set([...earlierAdditions, ...added]);
    const parts = next.groups.map((g) => g.id).filter((id) => pending.has(id));
    if (parts.length > 1) {
      next = {
        ...next,
        arrangements: next.arrangements?.map((a) =>
          a.id === next.selectedArrangement
            ? { ...a, groups: [...a.groups.filter((id) => !pending.has(id)), ...parts] }
            : a,
        ),
      };
    }
  }
  return { song: next, added };
}
