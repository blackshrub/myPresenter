---
title: Updates run on any day; only the window asks before restarting while something is on air
author: Blackshrub
date: 2026-12-11
branch: updates-anytime
id: l-1012dd17
scope: repo
status: active
replaces: l-ddfaf7e1
src: agent
touches:
  - core/src/update.rs
  - core/src/bin/mypresenter.rs
  - ui/lib/show/chrome.dart
---

## Decided
- The owner (2026-12-11): "Anytime can update; that's not your decision." The update path has no day
  rule and no on-air rule: the hourly check and its download run any day, also on air; Check for
  updates and ApplyUpdate are never refused for the day or the screens. The weekend refusal stays only
  in the PC test workflows, a separate owner rule for test jobs.
- While something is on air (serviceOn), "Restart to update" in the status bar asks once: "The screens
  go dark for about 3 seconds while it restarts. Continue?" (2.8 s measured on the PC). The core does
  not check on-air itself; the library save and backup before restarting stay.

## Tried and ruled out
- Monday-to-Friday and nothing-on-air gates in core::update (from the install research, decision 4):
  removed by the owner. A first-run bug where slide 0 of the empty start-up show counted as on air
  held downloads back; with no on-air gate that path is gone.

In the code: core/src/update.rs (check_now, may_apply, ready take no clock or on-air input);
ui/lib/show/chrome.dart restartToUpdate.
