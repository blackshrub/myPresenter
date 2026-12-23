---
title: "The words in a speaker's file are the speaker's: no check, no correction, and no model reads them for spelling"
author: Blackshrub
date: 2026-12-19
id: l-2fc9d5a9
scope: repo
status: active
src: agent
touches:
  - core/src/import.rs
  - core/src/prep.rs
  - data/spelling/house.json
  - engine/src/bin/spelling_report.rs
  - engine/src/spelling.rs
  - engine/src/spelling/net.rs
  - ui/lib/plan/check.dart
---

## Decided
- Readiness, automatic correction, the editor marks and the job that asks a model leave a speaker's file alone: PDF, PowerPoint, Canva and picture decks. The owner said proofreading it goes too far, and our rules do not know its language. How the file looks is still checked: fonts, missing files, text that does not fit, contrast.
- The rule for words typed with Caps Lock applies to songs only. Elsewhere a word in capitals is mostly an abbreviation, and the rule turned "ISO" into "Iso".
- A finding without a correction says "check how this is written". Readiness used to show the same word twice ("X may be X").

## Tried and ruled out
- Remarks on the text kept behind the pictures of a deck. An earlier session chose this without asking the owner. Nothing can be corrected on such a page, so it was only criticism of somebody else's words.
- A longer list of abbreviations. The rule was right in 2 to 8 of 41 finds in songs, and no list covers every speaker.

## Watch out
- The library decides it, not the file type, because pages of a deck can also be text boxes. A page of a file in another library counts as well.

In the code: net::speakers_own (library "PPT" is Presentasi), correct_box, suggestions, prep::wanted, rule caps.word, planFindSpellingUnsure.
