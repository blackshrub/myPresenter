---
title: "Brand directions: geometry in code, mark grey inside the console, no sacred symbol, ICO with all 14 sizes"
author: Blackshrub
date: 2026-12-11
branch: brand
id: l-84e26c7d
scope: repo
status: active
src: agent
touches:
  - ui/lib/state/show.dart
  - ui/lib/show/chrome.dart
  - ui/lib/show/show_screen.dart
---

## Decided
- Three directions for the owner (docs/brand/README.md, brand page docs/brand/showcase/index.html): A Cue (play triangle cut into three text lines, monochrome), B Banner (P as a raised screen whose counter is a line of words, violet; recommended), C Wall (screen wall in perspective, myGKBJ gold). Owner has not chosen yet.
- Inside the console the mark is always text-1 (#ededed) in every direction. Measured with docs/ui/tools/colormath.mjs: myGKBJ's gold #e0c362 is 0.041 OKLab from the amber warning, its bronze #a58127 0.035 from LIVE red for deuteranopes; any violet sits 0.15-0.18 from the selection blue for deuteranopes. Brand colour lives only in the app icon, splash, installer and documents.
- No sacred symbol as the mark: the GKBJ seal already carries cross, dove and Bible; a cross in a slab reads as a Bible cover or tombstone at 16 px (docs/brand/exploration/sketches-round-1.png).
- All geometry is code: docs/brand/tools/marks.mjs (48-unit grid, tangent-arc corner radii, homography for C) writes every SVG; 16/20/24/30/32/36 px icons are drawn on their own pixel grid (30/36 = taskbar at 125/150 %, blurry when scaled from the master).
- docs/brand/tools/export.mjs (one dependency, @resvg/resvg-js) writes PNGs and an .ico with all 14 AppList target sizes as PNG entries, reads it back (checkIco), and with --msix the Square44x44 targetsize/unplated/lightunplated set plus scale-100/200/400 tiles.
- Flutter logo widget, when built: CustomPainter + AnimationController with the SVG path strings via path_parsing (already a UI dependency); Rive 0.14.11 and Lottie 3.8.2 rejected for a 3-5 shape mark.
- The owner chose brand direction A, Cue (2026-12-11). docs/brand/final is the set the app uses; ui/tool/gen_brand.dart turns it into ui/lib/design/brand.g.dart and ui/test/brand_test.dart fails when they drift (same pattern as gen_tokens).
- ShowController.ready turns true on the core's first Snapshot and never back. TitleLogo plays its 0.52 s step once on that flip; a reconnect does not replay. With reduced motion (MpTheme.dur gives zero) it stays on the final frame.
- No splash screen: WaitingSplash draws the 1.34 s animation in the empty slides pane only while the app waits for that first snapshot, after 300 ms (a quick core never flashes it), takes no input, and leaves on the snapshot's frame. A 150 ms fade was tried and dropped: the ghost logo sat over the slide tiles the operator reads first.
- The title logo keeps 16 epx / 14 px at every Windows text size, like icons; at 150 % text it looks small beside the tabs.

## Tried and ruled out
- Stacked lines (align-left glyph), lamp on a stand (info glyph, Patreon), overlapping slides (copy icon), screen over seats (person icon), play over a line (eject): all collide with common icons at 16 px.
- Violet gradient #a26ae7 to #6e2fc2: its dark end was 2.21:1 on WinUI's dark taskbar #202020; now #a05ae1 to #8747d7, both ends at least 3.04 on #202020 and 3.75 on #f3f3f3.

## Watch out
- tools/wordmark.py needs the four OFL font files from google/fonts (paths in the file) plus fontTools, numpy, Pillow; the committed wordmark.json files mean marks.mjs runs without them.
- Not verified on the church PC: real taskbar rendering, Flutter's rasterising of the 16 px mark, rc.exe with a PNG-entry .ico.
- Cubic.transform asserts 0 <= t <= 1 in debug; segment maths like (c - 0.3) / 0.4 gave 1.0000000000000002 and blanked the splash mid-paint. logo.dart clamps every curve input in _ease.
- In widget tests an AnimationController completes only on a frame past its duration (elapsed > duration), so pump(duration) alone still shows it running.
