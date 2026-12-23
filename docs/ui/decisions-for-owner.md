# Decisions for the owner

The owner answered on 2026-12-11. Nine decisions are made; one is open. The six editor decisions (looks, stage layouts, slide canvas) were approved as recommended the same evening: see [Editors: decided](#editors-decided). This page keeps the reasoning behind each decision so it can be checked later. Try them in the prototype: open prototype/index.html and use the black bar at the top.

## Decided

| # | Decision | Owner's answer | What changed in the design |
| --- | --- | --- | --- |
| 1 | Design system | **A, our own**, with Fluent behaviour where the app touches Windows | design-system.md specifies A; B and C stay only as the record below and as a switch in the prototype |
| 2 | What a click on a slide does | **Goes live** (ProPresenter); "click cues" stays a per-operator setting | default in Settings, Show behaviour |
| 3 | Interface language | **English default**, Indonesian complete | English preselected in First run; stage message presets stay Indonesian, for the stage team |
| 4 | Light theme | **No**: dark plus Windows High Contrast | Plan and Edit kept usable on a laptop in a lit room without a light theme ([adaptive.md](adaptive.md#plan-and-edit-on-a-laptop-in-a-lit-room)) |
| 5 | Keys | **ProPresenter's keys**: F1–F6 clears, arrows; help on `?`, pane cycling on Ctrl+F6; all remappable | Settings, Keys |
| 6 | What Clear all (F1) clears | **Every layer including audio**, undoable with Ctrl+Z | the audio area and its Undo ([ia.md](ia.md#audio)) |
| 7 | vMix tally and NDI receivers | **Shown** on the output monitors | labels show "vMix PGM/PVW"; when tally is unknown they show the receiver count; "No receiver" with an amber triangle ([adaptive.md](adaptive.md#outputs-are-data-not-layout)) |
| 9 | Group jump letters | **On by default**, remappable and switchable off | Settings, Show behaviour |
| 10 | Edits to the song on air | **ProPresenter behaviour**: changes reach the screens as the operator types; no "Apply to air" | staging removed. Recommended safeguard, built into the prototype: the slide on air updates per finished word or after a 1-second pause, never mid-word (typical typing is 30–60 words a minute, so a 1-second pause means typing has stopped) |

Other answers from the same day:

- **Universal installation** (new requirement): any screen from a 1366×768 laptop at 125 % to 4K at 200 %, other outputs, other audio devices, no ProPresenter. Designed in [adaptive.md](adaptive.md) and [setup-and-settings.md](setup-and-settings.md).
- **API token** required for network clients, not for programs on the same computer: shown masked in Settings, Remote control, and in First run.
- **Sound in services** goes to the Radial USB Pro (configurable): the Show workspace gained an audio area with the track, video sound and a level meter.
- **One operator per service; no Stream Deck today** (the API mapping stays); **songs called on the spot are rare** (search stays in Show via Ctrl+K, not prominent); **nobody prepares at home yet** (noted as a future item: library sync and conflicts).
- **No phone or tablet access** for anyone.
- **Stage messages:** only one saved message exists in their ProPresenter data (a reminder about the intercessory and offering prayers), so presets were researched: [copy.md](copy.md#stage-messages).

### The record behind decision 1

| | A. Own system on Flutter's widgets layer, Windows behaviour borrowed from Fluent | B. Fluent 2 as is (`fluent_ui` package) | C. Material 3 / M3 Expressive (Flutter's own widgets) | D. shadcn-style kits (`forui`, `shadcn_ui`) | E. Apple Liquid Glass (macOS 26) |
| --- | --- | --- | --- | --- | --- |
| Flutter support today | Flutter's widgets layer; the Flutter team now positions it as the base for other design languages after moving Material and Cupertino into separate packages (Aug 2026) | 4.18.1, published late Nov 2026, 3.2k likes, unofficial, **one active maintainer**; Mica and Acrylic need a second plugin | `material_ui` 1.0 (Flutter 3.47), framework copy deprecated in 3.50. **No official M3 Expressive widgets**; community packages only | pre-1.0: forui 0.28.1 (~50 widgets), shadcn_ui 0.61.2 (~41, no data table, no command palette); breaking changes between minor versions | none; translucency would need backdrop blur on every frame |
| Program/preview and tally meaning | designed for it | has to be added; follows the user's Windows accent colour, so a red accent would look like "live" | has to be added; tonal palettes tint the neutrals around previews | has to be added | has to be added; content shows through chrome, which fights contrast on live previews |
| Fits a full service on one 1080p screen | yes (prototype A) | yes, slightly looser (40 px rows) | **no**: 40–48 px controls push the sermon timer off screen and cut look names (prototype C) | yes | n/a |
| Dark-booth contrast targets (52 pairs) | **all pass** | 14 misses (secondary text Lc 72–74, disabled Lc 19–26) | 27 misses (body text Lc 85–89, secondary Lc 65–72) | depends on our tokens | legibility complaints, Reduce Transparency as workaround |
| Windows 11 feel | title bar, snap layouts, focus visual, type ramp, radii, motion curves taken from Fluent | native look | Android look on a Windows PC | web/SaaS look | foreign on Windows |
| Motion | short, Windows curves, none in the live path | Windows curves | 300–500 ms emphasized; Expressive adds springs and shape morphing for "emotion" | short | animated refraction |
| Long-term risk | we own every component (about 24) | bus factor 1 on the package; tied to Microsoft's next visual change | Google's direction (Expressive) moves toward expressive mobile design | version churn | Apple-only; criticised and little changed by mid-2026 |
| Likely to look dated in 3–5 years | low: neutral, typographic, content-first; tokens make a refresh one file | follows Windows | Expressive shapes and tints date fast | shadcn is the default look of AI-generated apps in 2025–26; reads generic already | glass effects date fastest |

How the professional tools in this space do it: ProPresenter, vMix, Resolume, DaVinci Resolve and Ableton Live each have their own visual language rather than an OS design system. Linear's 2026 redesign moved toward a calmer interface: fewer and smaller icons, softer borders, less decorative colour. "Modern" in these tools is behaviour (instant response, keyboard-first, a command palette, quiet status) more than surface effects. Option A takes those ideas and leaves the surface effects out.

**Recommendation: A, our own system**, with Fluent's rules wherever the app touches Windows: title bar and caption buttons, snap layouts, the high-visibility focus visual, keyboard accelerator conventions, Segoe UI Variable and the Windows type ramp, 4/8 px radii, Windows motion curves, High Contrast and text scaling.

Honest downsides of A:

- We build and test about 24 components ourselves (buttons, fields, lists, menus, dialogs, tiles, monitors, timers, palette, splitter, title bar). Estimate: two to three weeks of focused work with golden tests, then upkeep.
- Accessibility is our job on each component: Semantics labels, focus order, Narrator and NVDA testing on the church PC. A package would give some of this for free (B and C do; D partly).
- No ready-made date pickers or data tables. We hardly need them; if we do, `material_ui` can be used for one screen without adopting its look.
- Consistency depends on discipline. The tokens file, the contrast script and golden tests are what keep it.

## Editors: decided

From the design of the look editor, the stage layout editor and the slide canvas ([editors.md](editors.md)). Counts come from the church library with the cutover's names. The owner approved all six as recommended on 2026-12-11.

| # | Decision | Owner's answer (2026-12-11) | Where it is built |
| --- | --- | --- | --- |
| E1 | Lyrics on Layar jemaat | **One style from the look** for Lirik: Gill Sans MT Bold 60, capitals, white, an 85 % black band around the lines | the cutover pass sets it once, with a record and `--undo`; the look editor changes it |
| E2 | Per-slide look choices that repeat the automatic one | **Remove the 10,855, keep the 778** | the cutover pass, with a record and `--undo` |
| E3 | Band behind the Broadcast lower third | **Soft** for Lirik | the cutover pass sets it once; the look editor's Band field |
| E4 | Stage layouts on the 4:3 projector | **Convert Lirik, Ayat, Pengumuman and Khotbah once to 1024 × 768**; Multiview stays 16:9 | the cutover pass, with a record and `--undo` |
| E5 | Editing a designed slide that is on air | **The same rule for every change on the canvas**: each finished word, each drop, or 1 second after the last nudge | the slide canvas |
| E6 | A font for the stage layouts | **Segoe UI Variable** replaces Helvetica Neue in the Khotbah and Multiview stage layouts | the cutover pass, with a record and `--undo` |

The reasoning shown to the owner follows.

### E1. Lyrics on Layar jemaat: each slide's design, or one style from the look

Today the 6,483 slides that use Lirik carry 59 text styles in 85 places: Gill Sans MT Bold 60 on 2,426 slides, Gill Sans MT Bold 50 on 1,998, Open Sans Bold 65 on 730, and others. Most songs draw an 85 % black box behind the text; some draw a black bar per line. A size or place change today means editing slides.

- **As each slide is designed:** as in ProPresenter. Every song keeps its own look on the LED wall.
- **One style from the look:** the Lirik look sets font, size, place and band for Screen once; the slides' own sizes and boxes no longer matter there. A change in the look reaches every song at Apply, with Undo.

**Recommendation: one style from the look for Lirik**, starting from the most common style (Gill Sans MT Bold 60, capitals, white, an 85 % black band around the lines). The other looks stay as designed until you choose otherwise. Try it in the prototype: Look, Lirik, Screen row, "One style from the look".

### E2. Per-slide look choices that repeat the automatic one

11,633 slides choose a look themselves. 10,855 of them choose the look their kind gets anyway; 778 choose another one (273 scripture slides choose Lirik, 188 song slides choose Ayat, 113 scripture slides choose Tanpa Siaran, 108 picture slides choose Lirik, and smaller groups).

**Recommendation: remove the 10,855 at the cutover, keep the 778.** Removal comes with a record and an undo, as for the stage layout actions. Nothing changes on the screens, except that a look you pick by hand then holds through the item instead of being overridden by those slides. The 778 get a list in Plan so someone can check whether each is deliberate.

### E3. The band behind the lyrics lower third on Broadcast

Today the YouTube lower third is white capitals with a 4 px black outline and no band.

- **None:** as today.
- **Soft:** a dark band that fades at its top edge and runs to the bottom of the picture (the visuals work measured the text's contrast over the camera at 2.61:1 without it and 9.08:1 with it).
- **Solid:** a box around the lines, colour and opacity set in the look.

**Recommendation: Soft for Lirik.** It keeps the lines readable over a bright camera picture without a hard box over the preacher.

### E4. Stage layouts on the 4:3 projector

The four stage layouts are 1920 × 1080; the stage projector is 1024 × 768, so boxes keep 53 % of their width and 71 % of their height and text keeps 53 % of its size. A size of 100 in the layout is 53 px on the projector.

- **Keep 16:9:** the editor shows the projector's picture, and each size field says what the projector shows ("On the projector: 53 px").
- **Convert once to 1024 × 768:** each element stays where it appears today and keeps its size on the projector; from then on what you place and type is what the band sees. Undo at any time.

**Recommendation: convert Lirik, Ayat, Pengumuman and Khotbah once at the cutover.** Multiview is not sent to any screen and stays 16:9.

### E5. Editing a designed slide that is on air

Decision 10 sends typing on air per finished word. The slide canvas also moves and resizes boxes.

**Recommendation: the same rule for every change on the canvas.** A change reaches the screens when it is finished: each finished word, each drop of a dragged box, or 1 second after the last arrow-key nudge. A box never slides across the LED wall during a drag.

### E6. A font for the stage layouts that the PC has

The Khotbah and Multiview stage layouts use Helvetica Neue, which is not on the church PC (its font list, read 2026-12-11), so the stage shows those labels, the clock and the timer in a stand-in font.

- **Segoe UI Variable:** on every Windows 11 PC.
- **Open Sans:** what the Lirik stage layout uses; installed on the church PC for this user only.

**Recommendation: Segoe UI Variable**, so the stage looks the same on any computer myPresenter is installed on.

## Open

### 8. Practice mode

Run a whole playlist with the outputs held, so a new volunteer can practise on the real machine during the week without touching vMix. Recommendation: yes, after the first services. Needs core support (a show that drives the operator UI's monitors but not the outputs).

## Questions answered

Answered by the owner on 2026-12-11:

1. **The church PC's monitor sizes and Windows scaling:** measured on the PC (audio check, 2026-12-11): the operator monitor is an LG 21.7" at 1920 × 1080, beside an HP N223v 21.7" at 1920 × 1080; the LED processor HD_VP820 takes 1924 × 1080 and the stage projector, an EPSON, 1024 × 768. All run at 100 % scaling. The operator monitor is "wide, tall" (1920 × 1032 epx maximized).
2. **Stage message presets:** OK as proposed ([copy.md](copy.md#stage-messages)).
3. **Remote control default:** "this computer only", as proposed.
