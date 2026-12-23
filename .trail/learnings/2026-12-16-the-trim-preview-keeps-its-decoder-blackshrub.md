---
title: The trim preview keeps its decoder open between seconds instead of seeking again each second
author: Blackshrub
date: 2026-12-16
branch: fix/trim-preview-stutter
id: l-3a5abd46
scope: repo
status: active
src: agent
touches:
  - core/src/editors.rs
  - renderer/src/video.rs
  - marketing/assets/demo/atur-pemutaran.mp4
---

## Decided
The trim preview (Atur pemutaran, and Putar pratinjau in the library) asks the core for one second of JPEG frames at a time and prefetches only the next second. Each second used to reopen the file, seek to the keyframe before it and decode on one background-priority thread. When that took longer than one second the preview froze at every second boundary. The core now keeps the decoder of a trim interval open and the next interval that starts where it ended continues from it. Moving previews decode with frame threads, min(cores, 4), the same limit as the Live software decoder. Stills stay on one thread.

## Tried and ruled out
More data per request or a larger prefetch does not help: the cost was decoding from the keyframe, which grows with the GOP length.

## Watch out
Measured on one server core: a 1080p video with a keyframe every 8 s grew from 0.3 s to 1.7 s per second inside each GOP; 4K HEVC took 1.3 to 2.3 s, and pure single-thread decode alone is about 1.05 s per second for 4K HEVC. After the change, through the core worker: 124-241 ms (1080p long GOP) and 366-551 ms (4K HEVC).
The kept decoder holds the file open. The worker drops it after 2 s without requests so Windows can replace the file.
For constant frame rate video each interval ends on a full set of 12 pictures, so the carried frame and the drain before the next packet only matter for variable frame rate video. No fixture covers that path.

In the code: renderer/src/video.rs Motion and poster_with; core/src/editors.rs spawn_media_posters (recv_timeout 2 s); test a_kept_trim_decoder_shows_the_frames_of_a_fresh_seek uses marketing/assets/demo/atur-pemutaran.mp4.
