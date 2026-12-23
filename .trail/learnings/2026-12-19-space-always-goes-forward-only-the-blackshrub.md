---
title: "Space always goes forward, only the timer repeats a segment, and a take after Clear all brings the segment's music back"
author: Blackshrub
date: 2026-12-19
id: l-a009874a
scope: repo
status: active
src: agent
touches:
  - api/proto/mypresenter/api/v1/api.proto
  - core/src/cue.rs
  - core/src/cue/deck_tests.rs
  - core/src/segment.rs
  - docs/decisions-operator.md
  - ui/lib/show/slides_pane.dart
  - ui/lib/show/strip.dart
  - ui/lib/state/show.dart
---

## Decided
- In a segment that repeats, the loop belongs to the timer. Space goes to the next slide, the next card and then the next segment, and it starts the loop again only when nothing follows. The owner reported on 19 December 2026 that Space went back to the same announcement picture, so the next segment needed a click.
- The stop after the last page of a PDF or PowerPoint stays for the sermon. It does not hold announcements: a segment that receives announcements, that plays by itself, or that has a name such as Pengumuman or Warta.
- After Clear all, the next take in the same segment puts back what was on: the music from the start of the same song, the background, the logo and the countdown at the time it has reached. What the operator had stopped or hidden before stays off. Next says it before the take ("Music starts again").
- The bottom bar names what sounds, but Next keeps its room first. In a narrow window only the moving bars show.

## Tried and ruled out
- Space that leaves the loop from any slide. With three announcement pictures an operator expects the second one after the first.
- No stop in every segment with music. A sermon can have music too, and the stop protects the speaker there.
- The stop in the app alone, from the fact that a deck has a slide remote. The booth decides it. Otherwise the app holds Space where the booth would go on.
- A pulse on the red Live tags. Up to three show at once, and the movement would pull the eye from Next and from warnings. The red dot in the Live tab is the one pulse.

## Watch out
- The app has two answers to "what comes next", one for Space and one for the timer. The caption, the preset preview and the green frame must each use the right one.
- A cleared song fades out for 3 seconds. The song that comes back needs a new run number, or it joins the voice that is fading out.

In the code: core/src/segment.rs has announcements, clear, resume and music_returns. core/src/cue.rs has can_step_to and repeat_target. ui/lib/state/show.dart has naturalNext for Space and automaticNext for the timer. Protocol 1.79 added CuePreview.restarts_music.
