---
title: "Audio telemetry for the operator's audio area; an audio interface missing at start is retried until it appears"
author: Blackshrub
date: 2026-12-11
branch: audio-telemetry
id: l-ddda76d9
scope: repo
status: active
src: agent
touches:
  - audio/src/device.rs
  - audio/src/wasapi.rs
  - audio/src/source.rs
  - core/src/sound.rs
  - core/src/bin/mypresenter.rs
  - api/proto/mypresenter/api/v1/api.proto
---

## Decided
- Telemetry.audio_state gives the UI's audio area (docs/ui) what it shows: the track's elapsed time
  and length, the videos whose sound is on air, this frame's peak per channel in dBFS at the output
  (after the device gain; else the first NDI screen's sound), a clip flag, and the device with
  whether it plays and its description or error. Peaks change every frame while sound plays, so
  clients then get telemetry each frame; latest-only keeps slow clients current.
- device::Config.keep_trying (the core sets it): when the Radial or another interface is missing at
  start, the device thread keeps retrying every second instead of failing, so a service gets its
  sound once it is plugged in; Stats.playing says whether the stream runs. Before, a device missing
  at start meant no sound until the core restarted. Tools (audio_play) still fail at once.
- Source.duration comes from the file's container duration.

In the code: audio/src/device.rs (Config.keep_trying, Stats.playing), audio/src/wasapi.rs (retry on first failure), audio/src/source.rs (duration), core/src/sound.rs (Sound::playing, peaks, test peaks_are_dbfs), core/src/bin/mypresenter.rs (meter, AudioState), api/proto (AudioState).
