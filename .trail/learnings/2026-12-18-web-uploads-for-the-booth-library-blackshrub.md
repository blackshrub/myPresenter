---
title: "Web uploads for the booth library go through one pending file at the gateway, not a card upload"
author: Blackshrub
date: 2026-12-18
branch: feat/open-items-1218
id: l-a69ebde3
scope: repo
status: active
src: agent
touches:
  - gateway/plan_assets.py
  - gateway/access.py
  - core/src/import/drive.rs
  - ui/lib/edit/storyboard.dart
  - ui/test/operator_contract_test.dart
---

## Decided

- A background or other library picture sent from myPresenter on the Web skips the card upload: a card upload would put it on a rundown card and in plan storage. The gateway scans it once and keeps one pending file per booth. The core fetches that file once with ImportMedia.upload, through the Drive import's download code, so failures reuse the Drive messages.

## Watch out

- The gateway's hourly cleanup deletes a pending file older than an hour, since no table refers to it. The app asks the core for it as soon as the upload ends.
- A widget test that shows LibraryPage must dispose its EditView and pump about 10 seconds at the end: the plan materials poll every 2.2 seconds and the test fails on a pending timer.

In the code: gateway/plan_assets.py stage_library_media and to_booth(library=True); core/src/import/drive.rs service "library-media"; ui/lib/edit/storyboard.dart _sendToLibrary; ui/test/operator_contract_test.dart _webBackground.
