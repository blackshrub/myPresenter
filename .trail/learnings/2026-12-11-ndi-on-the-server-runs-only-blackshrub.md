---
title: "NDI on the server runs only inside its own network namespace, and three async sends cost a third more CPU than sending one after another"
author: Blackshrub
date: 2026-12-11
branch: gpu-priority
id: l-75986d28
scope: repo
status: active
src: agent
touches:
  - docs/perf/gpu-contention.md
  - renderer/src/bin/ndi_check.rs
  - renderer/src/ndi.rs
  - core/src/bin/mypresenter.rs
---

## Decided
- NDI measurements on the server run inside `unshare -n` with only loopback up: NDI's config
  (adapters.allowed 127.0.0.1) does not stop a sender listening on 0.0.0.0:5960 and :5961, and the
  server faces the internet. Receivers there find sources through networks.ips "127.0.0.1" (no
  multicast for mDNS in the namespace). SDK 6.4.0 in /scratch/work/ndi-sdk (env.sh,
  config-direct); the owner accepted the licence. Check `ss` on the host for 5950-5999 after.
- Measured there: one 1080p UYVA screen costs the same CPU sent synchronously or asynchronously
  (13 ms a frame); three screens cost 38.3 ms a frame asynchronously against 28.9 ms one after
  another. In the core that is 14-25 points of a core more than the old synchronous sends, which
  in exchange skipped 91 frames in 150 s over video. The next step is one sender thread of our own
  doing the three synchronous sends in order.

## Watch out
- A watcher loop using `pgrep -f "<command>"` matches the shell that started it and never ends;
  watch a recorded pid instead.

In the code: renderer/src/bin/ndi_check.rs (three-screen bench, --watch), renderer/src/ndi.rs (send_uyva_async), core/src/bin/mypresenter.rs (NDI section), docs/perf/gpu-contention.md.
