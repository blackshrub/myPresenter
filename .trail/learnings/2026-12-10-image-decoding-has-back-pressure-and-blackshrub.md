---
title: Image decoding has back pressure and prefetches only 40 slides ahead
author: Blackshrub
date: 2026-12-10
branch: decode-backpressure
id: l-67f331f5
scope: repo
status: active
src: agent
touches:
  - core/src/slides.rs
  - core/src/show.rs
  - core/src/bin/sweep.rs
  - core/src/bin/mypresenter.rs
---

## Decided
- The PC sweep of the PPT library grew to 27 GB of RAM: decoders filled an unbounded queue with
  decoded 8 MB images that nothing uploaded. The decoded-image channel now holds 4 (sync_channel),
  so decoders wait when uploads fall behind: about 56 MB in flight at most.
- Warming covers the next 40 slides from the live one and is queued again on every advance;
  requesting every image of a long PPT made it evict its own first slides from the 96-image budget.
- The sweep converts each slide once, waits for its images and uploads them before timing the
  render, as the core does in its slack (server: PPT library flat at 434-460 MB).

## Tried and ruled out
- Unbounded decode queue with uploads only in slack: no limit when slack is short.

In the code: core/src/slides.rs (Media::default sync_channel), core/src/show.rs (start_warm WARM_AHEAD, finish_media), core/src/bin/sweep.rs.
