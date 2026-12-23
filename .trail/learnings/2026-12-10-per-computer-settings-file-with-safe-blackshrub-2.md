---
title: "Per-computer settings file with safe universal defaults: API on this computer only until enabled, token ready; challenge-response like obs-websocket"
author: Blackshrub
date: 2026-12-10
branch: ui-merge
id: l-1af44e19
scope: repo
status: active
replaces: l-493e249a
src: agent
touches:
  - core/src/settings.rs
  - core/src/bin/mypresenter.rs
  - api/src/server.rs
  - api/src/lib.rs
  - api/proto/mypresenter/api/v1/api.proto
  - ".github/workflows/render-check.yml"
  - ".github/workflows/soak.yml"
  - ".github/workflows/audio-check.yml"
---

## Decided
- The owner (2026-12-11): the app must install on any computer ("universal"), the API gets a token,
  cue sound goes to the Radial USB Pro only but configurable, and nobody controls the show from a
  phone or tablet.
- What differs per computer lives in %LOCALAPPDATA%\myPresenter\settings.json (API listen address
  and token, audio output/channels/delay/gain/NDI, backup folder), apart from the library store,
  which may move between computers. Written with defaults on first run; missing fields default; an
  unreadable file is refused, never overwritten. Flags still override for one run.
- Defaults: API on 127.0.0.1:4710 (this computer only, so no network listener until the operator
  enables it, and no Windows Firewall prompt on first run), with a token generated anyway so
  switching Settings to the network is one step; cue sound to the Windows default output (the
  Radial on the church PC); NDI audio off (vMix gets sound from the mixer; on both it would double);
  backups on D: when the PC has one. The first version defaulted to 0.0.0.0; the UI design's
  first-run and Settings pages propose "this computer only", which the owner's answers support.
- Token check: after Hello the server sends AuthChallenge {salt, challenge}; the client answers
  base64(sha256(base64(sha256(token + salt)) + challenge)), as obs-websocket 5 does, so the token
  never crosses the network; a wrong answer gets ERROR_CODE_UNAUTHORIZED. Clients on the same PC are
  not asked (they could read the settings file anyway).
- Test workflows pass their own settings file (sound nowhere, API on 127.0.0.1).
## Tried and ruled out
- TOML for settings: serde round trips drop comments and the core writes the file back. A settings
  table in the SQLite store: it would travel with the library to other computers.
- A plain token in Hello or the URL (readable on the network); TLS (browsers fight self-signed
  certificates on a LAN); no authentication (external tools may control the show; guests on Wi-Fi).

In the code: core/src/settings.rs (Settings, load_or_create, backup_dir), core/src/bin/mypresenter.rs, api/src/server.rs (authenticate), api/src/lib.rs (new_token, auth_response, Config.token/trust_loopback), api/tests/api.rs (a_client_without_the_token_is_refused), tools/pc/*.ps1.
