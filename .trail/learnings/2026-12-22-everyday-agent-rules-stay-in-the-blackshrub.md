---
title: Everyday agent rules stay in the main rules file and task rules move to files read before that work
author: Blackshrub
date: 2026-12-22
branch: agents-md-ringkas
id: l-729a6fed
scope: repo
status: active
src: agent
touches:
  - AGENTS.md
  - docs/agents/design.md
  - docs/agents/contracts.md
  - docs/agents/release.md
  - docs/ideas/myplan-realtime.md
---

## Decided
The owner approved this on 22 Dec 2026. Every session loads the main rules file, so it keeps only the rules that apply to all work. Design, contract and release rules moved whole into separate files, and a table says which one to open first.

## Tried and ruled out
Only shortening the sentences saved 12%, because the file was nearly all rules. Moving task rules whole saved 72% of this file.
A softer pointer ("read the file before the first step") failed 3 of 11 trials: agents named the file as a later step, or took "do not run anything" as a ban on opening it. The table now says the first tool call opens the file, also for a plan or a question.

## Watch out
Put a new rule in the file for its kind of work, not in the main file. Keep the wording of the table intro: it was tested with Claude and Codex. Long sessions and re-reading after a compaction were not tested.
The rule against testing enlarged text and the myPlan realtime idea, which asks for that test, still disagree.

In the code: AGENTS.md, docs/agents/design.md, docs/agents/contracts.md, docs/agents/release.md, docs/ideas/myplan-realtime.md:57.
