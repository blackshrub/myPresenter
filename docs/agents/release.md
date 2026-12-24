# Build and release myPresenter and myPlan

Read this before any build, stage, submission, publish or deploy. [AGENTS.md](../../AGENTS.md) still applies.

Start with `apps/myplan/scripts/ship.sh` for myPlan ([the steps and the simulator setup](myplan-release.md)), `apps/remote/scripts/` for the Remote, `tools/package/vm-build.sh` on the Windows VM for Windows, and [Making a release](../install/README.md#making-a-release) for a stable release.

## Builds

- Build, sign and test every Windows installer on the always-on Windows VM with `tools/package/vm-build.sh`: a test build, a stable stage (`--stage`) and the stable installer test (`--install`, through `staged.py install`). The Mac release runs on the owner's Mac through the release helper folder on this server. There is no beta, only stable releases.
- Finish myPlan app testing during development, with the development build and simulators. Follow the myGKBJ and myPastoral release flow: one production IPA and one production AAB, submitted directly to the stores. Between production build and submission add no preview build, private OTA step, app launch, simulator run or other test pass. Keep signing, archive identity, store validation and submission receipts. Use compatible installed production builds for later OTA updates.

## Release every target together

- Build the Windows installer, the Mac package and the Web app from the same Flutter source, commit, product version and API contract. Use platform adapters for storage, transport, preview and device operations. The booth core owns physical outputs. A release needs every artifact and passing checks for every target, all staged before publishing. A test build (`vm-build.sh <version>`) is a development and installer check. Follow [Making a release](../install/README.md#making-a-release).
- `presenter.gkbj.org/` serves the shared Web app, `mypresenter.gkbj.org` the marketing site and the existing update feed.
- New pages of the site between two releases: `python3 -B tools/package/publish_stable.py --site` from a clean checkout of `main`. It keeps every download and the update feed, and prints the folder with the previous pages. To go back, exchange that folder's `public` with `site/public`.
- Every release carries yt-dlp's newest release, because the segment music depends on it (owner, 18 Dec 2026). Run `tools/package/yt-dlp.sh check` before a release build and, when it names a newer version, `tools/package/yt-dlp.sh update`, then commit `tools/package/yt-dlp.txt`. `vm-build.sh --stage` and the stable Mac build stop without it.
- Publishing a stable release switches only the Web files and keeps the running gateway. Before you publish, run `bash gateway/deploy.sh` from the release checkout: it sets up the TURN server for guest laptops (`gateway/turn.sh`) and puts a changed gateway live, or does nothing when the live one matches.
- FaithFlow's TURN server (`turn.flow.gkbj.org`) is the spare. Leave its configuration as FaithFlow set it. When FaithFlow changes its secret, run `bash gateway/turn.sh` and restart `mypresenter-web`. Addresses are in `tools/own-server.sh`.

## One public repository

- `blackshrub/myPresenter` is the only repository, and it is public (owner, 24 Dec 2026). Everything we develop goes there in English. What reaches GitHub cannot be taken back.
- What is not in git lies in one folder of the server, `$MYPRESENTER_LOCAL`, with the same paths as here: Bibles under copyright, `google-services.json`, the Expo account (`apps/*/expo-owner`), and `tools/own-server.sh` with addresses. `.gitignore` names each of them. Give a new worktree or clone its copy with `cp -an /srv/gkbj-group/mypresenter-local/. <folder>/`. Change the file in that folder first.
- Nine Bibles stay out of git: TB, TB2, BIMK, NIV, ESV, NKJV, NLT, NASB and CSB. No permission of their publishers is on record. KJV and CUVS are in the repository. `vm-build.sh` and the Mac package take the nine from that folder.
- The pre-push hook runs `tools/public/guard.mjs` on every new commit. It stops at a file that must stay out, an address from `tools/public/local-words.txt`, an unknown e-mail address, a secret, a broken link, or Indonesian in code and documents. Never push with `--no-verify`.
- After each release: `gh release create v0.4.27 --repo blackshrub/myPresenter` with a short text in English and a link to the download page. Installers stay on mypresenter.gkbj.org. Then raise `released` in `marketing/upcoming.mjs`, run `node marketing/readme.mjs`, and change "the next version" in the README to what people can download now. The site drops its own marks when it is published.
- A pull request from outside: read every changed line before you run it, because the checks execute its code. Run them in a clone without the local files, and give that clone the `user.name` and `user.email` of the main checkout. Then merge it here with `git merge --no-ff` and push: the button on GitHub signs the merge with the owner's own e-mail address. Thank the contributor in the pull request and say what you changed.
- Actions stays off: `gh api -X PUT repos/blackshrub/myPresenter/actions/permissions -F enabled=false`.
- The history before 24 Dec 2026 is in `/srv/gkbj-group/mypresenter-history.git` on the server. Never push it: it holds the nine Bibles.

