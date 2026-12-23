---
title: "Per-computer settings file with safe universal defaults; API token by challenge-response like obs-websocket, local clients trusted"
author: Blackshrub
date: 2026-12-10
branch: settings-auth
id: l-493e249a
scope: repo
status: active
src: agent
touches:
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
  and cue sound goes to the Radial USB Pro only but configurable.
- What differs per computer lives in %LOCALAPPDATA%\myPresenter\settings.json (API listen address
  and token, audio output/channels/delay/gain/NDI, backup folder), apart from the library store,
  which may move between computers (home preparation is a possible future feature). Written with
  defaults on first run; missing fields default, so old files keep working; an unreadable file is
  refused, never overwritten. Flags still override for one run.
- Universal defaults: API on 0.0.0.0:4710 with a generated token (20 base32 characters in groups,
  typable on a control surface), cue sound to the Windows default output (on the church PC that is
  the Radial), NDI audio off (vMix gets sound from the mixer; on both it would double), backups on
  D: when the PC has one.
- Token check: after Hello the server sends AuthChallenge {salt, challenge}; the client answers
  base64(sha256(base64(sha256(token + salt)) + challenge)), as obs-websocket 5 does, so the token
  never crosses the network; a wrong answer gets ERROR_CODE_UNAUTHORIZED and the connection closes.
  Clients on the same PC are not asked: they could read the settings file anyway, and the operator UI
  and tools connect locally.
- Test workflows pass their own settings file (sound nowhere, API on 127.0.0.1): with the universal
  defaults a test run would otherwise play video sound through the church mixer and make Windows
  Firewall ask about a network listener on the operator's screen.
## Tried and ruled out
- TOML for settings: comments are nice, but the core writes the file back (token, later the UI's
  Settings) and serde round trips drop them; JSON is already used everywhere. A settings table in
  the SQLite store: it would travel with the library to other computers, but these values belong to
  one machine.
- A plain token in Hello (ProPresenter's remote sends its password in clear) or a token in the URL:
  readable by anyone on the network. TLS: browsers on the LAN would fight self-signed certificates.
- No authentication (ProPresenter's API, Companion by default): external tools may control the show,
  and the church network has guests.

In the code: core/src/settings.rs (Settings, load_or_create, backup_dir), core/src/bin/mypresenter.rs (settings for API, audio route with gain, backups), api/src/server.rs (authenticate), api/src/lib.rs (new_token, auth_response, Config.token/trust_loopback), api/tests/api.rs (a_client_without_the_token_is_refused), tools/pc/*.ps1.
