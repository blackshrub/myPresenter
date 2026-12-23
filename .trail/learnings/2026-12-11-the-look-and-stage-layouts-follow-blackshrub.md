---
title: "The look and stage layouts follow what a slide shows, learned per kind from the church's own slides; a renamed look keeps its Look object"
author: Blackshrub
date: 2026-12-11
branch: autolook
id: l-9d7a14b1
scope: repo
status: active
src: agent
touches:
  - api/examples/convert.rs
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/pb.rs
  - core/src/bin/loop_check.rs
  - core/src/bin/mypresenter.rs
  - core/src/control.rs
  - core/src/cue.rs
  - core/src/persist.rs
  - core/src/show.rs
  - core/src/sound.rs
---

## Decided
- Kinds are app terms, never look names (owner, 2026-12-11: "Khotbah" is their full-picture look,
  also used for announcements): Full picture (pictures or video, no text), Lyrics (text outside
  scripture), Scripture (Ayat library or a bible_reference), Presentation (a deck with text; needs
  the pptx branch's source_text, so nothing is that kind yet). UI strings: Full picture / Gambar
  penuh, Lyrics / Lirik, Scripture / Ayat, Presentation / Presentasi; shown as "Gambar penuh →
  Layar Penuh · auto" with the look's stored name.
- Precedence when a slide goes live: its own look or stage_layout action, then the operator's pick
  (holds until another playlist item goes live, or Auto), then the choice for its kind. The choice
  changes only when the kind changes (no flicker within a song); a stage-only slide changes no look.
  Automatic changes are not undo steps; picks and Auto are.
- The choice per kind is the most common one among the library's slides of that kind that set one
  (as house_start does). Church library: Full picture -> Khotbah 5,383 (none 2,139), Lyrics -> Lirik
  4,938, Scripture -> Ayat 534 (Lirik 273). Stage Screen: Lyrics -> Lirik 4,402, Scripture -> Lirik
  634, Full picture -> Slide 4,067 against Full 1,340. So in their data A = Lirik (current and next
  text), B = Full (the program output), C = Slide (current and next slide pictures, clock, sermon
  timer), and the data picks C for pictures; settings.json auto.stage_layouts can map full_picture
  to Full per computer if the owner wants B.
- A look rename is one operation: api::Library::rename_look renames every slide action and bumps
  those presentations' revisions (one LookRenamed event), the store writes the look and the
  presentations in one transaction (SqliteStore::rename_look), the live show keeps the same Look by
  index (Show.look_names), settings.json's choices follow. Undo is the rename back. The cutover pass
  renames Khotbah to Layar Penuh by default (pending the owner); 5,492 slides in 248 presentations.
- ProPresenter's cue completion is imported (Slide.completion: Next or First after seconds). The
  church library has 199 such slides: Next after 7 s on 169, First after 7 s on 15 (loops like WOW -
  SLD BREAK TIME 2), Ayat pictures after 5 s. No slide uses "after media": the church sets the
  video's length as the time instead (180 s for a 179.9 s video, 200 s for a 201.8 s one, which cut
  its end). Owner (2026-12-11): a video that plays once holds its slide until it ends, whatever the
  time; pictures keep their time. Opening.pro's 19.2 s TITLE video therefore plays whole where
  ProPresenter cut it after 7 s.
- Cue::tick runs once per frame in the frame loop (no timer thread): due = the on-air slide's video
  end (Cache::video_end: VideoSource::end, the clock time its last frame came up or epoch + length)
  else live_since + seconds. Never in the frame the slide went live (its video is asked for while
  that frame renders). Next on the last slide goes to the next playlist item like the Next key; this
  could not be checked against ProPresenter (its article needs a login).
- A loop's last slide makes the first one "upcoming", so preload opens and primes its video; a slide
  video counts as ready only once its first frame is decoded (Renderer::video_ready), so the slide
  before holds instead of a black frame. A slide coming on air again restarts its played video.
- Music: Sound::sync pauses the audio track (1 s fade, Engine::pause holds its place) while any
  video sound is armed or playing, and resumes it from the next sample (1.5 s fade) when none is.
  A video's own sound fades in and out over 150 ms at its ends (Engine::start_with_edges). Fades are
  evaluated per sample; the per-block Ramp now carries only gain and mute.

## Watch out
- The store thread coalesces saves per key; a rename is a barrier there (saves queued before it are
  written first), or an older queued save would put the old name back.
- In the Flutter integration test, find.text('Khotbah') also finds the sermon timer's label: tap the
  Look strip's MpButton.

In the code: core/src/show.rs (Kind, kind, AutoRules, follow, choose, auto_again, release_picks,
look_names), core/src/cue.rs (AutoLook, AutoStageLayout, tests on core/tests/data/church-autolook.json),
core/tests/autolook_library.rs (the whole library, MYPRESENTER_LIBRARY), core/src/settings.rs (Auto),
api/src/library.rs (rename_look), engine/src/store/sqlite.rs (rename_look), core/src/persist.rs,
engine/src/bin/spelling_pass.rs (--rename-look), ui/lib/show/controls.dart.
- A slide that loops to itself (Door Open Elective: one video, First) restarts its video by
  reopening it; the slide is held while it opens and may show a short gap.

In the code: engine/src/import/propresenter.rs (completion), engine/src/model.rs (Completion),
core/src/cue.rs (tick, advance_at), core/src/show.rs (Cache::video_end, upcoming, slide_videos),
renderer/src/video.rs (end, has_frame, length), core/src/sound.rs, audio/src/lib.rs (pause, resume,
start_with_edges, test pause_and_resume_keep_the_place_and_fade_to_the_sample),
core/src/bin/loop_check.rs, core/src/bin/mypresenter.rs (two lines after the command queue).

## Measured
- loop_check on the server T4 (picture, 4 s video with sound, picture, back): the video slide went
  on 4.137 s after it came up (its own time was 2 s); music 99 % to 1 % in 47,075 samples (a 48,000
  linear fade), back in 70,532 (72,000), held at 3.069 s and went on from it; video sound edges
  6,800 and 7,066 samples; darkest program frame through the changes 88.8 of 255 (the red picture).
