---
title: "A still NDI screen goes out once a second by default, with its repeats stamped far ahead so OBS shows the next slide at once"
author: Blackshrub
date: 2026-12-22
branch: main
cost: { minutes: 5, tokens: 16907 }
id: l-db192f6e
scope: repo
status: active
replaces: l-ac7f20d1
src: agent
touches:
  - core/src/ndi_out.rs
  - core/src/bin/mypresenter.rs
  - core/src/settings.rs
  - docs/perf/gpu-contention.md
  - ui/test/integration/hot_apply_test.dart
---

## Decided
- The owner turned once-a-second sending on for screens that do not change (22 Dec 2026). NDI
  compresses every frame it is given, also repeats: with two receivers a still song went from 121 % to
  36 % of a core, because only the changed frame, one repeat and one frame a second go out.
- The repeats carry a timecode 10 or 20 s ahead, in turn. OBS on DistroAV's Normal or Low latency plays a
  source on a clock that stands still while no frame waits, so with true timecodes the next slide came 1.0 s
  late or never. It shows a frame at once when the timecode is over 2 s from the last one.
- A screen that carries NDI sound keeps every frame, because OBS places the sound by the video's timecodes.
- The setting got a new name, because every installed computer had stored the old one as false without
  anyone choosing it: changing only the default would have done nothing there.
- Unchanged from before: one core thread owns every sender and compresses with the synchronous call, and
  the newest frame of a screen replaces one still waiting.

## Tried and ruled out
- True timecodes on the repeats: 12 of 27 quick changes never showed in OBS.
- Holding frames on a screen with sound: 29 to 43 breaks in 36 s of tone, with either kind of timecode or gaps
  of 0.8 s. The first sound test missed it, because its timecodes matched OBS's own clock and OBS then takes
  another path; use timecodes that start at zero, as the core does.

## Watch out
- This depends on DistroAV's Source Timing. On Network timing slides come 1.0 s late (measured).
- The first receiver of a source gets one old frame, up to a second old, since outputs without a receiver send
  once a second. A test that counts missing timecodes needs another receiver connected first.
- Cores that run at the same time on the server disturb each other's NDI discovery. Measure one at a time.
- vMix was not run with it.

In the code: Cadence in core/src/ndi_out.rs, ndi.still_every_frame in core/src/settings.rs (settings.json, brings
every frame back), docs/perf/gpu-contention.md "Still screens once a second", hot_apply_test.dart.
