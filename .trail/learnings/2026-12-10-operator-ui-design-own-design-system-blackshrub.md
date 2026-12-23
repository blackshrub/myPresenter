---
title: "Operator UI design: own design system on Flutter widgets, ProPresenter keys, dark-booth tokens"
author: Blackshrub
date: 2026-12-10
branch: ui-design
id: l-8be5a68e
scope: repo
status: active
src: agent
touches:
  - docs/ui/guidelines.md
  - docs/ui/design-system.md
  - docs/ui/ia.md
  - docs/ui/copy.md
  - docs/ui/decisions-for-owner.md
  - docs/ui/prototype/tokens.css
  - docs/ui/prototype/app.js
  - docs/ui/tools/check-tokens.mjs
---

## Decided
- Proposed (owner still decides, docs/ui/decisions-for-owner.md): our own design system on Flutter's widgets layer, with Fluent's rules only where the app touches Windows (title bar, snap layouts, 2px+1px focus visual, accelerators, Segoe UI Variable ramp, 4/8 px radii, Windows motion curves). Reason: Flutter moved Material/Cupertino into packages (material_ui 1.0 at 3.47, deprecated in-framework at 3.50) and positions widgets as the base for other design languages; fluent_ui has one maintainer and follows the Windows accent (a red accent would read as live); Material's 40-48 px controls push the sermon timer off a 1080p screen.
- Tally semantics are product meaning, fixed in every direction: red #d93036 = on air (filled LIVE tag, 3px frame), teal-green #3fd2a4 = what Space sends (NEXT, 2px frame), blue #78b0ff = selection only. Errors are a red icon with normal text, never red text, fill or frame.
- ProPresenter keys kept (F1 clear all, F2 slide, F3 media, F4 props, F5 audio, F6 message, arrows); Space always means Next in Show (never activates a focused button); auto-repeat never drives the screens; Esc never touches air.
- Browsing the playlist never cues; cueing is Enter, double-click or Ctrl+Down. Edits to the presentation on air are staged until Apply to air.
- Confirmations of routine actions go in the status bar message line with Undo; nothing covers slides or monitors.

## Tried and ruled out
- Toasts floating over the slide grid: they covered the bottom row of tiles for 6 s; moved into the status bar.
- Pure green for NEXT: a yellower green at the same lightness (#4ade80) sits 0.08 OKLab from the amber warning for protanopes; the teal hue keeps 0.109.
- Secondary text at Fluent/Material levels (Lc 65-74): fails APCA for 12-14 px text in a dark booth; text-2 is #d6d6d6 (Lc 80).
- Mica: wallpaper tint around output previews; ITU-R BT.2035/2166 want a neutral grey surround.

## Watch out
- docs/ui/tools/check-tokens.mjs reads prototype/tokens.css; keep design-system.md's tables in step (exit 1 if direction A misses).
- Flutter's Windows embedder passes only High Contrast, not reduced motion: read SPI_GETCLIENTAREAANIMATION in the app.
- Next and error colours collapse for deuteranopes (0.085): they must never share a role.
- Unverified: vMix sending NDI tally back, Segoe UI Variable named instances in Flutter, 13 px tile text legibility with Flutter's rasteriser on the LG.
