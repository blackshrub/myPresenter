---
title: The installed program starts through a separate supervisor exe that quits the engine by closing its stdin
author: Blackshrub
date: 2026-12-11
branch: installer
id: l-580499fa
scope: repo
status: active
src: agent
touches:
  - core/src/bin/mypresenter-start.rs
  - core/src/update.rs
  - core/src/system.rs
  - core/Cargo.toml
  - ".github/workflows/package.yml"
---

## Decided
- Velopack's main exe is a separate bin, mypresenter-start (GUI subsystem, no console), not
  mypresenter.exe. Every test workflow runs mypresenter.exe as a console program and reads its
  output; PowerShell does not wait for a GUI-subsystem exe, so making the engine GUI would break them.
- The supervisor asks the engine to quit by closing its standard input (engine flag --supervised).
  Windows has no SIGTERM, and this needs no Quit command in the API. An engine whose supervisor
  dies also sees end of input and quits, so no orphan keeps the outputs.
- Engine exit code 0 means quit or "Restart to update" (velopack's apply_updates_and_restart exits 0):
  the supervisor closes the window and ends. Any other code is a crash: start again, 1 s, doubling
  up to 30 s while it keeps crashing within a minute.
- MYPRESENTER_NO_WINDOW is an environment variable, not an argument: Update.exe restarts the main exe
  without the old arguments but with the inherited environment.
- The install test gives the app its own data folder by setting LOCALAPPDATA for the started
  processes only (core::settings::data_dir reads it); Velopack still installs to the real
  %LOCALAPPDATA%\myPresenter.App (it uses the known-folder API), so uninstall is tested against the
  real library folder, which must come out byte-identical.
- Update checks: first 20 s after start, then hourly, only Monday to Friday in UTC+7 and while nothing
  is on air (slide, background, props, stage message or audio in telemetry). The on_air flag starts
  true, so nothing downloads before the first frame.
- GithubSource with prerelease = true always: each release's releases.<channel>.json keeps the
  channels apart, so stable copies never pick up beta releases.
- Settings.update absent in SetSettings keeps the stored source and token (older clients would
  otherwise wipe the token).
- New proto field numbers sit apart (SetupInfo and Settings 20+, Telemetry 30, Request 60+) so
  parallel branches adding fields do not collide.

## Watch out
- velopack pulls ureq, rustls and aws-lc-sys. aws-lc-sys needs NASM on Windows unless its
  prebuilt-nasm feature is on, and the PC has no NASM: core/Cargo.toml enables it for Windows.
  aws-lc-sys does not cross-compile on the Linux server, so Windows-only code (core/src/system.rs,
  the supervisor) is checked in a small shim crate with x86_64-pc-windows-msvc, without velopack.
- workflow_dispatch and repository_dispatch only work for workflows on the default branch: a branch-only
  workflow runs from a push that changes a values file (tools/package/run), as gpu-contention does.
- The package job runs on the light runner beside gpu jobs: its own cargo target
  (D:\mypresenter\target-light-*), API port 4796 and NDI name, or it would race their builds and names.

## Tried and ruled out
- Making mypresenter.exe itself the supervisor in one GUI-subsystem exe: breaks every workflow that
  pipes its output (see above).
- A Quit request over the API for the supervisor: it would need a WebSocket client in the supervisor;
  closing stdin does the same with std only.
