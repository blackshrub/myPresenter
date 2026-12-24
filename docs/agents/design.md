# Design myPresenter and myPlan

Read this before any change a person sees or uses. [AGENTS.md](../../AGENTS.md) still applies.

Start with the [UI guidelines](../ui/guidelines.md), then the affected `ui/lib` entry point and `ui/test`. Use [adaptive layout](../ui/adaptive.md), [copy](../ui/copy.md) or [editors](../ui/editors.md) for that kind of change.

## Design for the booth

- Judge the operator interface on the booth's 1920×1080 monitor: at 100% scale 1920×1032 above the Windows taskbar, and 1920×1080 in full screen. The 1093×566 window is a Windows VM test case for regressions only. It never sets layout, density or hierarchy and is never the main example in a review (owner, 19 Dec 2026).
- GKBJ morning services use three outputs (owner, 19 Dec 2026). Verify lyrics and their moving background together on the congregation LED (Screen), the separate Stage layout and the transparent Broadcast feed. BG Only and Multiview belong to the old ProPresenter import. Preserve other booths' configured outputs and NDI names.
- Never show Jesus, in any style: no figure, face, silhouette or body on a cross, in backgrounds, demos, promo pictures and store images. This follows the Reformed and Baptist tradition (owner, 23 Dec 2026). Use symbols such as an empty cross, manger, star, crown, lily or open tomb. Old engravings and paintings of Bible scenes, such as those by Gustave Doré, are too dark and dated for this app. A classic engraved look is allowed only as line art: light lines on a coloured ground, with hatching made of lines and no dark filled areas (owner, 23 Dec 2026).
- Keep sung lyrics centered in the screen, including demos (owner, 19 Dec 2026). Compose and light the background around the text. Choose modern cinematic imagery, abstract forms or patterns for a reason in the song, never at random. Respect operator-authored layouts and output roles.

### Skills and sources

- For a UI audit or any change to layout, hierarchy, navigation or interaction, read the relevant sections of [UI guidelines](../ui/guidelines.md) and apply `charles-polish` and `apple-design`. For design and motion decisions add [`emil-design-eng`](https://github.com/emilkowalski/skills/tree/main/skills/emil-design-eng), for motion, gestures or animated feedback `charles-ux-animation`. For changed controls use the relevant manual checks of [`accessibility-engineering`](https://github.com/addyosmani/agent-skills/tree/main/skills/accessibility-engineering).
- Find each skill by name in the agent's catalog, on this host in `/root/.codex/skills/<name>/SKILL.md`. Use only the sections that apply. If a skill is unavailable, use these sources and the same checks.
- Windows conventions: `accessibility-overview` and `keyboard-accessibility` under https://learn.microsoft.com/en-us/windows/apps/design/accessibility/. Hierarchy, disclosure, hit areas, motion and alternatives to visual signals: `layout`, `buttons`, `accessibility` and `motion` under https://developer.apple.com/design/human-interface-guidelines/.
- [WCAG 2.2](https://www.w3.org/TR/WCAG22/): target size, visible and unobscured focus, labels, contrast, status without color alone and alternatives to dragging. Apply the criteria relevant to the change.

### Hierarchy and controls

- Before styling, identify the current task, the visible next action, its effect on the screens and its reversibility. Name the operator's immediate action, keep it next to its target and in a stable position. Group related actions with spacing. Use a menu for occasional actions and a panel for a task with several steps, keep secondary controls in the appropriate context, and keep secondary tools reachable through search. Keep the current choice, pending work, recovery and effect on output visible.
- Give Live's primary targets at least 40 effective pixels under existing tokens. Use icons with accessible names and tooltips for recognizable actions, and visible text for ambiguous actions, scope and output effects. Preserve keyboard and focus paths.
- Check what a control does, then name the actual object, action or result in both languages. For example, show the sequence of verses and choruses instead of internal order names. Omit a heading or selector that adds no information or choice.
- Show dependent controls only while the parent choice makes them useful. When it is off, remove them from hit testing, keyboard navigation, screen reader order and validation, and keep safe draft values for a quick reversal. Check the actual saved effect after reopening. Show active Live tools next to the output or content they affect.
- Give each operator goal one canonical place, name and source of truth, from discovery through repair to confirmed progress. Badges, shortcuts and links lead to that same action and state. Follow [the product philosophy](../philosophy.md#6-the-operator-screen).
- A task that a church does once, such as moving its songs from another program, never keeps a control in the workspace (owner, 24 Dec 2026). Offer it at the first start and in the empty library, and keep it reachable in Settings and the search.
- A feature that few churches use, such as MIDI, OSC, cameras, studio connections, SDI or Bitfocus Companion, shows nothing in the workspace until someone sets it up (owner, 24 Dec 2026). Choosing its device or enabling it on its own page is the switch: do not add a second one. Its page stands behind **More connections** in Settings (`_rare` in `ui/lib/settings/settings_sheet.dart`), always in the same place, and the search of the app finds it. A part that lives in another program, such as the Companion module, gets no control here.
- Use one persistent **Readiness** entry for rundown content and system findings, and label each score with its scope. Readiness never comments on the wording of a speaker's file (PDF, PowerPoint, Canva): [it is the speaker's](../decisions.md#library-and-rundown-content) (owner, 19 December 2026).
- For a changed workflow, count the clicks, taps or keys from the normal starting point to the confirmed result. Aim for one or two for common tasks when the result and destination are clear. Take reversible defaults from context already in the product and keep an override near the result. Preserve review for ambiguous choices and changes that affect Live. Verify by performing the task through its normal entry point.

### Copy, tooltips and motion

- English UI instructions, help and operator docs follow [ASD-STE100 Issue 9](https://www.asd-ste100.org/) through [the copy guide](../ui/copy.md): one action per step, names that match the UI, and the same structure in natural Indonesian. After a guide change, run the core test `every_guide_page_follows_the_writing_rules` and regenerate the built-in guide.
- Every button except the lyric animation tiles and the background pictures has a tooltip in ASD-STE100 that names it, says what a press changes on which screens or data, and says how to undo it or that it cannot be undone ([Tooltips](../ui/copy.md#tooltips), owner 18 December 2026). `ui/test/tooltip_test.dart` and the core test `every_tooltip_follows_the_writing_rules` check it. The tiles have none on hover or focus: show guidance below or beside the grid so the picture stays visible (owner 21 December 2026).
- A window, page or question over the workspace opens with `openReview`, `confirm`, a `WorkspaceWindow` (`ui/lib/design/dialog.dart`) or an `EditorWindow` (`ui/lib/show/keys.dart`). These keep F1 to F8 and the strip of a running service in reach, and F12 goes to Live while the window waits with its work. Put it in `Overlay.of(context)`, never in the root overlay: menus and tooltips use that one to lie above every window.
- A preview on hover uses `RestRegion` (`ui/lib/backgrounds/browser.dart`): it follows a pointer that rests on a picture, not one that passes or a list that moves.
- Keep frequent actions immediate and Live commands responsive. Use motion for a change of location or state and respect the platform reduced-motion setting. Verify the same focus, outcomes and status with reduced motion enabled. Check for jumps on hover, new badges and slow responses.

### Verify the rendered interface

- Inspect the actual affected renders and exercise the interaction. Cover normal text, ID/EN, available widths, selection, disabled states, focus and panel dismissal as applicable. Verify the path back with both pointer and keyboard.
- For changed controls, verify names, focus order, dismissal, pointer alternatives and visible states against WCAG 2.2. For Flutter, check the rendered interface and the semantics tree: a browser scan covers only the exposed elements.
- Report the exact states verified and any hardware or assistive technology still unverified.
- Do not test enlarged text (150–225%): the owner ruled it out on 2026-12-13. Display scaling for other screens (`docs/ui/adaptive.md`) still applies.

## Design and verify myPlan

- Begin with [the myPlan decisions](../decisions.md#myplan-access-to-a-booth-and-releases) and the browser entry in `apps/myplan/src/app/`. Keep one chronological rundown in view, with card details beside it at desktop widths and in a bottom sheet on a phone. Keep editing, placement, operator notes and files on the selected card. Use visible labels for actions whose effects are hard to infer.
- Audit the rendered page in Chromium with keyboard and pointer at 1366 px desktop, 390 px phone and 320 px phone, with a long booth name, title and filename. Exercise opening and canceling, save confirmation, a pending booth transfer, lyric review, printing and the keyboard alternative to any drag action. Preserve focus after a panel closes or a document changes. Check sticky controls against the visible viewport.
- Apply the same visual judgment and accessibility guidance as for myPresenter, plus Apple HIG `split-views` for the workspace. Review the operator and PIC tasks independently. Mock data and local browser runs verify only specific states.
