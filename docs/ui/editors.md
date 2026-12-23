# Editors: looks, stage layouts and the slide canvas

**GKBJ morning services, 19 December 2026.** Use Screen for the LED wall with centered lyrics and background together, Stage for the stage layout and Broadcast for the transparent lower third. References to BG Only and Multiview below describe the original ProPresenter data and prototype. Use the [current output decisions](../decisions.md#presets-and-outputs) for live work.

The spec the Flutter build follows for the three editors that are not built yet. Rules and sources for everything not repeated here: [guidelines.md](guidelines.md); tokens: [design-system.md](design-system.md); wording: [copy.md](copy.md); window sizes: [adaptive.md](adaptive.md); where things live: [ia.md](ia.md). Choices that are the owner's: [decisions-for-owner.md](decisions-for-owner.md#editors-decided).

Written 2026-12-11 for the owner's review; the owner approved decisions E1 to E6 the same evening, and the editors are built from this spec (see Built, below). Today's Screens page already edits a look's layers, text backdrop, entrance and background, and renames looks and stage layouts (`ui/lib/screens/screens_screen.dart`, API `EditLook`, `RenameLook`, `RenameStageLayout`); the look editor below replaces that part of the page and keeps its Apply flow.

## What the church changes, from their own data

Everything in the prototype comes from the church library (the ProPresenter import of 2026-12-11) with the cutover's names; slide counts follow `core::show::kind`. The pictures in `prototype/assets` are downscaled copies read from the church PC (`LED Slicing.png`, `LED Slicing 2.png`, the Ayat lower-third graphic `persembahan natal.png`, two liturgy backgrounds).

| Fact | Value | What it means for the editors |
| --- | --- | --- |
| Slides per look (own choice + automatic) | Lirik 6,483 (5,358 + 1,125), Ayat 1,116 (728 + 388), Pengumuman 806 (511 + 295), Khotbah 6,722 (4,878 + 1,844), Tanpa Siaran 158 (158 + 0); Lirik 1 and Kinetic 0 (archived) | A look change reaches thousands of slides. The editor shows the count before Apply. |
| Slides whose own look differs from the automatic one | 778 of 11,633 (273 scripture slides choose Lirik, 188 song slides choose Ayat, 113 scripture slides choose Tanpa Siaran, 108 picture slides choose Lirik, …) | The other 10,855 per-slide choices repeat what the automatic rule picks anyway (decision E2). |
| Text styles of Lirik slides on Layar jemaat | 59 font and size pairs in 85 box positions; most common Gill Sans MT Bold 60 (2,426 slides), Gill Sans MT Bold 50 (1,998), Open Sans Bold 65 (730) | "One style from the look" replaces this variety with one rule (decision E1). |
| Broadcast lower third (Lirik) | theme "Layout", text box 240, 833, 1440 × 174, Gill Sans MT Bold 45, capitals, white, black outline 4 | At 45 px about 3 lines fit; 83 of 6,336 Lirik slides with text overflow it and 72 more wrap a line (estimate, see "Line fit"). |
| Broadcast lower third (Ayat) | theme "Layout Broadcast": full-frame graphic `persembahan natal.png` (navy band with a gold frame), reference box right-aligned (Calibri Bold 35, cream `#ffe4c4`), verse box | The band is a picture, so the editor offers Replace and Remove for it. |
| Layar jemaat | vMix keys Screen (NDI “VMix”, text) over BG Only (NDI “BG Only”, background and props) to make the LED wall | The editor shows the two outputs together as "LED wall" and each on its own. |
| LED masks | props VIGNETE 1 and 2 (`LED Slicing.png`, `LED Slicing 2.png`), vignettes on BG Only; half dark outside about x 356–1560, y 284–788 (VIGNETE 1) and x 152–1756, y 268–896 (VIGNETE 2) | Overlay on every audience canvas. A warning only where the mask darkens text the wall shows (never with the church's current looks, see below). |
| Stage layouts | 1920 × 1080 each; Stage Screen is a 1024 × 768 projector, so boxes keep 53 % of their width and 71 % of their height and text keeps 53 % of its size (`core/src/show.rs`, `stage_layout`) | The canvas shows the projector's picture by default (decision E4). |
| Fonts | The church PC has Gill Sans MT, Calibri, Open Sans, Roc Grotesk, Times New Roman, Palace Script MT and Segoe UI Variable, but not Helvetica Neue (its Fonts registry keys, read 2026-12-11). The Khotbah and Multiview stage layouts use Helvetica Neue. | Font pickers mark a missing font with a warning triangle and say what happens; the stage layouts need a font the PC has (decision E6). |
| Designed slides | text over a picture in Others, PPT and SING: Penyalaan Lilin (Open Sans Bold 46, outline 3), Votum & Salam, Doa Syafaat (Roc Grotesk Bold 55) and others | These are the canvas editor's real work: fix a word, nudge a box, swap a picture. |

## Rules all three editors share

### Draft, preview, Apply, Undo

- **The editors hold a draft; the screens show what is applied.** The look and stage layout editors never touch an output while you edit. Their pictures are drawn by the core offscreen into the editor's own preview, like the Next monitor (guidelines rule 1, "the screens are the truth"; the core already draws Next offscreen and shares previews through shared memory).
- **Apply is explicit; Undo follows it.** Apply (Ctrl+Enter, or the button) puts every waiting change on the screens in one step. The status line then says "Lirik applied. The screens show it now." with Undo (Ctrl+Z) for 8 seconds, and Ctrl+Z works later too, from one history that holds edits and Applies (guidelines rule 2, "recover instead of confirm"; NN/g on confirmation dialogs [S27]). No dialog: Apply can be undone.
- **During a service Screens is locked.** The banner says so and offers Unlock outputs; after Apply the page locks again (guidelines, "Output settings are locked during a service"; ia.md "Never one click away"). While locked the editors stay open for looking: previews, samples, overlays and selection work, and values stay readable (fields lose their strong edge instead of going grey).
- **Where a change applies is visible before Apply.** Each look and stage layout states its use in one sentence at the top ("Used by 6,483 slides in 636 presentations", "5,358 choose Lirik on the slide", "1,125 get it automatically: Lyrics"), says whether it is on air now ("On air now. Apply changes the screens at once, and Undo puts them back." or "Not on air. A change shows the next time a Lirik slide goes on air."), and lists the waiting changes in words under it ("Broadcast: Size 45 → 40", "Behind lyric text: Softened background"). The navigation shows each look's count and a blue dot on looks with waiting changes (owner's streamline principle: show where a change applies before it is applied).
- **Changing a look once beats changing slides.** The look editor is where styles live; the canvas editor points there whenever a look restyles the slide ("On Broadcast the look Ayat restyles this text. Change it in the look, for every slide at once." with Open the look), and it offers to repeat a change on slides that share the same box instead of asking the operator to do it slide by slide.
- **Before and after.** The preview has "On air now | With changes"; Backslash (\\) flips it, as in Lightroom's Develop module [E6].
- **Samples are real slides, worst cases included.** Lirik previews step through Besar Setia-Mu (←/→ buttons) and offer "Longest line" (Bagi dia, 225 characters in one line) and "Most lines" (MENGIKUT YSUS KEPUTUSANKU, 10 lines). Ayat shows Lukas 2:11; Pengumuman and Khotbah show picture slides.

### The canvas

One canvas widget serves all three editors: the look's styled boxes, stage layout elements and slide elements.

- **Coordinates are slide pixels** (1920 × 1080 for audience screens, the layout's size for stage layouts); the frame scales to its pane, and every number the operator sees or types is in slide pixels. Pictures of outputs keep 0 radius (design-system, radii).
- **Overlays:** the EBU R 95 graphics-safe area, 5 % on each side (96 × 54 px at 1080p) [S41], the same rule the pre-service check uses (`core/src/check.rs`, `SAFE`); the LED mask as its real picture on BG Only and as a dotted "50 %" line on the LED wall, Screen and BG Only canvases. Both on by default, switchable, and lines stay 1–2 screen pixels wide at any zoom.
- **Selection:** a 2 px accent frame with a 1 px black edge and eight 12 px square handles, so it shows on any picture (the same idea as the Windows high-visibility focus visual [S9]); a tag under the frame gives x, y, w, h. A turned shape has a turned frame, and a handle pulls along the shape while the opposite edge stays in place. Accent blue means selection here as everywhere (design-system, semantic colours); red and green never appear on a canvas because they mean on air and next.
- **Snapping and guides:** while moving or resizing, edges and centres snap within 6 screen pixels to the frame's edges and centre, the safe area and other elements' edges and centres; a 1 px accent guide with a black edge shows each snap. A turned shape snaps and aligns by the upright box around it, and does not snap while it is resized. Holding Alt while dragging turns snapping off, as in PowerPoint [E1]; PowerPoint's smart guides are the model for the guides [E2].
- **Keyboard:** each element is a tab stop (Tab and Shift+Tab move between them, then on to the panel, so focus never gets trapped, WCAG 2.1.2); arrows move the focused element 1 px, Shift+arrows 10 px, the common nudge steps of Apple Motion, Keynote and Figma [E3]; Ctrl+arrows resize by 1 px and Ctrl+Shift+arrows by 10 px (our choice: no common standard was found); Alt+A, Alt+H, Alt+D align left, centre across, right and Alt+W, Alt+V, Alt+S top, centre down, bottom, as in Figma for Windows [E4]; Ctrl+] and Ctrl+[ bring forward and send backward; Delete removes (with Undo); Esc leaves the element and focuses the canvas. Aligning to the left, right, top or bottom on an audience canvas aligns to the safe area, not to the frame edge, because text at the frame edge gets cut. Every number is also a field (X, Y, W, H), so nothing needs a mouse (guidelines, "every action has a key or a keyboard path").
- **No motion on the canvas** (guidelines rule 7): guides, frames and moved boxes change on the next frame. Only the Add menu opens with the 150 ms menu motion, and reduced motion sets it to 0.
- **Text on the canvas is drawn as the renderer draws it:** fixed size, shrink to fit or grow and shrink (`TextScale`), outline as an outer stroke, capitals as the model's `all_caps`.

## 1. Look editor (Screens, Looks)

Where: Screens (Ctrl+4) gets a navigation pane (248 epx) with Outputs, Looks and Stage layouts; each entry shows its use count and a LIVE tag for the look or stage layout on air. Archived looks (Lirik 1, Kinetic) sit in a closed "Archived (2)" group. The editor is the rest of the page: header, then two columns (rows 1fr, preview 640 epx).

**Header:** "Look" and the name (Rename turns it into a field; Enter confirms, Esc cancels; "There is already a look named …" refuses a duplicate), the LIVE tag when on air, and on the right the Apply bar: "2 changes wait for Apply." [Discard changes] [Apply Ctrl+Enter].

**Usage block** (always first, see above).

**Screen rows**, grouped the way the church talks about the outputs:

| Group | Rows | Notes |
| --- | --- | --- |
| Layar jemaat · LED wall ("vMix keys Screen over BG Only") | Screen (NDI “VMix”, text keyed over BG Only), BG Only (NDI “BG Only”, background and LED masks) | Choosing the group shows the LED wall preview, the two outputs as vMix composes them. |
| Broadcast · lower third ("YouTube, through vMix and OBS") | Broadcast (NDI “NDI 1”, keyed over the camera) | Restyled by the look's theme slide. |
| Layar stage | Stage Screen (projector 1024 × 768); Multiview (not sent, keeps its own layout) | Shows the stage layout with the same name and the kind it is automatic for, with Edit stage layout. Tanpa Siaran has none: "The stage keeps the layout for the slide's kind." |

Each row: a 160 epx live thumbnail (button: selects the row for the preview), the name and destination, six layer switches as chips (Slides, Background, Props, Messages, Announcements, Live video: the model's `ScreenLook` fields), and one line about text:
- Screen: "Text: As each slide is designed | One style from the look" with "6,483 slides use 59 text styles in 85 places today." (decision E1).
- A restyled screen: "Restyled by the look: Gill Sans MT Bold 45, capitals, outline 4".
- A screen without slides: "No slides on this screen".

Chips are toggle buttons with `role="switch"`; on = accent fill, black text and a check (design-system, component states), so state never rests on colour alone (guidelines rule 8).

**Look options** (below the rows, as today): Behind lyric text (As the slide draws it | Softened background), Text comes in (With the slide's transition | Fade | Rise), Background when the look comes on (None | Christmas Night | Calm Blue | Warm Dawn).

**Preview column:** "Preview · Broadcast" and "Nothing here reaches the screens until Apply.", the canvas, then On air now | With changes, Safe area, LED mask (Off, VIGNETE 1, VIGNETE 2), then the sample picker and stepper. For a restyled screen the canvas is editable (the look's boxes, not the slide's) and the **style panel** follows:

- Element switcher when the theme has several (Ayat: Band picture | Reference | Verse).
- Text: Font (installed fonts; a missing one is marked "not on this PC" in the list and gets a warning triangle with "Not on this PC: the text shows in another font."), Size (px at 1080p), Capitals, Colour (four swatches from the church's data plus a hex field), Outline (px, 0 = none), Band (None | Soft | Solid; Solid adds Opacity), Position (X, Y, W, H) with Lower third, Centre and Top presets.
- Picture: File, Replace…, Remove, Position.
- **Line fit** under the fields: "83 of the 6,336 Lirik slides with text need more lines than this box holds: their text runs past it. 72 more have a line that wraps to the next line." or "Every Lirik slide fits.", then "3 lines fit". The numbers change as you type a size or drag a handle. The core computes them with the real font over every slide of the look, the measurement Check playlist already does for the lower third; the prototype estimates from line lengths (0.62 em per bold capital) and says so.

**Bands.** "Band" is the lower third's own setting per screen: None (outline only, today's Lirik), Soft (the scrim band the visuals branch draws, contrast 2.61 → 9.08 on the lower third), Solid (a box hugging the lines, colour and opacity). It is separate from "Behind lyric text", which softens the LED wall's background (decision E3).

**Apply** while the look is on air changes the screens at once, then Undo; while it is not, it shows the next time a slide uses the look. Apply locks Screens again during a service.

## 2. Stage layout editor (Screens, Stage layouts)

Same page, same Apply. The navigation lists Lirik, Ayat, Pengumuman, Khotbah, Multiview with the number of slides each is automatic for (Lyrics 6,291, Scripture 1,313, Announcement 921, Sermon 6,760; Multiview "·").

- **Usage line:** "The stage screen shows it automatically for Sermon: 6,760 slides." and "On the stage screen now. Apply changes it at once, and Undo puts it back." or "Not on the stage screen now…".
- **Toolbar:** Add (Current slide text, Next slide text, Current slide picture, Next slide picture, Timer: P&W / Khotbah / Worship Start / VIONA, Clock, Stage message, Output: Screen, Label), the six align buttons, Bring forward, Send backward, Delete, then "Seen on: Stage Screen · 1024 × 768 | Layout · 1920 × 1080", Safe area and Sample message.
- **Canvas:** the layout as the projector shows it by default ("On the 4:3 projector, boxes keep 53 % of their width and 71 % of their height; text keeps 53 % of its size."), with live samples: the song's current line in white and the next in yellow (Lirik), Lukas 2:11 and 2:14 (Ayat), the deck's current and next slide pictures, the Khotbah timer 40:00, the clock 16.10 in the PC's format, and "Ulangi chorus" as the sample message. Slide pictures and output pictures keep their aspect inside their box, as the core fits them.
- **Elements list** (side, front first, `role="listbox"`): icon and name per element ("Timer: Khotbah", "Label: Next Slide"); ↑/↓ moves the selection, Alt+↑/↓ the order.
- **Properties:** Shows (the link), label text for labels, Font (with the missing-font warning), Size with "On the projector: 64 px", Colour, Align, Vertical, Fit (Shrink and grow to fit | Shrink to fit | Fixed size), Position.
- **Stale links:** Pengumuman's single element pointed at a deleted output; it now shows Screen (`stage.fallback_screen`) and the panel says "Shows Screen. The imported layout named an output this computer does not have."

## 3. Slide canvas (Edit)

Where: Edit (Ctrl+3, or Ctrl+E on an item). A presentation whose slides are pictures with positioned text boxes opens the canvas; songs and readings keep the lyric text editor (ia.md, Edit). It is for small fixes and simple slides, not for design: no shapes, no effects, no layers panel, no rulers, no zoom.

- **Left (184 epx):** the presentation's name and library, slide thumbnails as listbox options, "Saved as you go" (no Save button, as in Edit and Plan).
- **Toolbar:** Text (T), Picture (P), the six align buttons, Bring forward, Send backward, Delete, Safe area, LED mask. T and P work only while the canvas has focus (WCAG 2.1.4).
- **Canvas:** the slide at 1920 × 1080 with the shared overlays, snapping and keys. Enter on a text box edits its text in place; Esc stops. The status bar says "Typing in the text box. Esc gives the keys back to the canvas." (guidelines, "the status bar always says where keys go").
- **On the screens with {look}:** three live thumbnails, LED wall, Broadcast and BG Only, drawn with the slide's look. For Penyalaan Lilin (look Ayat) the Broadcast thumbnail shows the text inside the Ayat graphic band, and the line under it points to the look.
- **Right (360 epx):** "Slide 1 of 2", the look line ("Ayat, chosen on this slide", "Automatic for Lyrics: Lirik", Use the automatic look), then the selected element's properties: a text field with the whole text, Font, Size, Capitals, Colour, Outline, Align, Vertical, Position; or for a picture File, Replace…, Opacity, Position. Warnings below: "Text reaches {px} px past the safe area. Its edge may be cut on some screens." (the wording of Plan's check) and "Part of this text sits where VIGNETE 1 darkens the LED wall." only when that is true for the slide's look (a mask on BG Only darkens text on the wall only when Screen shows no slides, because vMix keys Screen over BG Only).
- **Same change on similar slides:** after a style or position change, "The other slide in Penyalaan Lilin has the same text box." with "Same change there" applies the change to every slide of the presentation whose box had the same place and style (one Undo).
- **Spelling:** the text field passes the core's spelling net like every other input (docs/text/spelling.md): finished words corrected with a dotted underline and the status line with Undo.
- **On air:** "This slide is on air. Changes reach the screens when you finish them: each finished word, each drop, or 1 second after the last nudge." A drag never reaches the LED wall half way (decision E5, extending decision 10).

## Keys

| Keys | Action | Where |
| --- | --- | --- |
| Ctrl+Enter | Apply every waiting change | Screens |
| Ctrl+Z / Ctrl+Y | Undo / redo edits and Applies | editors |
| \\ | Flip the preview between on air now and with changes | look editor |
| Tab / Shift+Tab | next / previous element, then the panel | canvas |
| ← → ↑ ↓ | move 1 px; with Shift 10 px | canvas element |
| Ctrl+arrows | resize 1 px; with Shift 10 px | canvas element |
| Alt+A / Alt+H / Alt+D | align left / centre across / right | canvas element |
| Alt+W / Alt+V / Alt+S | align top / centre down / bottom | canvas element |
| Ctrl+] / Ctrl+[ | bring forward / send backward | canvas element |
| Delete | remove the element (Undo brings it back) | canvas element |
| Enter / Esc | edit the text / stop; Esc on an element focuses the canvas | slide canvas |
| T / P | add a text box / a picture | slide canvas, canvas focused |
| ↑ ↓, Alt+↑ ↓ | select / reorder in the elements list | stage editor |
| Alt while dragging | no snapping | canvas |
| F1–F6 | clear the screens, as everywhere | everywhere |

## Adaptive

Checked in the prototype at 1920 × 1032 (wide) and 1093 × 566 (1366 × 768 at 125 %, compact and short): no pane scrolls sideways and no target is smaller than 24 × 24 epx.

| | wide, standard | compact |
| --- | --- | --- |
| Screens navigation | 248 epx | 196 epx |
| Look editor | rows · preview 640 (520 standard) | rows · preview 380; chips wrap |
| Stage editor | canvas · side 360 | canvas · side 290 |
| Slide canvas | slides 184 · canvas · properties 360 | slides 120 · canvas · properties 300 |

Columns scroll on their own in short windows; editors are used before a service, so the "nothing scrolls during a service" rule of Show does not apply here, but the canvas and the Apply bar always stay in view.

## What the core must provide

1. **Draft previews:** render a look or stage layout that is not applied, for a given slide, into a preview target (the `SetPreviews` path with a draft object instead of an output), so the editor never touches an output.
2. **Usage:** per look, slides that choose it, slides that get it automatically per kind, and presentations; per stage layout, slides per kind. One request, counted from the library (the prototype's numbers come from the same rule).
3. **Line fit:** for a draft theme box, the number of the look's slides whose text runs past it and the number that wrap a line, measured with the real fonts (the lower-third measurement in `core/src/check.rs`).
4. **Editable themes:** `LookInfo` carries the theme slide per screen (text boxes and pictures), not only `themed`; a new `ScreenLook.band` (none, soft, solid with colour and opacity); a theme can be added to Screen ("One style from the look").
5. **EditStageLayout:** the whole layout (size, background, elements with rect, link and text style), on air at Apply, undoable like `EditLook`.
6. **Slide edits:** element changes on a slide (rect, text style, text, picture path, order, add, remove) with revisions, through the spelling net for text, applied live per finished gesture when the slide is on air.
7. **Fonts on this PC:** the list of installed and embedded fonts, so editors can flag a missing one before Sunday.
8. **One history:** Apply and its Undo in the cue engine's undo, so Ctrl+Z after Apply restores the previous look on air.

## Build notes for Flutter

- Reuse: `MpButton`, `Segmented`, `FieldRow`, `CommitField`, `MpTooltip`, the `Monitor` and shared-memory preview texture, `MpTheme` tokens.
- New: `EditCanvas` (a `Stack` in slide pixels inside a `FittedBox`, elements as `Focus` widgets with `Shortcuts` for nudge, resize and align; guides and frame in a `CustomPainter` with stroke widths divided by the scale), `LayerChip` (switch semantics), `UsageBlock`, `SamplePicker`.
- Golden tests per editor and layout class; widget tests that repeat the prototype's behaviour checks: a locked chip changes nothing, Ctrl+Enter applies and locks again, Ctrl+Z restores the applied look, arrows move 1 and 10 px and Ctrl+arrows resize, focus stays on the moved element, Tab moves to the next element, Alt+H centres, Delete and Ctrl+Z bring the box back with its selection, "Same change there" reaches the other slide.

## Built (2026-12-11, branch editors)

- **Flutter:** `ui/lib/editors/` (canvas, look editor, stage layout editor, slide canvas, drafts and history, layout constants in `layout.dart` for the coming shared grid); Screens (`ui/lib/screens/screens_screen.dart`) has the navigation pane and one Apply bar; Edit opens the slide canvas for designed slides. Keys are in `ui/lib/show/keys.dart` and shown in tooltips, not on buttons.
- **Core and API:** `ScreenLook.band` (drawn: Soft is the renderer's scrim, Solid a box around the laid-out lines), themes in `LookInfo` and `EditLook`, `EditStageLayout`, `PresentationOp.set_slide_elements` (through the spelling net, with a revision), `GetUsage` (counts per look and kind, styles and places, samples, the library's fonts with whether this computer has them, the LED masks measured from the props' pictures) and `FitText` (line fit with the real fonts) on an editors thread (`core/src/editors.rs`). An Apply redraws only the outputs whose picture changed and the core prints the frames skipped in the second after it.
- **Cutover:** E1, E2, E3, E4 and E6 are steps of the cutover pass with a record and `--undo` (`engine/src/cutover.rs`).

Where the build follows the prototype rather than this spec, or the lead's later rules:

- One history in the editors (the prototype's `remember`/`undo`), not in the cue engine: Undo after Apply sends the looks and stage layouts as they were, and the changes wait for Apply again.
- "Same change there" offers every other slide with a text box at the same place in the drawing order (the prototype); the church's decks move their boxes a few pixels from slide to slide, so "same place and style" would miss them.
- Selection frames, guides, chips and segment-like selections use white and raised fills, not the accent blue; no key caps on buttons; quiet dashes for empty states (the app's layout rework, 2026-12-11).
- Rows are grouped by what each output does, not by the church's names: Layar jemaat (with "Screen keyed over BG Only" when one output is keyed over a background-only one), Lower third, Layar stage.

Not built yet: draft pictures drawn by the core offscreen (the canvases draw the elements in Flutter, as the prototype does, with a stand-in for moving backgrounds); the LED mask picture itself on BG Only (the half-dark line is drawn); the dotted underline of a correction inside the canvas's text field.

## Sources

Sources S1–S62 are in [guidelines.md](guidelines.md#sources); S41 is EBU R 95. Added here, read 2026-12-11:

| Id | Source | What we took |
| --- | --- | --- |
| E1 | Microsoft Support, Work with gridlines and use snap-to-grid in PowerPoint https://support.microsoft.com/en-us/office/work-with-gridlines-and-use-snap-to-grid-in-powerpoint-84ed7394-5b37-4326-b13d-60fbc845e096 | Hold Alt while dragging to override snapping. |
| E2 | Microsoft Support, Guides for arranging things on a slide https://support.microsoft.com/en-US/PowerPoint/training/guides-for-arranging-things-on-a-slide | Smart guides appear while objects align with each other and the slide. |
| E3 | Apple, Motion user manual, keyboard shortcuts https://help.apple.com/motion/mac/5.0/help/English/en/motion/usermanual/chapter_C_section_16.html ; Figma forum, nudge amounts https://forum.figma.com/ask-the-community-7/shift-arrows-no-longer-work-to-nudge-17434 | Arrow keys nudge 1 px, Shift+arrow 10 px. |
| E4 | Noble Desktop, Figma shortcuts for Windows https://www.nobledesktop.com/shortcuts/figma/pc | Alt+A, Alt+D, Alt+W, Alt+S align left, right, top, bottom; Alt+H and Alt+V centre. |
| E5 | Renewed Vision, Keyboard shortcuts in ProPresenter https://support.renewedvision.com/hc/en-us/articles/360042123293 | No nudge or align keys are documented for ProPresenter's editor, so the team has no existing habit to keep there. |
| E6 | Fstoppers, Simple Lightroom trick: before/after preview key https://fstoppers.com/originals/simple-lightroom-trick-beforeafter-preview-key-344164 | Backslash toggles before and after in Lightroom's Develop module. |
