---
title: "Plan edits keep the live item, search folds once per revision, the check renders on its own thread, Plan uses Edit's workspace switching"
author: Blackshrub
date: 2026-12-11
branch: plan-ws
id: l-b3202978
scope: repo
status: active
replaces: l-5e7a2fe2
src: agent
touches:
  - ui/lib/state/show.dart
  - api/examples/search.rs
  - core/src/check.rs
  - core/src/cue.rs
  - api/src/search.rs
  - ui/lib/show/show_screen.dart
---

## Decided
- The core keeps its live item through every playlist edit (cue::Cue::playlist_edited maps the index through insert, remove and move); the UI maps its viewed, cued, pending and live indexes the same way (itemAfter in ui/lib/state/show.dart). Before, an item added above the live one changed what Next played. PlaylistOp.set replaces an item in place, so a new arrangement or a renamed section never goes through remove plus insert.
- Library search runs on the API thread with the folded text kept per presentation revision: 23 ms for the first search on the church library, 1.1 to 1.9 ms after, 23.6 ms when folding every time (api/examples/search.rs).
- The pre-service check plays the playlist with Next through a copy of the show on a thread with its own Renderer, never on the frame thread. Contrast: text colour inside the glyphs against every pixel within 2 px outside them at half size, APCA Lc of the worst tenth, floor Lc 45. Text in a font the PC lacks is reported, not measured.
- F2 stays "clear slide" in Plan; sections and notes are renamed with Enter or a double click.
- Plan uses the Edit workspace's switching (ShowScreen._workspace, _toWorkspace): one workspace replaces the Show panes at a time. The earlier choice to lay Plan over the Show panes was dropped when Edit merged, so there is one switching path.

## Tried and ruled out
- One intent class for the whole workspace: the search field's and the list's own Actions caught Ctrl+Z and Ctrl+Shift+N (Ctrl+Shift+N in the field added the selected result). Each level has its own intent (_Do, _Pick, _Row).

## Watch out
- Widget tests: Enter in a text field needs tester.testTextInput.receiveAction(TextInputAction.done); fonts load in setUpAll, never inside testWidgets.

In the code: core/src/check.rs, core/src/cue.rs (playlist_edited), api/src/search.rs, ui/lib/plan/, ui/lib/state/show.dart (editPlaylist, itemAfter, orderOf), ui/lib/show/show_screen.dart (_toWorkspace).
