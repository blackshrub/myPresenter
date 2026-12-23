---
title: "The library store is SQLite with one JSON document per presentation and an FTS5 index, pending the owner's pick"
author: Blackshrub
date: 2026-12-10
branch: storage
id: l-4c2ea75b
scope: repo
status: active
src: agent
touches:
  - engine/src/store/mod.rs
  - engine/src/store/sqlite.rs
  - engine/src/store/check.rs
  - engine/tests/store.rs
  - tools/store-check/src/main.rs
  - engine/Cargo.toml
---

## Decided
- The library store is SQLite through rusqlite 0.44 with the bundled SQLite 3.55.0 (FTS5 included,
  no dependence on the SQLite Windows ships). This is the recommendation; the owner makes the final
  call between SQLite, redb and per-file JSON. The core only sees the engine::store::Store trait, so
  a different backend replaces engine/src/store/sqlite.rs and nothing else.
- Schema: one row per presentation (seq INTEGER PRIMARY KEY for stable order, id UNIQUE, name,
  library, v = document format, doc = the Presentation as JSON TEXT); one row per top-level
  playlist (tree = library/media/audio); one row library_rest holding the Library without
  presentations and playlists, so a field added to Library later is stored with no schema change.
  An FTS5 table (contentless, contentless_delete=1, unicode61 remove_diacritics 2) indexes name and
  the text of every text box, rowid = seq. Notes are not indexed.
- Pragmas: locking_mode EXCLUSIVE before the first read (a second core process cannot open the
  store, and WAL runs without the -shm file), journal_mode WAL, synchronous FULL (a save is on disk
  before it returns), busy_timeout 5 s (Windows frees a killed process's lock late).
- Search turns each typed word into a quoted prefix phrase ("kasih-mu"* ...), so user text never
  reaches FTS5 query syntax and FTS5 splits the word the same way it split the lyrics. Ranking is
  bm25 with the title weighted 10 to 1.
- Documents stay JSON: same format as the WebSocket API, readable with the sqlite3 shell, and
  SQLite's JSON functions can rewrite them in a migration. MessagePack decodes the 1,340
  presentations in about 50 ms instead of 75 ms and is 8.4 MB instead of 10.6 MB; not worth an
  opaque format.
- Numbers on the server (virtio SSD, real library, 3 runs): cold open 15 ms + load 85-109 ms
  (JSON decoding is about 75 ms of it, the same for every backend); save one song p50 4.3-4.9 ms,
  p99 8-9 ms; playlist save 3.6 ms; search p50 0.3 ms, 3-letter prefixes about 3 ms; integrity
  check 21-24 ms; 12.3 MB on disk; 200 kills during writes, store whole and exactly at the last
  acknowledged save or the one after it every time.
- tools/store-check (bin store_check) runs the same measurements and the kill loop for all three
  backends; the redb and per-file backends there are prototypes for the comparison only.

## Tried and ruled out
- redb 5.0.1 prototype: saves about 2x faster (p50 2.2-2.6 ms) and passed 200 kills, but has no
  search (needs our own matcher or tantivy), the file is 45 % larger (17.8 MB), majors 3.0, 4.0 and
  5.0 came within 16 months (5.0 changed a value encoding), and one person writes nearly all of it.
  Kept as the second choice.
- One JSON file per presentation (as ProPresenter keeps .pro files): passed 200 kills but import
  takes 11-16 s (one fsync per file), saves 8-9 ms with spikes to 61 ms, load is the slowest, and
  on Windows a rename is not durable without MOVEFILE_WRITE_THROUGH.
- Fully normalized tables (slides, elements, actions): every model change would need a migration,
  load would join 15,742 slides back together, and no query looks inside a slide except search.
- The whole library as one document: saving one song would rewrite 10.6 MB.
- FTS5 prefix index (prefix='2 3'): 3-letter queries stayed at about 2.5 ms (ranking hundreds of
  matches is the cost, not finding terms) and the file grew by 0.7 MB.
- sqlx 0.9: the same libsqlite3-sys underneath plus an async runtime the synchronous core does not
  use. Turso (Rust rewrite of SQLite) 0.8.4: not 1.0, SQLite compatibility not complete, FTS
  experimental. libSQL 0.10: a C fork whose new work moved to Turso. fjall 3: LSM-tree built for
  write-heavy loads, no search. sled: no release since 2024. postcard/bincode: cannot read the
  model's internally tagged enums.

## Watch out
- SQLite 3.7.0 to 3.51.2 has the WAL-reset corruption bug (two connections writing or
  checkpointing at the same moment). The bundled 3.55.0 is fixed, and the EXCLUSIVE lock means a
  second connection cannot exist anyway. Do not switch to a system SQLite.
- While the core runs, nothing else can open the store (EXCLUSIVE lock). Backups must go through
  the core (VACUUM INTO), not by copying the file.
- Deleting an unknown id is an error on purpose. Nested playlists have no row: save or delete
  their top-level folder.
- A model field without a serde default makes old documents fail to load. Add #[serde(default)]
  to new fields, or bump DOC_VERSION in sqlite.rs with a migration that rewrites the documents.
- ProPresenter copies can share a UUID; import fails on a duplicate presentation id, so the
  importer has to give a copy a fresh id.
- The kill loop covers process crashes. Power-loss safety rests on synchronous FULL and SQLite's
  own crash testing; it was not simulated here.
- Clean builds compile the 9 MB sqlite3.c once (about 90 s on the server; MSVC on the PC).
