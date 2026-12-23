# Hunspell dictionaries

- `id_ID.aff`, `id_ID.dic`: LibreOffice dictionaries, `id/` (version 2022.09.21, Benitius Brevoort and the
  hunspell-id authors), LGPL-3.0-only per the SPDX line in the affix file. Converted from ISO-8859-1 to
  UTF-8 (`SET UTF-8`), otherwise unchanged. https://github.com/LibreOffice/dictionaries/tree/master/id
- `en_US.aff`, `en_US.dic`: LibreOffice dictionaries, `en/`, derived from SCOWL; licence terms in
  `README_en_US.txt`. https://github.com/LibreOffice/dictionaries/tree/master/en

Fetched 2026-12-11. Used by engine::spelling through the spellbook crate.

The LGPL-3.0 text is in `LGPL-3.0.txt`; it refers to the GPL-3.0 in [LICENSE](../../../LICENSE).
