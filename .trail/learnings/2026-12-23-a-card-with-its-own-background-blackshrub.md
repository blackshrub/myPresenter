---
title: A card with its own background keeps following its display preset
author: Blackshrub
date: 2026-12-23
branch: kartu-ikut-preset
id: l-3fcc991c
scope: repo
status: active
src: agent
touches:
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/convert.rs
  - api/src/pb.rs
  - api/src/server.rs
  - core/src/bin/mypresenter.rs
  - core/src/bin/mypresenter/edits.rs
  - core/src/cue/deck_tests.rs
  - core/src/persist.rs
  - core/src/presets.rs
  - core/src/presets/gkbj.rs
---

## Decided
A card that chose only a background or movement stores just that and is laid over its preset when it is shown. The core is the one place that finds the card's own part in a whole copy: on every save of a rundown or template, and once when the library opens for cards of older versions. The result of that opening is saved, because a preset keeps only 12 earlier versions and a later start could no longer recognise the copy.

In the code: `core/src/presets/card.rs` (`over`, `own`, `follow_saved`, `follow_all`), `cardOver` in `ui/lib/editors/look_editor.dart`, shared examples in `contracts/presenter/card-on-preset.json`, field `DisplayPreset.own` (1.84).

## Tried and ruled out
- Rewriting the cards when a preset is saved: undo, templates and rundowns edited offline in myPlan bring the old copy back.
- A three-way merge with a stored base copy: the merge would live in Rust and Dart, and templates have no base.
- Finding the card's own part in Dart too: two versions of the comparison drift apart. Dart only draws the result.

## Watch out
- A card whose text or position was changed keeps its whole layout and does not follow the preset. That is the rule for "Atur di kartu".
- Copies of before 1.84 left out the preset's own mood and background, so they are compared without those as well.
- A chosen background must list its screen in `own.backgrounds`, or a file the preset gets later covers it.
