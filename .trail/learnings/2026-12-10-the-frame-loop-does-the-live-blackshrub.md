---
title: The frame loop does the live slide first and spends its slack on preloading and warming
author: Blackshrub
date: 2026-12-10
branch: soak
id: l-955e3b2f
scope: repo
status: active
src: agent
touches:
  - core/src/bin/mypresenter.rs
  - core/src/clock.rs
  - core/src/show.rs
---

## Decided
- Each frame renders what is live first; the time left until the next deadline, less 4 ms, goes to
  background work: the next slide's preload (only when at least 12 ms are left) and warming the
  presentation's other slides (Cache::warm_some, resumable). Warming a whole presentation and
  preloading inside the switch frame cost up to 68 ms; a 2-minute soak switching presentations
  every few seconds went from p99 27 ms to 21 ms with no skips (T4).
- --soak cycles through every matching presentation and reports every --report-every seconds:
  frames, skips, work p99/max, resident memory (Windows K32GetProcessMemoryInfo, Linux VmRSS),
  images and videos on the GPU. It is the harness for the 4-hour test.

## Watch out
- The first frame of a presentation that went live without being loaded first still renders cold
  (45-49 ms on the T4). The UI should load a presentation when it is selected, before it goes live.

In the code: core/src/bin/mypresenter.rs (frame loop slack, --soak), core/src/clock.rs (time_left), core/src/show.rs (start_warm, warm_some), core/src/mem.rs.
