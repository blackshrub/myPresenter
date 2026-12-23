---
title: "The frame went to NDI's compression, not the GPU: frames go to NDI asynchronously and unchanged screens do no work"
author: Blackshrub
date: 2026-12-11
branch: gpu-priority-final
id: l-777f917c
scope: repo
status: active
src: agent
touches:
  - core/src/bin/mypresenter.rs
  - renderer/src/ndi.rs
  - renderer/src/ndi.wgsl
  - renderer/src/lib.rs
  - core/src/show.rs
  - core/src/preview.rs
  - core/src/gpu.rs
  - ".github/workflows/efficiency.yml"
  - ".github/workflows/gpu-contention.yml"
---

## Decided
- On the church PC the frame thread's time went mostly to NDI's compression, not to waiting for the
  GPU: NDIlib_send_send_video_v2 compresses on the calling thread, about 5 ms per 1080p UYVA screen
  (ndi_check), 15 ms of the 33.4 ms budget for three, up to 31 ms p99 with the app's previews. Video
  now goes out with NDIlib_send_send_video_async_v2: NDI compresses on its own threads and keeps the
  frame (an Rc<Vec<u8>>) until the next send; a sender dropped first sends a null frame to wait for
  it. Paced at 29.97 fps the call takes 0.08 ms; the receiver gets the same picture.
- A screen whose Frame::drawn() equals last frame's (same slide layer ids, background, props,
  backdrop, transition progress; no video, generated background or live picture of another screen)
  is not drawn, converted, read back or presented. Its last NDI frame repeats once a second
  (MYPRESENTER_NDI_STEADY=1: every frame). A screen with no NDI frame yet is always read back, and
  a display whose swapchain changed is presented anyway.
- An all-opaque frame on an alpha screen goes out as UYVY (Renderer::ndi_opaque_uyvy, on): the
  conversion sets a flag when any pixel is below full alpha (one atomic per workgroup). 1.6 ms less
  compression per screen; the receiver took UYVA/UYVY switches with no gap or black frame, and NDI
  documents format changes on any frame.
- Previews are written when their screen was drawn or their Next changed, else twice a second: the
  app redraws each one, and its integration test waits up to 3 s for two new frames.
- MYPRESENTER_EVERY_FRAME=1 brings the old behaviour back for A/B checks in one build;
  MYPRESENTER_GPU_PRIORITY=high|realtime is opt-in only.

## Tried and ruled out
- GPU priority for the process (D3DKMTSetProcessSchedulingPriorityClass HIGH, REALTIME) and a Vulkan
  queue global priority (HIGH, REALTIME, via a patched gpu-video): granted on the PC (the runner is
  elevated), no measurable effect in two runs under a synthetic vMix-like load. REALTIME also has a
  reported NVENC hang on NVIDIA, a risk for vMix.
- Waiting for the NDI readback only until 4 ms before the next deadline: worse (11 skips in 6 min
  against 1), the wait spends the slack the loop needs to catch up. Reading back a frame late: no
  skips, 28-30 ms more latency into vMix on every frame. Software video decoding: no difference, so
  gpu-video's decode semaphore on our queue was not the cost.

## Watch out
- Load or helper processes a PC workflow starts must end on their own (FFmpeg -t, gpu_load
  --seconds) and be stopped by id in an `if: always()` step: a `finally` block does not run when the
  runner dies, and on 2026-12-11 it went offline mid-run with the load running.
- A wgpu poll with a zero timeout made the T4 loop slower; skip the poll when the deadline passed.
- vMix counts the gaps of a still NDI source as dropped frames (as for NDI Screen Capture).
- On the server the core can crash on exit in a video-decode thread inside libnvidia-eglcore, after
  its report; it predates this work.

In the code: renderer/src/ndi.rs (Sender::send_uyva_async, Drop), renderer/src/ndi.wgsl (translucent), renderer/src/lib.rs (read_ndi_batch, ndi_opaque_uyvy, is_moving), core/src/show.rs (Frame::drawn), core/src/preview.rs (drawn, stale, written), core/src/bin/mypresenter.rs (render_all, NDI section), core/src/gpu.rs, .github/workflows/efficiency.yml, .github/workflows/gpu-contention.yml, docs/perf/gpu-contention.md.
