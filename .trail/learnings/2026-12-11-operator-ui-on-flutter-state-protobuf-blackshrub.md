---
title: "Operator UI on Flutter: state, protobuf, keys, window, tests"
author: Blackshrub
date: 2026-12-11
branch: ui-app
id: l-968920a0
scope: repo
status: active
src: agent
touches:
  - ui/lib/state/show.dart
  - ui/lib/api/client.dart
  - ui/lib/show/show_screen.dart
  - tools/api-codegen/src/main.rs
  - ui/windows/runner/win32_window.cpp
  - ui/tool/gen_tokens.dart
  - ui/bench/preview/test/preview_test.dart
  - ui/lib/show/air_pane.dart
---

## Decided
- State: plain Flutter Listenables (ValueNotifier slices in ShowController), no package. Measured with one widget tree (120 tiles, 2 timers, 30 telemetry/s, ui/bench/state, debug JIT, Xeon): ValueNotifier 0.25 ms per update, state_beacon 4.0 0.21, signals 7.1 0.30, Riverpod 3.5 0.57, Bloc 9.1 1.1. All stay current every frame; the fastest three are equal within noise, so zero dependencies and Flutter-team maintenance decide. Telemetry is cut into slices that notify only on change: Air (what is on air) changes a few times a minute, timers in whole seconds, the meter at 10 Hz (highest peak of each 100 ms window).
- Protobuf: package:protobuf 6.1 + protoc_plugin 25.1. tools/api-codegen --dart sends protox's descriptors to protoc-gen-dart as a plugin request, so no protoc; output is byte-identical to protoc 37's. Generated Dart is committed in ui/lib/api/pb like api/src/pb.rs.
- Frames of 32 KiB or more decode in Isolate.run (owner); the church Snapshot is 124 KB and costs 8.7 ms on the UI isolate. Frames are handled strictly in order through one future chain.
- Space sends the target the NEXT tag shows (explicit GoSlide/GoItem computed in the UI), because the core's Next does not skip disabled slides (148 in the church library). While a command is unanswered the next press chains from it; the NEXT tag stays on the target until the grey sent frame takes over at 150 ms, so a normal round trip never blinks the frame off.
- Window: the Windows caption stays native (dark, coloured bg-base/text-1 through DWM attributes, Windows 11), the app bar sits below it; minimum 1024 x 560 epx via WM_GETMINMAXINFO; opens maximized. Reduced motion is read with SystemParametersInfoW(SPI_GETCLIENTAREAANIMATION) over FFI and polled every 5 s.
- Tokens: tool/gen_tokens.dart writes lib/design/tokens.g.dart from docs/ui/prototype/tokens.css; test/tokens_test.dart fails when they drift.

In the code: `ui/lib/state/show.dart`, `ui/lib/api/client.dart`, `ui/lib/show/show_screen.dart`, `tools/api-codegen/src/main.rs`, `ui/windows/runner/win32_window.cpp`, `ui/bench/state/test/bench_test.dart`.
- Previews come from the core as downscaled frames in shared memory, shown by a small Windows plugin as a Flutter external texture (pixel buffer first; a DXGI shared handle later if the copy ever matters). No pixel passes through Dart.
- Measured on this server (T4, Xeon Gold 6138), 4 previews of 640x360 at 29.97 fps: core GPU readback plus copy into a shared mapping 3.8 ms median per frame (GPU wait, overlaps the NDI batch it would join), 11.5 % of one core, 900 KB per preview frame. JPEG q80 with the image crate's encoder: 34.7 ms per frame for the 4 (misses the frame) and 99 % of a core, 26 KB per preview. In the UI process (debug JIT, sender in the same process): raw RGBA over a local WebSocket plus decodeImageFromPixels 0.6 ms per preview and about 1.2 cores; JPEG plus instantiateImageCodec 7.3 ms per preview and about 1 core.

In the code: `ui/bench/preview/test/preview_test.dart` (UI side; core side in /scratch/work/preview-bench, not kept), `ui/lib/show/air_pane.dart` (Monitor, the stand-in until previews exist).

## Tried and ruled out
- window_manager 0.7.2 (snap layouts through its WindowCaption): its nativeapi dependency builds C++ in a Dart build hook even for flutter test, which fails on any machine without GTK, X11 and Xi headers (this server). bitsdojo_window: last release 2023-12, no snap layouts. A merged custom title bar (child HWND returning HTTRANSPARENT, HTMAXBUTTON for snap layouts, hover state sent to Dart) needs testing on Windows first.
- GestureDetector onDoubleTap on playlist rows: holds every single click back 300 ms; Pressable now acts on the first click and treats a second within kDoubleTapTimeout as the double click.
- Frames over a second WebSocket (JPEG or raw): a core's worth of decoding and copying in the UI process, plus garbage per frame.
- Receiving the core's NDI outputs in the app: the app would itself count as an NDI receiver, so the receiver counts the operator reads would lie; it also needs the NDI runtime and misses display outputs such as the stage monitor.
- The core drawing previews into a child window of the app: no Flutter menu, tooltip or dialog could draw over a monitor (airspace), and resizing would have to be synced across processes.

## Watch out
- The Show root must be a FocusScope: a text field that unfocuses (Esc, Enter) hands focus to the nearest scope, and with a plain Focus that was the app's root scope above the Shortcuts, so no key drove the show until a click.
- Isolate.run with a closure inside a method captures `this` (unsendable futures): keep the closure in a top-level function.
- In testWidgets, real I/O (File.readAsBytes, FontLoader.load) never completes in the fake zone: read synchronously or wrap in tester.runAsync. The real-core test uses LiveTestWidgetsFlutterBinding plus setSurfaceSize and tester.view for the size.
- pkill -f / pgrep -f with a pattern that appears in your own command line kills your own shell (exit 144): use a bracket pattern like '[f]lutter_tester'.
- Goldens are Linux renders with Selawik (OFL, Segoe UI metrics) and skip elsewhere; Selawik lacks U+2212, so the remaining-time minus shows as a box in goldens only.
- Impeller is on by default on Windows in Flutter 3.50 (flutter_windows_engine.cc); GPU-surface textures with DXGI shared handles display there (flutter#190774 shows one in use), but snapshotting one crashed until August 2026. Test on the church PC before choosing that path.
