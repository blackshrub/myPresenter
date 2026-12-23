---
title: "Stable releases from the Windows VM, no beta"
author: Blackshrub
date: 2026-12-18
branch: ops/windows-vm-build
id: l-244fb43d
scope: repo
status: active
src: agent
touches:
  - tools/package/vm-build.sh
  - tools/package/vm-package.ps1
  - tools/package/staged.py
  - tools/package/install-stable.ps1
  - tools/package/publish.sh
---

## Decided
- Every Windows release step runs on the Windows VM (VM 102), never on the booth PC, which is off most of the week (owner, 18 Dec 2026). vm-build.sh --stage builds Windows and Web and keeps windows.tar; staged.py install runs vm-build.sh --install, which installs the public previous stable over SSH as mpbuild (no desktop, PC_IN_USE), lets it make an operator profile, runs install-stable.ps1 and removes everything. staged.py and publish.sh read the run records in /var/lib/mypresenter-build/runs (result.json and log, root only) instead of GitHub runs.
- myPresenter has stable releases only. The owner said "kita tidak mengenal beta untuk aplikasi ini" after 0.4.12-beta.1 had proved a beta route (signed on this host, install and N+1 update on the VM). That route was removed again; 0.4.12-beta.1 stays on the internal feed, unused.
- 0.4.12 was the first release this way: stage run 1008, installer run 1009, helper folder /scratch/work/mpr0412.3f4TiQbs. Start the next one from that folder: its prepare-release.sh reads the VM stage run, and first-check.sh, wait-seal.sh, wait-install.sh and publish.sh call no gh.

## Watch out
- Over SSH, mpbuild needs WMI Enable and Remote Enable on root\cimv2 (Get-CimInstance Win32_Process) and root\StandardCimv2 (Get-NetTCPConnection); both were granted with pve-win. Without them Assert-OperatorAway and install-stable.ps1 stop with Access denied.
- A push to main between stage and publish forces a new stage and a new Mac build, because staged.py requires the release commit to be main. On 18 Dec a two-line AGENTS.md push did that. Ask every session working on myPresenter to hold pushes first (ListAgents, SendMessage), and send "published" after.
- The Mac build in the helper folder: rustup comes from the versioned archive URL (the dist URL changed with rustup 1.29.4 and broke the pinned hash); macOS bash 3.2 has no BASHPID, so per-try names use $RANDOM; a failed try kills its background downloads (killtree), or the next try reads a half-written flutter.zip.
- The installer test once failed at Require-Idle right after the update check and passed on a rerun. Require-Idle now names the process or port; rerunning staged.py install needs no new stage.
- The Mac can start before the VM stage ends: prepare-release with the next run number, which first-check.sh then verifies.
