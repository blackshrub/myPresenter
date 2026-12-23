---
title: "Lyrics follow published references first: web consensus decides typos and God's pronouns, Claude Opus 5.5 at 0.8 decides what stays open"
author: Blackshrub
date: 2026-12-11
branch: lyricref
id: l-36b9bf9e
scope: repo
status: active
src: agent
---

## Decided
- The lyric-reference stage (tools/lyricref, a library the core can call at prep time, never on a live edit) looks a song up on LRCLIB, the kidung.co hymnal wiki and the web (search, then up to six lyric pages), aligns each of our groups with each reference word by word, and fills engine::model::LyricReference (keep, prefer) for the spelling net. Measured on the 70 songs used since 2026-09-10: web pages held 64, LyricFind search 51, LRCLIB 32, hymnal sites 32.
- A difference applies by itself only when two or more references agree, they are the majority, it is the same word in another form (typo, case, pronoun), one reference matches 85 % of what it holds, and no hymnal site keeps our words: 13 of 13 right. A lone site against two that agree with us is ignored (30 of 30 sampled were site errors or other versions). Other words, added or dropped words never apply by themselves: they may be the church's own version (Viona arrangements, translations).
- Open items go to Claude Opus 5.5 (lyricref::adjudicate::Claude implements net::Adjudicator; reference questions use reference_packet). At confidence 0.8 it decided 80 of 96 checkable items, all right; Sonnet 5.5 decided 69 with 2 wrong. About USD 0.015 per song.
- Hymnal sites outrank blogs: several blogs agreed on "berlutut" where KPPK (alkitab.app) has "bertelut". Many of the church's hymns follow KPPK, which kidung.co does not carry.

## Tried and ruled out
- Structured output (json_schema) with Opus 5.5: it answered one item and folded the other fields into the reason, or ran to max_tokens. Opus gets the schema as text and the answer is checked in code; Sonnet keeps the schema.
- LyricFind's public lyric pages (CloudFront 403 to programs, tdm-reservation, "reproduction is prohibited"); only its search was used. Musixmatch and Genius forbid scraping and need keys; Google's lyrics panel has no API and Google search pages may not be read by programs; the Custom Search JSON API is closed to new customers.
- SearXNG as the production search: Google, DuckDuckGo, Qwant and GMX blocked or asked for CAPTCHAs, "google cse" was suspended after about twenty queries. Use a Brave Search API key in production.
- hymnary.org for KJ/PKJ/NKB: its only Indonesian-tagged hymnal is Sound the Bamboo.

## Watch out
- LyricReference.prefer is word to word for the whole song; the stage only emits a pair when the change is one word and means the same everywhere in the song. Place-dependent or multi-word differences need a field with a position.
- house.json nya_words lists "ketiga", but KPPK writes "Ketiga-Nya yang Esa": the reference must win there.
- Web pages often write every pronoun in lowercase; their case votes are dropped when the page has no capital pronoun at all.

In the code: tools/lyricref/src/compare.rs (evidence, hymnal, close/mechanical rules), align.rs (near, merges for spacing), stage.rs, adjudicate.rs, measure.py, measure_adjudicator.py; report docs/text/lyric-references.md.
