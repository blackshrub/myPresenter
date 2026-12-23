---
title: "OMT measured against NDI: matches Advanced on still slides only, not adopted"
author: Blackshrub
date: 2026-12-11
branch: omt-eval
id: l-cf321051
scope: repo
status: active
src: agent
touches:
  - docs/perf/omt.md
  - tools/omt-bench/omt_bench.c
  - core/src/ndi_out.rs
---

## Decided
- Open Media Transport is not adopted under the owner's rule (adopt only if it matches or beats the
  paid NDI Advanced SDK). omt_send takes VMX1 frames we compressed with libvmx, so a still slide
  costs 2.6-2.8 ms of CPU per frame of three 1080p screens against 27.6-30.4 ms with standard NDI.
  But VMX has no GPU encoder and costs 1.4-2.0 times NDI's CPU per moving frame in a paced loop
  (34-49 against 25-26 ms for three screens), so over video OMT is at best equal to standard NDI.
  Details and the comparison table: docs/perf/omt.md.

## Tried and ruled out
- vmx-rs (community Rust VMX with a wgpu DCT): its GPU path used 10-16 ms of CPU per 1080p frame,
  no less than its CPU path.
- One VMX codec thread instead of OMT's two: less CPU (34-41 ms for three screens) but three
  screens no longer fit in a 29.97 fps frame.

## Watch out
- A frame compressed once must get VMX_SetQuality first: the encoder starts at quality 80 (43 dB,
  alpha error 49 on the keyed lyric) and only reaches 98 after a dozen frames.
- omt_send_connections counts connections, and a receiver taking sound opens two.
- On Linux libomtnet aborts without avahi-daemon (null client to avahi_service_browser_new); the
  bench needed a two-line local patch. OMT network tests run in `unshare -n` like NDI's.
