# Working on myPresenter

Work with PUA for persistence and Moyu for scope: finish the outcome with the smallest coherent change. Preserve live output safety, accessibility, release gates and unrelated work. Record independent findings as GitHub issues, in English, when they matter to operators.

## Read before you act

These files hold rules with the same force as this one. When the work matches a row, your first tool call opens the named file and reads it in full, also when you only plan, answer or review, and also as a subagent. Naming it as a later step is not enough, and a request to run or change nothing still allows reading it. When two rows match, read both. Read them again after a compaction.

| Work | Read first |
| --- | --- |
| Anything an operator, PIC or speaker sees or uses: a screen, control, label, tooltip, motion, guide text or background, a UI audit, or a file in `ui/lib`, `apps/*/src` or a gateway page | [docs/agents/design.md](docs/agents/design.md) |
| New or changed data on a song, card or rundown, a field or enum value, an operator action or core command, `api/proto`, `contracts/`, or a payload or rule shared with myPlan | [docs/agents/contracts.md](docs/agents/contracts.md) |
| Any build, version, stage, store submission, publish or deploy, the gateway or TURN server | [docs/agents/release.md](docs/agents/release.md) |

## Read the context that can change the result

- Start with `git status --short`, then `rg --files` or a scoped `rg -n` to the entry point. For each behavior in scope read the implementation, its direct consumers and the nearest tests. Expand only for a specific missing fact, an affected caller or a test failure. Reuse earlier reads unless the source changed.
- Follow links when they answer a task question. Historical reports, generated files and unrelated packages stay out of the initial read. For a generated contract or localization file, start with its source and look up the generated signature only when needed.

| Work | Start here |
| --- | --- |
| Operator workflow and priorities | [Decisions](docs/decisions.md), [Philosophy](docs/philosophy.md), [Roadmap](docs/roadmap.md), the open [issues](https://github.com/blackshrub/myPresenter/issues) |
| Playback and output | Relevant part of the [README](README.md), then trace the command or telemetry field through `ui`, `api`, `core`, `engine` or the output path it uses. |

## Verify once after batching related edits

- Before a code edit, identify the observable behavior that will prove it. While editing, run a single named test or a minimal manual reproduction only when it resolves a concrete decision. A failed attempt can be repeated after fixing its blocker. Keep the full suite for the end.
- At the end, run the narrowest check that covers the changed behavior and affected callers. Documentation: links and the diff. Flutter: affected test files together, once. Rust: the owning package or test. Copy, layout or interaction: the affected rendered states with the existing visual checks. Full suites: release gates, foundational changes, explicit requests, or a regression whose reach is unresolved.
- Reuse a passing result while its command, relevant code and dependencies, fixtures and runtime conditions still match. When a check fails, fix the first actionable failure and rerun that check. Broaden only when the failure identifies another affected path. Release and CI requirements apply independently.
- Log verbose commands to a temporary file. On success read the exit status and summary, on failure the first actionable diagnostic, and open more only to answer a specific question. Keep the command and outcome for the handoff.

## Check here, never on GitHub

- Actions is off. Run `tools/check.sh` on this server and fix what it finds before a push. Its `booth` part runs the app against a real core, with the test list that also ends the Mac release (`tools/booth-tests.sh`).
- `tools/check.sh android` tries myPlan on an Android emulator, with an update and its rollback, and builds the Remote APK. Run it during development when a change touches the phones.
- `tools/check.sh qa` walks common tasks on the Web build with a real core and fails when a task takes more steps than `tools/qa/tasks.mjs` allows. Run it when a change touches one of those flows, and add a task for a new common one.
- No release step needs the booth PC, which is often off. Checks that need its screens, NDI or sound are scripts someone starts there by hand, such as `tools/pc/booth-check.ps1`.

## wgpu is always the newest

- Use the newest stable wgpu, always (owner, 24 Dec 2026). `tools/check.sh` compares ours with crates.io and stops when a newer one is out. Update it then, before other work: read its changelog, run the renderer tests, and compare the frame times.
- `gpu-video` and `vmx` share the GPU device, so they need the same version. Until their own release follows, `third_party/` holds a copy with only the changes for wgpu ([how](third_party/README.md)).

## English in the code and on GitHub

- Everything in the code and everything that goes public is in English: identifiers, file and folder names, comments, documents, scripts, tests, commit messages, and every issue, pull request, template and page on GitHub. Contributors come from many countries (owner, 23 Dec 2026). Indonesian belongs only in localized content: the app's `id` strings and guide, the site's Indonesian pages, songs, Bible texts and test data about them. Stored ids such as `latar:` keep their old form, because saved libraries contain them; a comment says what they mean. `node tools/public/english.mjs` checks it.

## All work goes to main

- There is one repository, and it is public (owner, 24 Dec 2026). Everything we develop goes there, also these rules and the release scripts, and what is pushed cannot be taken back. Addresses, accounts, keys, a church's own songs and Bibles under copyright stay in files that `.gitignore` names: [the rules](docs/agents/release.md#one-public-repository).
- Merge each finished change to `main` as soon as `tools/check.sh` passes. Then delete its branch, here and on GitHub, and remove its worktree. Never keep work on a branch to wait for the owner (owner, 19 Dec 2026). A release still needs the owner's word.
- From the stage of a release (`vm-build.sh --stage`) until the releasing session says "published", push nothing to `main`: a push forces a new stage and a new Mac build. Tell every running myPresenter agent session before the stage.

## One frontend per product, with an exception for myPresenter Remote

[The owner's highest priority](docs/decisions.md#one-frontend-per-product): develop each change once.

- Share screens, flows, state, rules, copy, localization and tests across all targets of a product. myPresenter has one adaptive Flutter frontend for Windows, Web and macOS, myPlan has one in React Native and Expo (`apps/myplan`) for Web, Android and iOS. Limit platform code to packaging and device adapters. Reject separate clients that require parallel fixes or repeated manual review for these two products.
- Only myPresenter Remote keeps two frontends (owner, 16 December 2026): the browser portal in `gateway/` and one React Native and Expo app in `apps/remote/` for Android and iOS. Keep invitation scope, Live authority and the protocol in the same gateway. Verify both against the same speaker scenarios.
- One release pipeline per product: one commit and version, automated checks on every supported target, one combined result. Hold the release if parity fails on any supported target.
