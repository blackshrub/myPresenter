# Background art

Makes the two kinds of art in `assets/backgrounds` that are not shaders. You need this only to change a symbol or an
object, or to add one: the results are committed.

`ui/assets/backgrounds/catalog.json` is the list of everything: names, seasons, order and place on the screen. The
makers never write to it. The order of `objects` and of `art.symbols` never changes, because saved
backgrounds hold the number: add new ones at the end.

The keys are Indonesian, for example `lilin` for the candle, because saved songs contain them.

## Symbols

48 line drawings, each written as SVG paths in a square from -288 to 288. `church_year.py` and `daily_life.py` hold the
drawings, `shapes.py` the shared shapes. `make.py` turns them into distance fields, so the shaders can draw them at any
size as line art, stained glass or paper.

    cd tools/background-art/symbols
    python3 -m venv out/venv && out/venv/bin/pip install -r requirements.txt
    out/venv/bin/python look.py out/look.png lilin cawan
    out/venv/bin/python make.py

A drawing returns the filled shapes, the main lines, the fine lines and, if it needs them, the colours for stained glass.
To add one, write it with `@sym('key')` and add it to `art.symbols`. When the sheet is full, raise `art.rows` too.

## Objects

50 objects, built from code and rendered in Blender Cycles. `kit.py` holds the tools, `fire.py` the flames, and each
`scenes_*.py` a group of objects. Every object is rendered once for each light, and the renderer adds the lights up
again while the background plays.

You need Python 3.13 and an NVIDIA graphics card. Materials are downloaded from Poly Haven into `out/tex` at the first
use, about 2 GB for all objects.

    cd tools/background-art/objects
    python3.13 -m venv out/venv && out/venv/bin/pip install -r requirements.txt
    out/venv/bin/python make.py --low lentera
    out/venv/bin/python make.py lentera

Look at `out/<key>_preview.webp` after each run. To add an object, write a scene with `@scene('key', ...)` and add it to
`objects`.

What every object keeps to:

- Material and models come only from Poly Haven (CC0) through `pbr()`, `tex()` and `model()`, or are built by hand.
- The background is transparent: no sky, wall or floor, unless it is part of the subject, such as a hill.
- No lights except `lamp()` and `glow()`, for light that belongs to the object. No halo or smoke around a flame: the
  renderer draws that itself.
- A single object is 1080 pixels high with a margin of about 4%. A landscape is 16:9 and 900 pixels high, with its detail
  in the lower 45% or at the sides, because the lyrics stand in the middle.
- An object with `ground` in the catalogue is stretched to both sides, so its left and right 1% are plain ground or empty.
- At most about 2 million faces. An atlas is under 900 KB, or a little more for a landscape full of leaves.
- No blood and no faces in close-up. No background shows Jesus.

## After a change

Run `tools/background-tiles.sh` to draw the small pictures of the library again, and commit them with the new art.
