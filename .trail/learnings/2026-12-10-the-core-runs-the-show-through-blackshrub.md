---
title: "The core runs the show through the cue engine and takes API commands at frame boundaries, on localhost until the API has a token"
author: Blackshrub
date: 2026-12-10
branch: wire-api
id: l-ce337589
scope: repo
status: active
src: agent
touches:
  - core/src/bin/mypresenter.rs
  - api/src/server.rs
---

## Decided
- The core binary drives the show only through core::cue::Cue: the autopilot (--advance) and soak
  send Next / GoSlide like any client, so there is one path for every change and every change
  becomes an API event. --advance 0 turns the autopilot off and --seconds 0 runs until closed.
- API commands queue on an mpsc channel and are applied by the frame thread at the start of the next
  frame, before rendering: a command's round trip is mostly the wait for that frame (median 21 ms,
  max 37-40 ms at 29.97 on the server). Telemetry is sent after each frame renders.
- The API listens on 127.0.0.1:4710 by default. It has no authentication yet, and external tools may
  control the show, so binding the church network (--api 0.0.0.0:4710) waits for the owner's
  decision on a token. A port already in use logs and the show runs without the API.
- Library edits through the API are rejected ("editing is not connected to the live show yet"):
  the cue engine borrows &Library while api::Library hands out Arc'd presentations; wiring edits
  needs the cue engine to hold Arc'd documents, done with the editor (M3).
- A JSON request that fails to decode (e.g. an enum value from a newer schema) is answered with its
  own id when it can be read, so an external tool waiting for that id does not hang.
## Watch out
- proto3 JSON omits default values: slideChanged for index 0 has no "index" field; clients read a
  missing number as 0.

In the code: core/src/control.rs (command, event, telemetry), core/src/bin/mypresenter.rs (Cue, api::start, command queue, telemetry), api/src/server.rs (request_id).
