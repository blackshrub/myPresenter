---
title: "Undo lives in the cue engine: clears, look changes and timer resets put back up to 20 steps"
author: Blackshrub
date: 2026-12-11
branch: undo
id: l-8c170106
scope: repo
status: active
src: agent
touches:
  - core/src/cue.rs
  - core/src/show.rs
  - core/src/control.rs
  - api/proto/mypresenter/api/v1/api.proto
---

## Decided
- The owner chose F1 Clear all to be undoable (ProPresenter parity plus Ctrl+Z) and the UI design undoes
  clears, look changes and timer resets. The core is the only writer of what is live, so undo is a
  cue engine command (LiveCommand.undo), not UI bookkeeping: before an undoable command succeeds the
  cue engine keeps the show's layers (slide on air, look, background, props, audio track, stage
  message, timers), at most 20 steps; Undo restores the newest and sends an event per layer that
  came back. Start/stop of timers, slide changes and playlist steps are not undo steps (going back
  is Previous).
- The slide comes back (transitioning in) only when the same slide is still the current one and
  cleared: once the operator has moved on, undoing an older clear must not jump the screens back.
## Watch out
- An undone audio clear starts the track again from its beginning (the mixer dropped the faded
  source); keep its position if operators ask.

In the code: core/src/show.rs (Layers, Show::layers, Show::restore), core/src/cue.rs (Cue::apply/undo, UNDO_STEPS, test undo_puts_back_what_a_clear_or_reset_took), core/src/control.rs, api/proto (LiveCommand.undo).
