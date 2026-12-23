---
title: "Send the iOS archive from the server through Apple's own upload API"
author: Blackshrub
date: 2026-12-17
branch: myplan/delete-request
id: l-4a512013
scope: repo
status: active
src: agent
touches:
  - apps/myplan/README.md
  - apps/myplan/scripts/release-apple.mjs
  - apps/myplan/scripts/release-eas.mjs
  - apps/myplan/scripts/release-stores.mjs
  - apps/myplan/tests/release.test.mjs
---

## Decided
The server uploads the myPlan IPA through Apple's build upload API, as myPastoral does. The owner decided on 4 December 2026 that native builds and store submissions stay on our own machines. Only OTA updates use Expo.

## Tried and ruled out
- Fastlane pilot on the server. It needs Apple's iTMSTransporter, which comes with a Mac. The first 1.0.2 submission stopped there after 40 seconds and the script hid the message.
- EAS submit. It goes through Expo, against the owner's decision.

## Watch out
- Apple can hold an empty upload record for the build number, in the state AWAITING_UPLOAD. The one for 1.0.2 appeared at the time of the Mac build. Remove it before the upload.
- Apple can have the archive although the reply was lost. Ask Apple for the upload record first. Google Play has no such check here, so a person looks at the console before a retry.

In the code: uploadBuild in apps/myplan/scripts/release-apple.mjs, called from submit in release-stores.mjs. The same flow is in FaithTracker mobile/scripts/asc-upload-ipa.mjs.
