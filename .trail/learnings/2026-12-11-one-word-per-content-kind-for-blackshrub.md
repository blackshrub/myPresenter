---
title: One word per content kind for its look and its stage layout; the cutover names them and a stale stage link shows the Screen output
author: Blackshrub
date: 2026-12-11
branch: stagefix
id: l-994952ba
scope: repo
status: active
replaces: l-8df4e1df
src: agent
touches:
  - api/src/library.rs
  - core/src/bin/stage_check.rs
  - core/src/show.rs
  - core/tests/autolook_library.rs
  - docs/guide/en/04-looks-and-stage.md
  - docs/guide/en/19-auto-look.md
  - docs/guide/id/04-looks-and-stage.md
  - docs/guide/id/19-auto-look.md
  - engine/src/bin/spelling_pass.rs
  - engine/src/lib.rs
---

## Decided
- Owner (2026-12-11), replacing the earlier "Full Picture" and "Pengumuman only" plans: one word per
  kind, the same for the kind, the look and the stage layout. Lirik (songs), Ayat (scripture),
  Pengumuman (pictures, video, announcements), Khotbah (sermon decks: the Presentation kind, PPT
  picture decks and decks with source_text). App terms: EN Lyrics / Scripture / Announcement /
  Sermon, ID Lirik / Ayat / Pengumuman / Khotbah; panels "Audience screens" / "Layar jemaat" and
  "Stage screens" / "Layar stage"; the badge "auto" / "otomatis".
- The cutover (engine::cutover, run by spelling_pass): look Khotbah -> Pengumuman, a new Khotbah
  as its copy for the PPT library's slides; Not Show Broadcast -> Tanpa Siaran; Lirik 1 and Kinetic
  archived (Look.archived: kept, left out of the pickers); look actions naming no look removed;
  stage Full -> Pengumuman, Slide -> Khotbah, Ayat a new copy of Lirik; stage actions out; the
  stale link pointed at Screen. The record is the ordered list of steps; --undo reverses them.
- LOOK_DEFAULTS and STAGE_DEFAULTS name the owner's choice per kind and win where the library has
  the name; before the cutover the old names (Full, Slide) and the learned choice still apply.
- The church's "Full" layout links output 57f5975f, a deleted screen: the stage drew nothing for
  every announcement. Show.stage_fallback (Library::main_screen: the first drawn non-stage screen
  that never restyles slides with a theme and shows slides with media under some look, the
  church's Screen; settings stage.fallback_screen overrides) draws instead, and Plan's check reports
  CHECK_KIND_STAGE_SCREEN_MISSING.

## Measured
- Church library through the pass: 4,927 PPT slides to the new Khotbah look, 6 actions naming
  missing looks, 16,092 stage actions, 1 stale link; about 9 s with the spelling step.
- stage_check (T4): the stage's picture of Screen matches the Screen output, mean difference 0.63
  of 255 per channel over 515,942 pixels; without the fallback the stage drew nothing.

## Watch out
- A compact tab now shows the look's name with the panel's icon ("Audience screens: Lirik" did
  not fit); the panel's name is the tooltip.

In the code: engine/src/cutover.rs, engine/src/model.rs (main_screen, relink_missing_screens,
rename_stage_layout, Look.archived), engine/src/bin/spelling_pass.rs, engine/src/store/sqlite.rs
(save_all with the rest), core/src/show.rs (LOOK_DEFAULTS, STAGE_DEFAULTS, stage_fallback),
core/src/check.rs (stage_links), core/src/settings.rs (Stage), core/src/bin/stage_check.rs,
api/src/library.rs (archived looks), ui/lib/plan, ui/lib/show/controls.dart, docs/guide/*/19-auto-look.md.
