---
title: NDI goes out on one thread of ours with synchronous sends; unchanged screens do no GPU work; every NDI screen goes out every frame
author: Blackshrub
date: 2026-12-11
branch: gpu-priority
id: l-ac7f20d1
scope: repo
status: active
replaces: l-183db375
src: agent
touches:
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/pb.rs
  - core/src/bin/mypresenter.rs
  - core/src/lib.rs
  - docs/perf/gpu-contention.md
  - renderer/src/bin/ndi_check.rs
  - renderer/src/ndi.rs
  - ui/lib/api/pb/api.pb.dart
  - ui/lib/api/pb/api.pbjson.dart
---

## Decided
- The frame thread's time went mostly to NDI's compression (about 5 ms per 1080p screen), not the
  GPU. core::ndi_out owns every sender on one thread: the frame thread hands each screen's frame
  (Arc, shared with the screen) and sound over and never waits; the thread sends with the
  synchronous call, one screen after another. When it falls behind, a screen's newest frame
  replaces the waiting one (OutputState.dropped counts it); sound is never dropped. The thread
  refreshes tally and receivers twice a second for the frame thread. On the server with real NDI:
  over video 0 skipped frames at 110.9 % of a core against 265 skipped at 117.3 % before.
- NDI's asynchronous send was tried first and dropped: three screens compressed at once cost a
  third more CPU (38.3 against 28.9 ms a frame). Sender has `unsafe impl Send` for the NDI thread;
  Ndi is leaked to 'static in the core (it lives for the process).
- Unchanged screens (Frame::drawn) are not drawn, converted or read back; their last frame is sent
  again every frame, or once a second with settings.json "ndi": {"still_once_a_second": true}
  (off: vMix counts the gaps as dropped frames). Opaque frames on alpha screens go out as UYVY.
  Previews are written when they change, else twice a second. MYPRESENTER_EVERY_FRAME=1 restores
  the old behaviour (the frame thread waits for the sends).

## Tried and ruled out
- GPU or Vulkan queue priority (no measurable effect), NDI read back a frame late (28-30 ms more
  latency), waiting only until the next deadline (worse), NDI's asynchronous send (more CPU).

In the code: core/src/ndi_out.rs, renderer/src/ndi.rs, core/src/bin/mypresenter.rs (NDI section, ndi_outputs), core/src/show.rs (Frame::drawn), core/src/settings.rs (Ndi), api/proto/mypresenter/api/v1/api.proto (OutputState.dropped), docs/perf/gpu-contention.md.
