---
title: A renamed control also needs its old name removed from hints and operator tasks
author: Blackshrub
date: 2026-12-22
branch: main
cost: { minutes: 32, tokens: 170628 }
id: l-3c9abff1
scope: repo
status: active
src: agent
touches:
  - tools/qa/tasks.mjs
  - ui/lib/editors/output_editor.dart
  - ui/lib/editors/song_direction.dart
  - ui/lib/l10n/app_en.arb
  - ui/lib/l10n/app_id.arb
  - ui/lib/l10n/strings.dart
  - ui/lib/l10n/strings_en.dart
  - ui/lib/l10n/strings_id.dart
  - ui/test/lyric_entrance_test.dart
  - tools/check.sh
---

## Decided
When a control in the app gets a new name, search for its old name in three places before the gates run: other app strings that quote it, the guide, and the operator tasks that drive the Web build. A hint that quotes a control takes the name as a value, so it follows the next rename and the panel it is shown in.

## Tried and ruled out
Reading the three failed operator tasks as three defects. Only the first was real: a task that stops halfway skips its clean-up, so the editor stayed open and the next tasks started on the wrong screen. Fix the first failure and run again before you study the others.

## Watch out
The interface tests passed with the old name still in a hint, and the guide check found it only in the guide. Only the operator tasks failed, and they run only on request.

In the code: tools/qa/tasks.mjs, `tools/check.sh qa`, songGuide in ui/lib/l10n, commit 0a153b93.
