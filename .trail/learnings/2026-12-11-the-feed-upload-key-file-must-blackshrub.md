---
title: "The feed upload key file must be deletable by the runner's user: full control for that user alone"
author: Blackshrub
date: 2026-12-11
branch: feed-publish
id: l-8756095e
scope: repo
status: active
src: agent
touches:
  - ".github/workflows/package.yml"
  - tools/package/pc-test.ps1
---

## Decided
- The package workflow writes FEED_UPLOAD_KEY to $RUNNER_TEMP\feed-upload.key with icacls
  /inheritance:r /grant:r "<user>:F". OpenSSH for Windows accepts any rights as long as no other
  principal can reach the file, and full control lets the always() step delete it.
- The removal step throws when the file is still there, and the publish step deletes a leftover first.

## Tried and ruled out
- Granting the user Read only (the usual chmod 600 reflex): Remove-Item -ErrorAction SilentlyContinue
  failed without a word, the runner's own temp cleanup failed too, the private key stayed on the PC,
  and the next job's WriteAllText failed with access denied (run 48750193470). Removed by hand with
  pc-run 48752190445.

## Watch out
- publish needs release: the uploaded releases.<channel>.json replaces the server's index, and only the
  channel folder D:\mypresenter\releases\<channel> lists every version. A version packed there but not
  published must be taken out of that folder (packages and index) before the next publish.
