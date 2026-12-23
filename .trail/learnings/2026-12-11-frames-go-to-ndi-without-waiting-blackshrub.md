---
title: "Frames go to NDI without waiting, unchanged screens do no GPU work, and every NDI screen still goes out every frame"
author: Blackshrub
date: 2026-12-11
branch: gpu-priority
id: l-183db375
scope: repo
status: active
replaces: l-777f917c
src: agent
touches:
  - ".github/workflows/efficiency.yml"
  - core/src/bin/mypresenter.rs
  - core/src/settings.rs
  - docs/perf/gpu-contention.md
  - renderer/src/ndi.rs
  - renderer/src/ndi.wgsl
  - renderer/src/lib.rs
  - core/src/show.rs
  - core/src/preview.rs
---

## Decided
- The frame thread's time went mostly to NDI's compression, not to the GPU: NDIlib_send_send_video_v2
  compresses on the calling thread, about 5 ms per 1080p UYVA screen on the church PC. Video now
  goes out with NDIlib_send_send_video_async_v2 (Sender::send_uyva_async): NDI compresses on its
  own threads and keeps the frame (an Rc<Vec<u8>>) until the next send; 0.08 ms on the frame thread.
- A screen whose Frame::drawn() is unchanged (no video, generated background or live picture of
  another screen) is not drawn, converted, read back or presented. Its last converted NDI frame is
  sent again every frame: the lead chose a steady rate because vMix counts gaps as dropped frames and
  vMix and OBS are unverified. Once a second is opt-in per computer: settings.json
  "ndi": {"still_once_a_second": true}, kept by Settings::from_pb like `auto`.
- An all-opaque frame on an alpha screen goes out as UYVY (Renderer::ndi_opaque_uyvy): 1.6 ms less
  compression per screen; the receiver took UYVA/UYVY switches with no gap or black frame.
- Previews are written when they change, else twice a second (the app's test waits up to 3 s for
  two new frames). MYPRESENTER_EVERY_FRAME=1 restores the old behaviour for A/B checks;
  MYPRESENTER_GPU_PRIORITY is opt-in.

## Tried and ruled out
- GPU priority for the process (D3DKMT HIGH, REALTIME) and a Vulkan queue global priority: granted
  on the elevated runner, no measurable effect in two runs. Reading NDI back a frame late: 28-30 ms
  more latency into vMix. Waiting only until the next deadline: worse. Software decode: no change.

## Watch out
- Processes a PC workflow starts must end on their own and be stopped by id in an always() step:
  a `finally` block does not run when the runner dies.
- A wgpu poll with a zero timeout slowed the loop; skip the poll when the deadline passed.

In the code: renderer/src/ndi.rs (send_uyva_async), renderer/src/ndi.wgsl, renderer/src/lib.rs (read_ndi_batch, ndi_opaque_uyvy, is_moving), core/src/show.rs (Frame::drawn), core/src/preview.rs, core/src/settings.rs (Ndi), core/src/bin/mypresenter.rs, .github/workflows/efficiency.yml, docs/perf/gpu-contention.md.
