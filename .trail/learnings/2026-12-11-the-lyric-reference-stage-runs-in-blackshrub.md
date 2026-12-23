---
title: The lyric-reference stage runs in the core as a low-priority prep job; verdicts are exact places; search is free from the church PC
author: Blackshrub
date: 2026-12-11
branch: lyricref-core
id: l-83a7e58a
scope: repo
status: active
src: agent
touches:
  - ".github/workflows/lyricref-search-check.yml"
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/lib.rs
  - api/src/library.rs
  - api/src/pb.rs
  - api/tests/api.rs
  - core/Cargo.lock
  - core/Cargo.toml
  - core/src/bin/mypresenter.rs
  - core/src/lib.rs
---

## Decided
- core::prep runs lyricref::stage::prepare on its own lowest-priority thread: playlist presentations at start, edited ones after 20 s of quiet, text hash plus disk cache so nothing is checked twice. The result goes back as api::Command::Prepared (revision-checked, event with corrections for Undo); the frame thread holds it back while that presentation is on air. No key: the job does not start and says so once; no network: says so once, retries in 30 min.
- LyricReference.places (slide, element, words, occurrence) replaced word-to-word prefer for the stage: "hari" to "hati" in one line, phrases, and "Ketiga-nya yang esa" to "Ketiga-Nya yang Esa" are kept exactly. keep matches letter for letter except the first letter. net::house_style rules (typography, elisions, di-/ke-, line capitals, caps slips) still apply to reference words, so "di brikan-nya" becomes "Dib’rikan-Nya".
- Search: DuckDuckGo's html and lite pages from the church PC (robots.txt allows them; Bing, Yahoo, Mojeek, Qwant, Startpage disallow their search pages). Measured on the PC: 77 of 77 searches answered, pages for 61 of 70 songs. Claude's web search only as fallback: about USD 0.12 a song with Opus 5.5.
- The key: core::secrets::anthropic_key reads the Windows credential myPresenter/anthropic (written by the set-ai-key workflow with CredWrite), else ANTHROPIC_API_KEY; the core hands it to lyricref with use_key.
- Owner 2026-12-11: no privacy limits. The private mark stays as data but no longer keeps items from the adjudicator; non-song text gets the model on held items, songs also get web references, scripture is not sent.

## Tried and ruled out
- ureq's default TLS (aws-lc-rs) needs NASM or CMake on the church PC: rustls with ring instead.
- Dynamic filtering for Claude's web search: still about 20,000 input tokens a song and slower than direct calls.
- DuckDuckGo from this server: CAPTCHA after about ten searches; the search belongs on the church PC.

## Watch out
- Workflows on a branch cannot be dispatched; lyricref-search-check also runs on a push that changes tools/lyricref/testdata/search-check.txt.
- PowerShell's ">" writes UTF-16: write measurement files with Set-Content -Encoding utf8.

In the code: core/src/prep.rs, core/src/secrets.rs, core/src/bin/mypresenter.rs (held_back, own_queue), api/src/lib.rs (Command::Prepared, reply_channel, poll_reply), api/src/library.rs (apply_prepared), engine/src/model.rs (ReferencePlace), engine/src/spelling/net.rs (places, kept, house_style), tools/lyricref/src/stage.rs (verdict, locate, case_places, prepare), tools/lyricref/src/sources.rs (free_search, alkitab), .github/workflows/set-ai-key.yml, .github/workflows/lyricref-search-check.yml.
