# API and state-sync research (prototypes only)

Small benches behind the API and data-model recommendation. Not production code.

- `bench/` (Rust): `codec` (wire formats on the real library), `transport` (loopback round trip and
  event streams: WebSocket, raw TCP, AF_UNIX, Windows named pipes, gRPC; `transport run ...` starts
  server and client as child processes and measures both), `sync` (plain structs, JSON Patch, event
  replay, Loro, Automerge, Yrs). `proto/mypresenter.proto` mirrors `engine::model::Presentation`;
  `src/pb.rs` is its pre-generated Rust code, so no machine needs protoc.
- `dart/` (Dart 3.14, AOT): `decode` (UI-side decode of the files `codec` writes), `client` (gRPC
  client for the transport driver), `yjs_interop` (pure-Dart Yjs reading Yrs).
- `dart_transport/`: the Dart client for WebSocket, TCP, AF_UNIX and named pipes. dart:io only, no
  packages, so it builds offline with Flutter's bundled Dart.
- `results/`: output of the last Linux run (Xeon Gold 6138 VM at 2.0 GHz, shared).
- `run.sh`: rebuilds and reruns everything on Linux. Needs the Dart SDK on `PATH` and
  `/scratch/work/pp-tools/library.json`, which holds the church's lyrics: keep it and the files the
  benches write under `/scratch/work/api-research-data` local.
- `pc-bench.ps1`: the transport bench on the church PC (Windows). Builds only the `transport` binary
  (`--no-default-features`: no codec or CRDT crates) into `CARGO_TARGET_DIR` (default
  `D:\mypresenter\target`), compiles the Dart client with `C:\dev\flutter\bin\cache\dart-sdk\bin\dart.exe`,
  runs WebSocket, TCP, named pipe and AF_UNIX with the Rust and the Dart client, and prints a table
  (also saved as `pc-bench-summary.md` in the target directory). Run:
  `powershell -ExecutionPolicy Bypass -File research\api\pc-bench.ps1`
