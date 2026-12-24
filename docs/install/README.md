# Installing and updating myPresenter

Install once for each user. Get subsequent versions in **Settings → Updates**.
Wait until the service ends before you install or restart. A restart stops all outputs.

## Install on a computer

Use the [myPresenter download page](https://mypresenter.gkbj.org/download/).
The page lists the version, file size and SHA-256 digest for each installer.
Use **Verify files** to check a download. If the system blocks the file or
the publisher differs from the one you expect, stop and contact the release team.
Keep system protection on.

The Windows installer does not have a trusted Authenticode signature.
Windows can show **Unknown publisher** or block installation.
The app checks the signature of each update on Windows and Mac.

| Platform | First installation | Where to open the app |
| --- | --- | --- |
| Windows x64 | Run the downloaded `.exe` as the Windows user who will operate the booth. | Desktop or Start menu. Setup opens myPresenter after installation. |
| macOS 13 or later | Open the Universal `.pkg`. Install it for the current account. macOS selects the Apple silicon or Intel code. | Open `~/Applications/myPresenter.app` in Finder. |

Select the language. Start an empty library or [restore a backup](#restore-or-move-to-another-pc).
Check **Readiness** before you use Live. Connect the displays and audio devices
you will use. Confirm the destinations in **Screens** and **Settings → Audio**.

A private test installer has its own update source. A test build cannot
move to the public channel just by selecting **Stable** if it uses a test key.
Test only on a separate account without an installed copy.


## What Windows Setup brings

Everything the program loads comes with the installer; nothing else has to be installed first (owner, 2026-12-11).

| Part | Files |
| --- | --- |
| Engine, supervisor | `mypresenter.exe`, `mypresenter-start.exe` |
| Operator window | `mypresenter_ui.exe`, `flutter_windows.dll`, its plugin DLLs, `data\` |
| Video and sound decoding | Six FFmpeg 8.1.4 LGPL DLLs (`avcodec-62.dll` and the rest), built by `tools/package/ffmpeg-windows.sh` |
| NDI | `Processing.NDI.Lib.x64.dll` from the NDI 6 runtime, with NDI's notices and licence terms in `licenses\` |
| PDF import | `pdfium.dll` |
| Visual C++ runtime | `msvcp140.dll`, `vcruntime140.dll`, `vcruntime140_1.dll` beside the programs, which Microsoft allows; no administrator needed |
| Bibles, spelling rules | `bibles\`, `spelling\` |
| Lyric backgrounds | `backgrounds\`: the objects in `assets/backgrounds/objects` that the backgrounds draw with (on the Mac in `Resources/data/backgrounds`). The pictures for the church year (`assets/backgrounds/art`) are inside the program itself |

The build (`New-PresenterAppFolder`, `Assert-PresenterAppImports` in `tools/package/windows.ps1`) lists the imports of every exe and DLL with `dumpbin` and stops if one is neither in the folder nor part of Windows (the Visual C++ runtime, GPU drivers, NDI, pdfium and FFmpeg never count as Windows, even on a PC that has them).

Check the GPU driver in **Readiness**. You can import a PDF or PPTX
without PowerPoint. The PPTX renderer uses embedded and installed fonts.
For a missing font in the catalog, myPresenter can download and verify a
copy for use in the app. It keeps the copy for later imports. Check the
slides in **Readiness** before the service.

## What runs

### macOS

The app contains the same Flutter interface and Rust core as Windows.
The Universal app includes the core, FFmpeg, PDFium, the NDI runtime for
distribution, Bibles, spelling data, licence files and the update helper.
The Mac data folder is `~/Library/Application Support/myPresenter/`.

**Command-W** hides the operator window. The core keeps the outputs active.
Select the Dock icon to return. **Command-Q** quits the app.
If a service is active, confirm the effect on the outputs first.

### Windows


The Start menu shortcut starts `mypresenter-start.exe`, the supervisor. It starts two programs from the same folder:

- `mypresenter.exe`, the engine: outputs, sound, the library and the API on `127.0.0.1:4710`. Its messages go to `%LOCALAPPDATA%\myPresenter\logs\core.log`.
- `mypresenter_ui.exe`, the operator window.

If either one crashes, the supervisor starts it again: after 1 second the first time, waiting longer each time it keeps crashing, up to 30 seconds. While the window restarts, the outputs stay on air.

**Closing the window stops the engine and its outputs.** When something is on air, the window first asks "Close myPresenter?" and names the outputs that stop. Closing a window started by hand (`mypresenter_ui.exe` alone, as developers do) never asks and leaves the engine running.

Only one copy runs at a time. Starting myPresenter a second time does nothing.

### Back up the booth

**myPresenter Sync** uses a separate process. It can continue after you quit the
operator app. It has no presentation window or renderer. Use its menu in the macOS
menu bar or the Windows notification area to pause, resume or quit sync.

On Windows, the launcher registers `mypresenter-start.exe --sync` at sign-in.
On macOS, the distribution app registers a per-user background agent.
If macOS requests approval, review myPresenter in **System Settings → General → Login Items**.
**Settings → General → Open myPresenter at sign-in** controls the operator app separately.


Open **Settings → Import and backups → Backup settings and recovery code**.
Keep the booth ID and code where the team can find them if this PC fails.
**Readiness** shows progress and the last confirmed save. Text, lyrics,
liturgy, plans and settings have a separate save. Only the active service
includes media. Automatic selection uses the next dated service outside the
archive. Select another service here if necessary. Keep a separate backup
of the full media library. During Live, streaming or recording, the PC
pauses cloud media uploads. It also pauses them if a configured OBS or
vMix connection fails. Text uploads continue at reduced speed.

### Restore or move to another PC

1. For a planned move, stop editing on the old PC.
2. Open **Settings → Import and backups → Move to a new PC** on that PC.
3. Select a transfer method from the table. Start the transfer.
4. On the new installation, select **Restore or move from another PC**.
5. Select the same method. For emergency recovery, start at step 4 and use **Routine cloud backup**.
6. Supply the information in the table. Select **Restore on this PC**.
7. After verification, select **Restart myPresenter**.
8. Check the displays, NDI destinations and audio before you save the settings.

| Method | What to use on the new PC |
| --- | --- |
| Routine cloud backup | Recovery code for the last complete service. Use **Restore text and settings only** if the latest text save is newer or the media is unavailable. |
| Direct transfer over LAN | The address and pairing code on the old PC. Start within 15 minutes. Keep both PCs on the same private network. |
| Cloud for 6 hours | Recovery code. Finish before the expiry time. The six hours start when the server confirms the upload. |
| Local folder or external drive | The folder that contains `myPresenter-transfer`. Protect the drive. The copy contains the library and can transfer the booth registration. |

All three planned methods include the media library. The new PC gets its
own machine ID and local credentials. Check remote access and enter any
device passwords again. Cloud ownership moves after verification or when
the offline copy connects to the gateway. The code changes on transfer.
Local files stay on the old PC. Keep them until you check the new PC.

## Settings that belong to the computer

The core stores `settings.json` in `%LOCALAPPDATA%\myPresenter` on Windows or
`~/Library/Application Support/myPresenter` on macOS. Use **Settings** on that
computer to change the values. See [operator settings](../ui/setup-and-settings.md).

| Setting | Default | What it does |
| --- | --- | --- |
| `update.source` | empty | Use the feed in the installed copy. An offline folder or an HTTPS URL can override it. |
| `update.channel` | empty | Use the installed channel. Only change channels when the source and signing key support the new one. |
| `startAtSignIn` | off | Open the Windows app when this user signs in. macOS uses the system login item. |

`GetSetup` also reports `update` (this copy's version, a downloaded version waiting, the last check, its error, and whether a check runs now) and `ndiFirewall` (whether the firewall rule below exists). Settings, Updates shows the version and the last check, offers **Check for updates** and the start-at-sign-in switch.

### Firewall rule for NDI

NDI receivers on other computers (vMix on the streaming PC, NDI monitors) need Windows Firewall to let them in. The first-run step will offer **Allow NDI on this network**, which sends the API's `AllowNdi`: Windows asks for an administrator once, then the rule `myPresenter NDI` lets the engine receive connections on private and domain networks (decision 12). The same step removes any block rule Windows made when someone answered its own firewall question with Cancel, because a block rule wins over an allow rule. The rule follows the program's path, which stays the same across updates.

## Updates

A public build checks `https://mypresenter.gkbj.org/download/` automatically.
Version 0.4.6 waits 20 seconds before the first check. It checks again every
10 minutes. To check now, select **Settings → Updates → Check for updates**.

**Version 0.4.7.** The first check starts when you open the app.
The toolbar and **Updates** show download progress. At 100% the booth
verifies the package. Wait for **Restart to update**.
If the check fails, myPresenter tries again once after 5 seconds. Select
the warning in the toolbar to open **Updates** if both attempts fail.
The regular 10-minute checks continue.

If the first check finds an update, myPresenter downloads and verifies it.
When the booth is idle, it offers to restart once. Select **Restart now**
to install the update. Select **Keep running** or press Esc to wait.
The offer closes if Live starts. Downloads during Live and later checks
use the toolbar badge only.

To install a verified download later, select **Restart to update** in the toolbar or Settings.
If an output or a Live session is active, myPresenter asks for confirmation.
**Clear all** keeps the session live. A restart ends the session. All outputs stop
during a restart. Select **Keep running** to cancel. Select **Restart now**
to continue. If the live cue or the update version changes before confirmation,
myPresenter cancels the restart. Check Live before you try again.

myPresenter saves the library and makes a backup before it installs the
update. When the application opens again, select the next cue. An automatic
check never restarts the application.

Each update is a full `.nupkg`. The app copies the files that did not change
from the package of the earlier version, and [downloads the other
parts](#updates-download-only-what-changed). The app checks the Ed25519 signature over
the file name and SHA-256 digest. It checks the local file again before the
update helper starts. Windows and macOS have separate keys and channel indexes.

For an offline booth, put the full package, its `.nupkg.sig` and its
`releases.<channel>.json` in one folder. Use `stable` for Windows and
`osx-universal-stable` for a Universal Mac. Set `update.source` to that folder.
Keep the previous backup. Never replace a newer library with an older one
without first checking that the backup can be restored.


## Uninstall

On Windows, select **Settings → Apps → Installed apps → myPresenter → Uninstall**.
This removes `%LOCALAPPDATA%\myPresenter.App`, the shortcuts and the sign-in entry.

On macOS, quit myPresenter and myPresenter Sync. Review the background item in
**System Settings → General → Login Items**. Move the app from `~/Applications`
to the Trash. Keep `~/Library/Application Support/myPresenter/` and your backups.

**The library stays:** `%LOCALAPPDATA%\myPresenter` (library.db, settings.json, logs) and the backup folder are not part of the install. That is why the package id is `myPresenter.App` and not `myPresenter`: Velopack deletes the folder named after the package id. The firewall rule stays too (removing it needs an administrator); it does nothing without the program.

## For developers

### Booth backup service

Use the existing access gateway and its persistent database. Set
`MP_ACCESS_GATEWAY` to the HTTPS gateway origin in the booth user's
environment. Set `MP_ACCESS_ENROLLMENT` on the PC to the gateway's
`MP_ENROLLMENT_KEY` for initial registration. A new PC that restores by code uses
`https://presenter.gkbj.org` unless you set a different gateway.
Keep the gateway signing key stable. With myPlan enabled, the signed-in
superadmin can open `/?akses=superadmin` on myPlan and use **Booth recovery
code**. The operator needs no account.

The gateway uses `MP_BACKUP_DIR` or a sibling folder named
`<database>.backups`. Give it persistent disk space and write access.
Allow the gateway to receive 4 MiB blocks and manifests up to 64 MiB
on `/agent/backup/`. It keeps one complete service and one current text
save per booth. One temporary full copy can coexist with these. The
server rejects expired reads immediately. It removes unreferenced
blocks after a transfer, replacement or expiry. Cleanup runs every
30 seconds and discards unfinished uploads after 24 hours of inactivity.

### Pieces

| Piece | Where |
| --- | --- |
| Windows launcher and uninstall callbacks | `core/src/bin/mypresenter-start.rs` |
| Mac app, menu, background login item, preview and window lifecycle | `ui/macos/Runner/`, `core/src/backup/macos.rs` |
| Update checks, Ed25519 verification and installation | `core/src/update.rs`, `core/src/update/signed.rs` |
| Windows login, firewall and single instance | `core/src/system.rs` |
| Settings, device changes and restart confirmation | `core/src/settings.rs`, `core/src/bin/mypresenter.rs`, `api/proto/mypresenter/api/v1/api.proto` |
| Update badge, restart and close confirmation | `ui/lib/show/chrome.dart`, `ui/lib/app.dart`, `ui/lib/design/dialog.dart` |
| Build and installation checks | `tools/package/vm-build.sh`, `tools/package/vm-package.ps1`, `tools/package/windows.ps1`, `tools/package/install-stable.ps1`, `tools/package/macos/` |
| Public release and rollback | `tools/package/publish.sh`, `tools/package/staged.py`, `tools/package/publish_stable.py` |

The engine quits cleanly when its standard input closes (`--supervised`); that is how the supervisor stops it. `MYPRESENTER_NO_WINDOW=1` makes the supervisor run the engine alone (a computer driven over the network, or the install test on a PC someone is using); the variable survives an update's restart, which an argument would not.

NDI loads `Processing.NDI.Lib.x64.dll` from the program's folder first, then from the NDI 6 runtime (decision 8). The package copies it from the build PC's NDI 6 runtime, with NDI's notice in `licenses\`.

### Making a release

myPresenter has stable releases only: no beta channel (owner, 18 Dec 2026).
Use the same `main` commit, stable version, Flutter source, and API for Windows, Web, and Mac.

Every release carries the newest yt-dlp, because YouTube changes often (owner, 18 Dec 2026).
1. Run `tools/package/yt-dlp.sh check`.
2. If it names a newer version, run `tools/package/yt-dlp.sh update`, run `tools/check.sh`, and commit `tools/package/yt-dlp.txt`.
`vm-build.sh --stage` and the stable Mac build stop when the commit has an older yt-dlp.
The public URL is `https://mypresenter.gkbj.org/download/`. The Mac feed uses
`osx-universal-stable`. The Windows feed uses `stable`. The public builds do
not contain the internal feed path or offer the church test library.

Use the two stable Ed25519 keys on the signing host (this server). Back them
up in a separate encrypted store.
Never put a seed in Git, on a build machine or in a build log.
Check the public fingerprints in `tools/package/update-key-fingerprints.json`.
Loss of a private key prevents updates to copies that trust its public key.

Windows can display **Unknown publisher** or block a download without a trusted
Authenticode certificate. If `WINDOWS_SIGN_THUMBPRINT` is set, the job requires
that valid certificate and a timestamp for each application executable and Setup.
All updates require Ed25519 verification. A Developer ID Application certificate,
a Developer ID Installer certificate and Apple notarization are required on Mac.
The Mac job warns 90 days before a certificate expires. Renew both in advance.

Windows builds, signatures and installer tests need no GitHub and no booth PC.
The Windows VM on the Proxmox host builds and tests (`tools/package/vm-build.sh`,
which runs `tools/package/vm-package.ps1` there as the user `mpbuild`). This
server signs. Each VM run gets a number from 1000 up. Its log and `result.json`
stay in `/var/lib/mypresenter-build/runs/<run>/`, readable by root only, and are
the evidence `staged.py` and `publish.sh` check.

#### Stable, with a personal release Mac

1. Use a clean checkout of the current `main` commit. Run `tools/check.sh`
   first. Set `VERSION` to a stable version higher than the one on the public
   download page, then run `tools/package/vm-build.sh --stage "$VERSION"`.
   The VM builds Windows and Web side by side. It packs the release without a
   signature, plus a lower-version bootstrap, and installs neither. The run
   keeps `windows.tar` for the signing host. The archive holds Setup, the Web
   app and the bootstrap's hash. `staged.py` trusts nothing in it before its
   hash matches the run's log and record. It cuts the update package out of
   Setup and checks that hash too.
2. On an Apple silicon Mac, use `tools/package/macos/build.sh "$out"`.
   Supply `GITHUB_SHA` (the commit), `GITHUB_RUN_NUMBER` (the stage run),
   `VERSION`, `CHANNEL=stable`, `MAC_BUILD_DIR`, `MAC_NOTARY_PROFILE`,
   `NDI_DYLIB`, `NDI_NOTICES`, `MAC_DISTRIBUTION=1`, `MAC_EXTERNAL_SEAL=1` and
   `MYPRESENTER_UPDATE_FEED=https://mypresenter.gkbj.org/download/`.
   Use the signed Universal NDI runtime and its matching notices.
   Apple checks both the app and the installer. Transfer the output to
   a private directory on the signing host through an authenticated channel.
3. Build `mypresenter-seal` from that commit. On the signing host, run
   `python3 -IB tools/package/staged.py seal RUN MAC_FOLDER SEAL_BINARY NEW_FOLDER`.
   The host verifies the archive, installed keys, build identity, and file hashes.
   It signs the two full update packages. Return only the files in
   `NEW_FOLDER/macos/` to the Mac output folder.
4. Run `tools/package/macos/check.sh "$out"` on the Mac with the same settings.
   Copy `verified.sha256` back to `NEW_FOLDER/macos/` only after success.
   The test expands the installer, checks Gatekeeper and the staple, compares
   the app with the update, and runs Flutter tests with its bundled engine.
5. Run `python3 -IB tools/package/staged.py install NEW_FOLDER --upgrade-stable PUBLIC_VERSION`.
   On the VM it installs the public version and lets that version create an
   operator profile. It then runs `install-stable.ps1`, which checks both
   recovery files against the public release and backs up the profile. The
   update starts from the installed app, and its Ed25519 signature is checked
   in a separate profile. A clean install and both shortcuts are checked too.
   The installation and its profile are removed at the end. The command prints
   the run number.
6. On the site host, run `tools/package/publish.sh --staged NEW_FOLDER INSTALL_RUN`.
   The second run must report the exact release digest. The shared verifier
   checks the signatures and Web files again. It switches the public site
   and `presenter.gkbj.org` together. Check both downloads and update
   indexes over HTTPS.

The release helper folder on this server automates steps 2 to 6. It starts
from the previous release's folder (`/scratch/work/mpr<version>.*`).
`prepare-release.sh` takes the stage run and prints the one command for the
Mac. The installed booth updates itself from the public feed.

Keep the rollback directory printed by the publisher. If a switch fails,
the publisher restores the previous folders. For a later rollback, restore
the matching site, Web app and Web checksums together. Never replace an
existing version with different bytes. Correct a released package with
a higher version. An installed client cannot automatically downgrade.

### The church library copy for testers

Only an internal build with the church feed can offer a copy of the test
library. The core reports this in `SetupInfo.test_library_available`.
The operator must select the option. The public edition offers an empty
library, an import when available, and recovery from the operator's own backup.

### Updates download only what changed

The feed has full packages only. The app builds the new package on the computer
(`core/src/update/reuse.rs`):

1. It reads the list of files at the end of the new package.
2. It compares that list with the package of the earlier version, which Velopack
   keeps in its `packages` folder.
3. It copies the files that did not change, and fetches the other parts with
   HTTP Range requests.
4. It checks the SHA-256 and the Ed25519 signature of the whole package, as
   after a full download.

The app downloads the full package when it finds a problem: no earlier package,
a server that does not send parts, or a different SHA-256. It always copies the
full package from an offline folder.

- Windows: Setup puts its package in `packages`, so the first update can use it.
- Mac: the installer leaves no package there. The first update is a full
  download.
- The program that is installed does the download. The update to the first
  version with this code is thus a full download.

Measured with real packages on 22 December 2026:

| Update | Full package | Downloaded |
| --- | --- | --- |
| Windows test builds 0.4.21 to 0.4.22: the core changed, the operator window did not | 168.5 MB | 29.8 MB |
| Windows 0.4.20 to test build 0.4.21: the lyric backgrounds and FFmpeg changed | 168.5 MB | 95.7 MB |
| Windows 0.4.19 to 0.4.20, from the public feed | 230.7 MB | 91.6 MB |
| Mac 0.4.19 to 0.4.20 | 287.6 MB | 267.7 MB |

A change to the operator window adds about 6 MB on Windows. The Mac saves little,
because each release signs all programs and libraries again, with a new time.

Velopack's own deltas are smaller (13.6 MB from 0.4.19 to 0.4.20, with vpk
1.2.161), but the app does not use them, for two reasons:

- The Ed25519 signature covers the SHA-256 of the full package. Velopack builds
  the package again from the old one and the delta. The files inside are the
  same, but the ZIP file is not: vpk and the updater program each made a package
  with another SHA-256. The signature check then always fails.
- Velopack 1.2.161 replaces `Update.exe` with the one in the new package before
  the app can check that package.

`core/src/update/signed.rs` therefore removes the deltas from each update, and
the packages are made with `--delta None`.

### FFmpeg: the LGPL build

`tools/package/ffmpeg-windows.sh` builds the FFmpeg of the Windows installer on
this server, from the same commit as before (n8.1.4-18-g22b33bc196). It has all
decoders, demuxers, parsers and protocols that are part of FFmpeg. It adds
dav1d, soxr, zlib, bzip2 and NVIDIA's decoder. Of the devices it has DirectShow
only, for a camera behind the lyrics. It has no encoders or filters, because the
app calls none. The six DLLs are 21.8 MB. The BtbN build
in 0.4.20 and before was 168 MB.

`vm-build.sh` runs the script when the archive is not in
`/var/lib/mypresenter-build`, and sends the archive to the Windows VM.
`windows.ps1` stops when the archive does not match
`tools/package/ffmpeg-windows.sha256`. After a change to the script, run it with
`--pin` and commit both files.

Formats that only BtbN's build could open: AVS3 video, JPEG XL, SVG and ARIB
captions, and the containers DASH, IMF, game music and tracker modules. The app
offers none of these file types.

The history of the change from GPL to LGPL:

Decision 7 switched the installer from BtbN's GPL build of FFmpeg 8.1 to the LGPL build only after a full render-check run with it passed on the PC. It did on 2026-12-11 (run 48718235479, `-f ffmpeg=lgpl`, build n8.1.4-18-g22b33bc196-20261210), compared with the last GPL run on main (48672737099):

| Check | LGPL | GPL |
| --- | --- | --- |
| H.264 software decode, 300 frames | 0 late, CPU 33.5 % of one core | 0 late, 28.7 % |
| ProRes 4444 with alpha, 300 frames | 0 late, 75.6 % | 0 late, 81.9 % |
| H.264 hardware (Vulkan Video) in the core, slide videos and their AAC sound | plays; 12.0 s of sound, 0 late samples | the same |
| NDI alpha round trip | mean diff 0.06, max 6 | the same |
| Text A/B, library sweep (images not shown) | pass, 19 | pass, 19 |
| Core process, frames skipped in 20 s / 16 s | 3 / 1 | 2 / 0 |

The core's few extra skipped frames and its higher start lateness show up in the same run's no-video render too (work p99 8.3 ms against 3.8 ms), where FFmpeg does nothing: other jobs were running on the PC at the time. So the package changed to the LGPL build.

### The install test

Stable releases run `install-stable.ps1` on the Windows VM instead (Making a release, step 5), which also updates an installed copy with the signed package:

1. `Setup.exe --silent` (installs, starts nothing); checks the installed version and the Start menu shortcut.
2. Starts `current\mypresenter-start.exe`, where the shortcuts point, with a data folder of its own (its own `LOCALAPPDATA` for these processes): one 640x360 NDI screen named `myPresenter Install check`, the API on port 4796, no output window, no sound, backups in the job's folder, updates from a folder, and no `NDI_RUNTIME_DIR_V6`, so NDI can only come from the app folder. The operator window opens on the main monitor only when nobody used the PC in the last 15 minutes; otherwise the engine runs alone.
3. Turns start at sign-in on over the API and checks the Run entry.
4. Waits for the core to download version N+1 (the same build with one more file, packed next to N) and sends `ApplyUpdate`; waits for the core to answer as N+1.
5. Closes the window (or the supervisor), checks every process quits.
6. Uninstalls with `Update.exe uninstall --silent`; checks the program, shortcut and Run entry are gone and that `%LOCALAPPDATA%\myPresenter` on the PC has the same files with the same contents as before.

### Results on the presentation PC, 2026-12-11

Run 48735930040 on the light runner (version 0.1.0-beta.1, beta channel, FFmpeg LGPL; the PC had been idle for 49 minutes, so the operator window opened):

| Step | Result |
| --- | --- |
| Build: core and supervisor, Flutter UI | 5 min at Idle priority |
| App folder | 287 MB, 51 files: core 23.5 MB, supervisor 3.7 MB, UI 26.0 MB, FFmpeg 159.9 MB, NDI 27.4 MB, pdfium 7.7 MB, Bibles 36.3 MB, spelling 1.4 MB |
| Packages | Setup.exe 126.7 MB, full package 119.2 MB; the N+1 delta 17.8 KB (one file added, so it says nothing about real rebuilds) |
| Install, Setup.exe --silent | 2.1 s, no prompt; Start menu shortcut to `current\mypresenter-start.exe` |
| Start | the core answered 1.2 s after the supervisor started; engine, window and supervisor running; the engine opened no window |
| NDI, Bibles, spelling | NDI loaded from the app folder (NDI_RUNTIME_DIR_V6 removed); 10 Bibles; spelling rules loaded |
| Start at sign-in | the Run entry points at `current\mypresenter-start.exe` |
| Update N to N+1 from a folder | downloaded 27 s after start; after ApplyUpdate the core answered as N+1 2.8 s later, with a library backup taken just before; the window came back |
| Quit | closing the window ended all three processes in 0.5 s |
| Uninstall | 4.0 s; program, shortcut and Run entry gone; `%LOCALAPPDATA%\myPresenter` on the PC unchanged (9 files, same hashes) |

The first run (48733998995) found a bug: at start, with nothing on air, telemetry reported slide 0 of the empty start-up presentation, so the core held the download back as if something were on air (and the window would have asked before closing). The core and the window now use the same check as Settings (`Show::anything_on_air`, `serviceOn`). These runs still had the weekday and on-air rules for updates, which the owner has since removed.

Not tested on the PC: an update from the server's feed (it is being set up), the firewall step (it needs someone to answer the administrator prompt), the close question with something on air (covered by a widget test), a crash restart (tested on the server), and Setup.exe started from a browser download (SmartScreen).

### Results through the update feed, 2026-12-11

Runs 48749920590 (version N, 0.2.0-beta.1) and 48752318818 (N+1, 0.2.0-beta.2, `feed_test`) on the light runner, beta channel. Between N and N+1 the core changed (it names its version first in `core.log`); the UI did not. Someone had used the PC in the last 15 minutes, so the copies ran without the operator window.

| Step | Result |
| --- | --- |
| Push from the PC to the feed (Setup.exe, full and delta packages, Portable.zip, index) | 357.7 MB in 35 s (N), 359.8 MB in 35 s (N+1) |
| Setup.exe downloaded from the feed | 124.0 MB in 14.6 s |
| Install from it, silent | 2.2 s; the core answered as N 1.2 s after start; its first check read the feed without an error |
| Check for updates in N after N+1 was published | N+1 found and downloaded 9.7 s after the click |
| Restart to update | the core answered as N+1 2.8 s after the click, with a library backup just before; `core.log` then starts with "myPresenter 0.2.0-beta.2" |
| Real delta for the code change | 2.28 MB, against a full package of 122.5 MB |
| Uninstall | 4.1 s; the PC's library folder unchanged |

Both test versions were then removed from the server's feed folder and from `D:\mypresenter\releases\beta`, so the beta channel starts empty.

The first feed-test run (48750193470) stopped at publishing: run 1 had given the key file read access only, so the job could not delete it afterwards and the next job could not write it. The key file now gets full control for the runner's user alone, and the removal step fails loudly if the file stays.

