---
title: "Stage screens draw the church's own ProPresenter layouts, with live previews and slide pictures"
author: Blackshrub
date: 2026-12-10
branch: stage-layouts
id: l-28a74f09
scope: repo
status: active
src: agent
touches:
  - engine/src/model.rs
  - engine/src/import/propresenter.rs
  - core/src/show.rs
  - core/src/slides.rs
  - core/src/bin/mypresenter.rs
  - renderer/src/lib.rs
  - renderer/src/shader.wgsl
---

## Decided
- Stage layouts are imported whole: frame size, background, and per element its rect, its text style
  (text boxes kept even when empty, for linked text) and its data link: slide text (current/next,
  notes), slide image (current/next), timer, clock, stage message, output screen. Their four
  layouts (Multiview, Full, Slide, Lirik) use nothing else. Elements are stored front to back, like
  slide elements, and reversed on import.
- Each stage screen starts on the layout the Workspace maps to it (stage_layout_mappings: Stage
  Screen -> Lirik, Multiview -> Multiview), and slide actions switch it per screen. A slide action
  carries one assignment per stage screen; an empty layout name means "leave that screen" (9,172
  of them in the library), so actions store the screen id and skip empty names.
- Slide pictures are an Element::Layer that draws the audience slide's cached layer (no extra
  render); output previews are drawn after every screen has rendered, from each output's texture.
  A screen cannot preview itself (Multiview lists the Stage Screen): that quadrant stays empty.
- Shrunk quads (previews, slide pictures) are box-filtered in quad_fs: up to 8 x 8 bilinear taps
  over the pixel footprint. Plain bilinear read 4 texels of a 4-6x shrunk 1080p frame and dropped
  thin strokes; mipmaps would have to be rebuilt per output per frame.

## Watch out
- A preview mid-transition shows half-faded text: correct, it is the live output.
- The stage clock is HH:MM in WIB (shortcut in wall_clock) until the core reads the PC's locale.

In the code: engine/src/import/propresenter.rs (stage_layout, stage_link, workspace mappings), core/src/show.rs (stage, stage_layout, fit, timer_text), core/src/bin/mypresenter.rs (render_all), renderer/src/lib.rs (Element::Layer, draw_previews), renderer/src/shader.wgsl (quad_fs).
