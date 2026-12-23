---
title: "Our own fonts ship as fixed-weight files that both the booth and the editor load, and the booth draws the font samples"
author: Blackshrub
date: 2026-12-18
branch: feat/font-picker
id: l-36387736
scope: repo
status: active
src: agent
touches:
  - ui/test/flutter_test_config.dart
  - tools/fonts/curated.py
  - ui/assets/fonts/curated/fonts.json
  - renderer/src/text.rs
  - core/src/editors.rs
  - ui/lib/editors/font_picker.dart
  - ui/lib/design/theme.dart
---

## Decided
- The 15 font families myPresenter brings are static Regular/Bold/Italic/BoldItalic instances cut from the pinned Google Fonts variable files, subset to Latin, no hinting. The renderer (parley/fontique) and Flutter do not drive variation axes, so a variable file would show its default weight only.
- They live in one folder that is a Flutter asset. The core reads the same files from the installed app (Windows `data/flutter_assets`, Mac `App.framework/Resources/flutter_assets`), so the installers need no extra copy step, only the licence loops.
- The picker's samples are PNGs the booth draws (Request.fontSamples), not Flutter text: the Web has none of the booth's fonts. Only visible rows ask, 16 per request, cached per text/bold/italic/size.
- One font has several names ("GillSansMT-Bold", "Gill Sans MT" + bold). The picker shows one row per family (Bold/Italic come from the B and I buttons) and decides "ours" by family, not by the core's exact-name group, so a library's "OpenSans-Bold" sits with our fonts.
- A row's value must stay a real name from the list. Never send a family name the picker made up: the renderer splits PostScript names into fallback candidates ("TimesNewRomanPS-BoldMT" also tries "Times New Roman"), and a made-up "Times New Roman PS" loses that fallback.

## Tried and ruled out
- `include_bytes` for the curated fonts: 8 MB in every binary and a second copy in the app. Part D's two families moved into the shared folder instead.

## Watch out
- Widget tests must not load the curated fonts: a FontLoader finishing after a test ends fails it with "an animation is still running". `ui/test/flutter_test_config.dart` makes `drawFamily` the identity.
- The font list is a new ListView per tab and per search (its key), so a plain ScrollController would reuse the open offset on every tab. `_Scroll` opens at the font in use once, then at the top.
- The B and I buttons in the screen editor turn a PostScript name into family + flags; anything that looks a font up by exact name breaks after that.

In the code: tools/fonts/curated.py (generator), ui/assets/fonts/curated/fonts.json, renderer/src/text.rs curated_dir(), core/src/editors.rs spawn_font_samples, ui/lib/editors/font_picker.dart, ui/lib/design/theme.dart ensureCuratedFont.
