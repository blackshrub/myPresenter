import { locale, t } from "@/i18n";
import type { Item, LibrarySlides, PlanDoc, Snapshot } from "@/services/api/routes";
import { receiptLabel, receiptTime } from "../attachments/receipt";
import {
  attachmentsFor,
  categoryOf,
  clock,
  dateLabel,
  details,
  duration,
  insertionLabel,
  items,
  itemType,
  playbackSections,
  titleOf,
} from "./model";

const languages = { id: "Indonesian", en: "English", zh: "Chinese" };
function sung(item: Item) {
  return item.sungLanguage ? t(languages[item.sungLanguage]) : "";
}
function at(row?: { time: number | null; uncertain: boolean }) {
  return (row?.uncertain && row.time != null ? "≈ " : "") + clock(row?.time, true);
}
function category(item: Item, data: Snapshot) {
  const name =
    categoryOf(item, data.presentations)?.label ||
    (item.stageNote
      ? "Stage note"
      : item.cue
        ? "Cue"
        : item.laptop !== undefined
          ? "Screen from the speaker's laptop"
          : "");
  return name ? t(name) : "";
}

export function exportName(title: string) {
  return (
    Array.from(title.replace(/[^\p{L}\p{N} -]/gu, "").trim())
      .slice(0, 55)
      .join("") || "myPlan"
  );
}
export function sheetCsv(doc: PlanDoc, data: Snapshot, template: boolean, detailed: boolean) {
  const headings = template ? ["Template", "Segment"] : ["Rundown", "Date", "Segment", "Time"];
  headings.push("Duration", "Card", "Category");
  if (detailed)
    headings.push(
      "Operator note",
      "Attachments",
      "Reading text",
      "Sung in",
      "Speaker name",
      "Talk title or topic",
    );
  const rows = [headings.map((h) => t(h))];
  const timing = details(doc);
  for (const segment of doc.segments)
    for (const item of segment.items ?? []) {
      const entry = template
        ? [doc.name, segment.name]
        : [doc.name, dateLabel(doc.date), segment.name, at(timing.rows.get(item.id))];
      entry.push(duration(item.durationSeconds), titleOf(item, data.presentations), category(item, data));
      if (detailed)
        entry.push(
          item.operatorNote ?? "",
          attachmentsFor(data, doc, item)
            .map((f) => f.name)
            .join("\n"),
          item.liturgyText ?? "",
          sung(item),
          item.speaker ?? "",
          item.topic ?? "",
        );
      rows.push(entry);
    }
  // Quoting alone does not prevent spreadsheet formula evaluation.
  const cell = (s: string) =>
    `"${/^[\s\u200B]*[=+@\-＝＋＠－]|^[\t\r\n]/u.test(s) ? "'" : ""}${s.replaceAll('"', '""')}"`;
  return `\uFEFF${rows.map((r) => r.map(cell).join(",")).join("\r\n")}`;
}
type PrintOptions = {
  detailed: boolean;
  template: boolean;
  dirty: boolean;
  pending: boolean;
  lyrics: boolean;
  online: boolean;
  songs: ReadonlyMap<string, LibrarySlides>;
};
export function proof(
  doc: PlanDoc,
  data: Snapshot,
  { detailed, template, dirty, pending, lyrics, songs, online }: PrintOptions,
) {
  const timing = details(doc);
  const title = (i: Item) => titleOf(i, data.presentations);
  const cards = new Map(items(doc).map((c) => [c.id, c]));
  const name = t(template ? "Service template" : detailed ? "Detailed rundown" : "Rundown");
  const status = [
    dirty
      ? t("Unsaved draft")
      : pending
        ? t("Waiting for the booth")
        : doc.archived
          ? t("Archived")
          : !online
            ? t("Last saved copy")
            : "",
    t("Revision {{number}}", { number: doc.revision }),
  ]
    .filter(Boolean)
    .join(" · ");
  const when = [
    !template && (dateLabel(doc.date) || t("Date not set")),
    !template && doc.startMinute != null && `${t("Start")} ${clock(doc.startMinute)}`,
    !template &&
      timing.end != null &&
      `${t("Estimated end")} ${timing.uncertain ? "≈ " : ""}${clock(timing.end, true)}`,
    !template && timing.target != null && `${t("Target end")} ${clock(timing.target, true)}`,
    `${t(timing.missing ? "Known duration" : "Total duration")} ${timing.total}`,
  ]
    .filter(Boolean)
    .join(" · ");
  const note = timing.missing
    ? t("Cards without a duration · {{count}}", { count: timing.missing }) +
      (template ? "" : ` · ${t("The ≈ symbol marks an estimated time.")}`)
    : "";
  let missing = 0;
  const segments = doc.segments.map((segment) => ({
    name: segment.name,
    id: segment.id,
    timer:
      detailed && segment.media?.stageTimerSeconds
        ? `${t("Stage timer")} ${duration(segment.media.stageTimerSeconds)}`
        : "",
    cards: (segment.items ?? []).map((item) => {
      const label = title(item);
      const details: [string, string][] = [];
      const id = item.presentation?.presentationId;
      const song =
        detailed && id && itemType(item, data.presentations) === "song" ? songs.get(id) : undefined;
      const sections = song ? playbackSections(song, item.presentation) : [];
      if (detailed) {
        const original = data.presentations.find((p) => p.id === id)?.name ?? item.presentation?.name;
        if (original && original !== label) details.push([t("Library"), original]);
        if (itemType(item, data.presentations) === "song") {
          if (item.sungLanguage) details.push([t("Sung in"), sung(item)]);
          if (id && !sections.length) missing++;
          details.push([
            t("Song order"),
            sections.length
              ? sections.map((s) => s.name).join(" → ")
              : t(id ? "The song order is unavailable." : "No song is linked."),
          ]);
        }
        if (item.cue && label !== item.cue) details.push([t("Cue"), item.cue]);
        if (item.stageNote && label !== item.stageNote) details.push([t("Stage note"), item.stageNote]);
        if (item.speaker) details.push([t("Speaker name"), item.speaker]);
        if (item.topic) details.push([t("Talk title or topic"), item.topic]);
        if (item.liturgyText) details.push([t("Reading text"), item.liturgyText]);
        if (item.operatorNote) details.push([t("Operator note"), item.operatorNote]);
        const link = item.placement;
        if (link) {
          const anchor = cards.get(link.anchorItemId);
          details.push([t("File placement note"), insertionLabel(link, anchor, data.presentations)]);
        }
        for (const f of attachmentsFor(data, doc, item)) {
          const state = receiptLabel(f, online) + (f.arrived ? ` · ${receiptTime(f.arrived)}` : "");
          details.push([t("File"), `${f.name} · ${state}`]);
        }
      }
      return {
        title: label,
        id: item.id,
        start: at(timing.rows.get(item.id)),
        duration: duration(item.durationSeconds),
        category: category(item, data),
        details,
        sections: lyrics ? sections : [],
      };
    }),
  }));
  return { template, name, status, title: doc.name, when, note, segments, missing };
}
export type Proof = ReturnType<typeof proof>;
function escapeHtml(text: string) {
  return text
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;")
    .replaceAll("'", "&#39;");
}
const css = `
 @page { size:auto;margin:14mm 13mm }
 #paper{font:10pt/1.4 -apple-system,Arial,sans-serif; color:#181818; background:white;overflow-wrap:anywhere;font-variant-numeric:tabular-nums}
 #paper header{border-bottom:1.3pt solid;padding-bottom:6pt;font-weight:600;font-size:9pt;display:flex;justify-content:space-between;gap:8pt}
 #paper h1{font-size:18pt;margin:9pt 0 1pt}
 #paper table{border-collapse:collapse;width:100%;table-layout:fixed;margin-top:12pt}
 #paper td,#paper th{padding:5pt;text-align:left;vertical-align:top;border-bottom:.5pt solid #bbb;white-space:pre-wrap}
 #paper tr,#paper .verse,#paper header{break-inside:avoid}
 #paper th,#paper h2,#paper h3{break-after:avoid}
 #paper thead{display:table-header-group}
 #paper .time{width:61pt}
 #paper .length{width:53pt}
 #paper .segment{background:#f1f1f1;border-block:1pt solid #888;break-after:avoid}
 #paper p{margin:2pt 0;white-space:pre-wrap}
 #paper .lyrics{break-before:page}
 #paper h2{margin:14pt 0 6pt;font-size:14pt}
 #paper h3{font-size:10pt;margin:8pt 0 2pt}
 #paper .verse{margin-bottom:6pt}
 #paper .verse h3 span{display:inline-block;border:1px solid #869693;border-radius:1em;min-width:1.45em;line-height:1.45em;text-align:center;margin-right:5pt;font-size:9pt;font-variant-numeric:tabular-nums}
 #paper small{font-size:9pt;color:#515151}
`;
export function printDocument(p: Proof) {
  const columns = p.template ? 2 : 3;
  const parts = [
    `<!doctype html><html lang="${locale()}"><head><meta charset="utf-8"><title>${escapeHtml(p.title)}</title><style>${css}</style></head><body><article id="paper">`,
  ];
  const label = (key: string) => escapeHtml(t(key));
  parts.push(
    `<header><span>myPlan · ${escapeHtml(p.name)}</span><span>${escapeHtml(p.status)}</span></header><h1>${escapeHtml(p.title)}</h1><p>${escapeHtml(p.when)}</p>`,
  );
  if (p.note) parts.push(`<small>${escapeHtml(p.note)}</small>`);
  parts.push(
    `<table><thead><tr>${p.template ? "" : `<th class="time" scope="col">${label("Start")}</th>`}<th class="length" scope="col">${label("Duration")}</th><th scope="col">${label("Card")}</th></tr></thead>`,
  );
  const songs: string[] = [];
  for (const segment of p.segments) {
    parts.push(
      `<tbody><tr class="segment"><th scope="rowgroup" colspan="${columns}">${escapeHtml(segment.name)}${segment.timer ? ` · ${escapeHtml(segment.timer)}` : ""}</th></tr>`,
    );
    if (!segment.cards.length) parts.push(`<tr><td colspan="${columns}">${label("No cards")}</td></tr>`);
    for (const c of segment.cards) {
      parts.push(
        `<tr>${p.template ? "" : `<td>${escapeHtml(c.start)}</td>`}<td>${escapeHtml(c.duration)}</td><td><strong>${escapeHtml(c.title)}</strong>${c.category ? ` <small>· ${escapeHtml(c.category)}</small>` : ""}`,
      );
      for (const [key, val] of c.details) parts.push(`<p><b>${escapeHtml(key)}</b> ${escapeHtml(val)}</p>`);
      parts.push("</td></tr>");
      if (c.sections.length) {
        songs.push(`<h2>${escapeHtml(c.title)}</h2>`);
        for (const [i, section] of c.sections.entries()) {
          songs.push(`<div class="verse"><h3><span>${i + 1}</span>${escapeHtml(section.name)}</h3>`);
          for (const slide of section.slides)
            songs.push(`<p>${escapeHtml(slide.text || t("This slide has no text."))}</p>`);
          songs.push("</div>");
        }
      }
    }
    parts.push("</tbody>");
  }
  parts.push("</table>");
  if (songs.length)
    parts.push(
      `<section class="lyrics"><header><span>${label("Song lyrics")}</span><span>${escapeHtml(p.title)} · ${escapeHtml(p.status)}</span></header>${songs.join("")}</section>`,
    );
  parts.push("</article></body></html>");
  return parts.join("");
}
