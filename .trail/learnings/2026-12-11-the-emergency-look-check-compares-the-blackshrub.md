---
title: "The emergency look check compares the look on air with what Auto would show, replayed on a copy of the show, and offers Auto as the fix when the operator's pic…"
author: Blackshrub
date: 2026-12-11
branch: help2
id: l-e243dcdb
scope: repo
status: active
src: agent
touches:
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/pb.rs
  - core/src/help.rs
  - core/src/help/diagnose.rs
  - core/src/help/ste.rs
  - core/src/help/tests.rs
  - core/src/show.rs
  - docs/guide/en/04-looks-and-stage.md
  - docs/guide/en/10-check.md
  - docs/guide/en/16-help.md
---

## Decided
- The expected look and stage layouts come from Show::without_picks: a clone of the show with the operator's picks dropped and kind reset, the current presentation's slides played again up to the one on air. So the slide's own look, the choice per kind (main's automatic look) and the order between them are exactly the cue engine's, with no second copy of its rules. This replaces the help branch's first rule (the slides' own look action only), which missed songs without look actions.
- When the operator picked the look that hides the slides, the fix is Auto (LiveCommand auto_look, HELP_ACTION_KIND_AUTO_LOOK), which also ends the pick; a stage screen's picked empty layout gets auto_stage_layout. A look the slides themselves ask for ("Not Show Broadcast" on DOA) is never a cause.

## Watch out
- The guide's auto-look page says the cutover removes the slides' own stage layout actions (the lead's statement). On main d168f09 the cutover pass (spelling_pass) only renames Khotbah to Full Picture: the page carries a check comment until the pass does it.

In the code: core/src/show.rs (without_picks), core/src/help.rs (facts: expected_look, look_picked, auto_layout), core/src/help/diagnose.rs (LookHides, stage_fix), core/src/help/tests.rs (a_song_without_its_own_look_under_a_look_that_hides_its_slides_is_flagged), docs/guide/*/19-auto-look.md, docs/guide/*/20-loops.md.
