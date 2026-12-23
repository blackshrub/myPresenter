---
title: "A typed Bible passage goes in after the live item and starts like the church's own scripture slides"
author: Blackshrub
date: 2026-12-11
branch: bible-ui
id: l-1ccb7b94
scope: repo
status: active
src: agent
touches:
  - ".github/workflows/ui-build.yml"
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/pb.rs
  - api/src/scripture.rs
  - ui/.gitignore
  - ui/lib/l10n/app_en.arb
  - ui/lib/l10n/app_id.arb
  - ui/lib/l10n/strings.dart
  - ui/lib/l10n/strings_en.dart
  - ui/lib/l10n/strings_id.dart
---

## Decided
- Ctrl+K answers Bible references ("yoh 3:16-17") and words ("kasih setia") in this build. Enter makes the scripture presentation (MakeScripture), inserts it in the playlist right after the live item and cues its first slide; nothing reaches the screens until Space. Right after the live item, because the cue engine keeps the live item by its index: inserting before it would shift what Next plays.
- The first slide gets what most of the library's presentations do on their first slide, counted per kind with "no action" as one choice: the look (Ayat 197 of 385 in the church's Ayat library) and, per stage screen, the layout (Stage Screen Lirik 220; Multiview left alone, 281). Without it a typed verse went on air under the Khotbah look, unlike every prepared reading.
- Word-search hits carry the reference with Indonesian book names: a Bible's own names (CUVS, 约翰福音 3:16) do not parse back.
- TB2 stays listed (FaithFlow has only its New Testament); the palette says so under the translation row and when a passage is outside it.

In the code: `ui/lib/show/search.dart`, `ui/lib/state/show.dart` (addScripture), `api/src/scripture.rs` (house_start, search), `ui/test/integration/core_test.dart`, `.github/workflows/ui-build.yml`.

## Tried and ruled out
- Copying the most common exact set of first-slide actions: "no actions" wins with 74, though 197 presentations switch to the Ayat look.
- A temporary "Not in playlist" item (ia.md's plan for songs): the slides pane only shows playlist items, and a reading added during the service belongs in its order anyway.

## Watch out
- Word search returns at most 50 hits in Bible order (Kejadian first): a test must not expect Mazmur among them.
- The writing checker flags "Testament" in English UI text: the strings say "Matthew to Revelation" instead.
- ui/test/failures holds golden diff images per run; it was committed by mistake and is now ignored.
