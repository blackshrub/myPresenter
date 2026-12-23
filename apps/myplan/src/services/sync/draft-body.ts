import { items, kind, locked, type Tab } from "@/features/rundowns/model";
import type { PlanDoc, Restore, Save } from "@/services/api/routes";

export interface Draft {
  tab: Tab;
  epoch: string;
  pendingToken?: string;
  restore?: Restore;
  base: PlanDoc;
  draft: PlanDoc;
  selected?: string;
  pane?: "details" | "materials";
}

// An unchanged imported placeholder must not block edits to unrelated cards.
export function untitled(base: PlanDoc, draft: PlanDoc) {
  const originals = new Map(items(base).map((i) => [i.id, i.placeholder]));
  return items(draft).some(
    (i) =>
      !locked(i) &&
      i.placeholder !== undefined &&
      !i.placeholder.trim() &&
      i.placeholder !== originals.get(i.id),
  );
}

function isDocument(doc?: PlanDoc) {
  return (
    !!doc &&
    typeof doc.name === "string" &&
    typeof doc.id === "string" &&
    doc.id.length > 0 &&
    typeof doc.revision === "string" &&
    Array.isArray(doc.segments) &&
    doc.segments.every(
      (s) =>
        s &&
        typeof s.id === "string" &&
        typeof s.name === "string" &&
        (s.items === undefined ||
          (Array.isArray(s.items) &&
            s.items.every(
              (i) =>
                i &&
                typeof i.id === "string" &&
                [
                  i.placeholder,
                  i.laptop,
                  i.planningTitle,
                  i.liturgyText,
                  i.operatorNote,
                  i.presentation?.name,
                ].every((v) => v == null || typeof v === "string") &&
                (!i.presentation?.groupOrder || Array.isArray(i.presentation.groupOrder)),
            ))),
    )
  );
}
export function validDraft(value: Draft) {
  const { base, draft, tab } = value ?? {};
  return (
    (tab === "rundowns" || tab === "templates") &&
    isDocument(draft) &&
    isDocument(base) &&
    draft.id === base.id
  );
}
export function replaceBody(record: Draft): Save {
  const { draft, base, tab, epoch, restore, pendingToken } = record;
  return {
    epoch,
    kind: kind(tab),
    pendingToken,
    restore,
    edit: {
      id: draft.id,
      baseRevision: base.revision,
      replace: { ...draft, revision: base.revision },
    },
  };
}
