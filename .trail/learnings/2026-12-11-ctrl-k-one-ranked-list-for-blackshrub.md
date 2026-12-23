---
title: "Ctrl+K: one ranked list for songs, lines, Bible, actions; songs outside the playlist play through GoSlide"
author: Blackshrub
date: 2026-12-11
branch: palette
id: l-7d4b8be7
scope: repo
status: active
src: agent
touches:
  - api/examples/search.rs
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/pb.rs
  - api/src/search.rs
  - docs/guide/en/02-going-live.md
  - docs/guide/en/08-bible.md
  - docs/guide/en/17-keys.md
  - docs/guide/id/02-going-live.md
  - docs/guide/id/08-bible.md
  - docs/guide/id/17-keys.md
  - ui/lib/show/search.dart
  - ui/lib/show/keys.dart
  - ui/lib/show/show_screen.dart
  - ui/lib/show/playlist_pane.dart
  - ui/lib/state/show.dart
---

## Decided
- Ctrl+K is one ranked list without groups (the prototype has none, so Tab still only moves between the field and the translations). Rank: the title is the query, starts with it, holds it, a lyric line holds it, every word somewhere; Bible verses found by their words rank with "every word" because SearchScripture matches every word in any order. Within a rank: the Bible passage, playlist items, actions, the library (12 at most, so verses stay a few rows down), verses. LibraryHit.rank (proto field 7) carries the core's rank; ui/lib/show/search.dart titleRank ranks actions and item names the same way.
- The palette asks SearchLibrary with limit 5000: every match comes back (1,340 presentations), so a playlist item is found as its item however far down the library ranks it, and a library song that is in the playlist is listed once, as the item.
- di- and -Mu spacing: the core folds each presentation once into one string (newline between slides) plus a copy without spaces with its word starts. A query matches the copy only from a word start, so "disiksa" finds "di siksa" and "setiamu" finds "setia-Mu" but "aku" does not find "bapa kudus". engine::spelling's di- rule did not fit: it corrects one spelling towards the other from Bible counts, while search must match both ways. Elisions: each presentation is folded twice when it has one (407 of 1,340 do), apostrophes dropped ("sgala") and read as a dropped "e" ("segala", "diberikan", "kepada"); a leading apostrophe stays dropped ("'Kau" is "kau"). The "e" reading is not the spelling net's elision_full, which needs the word lists and gives "karena" for "k'rna": the lead asked for the "e" rule because operators type whole words. A query without an "e" skips the second reading, since anything it adds covers one of its e's.
- A song outside the playlist is a UI-side temporary item (ShowController.temp), no new core request (the bible-ui learning ruled the temporary item out because the slides pane showed only playlist items; the pane now shows it while viewed is null): GoSlide without an item plays any presentation and cue.rs keeps self.item, so telemetry's playlist_item stays the place in the playlist. The UI therefore splits place (where the core is in the playlist) from liveItem (place only while its own presentation or media is on air). Next after the song's last slide is place + 1 in both core and UI. The temporary item leaves Show once another presentation goes on air after it.
- Ctrl+K has its own intent with whileTyping: as a _Simple it was skipped whenever a text field had focus, so it did nothing from Plan (its search field starts focused) or Edit.
- Keys the UI shows come from ui/lib/show/keys.dart (Keys + keyName): the show's shortcut table binds the same activators, so the palette's key caps, the clear buttons, the look buttons and the workspace tabs cannot drift from the bindings.

## Measured
- SearchLibrary on the church library (api/examples/search.rs, T4 server, median of 21): 0.6 to 1.9 ms with the spaceless copy and the any-order words; 1.0 to 1.7 ms before. A copy-only scan rules out presentations that match nothing before the slower checks; without it, 2 to 5 ms. With the "e" reading of elisions, measured side by side under the same load: 0.7 to 2.6 ms against 0.75 to 2.35 ms; multi-word queries with an "e" cost about 0.4 ms more. The first search folds everything: 41 ms (23 ms with one reading).
- Real core on the server (ui/test/integration/core_test.dart): a 4-word lyric line drew its song 272 ms after typing, 80 ms of it the typing pause.

## Watch out
- whenComplete(() => map.remove(id)) where the map holds that same future never completes: the callback returns the future and whenComplete waits for it. ShowController._fetch uses a block body.
- Key caps draw ↑ ↓ ← → as icons (MpIcons.arrowUp and the rest): Selawik in the goldens, and possibly fonts on other PCs, have no arrow glyphs, so the palette's "↑ ↓" cap came out empty. The status bar's "Space ←" is still plain text.
- Check ARB keys for clashes before adding one: kindPresentation already meant the Sermon content kind, and overwriting it renamed the kind in Settings.
- The Previous key at the first slide of a song outside the playlist goes to the item before place, not to place (cue.rs step_item from self.item); the UI's previous getter agrees, so the tag and the key match.

In the code: api/src/search.rs, ui/lib/show/search.dart, ui/lib/show/keys.dart, ui/lib/state/show.dart (place, liveItem, temp, openPresentation), ui/lib/show/playlist_pane.dart (tempRowAt), ui/test/palette_test.dart.
