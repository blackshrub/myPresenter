---
title: "A myPresenter release reuses the previous version's relay folder, whose scripts pin version numbers"
author: Blackshrub
date: 2026-12-16
branch: main
cost: { minutes: 46, tokens: 214043 }
id: l-104c6703
scope: repo
status: active
src: agent
touches:
  - docs/roadmap-next.md
  - core/src/editors.rs
  - renderer/src/video.rs
  - tools/package/staged.py
  - tools/package/publish.sh
  - tools/package/install-stable.ps1
  - docs/install/README.md
---

## Decided
A stable release copies the previous release folder on vm101 (/scratch/work/mypresenter-0XY.*): the Mac runs one command, bash <(ssh -n vm101 'cat <stage>/mac-0XY.sh'), and pulls build.sh, package.sh and verify.sh when their .ready hash changes. The server then runs fetch.sh, seal.sh, verified.py, staged.py install, publish.sh --staged, public-check.py, download.cjs, fleet.sh, evidence.py and remove-draft.py. The NDI library comes from NDI's official Apple SDK package (lib/macOS/libndi.dylib), and its hashes did not change between 0.4.4 and 0.4.5.

## Watch out
Several helpers pin the old and new version and fail in ways that look like release problems: upgrade.dart (the update test only runs when the old version matches its hard-coded value, and it waits for a fixed ready version), download.cjs, verified.py, public-check.py, precheck.py, evidence.py and remove-draft.py. Replace every version before you start, and repin the upgrade.dart hash in verify.sh.
source.tar must hold a checked-out tree. A no-checkout clone looks like deleted files to the clean-tree check on the Mac.
The booth installer refuses while the booth PC has had input in the last 2 minutes or the operator app is open. That attempt changes nothing, so a guarded retry is safe.
The gateway idle check counts every booth. The owner's MacBook test booth can report a Live rundown and finished transfers that have nothing to do with the Windows booth.
Run the publish tests from tools/package (python3 -m unittest test_publish_stable).

In the code: tools/package/staged.py, tools/package/publish.sh, tools/package/install-stable.ps1 (PresenterIdle), docs/install/README.md "Making a release".
