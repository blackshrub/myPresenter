---
title: A focus ring inside a fixed-size box keeps listening for clicks after the focus has gone
author: Blackshrub
date: 2026-12-22
branch: panel-kanan
id: l-9b0a42c7
scope: repo
status: active
src: agent
touches:
  - "ui/lib/design/widgets.dart#FocusRing"
---

## Decided
Put the focus ring around the whole row and let it paint past the edges, instead of putting the ring in a stretched background layer. The panel rows in the layout editor line up with the labels around them, and only the hover and focus surface reaches further out.

In the code: `FocusRing(reach: …)`, `MpDisclosureRow(flush: true)` and the monitor frame in `_receiver` (ui/lib/show/air_pane.dart).

## Tried and ruled out
A `Positioned` layer behind the row that held the ring. It looked right, but two tests about other screens failed with "A RenderTapRegion was registered when it was disabled". Flutter registers and removes a tap region in its `layout` call, and a child with tight constraints is laid out without that call, so a ring that turned off stayed registered.

## Watch out
The error shows up on the next click anywhere, in a test that never touches the row. Look for a `TapRegion` or `FocusRing` whose parent gives it a fixed size, such as `Positioned` with both sides set or `SizedBox.expand`.
