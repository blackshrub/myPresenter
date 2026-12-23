---
title: "Editors built: drafts and one history in the app, the cutover carries E1-E4 and E6, an Apply redraws only what changed"
author: Blackshrub
date: 2026-12-11
branch: editors
id: l-9be91b9a
scope: repo
status: active
src: agent
touches:
  - engine/src/cutover.rs
  - engine/src/kind.rs
  - engine/src/model.rs
  - core/src/editors.rs
  - core/src/show.rs
  - core/src/bin/mypresenter.rs
  - renderer/src/lib.rs
  - api/proto/mypresenter/api/v1/api.proto
  - ui/lib/editors/canvas.dart
  - ui/lib/editors/drafts.dart
---

## Decided
- One history for edits and Applies lives in the editors (ui/lib/editors/drafts.dart, the prototype's remember/undo), not in the cue engine as editors.md item 8 asked: Undo after an Apply sends EditLook/EditStageLayout with the looks as they were (and renames back), and the changes wait for Apply again. The cue engine's LiveCommand.undo stays for clears, looks picked and timers.
- "Same change there" offers every other slide with a text box at the same index (the prototype); the spec's "same place and style" missed Penyalaan Lilin, whose two boxes differ in place.
- Owner's layout rework (lead, 2026-12-11): no key caps on buttons (keys in tooltips, ui/lib/show/keys.dart), blue only for keyboard focus (canvas selection, guides, chips and nav are white or raised fills), quiet empty states (a dash), editor widths in ui/lib/editors/layout.dart for the coming grid.
- E1 in the cutover: Lirik gets a theme on Library::main_screen with the library's most common Lirik font and size (GillSansMT-Bold 60), capitals, white, rect 188, 207, 1544, 810, a solid 85 % black band. main_screen now ignores a theme that keeps text in the upper half, or Screen would stop being the main screen after E1.
- E6 writes "Segoe UI Variable Display" (a DirectWrite family name with spaces; "Segoe UI Variable" alone is not a legacy family on Windows).
- The renderer's converted-slide cache keys a theme by its Slide's address and the band: an edited look is leaked as a new Look, so its address changes; keying by the theme slide's id kept the old picture on air after an Apply.
- Real-core tests choose their song by kind and place, never by name: the PC imports the live ProPresenter folder for every ui-build run and staff change the playlists weekly (IBADAH went from 13 to 10 items between two runs on 2026-12-11). help_test takes the first song whose first three slides play in a row; edit_test the first song of 6+ slides whose first text line is Indonesian (the spelling net leaves English lines alone, so "dikalvari" is not corrected there). Chosen over a frozen library on the PC: no PC state, works with any library, and current data still finds real cases.
- Screens opens on the look on air only until the operator picks a page: GetLooks can answer after a click on Outputs when the core is busy.

## Measured
- Cutover on a copy of the church library (engine/tests/cutover_library.rs, 7.7 s, undo 1.0 s): 10,855 repeated look choices out in 949 presentations (Lirik 4,938, Khotbah 4,877, Ayat 534, Pengumuman 506), 778 slides with content keep their own and 385 blank slides keep theirs; Broadcast band Soft; Screen one style; Pengumuman, Khotbah, Lirik, Ayat 1920 x 1080 -> 1024 x 768, Multiview kept; Helvetica Neue in 14 stage elements (Khotbah 8, Multiview 6) -> 0.
- Server T4, real core with a song on air (ui/test/integration/editors_test.dart): look, stage layout and slide-elements Apply each 0 frames skipped in the second after; requests 0.4-1.4 ms; latest frame start after the look Apply 5.7-25.3 ms over three runs (budget 33.4).
- 1,284 of the church's 1,340 presentations name a selected_arrangement that is not in their arrangements (1,165 have none). The core (slides_in_order) and the app (slidesInOrder) play every group once then; a test that looked the arrangement up with firstWhere threw. The slide split works on such a song (Hai Dunia Gembiralah: slide on air 4 -> 5, same words).

## Watch out
- precacheImage inside tester.runAsync hung a widget test until the 10 min timeout; a real-time delay in runAsync lets Image.file decode.
- Slide fonts are not on the build server: goldens point editors' drawFamily at the loaded Selawik.
- test/integration/edit_test.dart needs the whole church library in MYPRESENTER_LIBRARY (it waits for more than 100 presentations).
- Compute playing order in tests with slidesInOrder, not by hand.
