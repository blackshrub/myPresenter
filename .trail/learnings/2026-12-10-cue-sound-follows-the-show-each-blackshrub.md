---
title: "Cue sound follows the show each frame; it plays where the computer's settings say, and test runs pass silent settings"
author: Blackshrub
date: 2026-12-10
branch: sound-note
id: l-20cd4d50
scope: repo
status: active
replaces: l-82540106
src: agent
touches:
  - core/src/sound.rs
  - core/src/show.rs
  - core/src/cue.rs
  - core/src/bin/mypresenter.rs
---

## Decided
- Sound is declarative, like the picture: each frame the show says what should sound (the
  background video, the live slide's videos unless the slide layer is clear, and the audio track
  from an audio playlist) and core::sound::Sound makes the mixer match: new sounds open on a worker
  thread, video sound starts at its video's epoch (a start in the past skips ahead, so sound and
  picture stay together), anything no longer wanted fades out in 0.3 s; each sound on and off is
  logged. A slide video opened again gets a new MediaId, which restarts its sound.
- The audio track is show state (Show.audio): PlayAudio replaces it, Clear(Audio) and Clear(All)
  stop it (the owner chose ProPresenter parity for F1), and it stays when another presentation goes
  live.
- Where it plays is a per-computer setting (settings.json audio.output, channels, delay, gain, ndi),
  default the Windows default output (the Radial on the church PC, which the owner chose), NDI audio
  off. This replaces the first version's rule of no output unless a flag named one: the owner wants
  the app universal and configurable, so the safety moved to the test workflows, which pass their own
  settings with output "" (render-check and soak run the core on the church PC, sometimes during
  events).
## Watch out
- A looping background's audio loops at its own length; if the audio stream is a few ms longer or
  shorter than the video, the two drift apart by that much per loop.

In the code: core/src/sound.rs (Sound::sync, Want), core/src/show.rs (Show.audio, Cache::sounding), core/src/cue.rs (PlayAudio), core/src/settings.rs (Audio), core/src/bin/mypresenter.rs (routes, device, gain), .github/workflows/render-check.yml and soak.yml (silent settings).
