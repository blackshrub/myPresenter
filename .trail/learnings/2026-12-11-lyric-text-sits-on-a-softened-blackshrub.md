---
title: "Lyric text sits on a softened background, not a box, when the look asks; generated backgrounds and quiet entrances"
author: Blackshrub
date: 2026-12-11
branch: visuals
id: l-270c39e4
scope: repo
status: active
src: agent
touches:
  - ".github/workflows/visuals-check.yml"
  - core/src/bin/render_song.rs
  - core/src/cue.rs
  - core/src/show.rs
  - engine/src/import/propresenter.rs
  - engine/src/model.rs
  - engine/tests/store.rs
  - renderer/src/bin/ndi_check.rs
  - renderer/src/bin/render_frame.rs
  - renderer/src/bin/text_ab.rs
---

## Decided
- A look option (Look.text_backdrop = soften) replaces the boxes behind lyric text: the core drops
  dark shapes under half the slide that a later text box sits on (the 85 % black 1676 x 425 box,
  the per-line black bars) and the renderer draws a backdrop instead. Default stays slide (the
  church's design), so nothing changes on air until a look opts in.
- Where it goes follows the vMix layering: a screen with a picture or video drawn on it gets
  Soften (blurred and darkened under the text); a keyed screen without background gets a scrim,
  except when another screen of the look shows background without foreground (Lirik: vMix keys
  Screen over BG Only, so BG Only softens under Screen's text and Screen shows text only). A themed
  lower third (Broadcast) keeps its scrim because its text sits elsewhere. Props draw above, so the
  VIGNETE LED masks on BG Only are untouched.
- The darkening is a shoulder on luminance, L_out = 0.1 (1 - exp(-0.75 L / 0.1)): dark backgrounds
  lose a quarter of their light, bright ones approach 0.1 and never pass it, so white text keeps
  7:1 or better where the backdrop is full; computed per pixel from the blurred copy, so it follows
  video with no readback.
- Shape: smooth union of rounded boxes round each line's ink (pad 0.6 x 0.35 text sizes), Gaussian
  fall-off over 1.5 text sizes; the old and new slide's shapes mix with the transition progress.
- Blur: an eighth-size copy, Gaussian sigma 22 px at 1080p, edges clamped. On the T4 each extra render
  pass costs about 0.05 ms at idle clocks, so pass count, not taps, is the floor.
- Generated backgrounds are media paths "generated:<name>" (renderer::GENERATED, media ids 0..2
  reserved). Every movement repeats a whole number of times per hour because the shader gets
  seconds within the hour. Warm colours stay bright or turn rose or pale: dim orange on blue reads
  as brown. p.y = 0.5 is the frame's bottom edge.
- Quiet entrances (Look.entrance = fade or rise, 0.25 s, rise 1.5 % of the height) replace only
  Cut, Dissolve and Fade, and never between slides with pictures or videos: the entrance fades out
  then in, which would show the background between two full-frame pictures (the reason Dissolve is
  a true cross-dissolve).
- GPU cost is measured with timestamps around render() (MYPRESENTER_GPU_TIMING=1 on the non-video
  device; render_frame --visuals-bench sets it). T4 at 585 MHz idle clocks (it runs other services),
  1080p, worst case (mid-transition, 110 px text): soften +0.36 ms, Christmas Night +0.25, Calm
  Blue +0.30, Warm Dawn +0.09 to +0.17, scrim +0.06, entrance +0.12; worst total 0.81 ms a frame.
- The scrim is a band across the whole width at the lines' height, running on to the bottom edge
  under a lower third: a text-shaped dark patch looked heavy over a camera picture.

## Tried and ruled out
- A smoothstep edge on the backdrop: it read as a blurred box. Gaussian fall-off reads as a shadow.
- Quarter-size blur: 0.21 ms on the T4 against 0.12 at an eighth, no visible difference.
- Three PCG rounds per noise hash: 0.14 ms more for Christmas Night than one round over mixed inputs.
- Indexed local arrays in the backdrop mask loop: they can spill; two accumulators in a vec2.

## Watch out
- The contrast tool (core visuals) composites Screen over BG Only in gamma space, as an 8-bit mixer
  does; whether vMix blends in gamma or linear light is unverified. In gamma the 85 % box is far
  darker than its 85 % suggests.
- On the server the church's fonts are missing (Noto Sans stands in), so lines can fall between the
  per-line bars; judge the box design only from PC renders with --system-fonts.

In the code: core/src/show.rs (backdrop_for, without_text_boxes, frame, ENTRANCE_SECS), renderer/src/lib.rs (Backdrop, TextBackdrop, prepare_backdrop, backdrop_targets, Transition::Enter, GENERATED, render_gpu_ms), renderer/src/backdrop.wgsl, renderer/src/generated.wgsl, engine/src/model.rs (TextBackdrop, Entrance), core/src/bin/visuals.rs, renderer/src/bin/render_frame.rs (visuals_bench, check_backdrop).
