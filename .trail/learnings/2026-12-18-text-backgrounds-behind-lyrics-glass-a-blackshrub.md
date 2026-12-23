---
title: "Text backgrounds behind lyrics: glass, a box per line, and how the check measures them"
author: Blackshrub
date: 2026-12-18
id: l-9ecd1bd9
scope: repo
status: active
src: agent
touches:
  - api/examples/support/pb_serde_attrs.rs
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/convert.rs
  - api/src/lib.rs
  - api/src/pb.rs
  - apps/myplan/tests/service.json
  - core/src/check.rs
  - core/src/draft_output.rs
  - core/src/show.rs
  - core/src/slides.rs
---

## Decided
- A box per line (Ribbon) defaults to black at 85 %, not 75 %. The renderer blends in linear light, so 75 % black over a bright picture comes out near luma 110 and white text on it is weak; 85 % gives about 7:1.
- Glass is a backdrop pass, not a quad: it needs the blurred picture behind the text. On a keyed output there is no picture, so glass shows only its tint. That is intended.
- The Readiness contrast check now draws the theme's box, boxes per line or glass, as the screen does. Before, it measured the text without its box and flagged lyrics an operator had already made readable.
- New band styles and the translation position show only when the booth speaks protocol 77, like every earlier addition, so an older booth never gets values it cannot read.

## Watch out
- The renderer keeps layers by slide id and size. Each check run numbers its slides from 1. Production makes a new renderer per check, so this is fine there, but a test that reuses one renderer for several runs must call discard_layers() before each run, or it measures the previous run's layers.

In the code: style_band in core/src/show.rs (shared by the slide cache and check.rs audience()); BandMode and glass in renderer/src/lib.rs and backdrop.wgsl; the check test the_check_measures_what_sunday_would_show; Flutter gates at setup.core.protocolMinor >= 77 in output_shapes.dart, output_editor.dart and look_editor.dart.
