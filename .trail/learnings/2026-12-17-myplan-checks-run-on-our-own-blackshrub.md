---
title: "myPlan checks run on our own server before a push, not on paid GitHub runners"
author: Blackshrub
date: 2026-12-17
branch: myplan/audit-20261217
id: l-a72f3a92
scope: repo
status: active
src: agent
touches:
  - ".github/workflows/myplan-build.yml"
  - AGENTS.md
  - apps/myplan/README.md
  - apps/myplan/src/components/landscape.tsx
  - apps/myplan/src/features/rundowns/editor.tsx
  - apps/myplan/src/features/rundowns/inspector.tsx
  - apps/myplan/src/platform/surface.web.tsx
  - apps/myplan/src/theme/global.css
---

## Decided
The owner will not pay for GitHub Actions. The same checks run on vm101: a quick set before each push, the full set before a release.
The Firebase file is committed, as in myPastoral, and the runtime leaves out .gitignore and npm scripts. This starts with the 1.0.2 native build. Updates go in as in myGKBJ and myPastoral, without a private channel first.

## Tried and ruled out
The GitHub workflow was the release gate on paper. Its budget ran out, so every run failed in seconds without starting a job and looked like a code failure.
Recomputing the runtime at the exact release commit, inside and outside git, with the Firebase file given in four ways and without it. iOS always matches the store build. Android never does.

## Watch out
The hook must be activated once per clone. The full set needs a libclang and the compiler's own headers, or the booth build stops in bindgen.

In the code: .githooks/pre-push, apps/myplan/scripts/ci.sh [full], git config core.hooksPath .githooks
The only input that is Android's alone is the private Firebase file. The content used for the store build was not kept, which is the likely cause. An Android update prepared now is held by the release gate, and published by hand it would reach no phone. myPastoral had the same kind of fault from a .gitignore change. Changing what the runtime is made of cuts off installed builds, so do it only with a new native build.

In the code: 1.0.1 Android 9e271ce2, recomputed 48106608 with the file and 9ce621e5 without, iOS 155ca77b. apps/myplan/scripts/runtime.mjs, app.config.ts, FaithTracker mobile/fingerprint.config.js
