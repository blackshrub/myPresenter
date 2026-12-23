---
title: "Releases build Web beside Rust on the booth PC, send each byte once, and GitHub runs nothing by itself"
author: Blackshrub
date: 2026-12-17
branch: audit/desktop-20261217
id: l-15f3d495
scope: repo
status: active
src: agent
touches:
  - ".github/workflows/lyricref-search-check.yml"
  - ".github/workflows/myplan-build.yml"
  - ".github/workflows/package.yml"
  - ".github/workflows/pptx-bench.yml"
  - ".github/workflows/remote-build.yml"
  - ".github/workflows/runner-windowless.yml"
  - ".github/workflows/test-library.yml"
  - ".github/workflows/visuals-check.yml"
  - ".github/workflows/web-build.yml"
  - AGENTS.md
---

## Decided
- The booth PC builds the Web app inside the Windows job, beside the Rust compiler. Before, Web (5 min) ran first on the same runner and everything waited for it.
- The booth PC sends its build straight to our own host over SSH, not through a GitHub draft. The church's line uploads 10 to 11 MB/s, but only 0.85 to 1.9 MB/s to GitHub, so a smaller archive hardly helped: 61% fewer bytes saved 14% of the time. A difference against the last release (52 MB instead of 168) works too, but is not worth a new tool at this speed.
- The archive carries each byte once: Setup ends with the whole update package when there is no Authenticode, so the signing host cuts it out and compares the hash the build recorded. The lower-version installer for the upgrade test stays on the booth PC; only its hash travels.
- No workflow starts by itself and no release build uses a GitHub machine: the owner does not pay for them. One local command runs every check before a push.

## Tried and ruled out
- Archiving rundowns from the sidebar: the owner decided on 16 Dec that operators create or delete rundowns only. The API ignores the flag on purpose.

## Watch out
- The release helper scripts copied from the previous release folder still ask for a successful "web" job and for bootstrap.exe on the signing host. Both are gone from the stage run: expect only the package job, read bootstrap.sha256, and drop the draft download and its cleanup.
- Seal, install and publish need main to stay on the released commit. Ask the other sessions to pause pushes and gateway deploys first.
- The next release starts from the 0.4.11 helper folder. Its prepare-release.sh makes the new folder from the last one, the version, the stage run and a clean checkout. Start the waiting steps after it: first-check.sh, wait-seal.sh, wait-install.sh. Publishing stays a separate step.
- The first 0.4.11 build on the Mac stopped because a download was cut off. The Mac's window keeps waiting: change build.sh, write its new hash to build.ready and it tries again with the files it has. Nobody has to start it again.
- Pip's libclang needs GCC's header folder, or the FFmpeg bindings fail with "limits.h not found".

In the code: tools/check.sh, tools/package/web-windows.ps1, tools/package/windows.ps1 (Start-PresenterWeb, Complete-PresenterWeb), tools/package/staged.py (cut_update), .github/workflows/package.yml, /scratch/work/ffmpeg/env.sh; helper scripts in /scratch/work/mpr0411.Qmuxx3QE.
