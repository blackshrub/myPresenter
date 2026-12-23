---
title: "Turso measured against SQLite for the store: SQLite stays the recommendation until Turso reaches 1.0"
author: Blackshrub
date: 2026-12-10
branch: storage
id: l-781b3ab2
scope: repo
status: active
src: agent
touches:
  - tools/store-check/src/turso_store.rs
  - tools/store-check/Cargo.toml
  - engine/src/store/check.rs
  - engine/src/store/sqlite.rs
---

## Decided
- Turso (SQLite rewritten in Rust, crate turso 0.8.4 and 0.9.0-pre.9) was measured as a fourth
  backend in tools/store-check (src/turso_store.rs). The recommendation stays SQLite through
  rusqlite until Turso reaches 1.0 and its search costs no more than FTS5 per save.
- Same library, same server, 3 runs: Turso saves one song in 11-13 ms p50 and 43-51 ms p99
  (SQLite 4.6-4.8 and 7.5-9.2), imports in 7-9 s (SQLite 0.4 s), opens and loads in about the same
  time (7-8 + 99-128 ms), searches a little faster (p50 0.22-0.24 ms against 0.29-0.35), finds the
  same 46/46 lyric queries, takes 16 MB on disk (SQLite 12.3) and passed 600 kills during writes (fewer saves per kill than SQLite: 112 per 200 kills against 845).
- The save cost is Turso's full-text index, not its storage engine: without the index a save
  takes 5.4-6.2 ms and 1.3-1.6 ms of CPU, with it 9-10 ms of CPU. Each commit writes a new tantivy
  segment (about 75 KB written per save against SQLite's 38 KB, one fsync each).

## Tried and ruled out
- Turso 0.8.4 as the store: a pre-1.0 release, and its FTS is marked experimental and is not FTS5
  (own SQL functions, tantivy query syntax that ORs terms, no accent folding, so "wo" does not
  find "wǒ"). Re-measure with store_check when a 1.0 ships.
  Once its FTS index exists, SQLite 3.55.0 refuses the file as a malformed schema, so the sqlite3
  shell and other SQLite tools can no longer open the store. The probe binary is 22.4 MB stripped
  with 245 crates (SQLite: 2.3 MB, 9 crates). On 2026-12-10 the repo had 47 open issues labelled
  data-loss, among them #12939 and #12651 (commits lost after a power loss on a new database),
  #8593 (WAL recovery drops committed data on a short read) and #11753 (VACUUM INTO copies an old
  snapshot).

## Watch out
- The turso crate's default "mimalloc" feature sets mimalloc as the global allocator of the whole
  process. A core using Turso should take default-features = false, features = ["fts"].
- Turso's Rust API is async only. Its file I/O is blocking syscalls inside poll, so the prototype
  drives it with a small poll loop instead of a runtime (about 1.2 polls per save, no spinning).
- Turso opens our SQLite file and reads the documents but not the FTS5 table, so moving to Turso
  later means rebuilding the search index; going back needs Turso's FTS index dropped first.
- Turso never merges FTS segments on its own; OPTIMIZE INDEX took 48 ms after 2,000 saves, and
  search did not slow down over those saves.
- The kill loop now fails when the writer dies on its own ("failed at step"), so a writer error
  cannot pass as a kill.
