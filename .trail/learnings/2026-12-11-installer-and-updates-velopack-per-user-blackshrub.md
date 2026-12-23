---
title: "Installer and updates: Velopack per-user, unsigned for now, LGPL FFmpeg recommended"
author: Blackshrub
date: 2026-12-11
branch: install-research
id: l-92edd026
scope: repo
status: superseded
src: agent
touches:
  - core/src/settings.rs
  - renderer/src/ndi.rs
---

## Decided
- Recommended installer and updater: Velopack (vpk 1.2.161, MIT), per-user Setup.exe without admin, updates from a GitHub release (private repos work with a token: GithubSource sends a Bearer token) or from a folder (AutoSource picks the source from one settings string). Deltas measured on a 201 MB stand-in payload: 2.4 MB and 10.7 MB against a 117-123 MB full package. Owner decisions are listed in docs/install/research.md; nothing is decided by the owner yet.
- Unsigned for now: Azure Artifact Signing has no Public Trust for Indonesia (organisations in 12 listed regions, individuals in the US and Canada only), and a self-signed certificate changes nothing for SmartScreen or Smart App Control.
- The LGPL FFmpeg build drops only GPL-only parts we do not use (x264, x265, Xvid, AVS2, DVD, rubberband, vid.stab, frei0r, AviSynth), and it removes the GPL/NDI conflict if a copy ever leaves the church.
## Tried and ruled out
- MSIX: new AppData files of a packaged app are redirected and deleted at uninstall (library loss risk) and every PC must trust the certificate. WiX v7: no updater, maintenance fee above US$10,000 revenue. Inno Setup 7 and NSIS: no updater, no deltas. cargo-packager: no release since 2025-11-27. cargo-dist: CLI tools, WiX v3.
## Watch out
- Velopack kills every process running from the install folder when it applies an update, when Setup.exe overwrites an install and on uninstall (force_stop_package), and it auto-applies a downloaded update at start unless set_auto_apply_on_startup(false). Apply only on the operator's click with nothing on air.
- Uninstall deletes %LOCALAPPDATA%\<packId> entirely; the library is in %LOCALAPPDATA%\myPresenter, so the packId must not be myPresenter (package.yml uses myPresenter.App).
- Setup.exe and Update.exe call the main exe with --veloapp-* and kill it after 15-30 s: the core needs the velopack crate before the first installer; package.yml refuses until core/src/bin/mypresenter.rs calls VelopackApp.
- vpk packs Windows apps on Linux only with the directive first (vpk [win] pack ...) and -r win-x64 (default x86); --msi and --signParams exist only on Windows.
- wgpu 30's Dx12Compiler::Auto uses dxcompiler.dll when it is on the PATH, else FXC, so a dev PC and a clean PC can differ.

In the code: .github/workflows/package.yml (draft, never run), docs/install/research.md, core/src/settings.rs (data_dir), renderer/src/ndi.rs (NDI_RUNTIME_DIR_V6 lookup).
