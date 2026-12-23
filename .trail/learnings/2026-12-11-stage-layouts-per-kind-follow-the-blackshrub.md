---
title: "Stage layouts per kind follow the owner, not the library: Full for announcements, Slide for decks, Lirik for songs and scripture; the cutover renames Khotbah t…"
author: Blackshrub
date: 2026-12-11
branch: autolook2
id: l-8df4e1df
scope: repo
status: active
src: agent
touches:
  - core/src/bin/mypresenter.rs
  - core/src/cue.rs
  - core/src/persist.rs
  - core/src/prep.rs
  - core/src/secrets.rs
  - core/src/show.rs
  - core/tests/autolook_library.rs
  - core/tests/data/church-autolook.json
  - engine/src/bin/spelling_pass.rs
  - engine/tests/spelling_pass.rs
---

## Decided
- Owner (2026-12-11), over what the library does most: on the singers' Stage Screen, announcements
  and videos (Full picture) show "Full" (B), sermon and presentation decks show "Slide" (C), songs
  and scripture "Lirik" (A). The data alone picked Slide for pictures (it mixes decks and
  announcements). These are defaults in code (STAGE_DEFAULTS); settings.json auto.stage_layouts
  still overrides. They apply only on a stage screen whose learned choices are among Lirik, Full and
  Slide, where the library has the layout, so Multiview keeps Multiview and other churches' libraries
  are untouched.
- Picture slides of the PPT library are the Presentation kind (decks); imported PPTX/PDF decks join
  it once slides carry source_text. A deck takes the Full picture look unless settings name one.
- The cutover pass renames Khotbah to "Full Picture" by default (owner), not "Layar Penuh".

## Watch out
- A slide's own stage action still wins: 394 announcement-type picture slides carry "Slide" and
  1,264 PPT picture slides carry "Full" in the church library, so the defaults reach the slides
  without one (356 full-picture, 1,823 deck slides). Removing those actions is the owner's call.

In the code: core/src/show.rs (Kind::Presentation, kind, STAGE_DEFAULTS, AutoRules::learn and
look), core/src/cue.rs (stage_layouts_follow_what_the_slides_show), core/tests/autolook_library.rs,
core/tests/data/church-autolook.json (DBU VIDEOS FOR LK3, Laporan_Majelis_Gereja_Images),
engine/src/bin/spelling_pass.rs (DEFAULT_RENAMES).
