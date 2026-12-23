---
title: One master clock drives every screen at a chosen rate; NDI frames are converted on the GPU and read back together
author: Blackshrub
date: 2026-12-10
branch: core-player
id: l-cc03f340
scope: repo
status: active
src: agent
touches:
  - renderer/src/lib.rs
  - renderer/src/ndi.wgsl
---

## Decided
- The core runs one frame clock for all outputs at a global rate picked from 29.97, 30, 59.94 or
  60 (exact ratios). Frame n is due at n*den/num s in integer nanoseconds. On Windows the wait uses
  a CREATE_WAITABLE_TIMER_HIGH_RESOLUTION timer until 0.75 ms before the deadline, then spins.
  Display present never paces the clock (Mailbox, else Fifo with frame latency 1; not Immediate,
  tearing shows on the projector).
- NDI frames are UYVA (alpha screens) or UYVY, converted on the GPU from the linear premultiplied
  output, unpremultiplied, sRGB-encoded and re-premultiplied in gamma space for ProPresenter-style
  "premultiplied" feeds. All NDI screens are converted in one submit with one wait: on the T4 the
  4-screen frame p99 went from 29.9 to 22.9 ms. Our NDI names are "myPresenter <screen>" so they
  never collide with ProPresenter's feeds on the same PC.
- Video retime spans rate families: integer media into an NTSC output plays 1000/1001 slower, NTSC
  media into an integer output 1000/1001 faster, so every frame shows once.
- When a presentation loads, Cache::warm lays out every slide for every screen (and the stage
  layout) so all glyphs are in the SDF atlas (211 ms once for a 21-slide song on the T4). Before,
  the first appearance of a slide rasterised glyphs inside a frame: max frame 93.7 ms and 2 skipped
  frames; after, max 37 ms and none skipped. Slug text rendering would remove this cost entirely.

In the code: core/src/show.rs (Cache::warm), renderer/src/lib.rs (Renderer::warm_glyphs).

## Tried and ruled out
- A ring of staging buffers for NDI: adds a frame (33 ms) of latency into vMix; the batched
  synchronous readback is fast enough.
- Pacing on present/vsync: ties the clock to a 60 Hz monitor; plain Sleep snaps to the 15.6 ms tick.

## Watch out
- windows-sys gates CreateWaitableTimerExW behind the Win32_Security feature as well.

In the code: core/src/clock.rs (FrameClock), core/src/rate.rs (FrameRate), renderer/src/lib.rs (read_ndi_batch), renderer/src/ndi.wgsl, renderer/src/video.rs (retime).
