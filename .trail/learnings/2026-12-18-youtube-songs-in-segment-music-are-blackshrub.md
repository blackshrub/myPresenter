---
title: "YouTube songs in segment music are downloaded ahead one at a time and played from disk, never streamed"
author: Blackshrub
date: 2026-12-18
branch: feat/preset-elements-music
id: l-86b9a65d
scope: repo
status: active
src: agent
touches:
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/rundown.rs
  - core/src/music.rs
  - core/src/sound.rs
  - core/src/check.rs
  - core/src/segment.rs
  - tools/package/yt-dlp.sh
  - tools/package/yt-dlp.txt
  - tools/package/windows.ps1
  - tools/package/macos/dependencies.sh
  - tools/package/macos/bundle.sh
---

## Decided
- The owner first suggested streaming once without storing, then asked for zero tolerance to failed audio (18 Dec 2026). Streaming fails mid-song when the network or YouTube does, so the booth downloads each song's best audio (no re-encode) into the data folder's music folder and plays only local files. Later rounds of a loop play offline. Files unused for 30 days are removed.
- One download worker. Songs are queued when a link is saved, every 60 s for rundowns dated today or later, by a Readiness check and by the player; the next song goes first and the song on air ignores the backoff.
- A failed download is retried by the worker itself when its wait ends (30 s, 2 min, 10 min, 30 min), whether or not anyone asks again. Each try runs yt-dlp plain, then with QuickJS, then after updating a copy of the app's yt-dlp (at most every 6 h).
- A finished file is accepted only when FFmpeg opens it and its length is within 2 s of YouTube's.
- A failed song is a warning in Readiness, not a blocker: the booth keeps trying and the segment plays the songs that are ready.
- Every release carries yt-dlp's newest release: tools/package/yt-dlp.sh check, vm-build.sh --stage and the stable Mac build stop on an older pin.
- YouTube ads are not part of the audio file (they belong to YouTube's player), so they cannot interrupt.

## Tried and ruled out
- Parallel downloads or link lookups: YouTube answered 403 when three ran at once.
- QuickJS-ng's official macOS binaries: they need macOS 26 (minos 26.0). The Mac package builds a universal qjs from the 0.18.0 source with -mmacosx-version-min=13.0 instead.
- Letting the general soundtrack test accept links: it also feeds the media shelf, the backup bundle and playlist media items, so links leaked there.

## Watch out
- Before 18 Dec evening the worker retried only when something asked again, so a song could stay failed for a past or undated rundown. Keep Queue::retry in the idle wait.
- Real 403s still happen in QA a few times per album; the tiers and backoff recover them. Do not drop a tier because one test passes without it.
- A "Mix" link (list=RD...) gives one song; a watch link with a real playlist id gives the whole playlist.

In the code: core/src/music.rs (Queue, worker, download, run, update, prepare), core/src/check.rs (MusicDownloading, MusicFailed), core/src/sound.rs (`leaving` tracks stop for a video too), core/src/segment.rs skip_unready, Telemetry.music_downloads, tools/package/yt-dlp.txt pin.
