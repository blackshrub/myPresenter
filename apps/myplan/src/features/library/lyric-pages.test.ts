import type { Song } from "@/services/api/routes";
import { content, pairLines } from "./lyric-lines";
import {
  appendLyric,
  blankLyric,
  breakAt,
  dividePairs,
  draftSlides,
  mergedSlideIds,
  nextSectionName,
  removeLyricSlide,
  savedBlock,
  shortParts,
} from "./lyric-pages";
import { applyLyrics, fullLyrics } from "./lyric-text";

jest.mock("@/services/sync/keys", () => {
  let id = 0;
  return { uid: () => `cue-${++id}` };
});

const song: Song = {
  id: "song",
  name: "Pagi",
  groups: [
    {
      id: "v",
      name: "Verse",
      slides: [{ id: "a", enabled: true, elements: [{ text: { text: "Satu\nDua\nTiga" } }] }],
    },
  ],
};

it("keeps a manual break when desktop regroups the automatic continuations", () => {
  const paired = pairLines(song, "id", "en").song;
  const pair = paired.groups[0].slides[0].lyricLanguages;
  if (!pair) throw Error("Missing translation");
  pair.translations[0].text = "One\nTwo\nThree";
  const pages = dividePairs(paired, "id", 2).song;
  const split = breakAt(pages.groups[0], 0, 1);
  const [a, b, c] = split.slides;
  expect(a.lyricLanguages?.continuationOf).toBeUndefined();
  expect(b.lyricLanguages?.continuationOf).toBeUndefined();
  expect(c.lyricLanguages?.continuationOf).toBe(b.id);
  expect(c.id).toBe(pages.groups[0].slides[1].id);
  expect(draftSlides({ ...song, groups: [split] }, {}).slides.map((s) => s.text)).toEqual([
    "Satu\n(One)",
    "Dua\n(Two)",
    "Tiga\n(Three)",
  ]);
  const merged = breakAt(split, 0, 0);
  expect(content({ ...pages, groups: [merged] })).toBe(content(pages));
  const original = content(pages);
  const continuation = pages.groups[0].slides[1].lyricLanguages;
  if (continuation) delete continuation.continuationOf;
  expect(content(pages)).not.toBe(original);
});

it("merges saved slides, restores their IDs on recut and splits inside either slide", () => {
  const original = breakAt(song.groups[0], 0, 2);
  const saved = { ...song, groups: [original] };
  const joined = breakAt(original, 0, 0, original);
  expect(joined.slides).toEqual(song.groups[0].slides);
  expect(mergedSlideIds(saved, { ...song, groups: [joined] })).toEqual([original.slides[1].id]);
  expect(breakAt(joined, 0, 2, original)).toEqual(original);
  const moved = breakAt(joined, 0, 1, original);
  expect(moved.slides.map((s) => s.id)).toEqual(original.slides.map((s) => s.id));
  expect(moved.slides.map((s) => s.elements[0].text?.text)).toEqual(["Satu", "Dua\nTiga"]);
  const split = breakAt(original, 0, 1, original);
  expect(split.slides).toHaveLength(3);
  expect(split.slides[2]).toBe(original.slides[1]);
  expect(mergedSlideIds(saved, { ...song, groups: [split] })).toEqual([]);
  expect(breakAt(split, 0, 0, original)).toEqual(original);
  expect(breakAt(split, 1, 0, original)).toEqual(moved);
  const paired = pairLines(saved, "id", "en").song.groups[0];
  expect(breakAt(paired, 0, 0, paired)).toBe(paired);
  const black = { ...original, slides: [original.slides[0], { id: "black", elements: [] }] };
  expect(breakAt(black, 0, 0, black)).toBe(black);
  original.slides[1].enabled = false;
  expect(breakAt(original, 0, 0, original)).toBe(original);
});

it("keeps cue IDs, blackouts, repeats and unused arrangements when the full text gains lyrics", () => {
  const group = breakAt(song.groups[0], 0, 2);
  const blank = { id: "black", elements: [] };
  const initial: Song = {
    ...song,
    groups: [{ ...group, slides: [...group.slides, blank] }],
    selectedArrangement: "morning",
    arrangements: [
      { id: "morning", name: "Sunday", groups: ["v", "v"] },
      { id: "alt", name: "Evening", groups: ["v"] },
    ],
  };
  const before = content(initial);
  const text = "[Verse]\nSatu\nDua\n\nBaru\n\nTiga\n\n[Pre-Chorus]\nEmpat";
  const result = applyLyrics(initial, text);
  if (!result.song) throw Error(result.error);
  const next = result.song;
  expect(fullLyrics(next)).toBe(text);
  expect(next.groups[0].slides[0].id).toBe(group.slides[0].id);
  expect(next.groups[0].slides[2].id).toBe(group.slides[1].id);
  expect(next.groups[0].slides[3]).toBe(blank);
  expect(next.arrangements?.[0].groups).toEqual(["v", "v", next.groups[1].id]);
  expect(next.arrangements?.[1].groups).toEqual(["v"]);
  expect(applyLyrics(initial, `${text}\n\n[Verse]\nSatu`).error).toBeTruthy();
  expect(content(initial)).toBe(before);
  expect(applyLyrics(initial, "[Verse]\nSatu").error).toBeTruthy();
  expect(applyLyrics(initial, `${text}\n\n[Bridge]`).error).toBeTruthy();
  expect(applyLyrics(next, text).song).toEqual(next);
  const again = applyLyrics(next, `[Intro]\nAwal\n\n${text}`, result.added).song;
  expect(again?.arrangements?.[0].groups).toEqual(["v", "v", again?.groups[0].id, next.groups[1].id]);
  expect(again?.arrangements?.[1].groups).toEqual(["v"]);
});
it("appends translated slides before the blackout without copying words or continuation links", () => {
  const paired = pairLines(song, "id", "en").song;
  const pair = paired.groups[0].slides[0].lyricLanguages;
  if (!pair) throw Error("Missing translation");
  const page = blankLyric({ ...pair, continuationOf: "old", pairsPerSlide: 2 });
  expect(page.lyricLanguages).toEqual({
    source: "id",
    primary: "id",
    pairsPerSlide: 2,
    translations: [{ language: "en", text: "" }],
  });
  const group = appendLyric(
    { ...paired.groups[0], slides: [...paired.groups[0].slides, { id: "end", elements: [] }] },
    page,
  );
  expect(group.slides.map((p) => p.id)).toEqual(["a", page.id, "end"]);
  expect(fullLyrics(paired)).toBeUndefined();
  expect(nextSectionName([{ ...group, name: "PreChorus 2" }], "Pre-Chorus")).toBe("Pre-Chorus 3");
});

it("distinguishes a shorter chorus from a duplicate, a new ending or a different part", () => {
  const part = (id: string, name: string, text: string) => ({
    id,
    name,
    slides: [{ id, elements: [{ text: { text } }] }],
  });
  const groups = [
    part("c", "Chorus", "Pagi\nSiang\nMalam"),
    part("c2", "Chorus 2", "Pagi\nSiang"),
    part("b", "Bridge", "Pagi\nSiang"),
    part("c3", "Chorus 3", "Pagi\nSore"),
    part("c4", "Chorus 4", "Pagi\nSiang\nMalam"),
  ];
  expect([...shortParts(groups)]).toEqual(["c2"]);
});

it("distinguishes removing a saved slide from a join, including a joined block", () => {
  const original = breakAt(breakAt(song.groups[0], 0, 1), 1, 1);
  const before = { ...song, groups: [original] };
  const joined = breakAt(original, 1, 0, original);
  const deleted = savedBlock(joined, joined.slides[1], original);
  expect(deleted).toEqual(original.slides.slice(1).map((s) => s.id));
  const after = { ...song, groups: [removeLyricSlide(joined, 1)] };
  expect(mergedSlideIds(before, after, deleted)).toEqual([]);
  expect(mergedSlideIds(before, after, deleted.slice(1))).toEqual([deleted[0]]);
  expect(original.slides).toHaveLength(3);
  expect(removeLyricSlide(original, 0).slides).toEqual(original.slides.slice(1));
});
it("keeps every remaining translation attached after removing an automatic root", () => {
  const paired = pairLines(song, "id", "en").song;
  const pair = paired.groups[0].slides[0].lyricLanguages;
  if (!pair) throw Error("Missing translation");
  pair.translations[0].text = "One\nTwo\nThree";
  const group = dividePairs(paired, "id", 1).song.groups[0];
  const [a, b] = removeLyricSlide(group, 0).slides;
  expect(a.lyricLanguages?.continuationOf).toBeUndefined();
  expect(b.lyricLanguages?.continuationOf).toBe(a.id);
  expect(a.lyricLanguages?.translations[0].text).toBe("Two");
  expect(group.slides[1].lyricLanguages?.continuationOf).toBe(group.slides[0].id);
});
