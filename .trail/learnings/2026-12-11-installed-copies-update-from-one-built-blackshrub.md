---
title: "Installed copies update from one built-in feed on our server, quit by stdin under a separate supervisor"
author: Blackshrub
date: 2026-12-11
branch: installer
id: l-c83c6028
scope: repo
status: active
replaces: l-580499fa
src: agent
touches:
  - core/src/bin/mypresenter-start.rs
  - core/src/update.rs
  - core/src/system.rs
  - core/Cargo.toml
  - ".github/workflows/package.yml"
---

## Decided
- Updates come from https://mypresenter.gkbj.org/updates/<secret>/ (velopack HttpSource). The secret is
  compiled in from MYPRESENTER_UPDATE_FEED (repository secret UPDATE_FEED_PATH in package.yml), the
  same for every install: the owner refused a token per computer ("10 computers"). It hides the feed
  from search engines only; anyone with the exe can read it. settings.json update.source overrides it
  with a folder for offline updates.
- Velopack's main exe is a separate GUI-subsystem bin, mypresenter-start; mypresenter.exe stays a console
  program because every test workflow pipes its output and PowerShell does not wait for GUI exes.
- The supervisor stops the engine by closing its stdin (engine flag --supervised): no SIGTERM on Windows,
  no Quit API needed, and an engine whose supervisor dies quits too. Exit 0 = quit or update (velopack
  exits 0 after starting Update.exe): the supervisor ends; anything else is a crash and restarts.
- MYPRESENTER_NO_WINDOW is an environment variable because Update.exe restarts the main exe without the
  old arguments but with the inherited environment.
- On-air checks for updates use Show::anything_on_air (main's fix: the empty start-up presentation
  reports slide 0 in telemetry, which is nothing).

## Watch out
- velopack's ureq pulls rustls with aws-lc-sys; the PC has no NASM, so core/Cargo.toml turns on
  aws-lc-sys prebuilt-nasm for Windows. It does not cross-compile on the Linux server: Windows-only code
  is checked in a small shim crate.
- workflow_dispatch needs the workflow on main: until then a push changing tools/package/run runs it.

## Tried and ruled out
- A private GitHub releases repo with a read-only token per PC (built and published once): dropped by the
  owner for the token per computer.
