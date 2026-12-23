---
title: "Looks are edited live from Screens, an empty start counts as nothing on air, and other branches' setup fields are read by number"
author: Blackshrub
date: 2026-12-11
branch: settings
id: l-bd0b6948
scope: repo
status: active
src: agent
touches:
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/lib.rs
  - api/src/pb.rs
  - api/src/server.rs
  - core/src/bin/mypresenter.rs
  - core/src/control.rs
  - core/src/cue.rs
  - core/src/persist.rs
  - core/src/settings.rs
  - core/src/show.rs
---

## Decided
- Screens edits a look while the show runs (EditLook, on air at Apply). Show borrows the library, so
  Cue::edit_look leaks the edited Look and Show.looks (by index, like look_names) points at it; undo
  snapshots map their old pointer to the current edit. Giving Show owned looks would touch every borrow
  in show.rs. The playlist check (core/src/check.rs) still clones the library's looks, so it sees an
  edit only after a restart.
- Look.background ("generated:calm-blue") goes on air when the look comes on and no background is on
  air (Show::put_look); F3 clears it like any background. A fallback drawn whenever nothing else is
  would have survived F3.
- A core started without --presentation holds an empty presentation, uncleared, and telemetry says
  slide 0. Every "is anything on air" check must ignore it: Show::anything_on_air (Identify is refused
  while true) and serviceOn in ui/lib/settings/setup.dart (the Settings and Screens locks).
- Settings.first_run is written only when the core creates settings.json; a file without it is set
  up already (the church PC). The UI offers the first run once per app run and clears the flag at the
  check step. With "Import from ProPresenter" it saves no screens: the imported looks refer to the
  imported screens by id.
- The installer and health branches add setup fields in parallel (SetupInfo/Settings 20+). The UI
  reads them by field number (reports, flagAt, textAt: unknownFields before regeneration, the field
  after), so their Settings slots light up without code changes, and SetSettings always sends back a
  copy of the Settings it received so their fields round-trip.
## Watch out
- SetupController loads GetSetup more than once at start (ready and link); a late answer used to
  reset the language the operator had just picked in the wizard. Only a change of the core's value
  moves the app's language now.
- Integration tests: runCore(write: false) keeps settings.json across a restart; the null audio device
  ("null") lets the meter prove a gain change (-18 dBFS tone reads -30 at -12 dB).

In the code: core/src/show.rs (looks, edit_look, put_look, anything_on_air, look_choices), core/src/cue.rs (edit_look, an_edited_look_is_on_air_at_once), core/src/bin/mypresenter.rs (setup, look_list, edited_look, import_propresenter, IdentifyDisplays), core/src/settings.rs (Operator, first_run, auto over the API, find_propresenter), core/src/persist.rs (Save::Look, Save::Import), display/src/lib.rs (identify), ui/lib/settings/setup.dart, ui/test/integration/settings_test.dart.
