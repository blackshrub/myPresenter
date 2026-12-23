---
title: One cue engine applies every operator command to the live show; playlists name presentation files
author: Blackshrub
date: 2026-12-10
branch: cue-engine
id: l-8bd8bd64
scope: repo
status: active
src: agent
touches:
  - core/src/show.rs
  - engine/src/import/propresenter.rs
  - renderer/src/lib.rs
---

## Decided
- core/src/cue.rs is the single writer of what is live: Command (go slide, next/previous, playlist
  items, clear per layer, look, stage layout, timers, stage message, props) applied at a clock
  time, returning Events; Telemetry is the per-frame snapshot for the API. An error leaves the show
  unchanged. Next past a presentation's last slide moves to the next playable playlist item
  (headers skipped); previous before the first goes to the previous item's last slide; next after
  a clear shows the cleared slide again.
- Show keeps look, timers, background, props and stage layouts across presentations (switch);
  the previous slide is held by reference, so a transition across presentations is right.
  Timers start/stop/restart/reset/set. Clearing the slide transitions it out; the renderer now runs
  transitions to and from an empty slide layer.
- ProPresenter playlist items name files (...\Libraries\<library>\<name>.pro), not presentation
  ids: the importer resolves them (90 of 90 linked) and gives copied .pro files sharing a UUID
  their own id (ids must be unique for storage).

In the code: core/src/cue.rs (Cue::apply, telemetry, test), core/src/show.rs (switch, clear, timer, TimerState), engine/src/import/propresenter.rs (link_items, unique ids), renderer/src/lib.rs (in_transition).
