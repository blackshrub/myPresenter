---
title: "Owner UI decisions; adaptive layout, first run, audio area, stage messages"
author: Blackshrub
date: 2026-12-10
branch: ui-design
id: l-03ec6c78
scope: repo
status: active
replaces: l-8be5a68e
src: agent
touches:
  - docs/ui/adaptive.md
  - docs/ui/setup-and-settings.md
  - docs/ui/decisions-for-owner.md
  - docs/ui/prototype/app.js
  - docs/ui/prototype/tokens.css
---

## Decided
- Owner, 2026-12-11: own design system (A); click on a slide goes live; English default; no light theme; ProPresenter keys; Clear all includes audio; vMix tally and NDI receivers shown; group letters on; edits on air as in ProPresenter. Open: practice mode.
- Live edits update the slide on air per finished word or after a 1 s pause, never mid-word (30-60 wpm means 170-330 ms between keys).
- Layout class = window epx divided by Windows text scale: compact < 1280, standard < 1600, wide < 2200, extra wide; short below 950. Minimum window 1024 x 560 (1366x768 at 125 % maximized is 1093 x 566).
- Short windows: one monitor with tabs plus a one-line NEXT readout; controls collapse to a tab row; timers side by side.
- Tally unknown shows the receiver count in grey; no receiver is an amber triangle.
- Audio meter: neutral grey, amber above -6 dBFS, clip icon. Green and red already mean next and on air.

## Tried and ruled out
- 4-column clear grid in 340-400 px air columns: overflows; three columns with full labels instead.
- Full stage preset list in the message panel: pushed the slide grid to two rows; one row of chips plus "More messages".

## Watch out
- Maximized at 1920x1080 is 1032 epx tall (taskbar 48); the first design assumed 1080.
- meter-hot vs meter is 1.33:1: keep the 2 px track gap between them.
