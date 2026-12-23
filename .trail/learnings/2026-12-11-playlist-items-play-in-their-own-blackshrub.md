---
title: "Playlist items play in their own arrangement and next/previous skip disabled slides, as in ProPresenter"
author: Blackshrub
date: 2026-12-11
branch: item-arrangement
id: l-6b966bee
scope: repo
status: active
src: agent
touches:
  - core/src/show.rs
  - core/src/cue.rs
  - core/src/control.rs
  - api/proto/mypresenter/api/v1/api.proto
---

## Decided
- ProPresenter playlist items name the arrangement a song plays in for that service (the church's
  IBADAH: Doa Bapa Kami appears twice, as "9Ags" with 23 slides and as "Reprise" with 6). The core
  played every item in the presentation's selected arrangement. Now the item's arrangement sets the
  order (Show holds it; playing_order(p, arrangement)); a reference to a deleted arrangement falls
  back to the selected one, then to every group once, as ProPresenter does (many IBADAH items point
  to arrangements that no longer exist). Telemetry.arrangement says which one is in force.
- GoSlide may name the selected playlist's item it was clicked in (GoSlide.item), so a click plays
  in that item's order and moves the playlist position; without it the same presentation keeps its
  current order.
- Next and Previous skip disabled slides (the library has 148), and an item starts on its first
  enabled slide (or, stepping back, its last); an explicit GoSlide still shows a disabled slide.

In the code: core/src/show.rs (playing_order, Show.arrangement, enabled_from, switch with arrangement), core/src/cue.rs (go, go_item, GoSlide.item, Next/Previous, test items_play_their_arrangement_and_disabled_slides_are_skipped), api/proto (GoSlide.item, Telemetry.arrangement).
