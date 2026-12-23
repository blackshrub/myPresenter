---
title: "Sermon decks import as exact pictures from the speaker's PDF or PowerPoint, with text and fonts read by our own PPTX reader"
author: Blackshrub
date: 2026-12-11
branch: pptx
id: l-4f009186
scope: repo
status: active
src: agent
touches:
  - core/src/bin/pptx_check.rs
  - engine/src/import/pptx.rs
  - tools/pptx-bench/make_decks.py
  - ".github/workflows/pptx-bench.yml"
  - core/src/show.rs
---

## Decided
- A slide's look comes from a picture: the speaker's PDF, or PowerPoint through COM. Text, notes, fonts and build clicks come from our reader. With the same fonts LibreOffice, OnlyOffice and our renderer disagree on 5.5 to 9.7 % of pixels (up to 17 %); PDF rasterizers agree within 0.1 %.
- The font check runs before import. A missing font moved 10 to 12 % of pixels (up to 23 %) in every engine; PowerPoint substitutes too.
- Embedded fonts are EOT 2.2, MicroType Express compressed when PowerPoint wrote them. eotrs decodes both kinds (glyph-identical, about 5 ms). fsType 2 means unused; fonts are registered in-process with Renderer::add_font, never installed.
- PDFs: pdfium for picture and text. It returns a line-end hyphen as U+0002; map it back or "rancangan-rancangan" is lost.
- A PC workflow that exists only on a branch runs from a push to that branch changing tools/<name>/run: gh workflow run and repository_dispatch only see workflows on main. Checkout takes the branch head when the job starts, so a queued run runs the newest code. A rebased push re-adds that file, so the jobs also need "[run pptx-bench]" in the head commit's message, and the GPU job uses !cancelled(), not always(), so a cancel stops it.
- Picture slides keep their text in Slide.source_text (paragraphs, build click per paragraph). Search and the stage read it; nothing draws it.
- Model colours stay sRGB as PowerPoint stores them; the core converts them once (branch srgb, core::slides::linear), so the PPTX reader does not convert. Nothing checks or corrects the words of a deck (owner, 2026-12-19: they are the speaker's).
- PowerPoint COM on the PC runs on a never-shown desktop (tools/pptx-bench/Isolate.cs): the runner shares the operator's session, so a dialog would otherwise reach their screen. quser does not exist on Windows Home.
- The import runs in core::import on a thread with its own renderer and saves through the core's own queue as an EditPresentation Replace (base revision 0), like the Bible's MakeScripture: storage, search and events need nothing new. A deck's font findings live in Presentation.deck, because its picture slides have no text boxes for the pre-service check to measure.
- PowerPoint plugs in at core::import::powerpoint only; until its hidden-desktop test passes it reports "not enabled" and our renderer draws the pictures (DeckPictures::Renderer, a DECK_MAY_DIFFER finding).

## Tried and ruled out
- Our renderer as the main route: any engine but the speaker's own lands lines elsewhere. It stays the fallback, marked "may differ".
- Keeping a picture slide's text as transparent text boxes: a themed look would draw them.
- OnlyOffice 10: ignores embedded fonts, watermarks DocumentBuilder output, x2t crashed in 3 of 6 first runs.
- LibreOffice 26.8 bundled: reads embedded fonts but 736 MB, 4.4 s start-up, still not exact.
- T2Embed or libeot through FFI: Windows-only or C, when eotrs exists.

## In the code
- engine/src/import/pptx.rs, engine/src/import/pdf.rs, engine/src/model.rs (SourceText, DeckImport), core/src/import.rs, core/src/check.rs (deck findings), api/src/search.rs, ui/lib/plan/import.dart, core/src/bin/pptx_check.rs, tools/pptx-bench, .github/workflows/pptx-bench.yml, docs/import/pptx.md.
