---
title: "Store and nightly backup live on their own thread, at local midnight; saves must stay off the frame thread"
author: Blackshrub
date: 2026-12-10
branch: backup-note
id: l-957f2b1f
scope: repo
status: active
replaces: l-884fc1a7
src: agent
touches:
  - core/src/bin/mypresenter.rs
  - engine/src/store/backup.rs
---

## Decided
- The owner chose SQLite (2026-12-11), store on C: (%LOCALAPPDATA%\myPresenter\library.db), backups
  through SQLite's online backup as .partial then renamed, to D:\mypresenter\backups on the church PC
  (another disk), newest 30 kept; a failed backup is logged and the show goes on.
- After loading, the store moves to its own thread. It backs up at start (before the clock) and at
  each local midnight. The first version backed up on the frame thread when the UTC date changed:
  that is 07:00 WIB, Sunday service time, and the copy goes to the HDD.
- Measured on the church PC (store-bench run 48663782806, real library): save one song on C: p50
  1.98 / p99 3.2 / max 6.1 ms, on D: 24.8 / 38 / 92 ms; open+load 57 ms on C:. Saves (when edits are
  wired) go through the store thread too: even C:'s max is a fifth of a frame.
- The store holds an EXCLUSIVE lock, so no second connection can read it; that is why the backup
  runs on the thread that owns the connection rather than a separate reader.
## Watch out
- 30 backups count starts plus nights, not days: many restarts in a week shorten how far back
  they reach.

In the code: core/src/bin/mypresenter.rs (store thread), engine/src/store/backup.rs (rotate), engine/src/store/sqlite.rs (backup_to, locking_mode EXCLUSIVE).
