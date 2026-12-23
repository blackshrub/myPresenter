---
title: "In-app Help: the assistant answers through a core request, proposes changes the operator runs with a click, and every answer passes an STE checker; emergencies…"
author: Blackshrub
date: 2026-12-11
branch: help
id: l-566e9f8d
scope: repo
status: active
src: agent
touches:
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/lib.rs
  - api/src/pb.rs
  - api/src/server.rs
  - core/Cargo.lock
  - core/Cargo.toml
  - core/src/bin/mypresenter.rs
  - core/src/cue.rs
  - core/src/lib.rs
  - core/src/show.rs
---

## Decided
- AskHelp is a core command, not an API-thread request: the core copies what the assistant may read (the slides on air, the playlist, looks, layouts, timers, outputs, held spelling suggestions, stored settings) and answers on a thread of its own. Answers stream back as HelpAnswer server messages to the asking client only. Model: Claude Sonnet 5.5, adaptive thinking at effort low, fallbacks "default". The system prompt (core/src/help/prompt.md, the app's UI names from the arb files, the whole guide in both languages, about 25k tokens) is cached: the first question writes it (about USD 0.067), later ones read it (median USD 0.0067, first text median 0.68 s, p90 1.2 s on 32 real questions).
- The owner allowed changes with explicit approval: the model gets 13 proposal tools and one read-only search tool. The core checks every argument against the library and the live show and turns it into a ready-made request (HelpAction); a tool off the list is refused and the model is told so. The UI runs a proposal only from the Run button, through ShowController's own methods (Undo and status lines as from the buttons), never from typed text. A new answer closes older proposals (new id); a removal asks a second time; nothing runs while Edit holds a meaning-change confirmation; help-log.jsonl keeps proposed, approved, done.
- The owner lifted the privacy limit for Help on 2026-12-11 ("our content is only song lyrics"): slide text goes with the question.
- Writing rules: ASD-STE100 Issue 9 in English, our adaptation in Indonesian (docs/guide/ste-id.md), checked by core/src/help/ste.rs on every guide page (cargo test) and on every answer; an answer that breaks a rule is written again once (the UI drops the first text). Two prompt rules lifted first-pass compliance from 56 % to 88 %: no instruction outside a numbered list, and a lead-in ending with a colon before a second task's list. After the rewrite: 100 %.
- Emergency: Diagnose runs deterministic checks (core/src/help/diagnose.rs) on the core's state. A look hides slides only when the look the presentation's own slides asked for shows them on that screen: the church's "Lirik" hides BG Only by design.
- Keys: ? opens Help (ia.md already gave ? to the keys sheet), F9 opens Emergency from anywhere. ProPresenter for Windows uses F1 to F7 and none of F8 to F12 (Renewed Vision's keyboard shortcuts page). While Help is open its field or buttons hold the keys, F1 to F6 still clear, Esc closes it and gives the keys back.

## Tried and ruled out
- Help as a drawer on the right: it would cover the program monitor and the clears during a service. It lies over the playlist and the slides instead.
- Answering Diagnose on the API thread: the core would have to publish its facts every frame. The core takes commands once per frame, so the answer takes at most one frame (33 ms at 29.97 fps).

## Watch out
- Debug-mode widget tests on this server draw a 1920 x 1032 frame in 30 to 50 ms: the emergency card shows in 31 to 57 ms, the cause in 76 to 171 ms. Measure the release app on the church PC.
- A fake model server written in Dart must send UTF-8 (HttpResponse writes Latin-1 by default). MYPRESENTER_HELP_URL points the core at one; ANTHROPIC_API_KEY then needs any value.
- After a guide change, run dart run tool/gen_guide.dart in ui/ and add a new page to GUIDE in core/src/help.rs: both tests fail on drift. Every page must exist in en/ and id/.
- Selawik (the golden font) has no ↓: arrows show as a gap in test renders only.

In the code: core/src/help.rs (Assistant, run, propose, context, facts, world), core/src/help/ste.rs, core/src/help/diagnose.rs, core/src/help/claude.rs, core/src/help/tests.rs (real_model_questions_and_requests, ignored), core/src/secrets.rs, core/src/bin/mypresenter.rs (AskHelp, Diagnose), api/src/server.rs (help channel per client), ui/lib/help/, ui/test/help_test.dart, ui/test/integration/help_test.dart, docs/guide/.
