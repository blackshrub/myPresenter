# Adaptive layout: any screen, any scaling, any outputs

Design for the church PC at 1920×1080. Review the maximized window at 1920 × 1032 and full screen at 1920 × 1080. Use 1093 × 566 only to check for regressions in the Windows test VM.

myPresenter also runs on laptops, 27-inch monitors at 150 % and 4K screens at 200 %. The prototype's "Screen", "Text" and "Outputs" menus switch between the cases below. [tools/check-tokens.mjs](tools/check-tokens.mjs) and the headless checks under "Testing" verify them.

Rules and sources for everything else: [guidelines.md](guidelines.md). First-run setup and Settings: [setup-and-settings.md](setup-and-settings.md).

## Units

Everything is laid out in **effective pixels (epx)**, which is what Windows calls them and what Flutter calls logical pixels. Windows turns epx into physical pixels with the display scale (100, 125, 150, 175, 200 % and so on), and Microsoft asks for sizes in multiples of 4 epx so they land on whole pixels at every scale [S51]. Breakpoints are decided on the **app window's size**, never on the screen or the device type: both Microsoft and Flutter say so [S51][S54].

What the cases look like in epx, for a maximized window above the Windows 11 taskbar (48 epx):

| Screen | Scale | Window in epx | Layout |
| --- | --- | --- | --- |
| 1366×768 Windows test VM | 125 % | 1093 × 566 | compact, short |
| 1366×768 laptop | 100 % | 1366 × 720 | standard, short |
| 1920×1080 | 125 % | 1536 × 816 | standard, short |
| 1920×1080 (church PC) | 100 % | 1920 × 1032 | wide, tall |
| 2560×1440, 27-inch | 150 % | 1707 × 912 | wide, short |
| 2560×1440, 27-inch | 100 % | 2560 × 1392 | extra wide, tall |
| 3840×2160, 4K | 200 % | 1920 × 1032 | wide, tall |
| 3840×2160, 4K | 150 % | 2560 × 1392 | extra wide, tall |

Two consequences:

- The first version of the design assumed 1920×1080 epx. A maximized window on the church PC has 1032 epx of height (the taskbar takes the rest), so the air column had to be tightened. Running the app full screen (F11) gives the full 1080.
- A 4K monitor at 200 % is the same layout as the church PC at 100 %, only sharper. Pictures (monitors, slide tiles) come from the core at the physical resolution, so they stay crisp.

## Minimum window

**1024 × 560 epx.** Width: Microsoft lists 1024×640 as the smallest typical PC window and starts its "large" class at 1008 epx [S51]. Height: 560 fits a 1366×768 laptop at 125 % with the taskbar showing (566 epx). Windows enforces the minimum (Flutter `window_manager.setMinimumSize`); below it the window cannot shrink. The prototype's headless check confirms that at 1093 × 566 every live control is visible without scrolling.

In a browser window narrower than 1024 epx, the side panes take less space. Live keeps the keyboard hint and Undo below the rundown. The service strip uses the space below both the rundown and the slides. This keeps **Next** separate from **Clear all** when audio, a message and a prepared slide are active. The workspace has a minimum width of 800 epx. In a narrower window, scroll horizontally to see the other pane. Resizing keeps the prepared slide.

## Layout classes

The layout is chosen from the window size **divided by the Windows text scale**, so larger text gets the roomier layout automatically: 1920 epx at 150 % text is laid out like 1280 epx. Two independent choices:

| Width class | Window width ÷ text scale | Show workspace columns |
| --- | --- | --- |
| extra wide | ≥ 2200 | playlist 340 · slides · air 520 |
| wide | 1600–2199 | playlist 300 · slides · air 456 |
| standard | 1280–1599 | playlist 260 · slides · air 400 |
| compact | < 1280 | playlist rail 52 · slides · air 340 |

| Height class | Window height ÷ text scale |
| --- | --- |
| tall | ≥ 950 |
| short | < 950 |

These are our own breakpoints. Microsoft's classes (small < 640, medium 641–1007, large ≥ 1008) put every PC window in "large" [S51], which is too coarse for a dense console; Flutter leaves breakpoints to the app [S54]. Ours come from measuring what fits: 950 is the height at which the tall air column (program, next, stage, clears, audio, timers) fits without scrolling.

## What each pane does in each class

Microsoft's responsive techniques name the moves: reposition, resize, reflow, show/hide, re-architect and adaptive replacement [S52]. Each pane uses the ones it needs.

| Pane | wide / extra wide | standard | compact | short (any width) |
| --- | --- | --- | --- | --- |
| Playlist | full list | narrower list | **rail**: one icon per item with a red or green dot for live and next; the full list opens as a drawer over the slides (Ctrl+B, or the top icon), closes on Esc or on picking an item | unchanged |
| Slide grid | The grid shows every slide of the card with the largest words that fit (`ui/lib/show/slide_fit.dart`). Below 14 epx the grid scrolls. Ctrl+ and Ctrl- choose a fixed size: S, M or L. | Same rule | A single column can shrink to fit the pane. | Keep the current slide in view when the grid changes size. |
| Controls (look, stage, message, props) | four panels side by side | **tabs**, each tab label carries the current value: "Look: Lirik", "Stage: Lirik", "Message ●", "Props: 1" | tabs | tabs **collapsed to the tab row**; a tab opens its panel over the slide grid; Esc or a choice closes it |
| Program monitor | full air width, 16:9 | full air width | full air width | shares one monitor with **tabs**: LIVE Screen (default), Next, Stage, Broadcast…; under it a one-line NEXT readout with the next slide's first line |
| Next and stage monitors | two small monitors under the program | same | same | in the monitor tabs |
| Other outputs | rows with a 64 epx thumbnail, name, destination, tally or receiver count | same | same | in the monitor tabs |
| Clears | Clear all (wide) + Slide on one row, Media, Props, Audio, Message on the next, each with its key cap | **three columns with full labels** ("Clear slide"), no section title, key caps moved into the tooltip | same | same |
| Audio | title, track row with time and Stop, meter | same | no title | no title |
| Timers | one row per timer: name, 28 epx readout, Start/Pause, Reset | same | both timers side by side, 20 epx readouts, icon buttons | same |
| Title bar | tabs with key caps, search field, clock and service | tabs without key caps, narrower search | search becomes an icon (Ctrl+K still works), service line hidden | unchanged |
| Status bar | core, frame rate, message line, where keys go, outputs | same | frame rate and output summary hidden | unchanged |

**What never collapses**, at any size: the program monitor, the NEXT readout, all six clear actions, the audio Stop, both timer readouts, the status bar's message line and "where keys go". The headless check fails if any of these needs scrolling at the minimum window.

**Collapse order** when space runs out, first to go first: other-output thumbnails → controls panels (to tabs, then to the tab row) → the playlist (to the rail) → section titles → separate Next and stage monitors (into monitor tabs) → timer size. The order follows how often each thing is needed during a service.

Plan and Edit follow the same classes: standard narrows the side panes; compact hides the library list in Plan (the search field and a library menu stay) and the groups pane in Edit (a Groups button opens it), so the lyric text and the slide previews keep their room. The prototype only hides those panes; the library menu and Groups button are not built there.

## Outputs are data, not layout

The air column draws whatever outputs this computer has (set up in First run and Settings):

- The **program monitor** shows the main audience output. At GKBJ the Screen feed carries lyrics and background together to the LED wall. The label comes from settings.
- **Small monitors** = Next, then the other outputs in the order set in Settings. Two fit as monitors; the rest become rows with thumbnails. With one projector there is only Next.
- **NDI tally** (decided: shown). Each NDI output shows what its receivers report: "vMix PGM" or "vMix PVW" as a neutral tag. **When tally is unknown** (vMix may not send it, OBS may not), the label falls back to the receiver count ("1 receiver") in grey, which still answers "is anyone reading this feed?". **No receiver** shows an amber triangle and the words "No receiver", in the monitor label, the monitor tab and the status bar summary ("6 outputs sending · 1 without receiver"). Display outputs show no tally.
- The prototype's "Outputs" menu switches between the church setup, one projector, and six outputs with one silent NDI feed.

## Density

One density, Windows "standard": controls 32 epx, rows 36, live controls 40 (36 in short windows), chips 26, minimum target 24 [S18]. There is no compact density setting; the layout classes do the work, and targets stay above the WCAG floor at every size (checked headlessly: no pointer target under 24 × 24 epx in any case).

## Windows text size

Windows lets people enlarge text alone from 100 % to 225 %, and expects containers to grow and reflow instead of clipping [S53]. Flutter receives the setting as `textScaler` [S26]. Rules:

1. **Every type token multiplies by the text scale** (`--ts` in the prototype; `MediaQuery.textScalerOf(context)` in Flutter). Body 14 epx becomes 21 at 150 % and 28 at 200 %.
2. **Control and row heights grow by the growth of one body line**: height = base + 20 epx × (scale − 1). A 32 epx button is 42 at 150 % and 52 at 200 %. Text never clips vertically.
3. **Tile minimum widths multiply by the scale**, so lyric tiles get fewer, wider columns instead of more wrapped lines.
4. **Layout class uses window size ÷ text scale** (above), so panes collapse earlier when text is larger.
5. **Pictures do not scale with text:** monitors and slide pictures keep their epx size from the layout.
6. **Icons do not scale with text**, as Microsoft advises for symbol fonts [S53].
7. Text that cannot wrap (names in narrow columns) is cut with an ellipsis and has a tooltip with the full text [S53].
8. Keep controls and flyout anchors at their layout size. When the title bar runs out of space, shorten labels or use labeled icons. In Readiness, keep both values and their accessible names. Keep the flyout at the user's chosen text size.

Checked headlessly at 100, 125, 150 and 200 %. At 200 % on a 1920 × 1032 window the app is in the compact layout; every live control stays in view.

## Moving between monitors

Flutter on Windows is per-monitor DPI aware: dragging the window from a 100 % monitor to a 150 % monitor re-lays it out in epx. The layout class is recomputed on every resize and scale change; nothing is cached per monitor.

## Plan and Edit on a laptop in a lit room

Decided: no light theme. Plan and Edit must stay usable on a laptop at 1366 × 768 in a lit room. What that means for the design:

- Check the laptop layout at 1366 × 720 with the taskbar visible.
- Text contrast already meets WCAG 7:1 and APCA Lc 90 for primary text; on a glossy laptop screen in daylight the operator raises screen brightness, which the dark theme tolerates better than a dim light theme would.
- No hover-only actions: every action in Plan and Edit has a visible button or a key, because touchpads make hovering unreliable.

**Future item, not now: preparing at home.** It would need the library to sync between the church PC and other computers, with a rule for conflicts (two people editing the same song), a clear "this copy is behind" state, and media that may not exist on the laptop. The data model is already sync-ready (stable ids, revisions, tombstones), so this is a feature to design when the owner asks for it.

## Testing

All of the above is testable without the church PC:

- **Headless sweep** (Playwright + Chromium against the prototype; the same checks become Flutter widget tests with `tester.view.physicalSize`, `devicePixelRatio` and `platformDispatcher.textScaleFactorTestValue`): for each window size in the table above and each text scale (100, 125, 150, 200 %):
  - program monitor, clears, audio and timers fully inside the air column (no scrolling needed);
  - no pane scrolls sideways;
  - no pointer target under 24 × 24 epx;
  - no console errors.
- **Golden screenshots** per layout class and height class (Flutter golden tests), reviewed when they change.
- **Output setups:** church, one projector, six outputs with one silent feed, tally unknown.
- **On real hardware** once: the church PC (monitor sizes and scaling to come from the owner's PC check) and one 1366×768 laptop.

Result of the prototype sweep (2026-12-11): every case passes, including 1093 × 566 at 100 % text and 1920 × 1032 at 200 % text. Only "Other outputs" rows may need scrolling on short windows, by design (lowest priority).
