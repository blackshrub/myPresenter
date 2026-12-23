---
title: "Playlists can hold stage notes: reminders the operator sees and may send; stepping through the playlist skips them"
author: Blackshrub
date: 2026-12-11
branch: stage-note
id: l-7421ee52
scope: repo
status: active
src: agent
touches:
  - engine/src/model.rs
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/convert.rs
  - core/src/cue.rs
---

## Decided
- The owner (2026-12-11) approved "stage note" playlist items, from the UI research: their only saved
  ProPresenter message is a reminder to the worship leader about the intercessory and offering
  prayers, so reminders belong at their place in the order of service. PlaylistItem::StageNote {text}
  (API: PlaylistItem.stage_note) is myPresenter's own; ProPresenter has no equivalent, so the
  importer never makes one.
- A stage note never goes live and never reaches the stage by itself: the UI highlights it when the
  service reaches it and the operator may send it as a stage message. Next/previous item steps over
  it like a header.

In the code: engine/src/model.rs (PlaylistItem::StageNote), api/proto (stage_note), api/src/convert.rs, core/src/cue.rs (go_item, navigation test).
