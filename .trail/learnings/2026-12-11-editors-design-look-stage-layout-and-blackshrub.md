---
title: "Editors design: look, stage layout and slide canvas editors keep a draft until Apply, and their numbers come from the church library"
author: Blackshrub
date: 2026-12-11
branch: editors-design
id: l-6f28113b
scope: repo
status: active
src: agent
touches:
  - docs/ui/decisions-for-owner.md
---

## Decided
- The three editors (docs/ui/editors.md, prototype docs/ui/prototype/editors.html) hold a draft; the core draws drafts
  offscreen into the editor's preview, never into an output. Apply (Ctrl+Enter) puts every waiting look and stage
  layout change on air in one step, then Undo; Screens locks again after Apply during a service. The slide canvas
  saves as you go, like Edit, and on air sends changes per finished gesture (owner decision E5 pending).
- Every look and stage layout shows its use before Apply, counted with core::show::kind and the cutover names
  (docs/ui/tools/editors-data.py): Lirik 6,483 (5,358 own + 1,125 automatic), Ayat 1,116, Pengumuman 806, Khotbah
  6,722, Tanpa Siaran 158; stage layouts per kind Lyrics 6,291, Scripture 1,313, Announcement 921, Sermon 6,760.
- A look's lower-third "band" is a per-screen setting (none, soft scrim, solid box around the lines), separate from
  Look.text_backdrop, which softens the LED wall's background. Needs ScreenLook.band in the model.
- Canvas keys: arrows 1 px, Shift 10 px, Ctrl+arrows resize, Alt+A/H/D/W/V/S align (Figma for Windows), Alt while
  dragging turns snapping off (PowerPoint), each element is a tab stop so Tab never traps focus.

## Measured
- Church PC fonts (registry, 2026-12-11): Gill Sans MT, Calibri, Open Sans, Roc Grotesk (per user), Times New Roman,
  Palace Script MT, Segoe UI Variable; no Helvetica Neue, which the Khotbah and Multiview stage layouts use.
- The VIGNETE props (LED Slicing.png, LED Slicing 2.png) are vignettes, half dark outside about x 356-1560,
  y 284-788 and x 152-1756, y 268-896. On the church's looks they never darken text the LED wall shows: vMix keys
  Screen over BG Only, and BG Only carries text only where Screen also shows slides with a background.
- Of 11,633 slides that choose a look, 10,855 choose the one their kind gets anyway; 778 differ (decision E2).
- Lirik slides use 59 font/size pairs in 85 box positions on Screen (decision E1).
- Stage layouts are 1920 x 1080 on a 1024 x 768 projector: boxes keep 53 % width, 71 % height, text 53 %.

## Watch out
- Line-fit counts in the prototype are an estimate (0.62 em per bold capital); the core must measure with the real
  font as Check playlist does.
- In the prototype, font-family lists go into style attributes: use single quotes inside them or the attribute ends.
