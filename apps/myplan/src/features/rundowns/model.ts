import { locale, t } from "@/i18n";
import type {
  Item,
  Kind,
  LibrarySlides,
  PlanDoc,
  Presentation,
  Snapshot,
  VerseBreaks,
} from "@/services/api/routes";
export function canReadSlides(data: Snapshot, id?: string) {
  return !!id && (data.confirmed || data.presentations.some((p) => p.id === id && p.savedSlides));
}
export function canSearchBible(data: Snapshot) {
  return data.confirmed ? data.features.includes("scripture") : !!data.serverScripture;
}
export function canvaStatus(data: Snapshot, id?: string) {
  if (!id?.startsWith("canva-")) return;
  return data.presentations.some((p) => p.id === id && !p.syncing)
    ? t("Saved in myPresenter")
    : data.confirmed
      ? t("Syncing")
      : t("Waiting for the booth");
}
export type Tab = "rundowns" | "templates";
// The editor, previews and printouts use the booth's playing_order precedence.
// Deleted groups are skipped. If no custom group survives, use the named order.
export function playbackOrder(doc: LibrarySlides, link?: Item["presentation"]) {
  const byId = new Map(doc.groups.map((group) => [group.id, group]));
  const lookup = (ids?: string[]) => (ids ?? []).flatMap((id) => byId.get(id) ?? []);
  const boothOrder = doc.arrangements.find((a) => a.id === link?.arrangement);
  const fallback = boothOrder ?? doc.arrangements.find((a) => a.id === doc.selectedArrangement);
  const custom = lookup(link?.groupOrder);
  const groups = custom.length ? custom : fallback ? lookup(fallback.groups) : doc.groups;
  const missing =
    (link?.groupOrder?.length ?? 0) > custom.length ||
    (!custom.length && !!fallback && fallback.groups.length > groups.length);
  return { groups, boothOrder, missing };
}

// The offline text view must use the same Unicode scalar offsets as engine::bible::paginate.
// Keep indices in the repaginated source, before applying a repeated arrangement.
function versePages(doc: LibrarySlides, rules: VerseBreaks[]): LibrarySlides | undefined {
  const remaining = new Map(rules.map((rule) => [rule.firstSlideId, rule]));
  const slides: LibrarySlides["slides"] = [];
  const groups: LibrarySlides["groups"] = [];
  const slideIds: string[] = [];
  const cjk = /[\u3400-\u9fff。！？，；、：]/u;
  for (const group of doc.groups) {
    const start = slides.length;
    const end = group.start + group.count;
    for (let i = group.start; i < end; i++) {
      const first = doc.slides[i];
      const id = doc.slideIds[i];
      const rule = remaining.get(id);
      if (!rule) {
        slides.push(first);
        slideIds.push(id);
        continue;
      }
      remaining.delete(id);
      if (!first.verse || !first.reference || i + rule.sourceSlides > end) return;
      let body = first.verse.trim();
      for (let j = 1; j < rule.sourceSlides; j++) {
        const more = doc.slides[++i];
        if (!more.verse || more.reference !== first.reference || more.enabled !== first.enabled) return;
        const text = more.verse.trim();
        body += (cjk.test(body.slice(-1)) && cjk.test(text[0]) ? "" : " ") + text;
      }
      const chars = Array.from(body);
      let from = 0;
      for (const [page, to] of [...(rule.afterCharacters ?? []), chars.length].entries()) {
        const verse = chars.slice(from, to).join("").trim();
        if (!verse || to > chars.length) return;
        slides.push({ ...first, verse, text: [verse, first.reference].join("\n") });
        slideIds.push(page ? `${id}~page-${page + 1}` : id);
        from = to;
      }
    }
    groups.push({ ...group, start, count: slides.length - start });
  }
  if (!remaining.size) return { ...doc, slides, groups, slideIds };
}

// Keep authored indices so repeated sections request the same source image.
export function playbackSections(doc: LibrarySlides, link?: Item["presentation"]) {
  if (link?.slideRange?.verses?.length) {
    const pages = versePages(doc, link.slideRange.verses);
    if (!pages) return [];
    doc = pages;
  }
  const { groups } = playbackOrder(doc, link);
  const slides = doc.slides.map((slide, index) => ({ ...slide, index }));
  let sections = groups.map((g) => ({ name: g.name, slides: slides.slice(g.start, g.start + g.count) }));
  const range = link?.slideRange;
  if (range?.slideOrder?.length) {
    // Mirror the booth: order the source IDs first, then apply inclusive bounds.
    const rank = new Map(range.slideOrder.map((id, i) => [id, i]));
    const offset = (index: number) => rank.get(doc.slideIds[index]) ?? rank.size;
    const ordered = sections
      .flatMap((group) => group.slides)
      .sort((a, b) => offset(a.index) - offset(b.index));
    sections = [];
    for (const slide of ordered) {
      const group = sections.at(-1);
      if (group?.name === slide.section) group.slides.push(slide);
      else sections.push({ name: slide.section, slides: [slide] });
    }
  }
  if (!range)
    return sections
      .map((group) => ({ ...group, slides: group.slides.filter((s) => s.enabled !== false) }))
      .filter((group) => group.slides.length);
  const ids = sections.flatMap((g) => g.slides.map((slide) => doc.slideIds[slide.index]));
  const start = range.firstSlideId ? ids.indexOf(range.firstSlideId) : 0;
  const end = range.lastSlideId ? ids.lastIndexOf(range.lastSlideId) + 1 : ids.length;
  if (start < 0 || end <= start) return [];
  let pos = 0;
  return sections
    .map((g) => ({
      name: g.name,
      slides: g.slides.filter((slide) => {
        const i = pos++;
        return i >= start && i < end && slide.enabled !== false;
      }),
    }))
    .filter((group) => group.slides.length);
}
export function today() {
  return new Date(Date.now() + 7 * 3600000).toISOString().slice(0, 10);
}
// The booth protocol uses seconds. Only the planning controls enter whole minutes.
export function parseDuration(text: string) {
  const value = text.trim();
  if (!value) return null;
  const minutes = Number(value);
  return /^\d{1,4}$/.test(value) && minutes >= 1 && minutes <= 1440 ? minutes * 60 : Number.NaN;
}

// Keep exact legacy timings for playback. Opening a field never rewrites them.
export function minuteValue(seconds: number | null | undefined) {
  if (seconds == null) return "";
  if (seconds > 0 && seconds < 60) return "<1";
  return (seconds % 60 ? "≈" : "") + Math.round(seconds / 60);
}
export function duration(seconds: number | null | undefined) {
  return seconds == null ? "—" : t("{{minutes}} min", { minutes: minuteValue(seconds) });
}

// Recover old whole-minute form checkpoints, never reinterpret a pasted colon as digits.
export function restoredMinutes(value: string) {
  return value.replace(/^(\d{1,4}):00$/, "$1");
}
export function durationError() {
  return t("Use whole minutes (1–1440).");
}

export function kind(tab: Tab): Kind {
  return tab === "templates" ? "editTemplate" : "editRundown";
}
export function locked(item: Item) {
  return item.level === 1 || item.level === "ITEM_LEVEL_TEMPLATE";
}
export function items(doc: PlanDoc) {
  return (doc.segments ?? []).flatMap((s) => s.items ?? []);
}
export function titleOf(i: Item, library: Presentation[]) {
  return (
    i.planningTitle?.trim() ||
    library.find((p) => p.id === i.presentation?.presentationId)?.name ||
    i.presentation?.name ||
    i.media?.name ||
    i.placeholder ||
    i.laptop ||
    i.cue ||
    i.stageNote ||
    t("Untitled card")
  );
}
export const categories = [
  { id: "Liturgi", label: "Liturgy", hint: "Call to worship, prayers, litanies", icon: "liturgy" },
  { id: "Song", label: "Song", hint: "Hymns and worship songs", icon: "song" },
  { id: "Ayat", label: "Bible passage", hint: "Readings and references", icon: "scripture" },
  { id: "PPT", label: "Presentation", hint: "Canva, PDF, PowerPoint or images", icon: "deck" },
  { id: "Media", label: "Announcements and media", hint: "Images and videos", icon: "media" },
  { id: "Teks rundown", label: "Welcome and transitions", hint: "Welcome, pause, dismissal", icon: "plain" },
] as const;
export type LibraryCategory = (typeof categories)[number]["id"];
// A title alone is a valid welcome, transition or liturgical cue.
// Keep preparation and the read-only preview in agreement about gaps.
export function missingMaterial(item: Item) {
  if (item.placeholder === undefined) return;
  switch (item.libraryCategory) {
    case "Song":
      return t("Choose a song");
    case "PPT":
      return t("Choose a presentation");
    case "Media":
      return t("Choose a poster or video");
    case "Ayat":
      return t("Choose a Bible passage");
  }
}
export function hasLibraryItems(category: LibraryCategory) {
  return category !== "Media";
}
export function canChangeLink(item: Item) {
  return (
    item.placeholder !== undefined ||
    (!item.sequenceId &&
      !!item.presentation?.presentationId &&
      Object.keys(item.presentation).every((key) => ["name", "presentationId", "groupOrder"].includes(key)))
  );
}
export type ItemDraft = {
  category: LibraryCategory | "";
  title: string;
  duration: string;
  notes: string;
  linked?: Presentation;
  groupOrder?: string[];
  sungLanguage?: Item["sungLanguage"];
  detectedLanguage?: Item["sungLanguage"];
  list?: string;
  reference?: string;
  liturgyText?: string;
  speaker?: string;
  topic?: string;
  laptop?: boolean;
};
/** Presentation cards say who speaks and about what. Older booths cannot keep it. */
export const speakerFields = (data: { planProtocol?: number }) => (data.planProtocol ?? 0) >= 75;
/** The same booth version shows a speaker's own laptop on a card. */
export const laptopCards = speakerFields;
export function libraryKey(key?: string) {
  if (key === "SING") return "Song";
  if (key === "Liturgy") return "Liturgi";
  if (key === "Ayat Alkitab" || key === "Bible passage") return "Ayat";
  return key;
}
export function categoryOf(item: Item, library: Presentation[]) {
  const key =
    item.libraryCategory ||
    (item.media
      ? "Media"
      : item.presentation?.presentationId
        ? libraryKey(library.find((p) => p.id === item.presentation?.presentationId)?.library)
        : "");
  return categories.find((c) => c.id === key);
}
export function itemType(i: Item, library: Presentation[]): keyof typeof itemLabels {
  if (i.laptop !== undefined) return "laptop";
  const category = categoryOf(i, library);
  if (category) return category.icon;
  if (i.media) return "media";
  if (i.stageNote) return "stage";
  if (i.presentation) {
    const type = library.find((p) => p.id === i.presentation?.presentationId)?.library;
    if (type === "Song" || type === "SING") return "song";
    if (type === "Liturgi" || type === "Liturgy") return "liturgy";
    if (type === "Ayat" || type === "Ayat Alkitab" || type === "Bible passage") return "scripture";
    return "deck";
  }
  return "plain";
}
export const itemLabels = {
  plain: "No category",
  song: "Song",
  stage: "Stage note",
  media: "Media",
  deck: "Presentation",
  laptop: "Screen from the speaker's laptop",
  scripture: "Bible passage",
  liturgy: "Liturgy",
};
// Keep contract and draft dates in ISO order. Display calendar days without
// converting midnight through a timezone.
export function numericDate(value: string) {
  return value.replace(/^(\d{4})-(\d{2})-(\d{2})$/, "$3/$2/$1");
}
export function typedDate(text: string) {
  if (/^\d{4}-\d{2}-\d{2}$/.test(text)) return text;
  const digits = text.replace(/\D/g, "").slice(0, 8);
  const dd = digits.slice(0, 2),
    mm = digits.slice(2, 4),
    yyyy = digits.slice(4);
  return digits.length === 8 ? [yyyy, mm, dd].join("-") : [dd, mm, yyyy].filter(Boolean).join("/");
}
export function weekday(value: string) {
  return new Intl.DateTimeFormat(locale(), { weekday: "long" }).format(new Date(`${value}T12:00:00`));
}
const dateOptions = { day: "numeric", month: "short", year: "numeric" } as const;
const dates = {
  "id-ID": new Intl.DateTimeFormat("id-ID", dateOptions),
  "en-GB": new Intl.DateTimeFormat("en-GB", dateOptions),
};
export function dateLabel(value: string | undefined) {
  if (!value || !validDate(value)) return "";
  return dates[locale()].format(new Date(`${value}T12:00:00`));
}
export function localTimestamp(ms: number) {
  const date = new Date(ms);
  return [dates[locale()].format(date), clock(date.getHours() * 60 + date.getMinutes())].join(" · ");
}
export function clock(value: number | null | undefined, showDay = false, seconds?: number) {
  if (value == null) return "—";
  const pad = (n: number) => String(n).padStart(2, "0");
  const time = `${pad(Math.floor(value / 60) % 24)}:${pad(value % 60)}${seconds == null ? "" : `:${pad(seconds)}`}`;
  return showDay && value >= 1440 ? `${time} (+${Math.floor(value / 1440)})` : time;
}
export function liveClock(seconds: number) {
  return clock(Math.floor(seconds / 60), true, Math.floor(seconds % 60));
}
export function plannedDuration(item: Item) {
  // As in Live, an untimed Stage note does not delay the next card.
  return item.durationSeconds ?? (item.stageNote != null ? 0 : null);
}
export function cardTime(slot?: { time: number | null; uncertain: boolean }) {
  if (slot?.time == null) return "";
  return (slot.uncertain ? "≈" : "") + clock(slot.time, true);
}
export function details(doc: PlanDoc) {
  let elapsed = 0,
    missing = 0;
  const rows = new Map<string, { time: number | null; uncertain: boolean }>();
  for (const item of items(doc)) {
    rows.set(item.id, {
      time: doc.startMinute == null ? null : doc.startMinute + Math.floor(elapsed / 60),
      uncertain: missing > 0,
    });
    const seconds = plannedDuration(item);
    if (seconds == null) missing++;
    else elapsed += seconds;
  }
  const end =
    doc.startMinute == null || rows.size === 0 || (elapsed === 0 && missing > 0)
      ? null
      : doc.startMinute + Math.ceil(elapsed / 60);
  const target =
    doc.targetEndMinute == null
      ? null
      : doc.targetEndMinute + (doc.startMinute != null && doc.targetEndMinute <= doc.startMinute ? 1440 : 0);
  return {
    elapsed,
    missing,
    target,
    total: rows.size > missing ? duration(elapsed) : "—",
    uncertain: missing > 0,
    rows,
    end,
    over: end == null || target == null ? 0 : Math.max(0, end - target),
  };
}
export function attachmentsFor(data: Snapshot, doc: PlanDoc, item: Item) {
  const document = locked(item) ? doc.templateId : doc.id;
  return (data.attachments ?? []).filter((f) => f.document === document && f.item === item.id);
}
export function documents(data: Snapshot, tab: Tab) {
  const docs = new Map(data[tab].map((doc) => [doc.id, doc]));
  for (const p of data.pending) if (p.kind === kind(tab) && p.draft) docs.set(p.id, p.draft);
  return Array.from(docs.values()).sort(
    (a, b) =>
      (a.date || "9999").localeCompare(b.date || "9999") ||
      (a.startMinute ?? 0) - (b.startMinute ?? 0) ||
      a.name.localeCompare(b.name),
  );
}
export function parseClock(input: string) {
  if (!input.trim()) return null;
  const m = /^([01]?\d|2[0-3]):([0-5]\d)$/.exec(input.trim());
  return m ? Number(m[1]) * 60 + Number(m[2]) : Number.NaN;
}
export function withItem(plan: PlanDoc, id: string, change: (before: Item) => Item): PlanDoc {
  return {
    ...plan,
    segments: plan.segments.map((segment) =>
      segment.items?.some((x) => x.id === id)
        ? { ...segment, items: segment.items.map((x) => (x.id === id ? change(x) : x)) }
        : segment,
    ),
  };
}
export function validDate(input: string) {
  return (
    !input ||
    (/^\d{4}-\d{2}-\d{2}$/.test(input) &&
      Number.isFinite(Date.parse(input)) &&
      new Date(input).toISOString().slice(0, 10) === input)
  );
}

export function insertionLabel(
  link: NonNullable<Item["placement"]>,
  anchor: Item | undefined,
  library: Presentation[],
) {
  const where = t(link.position === "PLAN_POSITION_BEFORE" ? "Before" : "After");
  return anchor
    ? link.slideIndex != null
      ? t("{{where}} slide {{num}} of “{{card}}”", {
          where,
          num: link.slideIndex + 1,
          card: titleOf(anchor, library),
        })
      : `${where} “${titleOf(anchor, library)}”`
    : t("Reference card missing");
}
