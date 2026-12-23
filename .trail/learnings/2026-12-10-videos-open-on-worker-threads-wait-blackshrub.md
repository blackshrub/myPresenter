---
title: "Videos open on worker threads, wait on their first frame until shown, and slide videos restart each time"
author: Blackshrub
date: 2026-12-10
branch: slide-video
id: l-1a64236a
scope: repo
status: active
src: agent
touches:
  - core/src/show.rs
  - renderer/src/lib.rs
  - renderer/src/video.rs
  - engine/src/import/propresenter.rs
  - engine/src/model.rs
---

## Decided
- Opening a video blocks 25 ms to a second (the decoder starts and opens the file). It happened in
  the frame where a background or video slide went live. Videos now open on two worker threads
  (core/src/videos.rs) and are added to the renderer (Renderer::add_video) in the frame loop's
  slack; preload starts opening the next slide's background and videos.
- A video added waits on its first frame (VideoSource::prime) until a scene draws it; its clock
  starts then, so it plays from its beginning however early it was opened.
- While a newly chosen background is still opening, the background on screen stays; a live slide
  whose video is still opening is held like one whose picture is decoding.
- Slide videos (65 in their library, e.g. OPENING) are Element::Video from ProPresenter media of
  the video type; playback behaviour STOP plays once and holds the last frame. They are drawn live
  over the background and under the cached slide layer (Scene::slide_media), fading with the
  slide; a slide video already shown is reopened when its slide comes up again, so it restarts.
- Media actions carry pictures too (344 media actions): a picture background now shows (decoded on
  the image workers); before, everything was opened as a video and a picture showed black.

In the code: core/src/videos.rs, core/src/show.rs (Cache::background, slide_videos, preload, frame), renderer/src/lib.rs (add_video, video_shown, slide_media), renderer/src/video.rs (open_with, prime, play once).
