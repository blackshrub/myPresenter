---
title: "Updates fetch only changed files instead of Velopack deltas, and F3 has its own way back"
author: Blackshrub
date: 2026-12-22
branch: main
cost: { minutes: 1, tokens: 4202 }
id: l-55cde388
scope: repo
status: active
src: agent
touches:
  - core/src/update/reuse.rs
  - core/src/show.rs
  - tools/package/ffmpeg-windows.sh
---

## Decided

- An update copies unchanged files from the package it already has and fetches the rest with range requests. The SHA-256 and the Ed25519 signature of the whole package are still checked.
- The background that F3 turns off comes back through its own command, and the core reports whether it is off. The operator window only shows that state.
- Lyric backgrounds stay in the installer (owner, 22 December 2026), as files beside the program instead of inside it.
- "Terapkan ke Live" is the main button for a correction on air (owner, 22 December 2026).
- The FFmpeg in the Windows installer is our own LGPL build with only the parts the app calls.

## Tried and ruled out

- Velopack deltas: the package rebuilt from a delta has the same files but another SHA-256, so the signature check always fails. Velopack also replaces its updater program before the app can check the package.
- Undo as the way back after F3: it also brought back an old Stage message and old music.

## Watch out

- A new protocol version also changes the shared myPlan example. Run `pnpm contract` in apps/myplan, or the myPlan check stops after ten minutes of other checks.
- The live frame test drops a frame when another build runs beside it. Run it alone before you look for a cause.
- The Mac saves little on an update, because each release signs every program again.
- Recovery after a crash was tested on Linux only. The graphics card, the NDI receivers and the sound of the booth are still to be tried.
