---
title: "Outputs are a per-computer setting; the library's imported screens are only the fallback"
author: Blackshrub
date: 2026-12-11
branch: screens-note
id: l-eb628535
scope: repo
status: active
src: agent
touches:
  - core/src/settings.rs
  - core/src/bin/mypresenter.rs
  - api/proto/mypresenter/api/v1/api.proto
---

## Decided
- Screens (outputs: NDI sources, displays, sizes, alpha, a stage screen's start layout) differ per
  computer, while the library can move between computers; the UI design puts outputs in Settings.
  settings.json has `screens`; when it is empty the core uses the library's screens (imported from
  ProPresenter's workspace), and when both are empty one NDI screen. The choice is made right after
  the library loads (lib.screens is replaced), so the show, stage layouts, the API snapshot and the
  outputs all see the same list. Looks keep referring to screens by id.
- SetSettings checks outputs (own id each, a name, ndi:<name> / display:<id> / none, 16-7680 by
  16-4320, fps 0-240); a change needs a restart (outputs, windows and NDI senders are made at start).
## Watch out
- An import from ProPresenter writes its screens into the library; copying them into settings.json
  belongs to the first-run setup.

In the code: core/src/settings.rs (Settings.screens, validation, restart_needed "screens"), core/src/bin/mypresenter.rs (screen choice after the library loads), api/proto (Settings.screens, OutputScreen).
