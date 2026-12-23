---
title: "Images decode on worker threads and the screen holds the previous slide until a new slide's picture is ready"
author: Blackshrub
date: 2026-12-10
branch: async-images
id: l-a354a890
scope: repo
status: active
src: agent
touches:
  - core/src/slides.rs
  - core/src/show.rs
  - core/src/bin/mypresenter.rs
  - renderer/src/lib.rs
---

## Decided
- A 1080p JPEG/PNG takes 20-80 ms to decode, and the PC sweep showed the first PPT slides at
  50-81 ms when decoded in the frame. Images now decode on 3 worker threads; decoded pixels are
  uploaded (Renderer::upload_image) in the frame loop's slack. Warming a presentation requests all
  its images, so they are usually on the GPU before their slide goes live.
- A slide converted while one of its images is still decoding is "incomplete": it is not cached
  and gets its own id, so its layer is never taken for the finished one. If the live slide is
  incomplete, the screen keeps showing the previous slide (a frame or two) instead of flashing the
  slide without its picture; preload retries until the next slide is complete.
- Considered and left for later: caching images as BC7 GPU-compressed textures on disk (no decode
  on later loads, a quarter of the VRAM); GPU JPEG decode (nvJPEG needs CUDA outside wgpu).

## Watch out
- Timing on the shared server swings 3x with other jobs (the same run: NDI 7 ms or 21 ms); judge
  frame times on the church PC.

In the code: core/src/slides.rs (Media: decoders, poll, finish), core/src/show.rs (Cache::slide completeness, frame hold, preload), core/src/bin/mypresenter.rs (poll_media in slack).
