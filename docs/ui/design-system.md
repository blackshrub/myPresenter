# myPresenter design system

Tokens with values, the reasoning behind each, and measured contrast for every text/background pair. The prototype's [tokens.css](prototype/tokens.css) holds the same values; [tools/check-tokens.mjs](tools/check-tokens.mjs) reads that file and recomputes every number in the contrast section (`node docs/ui/tools/check-tokens.mjs --md`; exit code 1 if direction A misses a target). The rules behind these choices, with sources, are in [guidelines.md](guidelines.md).

This document specifies **direction A, our own system, decided by the owner on 2026-12-11**, with Fluent's behaviour wherever the app touches Windows. Directions B (Fluent 2 as is) and C (Material 3 as is) stay in the prototype and at the end of this page only as the record of why A was chosen ([decisions-for-owner.md](decisions-for-owner.md)).

How the layout adapts to other screens, Windows scaling, text size and output setups is in [adaptive.md](adaptive.md); this page gives the values at 100 % text on the church's 1920×1080 monitor.

## How the tokens are organised

Three layers, the same in Flutter and in the prototype:

1. **Primitives**: raw values (a grey step, a duration).
2. **Semantic tokens**: what a value is for (`bg-panel`, `text-2`, `live`, `dur-menu`). Components use only these.
3. **Component tokens**: where a component needs its own value (tile frame offset, timer readout size), defined from semantic tokens.

In Flutter, one `MpTheme` `InheritedWidget` (or a `ThemeExtension` if the Material package stays in the build) carries the semantic tokens; a generated `tokens.dart` holds the values. Components read `MpTheme.of(context)` and never hard-code a colour, size or duration.

## Spacing

4 px grid. Windows uses the same steps for gutters (8, 12, 16 epx) and Fluent's spacing tokens run 2–32 px [S4][S10].

| Token | px | Used for |
| --- | ---: | --- |
| `s-1` | 2 | gap between segments of a segmented control |
| `s0` | 4 | icon to label inside chips; gap between clear buttons |
| `s1` | 8 | icon to label in buttons; gap between related controls |
| `s2` | 12 | pane padding (sides of the air column); gap between tiles across |
| `s3` | 16 | pane padding; gap between tile rows; surface edge to text |
| `s4` | 24 | dialog padding; between groups in a pane |
| `s5` | 32 | page margins in Screens |
| `s6` | 48 | reserved (empty states) |

Rule: the gap between groups is at least twice the gap inside a group (law of proximity).

## Layout grid (layout v2, owner 2026-12-11)

One grid for every screen of Live and Edit: three fixed columns and four fixed rows. Every panel starts with the same 40 px header (`RegionHeader`), every edge between regions is `stroke-region`, and spacing is in steps of 8.

| Region | 1920 × 1032 | 1366 × 768 | Holds |
| --- | --- | --- | --- |
| Left rail | 288 px | 232 px | the **Live / Edit** tabs (equal halves, F12) over the rundown by segment (Live) or Edit's rail (rundowns, templates, display presets, outputs, archive) |
| Centre | flexible | flexible | the item on air or picked, shaped by its kind (slide grid, media card, video line), the strip's tool drawer under it; Edit's storyboard |
| Right rail | 480 px | 384 px | the multiview of Layar jemaat, Broadcast and Layar stage (Live); the small On air picture and the inspector (Edit) |
| Title bar | 48 px | 48 px | tabs, search field (Ctrl+K), clock, health, Help, Settings |
| Service map | 40 px | 40 px | the rundown's name; segments with done marks and progress; "Service N today" and Start again |
| Panel headers | 40 px | 40 px | title, one quiet fact, the panel's few controls |
| Footer | 56 px | 56 px | where the keys go and the last note with Undo; the service strip (Live) or the save line (Edit); the clears F1–F6 |

The rails are 288/480 from 1600 epx and 232/384 below (`LayoutClass.leftRail`, `rightRail`). Rows that stack a body line and a caption (rundown rows, strip parts, clears) grow by 36 px per step of Windows text size (`MpTheme.twoLines`); one-line rows grow by 20.

## Type

Windows uses **Segoe UI Variable**. The web client loads **Inter** from the same server as the app. Use the Text optical size for the interface and Display for item titles and timers. Segoe UI, system-ui and Noto Sans provide fallbacks [S1].

### Why these sizes for this monitor

The operator monitor is a 1920×1080 LG at 60–80 cm. Its diagonal is not recorded; for a 24-inch panel one pixel is 0.277 mm, for a 27-inch panel 0.311 mm. At 70 cm that is 1.36 or 1.53 arcminutes per pixel. APCA's size tables are written in CSS reference pixels of 1.278 arcminutes [S20], so at 100 % scaling one screen pixel here is 1.06–1.20 reference pixels at 70 cm and 0.93–1.05 at 80 cm. The APCA minimums therefore apply almost one to one, with a small margin on a 27-inch panel and none on a 24-inch panel at 80 cm. That is why body text stays at 14 px and nothing read during a service goes below 12 px. (The panel size is a question for the owner.)

| Token | Size / line | Weight | Optical size | Used for |
| --- | --- | --- | --- | --- |
| `caption` | 12 / 16 | 400 (600 for section labels) | Text | meta, counts, key caps, section labels |
| `tile` | 13 / 18 | 500 | Text | lyric text inside slide tiles (about 40 characters per line in a 272 px tile) |
| `body` | 14 / 20 | 400, 600 for emphasis | Text | lists, buttons, fields, messages |
| `subtitle` | 18 / 24 | 600 | Text | dialog titles, search field in the palette |
| `title` | 20 / 28 | 600 | Display | the current item's name above the slide grid |
| `readout` | 28 / 36 | 600, tabular figures | Display | timers |

- Every size and line height above is multiplied by the Windows text scale (100–225 %); control and row heights grow by 20 epx × (scale − 1) so text never clips. Rules and tests: [adaptive.md](adaptive.md#windows-text-size).
- Weights 400, 500 and 600 only. Windows: "Use Semibold instead of Bold"; italic excluded [S1].
- Tabular figures for every changing number.
- Tally tags (LIVE, NEXT) are 12 px, weight 700, uppercase, 0.04 em tracking: the single exception to sentence case and to the 600 cap, because they are signals rather than text.
- Flutter: request `fontFamily: 'Segoe UI Variable Text'` / `'Segoe UI Variable Display'` and check on the church PC that the named instances resolve; if they do not, use the variable family with `FontVariation('opsz', size)` and `FontVariation('wght', w)`. Flutter draws text with its own rasteriser rather than DirectWrite ClearType; check legibility at 100 % on the LG. Layout v2 keeps four sizes: 12 (captions), 14 (body and card text at 500), 16 (the Live / Edit tabs), 20 (timer readouts, tabular figures).

## Colour

The dark theme uses charcoal surfaces and off-white type. Reserve black for the actual video signal. The operator controls stay distinct from a black output. The palette changes only the controls and preview surrounds. Output pixels keep their original colours [S44][S45].

### Surfaces and strokes

| Token | Hex | Used for |
| --- | --- | --- |
| `bg-mat` | `#25272b` | behind monitors and inside slide pictures |
| `bg-base` | `#181a1d` | title bar, status bar, gutters between panes |
| `bg-panel` | `#202226` | panes |
| `bg-raised` | `#2b2e32` | tile captions, fields, list hover, banners |
| `bg-control` | `#34373d` | button at rest |
| `bg-control-hover` | `#3c4148` | button hover |
| `bg-control-press` | `#474d56` | button pressed |
| `stroke-subtle` | `#34383d` | dividers inside a pane |
| `stroke` | `#42474e` | pane and tile edges, chips |
| `stroke-strong` | `#9198a2` | boundaries that identify a control (fields, switches, Clear all): ≥ 3:1 |
| `stroke-region` | `#363a40` | the edges between the grid's regions (rails, title bar, service map, footer) |
| `select` | `#3c4249` | the chosen value or card: a grey fill, never blue (layout v2) |
| `select-stroke` | `#979faa` | the edge of the chosen value; preset cards add a check |

Elevation in a dark UI comes from lighter surfaces plus a 1 px stroke, as in Apple's base and elevated backgrounds and Windows' layering with contour [S5][S11]. Shadows are only for things that float (see below).

### Text

| Token | Hex | Rule |
| --- | --- | --- |
| `text-1` | `#f0f0f1` | Anything read during a service. Not pure white, to limit glare in a dark room. |
| `text-2` | `#dcdee2` | Secondary labels. Still ≥ Lc 75, so it can carry 12–14 px text. |
| `text-3` | `#b1b6bf` | Only non-essential text: hints, placeholders, key caps. |
| `text-4` | `#8b9099` | Disabled controls only. |

APCA explains the narrow gap between `text-1` and `text-2`: small text on dark needs Lc 75–90 [S20], so secondary text cannot be dim. Hierarchy comes from size, weight and position.

### Semantic colours

| Token | Hex | Meaning | Form it always takes |
| --- | --- | --- | --- |
| `live` | `#df3138` | On air: our program output | Filled tag with the word LIVE (`on-live` `#ffffff`); 3 px frame with a 2 px panel-coloured gap; red outline on the program monitor. |
| `next` | `#3fd2a4` | What Space sends next (preview, standby) | Filled tag with NEXT (`on-next` `#08130f`); 2 px frame with a 2 px gap. |
| `accent` | `#78b0ff` | Contextual actions and highlights | Reserve it for details such as lyric suggestions. Keep control edges neutral. |
| `warn` | `#f2b540` | Needs attention soon (timer in its last 2 minutes, a line that wraps on the lower third) | Triangle icon or tag with dark text (`on-warn` `#1a1300`). Never text colour. |
| `err` | `#ff6b66` | Something failed | Crossed-circle icon; message text stays `text-1`. Never a fill or a frame. |
| `ok` | `#d6d6d6` | System health at 100 %: myPresenter, vMix and OBS agree | The health gauge's check, neutral since layout v2 (green means next). Only problems get a colour. |

**The health gauge** (title bar, `ui/lib/health`) is data, as the meter is: its ring fills to the score, neutral (`ok`) at 100 %, `warn` with warnings, `err` with a critical finding, and the icon inside the ring says the same in shape (check, triangle, crossed circle) next to the percentage in `text-1`, so colour is never the only signal. `ok` is a yellow-green, apart from the teal `next` for every vision type (OKLab distance 0.115 or more) and from `err` (0.137 or more); against amber it relies on the icon shape for deuteranopes (0.037), as `next` / `err` does. It sits right of the clock, away from the LIVE chip.

Broadcast convention gives red to program and green to preview [S36]. The green is a light teal-green (OKLCH L 0.78, hue 168). Its lightness keeps it apart from the red for deuteranopes (OKLab distance 0.195; a darker green such as `#34c77b` drops to 0.146). Its teal hue keeps it apart from the amber warning: a yellower green of the same lightness (`#4ade80`) would sit 0.080 from amber for protanopes and 0.073 for deuteranopes, against 0.109 and 0.134 for ours.

Rules that keep colour from being the only signal (WCAG 1.4.1 [S17]):

- LIVE and NEXT always come with their words and with different frame thickness.
- Reserve solid red tags and frames for on-air content. Faults use red icons.
- Set `MpButton.destructive` for actions that can discard work or interrupt control. The trash icon already sets this style. Use a red label and icon on a dark surface. Keep disabled actions grey. Use the same style in menus and confirmations.
- Error text, warning text and success text are all `text-1`; only the icon is coloured.
- The selection blue never touches a slide frame, so blue and green (close for tritanopes, distance 0.054) never compete in one place.

**Audio meter.** Output level is data, so it gets its own neutral tokens rather than broadcast meter green and red (green means next and red means on air here):

| Token | Hex | Used for |
| --- | --- | --- |
| `meter` | `#b1b6bf` | level up to −6 dBFS |
| `meter-hot` | `#f2b540` | level above −6 dBFS, separated from `meter` by a 2 px gap in the track colour and a tick at −6 |
| `meter-track` | `#34373b` | the empty part of the bar |
| clip | `err` icon and the word "Clip" | latched until clicked |

**Group colours are user data.** The library's ProPresenter group colours (Verse `#0077cc`, Chorus `#cc0050`, Bridge `#7600cc`, Tag `#cc2929` …) appear as a small swatch beside the slide number and the part name. They never frame a tile, so the crimson of a chorus is never confused with a live frame.

### Measured contrast

Computed by `tools/check-tokens.mjs` from `prototype/tokens.css`. WCAG is the 2.2 contrast ratio; APCA is |Lc| from APCA-W3 0.0.98G-4g (our implementation matches the `apca-w3` package to the second decimal on nine test pairs). Targets: `text-1` WCAG 7:1 and Lc 90 (88 on hover fills and the selection tint, where no body text sits); `text-2` 7:1 and Lc 75; `text-3` 4.5:1 and Lc 45; `text-4` Lc 30 (WCAG exempts disabled text); text on fills 4.5:1 and Lc 60 (12 px bold tags); non-text 3:1 and Lc 15.

The operator palette passes all 58 contrast pairs. The selected label measures 8.92:1 and Lc 87.9. The token check covers the listed pairs. Verify the controls in their rendered states as well.

| Foreground | Background | WCAG | APCA Lc | Target | Result |
| --- | --- | ---: | ---: | --- | --- |
| text-1 | bg-mat | 13.14 | 94.8 | 7:1, Lc 90 | pass |
| text-1 | bg-base | 15.31 | 96.8 | 7:1, Lc 90 | pass |
| text-1 | bg-panel | 13.99 | 95.7 | 7:1, Lc 90 | pass |
| text-1 | bg-raised | 11.98 | 93.5 | 7:1, Lc 90 | pass |
| text-1 | bg-control | 10.48 | 91.1 | 7:1, Lc 88 | pass |
| text-1 | bg-control-hover | 9.03 | 88.1 | 7:1, Lc 88 | pass |
| text-2 | bg-mat | 11.11 | 83.3 | 7:1, Lc 75 | pass |
| text-2 | bg-base | 12.94 | 85.2 | 7:1, Lc 75 | pass |
| text-2 | bg-panel | 11.83 | 84.1 | 7:1, Lc 75 | pass |
| text-2 | bg-raised | 10.13 | 82.0 | 7:1, Lc 75 | pass |
| text-2 | bg-control | 8.86 | 79.6 | 7:1, Lc 75 | pass |
| text-2 | bg-control-hover | 7.64 | 76.6 | 7:1, Lc 75 | pass |
| text-3 | bg-mat | 7.35 | 59.4 | 4.5:1, Lc 45 | pass |
| text-3 | bg-base | 8.56 | 61.4 | 4.5:1, Lc 45 | pass |
| text-3 | bg-panel | 7.82 | 60.3 | 4.5:1, Lc 45 | pass |
| text-3 | bg-raised | 6.70 | 58.1 | 4.5:1, Lc 45 | pass |
| text-3 | bg-control | 5.86 | 55.7 | 4.5:1, Lc 45 | pass |
| text-3 | bg-control-hover | 5.05 | 52.7 | 4.5:1, Lc 45 | pass |
| text-1 | select | 8.92 | 87.9 | 7:1, Lc 87.5 | pass |
| text-4 | bg-mat | 4.66 | 39.2 | Lc 30 | pass |
| text-4 | bg-base | 5.44 | 41.1 | Lc 30 | pass |
| text-4 | bg-panel | 4.97 | 40.0 | Lc 30 | pass |
| text-4 | bg-raised | 4.25 | 37.8 | Lc 30 | pass |
| text-4 | bg-control | 3.72 | 35.5 | Lc 30 | pass |
| on-accent | accent | 9.45 | 60.4 | 4.5:1, Lc 60 | pass |
| on-live | live | 4.53 | 75.3 | 4.5:1, Lc 60 | pass |
| on-next | next | 9.88 | 67.0 | 4.5:1, Lc 60 | pass |
| on-warn | warn | 10.08 | 68.7 | 4.5:1, Lc 60 | pass |
| live | bg-mat | 3.30 | 28.6 | 3:1, Lc 15 | pass |
| live | bg-panel | 3.52 | 29.4 | 3:1, Lc 15 | pass |
| live | bg-raised | 3.01 | 27.2 | 3:1, Lc 15 | pass |
| next | bg-mat | 7.81 | 63.1 | 3:1, Lc 15 | pass |
| next | bg-panel | 8.32 | 63.9 | 3:1, Lc 15 | pass |
| next | bg-raised | 7.12 | 61.7 | 3:1, Lc 15 | pass |
| accent | bg-mat | 6.73 | 55.3 | 3:1, Lc 15 | pass |
| accent | bg-panel | 7.17 | 56.1 | 3:1, Lc 15 | pass |
| accent | bg-raised | 6.14 | 53.9 | 3:1, Lc 15 | pass |
| warn | bg-mat | 8.16 | 65.2 | 3:1, Lc 15 | pass |
| warn | bg-panel | 8.69 | 66.0 | 3:1, Lc 15 | pass |
| warn | bg-raised | 7.44 | 63.9 | 3:1, Lc 15 | pass |
| err | bg-mat | 5.38 | 45.7 | 3:1, Lc 15 | pass |
| err | bg-panel | 5.73 | 46.6 | 3:1, Lc 15 | pass |
| err | bg-raised | 4.90 | 44.4 | 3:1, Lc 15 | pass |
| ok | bg-mat | 10.29 | 78.5 | 3:1, Lc 15 | pass |
| ok | bg-panel | 10.96 | 79.3 | 3:1, Lc 15 | pass |
| ok | bg-raised | 9.38 | 77.1 | 3:1, Lc 15 | pass |
| stroke-strong | bg-mat | 5.14 | 43.1 | 3:1, Lc 15 | pass |
| stroke-strong | bg-panel | 5.47 | 43.9 | 3:1, Lc 15 | pass |
| stroke-strong | bg-raised | 4.69 | 41.7 | 3:1, Lc 15 | pass |
| select-stroke | bg-mat | 5.60 | 46.7 | 3:1, Lc 15 | pass |
| select-stroke | bg-panel | 5.96 | 47.5 | 3:1, Lc 15 | pass |
| select-stroke | bg-raised | 5.10 | 45.3 | 3:1, Lc 15 | pass |
| focus-outer | bg-mat | 6.73 | 55.3 | 3:1, Lc 15 | pass |
| focus-outer | bg-panel | 7.17 | 56.1 | 3:1, Lc 15 | pass |
| focus-outer | bg-raised | 6.14 | 53.9 | 3:1, Lc 15 | pass |
| meter | meter-track | 5.87 | 55.8 | 3:1, Lc 15 | pass |
| meter-hot | meter-track | 6.53 | 61.6 | 3:1, Lc 15 | pass |
| meter | bg-panel | 7.82 | 60.3 | 3:1, Lc 15 | pass |

### Colour-vision check

OKLab distance between the semantic colours, normal vision and simulated protanopia, deuteranopia and tritanopia (Machado 2009, severity 1.0 [S50]). As a working rule, above about 0.10 two colours read as different at a glance; below that the design relies on shape and words. (0.10 is our heuristic, about five times the just-noticeable difference in OKLab, not a published threshold.)

| Pair | Normal | Protan | Deutan | Tritan |
| --- | ---: | ---: | ---: | ---: |
| live / next | 0.379 | 0.337 | 0.185 | 0.415 |
| live / accent | 0.344 | 0.340 | 0.267 | 0.389 |
| live / warn | 0.279 | 0.306 | 0.216 | 0.237 |
| live / err | 0.122 | 0.142 | 0.117 | 0.080 |
| live / ok | 0.353 | 0.399 | 0.287 | 0.361 |
| next / accent | 0.191 | 0.166 | 0.156 | 0.054 |
| next / warn | 0.201 | 0.109 | 0.134 | 0.245 |
| next / err | 0.312 | 0.195 | 0.085 | 0.361 |
| next / ok | 0.173 | 0.075 | 0.104 | 0.167 |
| accent / warn | 0.281 | 0.259 | 0.288 | 0.237 |
| accent / err | 0.283 | 0.223 | 0.221 | 0.335 |
| accent / ok | 0.180 | 0.152 | 0.191 | 0.178 |
| warn / err | 0.184 | 0.180 | 0.111 | 0.163 |
| warn / ok | 0.160 | 0.179 | 0.156 | 0.130 |
| err / ok | 0.246 | 0.258 | 0.176 | 0.288 |

Always pair status colour with a word or shape. Keep LIVE and NEXT on the slide frames. Use the warning triangle for attention, the error symbol for a fault, the neutral ring for keyboard focus and the check for an all-clear status.

## Elevation and shadows

Surfaces step lighter as they rise; a 1 px stroke draws the edge. Shadows only for things that float above the layout, following Fluent's two-part recipe (ambient plus key light) with the dark-theme "darker" alphas so they show on a near-black base [S5][S10].

| Token | Value | Windows elevation | Used for |
| --- | --- | ---: | --- |
| `shadow-tooltip` | `0 0 2px rgba(0,0,0,.40), 0 4px 8px rgba(0,0,0,.48)` | 16 | tooltips |
| `shadow-flyout` | `0 2px 5px rgba(0,0,0,.30), 0 10px 24px rgba(0,0,0,.38)` | 32 | menus, popovers, the status message when it carries Undo |
| `shadow-dialog` | `0 4px 12px rgba(0,0,0,.30), 0 24px 56px rgba(0,0,0,.44)` | 128 | dialogs, command palette |

Dialogs sit on a 45 % black scrim. Panes, tiles and buttons have no shadow.

## Radii

| Token | px | Used for |
| --- | ---: | --- |
| `r-control` | 7 | buttons, fields, chips and focus surfaces |
| `r-card` | 10 | slide tiles, media cards and monitor shells |
| `r-overlay` | 14 | menus, dialogs and palette |
| Output image | 0 | rectangular picture inside the monitor shell |

## Borders

1 px everywhere. `stroke` for structure, `stroke-strong` where the edge is how you find the control (fields, switches, Clear all). Tally frames are drawn outside the tile with a 2 px gap in the panel colour, so their contrast is against the pane and never against the slide picture.

## Iconography

- One family, outline style, 16 px on a 16 px grid, about 1.5 px stroke, round caps. 12 px only inside badges.
- Recommendation for Flutter: the MIT-licensed **Fluent UI System Icons** SVGs from microsoft/fluentui-system-icons, built into our own icon font at build time with only the glyphs we use (about 60). Their Regular 16 and 20 sizes match Windows. The `fluentui_system_icons` pub package itself was last published 22 months ago, so we take the SVGs rather than depend on it. Alternatives considered: Segoe Fluent Icons (system font, but only on Windows 11 and not redistributable for other platforms), Lucide (ISC, broad, but a web look on Windows).
- The prototype uses hand-drawn stand-ins with the same geometry.
- Icons label, they never replace a word on a live control: every clear button and timer control has text.

## Motion

| Token | A value | What uses it |
| --- | --- | --- |
| `dur-instant` | 0 ms | live and next frames, tally tags, slide grid changes, keyboard focus, timer digits, status message |
| `dur-press` | 100 ms | hover and release feedback. Pointer down shows immediately. |
| `dur-menu` | 150 ms, `ease-out` | menus, popovers, tooltips, palette, the scrim (fade only) |
| `dur-dialog` | 200 ms in, 150 ms out | dialogs |
| `dur-move` | 250 ms, `ease-move` | resizing panes, reordering rows in Plan |
| `ease-out` | cubic-bezier(0, 0, 0, 1) | entrances (Windows "fast in") |
| `ease-in` | cubic-bezier(0.55, 0, 1, 0.45) | exits |
| `ease-move` | cubic-bezier(0.55, 0.55, 0, 1) | things moving on screen (Windows point to point) |

- Entrances scale from 0.97 with a fade, from their trigger; exits are 25 % shorter and fade with at most an 8 px move (charles-ux-animation rules [S49]).
- Nothing waits for an animation: input is accepted during every transition, and a reversed action turns around from where it is.
- Never animated during live operation: anything listed under `dur-instant`. No pulsing, no blinking, no rolling digits, no ripples.
- The program and small monitors show the real output, including the slide's own transition. That is the output, not UI motion, and it is not affected by reduced motion.
- **The level meter is data, not decoration.** It updates about 10 times a second while sound is on air and keeps doing so with reduced motion, as progress indicators do; it does not animate when nothing sounds.
- **The Audio part of the bottom bar says that something sounds** (owner, 19 December 2026). Four bars take the place of its icon and follow the same level: up in 80 ms, down in 400 ms, flat and still in silence. A name that does not fit rests 2.5 s, runs at 30 px a second and starts again. With reduced motion the bars keep one shape and change height with the level only, and the name ends in an ellipsis. Without a device for the sound there are no bars: an amber triangle and "No device". It is the only part of the bar that moves, and the live tags stay still. Next comes first: the name gets 88 to 200 px of the room that Next can spare, and a bar under 740 px shows the bars alone. Next writes "Next" in place of "Next cue" before it gives up the words of the next line.
- **Reduced motion:** when Windows "Animation effects" is off (`SPI_GETCLIENTAREAANIMATION`, read by the app because Flutter's Windows embedder does not pass it [S25]), every duration above becomes 0 ms. The prototype honours `prefers-reduced-motion` and has a switch.

## Density

Windows "standard" density. Control 32 px, row 36 px, live control 40 px (36 in short windows), chips 26 px, minimum target 24 px (WCAG 2.5.8 [S18]); the prototype's headless check finds no pointer target under 24×24 epx at any window size or text scale. There is no compact density setting: the layout classes in [adaptive.md](adaptive.md) collapse panes instead of shrinking targets.

## Focus

- For keyboard focus, draw a 2 px neutral ring inside the control. A dark edge keeps the ring visible on light buttons and pictures. Keep the red LIVE and green NEXT frames clear. Text fields use a caret and a neutral surface with the same border width at rest and in focus.
- A click or automatic focus must not draw a blue frame. Hover and keyboard focus use separate states.
- Never covered: overlays move focus inside them and give it back when they close.

## Component states

| State | Buttons | List rows (playlist, library) | Slide tiles | Segmented, switch |
| --- | --- | --- | --- | --- |
| Rest | `bg-control`, `stroke` | transparent | `bg-raised` caption, `stroke` edge | `bg-raised` track |
| Hover | `bg-control-hover`, 100 ms | `bg-raised` | caption `bg-control` | segment `bg-control` |
| Pressed | `bg-control-press`, no scale | `bg-control` | caption `bg-control-press` | as hover |
| Focused | focus visual | focus visual | neutral focus inside the tile | focus visual |
| Selected | `select` fill, `select-stroke` edge | `bg-control` (the item shown in the centre) | Edit: `select` fill and edge | `select` fill, `text-1` 600, check on preset cards |
| Disabled | `text-4` on `bg-raised`, `stroke-subtle`, dim key cap, focusable with a tooltip that explains why | `text-4` | A crossed eye marks slides that Next skips. The operator can still select them. | `text-4` |
| Live | n/a | LIVE tag, name in 600 weight | 3 px red frame, LIVE tag | n/a |
| Next | n/a | NEXT tag when the next slide is in another item | 2 px green frame, NEXT tag | n/a |
| Cued (click = cue mode) | n/a | n/a | same as Next (it is what Space sends) | n/a |
| Sent, waiting for core | button shows its pressed fill until confirmed | n/a | 2 px `text-2` frame | n/a |
| Cleared | n/a | n/a | grey "Cleared" tag, diagonal hatch over the picture | n/a |

## Component inventory for the Flutter build

Built on `package:flutter/widgets.dart`, which Flutter now positions as the base for design languages other than Material [S16]: `Focus`, `Shortcuts`, `Actions`, `EditableText`, `OverlayPortal`, `RawMenuAnchor` [S42], `Scrollable`, `Semantics`.

Layout v2 components (one of each, used everywhere):

- `GridRow`, `GridCell` (ui/lib/show/chrome.dart): the fixed rows and the cells over each rail.
- `RegionHeader` (design/widgets.dart): the 40 px header of every panel and tool.
- `MpCard` (show/slide_tile.dart) shows a picture or lyrics, a caption and an optional group colour dot. On slide cards, put the LIVE or NEXT tag beside the caption to keep the content visible. The matching frame surrounds the card. A repeated section uses the same number on the card, section button and Next prompt. The stage keeps its original section name.
- `ModeTabs`, `SearchField`, `TitleTools`, `FooterStatus` (chrome.dart); `ServiceMapRow` (service_map.dart); `RundownRail` (playlist_pane.dart); `MultiView`, `Clears` (air_pane.dart); `ServiceStrip`, `ToolDrawer` (strip.dart); `EditRail`, `Storyboard`, `EditInspector` (edit/storyboard.dart).
- Buttons: standard, primary, ghost, quiet (outline in `stroke` with `text-2`: Close, Reset, Start again); key caps only on the clears.

Each has a golden at 1920 × 1032 and 1366 × 768 (test/v2_golden_test.dart).

## Directions B and C, for comparison only

| Token | B Fluent 2 (WinUI dark) | C Material 3 (baseline dark, seed #6750A4) |
| --- | --- | --- |
| Base / panel / raised / control | `#202020` / `#272727` / `#2b2b2b` / `#2d2d2d` | `#141218` / `#1d1b20` / `#211f26` / `#2b2930` |
| Text 1 / 2 / 3 / 4 | `#ffffff` / `#cfcfcf` / `#9d9d9d` / `#717171` | `#e6e0e9` / `#cac4d0` / `#938f99` / `#6f6b75` |
| Accent / on accent | `#60cdff` / `#000000` (Windows default accent, dark) | `#d0bcff` / `#381e72` |
| Radii control / card / overlay / button | 4 / 8 / 8 / 4 | 4 / 12 / 28 / 20 (pill) |
| Control / row / title bar height | 32 / 40 / 48 | 40 / 56 / 64 |
| Body type | Segoe UI Variable 14/20 | Roboto 14/20 |
| Motion menu / dialog / move | 167 / 250 / 333 ms | 300 / 500 / 500 ms, emphasized curves |
| Hover feedback | fill step | 8 % state layer |

Tally colours and the focus visual are the same in all three, because they are product meaning rather than style.
