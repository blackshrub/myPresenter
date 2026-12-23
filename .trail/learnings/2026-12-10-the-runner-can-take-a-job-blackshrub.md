---
title: The runner can take a job and never start its worker; a watchdog restarts it instead of waiting out the session
author: Blackshrub
date: 2026-12-10
branch: slug-text
id: l-a3be3306
scope: repo
status: active
src: agent
touches:
  - ".github/workflows/runner-keepalive.yml"
  - display/src/lib.rs
  - renderer/src/text.rs
  - renderer/src/lib.rs
---

## Decided
- On 2026-12-10 18:00:33Z the PC's runner acknowledged a job and printed "Running job" but never
  started Runner.Worker (no worker log after 17:42Z). It sat busy and showed offline for 76
  minutes, until GitHub expired its session at 19:16Z and it recovered by itself. The PC stayed on
  (the owner confirmed), the proxy and listener processes never restarted, and the network was
  fine. runner-watchdog.yml installs a hidden loop, started from start-runner.ps1, that restarts
  the runner when a job was taken but no worker exists after 3 minutes, starts it when the listener
  is gone, and restarts the keepalive proxy when requests through it fail twice (checked every
  5 minutes against github.com, not the rate-limited API). Its log is _diag\watchdog.log.
- Output windows exist from the start for every display screen and stay hidden until their monitor
  appears: Windows does not list a DisplayPort monitor that is switched off, so a stage monitor
  turned on after the app starts must still get its window.
- Text renders with Eric Lengyel's Slug (reference shaders MIT OR Apache-2.0, patent dedicated to
  the public domain in 2026), ported to WGSL with storage buffers in place of the curve and band
  textures. Curves are f32, not the reference's f16: f16 em coordinates are about 0.1 px off at
  150-200 px projection text. Each pixel averages four quarter-pixel windows.
- A/B against an exact-area CPU rasterizer (renderer/src/reference.rs, f64, 1/1000 px flattening,
  same layout), Noto Sans Black on the T4, mean error in 1/255 of coverage:
  14 px: SDF 9.80, Slug 5.13, Slug x4 1.31 | 60 px: 10.98, 0.94, 0.30 | 200 px: 11.74, 0.26, 0.09.
  Pixels off by more than 8/255 at 60 px: 19.5 %, 4.4 %, 0.2 %. SDF max error reached 255 at large
  sizes (corners lost from the 64 px atlas). Glyph preparation 3.6 ms -> 0.2 ms per glyph; GPU glyph
  data 4 MiB -> 37 KiB; a presentation's glyphs warm in 13 ms instead of 211 ms; a 1080p lyric layer
  with outline draws in 1.5 ms either way.
- Outlines are kurbo stroke expansion (round joins) of the outline, drawn under the fill, cached per
  glyph and stroke width in 1/512 em. Shadows are a real Gaussian blur (sigma = blur / 2) of the
  shadow-coloured glyphs in an Rgba16Float layer.

## Tried and ruled out
- Blaming the PC sleeping or the keepalive proxy: the Windows logs and process start times rule
  both out for this hang.
- One sample per pixel (the reference): the two-ray estimate is exact for an edge crossing the whole
  pixel but misses area where an edge clips a corner; worst at small sizes (21 % of edge pixels off
  by > 8/255 at 14 px). Supersampling only below 32 px also worked, but always taking four samples
  cost nothing measurable for a layer drawn once per slide.
- lyon for outlines: it tessellates strokes into triangles, Slug needs curves. zeno (already in the
  tree via swash) and the tiny-skia stroker would work, but kurbo also does the cubic-to-quadratic
  split CFF fonts need.

## Watch out
- The church's stage monitor in ProPresenter's config (SECA11A on port UID4354) is often not
  connected; an HP monitor has used the same port. A monitor on another port gets a different
  device path and does not match.

In the code: .github/workflows/runner-watchdog.yml, display/src/lib.rs (open, recover on WM_DISPLAYCHANGE), core/src/bin/mypresenter.rs.
- Lines are stored as quadratics {p1, p2, p2}; horizontal lines stay out of horizontal bands and
  vertical lines out of vertical bands, or bands fill with curves that never change the winding.
- All shadows of one layer share one blurred pass, drawn under the first shadowed text (shortcut
  noted in ensure_layer).

In the code: renderer/src/slug.rs (Store::add, bands), renderer/src/slug.wgsl, renderer/src/text.rs (outline, slug_glyph), renderer/src/lib.rs (ensure_layer, shadow_layer, upload_slug), renderer/src/reference.rs, renderer/src/bin/text_ab.rs.
