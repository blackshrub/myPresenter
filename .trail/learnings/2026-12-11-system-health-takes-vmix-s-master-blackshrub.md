---
title: "System health takes vMix's master frame rate as the reference, read from vMix's user.config"
author: Blackshrub
date: 2026-12-11
branch: health
id: l-e366bdfe
scope: repo
status: active
replaces: l-bb6ace88
src: agent
touches:
  - core/src/studio.rs
  - core/src/bin/mypresenter.rs
  - core/src/rate.rs
  - core/tests/studio.rs
---

## Decided
- vMix is the production hub (owner, 2026-12-11): myPresenter and OBS follow vMix's master frame
  rate. myPresenter's outputs get it through settings.json screens' fps (the master clock follows
  it when --rate is not given; applies at the next start; never in "apply all safe"); OBS gets it
  only when OBS and vMix disagree. Without vMix's rate nothing is judged: OBS at 30 fps is right
  while ProPresenter, which sends only 30, still feeds it.
- vMix's web API has no format; the core reads FrameRate (a frame's length in 100 ns; 333333 = 30,
  333667 = 29.97), OutputSize and SampleRate from the newest
  %LOCALAPPDATA%\StudioCoast_Pty_Ltd\vMix64.exe_Url_*\<version>\user.config, else
  C:\ProgramData\vMix\settingbackups\current.config. DeckLinkFrameRate and VirtualFrameRate are
  other outputs, not the master.
- The church PC: vMix 30.0.0.42 at 30 fps, 1920x1080, 48 kHz; OBS 33.0.3 at 30 fps and 14 Mbit/s
  (owner-approved); myPresenter at 29.97 is the finding. NVENC on OBS 33 needs NVIDIA driver 570+.
- vMix's API: the address set; for 127.0.0.1 or localhost also this computer's network addresses
  (the owner enabled the Web Controller).
- Fixes run only on the operator's click (ApplyFixes, this computer only); the OBS client refuses
  everything outside READS and WRITES, so GetStreamServiceSettings and stream or record control
  cannot be sent.
## Tried and ruled out
- myPresenter's 29.97 as the reference: it told OBS to leave 30, which the owner runs on purpose.
- Reading NVENC's state or vMix's format over their APIs: neither reports it.
## Watch out
- Dart protobuf renames a field named `check`; the fields are `kind`. The proto message is
  HealthFinding (plan.dart has a Finding).

In the code: core/src/studio.rs (check, parse_vmix_settings, vmix_candidates, READS, WRITES),
core/src/bin/mypresenter.rs (rate from settings screens), core/src/rate.rs (from_fps),
core/tests/studio.rs (the_real_scan), ui/lib/health.
