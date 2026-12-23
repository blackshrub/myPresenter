---
title: "The core loads the library from SQLite on C: and backs it up to D: at every start and once a day"
author: Blackshrub
date: 2026-12-10
branch: store-merge
id: l-884fc1a7
scope: repo
status: active
src: agent
touches:
  - core/src/bin/mypresenter.rs
  - engine/src/store/sqlite.rs
---

## Decided
- The owner chose SQLite (2026-12-11) over Turso and redb after the measured comparison, with the
  store on C: (%LOCALAPPDATA%\myPresenter\library.db, the NVMe) and backups.
- Backups use SQLite's online backup API (a save in progress is in the copy whole or not at all),
  written as .partial and renamed, so a file named library-*.db is always complete. They go to
  D:\mypresenter\backups on the church PC, another disk than the store, so a failed C: does not take
  the backups with it; elsewhere beside the store. Taken at every core start and when the date
  changes while it runs; the newest 30 are kept (about 12 MB each).
- A failed backup is logged and the show goes on: a full D: must never stop a service.
- --import <ProPresenter folder> fills the store; --library <json> still reads a JSON export, which
  the PC workflows use.
## Watch out
- 30 backups count starts, not days: many restarts in a week shorten how far back they reach. If
  that bites, keep one per day for longer as well.

In the code: engine/src/store/backup.rs (rotate, stamp), engine/src/store/sqlite.rs (backup_to), core/src/bin/mypresenter.rs (default_store, default_backups, daily backup in the frame loop).
