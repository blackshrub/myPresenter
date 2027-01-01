# The myPresenter site

Static pages for [mypresenter.app](https://mypresenter.app/): English at `/`, Indonesian at `/id/`. Preview them from the root of the repository with Node.js and Python 3:

```sh
node marketing/build.mjs
python3 -m http.server 8080 --bind 127.0.0.1 --directory marketing/dist
```

There are no npm dependencies. Every page is complete HTML with its styles inside, so reading, search and navigation work without JavaScript.

## Where each page comes from

| Page | Text and layout | Styles |
| --- | --- | --- |
| Home, `/` and `/id/` | `home.mjs`, `content.mjs`, `mission.mjs` | `home.css`, `mission.css` |
| Features, `/features/` and `/id/fitur/` | `features.mjs` (the list), `features-page.mjs`, `content.mjs` (the technical details) | `features.css` |
| Guide, `/guide/` and `/id/panduan/` | [docs/guide](../docs/guide/), the same text that the app shows, through `guide-page.mjs` | `reading.css` |
| Comparison, `/compare/` and `/id/perbandingan/` | `compare-page.mjs` | `reading.css` |
| Remote help and privacy, `/remote/` and `/id/remote/` | `remote.mjs` | `reading.css` |
| Privacy policy of the app, `/privacy/` and `/id/privasi/` | `privacy.mjs` | `reading.css` |
| Download, `/download/` and `/id/download/` | `download.mjs` | `download.css` |
| The church's apps, `/mission/` and `/id/misi/` | `mission.mjs` | `mission.css` |

- `page.mjs` and `page.css` hold what all pages share: the head, the header, the footer, colours, type and pictures.
- `addresses.mjs` holds every address in both languages. A new guide page also needs an address in `guide-page.mjs`.
- `schema.mjs` and `discovery.mjs` write the structured data, `sitemap.xml`, `robots.txt`, `llms.txt` and the IndexNow key.
- `node marketing/pictures.mjs` draws the pictures with phones and monitors again, for the site and for the README. The icons of file formats are those of [the app](../ui/assets/formats/), and the PDF icon is drawn in [docs/brand/pdf.svg](../docs/brand/pdf.svg).
- `node marketing/readme.mjs` writes the list of features, the buttons and the charts of the README.
- `node marketing/coverage.mjs LIST.md` proves that each feature is on the features page in both languages.

## How it looks

- One column of text beside a list of the parts of the page. The list marks where the reader is.
- Red marks what is on air and where you are. Green marks what comes next. Everything else is dark text on a light page, or the reverse when the system is dark.
- A picture of the app opens in its full size. On a phone it shows the part that the text is about.
- One way to act for each part. A second way is a link in the text. The exception is `ways` in `page.mjs`: myPresenter, myPlan and Remote each show their buttons for the browser, Google Play and the App Store.

## Download page

Use `https://mypresenter.app/download/` in promotion, or `/id/download/` for Indonesian. The addresses from before 24 December 2026 (`/en/…`, `/misi/`) still show their pages. `/id/coba/`, `/coba/` and `/en/try/` go to `/try/`. The page offers the Windows x64 installer and one Universal package for Apple silicon and Intel Macs, marks the one for the visitor's computer, and works without JavaScript.

Without a release manifest the preview has no download data. To see it, add an output folder and a `release.json`: `node marketing/build.mjs marketing/dist /path/to/release.json`. This only makes pages. The installers and the update feed come from the release process, which also publishes the site. Do not copy a preview over the live site: that can remove the version people download.

## The demo

`/try/` is not a page of this site. It opens the real operator app of the live release, with a booth of its own and a sample service for each visitor. [How it works](../tools/demo/public/README.md).

## Content rules

- The page with the church's apps is made for sharing. When the list in `mission.mjs` changes, make `assets/mission-{id,en}.jpg` again at 1200 × 630.
- Performance figures come from measurements in this repository. Give the machine, the date and the test conditions with each figure.
- Read the sources again before you change the date of the comparison.
- myPlan, Remote and control over the internet are open to every church through our server. A booth connects once with its ID and passcode. Nobody needs an account.
- Every way into an app is a button with the mark of its store or system (`ways` and `get` in `page.mjs`), never a link in a sentence.
- The screenshots show the app with sample content. The singer was made for this site with an image generator.
- The identity follows the [brand files](../docs/brand/final/). The licence of Host Grotesk is in [assets/host-grotesk-license.txt](assets/host-grotesk-license.txt).
