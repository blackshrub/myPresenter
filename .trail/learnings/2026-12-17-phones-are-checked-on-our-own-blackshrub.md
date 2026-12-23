---
title: "Phones are checked on our own server by hand, the Remote before every push that touches it"
author: Blackshrub
date: 2026-12-17
branch: chore/own-server-checks
id: l-ab6b85dc
scope: repo
status: active
src: agent
touches:
  - tools/check-android.sh
  - tools/check.sh
  - apps/myplan/scripts/ci-device.sh
---

## Decided
Both GitHub workflows for myPlan and the Remote are deleted. The Remote's types, tests, portal and bundles run in the push hook (30 s). The Android device check is a command of its own and belongs to development: the owner forbids a device pass between the production build and the stores.

## Watch out
The myPlan test app is kept per native version, so its long build (about 15 minutes) returns only when the native side changes. ninja starts a compiler for every core it may use: the builds are held to 16 cores because this server also runs production. iOS is not covered here, only on the owner's Mac.

In the code: tools/check-android.sh, tools/check.sh (remote, android), .githooks/pre-push, ~/.cache/myplan-ci/apk, MYPLAN_EMULATOR_PORT, MYPLAN_APK in apps/myplan/scripts/ci-device.sh
