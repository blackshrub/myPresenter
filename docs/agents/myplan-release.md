# Release myPlan

These steps work only on the project's own server and Mac.

## Change the interface in the iOS simulator

Open Device Hub on the Mac and run this in Terminal. `vm101` is the server in the Mac's SSH settings.

```bash
bash <(ssh -n vm101 'cat /srv/gkbj-group/mypresenter/apps/myplan/scripts/mac-dev.sh')
```

Keep Terminal open. The [Mac script](../../apps/myplan/scripts/mac-dev.sh) picks the simulator **myPlan** by name and uses the same UDID until it ends. Xcode installs the debug build `org.gkbj.myplan.test` when it is needed. Metro watches `src/` and `assets/` on the server. Check changes with Fast Refresh, and reload only myPlan if you must. Control-C closes the connection, and the same command opens it again.

On the server, `/var/lib/myplan-mobile-qa/serve.sh` runs Metro on port 8297 and the test API on port 18745, both on loopback. To test lyrics in the simulator, start the test server with `--preparation-worker` and the address `ws://127.0.0.1:18044/api`. That uses the lyric engine of the server with a test account and library, and it can look for references on the web. Without the option, automatic tests use the lyric answers of a simulated booth. When Fast Refresh misses a change, run `node /var/lib/myplan-mobile-qa/reload.mjs` on the server. It checks the names of the simulator and the app before it reloads. After a change in dependencies or native settings, bring the test worktree in line with the source, run `pnpm install --frozen-lockfile` there, restart `myplan-dev-metro`, and run the Mac command again.

## Prepare and restore a release

**One command for every target.** Merge the change to `main`, then run this in `apps/myplan` of a clean checkout on the server.

```bash
bash scripts/ship.sh
```

[ship.sh](../../apps/myplan/scripts/ship.sh) works in order and stops at the first failure.

1. It checks the commit with `ci.sh full`. A result that already passed for the same commit is used again.
2. It prepares the package in `/srv/gkbj-group/.myplan-releases/<SHA>` and practises the switch of the Web app in both directions on a local gateway.
3. It sends the IPA and AAB to the stores when this version needs a new native build.
4. It installs the gateway when its code changed. [deploy.sh](../../gateway/deploy.sh) returns to the previous version when the service is not healthy. On Sunday from 06:00 to 13:00 Jakarta time the gateway does not restart.
5. It publishes the Web app and the update for both phones. If one fails, all three return to the previous version.
6. It sends a silent push to phones that turned on file receipts.

`bash scripts/ship.sh check` stops after the second step. The command uses the Expo account that is signed in on the server, or `EXPO_TOKEN`.

### When a native build is needed

An update reaches only phones with the same runtime. The runtime changes with native modules, permissions, the icon, the app version or the Firebase settings. npm scripts and `.gitignore` do not count; see [fingerprint.config.js](../../apps/myplan/fingerprint.config.js). `store.json` in the release folder records the runtime of the last build that went to both stores.

When a new build is needed, `ship.sh` prints two commands and stops. Run **one production build per platform**.

- **The server** makes the AAB with JDK 17, the Android SDK and the upload key from EAS.
- **The Mac** makes the IPA with Xcode, CocoaPods and fastlane and copies it to the release folder on the server. Run it in Terminal, so that EAS can ask for an account or certificate.

Both scripts check the signature, update channel, runtime and app identity. Run `ship.sh` again when both are done. The server uploads the IPA through the App Store Connect API and the AAB through fastlane. The new version goes straight to production on Google Play and to App Review. An older iOS version in the queue is cancelled and replaced. iOS uses [automatic release after approval](https://developer.apple.com/help/app-store-connect/manage-your-apps-availability/select-an-app-store-version-release-option/). Before you raise the version, write its text in [release-notes.json](../../apps/myplan/store/release-notes.json). The script stops before the upload when the text is for another version. The [reviewer access](../../apps/myplan/store/README.md) must still work.

On the Mac, add `--resume "$FOLDER"` to check a finished IPA again, `--open` to open Xcode, or `--verify` to check compilation without signing. The App Store Connect key is used for a moment and then deleted.

### How phones receive an update

The rules are in [ota-startup.ts](../../apps/myplan/src/platform/ota-startup.ts). An update is installed behind the opening screen, when the app returns to the front, or when the planner chooses to open it now in the list of rundowns. Typing, an open panel, an unsaved draft, a file transfer and a Live service postpone it. The Web app loads the new version the next time it opens.

### Restore the previous version

Run `pnpm release rollback <SHA>` with the SHA that is live, and `MYPLAN_RELEASE_ROOT` and `MP_PLAN_EXPO_DIR` as in `ship.sh`. The Web app and both phones return to the previous version. For the gateway, point the link `/srv/gkbj-group/mypresenter-web/current` to the previous release folder and restart `mypresenter-web`. Keep release folders and signing keys outside git and the web root.
