---
title: "Every setting and every health fix of ours applies while running: outputs rebuild one by one through the NDI thread, the API binds before it moves"
author: Blackshrub
date: 2026-12-11
branch: hotapply
id: l-5186f271
scope: repo
status: active
replaces: l-eb628535
src: agent
touches:
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/hub.rs
  - api/src/lib.rs
  - api/src/library.rs
  - api/src/pb.rs
  - api/src/server.rs
  - api/tests/api.rs
  - audio/src/lib.rs
  - core/src/bin/mypresenter.rs
  - core/src/clock.rs
  - core/src/ndi_out.rs
  - core/src/studio.rs
  - ui/lib/health/panel.dart
---

## Decided
- Owner (2026-12-11): no setting may need the app closed and opened again; a short flicker of the
  output that changes is acceptable. SetupInfo.restart_needed stays in the proto and is always empty.
- Changes apply between two frames, after the frame went out and before the slack goes to warming:
  outputs, the frame rate, a new library. Only the output that changed gets a new render target
  (size), NDI sender (name) or window (monitor). Outputs are still per computer; the library's
  imported screens remain the fallback.
- The show runs on a leaked &'static library: an import, a restored backup or new outputs leak the
  old looks/props/stage layouts (no presentations, those live in the API's library) so what is on air
  and Undo keep pointing at valid looks. Cue::rebase swaps it; the slide on air keeps its own copy of
  its presentation until it leaves.
- NDI senders belong to the NDI thread (core::ndi_out): NdiOut::open gives an index at once and a
  short helper thread makes the sender (31 ms on the server) and hands it to the NDI thread;
  NdiOut::close retires it and another helper destroys it (6 ms). Indexes are never reused. The
  runtime (ndi_out::runtime) loads on first use and is tried again when it was missing.
- An output that did not change keeps its drawn picture: marking every output dirty after a frame
  rate change made the next frame redraw and read back all four screens (39 ms of work at 59.94,
  one frame skipped); only a changed output (anything but fps) is drawn again.
- Owner (2026-12-11): health fixes on our side apply live too. "Set myPresenter to vMix's master
  frame rate" is Fix::Rate and writes settings frame_rate (Settings::rate falls back to the first
  output's fps, which the earlier fix wrote); the alpha fix sets the screens up again. The core sends
  its side again after every change (Msg::Own) and the health thread checks at once; a fix updates
  its own copy before the re-check, so it shows Fixed, never Restart. Only OBS's sample rate waits
  for OBS to start again.
- The API rebinds on its own thread: the new address is bound while the old one still serves, the
  old listener goes, and each client gets its pending answers before a close with code 4001 and the
  new host:port as the reason. The app follows that address (a wildcard host keeps its own) without
  showing the core as lost. When only the interface changes on the same port, the old socket goes
  first; a failed bind takes the old address back and SetSettings reports why, saving nothing.
- A library loaded while running lifts every revision above the old library's highest, so a
  presentation cached by the app at revision 1 never passes for the new one; clients get the new
  library as a snapshot pushed to them (Hub::reload).
- The frame rate is a setting (settings.json frame_rate). FrameClock::retime and Engine::set_rate keep
  frame numbers, clock time and the sample timeline going; a video already playing keeps the retime
  it was opened with.
- Import and restore back up the store first (on the store thread), so either can be undone by
  restoring the backup made just before.
## Tried and ruled out
- Making the new NDI sender on the frame thread, or on the NDI thread itself: NDIlib_send_create took
  31 ms on the server and destroying one 6 ms, enough to skip a frame or make the NDI thread drop
  the other outputs' frames. Both run on helper threads the NDI thread starts; the change frame
  spends about 2 ms.
- Writing settings.json and listing audio devices and monitors on the frame thread: the write took
  35 ms on the server; SetupInfo answers and every settings write now go through helper threads, in
  order (settings_writer).
## Measured
- Server, two 1280x720 NDI outputs, one renamed while a receiver watched the other: 0 frames skipped,
  the watched output's timecodes never skipped a frame (ndi_watch), the change took 1-2 ms with
  26-29 ms left before the next frame. Re-importing 560 songs with a slide on air: swapped in 2.4 ms,
  0 frames skipped. 29.97 to 59.94: 33.3667 ms then 16.6833 ms a frame, the clock time continuous,
  0 frames skipped. The health fix to vMix's 30 fps: on air about 0.3 s after the click, Fixed shown
  about 0.1 s later, 0 frames skipped.
## Watch out
- Every real-core test sends NDI (the church fixture has NDI screens), so on the server it runs only
  inside `unshare -n` with only lo up: a sender listens on 0.0.0.0:5960+, and the lead caught one on
  the host's public interfaces. Check `ss -lunpt` on the host for 5950-5999 afterwards. Discovery
  there needs NDI_CONFIG_DIR=/scratch/work/ndi-sdk/config-direct (sources on 127.0.0.1).
- A display output's window and swapchain are still made on the frame thread when a display output
  changes; not measured (no monitors on the server).

In the code: core/src/bin/mypresenter.rs (apply_screens, make_target, close, screens_for, stage_now, own_now, Swap, settings_writer, answer_setup, the between-frames block), core/src/ndi_out.rs (open, close, runtime), core/src/studio.rs (Fix::Rate, Msg::Own, ask_core), core/src/clock.rs (retime), audio/src/lib.rs (set_rate, reroute), core/src/sound.rs (set_fps, set_routes), core/src/show.rs and core/src/cue.rs (rebase), core/src/persist.rs (Backups, Import, Restore), api/src/lib.rs (Server::rebind, Api::reload), api/src/server.rs (MOVED), api/src/hub.rs (reload), api/src/library.rs (lift_revisions), renderer/src/ndi.rs (sources), renderer/src/bin/ndi_watch.rs, ui/lib/api/client.dart (movedTo), ui/test/integration/hot_apply_test.dart.
