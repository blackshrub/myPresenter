---
title: "Model colours are sRGB as authored; the core converts them to the renderer's linear light at one point"
author: Blackshrub
date: 2026-12-11
branch: srgb
id: l-18c7fe12
scope: repo
status: active
src: agent
touches:
  - core/src/show.rs
  - core/src/slides.rs
---

## Decided
- engine::model colours (slide background, shapes, text fill, outline, shadow, stage layout background) hold sRGB values as ProPresenter, PowerPoint, RTF and the Flutter UI store them. core::slides::linear converts them where they become renderer colours: render_slide (background), element (shapes), text (fill, outline, shadow) in core/src/slides.rs and the stage layout background in core/src/show.rs. Looks and stage elements pass through those functions, so nothing else converts.
- Renderer colours written in core (transition grey, the built-in stage screen, backdrop and generated backgrounds in the shaders) are linear already and stay as they are. Importers store sRGB and never convert.
## Tried and ruled out
- Converting in each importer: the API and the operator UI would then carry linear values (group colours as UI swatches, colour pickers), and every importer would need it.
## Watch out
- Before this, every stored colour was drawn as if linear: mid grey 128 came out 188, dark navy (16,24,32) as (71,86,99), the Broadcast lower third's text (255,228,196) as (255,243,227); 312 of the church's 15,742 slides, plus 132 text shadows, 2 stage elements and the look themes. Pure black and white never changed, which hid it.
- The soften backdrop's "dark shape" test (colour channels <= 0.25) reads the stored sRGB values.
## In the code
- core/src/slides.rs (linear), core/src/show.rs (stage layout background), core/tests/colours.rs (four church colours plus black and white, as background, shape, text, outline and shadow; it needs a GPU).
