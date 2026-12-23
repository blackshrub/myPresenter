# Installing and updating myPresenter on Windows

Researched 2026-12-11 for the owner's "universal" requirement: myPresenter must install on any of the church's Windows 10/11 x64 computers, not only the presentation PC. Sources are listed at the end with what each one gave; "measured" means run on this server, "read in source" means read in the tool's own code.

## Recommendation

**Velopack** (`vpk` 1.2.161, MIT, free): one per-user `Setup.exe` that needs no admin rights, installs the core, the Flutter UI and every DLL from one folder, and updates from a GitHub release (private repos work with a token) or from a plain folder such as a USB stick or a network share. Updates download as delta packages: 2.4 MB instead of 117 MB in the experiment below. The Rust crate gives the core full control over when an update is applied, which is what keeps updates out of services. (22 December 2026: the app does not use these deltas. It [fetches the changed files of the full package](README.md#updates-download-only-what-changed).)

Honest downsides:

- Velopack's updater kills every process running from the install folder when it applies an update or when `Setup.exe` overwrites an install (read in source). It also applies a downloaded update at the next start unless the app turns that off. The core must turn auto-apply off and offer "Restart to update" only when nothing is on air. A volunteer who runs a new `Setup.exe` during a service still stops the show; the installer asks to overwrite first, and the install guide has to say "never during a service".
- Per-user only, unless we build the optional MSI on Windows. Each Windows account installs its own copy, and a per-user install cannot add firewall rules or install the NDI runtime by itself.
- The main exe must answer Velopack's `--veloapp-*` calls within 15-30 seconds, so the core needs the `velopack` crate before the first installer (listed under prerequisites).
- Uninstall deletes the whole `%LOCALAPPDATA%\<packId>` folder. Our data lives in `%LOCALAPPDATA%\myPresenter`, so the package id must be something else (`myPresenter.App`), or uninstall would delete the library.
- No built-in rollback button. Going back means running the previous `Setup.exe` (it offers to overwrite) or publishing with downgrades allowed.

Unsigned for now, installed from a USB stick or the church network; buy a code signing certificate only when a computer has Smart App Control on, or if copies go beyond the church (see Signing). Switch FFmpeg to the LGPL build after one render-check run with it (see Licences).

## What gets installed

| Part | Size | From | Licence |
| --- | --- | --- | --- |
| `mypresenter.exe` (core: wgpu, gpu-video, rusqlite with bundled SQLite, WASAPI, the API) | not measured yet (Windows build) | `cargo build --release` | the owner's, plus MIT/Apache crates |
| Operator UI: `mypresenter_ui.exe`, `flutter_windows.dll`, `data\` (`app.so`, `icudtl.dat`, `flutter_assets`) | not measured (no Windows build here yet) | `flutter build windows` | BSD-3 engine, package licences in `NOTICES.Z` |
| FFmpeg 8.1 DLLs (avcodec, avformat, avfilter, avdevice, avutil, swresample, swscale) | 202 MB GPL build, 168 MB LGPL build (measured, unpacked) | BtbN `win64-gpl-shared-8.1` today | GPLv3 today; LGPLv3 for the LGPL build |
| `msvcp140.dll`, `vcruntime140.dll`, `vcruntime140_1.dll` | under 1 MB | VS Build Tools redist folder | Visual Studio distributable code |
| `Processing.NDI.Lib.x64.dll` (optional, see decision 8) | not measured (the Linux library of the same SDK is 27.6 MB) | NDI 6 SDK `Bin\x64` | NDI SDK licence |
| `licenses\` folder | small | FFmpeg `LICENSE.txt` and configure line, NDI notice, Noto Sans OFL | |

The FFmpeg DLLs import only Windows system DLLs and the Universal CRT (`api-ms-win-crt-*`), which is part of Windows 10 and 11 (checked with `objdump -p`). The Rust core and the Flutter runner link the Visual C++ runtime dynamically by default, so the three VC DLLs go next to the exes.

## Options compared

| | Velopack | Inno Setup 7 | WiX v7 (MSI) | MSIX + App Installer | NSIS 3 | cargo-packager | cargo-dist (dist) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Latest release | 1.2.161, 2026-09-29 (1.3 preview 2026-10-17) | 7.1.1, 2026-10-28 | 7.0.1, 2026-10-26 | App Installer is part of Windows; `msix` pub package 3.18.0, 2026-06-27 | 3.13, 2026-09-27 | 0.11.8, 2025-11-27 | 0.34.0, 2026-11-02 |
| Cost here | free, MIT | free; commercial users are asked to buy a licence | open source, but organisations with more than US$10,000 annual revenue must pay the Open Source Maintenance Fee; v7 enforces a EULA | free; signing is mandatory | free, zlib/libpng | free | free |
| Rust exe + Flutter folder + DLLs | packs any folder | any files | any files, hand-written component tables | any files; package folder is read-only | any files | resources list | built for CLI binaries; MSI holds "only the app's binaries" by default |
| Built-in updater | yes: Rust crate, GitHub (token), HTTP, local folder | no | no (MSI major upgrade only) | yes, from an `.appinstaller` file on HTTP or a share | no | yes (`cargo-packager-updater` 0.2.3, 2025-07-21) | `axoupdater`, for CLI tools |
| Delta updates | yes, Zstandard per file (measured) | no | MSP patches, complex | block map: only changed 64 KB blocks download | no | no | no |
| Control over when an update applies | full: app calls apply, auto-apply can be turned off | our own code | our own code | `OnLaunch` / background task; the OS decides the moment | our own code | app calls it | n/a |
| Per-user, no admin | default | `PrivilegesRequired=lowest` | possible, unusual | yes | `RequestExecutionLevel user` | NSIS can | MSI defaults to Program Files |
| Uninstall keeps `%LOCALAPPDATA%\myPresenter` | yes, if packId differs | yes (only its own files) | yes | **no**: new AppData files of a packaged app are redirected and removed at uninstall | yes | yes | yes |
| Builds on | Windows; also Linux and macOS without `--msi` and `--signParams` (measured) | Windows | Windows | Windows | Windows and Linux | Windows | Windows (WiX v3) |
| Verdict | **chosen** | runner-up | rejected | rejected | rejected | rejected | rejected |

### Rejected, one line each

- **Inno Setup 7**: a good per-user installer, but no updater and no deltas; we would write the feed check, the download and the silent re-run of a 120 MB setup ourselves. Second choice if Velopack fails on the PC.
- **WiX v7 / MSI**: needs a separate updater and a hand-maintained component list for a few hundred files; the maintenance fee threshold (US$10,000 revenue) may cover the church, and nothing in the docs exempts non-profits.
- **MSIX**: every computer must trust the signing certificate (self-signed goes into Trusted People, which needs admin), new files under AppData are redirected to a per-package folder and deleted at uninstall (library loss risk), and the one-click `ms-appinstaller:` link has been off by default since December 2023.
- **NSIS 3.13**: like Inno Setup without the per-user conveniences; no updater.
- **cargo-packager**: last release over a year ago (2025-11-27); NSIS or WiX underneath and an updater without deltas.
- **cargo-dist**: made for command-line tools; its MSI uses WiX v3 ("WiX v4 isn't yet supported") and installs only binaries by default.
- **Squirrel.Windows**: Velopack is its successor (Velopack still migrates old Squirrel `app-*` folders); not evaluated further.

## Updates

**Where updates come from.** The core's update check uses Velopack's `AutoSource`, which picks the source from one setting: a GitHub URL, any HTTP URL, or a local or network folder (read in source). GitHub releases of a private repo work: `GithubSource` sends `Authorization: Bearer <token>` and downloads assets through the API (read in source); downloading a release asset needs only "Contents: read" on a fine-grained token, which can be limited to one repository and may have no expiry. Contents: read on the source repo also reads all source code, so the recommendation (decision 3) is a separate private repo that holds only release files, with one read-only token per computer in `settings.json`, never in the program or a tracked file. Without internet, the same setting points at a folder (`D:\mypresenter\releases` or `\\server\share`), filled with `vpk upload local` or by copying the release files.

**Delta updates (measured).** Velopack builds a delta when the previous release is in the output folder (`vpk download github` fetches it in CI). With a 201 MB stand-in payload (the real FFmpeg LGPL DLLs, two real exes, 42 MB of random bytes for the Flutter files):

| Release | Change | Full package | Delta |
| --- | --- | --- | --- |
| 1.0.0 | first | 116.8 MB (Setup.exe 124 MB) | none |
| 1.0.1 | 20% of `app.so` and 20 KB of the core exe rewritten | 116.8 MB | 2.4 MB |
| 1.0.2 | `avcodec-62.dll` replaced by the GPL build's (a full rebuild of the largest file) | 123.0 MB | 10.7 MB |

Real Rust and Flutter rebuilds change more bytes than the synthetic edit, so expect deltas between these two rows. A computer that is several versions behind downloads several deltas, or the full package when that is smaller (by default after 10 deltas).

**Never during a service.** These rules go into the core:

1. `VelopackApp::build().set_auto_apply_on_startup(false).run()`: no update applies on its own at start.
2. Check and download only when nothing is on air, and never on Saturday or Sunday (local time). A 117 MB first download on the church network during a service would compete with the YouTube stream upload.
3. Apply only when the operator chooses "Restart to update" with nothing on air. The core saves the library and joins its store thread, then calls `apply_updates_and_exit` (or `_and_restart`). Velopack then kills whatever still runs from the install folder, swaps `current`, and starts the app again.
4. The core takes a library backup right before applying, so a later rollback can restore data written in the old format.

**Rollback.** Velopack keeps the last full package in `packages\` but has no "go back" command. Options: run the previous version's `Setup.exe` (it asks to overwrite, renames the old folder so it can roll back a failed install, then installs; read in source, not tried on Windows), or publish an older release and set `UpdateOptions.AllowVersionDowngrade`. Keep every released `Setup.exe` in the releases repo.

## Install scope, uninstall, side by side

- **Per-user `Setup.exe` (recommended)**: installs to `%LOCALAPPDATA%\myPresenter.App` without admin, with Start menu and desktop shortcuts and an entry in Installed apps. Silent install works (`Setup.exe --silent`), and `--installto` picks another folder.
- **Per-machine**: `vpk pack --msi --instLocation PerMachine` (Windows build only) installs to Program Files and needs elevation; Update.exe then re-launches itself as administrator for each update (read in source), so every update shows a UAC prompt.
- **Admin is still needed once per computer for**: the NDI 6 Runtime installer if we do not ship the NDI DLL (decision 8), the firewall rule for NDI (see First start), turning off Smart App Control if it blocks an unsigned build.
- **Uninstall** removes `%LOCALAPPDATA%\myPresenter.App` and the shortcuts. `%LOCALAPPDATA%\myPresenter` (settings.json, library.db) and `D:\mypresenter\backups` stay. This holds only while the package id differs from `myPresenter`.
- **Next to ProPresenter**: they are separate programs with separate data, ports (ours 127.0.0.1:4710) and NDI names, so both can be installed and run. During the parallel weeks, myPresenter should send NDI under its own names and leave the stage monitor to ProPresenter (outputs are per-computer settings already). At cutover the vMix inputs switch from ProPresenter's sources to ours (decision 13).
- **Two myPresenter versions**: two installs with different package ids would share `%LOCALAPPDATA%\myPresenter`, port 4710 and the NDI names, and a newer one could change the library format under the older one. One install with a `beta` channel (`vpk pack --channel beta`, switched with `UpdateOptions.ExplicitChannel`) avoids that.

## Signing and SmartScreen

What Windows does with our files:

- **SmartScreen** checks files that were downloaded (they carry the Mark of the Web). Unsigned and self-signed files get "Windows protected your PC", then "More info", then "Run anyway". Signed files from a public CA still get a warning until the file or the certificate has reputation, which "can take several weeks and hundreds of clean installs from a wide audience"; EV certificates no longer skip this. A `Setup.exe` copied from a USB stick or the church network, and Velopack's own update downloads (its source has no Mark of the Web handling), carry no Mark of the Web, so SmartScreen does not ask.
- **Smart App Control** (Windows 11) checks every executable and DLL as it loads, downloaded or not. It allows files with good cloud reputation, or files signed with a certificate from a certificate authority that Windows trusts; Microsoft's signing page says any certificate can sign, but Smart App Control counts only those, so a self-signed certificate does not help. There is no per-app exception: the user turns it off (Windows Security, App and browser control), and recent Windows updates allow turning it back on without reinstalling. Consumer PCs ship with it in evaluation mode, which can end in On or Off. The church PC runs our unsigned test builds, so it does not enforce there.

| Option | Cost | Available here? | First install | Updates |
| --- | --- | --- | --- | --- |
| Unsigned, with instructions (recommended now) | none | yes | from USB or network: no prompt; from a browser: "Run anyway" once; blocked if Smart App Control is on | no prompt (no Mark of the Web) |
| Self-signed, certificate trusted on each PC | none, admin once per PC | yes | SmartScreen treats it like unsigned; Smart App Control ignores it | no prompt |
| OV or IV certificate from a public CA | e.g. SSL.com OV US$129 per year plus a cloud signing subscription or a US$379 YubiKey; Certum Standard in the cloud from €209 | yes, needs a registered organisation (OV) or an individual (IV) | SmartScreen warns until reputation builds, with our name shown; Smart App Control allows it | no prompt; reputation carries over while the certificate stays the same |
| Azure Artifact Signing (formerly Trusted Signing) | US$9.99 per month Basic (5,000 signatures), US$99.99 Premium | **no**: Public Trust is for organisations in the US, Canada, EU, UK, Australia, New Zealand, Japan, South Korea, Singapore, Switzerland, Norway and Israel, and for individuals in the US and Canada only. Private Trust has no country limit but is not publicly trusted | | |

Certificates now last at most 460 days (CA/Browser Forum ballot CSC-31, from 2026-03-01), so a bought certificate means a yearly renewal and identity check. If one is bought, Velopack signs every file in the package (`--signParams` with signtool on the Windows runner), including the FFmpeg and Flutter DLLs, which their builders do not sign.

## Licences

**FFmpeg.** The BtbN build we use today is configured with `--enable-gpl --enable-version3`, so it is GPLv3, and myPresenter linked with it is a GPLv3 combined work whenever it is conveyed. The GPL FAQ: copies made and installed within one organisation are not distribution ("the organization is just making the copies for itself"), and the GPL "does not require you to release your modified version". Installing on the church's own computers therefore carries no GPL duty, as long as the owner develops it for the church (if the owner and the church count as separate parties, handing the church copies is conveying, and the church is then entitled to the complete source under GPLv3). Giving it to another church, a volunteer's own laptop or the public is conveying: the whole program's source must go along under GPLv3, and the NDI library (proprietary, not a GPL "System Library") cannot be part of a GPLv3 combined work that is conveyed. FFmpeg's own legal page puts it this way: if GPL parts are used, "the GPL applies to all of FFmpeg".

The BtbN **LGPL build** (`win64-lgpl-shared-8.1`, `--enable-version3`, LGPLv3) differs only in the GPL-only parts (configure lines compared): x264, x265 and Xvid (encoders), davs2/xavs2 (AVS2), libdvdread/libdvdnav (DVD), rubberband, vid.stab, frei0r and AviSynth. myPresenter only demuxes, decodes and scales (`ff::format`, `ff::decoder`, `ff::software::scaling` in the renderer and audio crates); H.264, HEVC, ProRes, MPEG-2 and MJPEG decoding are FFmpeg's own LGPL code. We would lose nothing we use, the DLLs shrink from 202 to 168 MB, and the program as a whole no longer becomes GPL. Conveying it later would then need what FFmpeg's checklist lists for LGPL: the licence text, the FFmpeg source and configure line, dynamic linking (DLLs, as now), and terms that allow reverse engineering for debugging changes to FFmpeg. The draft workflow writes the licence and configure line into `licenses\` already.

**NDI.** The NDI 6.4 SDK documentation (read from the Linux SDK, 2026-11-17) says: include the NDI DLLs in your own application folder, never in the system path; distributing `Bin\` files is allowed when your licence terms cover the SDK licence's requirements; the redistributable runtime installer may also be shipped and run silently, or the user gets a link to `http://ndi.link/NDIRedistV6`, located at run time through `NDI_RUNTIME_DIR_V6` (what our code does now). A copy of the DLL should travel with `Processing.NDI.Lib.Licenses.txt` (third-party notices). Required attribution: a link to https://ndi.video/ near every place where NDI is chosen in the app, on any website and in the documentation; the About box must say "NDI® is a registered trademark of Vizrt NDI AB"; NDI Tools may not be redistributed. Section 3d of the SDK licence asks that any distribution of the product carry terms forbidding reverse engineering and changes to the NDI parts; with an LGPL FFmpeg that fits, with a conveyed GPL FFmpeg it does not. Section 2b asks products to use the latest SDK, so a bundled DLL has to be updated with the SDK. NDI uses UDP 5353 (mDNS) and TCP/UDP 5960 and up.

**Visual C++ runtime.** Microsoft recommends the central `VC_redist` package (it needs admin and gets Windows Update servicing) and does not recommend app-local copies "for servicing reasons", but allows them; Flutter's docs list the app-local copy of the three DLLs as an option. Since every release ships fresh copies from the build PC's Build Tools, the servicing downside is small, and per-user installs keep working without admin. For the Rust core alone, `-C target-feature=+crt-static` would remove the dependency, but the Flutter runner still needs the DLLs.

**Flutter.** The Flutter tool collects the root `LICENSE` of every package (including the engine) into `data\flutter_assets\NOTICES.Z`, which `showLicensePage` shows; licences for anything not from a package (the icon font built from Fluent UI System Icons, MIT) need `LicenseRegistry.addLicense`.

**Fonts.** Noto Sans Black is compiled into the core (OFL 1.1: the copyright notice and licence must travel with it, so the OFL text goes into `licenses\`). The UI uses Segoe UI Variable from Windows 11 and ships no font; on Windows 10 it falls back to Segoe UI. Fonts used by the church's ProPresenter themes are installed on the church PC, may be commercial, and must not be copied by the installer; a new computer shows the fallback until the fonts are installed there, so first-run setup should list missing fonts.

**Rust crates.** MIT and Apache-2.0 crates ask for their notices in binary copies given to others; a generated third-party notices file belongs in `licenses\` before any copy leaves the church.

## First start

Proposed behaviour; none of it is built yet.

- **Who starts whom.** The Start menu shortcut starts `mypresenter.exe`, which answers Velopack's calls and then acts as a small supervisor: it starts the core engine and the operator UI and restarts either one if it crashes. The core holds the outputs, so a UI crash never clears the screens; the UI reconnects to 127.0.0.1:4710. A named mutex should keep a second copy from starting (port 4710 and the NDI names would clash).
- **Run mode.** The core's defaults today are for tests (`--seconds 20 --advance 4`); started with no arguments it must run until closed with the autopilot off. The test workflows already pass both flags.
- **Windows Firewall.** The API listens on 127.0.0.1, which needs no inbound rule. NDI senders listen on all interfaces (TCP 5960 and up, mDNS on UDP 5353), so the first NDI output triggers the firewall prompt. Microsoft's firewall docs: an admin user is prompted; cancelling, or any answer from a non-admin user, creates block rules that stay until someone deletes them. Velopack's `current` folder keeps the same path across updates, so a rule made once keeps working. A first-run step "Allow NDI on this network" that adds the rule with one UAC prompt (Private profile only) avoids a volunteer clicking it away; decision 12.
- **Autostart at login.** Not decided: a Settings switch that writes `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` needs no admin (decision 11).
- **Crash restart.** The supervisor restarts the engine after a crash; what was on air should come back (the cue engine's live state needs saving for that), otherwise the screens stay clear until the operator acts.
- **First-run setup** starts when `settings.json` is missing (docs/ui/setup-and-settings.md on branch ui-design).

## Experiment: Velopack on this Linux server

`vpk` 1.2.161 (a .NET 9 tool) packed a Windows app on Linux: `vpk [win] pack -u myPresenter.App -v 1.0.0 -p <folder> -e mypresenter.exe -r win-x64` wrote `Setup.exe`, `Portable.zip`, the full `.nupkg`, deltas and the release feed in 9-14 seconds. The `[win]` directive must come right after `vpk`; without `-r win-x64` it warns and assumes x86. `--msi` and `--signParams` exist only when vpk runs on Windows. The check for a VelopackApp call in the main exe applies only to .NET exes. The files were not run on Windows. Scratch files: `/scratch/work/install-exp` (not kept).

## Prerequisites before the first installer

1. Core: add the `velopack` crate and call `VelopackApp::build().set_auto_apply_on_startup(false).run()` first in `main`; production defaults when started without arguments. The draft workflow refuses to pack until the call exists.
2. Supervisor mode and starting the UI (First start).
3. Update check, download and apply through the API, with the rules under "Never during a service"; the update source and token in `settings.json`, masked in Settings like the API token.
4. NDI: look for `Processing.NDI.Lib.x64.dll` in the app folder first, then `NDI_RUNTIME_DIR_V6`, if decision 8 says bundle.
5. About box with the NDI statement and link, and the licences page.
6. Pin the BtbN build to a dated release instead of `latest`, so every installer ships the DLLs render-check tested. Done 2026-12-18: `Get-PresenterFFmpeg` in `tools/package/windows.ps1` (autobuild-2026-12-10-15-30), used by the installer and render-check. Since 22 December 2026 the installer carries our own build of the same commit ([FFmpeg: the LGPL build](README.md#ffmpeg-the-lgpl-build)).
7. wgpu 30 picks the DX12 shader compiler with `Auto`: DXC if `dxcompiler.dll` is on the PATH, otherwise FXC. A developer PC and a clean PC can therefore run different compilers; set it explicitly (FXC, or ship `dxcompiler.dll`).

## Decisions for the owner

| # | Decision | Options | Recommendation |
| --- | --- | --- | --- |
| 1 | Installer and updater | Velopack; Inno Setup with our own updater | Velopack |
| 2 | Install scope | per-user Setup.exe (no admin); per-machine MSI (UAC at every update) | per-user |
| 3 | Where updates come from | separate private releases repo plus a read-only token per PC; the source repo itself (the token then reads the source too); USB stick or network folder only | separate releases repo, with the folder source as the offline fallback |
| 4 | When updates apply | operator clicks "Restart to update" on a weekday with nothing on air; or applied at the next start on weekdays | operator click; downloads never on Saturday or Sunday |
| 5 | Test versions | one install with a beta channel; two separate installs | one install, beta channel |
| 6 | Code signing | unsigned with instructions; OV or IV certificate (about US$129 per year plus key storage, yearly renewal) | unsigned now; buy a certificate if a PC has Smart App Control on or copies leave the church |
| 7 | FFmpeg build | GPL (today); LGPL | LGPL, after one render-check run with it |
| 8 | NDI runtime | require the NDI 6 Runtime installer (admin once per PC, today's code); ship the DLL in the app folder (NDI's own advice, no admin, we keep it current) | ship the DLL |
| 9 | Process start | supervisor starts engine and UI; UI starts the engine | supervisor |
| 10 | Closing the operator window | quits everything, asking first when something is on air; leaves the show running | quit, asking first when on air |
| 11 | Start at Windows sign-in | off with a switch in Settings; on by default | off, with the switch |
| 12 | Firewall for NDI | first-run step adds the rule (one UAC prompt); rely on the Windows prompt | first-run step |
| 13 | NDI names during the parallel weeks | our own names, switch vMix inputs at cutover; reuse ProPresenter's names | our own names until cutover |
| 14 | Copies outside the church | not now; allowed later with the LGPL build, a notices file and the NDI terms | not now |

## Not verified

- Nothing was installed or run on Windows: Velopack's install, update, kill and overwrite behaviour comes from its docs and source code.
- That listening on 127.0.0.1 never triggers the firewall prompt: no Microsoft page says so; check on a fresh PC. Also whether a blocked rule stops NDI to vMix on the same PC.
- Delta sizes for real Rust and Flutter rebuilds (the experiment used synthetic edits).
- Sizes of the Windows core exe and the Flutter release folder (no Windows build of either exists on this server yet).
- Whether Smart App Control is on for any church computer other than the presentation PC.
- How NDI handles two senders with the same name on one PC.
- Whether the church counts as an organisation above the WiX maintenance fee threshold (only relevant if WiX were chosen).
- The legal reading of "within one organisation" when the developer and the church are separate parties: this is the GPL FAQ's view, not legal advice.

## Sources

- Velopack docs, cross-compiling (https://docs.velopack.io/packaging/cross-compiling): Windows packages from any OS with `vpk [win]`; `--signParams` needs signtool on Windows; Azure signing works on every OS from Velopack 1.3.
- Velopack docs, overview (https://docs.velopack.io/integrating/overview): install under `%LocalAppData%\{packId}\current`; only `current` is replaced on update; auto-apply on startup is on by default; hook timeouts 30 s and 15 s; `WaitExitThenApplyUpdates` waits 60 s.
- Velopack docs, uninstalling (https://docs.velopack.io/integrating/uninstalling): uninstall removes "the whole `%LocalAppData%\{packId}` folder"; anything outside survives.
- Velopack docs, installer (https://docs.velopack.io/packaging/installer): Setup.exe is one-click per-user; `--installto`; `--msi` with `--instLocation PerUser|PerMachine|Either`; PerMachine needs elevation.
- Velopack docs, deltas (https://docs.velopack.io/packaging/deltas): deltas need the previous release (`vpk download`), Zstandard per file, several deltas chained, heuristic fallback to full.
- Velopack source, master 2026-12-02 (https://github.com/velopack/velopack) and crate 1.2.161 (https://crates.io/crates/velopack): `force_stop_package` kills processes in the install folder on apply, install-over and uninstall; Setup's overwrite dialog and rename for rollback; elevation for non-writable folders; `UpdateOptions` (`AllowVersionDowngrade`, `ExplicitChannel`, `MaximumDeltasBeforeFallback` default 10); `GithubSource` token handling; `AutoSource`; `set_auto_apply_on_startup`; vpk options and their Windows-only flags; MIT licence.
- Inno Setup licence (https://jrsoftware.org/files/is/license.txt) and site (https://jrsoftware.org/isinfo.php, https://jrsoftware.org/files/is7-whatsnew.htm): free for any purpose; commercial users asked to buy a licence; 7.1.1 of 2026-10-28; 64-bit edition; no updater in the release notes.
- FireGiant OSMF page (https://docs.firegiant.com/wix/osmf/): organisations with more than US$10,000 annual revenue must sponsor; EULA enforced from WiX v7. GitHub releases API for versions of WiX, Velopack, cargo-packager, cargo-dist, Inno Setup and `msix`.
- NSIS download page (https://nsis.sourceforge.io/Download): 3.13 of 2026-09-27.
- cargo-dist MSI docs (https://axodotdev.github.io/cargo-dist/book/installers/msi.html): WiX v3, "WiX v4 isn't yet supported", binaries only by default. cargo-packager docs (https://docs.crabnebula.dev/packager/): NSIS and MSI, updater crate.
- Microsoft Learn, packaged desktop apps (https://learn.microsoft.com/en-us/windows/msix/desktop/desktop-to-uwp-behind-the-scenes, 2026-10-12): new AppData files redirected per package and removed at uninstall; package folder read-only.
- Microsoft Learn, App Installer update settings (https://learn.microsoft.com/en-us/windows/msix/app-installer/update-settings): OnLaunch, ShowPrompt, UpdateBlocksActivation, AutomaticBackgroundTask every 8 hours, ForceUpdateFromAnyVersion.
- Microsoft Learn, installing from a web page (https://learn.microsoft.com/en-us/windows/msix/app-installer/installing-windows10-apps-web, 2026-04-20): `ms-appinstaller:` off by default since December 2023; self-signed certificates must be in Trusted People on every device.
- Microsoft Learn, Artifact Signing quickstart and FAQ (https://learn.microsoft.com/en-us/azure/artifact-signing/quickstart, https://learn.microsoft.com/en-us/azure/artifact-signing/faq, both 2026-11-20): country list for Public Trust; no country limit for Private Trust; no free or trial subscriptions; no EV.
- Azure Retail Prices API (https://prices.azure.com/api/retail/prices, filter on "Signing"): Basic US$9.99 per month, Premium US$99.99, overage US$0.005 per signature (still listed as "Trusted Signing").
- Microsoft Learn, SmartScreen reputation (https://learn.microsoft.com/en-us/windows/apps/package-and-deploy/smartscreen-reputation, 2026-08-17): the certificate table, "EV certificates no longer bypass SmartScreen", reputation takes weeks, Smart App Control checks all executables.
- Microsoft Support, Smart App Control (https://support.microsoft.com/en-us/topic/what-is-smart-app-control-285ea03d-fa88-4d56-882e-6698afdb7003): unsigned apps blocked, no per-app bypass, re-enabling without reinstall after recent updates.
- Microsoft Learn, Smart App Control signing and testing (https://learn.microsoft.com/en-us/windows/apps/develop/smart-app-control/code-signing-for-smart-app-control, https://learn.microsoft.com/en-us/windows/apps/develop/smart-app-control/test-your-app-with-smart-app-control): only certificates from authorities Windows trusts count; Off and On are one-way in Settings.
- CA/Browser Forum ballot CSC-31 (https://cabforum.org/2025/11/17/ballot-csc-31-maximum-validity-reduction): code signing certificates limited to 460 days from 2026-03-01.
- SSL.com (https://www.ssl.com/certificates/code-signing/buy/) and Certum (https://shop.certum.eu/data-safety/code-signing-certificates.html): OV price US$129 per year, YubiKey US$379; Certum Standard in the cloud from €209 (Certum's €49 open-source certificate does not fit a private project).
- GNU GPL FAQ (https://www.gnu.org/licenses/gpl-faq.html): #InternalDistribution, #GPLRequireSourcePostedPublic, #GPLIncompatibleLibs, #GPLPlugins. GPLv3 text (https://www.gnu.org/licenses/gpl-3.0.txt): definitions of propagate, convey, System Libraries and Corresponding Source.
- FFmpeg legal page (https://ffmpeg.org/legal.html): the LGPL checklist; GPL parts make "the GPL apply to all of FFmpeg".
- BtbN FFmpeg-Builds release `latest`, downloaded 2026-12-11 (https://github.com/BtbN/FFmpeg-Builds/releases): both 8.1 shared builds checked against `checksums.sha256`; configure lines read from `avcodec-62.dll`; DLL sizes and imports measured.
- NDI SDK for Linux 6.4.0.2 of 2026-11-17 (https://downloads.ndi.tv/SDK/NDI_SDK_Linux/Install_NDI_SDK_v6_Linux.tar.gz): `NDI SDK License Agreement.txt` sections 2 and 3; `NDI SDK Documentation.pdf` sections on licensing, software distribution, locating the library, port numbers and 3rd party rights. NDI docs online (https://docs.ndi.video/all/developing-with-ndi/sdk/licensing, https://docs.ndi.video/all/developing-with-ndi/sdk/software-distribution) say the same with older V5 names. `http://ndi.link/NDIRedistV6` resolves to "NDI 6 Runtime.exe", 11 MB.
- Microsoft Learn, redistributing Visual C++ files (https://learn.microsoft.com/en-us/cpp/windows/redistributing-visual-cpp-files, 2026-04-15): central deployment recommended; app-local allowed but not recommended for servicing; VC_redist needs UAC.
- Flutter docs, building Windows apps (https://docs.flutter.dev/platform-integration/windows/building): files to ship and the app-local `msvcp140.dll`, `vcruntime140.dll`, `vcruntime140_1.dll`; MSIX needs a certificate known to Windows. Flutter `LicenseRegistry` (https://api.flutter.dev/flutter/foundation/LicenseRegistry-class.html): package licences collected into NOTICES.
- Rust reference, linkage (https://doc.rust-lang.org/reference/linkage.html): MSVC targets link the C runtime dynamically unless `+crt-static`.
- wgpu-types 30.0.2 source (`Dx12Compiler`): `Auto` uses static DXC, then `dxcompiler.dll` on the PATH, then FXC.
- GitHub docs, personal access tokens (https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/managing-your-personal-access-tokens) and permissions for fine-grained tokens (https://docs.github.com/en/rest/authentication/permissions-required-for-fine-grained-personal-access-tokens): one-repository tokens, no expiry allowed, release assets under "Contents: read".
- Microsoft Learn, Windows Firewall rules (https://learn.microsoft.com/en-us/windows/security/operating-system-security/network-security/windows-firewall/rules, 2026-10-08): prompt on the first listen; cancel or non-admin answers create block rules; create allow rules before first launch.
