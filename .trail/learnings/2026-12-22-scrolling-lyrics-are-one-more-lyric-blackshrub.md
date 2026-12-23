---
title: "Scrolling lyrics are one more lyric animation, and only the congregation screen shows the neighbours"
author: Blackshrub
date: 2026-12-22
branch: lyric-carousel
id: l-e145f963
scope: repo
status: active
src: agent
touches:
  - core/src/show/carousel.rs
---

## Decided
- The owner asked for lyrics like the WorshipMetrics carousel reel. It became one more fixed lyric animation, not a new mode: scopes, per-screen choice, duration, saving to a card and older booths then work as for every other animation.
- The verse above is the one that was just sung, also after a jump. The verse below is what Next brings. A blank or picture there leaves the place empty, so the column never promises a lyric that will not come.
- Broadcast rolls one lyric at a time behind a window, because neighbours would cover the camera picture. Stage has its own current and next lyric, so it does not offer the choice. Readings and liturgy fade.
- The column is a spring for each output that starts from where it is now. Fast Next presses continue the movement and do not restart it.

- The owner named it Gulir vertikal, in English Vertical scroll.
- The lyrics above and below start at 35 % and the operator sets the opacity. The value is what the eye sees, and the lines further out fade from it. An edited preset changes it on air at once. A card follows the usual rule and changes at the next cue.

## Tried and ruled out
- Fixed space between the verses: with six lines the neighbours left the screen. The space now gives way down to a minimum.
- Fading long neighbours to nothing, or moving the cut with the roll: half lines stayed visible. The cut now sits between two lines and the lines behind it fade in place.
- Neighbours at about 67 %, as bright as in the reference: the owner found the screen too full of text.
- Dimming a whole neighbour evenly: the reference fades line by line toward the edge, and an even dim looked flat next to it.

## Watch out
- A blank slide must fade the old verse where it stands. Without that the last lyric stayed on the screen.
- The word effects (highlight, matching words) are hidden with this choice. They work on one still slide.

In the code: core/src/show/carousel.rs, slides::Part, renderer Verse, Entrance::Carousel (protocol 1.83), RenderOutput.previous, around_opacity, Show::restyle_column.
