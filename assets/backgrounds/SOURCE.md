# Where the background art comes from

- `objects/*.webp`: 50 objects, modelled and rendered for myPresenter in Blender Cycles. Materials and models come
  from [Poly Haven](https://polyhaven.com/license) (CC0) or were built by hand. Each file holds the light of several
  lamps, so the program can move and colour the light while the background plays.
- The patterns and styles are shaders written for myPresenter (`renderer/src`).
- `art/` (from version 0.4.25): distance fields of 48 symbols of the church year and daily life, drawn as vectors for
  myPresenter.

The programs that draw the objects and the symbols are in `tools/background-art`.

Everything here is under the licence of the program, `GPL-3.0-only`. No file comes from a source that forbids
commercial use. No background shows Jesus.

The ids of the styles, symbols and ready backgrounds are Indonesian, for example `patri` for stained glass. Saved songs
contain them, so they stay. The names that people see are in `ui/lib/l10n`.
