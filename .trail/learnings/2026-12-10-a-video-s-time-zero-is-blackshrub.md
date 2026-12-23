---
title: "A video's time zero is when it is first shown, not when the core started"
author: Blackshrub
date: 2026-12-10
branch: video-epoch
id: l-6fc475b1
scope: repo
status: active
src: agent
touches:
  - renderer/src/video.rs
---

## Decided
- VideoSource::frame_at measured frame times (from the start of the file) against the core's
  clock (from the start of the process). A background opened at clock 500 s therefore took every
  frame since 0 as overdue and fast-forwarded about 8 frames per tick for roughly a minute. Each
  video now takes the clock time of its first frame_at as its epoch and plays from its beginning.
  Render-check never showed it: its background opens at t = 0.

## Watch out
- The audio work's A/V sync maps media time to the frame clock: it must use the same epoch (the
  first frame shown) when the audio branch is merged; check with av_check.

In the code: renderer/src/video.rs (VideoSource::epoch, frame_at, test a_video_opened_late_starts_at_its_beginning).
