---
title: Plan edits keep the live item; search folds once per revision; the check renders on its own thread and measures only what it can
author: Blackshrub
date: 2026-12-11
branch: plan-ws
id: l-5e7a2fe2
scope: repo
status: active
src: agent
touches:
  - core/src/cue.rs
  - ui/lib/design/icons.dart
  - ui/lib/l10n/app_en.arb
  - ui/lib/l10n/app_id.arb
  - ui/lib/l10n/strings.dart
  - ui/lib/l10n/strings_en.dart
  - ui/lib/l10n/strings_id.dart
  - ui/lib/show/air_pane.dart
  - ui/lib/show/chrome.dart
  - ui/lib/show/show_screen.dart
---

## Decided
- Plan edits the playlist on air, so the core keeps its live item through every edit: cue::Cue::playlist_edited maps the index through insert, remove and move, and the UI maps its viewed, cued, pending and live indexes the same way (itemAfter in ui/lib/state/show.dart). Before this, an item added above the live one changed what Next played. PlaylistOp.set replaces an item in place, so a new arrangement or a renamed section never goes through remove plus insert.
- Library search runs on the API thread with the folded text kept per presentation revision: on the church library 23 ms for the first search, 1.1 to 1.9 ms after, against 23.6 ms when folding every time (api/examples/search.rs). Folding covers Latin-1 and Latin Extended-A plus combining accents; ui/lib/plan/plan.dart folds the same way to mark the match.
- The pre-service check plays the playlist with Next through a copy of the show on a thread with its own Renderer, never on the frame thread. Contrast is measured on the rendered frame at half size: the text colour inside its glyphs against every pixel within 2 px (about 4 px at 1080p) outside them, APCA Lc of the worst tenth, against Lc 45 (APCA's floor for large or heavy text). Background videos are sampled four times across the clip. Text in a font the PC lacks is reported and not measured, because another font breaks and places it differently.
- F2 stays "clear slide" in Plan too. ia.md also lists F2 as rename in Plan; a panic key that renames instead of clearing is worse, so sections and notes are renamed with Enter or a double click.
- Plan sits over the Show panes instead of replacing them, so previews and the grid are ready the moment Ctrl+1 is pressed.

## Tried and ruled out
- One intent class for the whole workspace: the search field's and the list's own Actions caught Ctrl+Z and Ctrl+Shift+N from their level (Ctrl+Shift+N in the field added the selected result). Each level now has its own intent (_Do, _Pick, _Row).

## Watch out
- Widget tests: finders also see the Show panes under Plan (scope them with find.descendant of PlanScreen); Enter in a text field needs tester.testTextInput.receiveAction(TextInputAction.done); fonts load in setUpAll, never inside testWidgets.
- The check's media list is long on this server because the church's pictures are on the PC only.

In the code: core/src/check.rs, core/src/cue.rs (playlist_edited), api/src/search.rs, api/src/library.rs (Op::Set), renderer/src/lib.rs (measure_text), ui/lib/plan/, ui/lib/state/show.dart (editPlaylist, itemAfter, orderOf), ui/lib/show/show_screen.dart.
