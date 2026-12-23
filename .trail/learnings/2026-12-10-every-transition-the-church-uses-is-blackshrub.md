---
title: "Every transition the church uses is built, with ProPresenter's directions; cube and door are true perspective quads"
author: Blackshrub
date: 2026-12-10
branch: transitions
id: l-b2ecc311
scope: repo
status: active
src: agent
touches:
  - renderer/src/lib.rs
  - renderer/src/shader.wgsl
  - core/src/show.rs
  - engine/src/import/propresenter.rs
  - engine/src/model.rs
---

## Decided
- Transitions in their library: Dissolve 625 slides, Cube 48, Fade Gray 33, Cut 19, Fade 14,
  Iris 7, Fade Black 6, Fly In 6 (direction top); Wipe and Door appear in a kinetic file. All are
  built. Directions come from the effect's Direction variable (EFFECT_DIRECTION_*); diagonals take
  their vertical side; missing directions use defaults (Wipe left, Fly In top, Cube right).
- Fade Gray/Black dip the whole frame through the colour (sRGB 128 gray). Fly In and Iris ease
  with smoothstep. Iris masks in the fragment shader with a 1 px soft edge.
- Cube and Door are warped quads: corners computed in 3D on the CPU and sent in clip space with w
  carrying depth, so the GPU's perspective-correct interpolation maps the slide texture. Faces
  turned away are culled by screen-space winding; faces draw back to front.
- The cube uses a camera 2x its depth away. With the 45 degree camera the new face stays behind
  the line of sight for the first third of the turn and the frame shows an empty gap.

## Watch out
- ProPresenter stores no direction for the church's Cube: new face from the right is a guess, to
  compare with ProPresenter on the PC.
- Pixel self-checks in render_frame cover iris, fly in, fade through gray and cube at 50 %.

In the code: renderer/src/lib.rs (Transition, Direction, render transition draws, cube, door, project, face), renderer/src/shader.wgsl (iris_fs, warp_vs, quad_color), core/src/show.rs (transition), engine/src/import/propresenter.rs (transition direction).
