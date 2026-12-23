---
title: "An elision typed without its apostrophe inside a hyphenated word was skipped, which hid the di- join after it"
author: Blackshrub
date: 2026-12-11
branch: ejaan-chain
id: l-e559e666
scope: repo
status: active
src: agent
touches:
  - docs/text/spelling.md
  - engine/src/bin/spelling_report.rs
  - engine/src/spelling.rs
  - engine/src/spelling/net.rs
---

## Decided
- The cause of the "di brikan-nya" miss: elision_missing refused any word with a hyphen, so "brikan-nya" never became "b’rikan-nya" and the di- rule never saw a verb. It now repairs each hyphen-separated part ("sperti-Mu", "slama-lamanya" too).
- Fixes chain across passes in a fixed order, up to PASSES (4): elision first, the di- join in the next pass. On the library 147 boxes need two passes, 1 needs three.
- On Indonesian lines the word rules carry the apostrophe fix, so an apostrophe and another fix in one word land in one pass; the standalone apostrophe rule runs only on other lines.
- Held items go to the adjudicator as net::Held: the item, the song title, the whole slide and the slides before and after (a lowercase "-nya" after "damai kasih sukacita" needs the line before).

## Watch out
- The word pipeline works with ' inside; compare its result in the house apostrophe form, or an apostrophe-only fix looks like no change.

In the code: engine/src/spelling.rs (elision_missing, PASSES, word_rules), engine/src/spelling/net.rs (Held, held_items, Adjudicator), engine/src/bin/spelling_report.rs (chains).
