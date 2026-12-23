---
title: "Images and videos on the GPU are bounded, and a sweep renders the whole library through the core"
author: Blackshrub
date: 2026-12-10
branch: media-budget
id: l-99ec9cf6
scope: repo
status: active
src: agent
touches:
  - core/src/slides.rs
  - core/src/show.rs
  - renderer/src/lib.rs
  - ".github/workflows/render-check.yml"
---

## Decided
- Images stay on the GPU in an LRU of 96 (about 800 MB at 1080p RGBA) and background videos in an
  LRU of 3; the oldest are unloaded (Renderer::unload frees the texture or drops the video, whose
  decoder thread then stops). Without it, every PPT image slide (one 8 MB texture each, thousands
  in their PPT library) and every background ever shown stayed loaded for the life of the process.
- After an image is unloaded the core drops its converted slides (they may hold the old id) and
  converts again; rendered layers keep their own textures, and ids are never reused.
- A missing or unloaded image draws nothing; the compositor used to fall back to the white texture
  and draw a white box.
- core/src/bin/sweep.rs runs every slide of every presentation through show, looks, themes, props,
  stage layouts and the renderer for each configured screen. Server, whole library: 1,340
  presentations, 16,157 slides x 4 screens, 0 failures, 40 s, memory 459 -> 497 MB. render-check
  sweeps the PPT library on the PC with nvidia-smi sampling, where the images exist.

In the code: core/src/slides.rs (Media, MAX_IMAGES), core/src/show.rs (Cache::video, slides_generation), renderer/src/lib.rs (unload, Media::Unloaded), core/src/bin/sweep.rs.
