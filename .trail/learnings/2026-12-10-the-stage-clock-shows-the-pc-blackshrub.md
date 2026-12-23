---
title: "The stage clock shows the PC's local time in the Windows short time format"
author: Blackshrub
date: 2026-12-10
branch: stage-clock
id: l-a01cb301
scope: repo
status: active
src: agent
touches:
  - core/src/show.rs
---

## Decided
- The stage clock reads local time from GetLocalTime and formats it with the user's short time
  pattern (GetLocaleInfoEx LOCALE_SSHORTTIME, AM/PM from LOCALE_S1159/S2359), so it matches the
  Windows clock the team already sees; ProPresenter's clock elements use the system short format
  too (DATE_FORMATTER_STYLE_SHORT in their stage layouts). Off Windows (server checks) it falls
  back to WIB and HH:mm.

## Watch out
- The whole core cannot be type-checked for x86_64-pc-windows-msvc on the server (vk-mem needs an
  MSVC C++ build); check Windows-only modules in a small crate of their own.

In the code: core/src/wall.rs (now, short_time, format), core/src/show.rs (StageLink::Clock).
