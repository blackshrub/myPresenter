---
title: "A window over the workspace owns the keys, and an empty Library search leaves Ctrl+Z to the page"
author: Blackshrub
date: 2026-12-23
branch: tombol-live-di-pertanyaan
id: l-2712bbdb
scope: repo
status: active
src: agent
touches:
  - tools/qa/tasks.mjs
---

## Decided
- When the focus falls out of a window on Web, the upper window takes it back, never the workspace behind it. Before, Escape did nothing after a tooltip opened in the background picker.
- Ctrl+Z takes back only what is in view: the rundown in the rundown, a deleted or saved background in the Library. The Library page is the page kind, not the add panel of a rundown.

## Tried and ruled out
- Blocking the semantics behind a window alone: the browser still drops the focus on the page itself.
- Testing undo while its message is still shown: the message has its own Undo and hides a broken Ctrl+Z. Clear the message first.

## Watch out
- The Library search has the keys when the page opens, so a page shortcut has to be handled there as well.
- A preview that a browser asks for passes the web policy. A refused one looks like a still picture without lyrics, with no message.

In the code: `LiveKeys.takeBack`, `_focusChanged`, `undoBackground`, `_browse`, `web_policy.rs` (`RenderBackground.card`).
