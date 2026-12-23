---
title: Turso is an optional feature of the store benchmark because it did not compile on the church PC
author: Blackshrub
date: 2026-12-10
branch: store-bench-fix
id: l-43d1f3a7
scope: repo
status: active
src: agent
touches:
  - tools/store-check/Cargo.toml
  - ".github/workflows/store-bench.yml"
---

## Decided
- turso_core 0.8.4 failed to compile on the church PC's Rust toolchain (E0308 in
  index_method/fts/directory.rs: DynVec::new_in expected Global, found DynAllocator), so store_check
  failed to build there and no backend was measured. Turso is now behind `--features turso`; the PC
  workflow measures SQLite (chosen) and redb as a reference.
- store-bench checks every exit code and cleans up in finally: the first PC run reported success
  while every step had failed, because $ErrorActionPreference was Continue and nothing checked
  $LASTEXITCODE.

In the code: tools/store-check/Cargo.toml (optional turso), tools/store-check/src/main.rs (cfg feature), .github/workflows/store-bench.yml.
