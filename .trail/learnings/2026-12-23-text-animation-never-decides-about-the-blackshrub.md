---
title: "Text animation never decides about the background, and every background has the same four parts"
author: Blackshrub
date: 2026-12-23
branch: pilihan-mandiri
id: l-0a6f6181
scope: repo
status: active
src: agent
touches:
  - core/src/show/song.rs
  - latar/src/lib.rs
  - ui/lib/backgrounds/browser.dart
---

## Decided
The background of a song is a choice of its own (owner, 23 Dec 2026: "kenapa background jadi ikut hilang?"). No text animation, a slide transition of its own, a small logo or a slide without words leave it as it is. Only a chosen "off", a clear action or a picture that fills the screen takes it away. A wordless slide keeps the background of the words before it, because the church library has 23 songs with one in the middle or at the end.
The maker shows layers, filters, colors and the whole for every background. A church-year work is the first layer. Alone it keeps its old fast path, so its look and speed did not change.
## Tried and ruled out
Normalising glow, edge and grain of a work in the Rust check: it rewrote ready backgrounds and the catalogue test failed. The maker sets them to 0 instead.
## Watch out
A core before protocol 1.86 refuses layers beside a work, so the app does not offer them there. When the proto comments change, also run the code generator with --dart and the myPlan contract script, or the myplan check fails late.
In the code: core/src/show/song.rs (pictured, wordless), latar/src/lib.rs (alone), ui/lib/backgrounds/browser.dart (drawsOverArt).
