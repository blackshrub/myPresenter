import type { PlanDoc, ServiceVisit } from "@/services/api/routes";
import scenario from "../../../tests/service.json";
import { finishTime } from "./finish-time";

const doc = scenario.rundown as PlanDoc;
const visit: ServiceVisit = {
  document: doc.id,
  revision: "1",
  run: 1,
  segment: "opening",
  item: "welcome",
  second: 32410,
  elapsed: 10,
  estimate: 120,
  skipped: [],
};

it("projects confirmed seconds and skips without editing the rundown", () => {
  const original = JSON.stringify(doc);
  expect(finishTime(doc, visit)).toMatchObject({ end: 35700, diff: -20, next: { id: "message" } });
  expect(finishTime(doc, visit, "talk")).toMatchObject({ end: 33300, diff: -60 });
  expect(finishTime(doc, { ...visit, skipped: ["talk"] }, "talk")?.end).toBe(33300);
  expect(finishTime(doc, visit, "welcome")?.end).toBe(35700);
  expect(JSON.stringify(doc)).toBe(original);
});

it("uses exact planned seconds, with no rounding loss across midnight", () => {
  const late = {
    ...doc,
    startMinute: 1439,
    targetEndMinute: undefined,
    segments: [{ id: "opening", name: "Opening", items: [{ id: "welcome", durationSeconds: 61 }] }],
  };
  const end = finishTime(late, { ...visit, second: 60, elapsed: 0, estimate: 61 });
  expect(end?.diff).toBe(2);
  expect(finishTime(late, { ...visit, second: 0, elapsed: 91, estimate: 61 })?.end).toBe(0);
  expect(
    finishTime({ ...late, targetEndMinute: 1 }, { ...visit, second: 0, elapsed: 0, estimate: 60 })?.diff,
  ).toBe(0);
});

it("rejects mismatched positions and incomplete schedules", () => {
  for (const mismatch of [
    { revision: "2" },
    { segment: "message" },
    { item: "other" },
    { skipped: ["welcome"] },
  ]) {
    expect(finishTime(doc, { ...visit, ...mismatch })).toBeUndefined();
  }
  expect(
    finishTime(
      { ...doc, segments: [...doc.segments, { id: "last", name: "Last", items: [{ id: "note" }] }] },
      visit,
    )?.end,
  ).toBeNull();
});
