---
title: "At the cutover every slide's stage layout action goes, with a record to put it back; the automatic stage rule decides everywhere"
author: Blackshrub
date: 2026-12-11
branch: autolook3
id: l-e6a94181
scope: repo
status: active
src: agent
touches:
  - core/src/cue.rs
  - core/src/show.rs
  - core/tests/autolook_library.rs
  - engine/src/bin/spelling_pass.rs
  - engine/src/model.rs
  - engine/src/store/sqlite.rs
  - engine/tests/spelling_pass.rs
---

## Decided
- Owner (2026-12-11): remove every per-slide stage_layout action at cutover so the automatic stage
  rule applies the same way everywhere ("rules set once instead of triggers set slide by slide").
  Look actions stay: some are deliberate ("Not Show Broadcast"). ProPresenter's files are never
  touched; only our store.
- The cutover pass (spelling_pass) does it by default after spelling and renames;
  --keep-stage-actions skips it. It writes the record first (presentation id, slide id, place in
  the slide's actions, the action; --stage-record, default stage-actions-removed-<unix s>.json
  beside the store), then saves the changed presentations in one transaction (SqliteStore::save_all).
  --restore-stage-actions <record> puts them back where they were.
- With no slide stage actions left nothing is learned for the stage, so the owner's stage defaults
  now also apply on a stage screen whose start layout (Screen.stage_layout) is one of them: Stage
  Screen starts on Lirik, Multiview on Multiview (kept).

## Measured
- Church library: 16,092 stage layout actions out of 10,915 slides in 1,047 presentations. Stage
  Screen: Lirik 5,379, Slide 4,108, Full 1,411, Multiview 12. Multiview: Multiview 4,814, Slide 220,
  Full 100, Lirik 48 (Multiview now stays on Multiview).

In the code: engine/src/model.rs (RemovedAction, strip_stage_layouts, restore_actions),
engine/src/bin/spelling_pass.rs, engine/src/store/sqlite.rs (save_all), core/src/show.rs
(AutoRules::learn, start layouts), engine/tests/spelling_pass.rs, core/src/cue.rs
(without_slide_stage_actions_the_rule_decides_everywhere), core/tests/autolook_library.rs.
