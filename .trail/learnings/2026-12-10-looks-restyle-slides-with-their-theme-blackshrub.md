---
title: Looks restyle slides with their theme slide; the YouTube Broadcast feed shows lyrics as a lower third
author: Blackshrub
date: 2026-12-10
branch: look-themes
id: l-d9c90c2f
scope: repo
status: active
src: agent
touches:
  - engine/src/import/propresenter.rs
  - engine/src/model.rs
  - core/src/show.rs
  - core/src/slides.rs
  - tools/pp7-codegen/src/main.rs
---

## Decided
- A look's screen can name a theme document and one slide in it (template_document_file_path,
  template_slide_uuid). The church uses this on the Broadcast screen (the YouTube feed): Lirik and
  Lirik 1 -> Layout / "Lower Third" (text at y 833, Gill Sans MT Bold 45, white), Kinetic ->
  "Lower Third 1", Ayat -> Layout Broadcast / "asdasd 1" (graphic persembahan natal.png, verse box,
  right-aligned reference). The importer resolves the theme slide into ScreenLook.template; the
  saved Windows path is found again under <ProPresenter>/Themes on another machine.
- Restyling: the theme's text boxes take the slide's text boxes' text, by name when both are named,
  else in drawing order, keeping the theme's font, size, colour, place and caps; the theme's other
  elements are drawn; the slide's own shapes and images are left out. Scripture slides are
  [background, reference, verse] and the Ayat theme [graphic, reference, verse], so order matches.
- An empty text box with a fill imports as a shape: the Ayat theme's full-frame graphic is one.
- A missing image draws nothing and is logged once: the old grey stand-in would cover a live feed.

## Watch out
- Unverified against ProPresenter: whether a slide without text still shows the theme's graphics
  (we show nothing).
- template.proto is now in tools/pp7-codegen's roots.

In the code: engine/src/import/propresenter.rs (look, theme_slide, element_with), core/src/show.rs (themed, template_for, Cache::slide), core/src/slides.rs (element, Media::image).
