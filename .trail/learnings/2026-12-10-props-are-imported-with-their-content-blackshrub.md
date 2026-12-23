---
title: "Props are imported with their content and drawn on screens whose look shows props; the church's are LED slicing masks"
author: Blackshrub
date: 2026-12-10
branch: props
id: l-4f13b2fb
scope: repo
status: active
src: agent
touches:
  - engine/src/import/propresenter.rs
  - core/src/show.rs
---

## Decided
- A prop is a cue whose slide is a PropSlide (content in base_slide); the importer read only
  presentation slides, so props came in empty. The church's props VIGNETE 1 and 2 are full-frame
  images "LED Slicing.png" / "LED Slicing 2.png", masks for the LED wall, triggered by 21 slide
  actions and shown on BG Only (its looks enable props; Screen and Broadcast do not).
- A prop action puts the prop on air (no toggle); Clear props or Clear all takes them off. Props
  draw on the scene's props layer, above the slide, on screens whose look shows props.

In the code: engine/src/import/propresenter.rs (slide: PropSlide, props import), core/src/show.rs (Show::props, Frame::props).
