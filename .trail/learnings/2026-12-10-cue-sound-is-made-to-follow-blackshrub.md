---
title: "Cue sound is made to follow the show each frame, and is silent unless an output is named"
author: Blackshrub
date: 2026-12-10
branch: cue-sound
id: l-82540106
scope: repo
status: active
src: agent
touches:
  - core/src/show.rs
  - core/src/cue.rs
  - core/src/bin/mypresenter.rs
  - api/proto/mypresenter/api/v1/api.proto
---

## Decided
- Sound is declarative, like the picture: each frame the show says what should sound (the
  background video, the live slide's videos unless the slide layer is clear, and the audio track
  from an audio playlist) and core::sound::Sound makes the mixer match: new sounds open on a worker
  thread, video sound starts at its video's epoch (the clock time of its first frame; a start in the
  past skips ahead, so sound and picture stay together), anything no longer wanted fades out in
  0.3 s. A slide video opened again gets a new MediaId, which restarts its sound.
- The audio track is show state (Show.audio): PlayAudio {audio playlist id, index} replaces it,
  Clear(Audio) or Clear(All) stops it; it stays when another presentation goes live. The API gained
  play_audio, audio_changed, Telemetry.audio and Snapshot.audio_playlists (additive, protocol 1.x).
- No output unless named: the device only with --audio-device (default = the Windows default
  output), NDI audio only with --ndi-audio. render-check and soak run the core on the church PC,
  sometimes during events; a default device would send video sound through the Radial into the
  church mixer. Which outputs carry sound in services is the owner's call (open question).
- A missing or failing device is logged and the show runs without it.
## Watch out
- A looping background's audio loops at its own length; if the audio stream is a few ms longer or
  shorter than the video, the two drift apart by that much per loop.

In the code: core/src/sound.rs (Sound::sync, Want), core/src/show.rs (Show.audio, Cache::sounding), core/src/cue.rs (PlayAudio, AudioChanged), core/src/videos.rs (id), renderer/src/lib.rs (video_epoch), core/src/bin/mypresenter.rs (routes, device), api/proto (play_audio, audio_changed, audio, audio_playlists).
