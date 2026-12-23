---
title: "Settings, devices and the token are managed over the API; only the core's own computer may change them; devices opened mid-show learn the program position"
author: Blackshrub
date: 2026-12-11
branch: setup-api
id: l-dfe66c54
scope: repo
status: active
src: agent
touches:
  - api/src/lib.rs
  - api/src/server.rs
  - api/proto/mypresenter/api/v1/api.proto
  - core/src/settings.rs
  - core/src/bin/mypresenter.rs
  - audio/src/device.rs
  - audio/src/lib.rs
---

## Decided
- The first run and Settings (docs/ui/setup-and-settings.md) use GetSetup (settings, audio devices,
  displays, NDI available, what needs a restart), SetSettings and NewToken. Only clients on the
  core's own computer may change settings or the token, and only they see the token; a client
  elsewhere gets REJECTED. SetSettings checks every field (address, 1-2 channels, delay 0-2000 ms,
  gain -60..+12 dB, keep 1-1000) and never takes a token from the client.
- Sound settings apply while the show runs: the device's level is applied as blocks are pushed
  (DeviceOut::push_at with a gain), and a changed device opens again on a helper thread, old one
  dropped off the frame thread. The device's mix always exists, so a device can be turned on later.
  The API address, NDI sound and backups apply at the next start and come back in restart_needed.
- A new token takes effect at once (shared TokenState); connections that had to show the old token
  close with UNAUTHORIZED; local clients stay.
- `stored` (the file) and `settings` (this run, with flags applied) are kept apart, so test flags
  are never saved into an operator's settings.json.
- NDI loads whenever a screen sends NDI, not only with --ndi.
- Replies to core commands carry a response result (Done or SetupInfo); api::done(revision) for
  edits and live commands.
## Watch out
- A device opened while the show runs used to count program time from zero and wait (silent, then
  192 ms off on the null device): the first push now stores the block's program frame
  (Stats.base_frame) before its samples enter the ring, and the feed starts counting there
  (error -0.003 ms after the fix). Devices reconnected inside one DeviceOut were never affected.

In the code: api/src/lib.rs (Command setup variants, Answer, done, TokenState, Api::set_token), api/src/server.rs (local flag, token epoch), api/tests/api.rs (a_new_token_disconnects_clients_of_the_old_one), core/src/settings.rs (to_pb, from_pb, device_config, restart_needed, setup_info), core/src/bin/mypresenter.rs (stored/settings/started_with, open_device, setup commands), audio/src/device.rs (push_at, base_frame), audio/src/lib.rs (Engine::block_start).
