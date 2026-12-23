---
title: "The Bible is built in: ten translations in data/bibles, references parsed as operators type them, scripture slides styled like the church's own"
author: Blackshrub
date: 2026-12-11
branch: bible
id: l-32d02332
scope: repo
status: active
src: agent
touches:
  - api/src/server.rs
  - core/src/bin/mypresenter.rs
  - api/proto/mypresenter/api/v1/api.proto
---

## Decided
- The owner wants the Bible built into the app ("it will always be needed") and gave the Bible JSON
  files of the church's FaithFlow system as the source, licensing being the church's matter.
  ProPresenter's installed TJB was only a punctuation-free search index in the copied data, not
  usable for display. bible_import converts FaithFlow's two formats ({metadata, verses[]} and
  {"Genesis": {"1": {"1": text}}}) into data/bibles/<ABBR>.json: TB, TB2 (New Testament only),
  BIMK, ESV, NIV, NKJV, NLT, NASB, CSB, CUVS. Runs of spaces collapse, footnote stars go; Chinese
  loses the per-character spaces of its source but keeps the ideographic space of respect before 神.
- References parse the way operators type them: LAI and English names and abbreviations, a
  unique prefix ("kisah"), "1 Kor"/"1kor", "3:16,18-19; 4:1" (a part keeps the book before it),
  cross-chapter "Kej 1:1-2:3", whole chapters, verse-only for one-chapter books ("Yud 3"); an
  ambiguous name lists the books it could be instead of guessing.
- Lookup, search and listing run on the API thread (search scans 31,000 verses: about 80 ms, never
  on the frame thread); MakeScripture builds the presentation there and sends it to the core as an
  ordinary edit, so the core stays the only writer and the store saves it.
- Scripture slides follow the church's ProPresenter output: one slide per verse (long verses split at
  punctuation near equal lengths), the reference on the last line, no translation in it, named
  "<Book> <c>_<v-range> (<ABBR>)" in the Ayat library, styled by copying the first text box of an
  existing Ayat slide (OpenSans Bold 48 with their stroke). Labels use each Bible's own book names
  (约翰福音 3:16 in CUVS).
- Bibles load on a helper thread at start from data/bibles (working folder), bibles/ beside the
  program, the per-computer folder and --bibles; the first copy of an abbreviation wins.

In the code: engine/src/bible.rs (BOOKS, find_book, parse_reference, label, Bible::verses/search/label/from_faithflow, split_for_slides, scripture_presentation, tests), engine/src/bin/bible_import.rs, api/src/scripture.rs, api/src/server.rs (ListBibles, LookupScripture, SearchScripture, MakeScripture), core/src/bin/mypresenter.rs (loading), data/bibles/.
