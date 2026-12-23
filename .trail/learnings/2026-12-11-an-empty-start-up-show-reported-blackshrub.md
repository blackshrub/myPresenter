---
title: "An empty start-up show reported slide 0 as on air, which blocked update downloads"
author: Blackshrub
date: 2026-12-11
branch: installer
id: l-776ed417
scope: repo
status: active
src: agent
touches:
  - core/src/cue.rs
  - core/src/bin/mypresenter.rs
  - ui/lib/app.dart
---

## Decided
- Cue::telemetry reports `slide` only when Show::on_air() has one. At start without --presentation the
  show holds an empty Presentation with cleared = false, and telemetry said "slide 0", which the proto
  defines as absent while no slide is on air.
- The core's on-air test (updates, ApplyUpdate) and the window's close question both read that field,
  so both treated an idle core as live. Found by the PC install test (package run 48733998995): the
  update waited 180 s for "nothing on air".

In the code: core/src/cue.rs Cue::telemetry; core/src/bin/mypresenter.rs computes on_air from the
same telemetry; ui/lib/app.dart didRequestAppExit uses Air.has(Layer.LAYER_ALL).
