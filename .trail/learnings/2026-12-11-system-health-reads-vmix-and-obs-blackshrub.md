---
title: System health reads vMix and OBS on its own thread and changes them only for findings the operator approved
author: Blackshrub
date: 2026-12-11
branch: health
id: l-bb6ace88
scope: repo
status: active
src: agent
touches:
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/pb.rs
  - core/src/studio.rs
  - core/tests/studio.rs
  - docs/ui/design-system.md
  - docs/ui/ia.md
  - docs/ui/prototype/tokens.css
  - docs/ui/tools/check-tokens.mjs
  - ui/lib/api/client.dart
  - ui/lib/api/pb/api.pb.dart
---

## Decided
- core/src/studio.rs runs on its own low-priority thread (never the frame thread). Every 5 s it reads
  the core's shared receivers, vMix's web API (settings studio.vmix.url) and OBS over obs-websocket 5
  (studio.obs.host and port; password from Credential Manager "myPresenter/obs" or
  OBS_WEBSOCKET_PASSWORD); OBS's profile and NDI sources only every 6th poll.
- The OBS client refuses every request outside READS and WRITES (asserts), so GetStreamServiceSettings
  (it returns the stream key) and stream or record control cannot be sent even by a bug. WRITES run
  only from ApplyFixes (operator's click, this computer only); "apply all safe" never includes the
  NDI source switches (they move the LED wall or the stream from ProPresenter to myPresenter: cutover).
- OBS changes wait while OBS streams or records (SetVideoSettings returns OutputRunning, code 500);
  vMix changes wait while the input is on program or in an overlay. Each fix is checked again at once
  (FIXED = "Beres"), logged to health.log with the earlier value, and undoable.
- Findings carry data (check, app, subject, actual, expected); the UI writes the text in EN and ID.
- Real scans 2026-12-11: OBS on the streaming PC is 33.0.3 (not 30.2.3), so NVENC needs the NVIDIA
  driver 570 or newer (OBS 32.2 release notes), not 531.61. Findings there: OBS at 30 fps against
  29.97, Simple-mode bitrate 5000 kbit/s (YouTube 1080p30 minimum 5, recommended 14 Mbit/s), four
  OBS NDI sources on ProPresenter's "desktop-024j45c - NDI 1". vMix's web API did not answer (vMix was
  not running); the presentation PC link is 2.5 Gbit/s.
## Tried and ruled out
- Reading whether NVENC works through obs-websocket: no request reports encoders or the log; it stays
  "not checked" with the log steps, plus a CPU-use sign while streaming.
- Reading vMix's master frame rate: neither the XML API nor a documented function has it; manual steps.
## Watch out
- Dart protobuf renames a field called `check` (clash with GeneratedMessage.check): the fields are `kind`.
- A proto message named `Finding` clashed with plan.dart's Finding: it is HealthFinding.
- The Flutter client counted any pending request as "core slow"; only live commands count now, since a
  health fix or a playlist check takes seconds by design.

In the code: core/src/studio.rs (READS, WRITES, check, Studio::apply, spawn), core/tests/studio.rs
(fake vMix and obs-websocket, the_real_scan), core/src/settings.rs (Studio), core/src/secrets.rs
(obs_password), .github/workflows/set-obs-password.yml, api/proto (GetHealth, ApplyFixes, UndoFix,
HealthReport), ui/lib/health, ui/lib/api/client.dart (_Pending.live).
