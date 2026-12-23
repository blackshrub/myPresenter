---
title: "Core-to-client API and state sync: WebSocket with protobuf messages, core-owned plain structs"
author: Blackshrub
date: 2026-12-10
branch: api-research
id: l-ac4a35ce
scope: repo
status: active
src: agent
---

## Decided
Recommended, pending the owner's answer:
- One WebSocket endpoint (axum on tokio) for every client: the Flutter UI on 127.0.0.1, browsers and
  tablets on the LAN. Commands, acks and events share one ordered connection, so a client always sees
  the events a command caused before its ack.
- Messages are defined once in a .proto file. The Flutter UI gets binary protobuf frames, browsers
  and tools get the proto3 JSON form of the same messages on the same endpoint. Rust and Dart types
  are generated from that one file (prost pre-generated, protoc_plugin for Dart).
- The core stays the only owner of state: plain serde structs (engine::model), changed only by
  commands. Each applied change becomes a small versioned event with the old value kept, appended to
  a change log. Undo and redo walk that log; clients resync from a revision number.
- The UI never loads the whole library: it gets an index first and fetches presentations on demand.
- Events are batched to the frame clock, one message per tick per client. CPU cost is per wakeup,
  not per byte.

Measured on the server (Xeon Gold 6138 VM, 2.0 GHz, shared, load about 15 to 20; numbers in
research/api/results): the whole library is 10.6 MB as JSON and 5.0 MB as protobuf, but both
deflate to about 1.1 MB. Dart AOT decode of the whole library: JSON about 0.31 s with typed
objects, protobuf 0.17 s. A slide event is 207 bytes JSON (Dart decode 1.6 us) or 108 bytes
protobuf (1.0 us). Dart client round trip over WebSocket p50 172 us, p99 0.54 ms; gRPC unary p50
333 us. At 1,000 events/s the Dart client used 19% of a core over WebSocket JSON and 32% over gRPC
server streaming.

In the code: `research/api/bench/proto/mypresenter.proto` (message schema mirroring
`engine/src/model.rs`), `research/api/bench/src/bin/codec.rs`, `research/api/bench/src/bin/transport.rs`,
`research/api/bench/src/bin/sync.rs`, `research/api/dart/bin/decode.dart`, `research/api/run.sh`.

## Tried and ruled out
- gRPC (tonic) as the transport: unary round trip 2.5 times WebSocket, Dart client CPU 1.6 times,
  and browsers need gRPC-Web or Connect. A bidirectional gRPC stream matches WebSocket latency but
  adds HTTP/2 for nothing.
- MessagePack: Dart msgpack_dart (last release January 2023) decodes no faster than dart:convert.
- CBOR: the Dart cbor package decodes 8 to 10 times slower than JSON.
- FlexBuffers/FlatBuffers: fastest lazy reads in Dart, but slow to encode in Rust and builder code
  for the whole model; fetching presentations on demand gets the same benefit.
- Cap'n Proto: no maintained Dart library (capnproto 0.2.0 from 2021).
- WebTransport, zenoh, iroh: no first-party Dart support; WebTransport needs certificates, and
  nothing in a LAN control API needs QUIC.
- CRDTs as the core model for now: on the real library Loro needs 39 MB after load and 69 MB once
  every document is read (plain structs: 22.6 MB), Yrs 212 MB, Automerge 1.5 s to load and 21 s
  to import. Their Dart bindings are young: loro_crdt 0.1.0 (one maintainer, compiles Rust in a
  build hook), automerge 0.0.0, and yjs_dart 1.1.15 fails a two-replica text edit even between
  two Dart copies (38 characters expected, 92 received; research/api/dart/bin/yjs_interop.dart).
  If simultaneous editing on two machines or offline editing is ever needed, Loro in the core is
  the candidate; the UI stays a thin client either way.

## Watch out
- Windows numbers are missing. Loopback TCP versus AF_UNIX was 61 to 72 us versus about 20 us p50
  on Linux.
  Dart supports AF_UNIX on Windows since 3.11 (February 2026), tokio does not (issue 2201 is open),
  and Dart has no named-pipe API. Keep the framing independent of the socket type and measure on
  the church PC before switching.
- A retrying connect to a localhost port in the ephemeral range can connect to itself; bench and
  test ports sit below 32768.
- tungstenite has no permessage-deflate. Over Wi-Fi a whole-library transfer would be 10.6 MB as
  JSON; protobuf halves it, compression would cut it to about 1.1 MB.
- yrs and Loro keep an empty JSON list as a plain value unless the converter makes it a container;
  elements added later would then not merge.
