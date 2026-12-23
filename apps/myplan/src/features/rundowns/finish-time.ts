import type { PlanDoc, ServiceVisit } from "@/services/api/routes";
import { details, items, plannedDuration } from "./model";

// Use seconds throughout. The rounded minute at the end of the schedule is
// for display only. Simulation never changes the plan or controls the booth.
export function finishTime(doc: PlanDoc, visit: ServiceVisit, omit = "") {
  if (visit.document !== doc.id || visit.revision !== String(doc.revision)) return;
  const group = doc.segments.find((g) => g.id === visit.segment && g.items?.some((i) => i.id === visit.item));
  if (!group) return;
  const cards = items(doc);
  const skipped = new Set(visit.skipped);
  const remaining = cards
    .slice(cards.findIndex((i) => i.id === visit.item))
    .filter((i) => !skipped.has(i.id));
  const current = remaining[0];
  if (!current || current.id !== visit.item) return;
  const later = remaining.slice(1).filter((i) => (plannedDuration(i) ?? 0) > 0);
  let end: number | null = visit.second;
  for (const item of remaining) {
    const active = item.id === current.id;
    if (!active && item.id === omit) continue;
    const seconds = (active ? visit.estimate : null) ?? plannedDuration(item);
    if (seconds == null) {
      end = null;
      break;
    }
    end += active ? Math.max(0, seconds - visit.elapsed) : seconds;
  }
  const plan = details(doc);
  const goal =
    plan.target != null
      ? plan.target * 60
      : doc.startMinute == null || plan.missing
        ? null
        : doc.startMinute * 60 + plan.elapsed;
  const origin = doc.startMinute == null ? goal : doc.startMinute * 60;
  // Dart rounds ties away from zero, including exactly half a day before the start.
  const offset = visit.second - (origin ?? 0);
  const deadline =
    goal == null ? null : goal + Math.sign(offset) * Math.round(Math.abs(offset) / 86400) * 86400;
  const diff = end == null || deadline == null ? null : Math.trunc((end - deadline) / 60);
  const next = doc.segments
    .slice(doc.segments.indexOf(group) + 1)
    .find((g) =>
      g.items?.some((i) => (i.stageNote == null || plannedDuration(i) !== 0) && !skipped.has(i.id)),
    );
  return { group, current, next, later, end, diff };
}
