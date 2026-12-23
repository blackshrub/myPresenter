---
title: The core starts with nothing on air and runs on an empty library; a library without screens gets one NDI screen
author: Blackshrub
date: 2026-12-10
branch: blank-start
id: l-20472f41
scope: repo
status: active
src: agent
touches:
  - core/src/bin/mypresenter.rs
  - core/src/cue.rs
---

## Decided
- Universal install (owner, 2026-12-11): the core must run on a fresh computer with an empty store
  and no ProPresenter to import from. Without --presentation or --soak it starts with nothing on air
  (Cue::new with None holds an empty presentation) and the autopilot is off: the show belongs to the
  API clients. Before, it put slide 1 of some presentation on the screens at start and quit on an
  empty library.
- A library without screens gets one NDI screen, "myPresenter Screen" (1920x1080 at the master
  rate), so a fresh install has an output to receive; real screens come from the first-run setup.
## Watch out
- Screens are still part of the library (imported from ProPresenter's workspace), though they are
  per-computer like settings.json; moving them there belongs with the first-run setup.

In the code: core/src/bin/mypresenter.rs (start, default screen), core/src/cue.rs (Cue::new with Option).
