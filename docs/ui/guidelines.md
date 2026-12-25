# myPresenter UI guidelines

The rules the operator UI follows, where each comes from, and why it fits a live-production desktop tool run by church volunteers in a dark booth. Tokens and measured values are in [design-system.md](design-system.md); screens and flows in [ia.md](ia.md); wording in [copy.md](copy.md); open choices in [decisions-for-owner.md](decisions-for-owner.md). The prototype that applies all of it is in prototype/.

Researched 2026-12-10, updated 2026-12-11 with the owner's decisions and the "universal" requirement (any computer, screen, scaling and output setup: [adaptive.md](adaptive.md), [setup-and-settings.md](setup-and-settings.md)). Every rule cites a source from the list at the end ([S1] and so on). Where sources disagree, the "Conflicts" section says which one wins here and why.

Decided by the owner on 2026-12-11: our own design system with Fluent behaviour where the app touches Windows; a click on a slide goes live; English default; no light theme; ProPresenter's keys; Clear all includes audio; vMix tally and NDI receivers shown; group jump letters on; edits to the song on air reach the screens as you type. Still open: practice mode.

## The situation the rules are for

- One operator per service (owner), often a volunteer, at a 1920×1080 LG monitor about 60–80 cm away, in a dark booth, Windows 11, keyboard and mouse. The app must also install on other computers: laptops from 1366×768 at 125 % to 4K at 200 %, one projector or many NDI feeds, other audio devices.
- Mistakes are seen by the whole congregation, the LED wall and the YouTube stream. A wrong slide for one second is a small mistake; black screens, a stuck slide or lyrics on the sermon feed are big ones.
- Most of a service is one repeated action (next slide), broken by a few urgent ones (jump to the chorus the worship leader just repeated, clear, change look) and by long quiet stretches (the sermon).
- The team already knows ProPresenter 18. Their hands know its keys.

## The ten rules that matter most

1. **The screens are the truth.** The UI shows as live only what the core reports as live; it never draws an optimistic "live" state. The program monitor is a picture of the real output. Sources: NN/g heuristic 1, visibility of system status [S30]; ISO 9241-110 self-descriptiveness [S31]; broadcast multiviewers, where the program window is the output itself [S36]. Applied: the LIVE frame moves when the core confirms; a pressed key shows a grey "sent" ring until then (see "Latency" below).
2. **Recover instead of confirm.** Clearing, changing look, resetting a timer, removing a playlist item and editing text can all be undone (Ctrl+Z, or Space for a cleared slide). Confirmation dialogs appear only where nothing can be undone: closing the app while outputs run, restarting the core, changing outputs during a service. Sources: NN/g on confirmation dialogs, overuse trains people to click through [S27]; NN/g heuristic 3, user control and freedom [S30]; ISO 9241-110 use error robustness [S31]. Applied: no "Are you sure?" anywhere in the live path.
3. **One key sends, and it always means the same thing.** Space or → sends the slide marked NEXT. The next slide has a green frame in the grid and the Next monitor. A segment with a presentation requires an explicit slide click to leave it. At that boundary show the destination without a NEXT tag. Announcements have no such stop, and a repeating segment goes round by its timer only: at its last slide, Space goes on. Reserve Page Up and Page Down for the speaker. The operator can test and enable these keys for the presentation on air. Space never activates a focused button in the Show workspace, and holding it down never runs through a song (auto-repeat is ignored). Sources: QLab's GO and standby playhead [S40]; ProPresenter's arrow keys [S37]; Fitts and Hick, fewest decisions in the hot path [S33][S34]. Applied: [ia.md, run a service](ia.md#2-run-a-service-live).
4. **Dark cockpit.** When everything is normal, nothing glows. Use colour to identify live output, the next cue, faults and actions that can cause loss. Healthy status is quiet grey text. Sources: Airbus "dark cockpit" concept, lights reserved for abnormal states [S43]; NN/g heuristic 8, aesthetic and minimalist design [S30]; Linear's 2026 "calmer interface" redesign, fewer icons and decorative colours in a dense tool [S47]. Applied: slide badges appear only where a slide changes the look, stage layout or background; the core link is grey text until it misbehaves.
5. **Keep ProPresenter's hands, add Windows conventions around them.** F1 clear all, F2 slide, F3 media, F4 props, F5 audio, F6 message, ← and → for previous and next, exactly as in ProPresenter 18. Everything else follows Windows: Ctrl+Z, Ctrl+F, Ctrl+K search, Ctrl+E edit, F2-style rename in lists, Delete with undo. Sources: Jakob's law [S35]; ProPresenter shortcuts and clear groups [S37][S38]; Microsoft keyboard accelerators [S8]. Applied: [ia.md, keyboard map](ia.md#keyboard-map).
6. **Readable at 70 cm in the dark, by older eyes too.** Anything read during a service has APCA |Lc| ≥ 75 and WCAG ≥ 7:1; primary text |Lc| ≥ 90. Body text 14 px, never below 12 px. Hierarchy comes from size, weight and position, not from dim grey. Sources: APCA levels [S20]; WCAG 2.2 1.4.3 and 1.4.6 [S17]; Apple HIG, "strive for 7:1, especially in small text" [S11]; Windows type ramp and minimum sizes [S1]. Applied: [design-system.md, contrast](design-system.md#measured-contrast).
7. **Motion never sits in the live path.** Tally frames, the live slide, the next slide, keyboard moves and timer digits change on the next frame with no transition. Motion is allowed only for things that open and close (menus 150 ms, dialogs 200 ms) and is switched off with Windows "Animation effects". Sources: Apple HIG motion, "avoid adding motion to UI interactions that occur frequently" [S12]; NN/g animation duration [S28]; Windows motion timings [S3]; WCAG 2.3.3 [S17]. Applied: [design-system.md, motion](design-system.md#motion).
8. **Never colour alone.** LIVE and NEXT are words in tags as well as colours, with different frame thickness (3 px and 2 px). Warnings carry a triangle, faults a crossed circle. Error text is ordinary bright text with a red icon, never red text. Sources: WCAG 2.2 1.4.1 and 1.4.11 [S17]; Apple HIG accessibility, red-green pairs [S13]; our own colour-blind simulation [S50]. Applied: [design-system.md, semantic colours](design-system.md#semantic-colours).
9. **Big targets for live actions, small ones for the rest.** Clear buttons and timer controls are 40 px tall; standard controls 32 px; nothing below 24 px. Clear all sits apart from Next and is wider, with a stronger border. Sources: Fitts's law [S33]; WCAG 2.5.8 target size minimum [S18]; Windows control sizes [S4][S10]. Applied: prototype right column.
10. **Behave like a Windows 11 app where the OS has an opinion.** Title bar height and caption buttons, snap layouts, the high-visibility focus visual, Windows text scaling, High Contrast themes and Narrator. Our own look everywhere else. Sources: Microsoft title bar, focus visual, accelerators [S6][S9][S8]; Flutter's Windows embedder [S25][S26]. Applied: [decisions-for-owner.md, design system](decisions-for-owner.md#1-which-design-system).

## Layout and density

- **4 px grid.** Spacing steps 2, 4, 8, 12, 16, 24, 32, 48. Source: Fluent spacing tokens (2 to 32 px) [S10]; Windows content spacing, 8 between buttons, 12 between content areas, 16 from surface edge to text [S4]. Why: one grid keeps a dense screen calm; the same steps as Windows make the app sit naturally next to vMix and Explorer.
- **Three columns in Show: playlist 300 px, slides, air 456 px.** ProPresenter puts the library and playlist left, slides in the middle, output and clear controls right; vMix puts preview and output side by side. Keeping that arrangement costs nothing and matches what the team expects [S35][S37][S41].
- **Layout follows the window, not the screen.** Breakpoints are chosen on the app window's size in effective pixels divided by the Windows text scale; four width classes and two height classes; a fixed collapse order; minimum window 1024 × 560 epx. Sources: Microsoft breakpoints and effective pixels [S51], responsive techniques [S52], text scaling [S53]; Flutter adaptive design [S54]. Details: [adaptive.md](adaptive.md).
- **Everything needed during a service is visible without scrolling, at every supported window size and text scale** (checked headlessly from 1093 × 566 to 2560 × 1392, text 100–200 %). Program monitor, next slide, stage, broadcast and background monitors, clears, both timers, look, stage layouts, message and props. Source: NN/g complex applications, "make important information visually salient" and keep secondary information reachable without leaving the screen [S29]. Why: a scroll bar during a service hides the thing you need.
- **Density: Windows "standard", not "compact", not Material.** Controls 32 px, rows 36 px, live controls 40 px. Source: Windows control sizes [S4]; WCAG 2.5.8 [S18]. Material's 40–48 px controls push the sermon timer off the screen (see the prototype, direction C).
- **Line length** for prose (help, dialogs) 50–60 characters. Source: Windows typography [S1].

## Typography

- **One family: Segoe UI Variable**, Text optical size for UI, Display for the item title and timers. Weights 400 and 600 (500 for slide text in tiles). No italic in UI. Source: Windows typography: Segoe UI Variable, weight and optical axes, Semibold instead of Bold, italic excluded [S1].
- **Sizes (epx at 100 %):** 12/16 caption, 13/18 slide text in tiles, 14/20 body, 18/24 subtitle, 20/28 item title, 28/36 timers. The Windows ramp plus one 13 px size for lyric text inside tiles. Source: Windows type ramp [S1]; macOS uses 13 pt body as its default [S14]. Why 13 in tiles: four 272 px tiles across need about 40 characters per line for a typical lyric line.
- **Minimum 12 px regular**, 14 px when semibold labels must be read at a glance. Source: Windows minimums [S1].
- **Tabular figures** for every number that changes: timers, slide numbers, clock, counts. Why: digits that change width make a running timer shimmer.
- **Sentence case** for everything except the tally tags LIVE and NEXT, which follow broadcast convention. Source: Windows typography [S1]; tally convention [S36].

## Action hierarchy

- Give each work area one clear primary action. Use a short verb and a large target for actions such as **Next**, **Add to [segment]**, and **Apply**. Add an icon when it explains the effect or the direction.
- Use short text for choices such as display targets, categories, and text positions. Use single icons for familiar controls with a full accessible name and tooltip. Pair unfamiliar or high-impact actions with a clear label.
- Put occasional actions such as card size and segment order in one nearby menu. Keep the common action visible.
- Give each content object a context menu for its available actions. Use the same commands for right-click, long press and Shift+F10. Keep text editing commands in text fields. Opening or dismissing a menu must never send content to a screen.
- In Edit, show the primary editor and the three-dot menu on the card. Double-click opens that editor. Keep the source card visible while its menu is open. Put **Rename card** next to **Remove** at the end. Keep destructive actions out of shortcuts on hover and double-click.
- Limit Ctrl+A to the current task. In a slide grid, select the displayed sequence without the next card. In a rundown, select editable cards of the same type. Show the count and let Esc clear the selection.
- Show dependent controls when the operator enables a feature. For example, **Play automatically** reveals **Seconds per slide** and **Loop**. On collapse, move focus out of the hidden area. Stop hidden controls from receiving input, blocking Save or applying an inactive option. Preserve safe values if the operator changes back. Show controls that affect a single output beside that output.
- Let the selected item and its location share one heading. Give long titles room to wrap. Keep status that affects the next action close to that action.
- Keep one editable search field in a collection. Give global search a separate command and shortcut. Put the main action for an item next to its preview. On a narrow screen, keep that action in reach below the list. Keep the destination and the effect on Live clear.

## Colour and contrast

- **Dark theme only for v1, plus Windows High Contrast.** Sources: NN/g: light mode reads better in lit rooms, dark mode suits dim rooms and some low-vision users, and apps should offer dark [S48]; Apple HIG: permanently dark appearance suits media viewing [S11]; booth light spill onto the congregation. A light theme is an owner decision ([decisions-for-owner.md](decisions-for-owner.md#4-light-theme)).
- **Neutral grey surfaces, no tint, around anything that previews an output.** Source: ITU-R BT.2035 and BT.2166, reference viewing with a neutral grey D65 surround [S44][S45]. Why: a tinted UI shifts how the operator judges the colours of slides and video; this is also why the app does not use Mica, which tints the window with the wallpaper [S7].
- **Contrast floor is WCAG 2.2 AA; APCA sets the size rules for dark mode.** Source: WCAG 2.2 [S17]; APCA documentation: WCAG 2 overstates contrast for dark colours [S20]; ui-craft guidance to check APCA on dark UIs. All pairs measured in [design-system.md](design-system.md#measured-contrast).
- **Fixed semantic colours, not the Windows accent.** Fluent apps follow the user's accent colour [S10]; here a red or green accent would read as live or next. The selection colour is a fixed blue.
- **Content colours are the operator's free choice.** Every colour setting for a slide, preset, stage or deck uses the one colour control (`OutputColourWell`): the well opens a free picker with a hex field, and eight plain major colours give one click. Do not offer a short list of colours picked for the operator. Owner decision, 18 December 2026.
- **Reserve solid red tags and frames for live output.** Faults use a red icon with bright text. Use a red label and icon for an enabled action that removes content, discards or overwrites work, or interrupts control. Name the effect and the target. Keep the safe choice neutral and give it focus in confirmation dialogs.

## Motion

- Let a panel expand and collapse from its current size. A second click can reverse the motion. Apply the change immediately and acknowledge a save only after confirmation. Respect reduced motion. A transition must never delay a Live command.

- Use motion when an operator opens a panel, menu or dialog, or resizes a pane. Show the pressed state on pointer down. Set hover and release feedback to 100 ms. Keep tally, cue changes and keyboard focus immediate. Use the same result with reduced motion. See [motion tokens](design-system.md#motion).
- **Never animated:** the live frame, the next frame, playlist tally, keyboard focus, slide changes in the grid, timer digits, the status message line. Source: Apple HIG [S12]; charles-ux-animation frequency rule (keyboard and many-times-a-session actions get no transition).
- **The program monitor is not UI motion.** It shows the real output, including the slide's own transition (for example Fade Gray, 0.4 s), because that is what the congregation sees.
- **Reduced motion:** when Windows "Animation effects" is off, every UI duration becomes 0. Flutter's Windows embedder does not pass this setting (it passes only High Contrast), so the app reads `SPI_GETCLIENTAREAANIMATION` itself [S25]. Source: WCAG 2.3.3 [S17]; Apple HIG reduce motion: replace movement with fades or nothing [S13].
- **No blinking.** A fault shows once, steady, and stays until it is resolved. Source: WCAG 2.2.2 [S17].

## Focus and keyboard

- **Every action has a key or a keyboard path.** Source: WCAG 2.1.1 [S17]; Microsoft accelerators [S8].
- **Focus visual: 2 px white outside, 1 px black inside**, offset from the control, so it shows on any slide picture. Source: Windows high-visibility focus visual [S9]; WCAG 2.4.7 and 2.4.13 (2 px perimeter, 3:1 change) [S17][S19].
- **Focus is never hidden** behind the status bar, a menu or a dialog. Source: WCAG 2.4.11 [S17].
- **The status bar always says where keys go**: "Keys drive the show" or "Typing in Message to stage. Esc gives the keys back to the show". Why: the most dangerous keyboard mistake is typing into a field while thinking you drive the screens, or the reverse. Source: ISO 9241-110 self-descriptiveness and controllability [S31].
- **Single-letter keys** (group jumps C, V, B…; M for message) work only in Show, only when no text field has focus, and can be remapped or turned off. Source: WCAG 2.1.4 [S17].
- **Esc never touches the screens.** It closes the top overlay or leaves a text field.
- **Pane cycling with Ctrl+F6 / Ctrl+Shift+F6** (Windows uses F6; ProPresenter uses F6 for clear message, which wins).
- **Shortcuts are visible where people look for them**: in tooltips, menus, Ctrl+K and the Keys page. Buttons and tabs do not print them. The exceptions are F1–F6 on the clears and Space (F8 while typing) on **Next** (owner, 18 December 2026). Source: Microsoft accelerators, show accelerators in tooltips [S8]; NN/g recognition rather than recall [S30].

## Feedback, latency and errors

- **Latency budget.** A key press shows a response on the next frame. If the core has not confirmed after 150 ms, the target shows "sent" and the status bar says "Waiting for the core…". After 1 s, a banner in the air column explains what the screens show now. Sources: NN/g response-time limits 0.1 s, 1 s, 10 s [S32]; Doherty threshold 400 ms [S34].
- **Error messages say three things:** what happened, what the screens show now, what the operator can do. Source: NN/g heuristic 9 [S30]; [copy.md](copy.md#error-messages).
- **Confirmations of routine actions go in the status bar message line**, with Undo, for 8 seconds. Nothing ever covers slides or monitors. Source: Microsoft InfoBar-style inline status; charles-ux-animation "never block input".
- **Persistent conditions use a banner** in the air column (core not answering, an output stopped) and stay until the condition ends.

## Safety for live actions

- **Browsing is not cueing.** Clicking a playlist item shows its slides; it does not change what Space sends. Cueing an item is explicit (Enter, double-click, Ctrl+↓). Why: in ProPresenter, clicking around the playlist during a song can make the next key jump out of the song.
- **Keep lyrics on air stable.** Save corrections to other slides automatically. Keep a change to the displayed lyric in the draft until the operator selects **Apply to Live**, the main button (owner, 22 December 2026). Check again at the booth when saving. This also protects a repeated Chorus and a slide taken by another operator during the edit.
- **Keep Live usable while editing.** Show a quick edit beside the slides. Keep the rundown, the grid, the output monitors and **Next** available. In a narrow window the edit takes the place of the rundown. Update the grid immediately when the song order changes. Keep the current occurrence on air. If the save fails, restore the previous order and cancel any advance that depended on the change.
- **Output settings are locked during a service.** Unlocking is explicit and changes apply on "Apply". This covers the Screens workspace and the Settings pages for outputs, audio and remote control.
- **Network control needs a token** (owner); programs on the same computer do not. The token is masked on screen, and a new token cuts off the old one without a dialog ([setup-and-settings.md](setup-and-settings.md#the-api-token)).
- **Setup is a wizard, once.** First run is the one place a step-by-step wizard fits: infrequent, done by someone new to the app, with defaults on every step [S55].
- **Never one click away by accident:** see the list in [ia.md](ia.md#never-one-click-away).
- **Panic is one key and undoable:** F1 clears everything; Ctrl+Z within the session restores what was cleared (needs a core command; see [ia.md](ia.md#what-the-ui-needs-from-the-core)).

## Accessibility on Windows with Flutter

- **Narrator:** every control gets a Semantics label; the slide grid announces "Slide 7 of 11, Chorus, live". Changes on air are announced politely. Flutter's Windows embedder exposes MSAA, with UI Automation only in engines built with `FLUTTER_ENGINE_USE_UIA` [S25]; test with Narrator and NVDA on the church PC.
- **Text scaling:** Flutter reads Windows "Text size" (`TextScaleFactor`) [S26]. Layouts must survive 150 % text without clipping the live controls.
- **High Contrast:** Flutter receives the High Contrast flag on Windows [S25]; map tokens to system colours then.
- **Display scaling 100–200 %:** design in epx; the operator monitor runs at 100 %. Check 125 % and 150 % for laptops used to prepare services.

## Conflicts between sources and what wins here

| Topic | Sources say | Wins here | Why |
| --- | --- | --- | --- |
| Space on a focused button | Windows and HTML: Space activates it | **Space is always Next** in Show; Enter activates buttons | The cost of re-triggering "Clear slide" with the next keystroke is a visible mistake on air. |
| F1 | Windows: help | **ProPresenter: Clear all** | Muscle memory of trained volunteers; help is on `?`. |
| F6 | Windows: next pane [S8] | **ProPresenter: Clear message**; panes on Ctrl+F6 | Same reason. |
| Esc | QLab: panic [S40] | **Windows: cancel/close; Esc never touches air** | Volunteers press Esc to close menus; it must never black the screens. |
| Case of labels | Windows and HIG: sentence case | **Sentence case, except LIVE and NEXT tags** | Tally words are broadcast vocabulary and read as signals. |
| Window material | Fluent: Mica as base layer [S7] | **Solid neutral grey** | Wallpaper tint around previews skews colour judgement and changes measured contrast [S44]. |
| Accent colour | Fluent: follow the Windows accent | **Fixed blue for selection** | A red system accent would look like a live slide. |
| Target size | Material 48 dp; Fluent 32 px; WCAG 24 px [S18] | **32 px standard, 40 px live, 24 px minimum** | Material sizes do not fit a service on one screen. |
| Interaction feedback | Material ripples and state layers [S21] | **Fill steps, no ripple** | A ripple is motion on every click. |
| Motion length | Material 300–500 ms emphasized [S21]; Windows 83–333 ms [S3]; NN/g 100–400 ms [S28] | **Windows values, at the short end** | Motion here is overhead, not expression. |
| Corner radius | Material 12–28 dp; Fluent 4/8 px [S2] | **Fluent 4/8 px for controls; 0 for previews of outputs** | Outputs are rectangles; rounding a preview hides what is in its corners. |
| Contrast model | HIG 4.5:1, strive 7:1 [S11]; WCAG ratios [S17]; APCA Lc [S20] | **WCAG AA floor and APCA size rules, both measured** | WCAG is the accessibility standard; APCA catches dark-mode text that WCAG passes but people struggle with. |
| Light or dark | NN/g: light reads better in lit rooms [S48] | **Dark** | Dark booth, video monitoring practice, light spill. |
| Single-letter shortcuts | WCAG 2.1.4 restricts them [S17] | **Keep them, scoped and remappable** (owner: on by default) | ProPresenter-style group hotkeys are the fastest way to follow a worship leader. |
| Editing the song on air | ProPresenter edits the live slide as you type [S62]; my first design staged edits behind "Apply to air" | **ProPresenter behaviour (owner), updated per finished word** | Familiar to the team and one step fewer; the word boundary keeps half-typed words off the LED wall. |
| Breakpoints | Microsoft: small/medium/large at 640 and 1008 epx [S51] | **Our four width and two height classes** | Every PC window is "large" in Microsoft's scheme; a dense console needs finer steps, measured on what fits. |
| Audio meter colours | DAWs and OBS: green, yellow, red zones [S59][S60] | **Neutral grey, amber above −6 dBFS, crossed-circle clip icon** | Green and red already mean next and on air here. |

## Sources

Read on 2026-12-10 unless noted. "Secondhand" means the primary page could not be read and the claim comes from forums or third-party copies.

| Id | Source | What we took |
| --- | --- | --- |
| S1 | Microsoft Learn, Typography in Windows (updated 2026-07-14) https://learn.microsoft.com/en-us/windows/apps/design/signature-experiences/typography | Segoe UI Variable weight and optical-size axes; ramp 12/16, 14/20, 18/24, 20/28, 28/36, 40/52, 68/92; minimum 12 px regular and 14 px semibold; sentence case; Semibold instead of Bold, no italic; 50–60 characters per line. |
| S2 | Microsoft Learn, Geometry in Windows 11 (2026-02-19) https://learn.microsoft.com/en-us/windows/apps/design/signature-experiences/geometry | Radii: 8 px overlays and windows, 4 px controls and bars, 0 where straight edges meet and when maximized. |
| S3 | Microsoft Learn, Motion in Windows (2026-07-14) https://learn.microsoft.com/en-us/windows/apps/design/signature-experiences/motion | Curves and timings: direct entrance cubic-bezier(0,0,0,1) 167/250/333 ms; point to point (0.55,0.55,0,1); exit 167 ms; fade 83 ms linear; "avoid custom animations". |
| S4 | Microsoft Learn, Content layout and spacing (2026-10-14) https://learn.microsoft.com/en-us/windows/apps/design/basics/content-basics | 8 epx between buttons and between control and header, 12 between control and label and between content areas, 16 from surface edge to text. |
| S5 | Microsoft Learn, Layering and elevation (2026-02-19) https://learn.microsoft.com/en-us/windows/apps/design/signature-experiences/layering | Elevation values (window and dialog 128, flyout 32, tooltip 16, card 8, control 2) with a 1 px stroke; base and content layers; shadows used purposefully. |
| S6 | Microsoft Learn, Windows app title bar (2026-07-14) https://learn.microsoft.com/en-us/windows/apps/design/basics/titlebar-design | 32 px bar, 48 px when it holds a search box; drag regions; caption button glyphs; inactive state. |
| S7 | Microsoft Learn, Mica material (2026-07-17) https://learn.microsoft.com/en-us/windows/apps/design/style/mica | Mica samples the wallpaper, base layer only, solid fallbacks. |
| S8 | Microsoft Learn, Keyboard accelerators (2026-08-28) https://learn.microsoft.com/en-us/windows/apps/develop/input/keyboard-accelerators | Common accelerators (Ctrl+E edit, F2 rename, F6 next pane, Del with undo, Ctrl+Z/Y, Ctrl+F); show accelerators in tooltips and menus; scoped accelerators; Narrator announces them. |
| S9 | Microsoft Learn, FrameworkElement.FocusVisualPrimaryThickness https://learn.microsoft.com/windows/windows-app-sdk/api/winrt/microsoft.ui.xaml.frameworkelement.focusvisualprimarythickness | High-visibility focus visual: 2 px outer (primary) and 1 px inner (secondary) borders. |
| S10 | Fluent 2 design tokens, github.com/microsoft/fluentui packages/tokens (master, read 2026-12-10) | Durations 50–500 ms; curves; spacing 2–32 px; radii 2–40 px; dark neutrals (#292929, #1f1f1f, #141414); shadow recipes and dark shadow alphas 0.24/0.28. |
| S11 | Apple HIG, Dark Mode https://developer.apple.com/design/human-interface-guidelines/dark-mode | At least 4.5:1, strive for 7:1 in small text; base and elevated backgrounds; semantic colours; permanently dark for media apps. |
| S12 | Apple HIG, Motion https://developer.apple.com/design/human-interface-guidelines/motion | Brief, purposeful, cancelable motion; avoid motion on frequent interactions; motion optional. |
| S13 | Apple HIG, Accessibility https://developer.apple.com/design/human-interface-guidelines/accessibility | Contrast table; macOS minimum control 20×20 pt, default 28×28; not colour alone (red-green); Reduce Motion: replace movement with fades. |
| S14 | Apple HIG, Typography https://developer.apple.com/design/human-interface-guidelines/typography | macOS body 13 pt, minimum 10 pt. |
| S15 | Apple, Liquid Glass coverage: Mac Observer "Users say Liquid Glass breaks menu focus in macOS Tahoe" https://www.macobserver.com/news/users-say-liquid-glass-breaks-menu-focus-in-macos-tahoe/ ; Eclectic Light 2026-05-31 https://eclecticlight.co/2026/05/31/last-week-on-my-mac-razzle-and-dazzle/ (secondhand) | Legibility complaints about translucency; Reduce Transparency as the workaround; little change by May 2026. |
| S16 | Flutter blog, Material and Cupertino decoupling (August 2026) https://flutter.dev/blog/decoupling-material-cupertino ; breaking-change page https://docs.flutter.dev/release/breaking-changes/material-ui-and-cupertino-ui | material_ui and cupertino_ui 1.0 shipped with Flutter 3.47; framework copies deprecated in 3.50; the widgets layer is meant as the base for other design languages. |
| S17 | W3C, WCAG 2.2 https://www.w3.org/TR/WCAG22/ | 1.4.1, 1.4.3, 1.4.6, 1.4.11, 2.1.1, 2.1.4, 2.2.2, 2.3.3, 2.4.7, 2.4.11–13 texts. |
| S18 | W3C, Understanding 2.5.8 Target Size (Minimum) https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum.html | 24×24 CSS px and its exceptions. |
| S19 | W3C, Understanding 2.4.13 Focus Appearance https://www.w3.org/WAI/WCAG22/Understanding/focus-appearance.html | 2 px perimeter, 3:1 change; solid outline technique. |
| S20 | APCA in a Nutshell https://git.apcacontrast.com/documentation/APCA_in_a_Nutshell.html ; formula checked against the apca-w3 npm package | Lc 90 / 75 / 60 / 45 / 30 / 15 levels and their size and weight minimums; WCAG 2 overstates dark contrast. |
| S21 | Material 3 tokens via Flutter source, packages/flutter/lib/src/material/motion.dart, and api.flutter.dev Durations | Easing (standard 0.2,0,0,1; emphasized decelerate 0.05,0.7,0.1,1) and durations 50–1000 ms; state-layer opacities 8 % hover, 10 % focus and press. |
| S22 | Google Design, Expressive Material Design research https://design.google/library/expressive-material-design-google-research ; Dezeen 2025-05-28 | M3 Expressive: 46 studies, 18,000+ participants, Google's own research; springy, shape-morphing, emotional. No official Flutter Expressive widgets found (community packages only). |
| S23 | pub.dev fluent_ui 4.18.1 https://pub.dev/packages/fluent_ui ; github.com/bdlukaa/fluent_ui | Unofficial Windows UI port, 3.2k likes, single active maintainer, no Mica in-package. |
| S24 | pub.dev forui 0.28.1 https://pub.dev/packages/forui ; shadcn_ui 0.61.2 https://pub.dev/packages/shadcn_ui | shadcn-inspired Flutter kits, pre-1.0, ~50 and ~41 widgets; no data grid, no command palette in shadcn_ui. |
| S25 | Flutter, Accessibility on Windows https://flutter.googlesource.com/mirrors/flutter/+/HEAD/docs/platforms/desktop/windows/Accessibility-on-Windows.md ; engine source flutter_windows_engine.cc (master) | MSAA by default, UIA only with FLUTTER_ENGINE_USE_UIA; the engine sends only the High Contrast accessibility flag (no reduced-motion flag). |
| S26 | Flutter engine source settings_plugin.cc (master) | Windows TextScaleFactor and dark/light are passed to the framework. |
| S27 | NN/g, Confirmation dialogs https://www.nngroup.com/articles/confirmation-dialog/ | Confirm only serious, irreversible actions; habituation; specific verbs on buttons; prefer undo. |
| S28 | NN/g, Animation duration https://www.nngroup.com/articles/animation-duration/ | 100–500 ms, most 100–400; frequent animations shorter; exits shorter than entrances; respect reduce motion. |
| S29 | NN/g, 8 design guidelines for complex applications https://www.nngroup.com/articles/complex-application-design/ | Salient important information; secondary information without leaving the screen; reduce clutter without reducing capability. |
| S30 | NN/g, 10 usability heuristics (updated 2024-01-30) https://www.nngroup.com/articles/ten-usability-heuristics/ | All ten; used throughout. |
| S31 | ISO 9241-110:2020, 2nd edition, confirmed 2025 https://www.iso.org/standard/75258.html ; principle names checked in the DIN table of contents | Suitability for the user's tasks, self-descriptiveness, conformity with user expectations, learnability, controllability, use error robustness, user engagement. Full text not read (paid). |
| S32 | NN/g, Response times: the 3 important limits https://www.nngroup.com/articles/response-times-3-important-limits/ | 0.1 s, 1 s, 10 s. |
| S33 | Laws of UX, Fitts's law https://lawsofux.com/fittss-law/ | Size and distance of targets. |
| S34 | Laws of UX, Hick's law and Doherty threshold https://lawsofux.com/hicks-law/ https://lawsofux.com/doherty-threshold/ | Fewer choices when time matters; feedback under 400 ms. |
| S35 | Laws of UX, Jakob's law https://lawsofux.com/jakobs-law/ (not fetched; standard statement) | People expect your product to work like the ones they already use. |
| S36 | Tally light convention (Wikipedia) https://en.wikipedia.org/wiki/Tally_light ; vMix forum threads on tally colours (secondhand) | Red = program/on air, green = preview. |
| S37 | Renewed Vision, Keyboard shortcuts in ProPresenter https://support.renewedvision.com/hc/en-us/articles/360042123293 | Windows keys: → ← next and previous, F1 clear all, F2 slide, F3 media, F4 props, F5 audio, F6 message, F7 announcements, Ctrl+E edit, Ctrl+F search. |
| S38 | Renewed Vision, Using clear groups https://support.renewedvision.com/hc/en-us/articles/4408681880211 | Layers ProPresenter clears and custom clear groups (7.7+). |
| S39 | vMix, Getting Started https://img.vmix.com/help26/GettingStarted.html ; vMix user guide | Preview left, output right, Cut/Fade swap them; Quick Play. |
| S40 | QLab GO and panic behaviour: QLab 4 manual copy, QLab 5 OSC reference and Figure 53 forum (secondhand) | GO fires the standing-by cue and advances the playhead; double-GO protection; Esc panic, double press = hard stop. |
| S41 | Bitfocus Companion feedbacks https://companion.free/user-guide/config/buttons/feedbacks | Button colours follow device state; relevant if the owner uses a Stream Deck. |
| S42 | Flutter, Using actions and shortcuts https://docs.flutter.dev/ui/interactivity/actions-and-shortcuts ; RawMenuAnchor https://api.flutter.dev/flutter/widgets/RawMenuAnchor-class.html | Shortcuts, Actions, Intents scoped by focus; menu primitive in the widgets layer. |
| S43 | Airbus operational philosophy slides, ICAO AFI FOSAS 2017 https://www2023.icao.int/ESAF/Documents/meetings/2017/AFI%20FOSAS%202017/Day%201%20Docs/Day_1_2_Airbuspihlo.pdf | Dark cockpit: no lights in normal configuration, lights for abnormal states. |
| S44 | ITU-R BT.2035 https://www.itu.int/rec/R-REC-BT.2035 | Reference viewing environment, D65 neutral background around the display. |
| S45 | ITU-R BT.2166-0 (2025-02) https://www.itu.int/dms_pubrec/itu-r/rec/bt/R-REC-BT.2166-0-202502-I!!PDF-E.pdf | Neutral grey D65 surround, about 5 cd/m², for critical monitoring. |
| S46 | Linear, How we redesigned the Linear UI https://linear.app/now/how-we-redesigned-the-linear-ui | Themes from base, accent and contrast in LCH; contrast setting for accessibility. |
| S47 | Linear, Behind the latest design refresh (2026-03-12) https://linear.app/now/behind-the-latest-design-refresh | Fewer and smaller icons, dimmer sidebar, softer borders, warmer greys: calm for a dense tool. |
| S48 | NN/g, Dark mode vs. light mode https://www.nngroup.com/articles/dark-mode/ | Light mode better for acuity in lit rooms; offer dark; dark helps some low-vision users. |
| S49 | Charles Liu / Emil Kowalski / Interface Craft motion rules (charles-ux-animation skill), ui-craft skill | Frequency rule, exits shorter than entrances, interruptible motion, no `transition: all`. |
| S50 | Machado, Oliveira, Fernandes (2009), A physiologically-based model for simulation of color vision deficiency, IEEE TVCG 15(6) | Matrices used in tools/colormath.mjs for protan, deutan and tritan views. |
| S51 | Microsoft Learn, Screen sizes and breakpoints for responsive design (2026-07-14) https://learn.microsoft.com/en-us/windows/apps/design/layout/screen-sizes-and-breakpoints-for-responsive-design | Design for the window, not the screen; effective pixels; small < 640, medium 641–1007, large ≥ 1008; 1024×640 as a typical PC window; multiples of 4 epx across scale plateaus 100–400 %. |
| S52 | Microsoft Learn, Responsive design techniques (2026-07-17) https://learn.microsoft.com/en-us/windows/apps/design/layout/responsive-design | Reposition, resize, reflow, show/hide, re-architect, adaptive replacement. |
| S53 | Microsoft Learn, Text scaling (2026-06-25) https://learn.microsoft.com/en-us/windows/apps/develop/input/text-scaling | Text size 100–225 %; containers must resize and reflow; avoid hard-coded heights; clip or ellipsis with a tooltip; do not scale icon fonts. |
| S54 | Flutter, General approach to adaptive apps https://docs.flutter.dev/ui/adaptive-responsive/general | Decide by window size, not device type; `MediaQuery.sizeOf` and `LayoutBuilder`; breakpoints are the app's choice. |
| S55 | NN/g, Wizards: definition and design recommendations https://www.nngroup.com/articles/wizards/ | Wizards for infrequent setup by novices; show all steps; Back and Next named after steps; sensible defaults; leave and resume. |
| S56 | Renewed Vision, ProPresenter 6 stage display https://learn.renewedvision.com/propresenter6/the-features-of-propresenter/stage-display | Messages appear only on the stage display; typed by the operator; Hide keeps the message, Clear removes it; flashing box can be turned off. |
| S57 | Church Visuals, 5 tips for using stage display in ProPresenter https://churchvisuals.com/article/5-tips-using-stage-display-propresenter | Use messages sparingly; plan scenarios with the worship leader; examples "KEEP SINGING", "WE ARE READY". |
| S58 | Logos (Faithlife), Pastors: here are 10 things your sound tech wants to tell you https://www.logos.com/grow/pastors-10-things-sound-tech-wants-know/ | Survey of Proclaim users: 10-minute cue most common, 5-minute almost as common, 1-minute less; many just say finish; preset messages "Slow down", "Speak louder", "Adjust microphone", "Switch microphones", "Speak softer". |
| S59 | Adobe Audition, Monitoring recording and playback levels https://helpx.adobe.com/audition/using/monitoring-recording-playback-levels.html (via search summary) | Meter in dBFS; without the gradient, yellow from −18 dBFS and red from −6 dBFS. |
| S60 | OBS, Audio mixer technical details https://obsproject.com/kb/audio-mixer-technical-details (via search summary) | PPM-style meter: yellow −20 to −9 dBFS, red −9 to −0.5 dBFS. |
| S61 | Aalto University, The traits of fast typists discovered by analysing 136 million keystrokes (Dhakal et al., CHI 2018) https://aalto.fi/en/news/the-traits-of-fast-typists-discovered-by-analysing-136-million-keystrokes | Average 52 words a minute; most people 30–60; fastest 120. |
| S62 | Renewed Vision, ProPresenter product page https://renewedvision.com/propresenter and The ProPresenter user interface (Reflow edits in real time) https://support.renewedvision.com/hc/en-us/articles/360041345954 | "Make real-time edits… without interrupting the live output"; Reflow editing works in real time. Exact per-keystroke behaviour not documented; to confirm on the church PC. |
