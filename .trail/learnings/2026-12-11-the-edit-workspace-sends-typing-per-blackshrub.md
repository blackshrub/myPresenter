---
title: The Edit workspace sends typing per box and structure as one replace; corrections at the cursor stay out of the field; the slide on air is kept by id
author: Blackshrub
date: 2026-12-11
branch: edit-ws
id: l-f5298eeb
scope: repo
status: active
src: agent
touches:
  - ui/lib/state/live_edit.dart
  - ui/lib/show/previews.dart
  - core/src/show.rs
  - api/src/server.rs
---

## Decided
- The editor's field is the lyric text ([Verse 1] starts a group, a blank line a slide). When the field keeps the presentation's shape (same groups, same slide counts), each changed slide goes as SetSlideText to its first text box with text; otherwise the whole presentation goes as one Replace, rebuilt by `rebuild` in lyrics.dart: groups matched by name, then by position (a rename); slides matched by equal text (longest common subsequence), then by position in each gap (an edit), so ids, styles and actions stay. New slides copy the neighbour's text box and only its look and stage layout actions. A new group joins the end of the arrangement that plays, so typed words are also shown.
- When to send follows the cursor, not the end of the box: at once when the character before the cursor is a word boundary, else after the 1 s pause (LiveEdits.typed(finished:)).
- The core keeps the slide on air by its id when a Replace adds or removes slides before it (Show::replace, the nearest place of a repeated chorus). Before, the index stayed and the next slide's words went on air.
- The core corrects every finished word of a box but protects only the tail of the box. An automatic correction that touches the cursor (space.edge takes the space just typed at the end of a middle line; a word cut by the pause) is held back from the field and from LiveEdits' waiting text; the next send carries the field's text. Corrections are applied to the field one at a time so the cursor moves only with the words before it.
- A change made elsewhere (status-line Undo) replaces a box in the field only when the field still holds what the core last stored there, comparing without line-end spaces. Ctrl+Z right after a correction undoes it in the core and reverts the word in the field at once (keeps the cursor and the typed space).
- A held CONFIRM_MEANING_CHANGE keeps the whole batch in LiveEdits until "Keep my change" (sent again with confirm) or "Put the words back" (the words restored and the presentation sent as one Replace, because the held edit may have made slides the core does not have). The editor does not open another presentation while a change is held.
- One SetPreviews per connection: Previews moved from AirPane to ShowScreen, and `Previews.only` replaces the Show monitors with the Edit preview (GoSlide of the slide under the cursor on the chosen screen, drawn offscreen like Next). Checked on the server: the core draws a slide of a presentation that is not on air and redraws it after an edit.
- ProposeSong is answered on the API thread: sections from labels (Verse/Bait/Reff/Ref/Chorus/Bridge, with numbers, colons, brackets, 2x), else blank-line blocks; without a Chorus label only the most repeated block is the chorus (verses repeat too); a label on its own line plays that section again; order differing from the groups becomes an arrangement named "Master". Text style: the first text box of the target library (else Song), as MakeScripture; every slide gets house_start's look and stage layouts (79 % of the church's song slides carry them).

## Tried and ruled out
- One prefix/suffix diff for all corrections of a box at once: two separate corrections made one region and moved the cursor to its end, so typing went into the wrong word.
- Applying every correction to the field: the space.edge correction removed the space the operator had just typed and the next word was glued on.

## Watch out
- flutter test does not start when FFmpeg's LD_LIBRARY_PATH is in its environment ("Invalid WebSocket upgrade request"): give MYPRESENTER_CORE a wrapper script that sets it for the core only.
- A structural edit runs the spelling net over the whole presentation on the core thread; on a song the cutover pass has not touched, the first split corrects many words at once (status line "n places").
- The paste's corrections are not in the saved song's record (the corrected text is saved), so they have no Undo after saving.

In the code: ui/lib/edit/ (lyrics.dart rebuild, edit_controller.dart _event/_textOp/_setPart, paste.dart), ui/lib/state/live_edit.dart (replace, send, keep, drop), core/src/show.rs (Show::replace), api/src/song.rs, ui/test/integration/edit_test.dart.
