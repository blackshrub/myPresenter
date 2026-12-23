---
title: "Every edit passes the spelling net inside the API library's edit path; typing keeps its unfinished word; undo is a per-box decision"
author: Blackshrub
date: 2026-12-11
branch: ejaan-net
id: l-70e23ac2
scope: repo
status: active
src: agent
touches:
  - api/Cargo.lock
  - api/examples/convert.rs
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/convert.rs
  - api/src/lib.rs
  - api/src/library.rs
  - api/src/pb.rs
  - api/src/server.rs
  - api/tests/api.rs
  - core/Cargo.lock
---

## Decided
- The net runs in api::Library::apply_presentation_with on the core thread, the one place every edit enters (typed text, Replace for paste and API imports, MakeScripture). The ProPresenter import and the cutover pass (spelling_pass --write) call engine::spelling::net::correct_presentation, the function paste and PPTX import will use.
- Live typing: only finished words are corrected; the word after the last space or punctuation and trailing spaces stay as typed, or the core would fight the operator's cursor.
- Each automatic change is recorded with its presentation (Presentation.spelling, newest 500) and listed in PresentationChanged.corrections; the event's ops carry the stored text, so clients need no rules. Undo (op UndoCorrections) restores the exact text and adds a per-box rejection, so the rule does not change that text there again.
- Scripture is decided per box (a reference line, or the box reads like its presentation's verse): an announcement inside "Kejadian 1_1 (TJB)" is corrected, verses never are. MakeScripture slides end with their reference, so TB's wording is stored as generated.
- Held items go to an adjudicator interface (net::Adjudicator: presentation, items with their rule; accept or reject, confidence, reason) built on branch lyricref; private boxes (not song or scripture, or with a phone, account number or e-mail) are never given to it. A lyric reference verdict (Presentation.reference: keep, prefer) comes before the house rules.
- Owner decisions 2026-12-11 are data in house.json: KBBI over TB outside scripture unless the reference says otherwise, ku/kau joined to -kan/-i verbs, typographic ’ “ ” …, em dash, a capital on every lyric line.

## Tried and ruled out
- Skipping every presentation with a bible_reference: 301 imported scripture presentations carry one, and some hold announcements.

## Watch out
- A text editor in the UI must apply PresentationChanged.corrections to its field (applyCorrections in ui/lib/state/live_edit.dart), or its next send brings the old spelling back and the core records the same correction again.
- The core looks for data/spelling beside the program, beside the --bibles folder, in ./data and in the per-computer folder; without it text passes as typed and the core says so at start.

In the code: api/src/library.rs (apply_presentation_with), engine/src/spelling/net.rs, engine/src/bin/spelling_pass.rs, core/src/bin/mypresenter.rs (spelling_base, --import), ui/lib/state/show.dart (_noteCorrections, undo).
