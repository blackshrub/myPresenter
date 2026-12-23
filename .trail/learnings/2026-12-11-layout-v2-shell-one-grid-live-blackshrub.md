---
title: "Layout v2 shell: one grid, Live and Edit, the strip's drawer, rows that survive test fonts and large text"
author: Blackshrub
date: 2026-12-11
branch: ui-v2
id: l-33208cb3
scope: repo
status: active
src: agent
touches:
  - ui/lib/show/show_screen.dart
  - ui/lib/show/chrome.dart
  - ui/lib/show/strip.dart
  - ui/lib/show/air_pane.dart
  - ui/lib/show/playlist_pane.dart
  - ui/lib/design/theme.dart
  - ui/lib/state/show.dart
  - ui/lib/screens/screens_screen.dart
  - core/src/cue.rs
  - core/src/import.rs
---

## Decided
- One grid for every screen (ui/lib/show/chrome.dart GridRow and GridCell, LayoutClass.leftRail/rightRail): 288 / flexible / 480 from 1600 epx, 232 / 384 below; title bar 48, service map 40, region headers 40 (RegionHeader in design/widgets.dart), footer 56. Region edges are stroke-region #6b6b6b. Selection is the grey select fill with select-stroke; MpButton.selected no longer turns blue (accent is the focus ring only).
- The footer's left cell is the one status line: a note with its Undo comes first, then a connection problem, then where the keys go. The old status bar's "N outputs sending" line was dropped: output problems show in the health gauge and on the affected monitor's label only.
- The multiview asks the core for previews of Layar jemaat, Broadcast and Layar stage (multiviewScreens in air_pane.dart, by name and order until the core reports roles); the NEXT preview was dropped because NEXT is marked in the centre grid, also across items (SlidesPane._acrossCard).
- Edit is an interim: the old Plan, Edit and Screens workspaces as full-width pages, picked in the service map row's left cell (EditNav). Inside the rails they overflowed (look editor chips at 30 px). Ctrl+1 to Ctrl+4 stay as unlisted keys for Live and those pages, so the existing tests keep their navigation; F12 is the listed key.
- Done marks and the run number are kept in ShowController (done, run, startOver) from the live position until the UI reads Telemetry.progress from a rundown.
- Live reads a rundown as a flat list with a header item per segment beside a parallel list of ids (flat() in ui/lib/state/show.dart), so the index-based Live logic (next, previous, cue, viewed, temp) stayed; only the commands changed: go_item_id, and GoSlide.item_id inside an item, which also replaces the old GoItem + GoSlide pair. Done marks and the run come from Telemetry.progress for a rundown. A template is shown and edited the same way (templateRundown, templateOf).
- Every list edit on a rundown or template (insert, remove, move, set) is turned into the whole object (rundownAfter) and sent as EditRundown or EditTemplate replace; the same PlanController drives Edit's storyboard, so Undo, the check and deck import kept working.
- Removing a rundown's item on air is allowed (owner); a playlist of a library before the cutover keeps the old "clear it first" rule.
- The display-preset editor is the Screens page in a preset mode: the three screens side by side (from the drafts) over the existing look and stage layout editors, so Apply with Undo and the lock during a service are unchanged. It still applies with EditLook plus EditStageLayout, not EditDisplayPreset.
- The on-air video's position: the cue engine already had the video's end every frame (Cache::video_end); Telemetry.video_start and video_end (31, 32) carry it with live_since. No pause: the renderer cannot hold a video. "Start again" resends the slide.
- A picture or video from disk goes through ImportMedia (78): the core copies it into the imports' media folder (core::import::copy_media, same name, " 2" when another file has it, the same file not twice) and answers the copy's path; the UI uses the existing Windows Open dialog (ui/lib/platform/windows.dart pickMedia), no new package.
- Segment changes (rename, add, move, remove) replace the whole rundown or template, with the note's Undo sending the object as it was; a rundown's segment that holds template items is not removed there.
- The STE checker's vocabulary follows the owner: "rundown" is approved and "playlist" is not (core/src/help/ste.rs); in Indonesian guide text "isi" at a sentence start reads as the verb "fill", so the pages say "konten".

## Watch out
- Widget tests render with the Ahem test font, about 1.6 times wider than Segoe UI: every text in a fixed-width cell of the grid needs Flexible or ellipsis, or the shell's tests fail on overflow. Rows that stack a body line and a caption grow by 36 epx per text-size step, not 20: use MpTheme.twoLines (rundown rows, strip parts, clears), and GridRow(lines: 2) for the footer.
- A Flexible with flex 0 is not flexible. A label row of "name ... fact" needs mainAxisAlignment.spaceBetween with two loose Flexibles, or the fact lands in the middle.
- Lyrics and the whole Screens page (Ctrl+3, Ctrl+4) have their own navigation and take the full width without Edit's rail; inside the rail, Screens' own "Outputs" made finders ambiguous and the look editor's chips overflowed. The Edit tab brings the storyboard back.
- The storyboard's Ctrl+Z is the storyboard's own (a removed card comes back); the root's Ctrl+Z is the show's undo for clears.
- Real-core tests need pdfium next to the core binary (libpdfium.so from /scratch/work/pptx-research/pdfium/lib) or the PDF import test fails.
