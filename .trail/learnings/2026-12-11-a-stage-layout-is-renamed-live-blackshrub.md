---
title: "A stage layout is renamed live like a look; automatic choices are re-applied against the names now, not the names at load"
author: Blackshrub
date: 2026-12-11
branch: stagefix2
id: l-daa404b3
scope: repo
status: active
src: agent
touches:
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/lib.rs
  - api/src/library.rs
  - api/src/pb.rs
  - api/src/server.rs
  - core/src/bin/mypresenter.rs
  - core/src/check.rs
  - core/src/cue.rs
  - core/src/persist.rs
  - core/src/settings.rs
---

## Decided
- RenameStageLayout (API request 63, event StageLayoutRenamed) renames a stage layout everywhere in
  one step, as RenameLook does: the API library's names and slide actions (new revisions), the
  store in one transaction (SqliteStore::rename_stage_layout, a barrier on the store thread), the
  live show (Show.stage_names, by index like look_names: stage screens on it, the automatic rules),
  the frame loop's learned rules, and settings.json (auto.stage_layouts, screens' start layout).
  Screens has a rename field per stage layout; it waits for Apply. Undo is the rename back.
- Every lookup of a stage layout by name goes through Show::find_stage_layout (stage drawing, the
  SetStageLayout check, the pre-service check).
- Owner: in Indonesian the Auto button reads "Otomatis", like the badge (EN "Auto").

## Watch out
- AutoRules::with used to check this computer's choices against the library as loaded: after a
  live rename (look or stage layout), changing Settings dropped a choice that used the new name.
  It now takes Show::look_names and Show::stage_names.

In the code: api/src/library.rs (rename_stage_layout), core/src/show.rs (stage_names,
find_stage_layout, rename_stage_layout, AutoRules::with), core/src/bin/mypresenter.rs (learned in a
RefCell), core/src/persist.rs, core/src/settings.rs, engine/src/store/sqlite.rs,
ui/lib/screens/screens_screen.dart, ui/lib/state/show.dart.
