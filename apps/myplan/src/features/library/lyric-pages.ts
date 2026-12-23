import type { Language, LibrarySlides, Song, SongGroup, SongSlide } from "@/services/api/routes";
import { uid } from "@/services/sync/keys";
import { type Counts, changeText, columns, textBox } from "./lyric-lines";

export function draftSlides(song: Song, counts: Counts): LibrarySlides {
  const pages = song.groups.flatMap((g) => g.slides);
  let start = 0;
  return {
    title: song.name,
    revision: "0",
    screens: [],
    arrangements: song.arrangements ?? [],
    selectedArrangement: song.selectedArrangement ?? "",
    slideIds: pages.map((s) => s.id),
    groups: song.groups.map((g) => {
      const group = { id: g.id, name: g.name, start, count: g.slides.length };
      start += group.count;
      return group;
    }),
    slides: song.groups.flatMap((g) =>
      g.slides.map((s) => {
        const cols = columns(s, counts);
        const text = cols.length
          ? cols[0].rows
              .flatMap((_, n) =>
                cols.map((col, i) => {
                  const word = col.rows[n].trim();
                  if (!word) return "…";
                  return i && !/^(\(.*\)|（.*）)$/.test(word) ? `(${word})` : word;
                }),
              )
              .join("\n")
          : s.elements.map((e) => e.text?.text).join("\n");
        return { section: g.name, text, enabled: s.enabled };
      }),
    ),
  };
}

export function slideLines(slide: SongSlide) {
  return textBox(slide)?.text.replace(/\r\n?/g, "\n").trimEnd().split("\n") ?? [];
}
// The gateway checks this declaration against the exact saved revision.
// Only saved IDs are included, in library order, never a draft-only cut.
export function mergedSlideIds(before: Song, after: Song, deleted: string[] = []) {
  const kept = new Set(after.groups.flatMap((g) => g.slides.map((s) => s.id)));
  for (const id of deleted) kept.add(id);
  return before.groups.flatMap((g) => g.slides.filter((s) => !kept.has(s.id)).map((s) => s.id));
}

export function removeLyricSlide(group: SongGroup, index: number): SongGroup {
  const removed = group.slides[index];
  if (!removed) return group;
  // Removing a bilingual root makes its first surviving continuation the root.
  let root = removed.lyricLanguages?.continuationOf;
  const slides = group.slides
    .filter((_, n) => n !== index)
    .map((slide) => {
      const pair = slide.lyricLanguages;
      if (pair?.continuationOf !== removed.id) return slide;
      const next = { ...pair };
      if (root) next.continuationOf = root;
      else {
        delete next.continuationOf;
        root = slide.id;
      }
      return { ...slide, lyricLanguages: next };
    });
  return { ...group, slides };
}

// A merged slide represents each saved cue until the next surviving one.
// Removing it must declare the entire block, never attach it to a new neighbor.
export function savedBlock(group: SongGroup, slide: SongSlide, original?: SongGroup) {
  if (!original) return [];
  const start = original.slides.findIndex((s) => s.id === slide.id);
  if (start < 0) return [];
  const kept = new Set(group.slides.map((s) => s.id));
  let end = start + 1;
  while (end < original.slides.length && !kept.has(original.slides[end].id)) end++;
  return original.slides.slice(start, end).map((s) => s.id);
}

// A break moves the entire row. The caller exposes this only for new
// slides with complete pairs, never for the booth's saved bilingual cues.
export function canMerge(first: SongSlide, second?: SongSlide) {
  if (!second || !textBox(first)?.text.trim() || !textBox(second)?.text.trim()) return false;
  if ((first.enabled ?? true) !== (second.enabled ?? true)) return false;
  const pair = first.lyricLanguages,
    next = second.lyricLanguages;
  if (!pair || !next) return !pair && !next;
  return (
    pair.source === next.source &&
    pair.translations.length === next.translations.length &&
    pair.translations.every((t) => next.translations.some((u) => t.language === u.language)) &&
    slideLines(first).length + slideLines(second).length <= (pair.pairsPerSlide || 2)
  );
}
export function breakAt(group: SongGroup, index: number, line: number, original?: SongGroup) {
  const first = group.slides[index],
    second = group.slides[index + 1];
  if (!first || !textBox(first) || (original && first.lyricLanguages)) return group;
  const rows = slideLines(first);
  const slides = group.slides.slice();
  if (!rows.length) return group;
  const pair = first.lyricLanguages;
  const root = pair?.continuationOf || first.id;
  const savedAt = original?.slides.findIndex((s) => s.id === first.id) ?? -1;
  if (line === 0) {
    if (!canMerge(first, second)) return group;
    // If a newly inserted fragment meets an existing cue, keep the booth ID.
    const keepRight = savedAt < 0 && original?.slides.some((s) => s.id === second.id);
    const merged = changeText(keepRight ? second : first, 0, [...rows, ...slideLines(second)].join("\n"));
    if (pair) {
      merged.lyricLanguages = {
        ...pair,
        translations: pair.translations.map((t) => ({
          ...t,
          text: [
            t.text,
            second.lyricLanguages?.translations.find((u) => u.language === t.language)?.text,
          ].join("\n"),
        })),
      };
      for (let n = index + 2; n < slides.length; n++) {
        const other = slides[n].lyricLanguages;
        if (other?.continuationOf === second.id)
          slides[n] = { ...slides[n], lyricLanguages: { ...other, continuationOf: root } };
      }
    }
    slides.splice(index, 2, merged);
  } else {
    if (
      line < 1 ||
      line >= rows.length ||
      !rows.slice(0, line).join("").trim() ||
      !rows.slice(line).join("").trim()
    )
      return group;
    // A manual cut starts a new authored slide. Desktop rejoins automatic
    // continuations on open, so later pages must follow the new root.
    // Recutting a merged lyric restores its original cue instead of creating
    // a substitute. A cut inside an intact slide always creates a new ID.
    const prior = savedAt >= 0 ? original?.slides[savedAt + 1] : undefined;
    const reuse =
      prior && !slides.some((s) => s.id === prior.id) && textBox(prior) && !prior.lyricLanguages
        ? prior
        : undefined;
    const nextId = reuse?.id ?? uid();
    function part(start: number, end: number) {
      const slide = changeText(start && reuse ? reuse : first, 0, rows.slice(start, end).join("\n"));
      if (pair) {
        slide.lyricLanguages = {
          ...pair,
          translations: pair.translations.map((t) => ({
            ...t,
            text: t.text.split(/\r?\n/).slice(start, end).join("\n"),
          })),
        };
        if (start) delete slide.lyricLanguages.continuationOf;
      }
      return slide;
    }
    for (let n = index + 1; n < slides.length; n++) {
      const other = slides[n].lyricLanguages;
      if (other?.continuationOf !== root) break;
      slides[n] = { ...slides[n], lyricLanguages: { ...other, continuationOf: nextId } };
    }
    slides.splice(index, 1, part(0, line), { ...part(line, rows.length), id: nextId });
  }
  return { ...group, slides };
}

// Only a new song can acquire new cues. Stored songs keep the operator's IDs,
// continuation links, style, roles, and cue boundaries.
export function dividePairs(song: Song, primary: Language, limit: number) {
  const counts: Counts = {};
  const groups = song.groups.map((g) => ({
    ...g,
    slides: g.slides.flatMap((s): SongSlide[] => {
      const pair = s.lyricLanguages;
      if (!pair) return [s];
      const rows = slideLines(s);
      const pages: SongSlide[] = [];
      for (let i = 0; i < rows.length; i += limit || rows.length) {
        const id = i ? uid() : s.id;
        const n = limit ? Math.min(limit, rows.length - i) : rows.length;
        counts[id] = n;
        pages.push({
          ...changeText(s, 0, rows.slice(i, i + n).join("\n")),
          id,
          lyricLanguages: {
            ...pair,
            primary,
            ...(limit ? { pairsPerSlide: limit } : {}),
            ...(i ? { continuationOf: s.id } : {}),
            translations: pair.translations.map((t) => ({
              ...t,
              text: t.text
                .split("\n")
                .slice(i, i + n)
                .join("\n"),
            })),
          },
        });
      }
      return pages;
    }),
  }));
  return { song: { ...song, groups }, counts };
}

export function blankLyric(pair?: SongSlide["lyricLanguages"]): SongSlide {
  return {
    id: uid(),
    enabled: true,
    elements: [{ text: { text: "" } }],
    ...(pair && {
      lyricLanguages: {
        source: pair.source,
        primary: pair.primary,
        ...(pair.pairsPerSlide && { pairsPerSlide: pair.pairsPerSlide }),
        translations: pair.translations.map(({ language }) => ({ language, text: "" })),
      },
    }),
  };
}

export function appendLyric(group: SongGroup, page: SongSlide): SongGroup {
  // A final blackout or cue with no editable layer stays at the end.
  const slides = [...group.slides];
  let pos = slides.length;
  while (pos && !slides[pos - 1].elements.length) pos--;
  slides.splice(pos, 0, page);
  return { ...group, slides };
}

// Match ui/lib/edit/lyrics.dart rebuild. A part may be defined anywhere in
// the text. Only the selected library arrangement gains it, once at the end.
// The card's groupOrder is managed independently in the Order tab.
export function insertSection(song: Song, at: number, section: SongGroup): Song {
  const groups = [...song.groups];
  groups.splice(at, 0, section);
  return {
    ...song,
    groups,
    arrangements: song.arrangements?.map((a) =>
      a.id === song.selectedArrangement ? { ...a, groups: [...a.groups, section.id] } : a,
    ),
  };
}

export function nextSectionName(groups: SongGroup[], kind: string) {
  const key = kind.toLowerCase().replaceAll("-", "");
  let latest = 0;
  for (const group of groups) {
    const [, base, number] =
      group.name
        .trim()
        .toLowerCase()
        .replace(/[ -]/g, "")
        .match(/^([a-z]+)(\d*)$/) ?? [];
    if (base === key) latest = Math.max(latest, Number(number) || 1);
  }
  return latest ? [kind, latest + 1].join(" ") : kind;
}

// The same opening can disguise a shortened chorus. Use the complete
// source lines, not the name alone or a coincidental first line.
export function shortParts(groups: SongGroup[]) {
  const parts = groups.map((group) => ({
    id: group.id,
    kind: group.name
      .trim()
      .toLowerCase()
      .replace(/\s*\d+$/, ""),
    lines: group.slides.flatMap((s) =>
      s.elements.flatMap(
        (e) =>
          e.text?.text
            .split(/\r?\n/)
            .map((l) => l.trim())
            .filter(Boolean) ?? [],
      ),
    ),
  }));
  return new Set(
    parts
      .filter(
        (a) =>
          a.lines.length &&
          parts.some(
            (b) =>
              a.kind === b.kind &&
              b.lines.length > a.lines.length &&
              a.lines.every((l, i) => b.lines[i] === l),
          ),
      )
      .map((a) => a.id),
  );
}
