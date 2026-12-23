---
title: "ProPresenter's stage-only slide destination and the Clear All clear group are honoured; destinations are per slide"
author: Blackshrub
date: 2026-12-11
branch: parity-actions
id: l-9e8bfcf1
scope: repo
status: active
src: agent
touches:
  - engine/src/import/propresenter.rs
  - engine/src/model.rs
  - core/src/show.rs
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/convert.rs
---

## Decided
- The church's library uses two ProPresenter actions the importer used to drop as Other: a "Clear
  All" clear group (12 slides, every group start of "Tak Ku") and slide destinations (16 "All" in
  "Gita Sorga Bergema 1", 1 "Stage Only" on the first slide of "Terpujilah nama-Mu Tuhan").
- Action::ClearGroup { name }: "Clear All" (case-insensitive) clears background, props and the audio
  track, like a Clear action with target all (which now clears audio too); the slide carrying it
  stays on air. No clear group definitions exist in the copied ProPresenter data, so other names do
  nothing.
- Action::SlideDestination { stage_only }: a stage-only slide shows on stage screens only; the
  audience screens keep what they showed before it (Show::audience_view), and when a normal slide
  follows, the audience transitions from that, not from the stage-only slide it never saw. Clearing
  while a stage-only slide is current fades out the audience's slide. Treated per slide ("All" is a
  no-op).
## Watch out
- Whether ProPresenter keeps "stage only" as a mode for the slides after it (until an "All") is not
  verified; per slide was chosen so the audience can never be left stuck. Check the Terpujilah song
  in ProPresenter on the church PC if it matters.

In the code: engine/src/import/propresenter.rs (ClearGroup, SlideDestination), engine/src/model.rs, core/src/show.rs (enter, audience_view, stage_only, audience_hold), core/src/cue.rs (test stage_only_slides_and_the_clear_all_group), api/proto (Action.clear_group, Action.stage_only).
