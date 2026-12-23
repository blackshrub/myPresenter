---
title: Rundowns and templates replace playlists in the core; edits send the whole object
author: Blackshrub
date: 2026-12-11
branch: rundown-core
id: l-ffc1527a
scope: repo
status: active
src: agent
touches:
  - api/src/hub.rs
  - api/src/lib.rs
  - api/src/library.rs
  - api/src/server.rs
  - api/tests/api.rs
  - core/src/bin/mypresenter.rs
  - core/src/check.rs
  - core/src/control.rs
  - core/src/cue.rs
  - core/src/help.rs
---

## Decided
- EditTemplate and EditRundown replace the whole object, checked against its revision. They don't send ops like EditPlaylist. The editors' history (ui/lib/editors/drafts.dart) and the Help tools both build the whole object anyway, Undo is the same edit with the object as it was, and the template-lock rule is checked in one place (api/src/rundown.rs segments_back). Empty ids are assigned by the core, and Done.id returns a created object's id.
- Template-level items are not stored in the rundown. A rundown segment whose id is a segment of its template shows that segment's items between its own `before` and `after` items. A replace must send them back unchanged and in one block, or the edit is REJECTED. Deleting a template copies its items into its rundowns as their own, so no rundown loses an item.
- The live position, done marks and run count (Rundown.progress) are stored in the rundown but outside its revision. The core writes them whenever the live item changes, with no event (Telemetry.progress carries them). If they were revisioned, every Space press during a service would turn the operator's next Edit into STALE_REVISION.
- The cue engine tracks the live rundown item by id (Cue.item_id), so an edit to the rundown or its template never moves it. When the item on air is removed, the screens keep it, and Next plays the item now at its old place. For the same reason, Help's remove_rundown_item no longer refuses the item on air (owner, 2026-12-11: removed media stays until the operator moves on).
- The cue engine still plays old playlists: SelectPlaylist takes a rundown id or a playlist id, and the pre-service check (CheckPlaylist) does too, so libraries that have not been cut over still work.
- Display presets are built in the API server (api/src/server.rs) from the look and the stage layout of the same name: GetDisplayPresets from GetLooks, EditDisplayPreset as EditLook then EditStageLayout, RenameDisplayPreset as both renames. Owner, 2026-12-11: the preset editor keeps a draft with Apply and Undo even while the preset is on air, because one preset changes all three screens. EditDisplayPreset is that Apply.
- A ProPresenter import (the --import flag and ImportProPresenter) keeps the store's templates and rundowns, because ProPresenter has none and the import replaces the whole store.

## Measured
- Cutover on a copy of the church library (engine/tests/cutover_library.rs): the 14 top-level playlists became 14 archived rundowns with all 96 items. Their playlists have no headers, so each non-empty one has a single segment with no name (13 segments). The template "Ibadah Minggu" was made with six empty segments. --undo brings the playlists back exactly and removes the rundowns and the template.

## Watch out
- Telemetry.playlist_item is now the index in the rundown's playing order across segments. While the item on air is no longer in the rundown, it is absent.
- SET_DISPLAY_PRESET (19), AUTO_DISPLAY_PRESET (20) and HelpAction.edit_rundown replaced SET_LOOK, AUTO_LOOK and edit_playlist in what the core proposes. The old Flutter help controller handles only the old kinds.
