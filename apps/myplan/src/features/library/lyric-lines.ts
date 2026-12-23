import type { Correction, Language, Song, SongGroup, SongSlide } from "@/services/api/routes";

export const languageNames = { id: "Indonesian", en: "English", zh: "Chinese" };
export const languages = Object.keys(languageNames) as Language[];
export type Counts = Record<string, number>;
const lines = (text: string) => text.replace(/\r\n?/g, "\n").replace(/\n$/, "").split("\n");
export function textBox(slide: SongSlide) {
  return slide.elements.length === 1 ? slide.elements[0].text : undefined;
}
export function columns(slide: SongSlide, counts: Counts = {}) {
  const pair = slide.lyricLanguages;
  if (!pair) return [];
  const values = [{ language: pair.source, text: textBox(slide)?.text ?? "" }, ...pair.translations];
  const main = values.findIndex((v) => v.language === pair.primary);
  if (main > 0) [values[0], values[main]] = [values[main], values[0]];
  const count = counts[slide.id] ?? Math.max(...values.map((v) => lines(v.text).length));
  return values.map((v) => {
    const rows = v.text.replace(/\r\n?/g, "\n").split("\n");
    return { ...v, rows: Array.from({ length: count }, (_, i) => rows[i] ?? "") };
  });
}
export function gap(group: SongGroup, counts: Counts) {
  return group.slides.some((slide) =>
    columns(slide, counts).some((col) => col.rows.some((row) => !row.trim())),
  );
}
export function lyricsText(song: Song, customOrder?: string[]) {
  const arrangement = song.arrangements?.find((a) => a.id === song.selectedArrangement);
  const groups = new Map(song.groups.map((group) => [group.id, group]));
  const order = customOrder?.length
    ? customOrder
    : arrangement?.groups.length
      ? arrangement.groups
      : [...groups.keys()];
  return order
    .flatMap((id) => {
      const group = groups.get(id);
      if (!group) return [];
      const text = group.slides.map((s) =>
        s.lyricLanguages
          ? columns(s)
              .map((c) => `${languageNames[c.language]}\n${c.text}`)
              .join("\n")
          : s.elements.map((e) => e.text?.text ?? "").join("\n"),
      );
      return [`${group.name}\n${text.join("\n\n")}`];
    })
    .join("\n\n");
}
export function content(song: Song) {
  // Compare the authored data, not the order of columns on screen. The
  // server reattaches booth-only styling when it applies these words.
  return JSON.stringify([
    song.name,
    song.library ?? "Song",
    song.selectedArrangement ?? "",
    song.arrangements?.map((a) => [a.id, a.name ?? "", a.groups]) ?? [],
    song.groups.map((group) => [
      group.id,
      group.name ?? "",
      group.slides.map((slide) => [
        slide.id,
        slide.enabled ?? true,
        slide.lyricLanguages?.source,
        slide.lyricLanguages?.primary,
        slide.lyricLanguages?.pairsPerSlide ?? 0,
        slide.lyricLanguages?.continuationOf ?? "",
        slide.lyricLanguages?.translations.map((t) => [t.language, t.text]),
        slide.elements.map((e) => e.text?.text ?? ""),
      ]),
    ]),
  ]);
}

export function replaceGroup(song: Song, group: SongGroup): Song {
  return { ...song, groups: song.groups.map((g) => (g.id === group.id ? group : g)) };
}
export function changeSlide(group: SongGroup, id: string, change: (s: SongSlide) => SongSlide) {
  return { ...group, slides: group.slides.map((slide) => (slide.id === id ? change(slide) : slide)) };
}
export function changeText(slide: SongSlide, index: number, text: string) {
  return {
    ...slide,
    elements: slide.elements.map((el, i) =>
      i === index && el.text ? { ...el, text: { ...el.text, text } } : el,
    ),
  };
}

// The booth reports byte offsets in UTF-8. Never apply a stale correction to
// another word. Shift all remaining offsets within the same text element.
export function applyCorrection(group: SongGroup, entries: Correction[], correction: Correction) {
  const { before, after, element = 0, at = 0, slideId } = correction;
  const box = group.slides.find((s) => s.id === slideId)?.elements[element]?.text;
  if (!box || at < 0) return;
  const encoder = new TextEncoder();
  const decoder = new TextDecoder();
  const bytes = encoder.encode(box.text);
  const width = encoder.encode(before).length;
  if (at + width > bytes.length || decoder.decode(bytes.slice(at, at + width)) !== before) return;
  const start = decoder.decode(bytes.slice(0, at));
  if (encoder.encode(start).length !== at) return;
  const text = start + after + decoder.decode(bytes.slice(at + width));
  const delta = encoder.encode(after).length - width;
  return {
    group: changeSlide(group, slideId, (s) => changeText(s, element, text)),
    entries: entries
      .filter((v) => v !== correction)
      .map((v) =>
        v.slideId === slideId && (v.element ?? 0) === element && (v.at ?? 0) >= at + width
          ? { ...v, at: (v.at ?? 0) + delta }
          : v,
      ),
  };
}

export function pairOptions(song: Song, counts: Counts) {
  const words = song.groups
    .flatMap((g) => g.slides)
    .filter((s) => s.lyricLanguages || textBox(s)?.text.trim());
  const pair = words.find((s) => s.lyricLanguages)?.lyricLanguages;
  const used = new Set(words.flatMap((s) => s.lyricLanguages?.translations.map((t) => t.language) ?? []));
  // Count each authored line once, even if it plays more than once.
  let total = 0,
    done = 0;
  const missing = new Set<string>();
  for (const group of song.groups) {
    for (const slide of group.slides) {
      const cols = columns(slide, counts);
      cols[0]?.rows.forEach((_, i) => {
        total++;
        if (cols.every((col) => col.rows[i].trim())) done++;
        else missing.add(group.id);
      });
    }
  }
  const incomplete = song.groups.find((g) => missing.has(g.id));
  const supported =
    !incomplete &&
    words.length > 0 &&
    used.size < 2 &&
    song.groups.every((g) => g.slides.every((s) => s.elements.length <= 1)) &&
    words.every(
      (s) =>
        lines(textBox(s)?.text ?? "").every((line) => line.trim()) &&
        (!s.lyricLanguages || s.lyricLanguages.source === pair?.source),
    );
  return {
    pair,
    incomplete,
    missing,
    done,
    total,
    supported,
    used,
    original: pair?.source ?? guess(words.map((s) => textBox(s)?.text).join("\n")),
  };
}
export function pairLines(song: Song, source: Language, target: Language) {
  const counts: Counts = {};
  const groups = song.groups.map((g) => ({
    ...g,
    slides: g.slides.map((slide) => {
      const box = textBox(slide);
      if (!box?.text.trim()) return slide;
      const rows = lines(box.text);
      counts[slide.id] = rows.length;
      const pair = slide.lyricLanguages ?? { source, primary: source, translations: [] };
      return {
        ...changeText(slide, 0, rows.join("\n")),
        lyricLanguages: {
          ...pair,
          translations: [...pair.translations, { language: target, text: "\n".repeat(rows.length - 1) }],
        },
      };
    }),
  }));
  return { counts, song: { ...song, groups } };
}

// Multi-line paste fills exactly the empty remaining cells of one section.
export function setLine(
  group: SongGroup,
  counts: Counts,
  slide: SongSlide,
  code: Language,
  row: number,
  value: string,
) {
  const cells = group.slides
    .slice(group.slides.indexOf(slide))
    .flatMap((s) => {
      const col = columns(s, counts).find((c) => c.language === code);
      return col?.rows.map((text, i) => ({ s, col, text, i })) ?? [];
    })
    .slice(row);
  const multi = /[\r\n]/.test(value);
  const incoming = multi ? lines(value).filter((v) => v.trim()) : [value];
  if (
    !cells.length ||
    !incoming.length ||
    (multi &&
      ((incoming.length > 1 && incoming.length !== cells.length) ||
        cells.slice(0, incoming.length).some((c) => c.text.trim())))
  )
    return;
  const edited = new Map<string, string[]>();
  incoming.forEach((text, n) => {
    const { col, s, i } = cells[n];
    col.rows[i] = text;
    edited.set(s.id, col.rows);
  });
  return {
    ...group,
    slides: group.slides.map((s) => {
      const rows = edited.get(s.id),
        pair = s.lyricLanguages;
      if (!rows || !pair) return s;
      const text = rows.join("\n");
      if (pair.source === code) return changeText(s, 0, text);
      return {
        ...s,
        lyricLanguages: {
          ...pair,
          translations: pair.translations.map((t) => (t.language === code ? { ...t, text } : t)),
        },
      };
    }),
  };
}
// Same conservative guesses as the operator's editor. PIC can correct the suggestion.
export function guess(text: string): Language {
  const words = new Set(text.toLowerCase().match(/[a-z]+/g) ?? []);
  const han = (text.match(/[\u3400-\u9fff]/g) ?? []).length;
  if (han >= 2 && han >= words.size) return "zh";
  const en =
    "i you in the we your god love through and of praise my is our lord light with every for all holy me are to grace will jesus amazing worship great how be name sing blessed savior king faith hope mercy forever way truth spirit come father heart".split(
      " ",
    );
  const id =
    "aku kau di kita kami tuhan yesus yang ku dan kasih nama dari bagi segala hati engkau dalam selalu baris doa puji bapa kuasa setiap ini satu".split(
      " ",
    );
  const english = [...words].filter((w) => en.includes(w)).length;
  const indonesian = [...words].filter(
    (w) => id.includes(w) || (w.length > 3 && /(ku|mu|nya)$/.test(w)),
  ).length;
  return english >= 2 && english > indonesian * 2 ? "en" : "id";
}
