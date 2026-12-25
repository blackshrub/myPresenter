# Product decisions for myPresenter and myPlan

These are the decisions of the church that uses myPresenter every Sunday. Read the part that touches your change. Names in **bold** are the texts on screen. Open work is in the [issues](https://github.com/blackshrub/myPresenter/issues).

## One frontend per product

**15 December 2026.** Develop once, review once, then build and release for every platform of the product. A design in which people write, align or review the same change by hand in several frontends is rejected. Sharing an API or a component library is not enough.

| Product | One source for the interface | Targets |
| --- | --- | --- |
| myPresenter | Flutter in `ui/` | Windows, Web and macOS |
| myPlan | React Native, Expo and TypeScript, with React Native Web for the browser | Web, iOS and Android only |
| myPresenter Remote | The [web portal](../gateway/phone.html) and the [React Native and Expo app](../apps/remote/src/app.tsx) | Web without installation, and one app for Android and iOS |

**Exception for myPresenter Remote, 16 December 2026.** It has two frontends. A browser can still open an invitation directly, and Android and iOS share one native interface. The same gateway controls invitation codes, access per device, material, turns and control. Both frontends follow the position and timer of the booth. Test the same flows in both before a release.

- Keep screens, navigation, business rules, state, validation, text, translation and data contracts in one place per frontend. Adapt the layout to the space and the input method inside the same components.
- Limit platform code to packaging and device adapters: file picker, share menu, permissions, storage, connection and physical outputs. The same task gives the same result everywhere. If a platform cannot do a task yet, record the gap and close it before the feature counts as ready.
- One change has one review, one shared set of scenarios and one release process per product. Run the same scenarios on every active target, add device tests for the parts that use the device, and put the results in one report.
- Build every artifact from the same commit, product version and API contract. Hold the release when one active target fails or differs. Prepare all artifacts before you publish, and coordinate the app stores so that a feature arrives everywhere together. Since myPresenter 0.4.1 this covers Windows, Web and macOS.

## Workflow and language

- Operators prepare the rundown, lyrics, verses, slides and media. The outputs are the audience screen, Stage and Broadcast. vMix and OBS handle cameras, switching and streaming. Musicians keep chords and transposition in their own tools.
- Live shows the current cue, the next one and the position in the service. The segment map above gives the time. The sidebar opens segments and cards. Edit is for preparation, settings and previews. An operator can prepare unexpected material and return to the cue without sending that material to the screens.
- Give each task one entry point. Open the destination, focus and choice that fit the context. Use sensible defaults, show the main action, and open advanced settings on request. Aim for one or two actions when the destination and effect are clear.
- Use icons that people recognise, targets that are large enough, and text where it explains the effect. Keep keyboard focus, the selected state and help for long text. Prefer two lines with details that open. Motion is short and follows the reduced motion setting.
- English follows ASD-STE100. Natural Indonesian uses the same structure. Check the rendered screen, and the flow with keyboard and text scaling.
- **Readiness** is the one place for the scores of content and system, the findings and the fixes. A score can reach 100 when the findings are solved. An icon and a label go with each colour. The bar above says **Ready** or the number of things to check. The two scores, NDI and alpha are inside the panel. One missing file on several cards is one finding with one fix. Keep an entry to this panel in each workspace where it matters.

## Slides during a sermon

- While a segment with a presentation is on air, the operator must click a slide or card to move to another segment. Space, arrows, slide numbers, the queue and automatic advance stay inside the segment. The operator can play an inserted clip in the same segment. Opening a card changes only the preview.
- This limit does not apply to announcements (19 December 2026): a segment that receives announcements, has a name for them, or advances by itself. Music in a segment does not change the limit.
- [A slide remote](guide/en/02-going-live.md) controls the slides of the **Presentation** card on air. Test its buttons in that panel before you turn the remote on. Page Up and Page Down keep working while the operator has Edit open in the active app.
- **Arrange slides & videos** keeps an order for this rundown only. Open it from the presentation card or from its inserted video. Each animation step follows its slide. The operator starts the video. The **Speaker remote** is active again when the presentation continues.
- Only the engine decides the next or previous page. Each step must match the visit of the card and the confirmed page. A change of card or a lost connection stops the remote. Never pass a remote button on to a general rundown command.

- The verses of a sermon stand in a panel beside the slides, and the slides stay in the centre while a verse is on air (25 December 2026). The slide to which Space goes back has the label **Return here**. The panel reads references only from the text and notes of the file, never from speech. The time of the sermon runs on during a verse.

## The workspace

- The existing design stays the base: rundown left, slides in the centre, screens right (25 December 2026). Five developments came on top of it: the slides fill the centre, a panel stands beside the slides, the verses of a sermon stand there too, Edit shows pictures, and the row of segments shows the time.
- The grid chooses the largest words with which every slide of the card is visible. A size that the operator picks with Ctrl+ or Ctrl- stays.
- Background, card appearance, song order and lyrics open beside the slides, so the rundown stays in view. A change to the card on air reaches the screens only through **Apply to Live**.
- Edit opens with pictures in a window of 1200 epx or more: the first slide of each card on its own background, at the size with which the whole service fits. The list stays one press away.
- Nothing moves under the pointer in Live, because a click there is live. Panels open only through a press, or together with the card that the operator opens.

## Space in a repeated segment, and music after a cleared screen

**19 December 2026.** Both came from a report at the booth.

- Space always moves forward: slide, card, then the next segment. **Repeat segment** controls only automatic advance. On the last slide, Space shows the next segment. When nothing follows, Space returns to the start of the segment. **Next** names the destination of Space, and the note above it names the card that goes on air when the time ends.
- After **Clear all**, the next cue in the same segment starts the music, background, logo and countdown that were on. The song starts from the beginning. The countdown shows the time as if it was never hidden. What the operator stopped before stays off, and so does the Stage timer. **Show again** says "Music starts again" before the operator presses it.

## Results of the operator audit

**22 December 2026.** The result of an audit for a single operator.

- **Clear all** (F1) is the only clear button that is always visible. **Clear slide**, **Logo** or **Black screen**, and F3 to F6 are in the "…" menu next to it. F1 to F7 keep working.
- While the screen is empty or covered by the logo, the large button is **Show again**. That button and Space show the same slide, also after F7.
- After F3, **Background off** is visible in the title of **Audience** until the background returns. That button and F3 both bring it back.
- A click on a slide or an output button returns focus to the workspace, so Enter does not repeat the click. People who use Tab keep Enter and Space on buttons.
- During Live, the file check still runs by itself after a change in the rundown. Cards in Live use the same mark for a missing file as cards in Edit.
- Each screen has one name: **Audience**, **Broadcast** and **Stage**. A name that a church typed itself does not change.
- **5-minute practice** is offered next to **Start** until the operator finishes or hides it, and always at the top of **Help**. The offer does not appear during Live.
- When lyrics on air are corrected, **Apply to Live** is the main button: it is read first and owns Ctrl+Enter. **Save without showing** stays as the second button. One press is enough. A confirmation appears only when a pronoun changes or another operator changed the same song.
- The panel for adding songs stays open after a song is added. No song is selected before the operator searches or chooses.
- In search, results that open a place are above actions that change a screen. A name or shortcut that is typed exactly stays first.
- The settings for the music, background, logo and countdown of a segment have one entry, **Music, background & countdown**: an icon on each segment row next to the three dots, and a text in that menu.
- The rundown in Edit is one table. Segments and cards use the same columns, and their buttons have a fixed place on the right. Do not add a button whose place depends on the length of a segment name.

## Invitations to myPresenter Remote

**16 December 2026, for Web, Android and iOS.** A guest speaker and a regular speaker need no account. The first time, the speaker enters a code of four characters or scans a QR code. An invitation link opens the same event in the app when it is installed, or in the browser.

- **One invitation per speaker in a rundown.** For three speakers the planner shares three codes. A speaker with two sessions can have both presentations on one invitation. Speakers go straight to the event and choose no role.
- **One code per presentation card.** The desktop app and myPlan share the same invitation. A speaker can send or replace material before Live and after End Live, also when the booth is closed. During Live, show the progress of the rundown and enable the controls when the turn comes. Keep the event in the list on the device. The identity of booth, rundown and card decides where an upload goes, never the title or the Live state. A temporary QR code ends with its remote session.
- **The event summary is read only.** Show the order and names of the segments. Mark the segment on air and the speaker's own turn. Only the active segment shows progress: the song title and "Song 4 of 5" in worship, number and count for announcements, the remaining time from the player for a video. For a prayer or another speaker, the segment name is enough. Say how many segments come before the speaker's turn, and tell the speaker when the turn is next. Follow the position that the booth confirms, including skipped sessions. When the position is uncertain, show no estimate. The gateway sends only this summary and the speaker's own session. Internal notes, other cards and other speakers' material stay private.
- **Control follows what is on air.** Before Live, a speaker can send or replace material and practise alone. When the first segment goes on air, changes by speakers are locked. A speaker who waits sees a standby state. The remote is active only while the presentation card of the invitation is on air. The operator decides the change of session and starts inserted videos.
- **The rundown stays on the device.** One device can hold events of several booths. Update the schedule in the same entry. When only one event is Live, open it at once. Keep finished events in the history. A lost connection does not delete them.
- **A code only connects a device.** Limit attempts and the lifetime of a code. Store a separate credential on the device, so that access continues after the code expires. After a new phone or cleared app data, open the invitation again.
- Removing an event from a device removes only local access. Material in the booth and access on other devices stay. When the planner closes an invitation, stop access for all its devices. When the operator deletes the rundown, remove the entry from all devices at the next sync.

## Compatibility with ProPresenter

**16 December 2026.** When a function of the engine has no operator control, look for its origin in the [ProPresenter importer](../engine/src/import/propresenter.rs). Do not add an editor for a function that only comes from ProPresenter. Keep the controls that people use, the data when a file is saved again, and the behaviour on air. This covers labels, notes, stage-only destinations and slide automation. Keep imported functions apart from native ones in the [operator contract test](../ui/test/operator_contract_test.dart).

## Library and rundown content

- The operator creates and deletes rundowns. Do not offer an archive, a restore of rundowns, or a mark for verified songs. Keep the old import status. After a template is deleted, the content of each rundown that uses it stays. Refuse to delete a library source that is in use. Protect Live material.
- **Planners who delete a rundown (17 December 2026).** A planner may delete a rundown that only planners changed in myPlan and that has no speaker files or invitations. For any other rundown the planner asks for deletion, and it stays in the booth until the operator chooses **Delete rundown** or **Keep rundown** in Edit. Only the operator deletes templates. A Live rundown cannot be deleted.
- The planner's script and the language of singing belong to a card. A change in the script keeps the slides. The operator prepares slides separately. Use the language of singing when a new translation is opened from the card, and keep the language that a multilingual song already has.

Each card with material refers to a source in the library, and its kind follows the source. The segment decides the order of events. In an announcement segment, a single poster or clip goes to **Posters & videos**. A series of pictures that is imported as slides goes to **Presentations**. A PDF always goes to **Presentations**, also a PDF of one page.

The words in a speaker's material belong to the speaker (19 December 2026). myPresenter does not check, correct or send the words of a PDF, PowerPoint or Canva file to Claude for spelling. Readiness gives no advice about spelling, words for God or verse texts on a **Presentation** card. Findings about files, fonts, pictures and screens stay. The reason was a PDF with "ISO" that got the advice "Iso".

- **Songs** keep the title, lyrics, song map, slide breaks and default order. A rundown can have its own order for each use.
- **Presentations** keep slides from Canva, PowerPoint, PDF and pictures. The **Speaker remote** follows this kind.
- **Backgrounds** keep pictures and motion backgrounds, including CMG downloads. **Posters & videos** keep material that is a cue of its own. Categories have one level. File type and role are separate: an MP4 can have both roles.
- **Liturgy** keeps the church's version of the creed, litanies and responsive prayers. Paste the text to see the slides. A line that names the leader, the congregation or everyone together starts a slide. A new paragraph starts a slide and keeps the role. The words follow the text that the operator saved. Liturgy uses its own text settings until the operator picks a preset or customizes the card.
- Text that is added to a rundown is also kept in the library. Select the card to set its background or to open **Customize for this card**.
- **Find Scripture** accepts references, ranges and words. Adding a verse from **Add content** opens the same search with the segment as destination. A saved verse can be used again from the library. **Verse format** controls the verse numbers in the text and the short name of the translation in the reference. Preview and saved slide use the same choice. Translations come from local data. The import keeps the position of all 31,102 verses in 66 books.
- The preview shows how a verse is split. Measure each output in its own format. The operator can split a verse over two or three slides. The text follows the source, and each part keeps its reference. Broadcast can use a transparent PNG with two fields, verse and reference. Stage keeps its own format.
- **Verse numbers follow the printed Bible** (owner, 25 December 2026). TB and BIMK have the chapters and numbers of LAI, where the title of a psalm counts as a verse: Psalm 51:12 there is Psalm 51:10 in an English Bible. A reference is looked up in the numbers of the chosen translation. Marks of a source file never reach a screen.

## Refine lyrics

- Analysis starts when a title and raw text arrive for the first time. Keep every part, order, word and break that can be proven. Recognise metadata and repeated parts. Measure slide breaks against the outputs. An online check starts with the sources that fit. Use AI, when it is available, only where the evidence is not enough. Leave a suggestion when readings differ. Say when the computer is offline or nothing matched. Saving waits for the first analysis.
- Without internet an operator can still add a song. It is marked **Not checked** until the online check answers (17 December 2026).
- The app opens with the rundown that was open last, also when its date has passed (17 December 2026).
- For a song that is already arranged, the operator chooses **Refine lyrics**: everything, the writing, the song map, or the slide breaks. Each suggestion has one action and shows its place. Changes by the operator and an order that was made before stay the reference. A late answer never overwrites newer edits.
- myPresenter and the myPlan service use the same Rust pipeline. myPlan shows the same choices, suggestions and states. Keep the output profile in sync, so that slide breaks fit the booth.

## When the app stops by itself

**22 December 2026.**

- After a crash the last slide returns without the operator, with its preset and the outputs that were hidden. This happens at most once a minute. When a crash repeats within a minute, the screens stay empty and the operator shows the slide, so that a broken slide does not repeat forever.
- Only a slide that was on air from the rundown returns. A cleared screen, a video and a card with a duration do not play again. A slide whose content has changed does not return either.
- An output that stands still for 10 seconds counts as stuck. The app restarts the engine and follows the rules above.
- An operator window that fails to reopen does not stop the outputs. The app tries again until it opens.

## Cards, presets and outputs

### Rules for the panels on the right

**22 December 2026.** All panels on the right are compact, predictable and aligned. A new panel follows the same rules.

- One list of settings per card, in a fixed order. A song has motion background, look preset, song order, then language. A row opens its choices directly. Do not add a fold that holds one choice.
- The command to edit a preset is below the preset choices, not next to its row.
- The slide switcher is always arrow, position, arrow (`SlidePager`).
- **Add content** always has the same order: kind, search, grid of sources, results. Source buttons have equal width and do not move when a shelf is empty.
- A preview uses the full width of the column. A warning appears on the row below it, so that settings do not move.
- Each level of a panel uses one form of title: back arrow, name, then the destination or the number of slides on the right.
- An unfinished search in **Add content** returns when the same segment opens again. Its text is selected, so typing replaces it.
- A choice that ends with "…" opens another window. A row without a value says **Not chosen**. A choice that follows the kind of content says **Automatic**.
- A button's explanation appears on hover, or when Tab or the arrows reach it. A click or a menu that closes does not show it.
- In the layout editor, the background is always on top for every kind of content. The content of the selected element comes first, then its animation. The scope label names what it covers, such as **Background and animation for**, because text always applies to the whole card. One thing has one name in the list, the row and the title.

### Presets and outputs

- Visible labels follow the operator's task. The built-in presets are for songs, Scripture, posters and videos, and sermon slides and presentations. Ids and names in older documents stay readable. Built-in presets can be edited but not deleted. A variant starts as a new preset from the selected one.
- Each kind of content has a default preset, which the operator can change. **Automatic** reads that choice when the cue plays. A card can change the preset for all its slides. Select several presentation cards to apply a choice as one change.
- A card that sets only its own background or animation follows its preset for everything else (23 December 2026). A change in the preset shows on that card at once, also on air. Another preset does not remove the card's background. An older card with a copy of a preset follows it again when the app opens, as long as its content equals that preset or one of its earlier versions.
- **Customize for this card** saves local settings without a named preset. A card whose text or position changes here has its own layout and no longer follows the preset. The same editor shows each output and has the canvas, position, size, vertical pin, colour, text, PNG pictures, layer order, opacity and text source. Stage has its own layout.
- Point at a monitor to hide its picture with the eye icon. A crossed eye stays visible until the operator shows the picture again. The menu uses the same state and command. The change takes 220 ms. Broadcast with alpha becomes transparent. Sound continues. The screen returns to the current slide.
- The number of outputs follows the booth. Name, resolution, destination and role are set per output. Stage is a role that one or more screens can have. The morning services of our church use three outputs: Audience with lyrics and motion background together, Stage with the stage layout, and Broadcast with text over the camera. Another booth can use one output or add more. An internal id stays when a name changes, so that presets keep working.
- Use real alpha for a lower third and for a PNG over the camera. Chroma key helps only when the source has a colour to remove. Treat it as an effect on that material if a real case appears; OBS already has the effect.

## myPlan, access to a booth, and releases

- Planners use **myPlan** at **plan.gkbj.org** to create and edit rundowns, print, export, add songs and lyrics, and attach PDF, pictures and video. Templates are shared in both directions. Notes and placement follow the card.
- **Assume that the booth computer is off during preparation.** Planner and operator never need the app open at the same time. After the first setup and sync, planners work on the copy on the server. Save, check and process in myPlan while the planner is connected. Distinguish a draft on the device, saved in myPlan, and received by the booth. When the booth returns, send changes by itself, keep conflicts for review, and protect a Live service. The booth keeps a local copy to present from. Test a new preparation feature with the booth off from before the planner opens myPlan until after it is closed.
- Planners sign in with a phone number and a one-time code. An administrator gives access. After the planner enters the Access ID and passcode of a booth once, myPlan remembers the booth, its private alias, the online state and the last time it was seen. Access lasts until it is revoked. An operator can disconnect one device without affecting others.
- myPresenter on Windows, macOS and Web share a frontend. A browser reaches the booth with an Access ID of six characters and a passcode of four digits. Older codes still work. The booth has one switch, on by default, and a log of myPlan and Web access.
- Rendering and cues come first. Network, lyric search, preview decoding and copying run in workers with bounded queues. A poster appears first, and a moving preview plays only for the active choice. Test Windows, vMix, NDI, Stage, memory and graphics card for hours before you call a booth ready.
- **A finished change is released without asking the owner** (owner, 25 December 2026). Every target passes its checks first.

## Our own engines, and the others

The owner asked on 24 December 2026 to look at every engine and to build our own where it would be far better. A part becomes ours when the operator or the church would see the difference, and when we can measure it.

| Part | What does the work | Our own? |
| --- | --- | --- |
| Text and pictures on the screens | Our renderer: letters are drawn from their curves on the graphics card, at any size | Ours. wgpu stays below it, because it speaks to Direct3D, Metal and Vulkan. We always use its newest version |
| Search in the library | Our index: the songs of every word are ready, and "segala" finds "s'gala" | Ours. The method comes from the word index of [Mailwoot](https://github.com/blackshrub/mailwoot). That index itself finds only the beginnings of words, so it would miss songs |
| Storing the library | SQLite | No. The library is in memory, so a slide change never waits for the store. A save takes a few milliseconds, and most of that is the disk itself |
| Decoding video | FFmpeg and the decoder in the graphics card | No. The work happens in the chip, and a program of our own would use the same chip |
| Sound | Our mixer, on cpal for the devices | Ours |
| NDI | The library of the makers of NDI | No. The protocol is theirs, and only their library gives every receiver the picture |
| OMT | The open protocol, encoded on the graphics card | Partly. `third_party/vmx` holds our copy of the encoder |
| Operator window to engine | Our protocol, with previews through shared memory | Ours |
| After a crash | A starter program that starts the engine again with the same slide | Ours. Next step: the last picture stays on the screens in between |

## Streaming, for a later phase

- Today myPresenter sends content with alpha to the broadcast computer, and vMix or OBS mixes cameras and sound before YouTube.
- A later phase can add a streaming choice: take one camera or the programme of a switcher, choose the sound, combine it with our graphics, and send it over RTMPS. Encoding and transport run in a separate process with a bounded queue. A stalled or broken encoder must leave cues, Stage and the audience screen running. Before it grows, test sync, headroom of the graphics card, a lost camera, reconnection, recovery of the encoder and an unlisted broadcast.
- Start with FFmpeg and the hardware encoders of Windows, and compare Smelter as a separate process for several sources.
- Several destinations can use a relay with one uplink. For recovery from network trouble, study a bounded local buffer, stored fragments, resending, cloud playout and the effect on latency. Measure capacity and cost before choosing a service.
