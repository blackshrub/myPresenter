# myPresenter brand

**The owner chose A, Cue, on 2026-12-11.** Its finished files are in [final/](final/), and the app uses it: the Windows icon (`ui/windows/runner/resources/app_icon.ico`), the console's title bar and the animation while the app waits for the core (`ui/lib/design/logo.dart`). B and C stay under `directions/` as the record of the choice. Questions 4 and 5 below were not answered, so the defaults hold: no GKBJ seal, and the spelling myPresenter in every language.

The three directions as the owner saw them are on the brand page, [showcase/index.html](showcase/index.html), in a browser: one self-contained file (no network, no web fonts) with the marks, wordmarks, lockups, app icons at real size on Windows 11 taskbars, the console title bar in its real colours, and the animations (Replay all, and a Reduce motion switch).

| | A Cue (chosen 2026-12-11) | B Banner (recommended) | C Wall |
|---|---|---|---|
| Mark | [mark](directions/a-cue/mark-dark.svg) | [mark](directions/b-banner/mark-dark.svg) | [mark](directions/c-wall/mark-dark.svg) |
| Icon, 256 px | ![A](exports/a-cue/icon-256.png) | ![B](exports/b-banner/icon-256.png) | ![C](exports/c-wall/icon-256.png) |
| Lockup | ![A](directions/a-cue/lockup-horizontal-light.svg) | ![B](directions/b-banner/lockup-horizontal-light.svg) | ![C](directions/c-wall/lockup-horizontal-light.svg) |

## The directions

### A, Cue

A play triangle cut into three lines of text. The operator's job is to send the next line at the right moment, and the mark is lines of words already moving.

- **Mark.** Triangle 33 × 36 units on the 48 grid, apexes (10, 6), (43, 24), (10, 42); three bands of 10 with gaps of 3. Outer corners 2 units, cut corners 0.8. The box sits 2.5 units right of centre, because a triangle's weight sits toward its flat side.
- **Wordmark.** Host Grotesk 640 (Element Type, 2023, SIL OFL 1.1).
- **Colour.** No hue: #f2f2f2 on dark, #141414 on light. The icon is the mark on a graphite plate (#3a3a3a to #141414, 120°) so it holds on both taskbars.
- **Motion.** Splash: the top and bottom lines wipe in, the middle line arrives last with its point, the mark pulls back and goes, the name wipes in (1.34 s of motion). Title bar: the three lines step forward 0, 80 and 160 ms apart, 0.52 s in all.
- **Downsides.** At 16 px it reads as a play button before it reads as lines, and iA Presenter also uses play. It says presentation software and nothing about a church. Monochrome is easy to overlook in a colourful taskbar.

### B, Banner

A capital P drawn as a screen raised on its pole, its counter a line of words. Putting the words up where the whole room can see them is the operator's work. Isaiah 11:12 raises a banner so the people gather, and Exodus 17:15 names the Lord "my banner" (TB: *TUHANlah panji-panjiku*), which sits next to the app's own "my".

- **Mark.** Pole 8 × 37 units and panel 30 × 24, both from (10, 6). The counter is a slot 15 × 4 at the panel's middle, square where it meets the pole and round at its end, like a line of text. Screen corners 6, outer corners 2, inner corner 1.
- **Wordmark.** Plus Jakarta Sans 720 by Tokotype, a type foundry in Jakarta (SIL OFL 1.1).
- **Colour.** Banner violet #8f54dc, oklch(0.58 0.20 300); icon gradient #a05ae1 to #8747d7 at 120°. Violet is the colour of Advent and Lent. Both gradient ends pass 3:1 on the light (#f3f3f3) and the dark (#202020) taskbar (3.75 and 3.04 at the weakest ends), so every point between them passes and the icon needs no plate.
- **Motion.** Splash: the pole rises, the panel unfurls from it with a 3 % overshoot that settles, the line is cut into it, the letters rise 28 ms apart (1.76 s of motion, 2.5 s on screen). Title bar: the line is erased and written again, 0.48 s.
- **Downsides.** It is a letter: Microsoft's guidance prefers a picture, and P is also PowerPoint's letter. Seen quickly, a panel on a pole can read as a flag. Violet is popular in software now (Material's default seed is a violet).

### C, Wall

The screen wall seen from the seats, turned toward the room, with two lines of a song on it. The gold comes from myGKBJ and from the church's name (Kencana means golden), so the two apps read as one family.

- **Mark.** A wall in one-point perspective: near edge 38 units tall, far edge 26, 38 deep. The lines are laid out in wall space and projected with the same homography. From 16 to 24 px they are redrawn level on whole pixels.
- **Wordmark.** Literata (TypeTogether for Google, SIL OFL 1.1): italic "my" at 460, echoing the script "My" of myGKBJ; "Presenter" upright at 620.
- **Colour.** myGKBJ's golds #e0c362 and #a58127 on warm black (#2a251c to #0f0d0a). The icon needs the dark plate: gold on the light taskbar is 1.56:1.
- **Motion.** Splash: light enters the wall at its far edge and sweeps to its near edge while the wall turns the last few degrees, the two lines dissolve in, then "my" and "Presenter" rise in turn (1.6 s of motion, 2.6 s on screen). Title bar: the lines dissolve into the next pair, 0.7 s.
- **Downsides.** Perspective breaks Microsoft's straight-on rule (allowed when the picture needs depth, still an exception). At 16 px it is a gold shape with one bar, the weakest of the three. Gold with a serif leans formal.

## Decisions that hold for every direction

**Inside the console the mark is one flat colour, text-1 (#ededed).** There, colour is state: red #d93036 is on air, green #3fd2a4 is next, amber #f2b540 is a warning, blue #78b0ff is selection ([design system](../ui/design-system.md)). Measured with `docs/ui/tools/colormath.mjs`, the obvious church colour collides: myGKBJ's light gold is 0.041 (OKLab) from the amber warning, and its bronze is 0.035 from the LIVE red for deuteranopes. So brand colour lives in the app icon, the splash, the installer and documents. Windows also shows the coloured icon in the native caption bar at 16 px; that is the system's chrome and stays.

**No sacred symbol as the mark.** The church's own seal already carries the cross, the dove and the open Bible (see [exploration/church-identity-context.png](exploration/church-identity-context.png)), and the app can show that seal wherever the church wants it. A cross in a slab, sketched on the same grid, reads at 16 px as a Bible cover or a tombstone ([sketches](exploration/sketches-round-1.png)). The app sits in a Windows taskbar next to vMix and OBS, and guest technicians and volunteers read it as a tool first. Symbols also carry meanings their designers did not intend: OBS users still argue whether its mark is a Shinto tomoe. B carries scripture quietly for those who know it, without asking a production tool to wear a cross.

**Grid and sizes.** Marks are drawn on Microsoft's 48-unit grid with 2-unit outer and 1-unit inner corner radii. 16, 20, 24, 30, 32 and 36 px are drawn again on their own pixel grid so horizontal edges land on whole pixels (30 and 36 are the taskbar at 125 % and 150 %). The .ico holds all fourteen AppList target sizes (16, 20, 24, 30, 32, 36, 40, 48, 60, 64, 72, 80, 96, 256), so Windows finds an exact match at every scale.

**Wordmarks.** All three start from SIL OFL 1.1 typefaces; the OFL FAQ allows logos made from outlines, with no attribution required. `tools/wordmark.py` instances each variable font, gives every letter pair the same white area inside the x-height (the area method of optical kerning, as HT Letterspacer does it, with each side's depth clamped at 15 % of the x-height), and writes the outlines. The marks never depend on a font being installed.

**Motion.** The app has no splash screen of its own and never holds the operator back. The splash animation plays only where the app already waits: in the empty slides pane, while the console waits for the core's first snapshot at start. It appears after 300 ms of waiting, so a quick start never flashes it, takes no input, and leaves on the frame the snapshot arrives (slide grid changes are instant in the design system). The title-bar motion plays once, on that first snapshot, and never during a service (the design system bans pulsing and blinking); a reconnect later does not replay either. With Windows "Animation effects" off (SPI_GETCLIENTAREAANIMATION, which the UI already reads) or `prefers-reduced-motion` on the brand page, every animation is skipped and the final frame shows at once. Durations follow NN/g's 100–500 ms per move and Android's 1 s cap for an animated splash icon; the splash moves are chained one at a time, each named after its Disney principle in the brand page's storyboard comments.

## Recommendation: B, Banner (the owner chose A)

The owner chose A, Cue, on 2026-12-11. The recommendation stays here as the record.

Banner is the only direction whose mark means something on more than one level without a sacred symbol in the taskbar: P for Presenter, a screen raised for the room, and the banner people gather around. Its silhouette holds at 16 px, and it needs no plate on either taskbar. For deuteranopes any violet drifts toward blue: the light end of the gradient sits 0.146 (OKLab) from the selection blue, the closest tally colour in normal vision and the three colour-blind simulations. That is one more reason the violet stays out of the console.

What it costs: a letter rather than a picture, a P beside PowerPoint's P, and a colour that is fashionable now. If those weigh more than the meaning, choose A: the crispest icon of the three and the closest to the console itself. C is the choice if family with myGKBJ matters most, at the price of the weakest small icon.

## Questions for the owner, settled

1. Which direction: A, Cue (owner, 2026-12-11).
2. Family or tool: a tool beside vMix and OBS; A carries no gold.
3. Scripture in the mark: no; the mark speaks about the work.
4. GKBJ seal on the splash or About window: not answered, so no seal (default).
5. Spelling: not answered, so myPresenter, lower-case m and capital P, in every language (default). The title bar's accessible name is the same in English and Indonesian.

## Files

```
final/                                  A, the set the app and installer use (written by marks.mjs and export.mjs):
  *.svg, wordmark.json                  the same files as directions/a-cue
  icon-<size>.png                       the 14 Windows sizes, 16 to 256
  app_icon.ico                          all 14 sizes; copied to ui/windows/runner/resources/app_icon.ico
  msix/                                 54 MSIX images (Square44x44Logo target sizes in plain, unplated and
                                        light-unplated forms; Square44x44, Square150x150, Wide310x150 and
                                        StoreLogo at scale 100, 200 and 400)
directions/<a-cue|b-banner|c-wall>/
  mark-{dark,light,mono}.svg            mark only (mono uses currentColor)
  mark-ui-{16,20}.svg                   title-bar mark drawn on a 16 / 20 px grid, currentColor
  wordmark-{dark,light}.svg             outlined wordmark; wordmark.json holds its paths and metrics
  lockup-{horizontal,stacked}-{dark,light,mono}.svg
  icon.svg                              app icon master, 48 grid
  icon-{16,20,24,30,32,36}.svg          app icon drawn on each size's pixel grid
exports/<direction>/icon-<size>.png, app_icon.ico     made by tools/export.mjs
showcase/index.html                     the brand page, made by tools/brand-page.mjs
exploration/                            the two sketch rounds and the church's existing marks
tools/                                  wordmark.py, marks.mjs, export.mjs, brand-page.mjs
```

Rebuild everything:

```sh
npm ci --prefix docs/brand/tools                       # one dependency: @resvg/resvg-js 2.6.2 (MPL-2.0)
python3 docs/brand/tools/wordmark.py <fonts-dir>       # only when a wordmark changes; needs fontTools, numpy, Pillow
node docs/brand/tools/marks.mjs                        # every SVG from the geometry in the file, final/ included
node docs/brand/tools/export.mjs                       # PNGs and .ico for each direction
node docs/brand/tools/export.mjs docs/brand/final --out docs/brand/final --msix   # the final set, 69 files
node docs/brand/tools/brand-page.mjs                   # the brand page
cp docs/brand/final/app_icon.ico ui/windows/runner/resources/app_icon.ico
(cd ui && dart run tool/gen_brand.dart)                # lib/design/brand.g.dart; test/brand_test.dart fails on drift
```

`wordmark.py` reads `HostGrotesk[wght].ttf`, `PlusJakartaSans[wght].ttf`, `Literata[opsz,wght].ttf` and `Literata-Italic[opsz,wght].ttf` from github.com/google/fonts (`ofl/hostgrotesk`, `ofl/plusjakartasans`, `ofl/literata`).

### In the app

- `ui/lib/design/brand.g.dart`: the mark's lines on the 16 px grid and the 48 grid, and the outlined wordmark, generated from `final/` by `ui/tool/gen_brand.dart`.
- `ui/lib/design/logo.dart`: `TitleLogo` (mark at 16 epx and wordmark at 14 px in text-1; like icons they keep their size at every Windows text size) and `WaitingSplash`. Both are CustomPainters on paths parsed with `path_parsing`, the same parser as the icons; no new dependency. Durations go through `MpTheme.dur`, so with Windows animation effects off both show their final frame.
- `ShowController.ready` turns true on the core's first Snapshot and stays true; the title bar and the splash listen to it.
- No `ui/assets/brand/`: the app draws the mark from code, so it needs no image assets.

## Building the animation in Flutter

| Option | Version checked | For | Against |
|---|---|---|---|
| **CustomPainter + AnimationController** (built, `ui/lib/design/logo.dart`) | Flutter 3.50 in the UI | No new dependency: the paths are SVG path strings, parsed with `path_parsing`, which `MpIcon` already uses. Timing in code next to the design tokens; golden tests per frame; reduced motion is `controller.value = 1`. | Each storyboard is written by hand (about 80 lines per direction). |
| Rive | `rive` 0.14.11 (2026-08-03), MIT runtime, Windows supported | Visual editor, state machines, small binary files. | Native C++ runtime in a UI that has none, an editor outside the repo, a file format the team cannot diff. |
| Lottie | `lottie` 3.8.2 (2026-11-02), MIT, pure Dart | Plays After Effects exports. | Needs After Effects and Bodymovin or LottieFiles to author, JSON that is hard to review, and the motion tokens live outside the design system. |

For a mark of three to five shapes, CustomPainter wins on every count that matters here.

- A: three band paths; each band clipped with `canvas.clipRect` driven by an `Interval` on the ease-out curve; the cue is a `TweenSequence` on a translate.
- B: pole and panel as paths, the panel scaled from the pole's edge, the counter cut with `Path.combine(PathOperation.difference)` at an animated length; eleven glyph paths on staggered `Interval`s.
- C: the wall path with a `LinearGradient` shader whose stops follow the sweep, lines drawn with animated alpha, two `Transform` + `Opacity` layers for the word runs.

## Research sources

| Source | What it gave |
|---|---|
| Microsoft Learn, [Design guidelines for Windows app icons](https://learn.microsoft.com/en-us/windows/apps/design/style/iconography/app-icon-design) (updated 2026-07-14) | Literal metaphor over abstract, at most two metaphors, avoid letters; the 48 × 48 grid; 2 px exterior and 1 px interior radius at 48; subtle 120° gradients lit from the top left; at least half the icon at 3:1 on light and dark; straight-on perspective unless the metaphor needs depth. |
| Microsoft Learn, [Construct your Windows app's icon](https://learn.microsoft.com/en-us/windows/apps/design/style/iconography/app-icon-construction) (updated 2026-08-05) | Title bar 16–64 px, taskbar 24–96 px, Start 32–256 px by scale; minimum set 16, 24, 32, 48, 256; the fourteen AppList target sizes with `altform-unplated` and `altform-lightunplated`; MSIX base sizes and scales; transparent versus plated icons. |
| Apple HIG, [App icons](https://developer.apple.com/design/human-interface-guidelines/app-icons) (read through its JSON data; change log to 2026-10-28) | Layered Liquid Glass icons with clear foreground edges; simple background; "embrace simplicity", minimal shapes; text only when essential; avoid thin lines and sharp corners; let the system add highlights and shadows; keep core features the same across default, dark, clear and tinted. |
| Android Developers, [Splash screens](https://developer.android.com/develop/ui/views/launch/splash-screen) | Animated splash icon: keep it under 1,000 ms, delayed start at most 166 ms, make it skippable, dismiss when the app is ready. |
| NN/g, Page Laubheimer, [Executing UX Animations: Duration and Motion Characteristics](https://www.nngroup.com/articles/animation-duration/) (2020) | 100–500 ms per animation, shorter for frequent ones, ease-out for entrances. |
| W3C, [Understanding SC 2.3.3 Animation from Interactions](https://www.w3.org/WAI/WCAG22/Understanding/animation-from-interactions.html) | Non-essential motion must be possible to turn off (vestibular disorders); technique C39, `prefers-reduced-motion`. |
| Frank Thomas and Ollie Johnston, *The Illusion of Life* (1981), through the charles-ux-animation skill | The twelve principles named in the storyboards: anticipation and follow-through (A's cue), slow in and slow out, staging one move at a time, overlapping action (B's letters). |
| iA, [Making icons fresh](https://ia.net/topics/making-icons-fresh) | iA Presenter's icon is a play button ("you start presentations by pressing the play button"); a W was dropped for colliding with Word, Wikipedia and WordPress; simplicity takes restraint; icons tested in light and dark docks. |
| Raycast, [A fresh look and feel](https://www.raycast.com/blog/a-fresh-look-and-feel) (2022) | The icon took its metaphor from the product's physical interaction (a keycap) after many explored directions. |
| Linear, [Brand guidelines](https://linear.app/brand) | Wordmark wherever space allows, logomark for tight layouts, monochrome preferred. |
| Planning Center, [App logo change](https://www.planningcenter.com/blog/planning-center-app-logo-change) | The best-known church software family uses shapes and colour per product and no religious symbol; their icons had to work in containers of every shape. |
| OBS forum, [The problem with the current logo](https://obsproject.com/forum/threads/the-problem-with-the-current-logo.79303) | Users read OBS's mark as a Shinto tomoe: a symbol carries meaning beyond the designer's intent. |
| Church Marketing Sucks, Laura Bennett, [How to avoid the overused lambs, doves and flames](https://churchmarketingsucks.com/?p=8973) (2014) | Overused church symbols lose their power; keep sacred images only when made fresh; generate many ideas before settling. |
| SIL, [OFL FAQ](https://openfontlicense.org/ofl-faq/) | Logos from OFL font outlines are allowed, no acknowledgement required, and the logo belongs to its maker. |
| pub.dev, [rive](https://pub.dev/packages/rive) and [lottie](https://pub.dev/packages/lottie) | Current versions, dates, licences and platform support for the Flutter table above. |
| This repo, [docs/ui/design-system.md](../ui/design-system.md) and `docs/ui/tools/colormath.mjs` | The tally colours and surfaces every measurement above is made against, and the WCAG, APCA, OKLab and colour-vision maths. |

I found no published design reasoning for the marks of ProPresenter, vMix, Resolume or DaVinci Resolve, and Ableton's and Figma's brand pages only carry usage rules, so the brief's comparison with them rests on the tools that do explain themselves (iA, Raycast, Linear, Planning Center). Their common pattern: one metaphor taken from the product's own interaction, a mark that works in one colour, and the wordmark wherever there is room.

## Self-review

Scored by the agent that made it, not by an outside critic, against the Apple Design Award bar the craft skill sets.

- **7 of 10.** Every size is drawn and checked at 1× and 8×, the animations were read frame by frame (no dead stretch over 300 ms after the fixes, reduced motion ends on the same frame, no console errors, no horizontal overflow at 390 px), and every colour claim is measured. What holds it back from 8: none of the three has had an outside critic or the owner's eye yet; C's 16 px icon is merely legible; the wordmarks are typeset and spaced, with no custom letters drawn yet.
- Fixed during review: the B gradient's dark end failed 3:1 on the dark taskbar (2.21); the dark end is now #8747d7 (3.04). C's splash opened on 350 ms of black, and A's held still for 360 ms before the cue; both were tightened. The 30 and 36 px icons were blurry when scaled from the master; both now have their own pixel drawings.

## Not verified

- The real Windows 11 taskbar, Start menu and caption bar on the church PC: the brand page draws WinUI's base fills (#202020, #f3f3f3); Mica and accent-tinted taskbars were not tried.
- How Flutter's rasteriser draws the 16 px title-bar mark and the 14 px outlined wordmark on the LG monitor at Windows scaling: the title bar was checked in the Linux golden renders at 100 % and 150 % text, at device pixel ratio 1.
- That `rc.exe` in the Flutter Windows build accepts the PNG-compressed .ico (Pillow reads all fourteen entries back; Windows has read PNG entries since Vista). The church PC's ui-build workflow will show it.
- A trademark search for the chosen mark.
