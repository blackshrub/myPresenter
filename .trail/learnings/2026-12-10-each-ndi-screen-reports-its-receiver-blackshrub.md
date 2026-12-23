---
title: "Each NDI screen reports its receiver count and program/preview tally to the operator, polled twice a second"
author: Blackshrub
date: 2026-12-10
branch: ndi-tally
id: l-b3672b13
scope: repo
status: active
src: agent
touches:
  - renderer/src/ndi.rs
  - renderer/src/bin/ndi_check.rs
  - core/src/bin/mypresenter.rs
  - core/src/control.rs
  - api/proto/mypresenter/api/v1/api.proto
---

## Decided
- The owner (2026-12-11) wants each output monitor to show whether vMix has it on program and to warn
  when an NDI output has no receiver. Sender::tally() reads NDIlib_send_get_tally and
  NDIlib_send_get_no_connections without waiting; the core polls every 15 frames (receivers and tally
  change slowly) and sends Telemetry.outputs {screen_id, receivers, program, preview}; the soak and
  run reports print them.
- ndi_check (render-check's NDI round trip) now also proves the path on a real NDI runtime: a
  receiver sets program tally with NDIlib_recv_set_tally, and the sender must see 1+ receivers and
  program, or the check fails.
## Watch out
- Whether vMix sends tally back for NDI inputs is not verified yet: our test sources are not vMix
  inputs, and changing vMix's production inputs is not ours to do. The UI must read well when tally
  is unknown (receivers known, program never set).

In the code: renderer/src/ndi.rs (Tally, Sender::tally, Ndi::receive_tallied), renderer/src/bin/ndi_check.rs, core/src/bin/mypresenter.rs (ndi_outputs, describe_outputs), core/src/control.rs (telemetry outputs), api/proto (OutputState).
