---
title: "Operator previews: shared memory per connection, an offscreen Next from a cloned cue engine, textures in the Windows runner"
author: Blackshrub
date: 2026-12-11
branch: preview
id: l-a642a934
scope: repo
status: active
replaces: l-f9d28682
src: agent
touches:
  - api/src/lib.rs
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/server.rs
  - core/src/preview.rs
  - core/src/cue.rs
  - core/src/show.rs
  - core/src/bin/mypresenter.rs
  - renderer/src/lib.rs
  - ui/windows/runner/preview_textures.cpp
  - ui/lib/show/previews.dart
---

## Decided
- Previews are small RGBA frames the core writes into shared memory, one block per preview: a 64-byte header (magic, size, stride, format, slot count, a u64 sequence), then 3 slots. The core writes the next slot and then stores the sequence; a reader copies slot (s - 1) % 3 and drops the copy when the sequence moved on by 2 or more meanwhile. The core never waits for a reader.
- Previews belong to one API connection. Each SetPreviews replaces that connection's previews; a preview with the same screen, kind and size keeps its block and name, so the UI resends freely when the NEXT tag moves. A drop guard in the server sends an empty SetPreviews when the connection ends, however it ends. Clients on other computers are refused.
- The program and stage previews are the real outputs scaled down (one bilinear quad over opaque black) after render_all, and read back in the same submit and wait as the NDI frames. The autopilot trace on the T4 shows the preview of frame n is the output of frame n, 300 of 300 frames written.
- The Next preview is the program screen drawn offscreen at the preview's own size from a clone of the cue engine with the NEXT tag's commands applied, then settled (no transition). The UI sends those commands, the same ones Space would send, because only the UI knows the cue and the disabled-slide skipping it shows. The clone is cheap (Arc and OrdMap) and is rebuilt only when something changed.
- The Next starts no video: its slide videos are left out, and a background video that is not on air yet is drawn black. Drawing one would start its clock, and an announcement video would then go live halfway through, with its sound. It keeps the live screens' fallback background untouched for the same reason.
- A Next is not redrawn in the frame that puts a new slide on air (its new layout waits one frame), so the change frame does not carry two new layouts.
- A screen the core does not draw (the church's Multiview has output "none") gets an empty name instead of failing the whole request.
- Linux uses a memfd opened by readers as /proc/<pid>/fd/<n>: files under /dev/shm stayed behind every time a test killed the core. Windows uses a named mapping backed by the paging file, which goes away with its last handle.
- The Windows side lives in the runner (windows/runner/preview_textures.cpp), not in a plugin package, and uses the C texture API from flutter_windows.dll, because the runner links flutter_wrapper_app, which lacks plugin_registrar.cc. One thread waits on DwmFlush and marks a texture only when its sequence changed, so at most once per vsync. The engine's copy callback copies into a back buffer and swaps only whole frames.
- The UI asks only when the runner answers on the channel (Windows app); in flutter test and on Linux the monitors keep the text stand-in. Program 640x360 at 30 fps, Next and stage 480x270 at 15 fps.

## Measured
- Server T4, 4 screens, no NDI runtime, 5 previews every frame (4 screens and a Next, --previews), 3 runs of 30 s: frame work median 11.1 to 11.6 ms without, 13.7 to 14.7 ms with (about +3 ms); CPU 31 % of one core without, 37 to 39.5 % with.
- Real-core UI test on the server and on the church PC: the Next before Space and the program after it differ by 0.05 to 0.08 per byte, against 3.6 to 5.6 for the slide before; the program preview arrives at 29.9 to 30 frames/s.
- Church PC (RTX 3080 Ti, DX12, real media, NDI on, during a weekday event), 2 runs of 30 s each way: frame work median 24.8 and 25.3 ms without, 25.3 and 25.7 ms with (about +0.5 ms); p99 31.2 to 31.4 ms without, 32.0 to 33.0 ms with; CPU 109 to 110 % of one core without, 112 % with. One run with previews skipped 2 frames (max 72.6 ms), the runs without skipped none: the baseline p99 already sits near the 33.37 ms budget there. Space to a changed program frame in shared memory: median 76 ms (Space to telemetry 58 ms).

## Tried and ruled out
- Files under /dev/shm on Linux: they leak when the core is killed (SIGTERM from the tests skips Drop).
- rustfmt on api/src/lib.rs: it follows `mod` declarations and reformats the whole crate (and pb.rs), which is not rustfmt-formatted under any config. Edit the api crate in its own style without rustfmt.

## Watch out
- /scratch/work/cargo-target/core is shared with other worktrees: another session's build replaced release/mypresenter mid-test once (its core answered "empty request" to SetPreviews). Copy the binary out right after building.
- A dissolve's first frame equals the frame before it, so "Space to a changed picture" is about one frame longer than the preview pipeline itself.

In the code: `api/proto/mypresenter/api/v1/api.proto` (SetPreviews), `api/src/server.rs` (connection id, drop guard), `core/src/preview.rs`, `core/src/cue.rs` (Cue::ahead), `core/src/show.rs` (frame_ahead, settle, cache key with the size), `core/src/bin/mypresenter.rs`, `renderer/src/lib.rs` (downscale, read_ndi_batch with previews), `ui/windows/runner/preview_textures.cpp`, `ui/lib/show/previews.dart`, `ui/lib/show/air_pane.dart`, `ui/test/integration/core_test.dart`, `ui/integration_test/preview_test.dart`.
