---
title: Enter in Add content adds the highlighted row once the operator has typed a search
author: Blackshrub
date: 2026-12-18
branch: audit/desktop-1218
id: l-d9d9fd67
scope: repo
status: active
src: agent
touches:
  - core/src/show.rs
  - docs/guide/en/06-timers.md
  - docs/guide/id/06-timers.md
  - docs/roadmap-next.md
  - docs/ui/copy.md
  - ui/lib/design/widgets.dart
  - ui/lib/edit/segment_timer.dart
  - ui/lib/edit/setlist.dart
  - ui/lib/edit/storyboard.dart
  - ui/lib/help/guide.g.dart
---

## Decided
- After a typed search, Enter in Add content adds the highlighted row, like the primary button and Ctrl+K. With an empty search Enter does nothing unless a row was chosen.
- Paste song list adds the songs it found. A title with no library match stays in the field and no longer blocks the rest. A song with several versions still waits for the operator's choice.
- A Stage message on a layout without a message field takes the same header strip as the Stage timer, and the layout moves below it.

## Tried and ruled out
- The 13 Dec rule "Enter adds only an explicit choice or an exact title" was a session choice, not an owner rule (no request or doc found). The row looked chosen (check mark, primary button) but Enter did nothing, and it conflicted with the owner's "confirm, do not block".
- Drawing the message band over the layout top hid the first lyric line on imported ProPresenter layouts.

## Watch out
- Keep Enter and the primary button on the same target. Tests: live_safety_test "The add panel opens the segment category and Enter adds the highlighted match", "A pasted setlist adds the songs it found and keeps the missing title".

In the code: ui/lib/edit/storyboard.dart (Add content onSubmitted), ui/lib/edit/setlist.dart (_canAdd, _add), core/src/show.rs (loose_message, stage_layout reserve).
