---
title: "The core's API: one WebSocket, protobuf or canonical JSON, replay ring, latest-only telemetry"
author: Blackshrub
date: 2026-12-10
branch: api
id: l-a54a22fe
scope: repo
status: active
src: agent
---

## Decided
- The API is the `api` crate: one WebSocket on axum, its own thread and current-thread tokio
  runtime, port 4710. The client's first frame (Hello) picks the format: binary is protobuf, text is
  canonical proto3 JSON; `?format=json|proto` overrides. Owner's decisions, 2026-12-11.
- Events carry seq; the hub keeps the last 1,000 in a ring. A client that resumes with a matching
  session and a gap inside the ring gets the missed events, otherwise a Snapshot. The broadcast
  receiver is created under the same lock that emitting takes, so replay and live events neither
  overlap nor leave a gap. Lagging past the buffer also gets a Snapshot.
- Telemetry goes through a watch channel (latest value only), sent when anything besides frame, time
  and wall clock changed; the listener's 64 KiB send buffer bounds how stale a slow client gets. In
  the test a client that read nothing while 2,000 frames went out received 33, the last one included.
- The client loop uses a biased select: events before responses, so an edit's event reaches its own
  client before Done.
- engine::model stays separate from the wire. `api::Library` holds presentations in an imbl::OrdMap
  with per-object revisions; edits are applied all-or-nothing by `Api::apply_edit` on the core thread.
  `pb::LiveCommand`, `pb::LiveEvent` and `pb::Telemetry` mirror `core::cue` case for case.

Measured (Xeon VM; examples in `api/examples/`): axum equals plain tokio-tungstenite (RTT p50 about
75 us, about 10% of a core at 1,000 messages/s). imbl::OrdMap edit with a snapshot held 7.3 us and
1.5 KB, plain Arc<Vec> 26 us and 22 KB, Arc<HashMap> 55 us and 68 KB, rpds 7.0 us. Converter: whole
library 22 ms plus 10 ms encode, median song 10 us plus 6.5 us, exact round trip.

Church PC (Windows 11, i7-12700F, run 48658064575, JSON payloads, research/api/pc-bench.ps1 on
branch api-research): WebSocket RTT p50/p99/p99.9 19.2/89.9/190.6 us from Rust and 35.1/161.8/275.5
us from Dart; at 1,000 events/s the core used 3.1 to 4.1% of a core, clients 3.3 to 4.7%. Raw TCP
16.6/82.8 us (Rust), 22.5/118.4 us (Dart). Named pipes 5.0/28.2 us Rust to Rust (Dart has no pipe
API). AF_UNIX 8.4/40.7 us (Rust), 16.7/90.4 us (Dart, works on Windows). At 30 events/s every
transport used 0.6% of a core or less. WebSocket p99 is 0.5% of a frame; AF_UNIX stays a possible
later step for the local UI only.

In the code: `api/src/server.rs`, `api/src/hub.rs`, `api/src/library.rs`, `api/src/lib.rs`,
`api/proto/mypresenter/api/v1/api.proto`, `tools/api-codegen/src/main.rs`, `api/tests/api.rs`.

## Tried and ruled out
- fastwebsockets: same latency, but `write_frame` makes one syscall per frame, 2.4 s of CPU per
  100,000 messages in a burst against 40 ms for tungstenite with feed.
- prost-build serde attributes for JSON: not canonical (enums as numbers, Rust-shaped oneofs, nulls);
  external tools would depend on our Rust types. pbjson is canonical, but decodes slower (median song
  209 us against 46 us).
- Plain Arc<HashMap> or Arc<Vec> snapshots: fine for speed, but every held snapshot keeps a copy of the
  whole pointer table.

## Watch out
- Binding 0.0.0.0 makes Windows Firewall ask once on the church PC; until someone allows it, only
  localhost clients connect.
- There is no authentication: anyone on the church network can control the show. External tools may
  control myPresenter, so decide on a token before the API is reachable from the guest Wi-Fi.
- pbjson's generated serde code is about 9,000 lines; regenerate with tools/api-codegen, never edit.
- core::cue::Cue borrows &Library; applying edits to the live show needs Arc'd documents.
