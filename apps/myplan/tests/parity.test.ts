import { guess, languageNames, recognised, songLanguages } from "@/features/library/lyric-lines";
import {
  appendLyric,
  breakAt,
  insertSection,
  mergedSlideIds,
  removeLyricSlide,
} from "@/features/library/lyric-pages";
import { finishTime } from "@/features/rundowns/finish-time";
import { details, items, itemType, playbackSections, titleOf } from "@/features/rundowns/model";
import indonesian from "@/i18n/id.json";
import type { LibrarySlides, PlanDoc, Song, SongGroup, SongSlide } from "@/services/api/routes";
import { replaceBody, untitled, validDraft } from "@/services/sync/draft-body";
import shared from "../../../contracts/myplan/languages.json";
import additions from "../../../contracts/myplan/lyric-additions.json";
import merge from "../../../contracts/myplan/lyric-merge.json";
import song from "../../../contracts/myplan/lyrics.json";
import example from "../../../contracts/myplan/rundown.json";

jest.mock("expo-crypto", () => ({ randomUUID: () => "00000000-0000-4000-8000-000000000001" }));

const doc = example as PlanDoc;

it("reopens and submits the whole operator document with only the PIC changes", () => {
  const draft: PlanDoc = JSON.parse(JSON.stringify(doc));
  const [welcome, singing, reading] = items(draft);
  expect(titleOf(welcome, [])).toBe("Salam");
  expect(details(draft)).toMatchObject({ elapsed: 382, missing: 0, target: 1440 });
  const visit = {
    document: doc.id,
    revision: doc.revision,
    segment: "intro",
    item: singing.id,
    run: 1,
    second: 86280,
    elapsed: 0,
    estimate: null,
    skipped: [],
  };
  expect(finishTime(draft, visit)).toMatchObject({ end: 86662, diff: 4, next: { id: "team" } });
  expect(finishTime(draft, { ...visit, second: 43080 })?.diff).toBe(724);
  singing.operatorNote = "Dari PIC";
  singing.sungLanguage = "es";
  reading.liturgyText = "Naskah PIC\nAmin";
  const talk = items(draft).find((i) => i.id === "deck");
  expect([talk?.speaker, talk?.topic]).toEqual(["Pdt. Yohanes", "Hidup dalam kasih"]);
  if (talk) talk.topic = "Kasih yang memulihkan";
  const guest = items(draft).find((i) => i.id === "guest");
  expect(guest && [titleOf(guest, []), itemType(guest, [])]).toEqual(["Laptop pembicara", "laptop"]);
  if (guest) guest.laptop = "Laptop Ibu Maria";
  draft.targetEndMinute = null;
  const record = { tab: "rundowns" as const, draft, base: doc, epoch: "test" };
  expect(validDraft(record)).toBe(true);
  const sent = JSON.parse(JSON.stringify(replaceBody(record)));
  const expected = JSON.parse(JSON.stringify(example));
  expected.segments[0].items[1].operatorNote = "Dari PIC";
  expected.segments[0].items[1].sungLanguage = "es";
  expected.segments[0].items[2].liturgyText = "Naskah PIC\nAmin";
  expected.segments[2].items[3].topic = "Kasih yang memulihkan";
  expected.segments[2].items[4].laptop = "Laptop Ibu Maria";
  expected.targetEndMinute = null;
  expect(sent.edit).toEqual({ id: doc.id, baseRevision: "1", replace: expected });
  expect(welcome.placement?.slideIndex).toBe(0);
  welcome.placeholder = "";
  expect(untitled(doc, draft)).toBe(true);
  expect(untitled(draft, draft)).toBe(false);
});

it("keeps the first slide and declares only the saved ID consumed by a merge", () => {
  const before = merge.before as Song;
  const after = { ...before, groups: [breakAt(before.groups[0], 0, 0)] };
  expect(after).toEqual(merge.after);
  expect(mergedSlideIds(before, after)).toEqual(merge.mergedSlideIds);
  const split = { ...before, groups: [breakAt(before.groups[0], 0, 1)] };
  const slides = split.groups[0].slides;
  expect(slides[1].id).not.toBe(slides[0].id);
  expect(slides.map((s, i) => (i === 1 ? { ...s, id: "inserted" } : s))).toEqual(merge.splitSlides);
  expect(mergedSlideIds(before, split)).toEqual([]);
  expect(breakAt(split.groups[0], 0, 0)).toEqual(before.groups[0]);
});

it("keeps deletion and merge intent distinct for the same saved slide IDs", () => {
  const before = merge.before as Song;
  const after = { ...before, groups: [removeLyricSlide(before.groups[0], 0)] };
  expect(after.groups[0].slides).toEqual(before.groups[0].slides.slice(1));
  expect(mergedSlideIds(before, after, merge.deletedSlideIds)).toEqual([]);
  expect(mergedSlideIds(before, after)).toEqual(merge.deletedSlideIds);
});

it("inserts a section once and keeps the saved repeat order for both editors", () => {
  const draft: Song = JSON.parse(JSON.stringify(song));
  draft.groups[0] = appendLyric(draft.groups[0], additions.slide as SongSlide);
  const grown = insertSection(draft, 1, additions.section as SongGroup);
  const order = grown.arrangements?.find((a) => a.id === grown.selectedArrangement)?.groups;
  expect(order).toEqual(additions.order);
  expect(order?.flatMap((id) => grown.groups.find((g) => g.id === id)?.slides.map((s) => s.id))).toEqual(
    additions.playback,
  );
});

it("uses the same custom order and authored indices as myPresenter", () => {
  const slides = song.groups.flatMap((g) => g.slides.map((s) => ({ ...s, text: "", section: g.name })));
  const source = {
    ...song,
    title: song.name,
    revision: "1",
    screens: [],
    slides,
    slideIds: slides.map((s) => s.id),
    groups: song.groups.map((g) => ({
      id: g.id,
      name: g.name,
      start: slides.findIndex((s) => s.id === g.slides[0].id),
      count: g.slides.length,
    })),
  };
  const order = playbackSections(source, items(doc)[1].presentation);
  expect(order.flatMap((g) => g.slides.map((s) => source.slideIds[s.index]))).toEqual([
    "c1",
    "blank",
    "v1",
    "v2",
    "c1",
    "blank",
  ]);
  slides[0].enabled = false;
  expect(playbackSections(source).flatMap((g) => g.slides.map((s) => s.index))).toEqual([1, 2, 3, 1]);
});

it("offers and recognises the same song languages as myPresenter", () => {
  expect(languageNames).toEqual(Object.fromEntries(shared.languages.map((l) => [l.code, l.en])));
  for (const l of shared.languages) expect(indonesian[l.en as keyof typeof indonesian]).toBe(l.id);
  for (const { text, code } of shared.guesses) expect([text, recognised(text)]).toEqual([text, code]);
  expect(songLanguages(90)).toEqual(["id", "en", "zh"]);
  expect([guess("거룩 거룩 거룩", 90), guess("거룩 거룩 거룩", 91)]).toEqual(["id", "ko"]);
});

it("preserves Unicode verse cuts across source pages before the next section", () => {
  const source: LibrarySlides = {
    title: "Yoh",
    revision: "1",
    screens: [],
    arrangements: [],
    selectedArrangement: "",
    slideIds: ["first", "more", "next"],
    groups: [
      { id: "a", name: "A", start: 0, count: 2 },
      { id: "b", name: "B", start: 2, count: 1 },
    ],
    slides: ["開頭", "文字", "next"].map((verse, index) => ({
      section: index < 2 ? "A" : "B",
      text: verse,
      verse,
      reference: "Yoh",
    })),
  };
  const order = playbackSections(source, {
    name: "Yoh",
    slideRange: { verses: [{ firstSlideId: "first", sourceSlides: 2, afterCharacters: [1, 3] }] },
  });
  expect(order.flatMap((g) => g.slides.map((s) => [s.index, s.text]))).toEqual([
    [0, "開\nYoh"],
    [1, "頭文\nYoh"],
    [2, "字\nYoh"],
    [3, "next"],
  ]);
});
