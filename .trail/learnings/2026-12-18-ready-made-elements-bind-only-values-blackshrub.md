---
title: "Ready-made elements bind only values that stay true, and the countdown uses a font with equal-width digits"
author: Blackshrub
date: 2026-12-18
branch: feat/designed-elements-3
id: l-8e95a6d7
scope: repo
status: active
src: agent
touches:
  - core/src/show.rs
  - tools/designs.py
  - core/src/bin/render_designs.rs
---

## Decided
- Texts in ready-made elements take live values (card name, service name, clock, segment countdown, lines one at a time) instead of typed words wherever a typed value would go stale. The prototype's hymn number chip became a typed label ("Pujian"/"Hymn") and the Welcome screen lost its date line, because there is no binding for either yet.
- The countdown design uses Newsreader 72pt: Plus Jakarta Sans has proportional digits (the "1" is half as wide as the "0"), so a centred countdown would jitter every second. Newsreader and Noto Sans have equal-width digits.
- A look whose theme shows the segment countdown hides the plain segment countdown overlay while a non-picture slide is on air, so the screen never shows two.

## Watch out
- The slide cache keys on Card::used(theme): only a theme with a clock, countdown or lines text redraws when those change. Passing the whole Card would redraw every themed slide each second.
- Warm and preload pass no time (card_text(None)), so their countdown is empty; the frame passes Some(now).

In the code: core/src/show.rs (Card, card_text, bind_text, segment_overlay), tools/designs.py, core/src/bin/render_designs.rs.
