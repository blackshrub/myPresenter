---
title: The core runs the show through the cue engine; API commands apply at frame boundaries and edits reach the screens at once
author: Blackshrub
date: 2026-12-10
branch: live-edit
id: l-9b621126
scope: repo
status: active
replaces: l-ce337589
src: agent
touches:
  - core/src/bin/mypresenter.rs
  - core/src/cue.rs
  - core/src/show.rs
  - core/src/control.rs
---

## Decided
- The core binary drives the show only through core::cue::Cue: the autopilot (--advance) and soak
  send Next / GoSlide like any client, so every change goes one way and becomes an API event.
  --advance 0 turns the autopilot off; --seconds 0 runs until closed.
- API commands queue on an mpsc channel and the frame thread applies them at the start of the next
  frame: a round trip is mostly the wait for that frame (about 20-35 ms at 29.97).
- Edits follow ProPresenter (owner, 2026-12-11): the slide on air shows the new text as the operator
  types, on the same slide, with no transition and without running its actions again. The show
  holds the live presentation as Arc<Presentation> plus its revision (indexes for the playing order,
  the previous slide kept with its own document for transitions); the cue engine looks presentations
  and playlists up in the API's library snapshot (imbl, measured at about 7 us per edit) and
  Cue::set_docs swaps in the edited document. Converted slides are cached by revision and dropped
  on each edit. Looks, props, screens, stage layouts, timers and audio playlists still come from the
  loaded library: nothing edits them yet.
- Saves go to the store thread (core::persist): only the newest version of each object in a burst
  is written (one edit per key while typing), and main joins the thread before exiting so the last
  keystroke is on disk.
- The API listens where settings.json says (0.0.0.0:4710 with a token by default); see the settings
  learning. This replaces the first version's localhost-only bind and its rejection of edits.
## Tried and ruled out
- Rebuilding the cue engine on a new library after each edit: needs owned library snapshots anyway,
  plus copying every piece of show state across. A RwLock/RefCell library: a lock in every frame's
  render and borrow juggling.
## Watch out
- proto3 JSON omits default values: slideChanged for index 0 has no "index" field; clients read a
  missing number as 0.

In the code: core/src/show.rs (Held, playing_order, Show::replace, Cache::forget_slides, revision in slide keys), core/src/cue.rs (Cue::new with docs, set_docs, test an_edit_to_the_presentation_on_air_shows_at_once), core/src/persist.rs (spawn, saves_for, test edits_reach_the_disk_before_exit), core/src/bin/mypresenter.rs (edit arm).
