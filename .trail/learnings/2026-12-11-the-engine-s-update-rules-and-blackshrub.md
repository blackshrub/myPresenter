---
title: "The engine's update rules and the close question use main's on-air helpers, not telemetry's slide"
author: Blackshrub
date: 2026-12-11
branch: installer
id: l-ddfaf7e1
scope: repo
status: active
replaces: l-776ed417
src: agent
touches:
  - core/src/bin/mypresenter.rs
  - ui/lib/app.dart
---

## Decided
- A core started without a presentation reports slide 0 of an empty presentation in telemetry. The PC
  install test (package run 48733998995) found the update thread waiting for "nothing on air" because
  of it. Main fixed the same thing in the Settings work: Show::anything_on_air in the core and
  serviceOn(Air) in the app. The installer branch uses those (update rules, ApplyUpdate, the close
  question) and dropped its own change to Cue::telemetry, so there is one fix.

In the code: core/src/bin/mypresenter.rs sets on_air from cue.show.anything_on_air(); ui/lib/app.dart
didRequestAppExit asks serviceOn(widget.show.air.value).
