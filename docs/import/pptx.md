# Importing PowerPoint and PDF sermon decks

Researched and measured on 2026-12-11 for the owner of myPresenter at GKBJ Taman Kencana.

The question: speakers bring PPTX decks made on their own computers, with their own fonts and layouts. ProPresenter turns each slide into a picture, so 249 of the church's 265 PPT-library presentations hold no text: nothing to search, and the stage screen cannot show the next point. The owner wants decks imported exactly as the speaker made them, with no shift in font or layout, and the text kept. PDF import is approved as well.

Everything here was measured with the test decks and scripts in `tools/pptx-bench`. How to rerun it is at the end.

## Contents

1. [The short answer](#the-short-answer)
2. [Why slides shift](#why-slides-shift)
3. [The options, measured](#the-options-measured)
4. [Fonts in detail](#fonts-in-detail)
5. [What the church PC has](#what-the-church-pc-has)
6. [The PowerPoint test](#the-powerpoint-test)
7. [Recommendation](#recommendation)
8. [What the operator sees](#what-the-operator-sees)
9. [Questions for the owner](#questions-for-the-owner)
10. [Questions for the lead](#questions-for-the-lead)
11. [The import in Plan](#the-import-in-plan)
12. [The prototype](#the-prototype)
13. [What could not be verified](#what-could-not-be-verified)
14. [Method](#method)

## The short answer

**Booth update, 2026-12-14.** Version 0.4.0-beta.7 draws static PPTX slides with the built-in renderer. The PowerPoint path below is a proposal. The [booth test](#the-powerpoint-test) stopped before the first slide. Keep one prepared copy for playback on different PCs. Check the fonts and the steps before the service.

Only two things show a slide exactly as the speaker saw it: a PDF the speaker exported on their own computer, and PowerPoint itself when it has the speaker's fonts. Every other renderer lays the text out again by its own rules. With the same fonts, LibreOffice, OnlyOffice and our own renderer disagree with each other on 5.5 to 9.7 % of a slide's pixels on average, and up to 17 % on a slide of long text. A missing font moves 10 to 12 % of the pixels on average and up to 23 % on one slide, in every engine tested.

So myPresenter imports a deck as pictures plus text. The owner decided the routes on 2026-12-11:

- **A PDF** (the main path): each page becomes a picture slide drawn by pdfium, and the page's text layer becomes the slide's kept text. Tested end to end: the slides matched the PDF's own pictures exactly (0.00 % moved, SSIM 1.000), and the kept text held all 89 paragraphs of the deck verbatim.
- **A PPTX.** The built-in renderer prepares the slides and supported click states. The Office automation trial on the booth PC stopped at an Office dialog. The app leaves that route disabled.
- **Before the service.** Check pages flagged for missing fonts, unsupported objects or simplified motion. A source authored for PowerPoint can look different on the booth.

Speakers send whatever is convenient for them; nobody is asked for two formats. The kept text lives in a new model field, `Slide.source_text`, which search and the stage's current and next text read, and which looks and the renderer never draw. A font check names any missing font, the slides it affects and what to do. Embedded fonts are used inside myPresenter only; nothing is installed on the PC.

## Why slides shift

A PPTX file stores text, not its layout. Every program that opens it breaks the lines, spaces them and shrinks text to fit by its own rules, using the fonts it finds on that computer. Two things move text:

1. **A font the computer does not have.** The program draws the text in a substitute with other letter widths, so lines break in other places, titles take an extra line, and text that just fitted now overflows. This is the main cause of the shifts the owner sees, and it hits PowerPoint too: ProPresenter's picture import uses PowerPoint, which substitutes a missing font like any other program.
2. **A different layout engine.** Even with the right fonts, programs differ in line height, paragraph spacing, how far "shrink text on overflow" shrinks, and bullet indents. In the test, LibreOffice and OnlyOffice broke every line in the same place, but OnlyOffice set the lines higher: titles by a few pixels, body text by up to 84 pixels, 42 on average.

A PDF has neither problem: the speaker's own program already laid the text out and the PDF carries the fonts.

## The options, measured

"Moved" is the share of pixels that differ by more than 40 of 255 after a 2-pixel blur, which hides anti-aliasing but keeps any line that moved. Two PDF rasterizers drawing the same file score 0.00 to 0.09 %, so anything near that is the same picture. SSIM (structural similarity, 1.0 means identical) is given too. The full table of scores is in [Method](#method).

| Approach | Looks as authored | Keeps text | Speaker's fonts: embedded / missing | 30 slides | Needs installed |
| --- | --- | --- | --- | --- | --- |
| **PowerPoint through COM**, a picture per slide | The reference by definition, when PowerPoint has the fonts. The booth test stopped before export | Yes, through our reader | Uses them (Microsoft's documentation) / substitutes and shifts | Not measured | Licensed PowerPoint for Windows |
| **Speaker's PDF**, drawn by pdfium, hayro, MuPDF or Windows.Data.Pdf | Exact: the PDF carries the fonts. The four rasterizers agree within 0.09 % moved (0.42 % on the worst slide); Windows.Data.Pdf and pdfium on the PC within 0.01 % | Yes: a test PDF's text layer gave back 88 of 89 paragraphs verbatim; the PPTX gives all | Not needed: the PDF holds them | On the church PC: pdfium 0.7 s, hayro 0.2 s, Windows.Data.Pdf 1.0 s with PNG writing. On the server: hayro 0.6 to 0.8 s, pdfium 1.6 to 2.6 s, MuPDF 2.5 s | pdfium: one 8 MB DLL. hayro: nothing (pure Rust). Windows.Data.Pdf: nothing |
| **LibreOffice 26.8** headless | 5.5 % moved against OnlyOffice and 9.4 % against our renderer with the same fonts; against PowerPoint not measured | Through our reader | Reads them, both kinds; identical to installed (0.00 %) / 9.8 % moved, 22 % on the worst slide | 6.4 to 9.1 s on the server, 4.4 s of it start-up | 736 MB, MPL licence; not on the PC |
| **OnlyOffice 10** (x2t converter) | 5.5 % moved against LibreOffice with the same fonts | Through our reader | Ignores them: 10.3 % moved, the same as missing | 3.5 to 6 s on the server | 231 MB, AGPL. Its DocumentBuilder stamps "Unregistered Version" on every slide; x2t crashed in 3 of 6 first runs, though the PDF was written |
| **Our own reader and renderer**, slides as editable elements | 9.4 to 9.7 % moved against the other two engines with the same fonts | Yes, editable | Reads them, PowerPoint's compressed kind too / 12.3 % moved, 23 % on the worst slide | 16 ms to read, 224 ms to draw, on the PC | Nothing new |
| **Hybrid** (recommended): picture from PowerPoint or the PDF, text from our reader | As exact as the picture: 0.00 % moved through our compositor | Yes | As the picture source | Reader 16 ms plus the picture source | As the picture source |

Not measured, with the reason:

- **Aspose.Slides, Syncfusion and other paid libraries** draw PPTX with their own layout engines, the same kind as LibreOffice and OnlyOffice, so they are expected to shift in the same way; they also cost a licence fee. Not tested.
- **WPS Office** is not on the PC and is another independent engine.
- **Microsoft's online conversion** (OneDrive or Graph turning a PPTX into a PDF) would need a Microsoft 365 account, an internet connection during import, and every sermon uploaded to Microsoft.
- **ProPresenter 21** added its own PPTX import that keeps text. It is our renderer's approach, and its help page lists what it does not draw yet: SmartArt, charts, advanced gradients, 3-D, glow and reflection effects, some transitions and animations.

What our own renderer misses today, seen in the test pictures: one font, size and colour per text box (a bold or coloured word inside a sentence is lost), no line spacing or space before a paragraph, no bullet indent, gradients drawn as one colour, and a line set not to wrap still wraps. Each of these is work in the model and the renderer. Even with all of it done, the measurement above says it would still differ from PowerPoint the way LibreOffice and OnlyOffice differ from each other.

## Fonts in detail

**On demand in the next build.** The installed app checks local and usable
embedded fonts first. For each missing face used in a text box, it checks
the private `imports/font-cache` folder. It can then fetch the required
file from the [pinned catalog](../../assets/fonts/pptx.json). Only the
catalog URLs go to the host. The app checks SHA-256 before each use.
Registration lasts for the import. The file stays available for offline
imports. The installer contains the catalog and the existing Noto Sans
fallback. It does not include the extra font files.

For missing Calibri, Cambria, Arial, Times New Roman and Courier New,
the renderer tries Carlito, Caladea, Arimo, Tinos and Cousine respectively.
If the substitute is unavailable, it uses the bundled Noto Sans as the final
fallback. The warning still identifies the original font and affected slides.
Inspect mixed formatting and line breaks. Each text box uses its first run's
style. The booth stores the editable PPTX. With protocol 1.56, the editor
updates this file and the linked local file when available. Undo uses
the editing session in memory. All cards that use this presentation see
the saved changes on a new take. The speaker's separate computer keeps its own copy.

The worker can retry a network failure once within a 15-second network
budget for the deck. It continues with available fonts if a download fails.
The progress bar counts saved slide images. Wait for the final save result.
Checks that run without `--system-fonts` use only bundled and embedded fonts.

**Embedded fonts.** PowerPoint's "Embed fonts in the file" stores each font inside the PPTX as Embedded OpenType, compressed with MicroType Express. LibreOffice writes the same format uncompressed. Our reader decodes both with the `eotrs` crate (pure Rust, MPL licence), in about 5 ms per font. The decoded Boldonse font from a PowerPoint-saved deck was glyph for glyph the same as the original (428 of 428 outlines and advances). Each font is used only inside myPresenter for that deck and is never installed on the computer. LibreOffice 26.8 reads both kinds. OnlyOffice 10 reads neither.

**Licence flags (fsType).** Every font says what documents may do with it. Value 2 (restricted) forbids embedding: our reader then ignores the font even if a file carries it. Value 4 (preview and print) allows showing it, which is what a slide does. Values 8 (editable) and 0 (installable) allow more. PowerPoint itself refuses to embed restricted fonts, so the speaker sees a warning on their side.

**Fonts neither embedded nor installed.** Every engine substitutes, including PowerPoint. In the test, Oswald and Merriweather replaced by a substitute moved 9.8 % of the pixels in LibreOffice and 12.3 % in our renderer on average, and a two-line closing title became three lines in both. Counted line by line in LibreOffice's PDFs: 6 of the 8 slides broke their lines differently, 17 of 39 lines changed, and lines that kept their words still moved 11 pixels on average and up to 91 pixels. With the fonts embedded, nothing changed. In the church deck, Open Sans alone missing changed the line breaks on 5 of 30 slides. Each program picks its own substitute: LibreOffice took Noto Sans, OnlyOffice took the serif Caladea, and our renderer fell back to its bundled Noto Sans Black, which is far heavier than any speaker's font and should become a regular weight. Our reader finds this before import: it resolves every run's font, including theme fonts (`+mj-lt`, `+mn-lt`), and compares the list with the fonts installed and the fonts embedded. The check takes the same 16 ms as reading the deck. Its report names the font, the slides that use it, and the fix: ask the speaker for a PDF, or for the PPTX saved with "Embed fonts in the file", or install the font if its licence allows. An untested idea for a second check: PowerPoint saves a small picture of the first slide in every PPTX (`docProps/thumbnail.jpeg`), drawn on the speaker's computer, which could be compared with our picture of slide 1.

**Office cloud fonts.** Office downloads some fonts on demand, and only Office can use them. The church PC has 35 such families, among them Montserrat, Poppins, Lato and Roboto. PowerPoint can draw a deck in these fonts; LibreOffice and our renderer cannot see them. The font check should report them as "PowerPoint only".

**Theme fonts, shrink on overflow and line spacing.** PowerPoint saves the result of "shrink text on overflow" as computed on the speaker's computer (`fontScale` and `lnSpcReduction`), and it saves the size of a box that grows with its text. Our reader uses the saved font scale and box sizes. When a file has no saved values (files made by other programs), every engine computes its own and they differ. Today's model cannot show line spacing, the saved line-spacing reduction or paragraph spacing, so the reader leaves them out; this only matters for our own renderer, not for pictures.

**The speaker's PDF** needs none of this: it carries the fonts and the finished layout. Its one gap is builds, because a PDF holds each slide in its final state only.

## What the church PC has

Read-only check on 2026-12-11 (workflow `pc-run` with `tools/pptx-bench/inventory.ps1`):

- **PowerPoint:** Microsoft Office Professional Plus 2016, Click-to-Run, version 16.0.19127.21010, 64-bit. Its licence is a volume (KMS client) licence in the Notifications state, error 0xC004F00F: not activated. There is no Microsoft 365 licence on the PC. PowerPoint has been used on this Windows account before. The owner allows using it as it is; it is only ever started on a hidden desktop (see [The PowerPoint test](#the-powerpoint-test)).
- **Other office programs:** none (no LibreOffice, OnlyOffice, WPS or Acrobat). Windows' own PDF engine (Windows.Data.Pdf) is there.
- **Fonts:** 367 font families. Gill Sans MT, Gill Sans MT Condensed, Open Sans and Arial are installed. Oswald and Merriweather, the test fonts for a speaker's deck, are not. 99 fonts were installed per user, many of them decorative fonts from design work; a few are marked "Personal Use" or "DEMO" in their names. 35 Office cloud font families are downloaded (see above).
- **Past imports:** ProPresenter's PowerPoint import left 10,703 slide pictures of 1920 x 1080 (JPEG, 2.8 GB). No PPTX file is kept anywhere in the ProPresenter folders. One designed sermon PDF from June 2026 (25.7 MB, 42 pages) is kept in ProPresenter's media, and three PDFs from 2022 in the old backup on drive D. Measured where they are (numbers only), all four carry a text layer: the designed one 4,735 characters with 3 of its 42 pages pictures only, the older ones 69 to 901 characters.

## The PowerPoint test

The owner allows the PC's unactivated PowerPoint 2016, provided no window can reach the operator's screen. The runner's jobs run in the logged-in user's desktop session, not in the hidden service session, so a dialog from a PowerPoint started the usual way would appear on the operator's desktop. The test (`tools/pptx-bench/powerpoint.ps1`) therefore:

1. checks, read-only, that PowerPoint is installed and not open (automation would join an open PowerPoint, and closing it would close someone's work), that it was used before by this Windows user, and that nobody touched the PC for 15 minutes; it records the job's session, the console session and the licence state;
2. creates a separate Windows desktop that is never shown, and starts PowerPoint there the way COM starts it (`-Embedding`), then the COM client, also there and without a console window;
3. runs a watcher every 50 ms (`Isolate.cs`): a COM-started PowerPoint that turns up on the operator's desktop, even with an invisible window, is killed at once; a PowerPoint a person opened is left alone; every window PowerPoint opens on the hidden desktop is logged with its title, which shows whether a licence or other dialog appears;
4. opens each test deck read-only without a window, exports every slide at 1920 x 1080, saves a PDF, exports a picture per build step, and closes; everything it started is stopped after 8 minutes at the latest.

Run 5 (2026-12-11, 13:24 WIB, on the light runner) confirmed where jobs run: in session 3, the console session of the logged-in Windows user, interactive. It did not start PowerPoint: someone had used the PC 0.3 minutes before, so the idle check skipped it, as designed. On 2026-12-14 the [isolated test](https://github.com/blackshrub/myPresenter/actions/runs/49261848437) started PowerPoint after 16.6 idle minutes. The test supplied the executable path to CreateProcess. The empty application path had failed with Windows error 3. Office showed a dialog on the hidden desktop and rejected the first COM setup call (RPC_E_CALL_REJECTED). Its activation status was Notifications. The operator desktop stayed clear. [Cleanup](https://github.com/blackshrub/myPresenter/actions/runs/49262008888) confirmed that the application was closed. This test did not measure playback.

## Recommendation

Decided by the owner on 2026-12-11, after the first version of this page:

1. **PDF, the main path.** Pictures from the PDF (pdfium at 1920 pixels wide), text from its text layer. pdfium writes a hyphen that ends a line as U+0002 and joins the halves; it becomes a hyphen again, or "rancangan-rancangan" split over two lines would be lost. Lines that continue a sentence are joined into paragraphs. A PDF has no builds, so its slides have none.
2. **PPTX, through PowerPoint 2016.** PowerPoint makes the pictures through COM, with one picture per build step; our reader gives text, notes, fonts and the click each paragraph appears on. PowerPoint runs on a separate, never-shown Windows desktop, so nothing it opens can reach the operator's screen (see [The PowerPoint test](#the-powerpoint-test)).
3. **PowerPoint missing or failing:** our own renderer draws the slides from the reader's elements, with the font check, and the pre-service check lists them as "may differ". LibreOffice would be closer on complex slides but is a 736 MB dependency, needs 4 s to start, and still is not exact.
4. **No fonts are installed on the PC.** Embedded fonts are used inside myPresenter only.
5. **The words are the speaker's** (owner, 19 December 2026). No rule checks, corrects or comments on them, in text boxes or in the kept text.

For drawing PDFs, use pdfium (pdfium-render with the 8 MB pdfium DLL): it is the engine in Chrome, it gives both the picture and the text layer, and its pictures matched the other rasterizers. hayro was 2 to 4 times faster on the server and needs no DLL, but it has no text API and is younger, so it can be a later swap if import speed ever matters. Windows.Data.Pdf needs nothing installed but has no text API either.

## What the operator sees

As built in Plan (see [The import in Plan](#the-import-in-plan)):

1. Import deck… sits on Plan's library list (in compact windows, in the library menu next to the search field). It opens a panel above the search results, so the playlist keeps its height (in compact windows the preview strip steps aside while the panel is open, so the results keep their room): the file (typed, or chosen with Windows' Open dialog), the library it goes into (PPT first when there is one), and Import.
2. A few seconds later the panel says what came in: "30 slides from khotbah.pdf, exactly as exported", or for a PPTX "8 slides from berani-melangkah.pptx, drawn by myPresenter: they may differ from the speaker's slides. A PDF of the deck shows them exactly." Under it, each missing font with its slides ("Oswald is not on this PC or in the file: slides 1–8 may look different.") and the fonts used from the file.
3. The deck is in the library, and the search shows it at once with its slides in the preview strip; the slide tiles show each slide's kept text. Search finds its slides by their text, the stage shows their current and next text, and the spelling net checks it.
4. Check playlist lists, for a deck in the playlist, each missing font with its slides (the line jumps to the first of them) and, for a deck our renderer drew, that it may differ. Spelling findings in its text are listed too; they cannot be corrected on a picture.

## Questions for the owner

Answered on 2026-12-11: PDF is the main path and PowerPoint 2016 the second, used unactivated; speakers send one format, whichever suits them; without a PDF and with PowerPoint failing, our rendering is shown marked "may differ" and listed in the pre-service check; no fonts are installed on the PC; picture slides cannot be corrected, and typos in their text go to the pre-service check.

## Questions for the lead

Picture slides keep their text in `Slide.source_text`. Each click state
has a separate image. The operator moves the entire page as one unit.
Check the scaling of 4:3 decks on wide screens.

## The import in Plan

In protocol 1.56, reimport an older PPTX to prepare click states. A file
already in the rundown keeps its cue IDs. The first state precedes the
first click. Space advances one state. A backward jump restores the
saved image for that state. Opening effects start when the page appears.
A click can start several effects. Objects that appear together share a
transition. Sequential effects keep their delays. A new cue cancels the
remaining effects. The renderer draws each transition at the output rate.
An object wipe uses the area that changed between the two images.

The importer supports up to 64 clicks per page and 12 effect groups
per click or page opening. Effects that start after 30 seconds can be
simplified. The app marks unsupported effects for review. Each stored
intermediate image uses part of the 250-image budget. The importer reserves
one image per physical page first. When the budget runs out, the remaining
pages stay available as images.

Original import protocol from 2026-12-11


- **Request.** `ImportDeck { path, library }` (a file on the core's computer, where Plan runs) answers `DeckImported` with the presentation's id and revision, the slide count, the deck record and the fonts used from the file. The core runs it on a thread of its own with its own renderer, like the pre-service check (`core/src/import.rs`), and hands the presentation to the frame thread as an ordinary edit, so it is stored, searchable and sent to every client like any other.
- **PDF.** pdfium draws every page at 1920 pixels wide and gives its text layer, which becomes the slide's `source_text` (the U+0002 hyphen mapped back, wrapped lines joined). pdfium is looked for in `MYPRESENTER_PDFIUM`, next to myPresenter (where the installer is to put `pdfium.dll`), then in the system.
- **PPTX.** Our reader gives text, notes, fonts per slide and the click each paragraph appears on; the font check runs on the import's renderer with this computer's fonts and the deck's embedded ones; then the pictures come from `core::import::powerpoint`, which says "not enabled yet" until the PowerPoint test passes, so our renderer draws them and the deck is recorded as pictures that may differ.
- **The record.** `Presentation.deck` (proto field 11) keeps the file name, what drew the pictures (PDF, PowerPoint, renderer) and the missing fonts with their slide numbers. The pre-service check (`core/src/check.rs`) reports them as `FONT_MISSING` with the slides (`CheckFinding.slides`) and `DECK_MAY_DIFFER`. The pictures live in an `imports` folder next to the library (`--imports` moves it, for tests).
- **Text.** `Slide.source_text` is read by search (the store's index and Plan's library search), the stage's current and next text, and the spelling net (held findings only: accepting one is refused, since a picture cannot change).
- **Tests.** Real core through the API (`ui/test/integration/import_test.dart`): the test PDF comes in as 30 exact pages, the speaker deck in missing fonts as our renderer's pictures with Oswald missing on slides 1 to 8, the same deck with embedded fonts uses them; search finds both by their text; the pre-service check reports Oswald with its slides and the deck that may differ. Rust: the check's deck findings, search on kept text, the API round trip of the record. The panel has a widget test and a golden (`ui/test/goldens/plan_import.png`).

The optional PowerPoint export in `core::import::powerpoint` remains disabled. For playback across PCs, test a versioned copy of each slide and each build with the fonts resolved at import. Keep PowerPoint and its dialogs out of the live output path.

## The prototype

On branch `pptx`:

- `engine::model::SourceText` and `Slide.source_text`: the paragraphs in reading order and, per paragraph, the build click that shows it (empty without builds). Optional, and left out of stored JSON when unset, so ProPresenter slides are unchanged. The API carries it as `Slide.source_text` (field 10, message `SourceText`), with the Rust and Dart code regenerated. Search (`engine::store::slide_text`), the stage's current and next text (`core::show::slide_text`) and the spelling report read it; looks and the renderer use `elements` only, so it is never drawn. Tests: a picture slide is found by its kept text, the field survives the store and the API, and the stage shows it.
- `engine/src/import/pptx.rs`: the PPTX reader. It reads each slide's text, title, notes, fonts per slide (theme fonts resolved), embedded fonts with their fsType, build clicks per paragraph and hidden slides, and maps the slide to today's model (text boxes, pictures, filled shapes, background) following placeholder inheritance from layout and master. Text on a layout or master (a footer on every slide) is drawn but not counted as the slide's text. The package is treated as untrusted: parts over 256 MB or 1 GB in total are refused, nothing in it runs. 16 ms for 30 slides on the PC.
- `engine/src/import/pdf.rs`: a PDF page's text layer to `source_text` (the U+0002 hyphen, wrapped lines joined).
- `core/src/bin/pptx_check.rs`: the PPTX import as a tool. It prints the font check, writes `report.json` and `library.json`, can draw the slides with our renderer (`--render`), and with `--pictures <dir>` makes picture slides with `source_text` from PowerPoint's pictures.
- `tools/pptx-bench/pdf-bench`: the PDF import as a tool. With an out dir and pdfium it writes the page pictures and `library.json` with one picture slide per page and its `source_text`; without an out dir it only prints numbers, so a private PDF can be measured where it is.
- `renderer`: `add_font` registers a deck's embedded fonts for this process only; `has_font` tells whether a family is there.
- `tools/pptx-bench`: the test decks and their generator (`make_decks.py`), the PowerPoint scripts (`powerpoint.ps1`, `powerpoint-com.ps1`, `Isolate.cs`), the Windows PDF engine script (`pdf-winrt.ps1`), the scoring scripts (`score/`), and the PC inventory (`inventory.ps1`). Workflow `pptx-bench` runs them on the PC.

Measured with it: reading 30 slides 16 ms on the PC; drawing them with our renderer 224 ms on the PC (RTX 3080 Ti) and 540 ms on the server (T4), with identical pictures on both when the fonts are the same; PPTX picture slides 0.00 % moved against their source pictures; the PDF import 0.00 % moved against the PDF's pictures with all 89 paragraphs kept; the font check correct on all five decks (church deck: all fonts installed on the PC; speaker deck: Oswald and Merriweather missing, or embedded when they were).

## What could not be verified

- **PowerPoint pictures, timings and build export.** The isolated test stopped at launch. Verify the export on a working Office installation with embedded and missing fonts. Compare the pictures with an export from the author’s PC.
- **LibreOffice with the church's fonts.** It is not on the PC and was not installed there. On the server it lacked Gill Sans MT, so the church deck was compared only for Open Sans.
- **Whether Canva and Google Slides embed fonts** in the PPTX they download. The font check handles both cases.
- **Real speakers' PPTX files.** The PC keeps none, so the tests use decks made for this research in the church's style.
- **Office cloud fonts** in our renderer: their licence covers Office, not other programs.
- **OnlyOffice's crashes**: the cause was not looked into after it was rejected.
- One wgpu panic in our renderer on the shared server GPU, once in about ten runs; it did not happen on the PC.

## Method

**Test decks** (`tools/pptx-bench/decks`, made by `make_decks.py`):

- `church30.pptx`: 30 slides in the church's style. Gill Sans MT titles and Open Sans text through the theme, Arial for scripture, dark, gradient and picture backgrounds, bullets that appear one per click, a long passage that must shrink, a sentence with bold, coloured and italic words, Indonesian text and notes.
- `speaker-embedded.pptx` and `speaker-missing.pptx`: a visiting speaker's 8 slides in Oswald and Merriweather (both under the SIL Open Font License, so they can be embedded and shared), with the fonts embedded or not. Light and dark slides, 80 % and 150 % line spacing, a box that grows with its text, a line that must not wrap, mixed fonts in one sentence, and a two-line closing title.
- `speaker-unknown.pptx`: the same slides in two made-up fonts that no computer has. The import test uses it, because myPresenter itself brings Oswald and Merriweather.
- `pp-boldonse-embedded.pptx` and `pp-figtree-embedded.pptx`: two decks saved by PowerPoint with embedded fonts, from LibreOffice's test files (MPL licence), to test PowerPoint's compressed embedded fonts.
- `church30-libreoffice.pdf`: the church deck as a PDF, for the PDF engines.

**Machines.** Server: Intel Xeon Gold 6138 at 2.0 GHz, NVIDIA T4. Church PC: Intel i7-12700F, RTX 3080 Ti, Windows 11, everything at Idle priority.

**Scores** (`tools/pptx-bench/score/compare.py`, the same method as above; mean over the slides, worst slide in brackets):

| Comparison | SSIM | Moved |
| --- | --- | --- |
| pdfium against MuPDF, same PDF | 0.991 | 0.00 % (0.02 %) |
| pdfium against hayro, same PDF | 0.988 | 0.09 % (0.42 %) |
| Hybrid slides through our compositor against the PDF's pictures | 0.998 | 0.00 % (0.00 %) |
| Our renderer on the PC against the server, same fonts | 1.000 | 0.00 % (0.00 %) |
| LibreOffice, fonts embedded against installed | 1.000 | 0.00 % (0.00 %) |
| LibreOffice, fonts missing against installed | 0.871 | 9.79 % (21.96 %) |
| LibreOffice, church deck, Open Sans missing against installed | 0.937 | 3.96 % (14.47 %) |
| OnlyOffice, fonts embedded against installed | 0.863 | 10.29 % (21.66 %) |
| Our renderer, fonts missing against embedded | 0.846 | 12.33 % (23.33 %) |
| LibreOffice against OnlyOffice, same fonts | 0.906 | 5.52 % (13.73 %) |
| LibreOffice against our renderer, same fonts | 0.876 | 9.36 % (17.34 %) |
| OnlyOffice against our renderer, same fonts | 0.871 | 9.70 % (16.48 %) |

**Speed** (30-slide deck; PDF figures are per page at 1920 pixels wide):

| Step | Where | Time |
| --- | --- | --- |
| Our reader, text and fonts | PC | 16 ms |
| Our renderer, 30 slides | PC | 224 ms (7.5 ms per slide) |
| LibreOffice 26.8, PPTX to PDF | server | 6.4 to 9.1 s, of which about 4.4 s start-up |
| OnlyOffice x2t, PPTX to PDF | server | 3.5 to 6 s |
| pdfium, test PDF / the church's 42-page designed PDF | PC | 22.7 / 32.8 ms per page |
| hayro, test PDF / the church's 42-page designed PDF | PC | 7.7 / 31.9 ms per page |
| Windows.Data.Pdf with PNG writing, test PDF / the church's PDF | PC | 32 to 38 / 242 ms per page |
| hayro | server | 19 to 27 ms per page |
| pdfium (pypdfium2 / pdfium-render) | server | 54 / 79 to 87 ms per page |
| MuPDF | server | 83 ms per page |
| pdfium text layer | server | 0.3 ms per page |
| Decoding one embedded font | server | about 5 ms compressed, under 1 ms uncompressed |

**Rerunning.** On the server, `python make_decks.py <fonts> <out>` makes the decks. On the PC, a push to branch `pptx` that changes `tools/pptx-bench/run`, with "[run pptx-bench]" in the commit message, starts workflow `pptx-bench` (it refuses on Saturdays and Sundays); once the workflow is on main, `gh workflow run pptx-bench --ref <branch>` works too. Its job `bench` runs on the PC's light runner (PowerPoint, the PDF engines and the numbers on the church's PDFs, nothing that times the GPU) and uploads the artifact `pptx-bench`; job `render` then runs our renderer on the GPU runner and uploads `pptx-render`. Both are kept 3 days. Checkout takes the branch head when a job starts, so a queued run runs the newest code. The scoring scripts are in `tools/pptx-bench/score`: `raster.py` draws a PDF with pdfium or MuPDF, `compare.py` scores a folder of pictures against another, `pdf_text.py` checks a PDF text layer against the reader's text, `pdf_reflow.py` counts changed line breaks between two PDFs of one deck, `reflow.py` compares line breaks in PowerPoint's layout data, `sheet.py` makes contact sheets, and `analyze.sh` scores a downloaded `pptx-bench` artifact against PowerPoint. They need Python with numpy, Pillow, scikit-image, pypdfium2 and pymupdf.

## Sources

- Renewed Vision, "Importing PowerPoint files natively within ProPresenter" (ProPresenter 21 import and its unsupported features): https://support.renewedvision.com/hc/en-us/articles/45377042213011
- Renewed Vision, "PowerPoint and ProPresenter 7" (the picture import needs PowerPoint installed): https://support.renewedvision.com/hc/en-us/articles/360052171234
- Microsoft Q&A, embedded fonts not shown after Windows PowerPoint 2410 (November 2024): https://learn.microsoft.com/en-us/answers/a/11854533
- Microsoft, "Benefits of embedding custom fonts": https://support.microsoft.com/en-us/office/fonts/benefits-of-embedding-custom-fonts
- Microsoft, "Some of your fonts can't be saved with the presentation" (fonts whose licence forbids embedding): https://support.microsoft.com/en-us/office/2ba26947-5d18-4eb3-b5a9-67a58629e1b8
- Microsoft, activation error codes (0xC004F00F): https://learn.microsoft.com/windows-server/get-started/activation-error-codes
- LibreOffice source: PPTX embedded font export (`sd/source/filter/eppt/pptx-epptooxml.cxx`), EOT writer (`vcl/source/font/EOTConverter.cxx`), import (`oox/source/ppt/EmbeddedFontListContext.cxx`), and EOT enabled by default in `configure.ac`: https://github.com/LibreOffice/core
- W3C, Embedded OpenType (EOT) File Format: https://www.w3.org/Submission/EOT/
- eotrs (EOT and MicroType Express decoder): https://github.com/reductoai/eotrs
- hayro: https://github.com/LaurenzV/hayro ; pdfium-render: https://crates.io/crates/pdfium-render ; pdfium builds: https://github.com/bblanchon/pdfium-binaries
