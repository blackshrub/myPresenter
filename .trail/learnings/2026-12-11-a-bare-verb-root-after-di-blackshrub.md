---
title: A bare verb root after di joins by itself when its plain meN- form and the glued form are attested and it is no place word
author: Blackshrub
date: 2026-12-11
branch: ejaan-di
id: l-168c3a2e
scope: repo
status: active
src: agent
touches:
  - api/tests/api.rs
  - data/spelling/house.json
  - docs/text/spelling.md
  - engine/src/spelling.rs
  - engine/src/spelling/net.rs
---

## Decided
- Owner ruling 2026-12-11: "di siksa" becomes "disiksa" automatically. di.join.root is automatic: the root's plain meN- form (menyiksa) and the glued form (disiksa) appear in the Bibles or the library, and the word is not a place, time or position word (di_apart in house.json plus bible-di-apart.txt), not a name, not capitalised and not possessed ("di tangan-Mu").
- Measured on all 1,108 "di X" in the library: 16 of 17 prefixes joined, 0 of 1,091 prepositions; the hand sample's 50 stay apart.

## Tried and ruled out
- Any meN- form (including menyinari) or meN- or ber- as the verb test: also joined "di badai", "di titik", "di sinar".

## Watch out
- A word whose glued form exists without a plain meN- verb is only a suggestion (di.join.weak).

In the code: engine/src/spelling.rs (di_join, test di_as_prefix_is_joined), data/spelling/house.json (di_apart, rules).
