---
title: Indonesian hyphenated words must not break at the hyphen; a word joiner after the hyphen fixes it in parley
author: Blackshrub
date: 2026-12-11
branch: ideas-research
id: l-97f67a18
scope: repo
status: active
src: agent
touches:
  - renderer/src/text.rs
---

## Decided
- Lyric and scripture text must never wrap after the hyphen in "kasih-Mu", "firman-Nya", "nama-Ku" or reduplications like "hari-hari". 1,741 of the church's 5,962 lyric slides (29 %) have a hyphen inside a word, 1,508 of them God's pronouns.
- Fix: before layout, insert U+2060 WORD JOINER after such hyphens. UAX #14 forbids a break on either side of a word joiner; the character is default-ignorable, so fonts need no glyph.
- Scripture detection from the preacher's speech, if built, suggests a verse for the operator to cue; it never sends to the outputs by itself. Every product with this feature (FreeShow, Pewbeam, SmartVerses) has an approval mode, and a wrong verse on the LED wall costs the room's attention.
- It comes after a built-in Bible lookup, which it needs anyway.

## Tried and ruled out
- Leaving it to the line breaker: parley 0.14 (the renderer's version) laid out "Besar setia kasih-Mu" at 60 px in 560 and 600 px widths as "Besar setia kasih-" / "Mu". With the word joiner it gave "Besar setia" / "kasih-Mu". Tested 2026-12-11 with a scratch crate and DejaVu Sans.
- Asking volunteers to type a non-breaking hyphen (FreeShow's suggested workaround in issue #4061): not realistic on 1,500 slides, and fonts like Gill Sans MT may lack U+2011.
- Reusing FreeShow's auto scripture as it is: its speech model, NVIDIA Nemotron 3.5 ASR (0.6B, int8 via sherpa-onnx), covers 40 locales without Indonesian (model card, June 2026), and its spoken number and keyword lists cover eight European languages only. Indonesian candidates found: Whisper large-v3 or turbo (7.8 % WER Common Voice 17, 6.5 % FLEURS for large-v3, local), Qwen3-ASR (lists Indonesian, streaming via vLLM, local), Deepgram Nova-3 and Soniox (cloud). None measured on the church's sermons yet.
- Relying on YouTube for Indonesian live captions: YouTube's live automatic captions are English only; uploads and archives get Indonesian auto-captions.

## Watch out
- Apply the same preprocessing in the Edit preview and the outputs, so the volunteer sees the real breaks. Search and stored text keep the plain hyphen; insert the joiner only at layout time.

In the code: renderer/src/text.rs (Text::layout, Text::fit); research and counts in docs/ideas/research.md.
- FreeShow's feature cost 2.3 CPU cores at idle on one machine and about 1 GB RAM for the model (issue #4034). Measure any speech model on the church PC with vMix running before adopting it.

In the code: FreeShow reference at src/frontend/ai/manager/AiManager.ts, src/frontend/ai/scripture/, src/electron/ai/setup/models/nemotron.ts; options and sources in docs/ideas/research.md.
