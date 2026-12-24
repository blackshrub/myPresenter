# The myPresenter site

Static pages for [mypresenter.gkbj.org](https://mypresenter.gkbj.org/): English at `/`, Indonesian at `/id/`. Preview them from the root of the repository with Node.js and Python 3:

```sh
node marketing/build.mjs
python3 -m http.server 8080 --bind 127.0.0.1 --directory marketing/dist
```

`build.mjs` makes the pages from `content.mjs`, `features.mjs`, `icons.mjs` and `assets/`. The page with every feature (`/features/`, `/id/fitur/`) is `features-page.mjs`; `node marketing/coverage.mjs LIST.md` proves that each feature is on it in both languages. The guide (`/guide/`, `/id/panduan/`) is made by `guide-page.mjs` from [docs/guide](../docs/guide/), the same text that the app shows, and a new guide page needs an address there. `compare-page.mjs` makes the comparison (`/compare/`, `/id/perbandingan/`): read the sources again before you change its date. `schema.mjs` and `discovery.mjs` write the structured data, `sitemap.xml`, `robots.txt`, `llms.txt` and the IndexNow key. `node marketing/pictures.mjs` draws the pictures with phones and monitors again, for the site and for the README. The file format icons are those of [the app](../ui/assets/formats/). There are no npm dependencies.

## Download page

Use `https://mypresenter.gkbj.org/download/` in promotion, or `/id/download/` for Indonesian. The addresses from before 24 December 2026 (`/en/…`, `/misi/`, `/coba/`) still show their pages. Both pages come from `download.mjs`. They offer the Windows x64 installer and one Universal package for Apple silicon and Intel Macs, mark the one for the visitor's computer, and work without JavaScript.

Without a release manifest the preview has no download data. To see it, add an output folder and a `release.json`: `node marketing/build.mjs marketing/dist /path/to/release.json`. This only makes pages. The installers and the update feed come from the release process, which also publishes the site. Do not copy a preview over the live site: that can remove the version people download.

## Simulation

**Try without an account** opens a simulation with five sample slides in the browser (`trial.mjs`, `trial.css`, `assets/trial.js`). It has no connection to a booth. Switching the language keeps the slide, the selected screen and the cleared screens in the URL fragment.

## Content rules

- The church's app list and the page to share (`/id/misi/`, `/mission/`) use one list, `ministryApps`. When it changes, make `assets/mission-{id,en}.jpg` again at 1200 × 630.
- Performance figures come from measurements in this repository. Give the machine, the date and the test conditions with each figure.
- The screenshots show the app with sample content. The stage, singer and chip pictures were made for this site with an image generator.
- The identity follows the [brand files](../docs/brand/final/). The licence of Inter is in [assets/inter-license.txt](assets/inter-license.txt).
