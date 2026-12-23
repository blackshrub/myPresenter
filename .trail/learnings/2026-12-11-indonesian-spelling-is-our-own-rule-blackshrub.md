---
title: Indonesian spelling is our own rule engine in the core; auto-fix only rules with no wrong change in the library census
author: Blackshrub
date: 2026-12-11
branch: ejaan
id: l-e57ec3eb
scope: repo
status: active
src: agent
touches:
  - engine/Cargo.lock
  - engine/Cargo.toml
  - engine/src/lib.rs
---

## Decided
- Every text input goes through engine::spelling (House::correct) before it is stored. Rules that never failed on the labelled library census apply by themselves (logged, undone via the box's rejected list); the rest are suggestions for one keystroke and the pre-service check. Threshold 99.5 %: about 20 automatic changes a week means one wrong change in ten weeks.
- Rules and word lists are data (data/spelling/house.json); automatic or not is a flag there. TB's spellings against KBBI (sorga/surga, mujizat, nafas, kuatir, hutang, mezbah) have no active rule until the owner decides.
- di-/ke- decisions use Bible attestation (TB/TB2/BIMK word counts, at least 3 uses) and the library's own usage, not Hunspell: its affix flags accept forms nobody writes ("dibawah"), and the Bibles contain a few glued typos ("disitu" twice).
- "(TJB)" in the church's presentation names is LAI Terjemahan Baru (our TB). Scripture boxes are compared literally with the closest translation, never corrected word by word.
- Pronoun swaps (-Mu typed as -ku) are never corrected automatically: spelling::pronoun_swaps guards edits to songs the church has verified.

## Tried and ruled out
- Hunspell alone (spellbook, zspell): 6 % of its flags are errors; it flags 1,955 elisions and valid passives.
- LanguageTool: no Indonesian module (v6.8).
- Local models (Qwen3.5 4B, Gemma 4 E4B) as proofreader: 7 to 14 % of suggestions valid; they write out elisions and turn "hatiku" into "hati-Ku" despite the prompt.
- Sipebi: closed, Windows only; Mono fails in its module constructor; running it on the church PC would send lyrics through GitHub.
- "-Mu" on any word ending in -Nya: "segalaNya", "s'lamaNya", "tiada taraNya" are no pronouns (nya_words list).
- Joining "di X" whenever "diX" is a word: "di salib" (on the cross) appears 23 times on purpose.

## Watch out
- The automatic precisions were measured on the library the rules were tuned on; the Undo rate on new input is the real measure.
- Library words used 3+ times count as known, so a typo repeated in the library is not flagged as unknown; the elision rule ignores the library for that reason.

In the code: engine/src/spelling.rs, engine/src/bin/spelling_report.rs, data/spelling/, tools/spelling-bench/; measurements and owner questions in docs/text/spelling.md.
