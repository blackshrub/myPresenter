# Everything myPresenter does

315 features in 14 chapters, in the order of the work: prepare, run, stay safe, then the content, the people and the engine. This page is written by `node marketing/readme.mjs` from `marketing/features.mjs`.

[Prepare the service](#prepare-the-service) · [Run it live](#run-it-live) · [Safety and recovery](#safety-and-recovery) · [Three screens](#three-screens) · [Songs and lyrics](#songs-and-lyrics) · [Moving backgrounds](#moving-backgrounds) · [Bible and liturgy](#bible-and-liturgy) · [Design and type](#design-and-type) · [Slides and video](#slides-and-video) · [Music and sound](#music-and-sound) · [Remote and guest speakers](#remote-and-guest-speakers) · [Planning and remote](#planning-and-remote) · [Install, update, back up](#install-update-back-up) · [Engine](#engine)

## Prepare the service

- **One order from start to finish.** Build a service from segments, cards and slides. Space moves through it: next slide, next card, next segment.
- **Live and Edit workspaces.** Run the service in Live and prepare in Edit. F12 switches between them, and F1 to F6 work in both.
- **Service templates.** Keep the fixed content of a weekly service in one template. A change to it shows in every rundown made from it.
- **Ready outlines.** Start a rundown from an outline for a Sunday service, a prayer meeting, a Christmas service or a seminar.
- **Several services, one rundown.** Use the same rundown for every service of the day and reset it with Start again.
- **Content stored once.** Fix a song in the Library and every rundown that uses it gets the fix.
- **Service map.** A strip above the slides shows the finished, current and coming segments.
- **Paste a song list.** Paste titles from a chat, one per line. Each song becomes a card, in order. You choose when there are several versions.
- **Create the missing song.** Turn a title that has no match into a new song. Lyrics pasted below the title are already filled in.
- **Add from the Library.** Pick the service and segment. The app suggests a segment and marks material that is already used.
- **See where it is used.** List every card that uses a song, presentation, poster or video.
- **Move, rename, undo.** Drag a card or press Alt with an arrow. Rename a card without touching the library, and undo with Ctrl+Z.
- **Copy a layout to other cards.** Select several cards and give them all the layout of one card.
- **Notes for the operator.** The planner’s note shows on its card in Live.
- **The rundown in pictures.** See the first slide of every card as the church will see it. Move the mouse across a picture to see its other slides.
- **Planned durations.** Give each card a length and see the estimated finish time.
- **Archive.** Past rundowns move to an archive, out of the working list.
- **Search everything.** Press Ctrl+K to find songs, lyric lines, Bible verses, cards, settings, help pages and actions.
- **Instant search in a large library.** Results appear while you type. In our test with 10,720 songs, one search through the lyrics took 0.2 milliseconds.
- **The last rundown opens again.** Start the app and find the rundown you had open, unless another one is active at the booth.
- **Text cards.** Type free text as a card with its own background and layout, and keep it in the Library.
- **Segments that know their content.** A sermon segment offers presentations first. An announcement segment offers pictures and videos.
- **Check before you add.** See a text or reading on every screen, enlarged, before it becomes a card.

## Run it live

### Live control

- **One click to air.** Select any slide and it goes to the screens at once. Red marks what is live and green marks what is next.
- **A click can cue instead.** Change one setting and a click only prepares the slide. Space sends it.
- **The next line in view.** Read the first words of the coming lyric, or the title of the next card, beside Next.
- **The next slide as a picture.** The slide that Space will show stands on the right with its background, in a green frame.
- **Slides fill the centre.** The slides of a song use the whole centre, in the largest letters that fit.
- **Change it beside the slides.** Open the lyrics, background, look or song order beside the slides. The slides stay in view, and a click still shows them.
- **Jump by letter.** Press C for the next chorus, V for a verse, B for the bridge. The other parts have letters too.
- **Go to a slide number.** Type the number and press Enter.
- **Cue another card.** Prepare a card with a double-click or Ctrl with an arrow. The screens do not change until Space.
- **Look without changing Next.** Open any card during the service. Space keeps its target, and Ctrl+L brings you back.
- **A song nobody planned.** Find a song that is not in the rundown, show it, and return to the rundown after its last slide.
- **A verse in mid-sermon.** Type the verse the speaker names, press Enter, show it, then go back to the sermon slide you left.
- **The verses of the sermon, listed.** The verses written in the sermon slides are listed beside them. Click a verse to prepare it.
- **Change the song order live.** Repeat the chorus twice more or add a part after the current one, with undo.
- **Skip and restore.** Skip a segment or a video for this service only and restore it from the same menu.
- **End a segment early.** Go to the next destination now, or cue it for Space.
- **When the sermon runs long.** Add 15 minutes to the estimate without touching the timer or the playback.
- **Slide clicker.** Use a Page Up and Page Down clicker for the current presentation only, after a test of both keys.
- **MIDI and OSC.** Change slides with a MIDI pedal, pad or keyboard, or with OSC messages from QLab, TouchOSC and other programs. One key can go to the chorus, go to the next card or clear the screens.
- **Stream Deck through Companion.** A module for Bitfocus Companion puts the live controls on a Stream Deck, and its keys show what is on air.
- **Phone as slide remote.** Pair one phone with the live presentation by link or QR code.
- **Advance while typing.** F8 sends the next slide from Edit while your draft stays open.
- **Quick edits in Live.** Right-click a slide to fix lyrics, insert a slide or change the look of the card. The live controls stay in view.
- **Add cards during the service.** Add a song, text or file to a segment. It does not go on air by itself.
- **Slides that advance by themselves.** Set a slide to move on after a time or when its video ends.
- **Phone remote without internet.** If the internet is down, pair one phone on the local network with a code that is valid for two minutes.
- **Slide size in the grid.** Make the slides in the operator’s grid smaller or larger with Ctrl and minus or plus.
- **Everything returns with the next slide.** After Clear all, the next slide brings back the segment’s music, background, logo and countdown.

### Timing and loops

- **Automatic slides.** Set seconds per slide, repeat a segment and give one picture its own time.
- **Countdown.** Count down for a duration, to the start of the service or to a set time, with a message at zero.
- **Pause or hide the countdown.** Pause it while the music goes on, or hide it and bring it back at the right time.
- **Logo on chosen screens.** Show a logo during a segment, with its own position and opacity on each screen.
- **Announcement loop.** Run announcements before the service and leave with one press of Space.

## Safety and recovery

### While the service runs

- **A held key sends one slide.** Hold Space down and only one slide goes.
- **The sermon stays put.** Space does not leave a segment with a presentation. The operator selects the next segment on purpose.
- **Clear by layer.** F1 to F6 clear everything, the slide, background, graphics, sound or Stage message, even while you type.
- **Show again.** Bring back the same slide with its music, background and countdown after a clear.
- **Church logo or black.** F7 puts the logo on every screen except Stage. Press it again to return.
- **Undo in Live.** Ctrl+Z takes back a clear, a preset change or a timer reset.
- **Hide one screen.** The eye button blanks one screen while sound, countdown and the other screens go on.
- **Correct lyrics on air.** Send the fix to the screens or save it without showing it. The corrected slide is marked New version.
- **The picture stays until the next is ready.** If the next picture or video is not ready, the screens keep the one they have.
- **Recovery after a crash.** If the engine stops or freezes, it starts again and shows the last slide, at most once in 60 seconds.
- **The last picture stays through a crash.** If the engine stops suddenly, the screens keep the last picture until the slide is back.
- **The operator window can fail alone.** The screens stay on air while the operator window starts again.
- **Resume the service.** For 12 hours after an unexpected stop, the app cues the last slide, checked against the current rundown.
- **No command sent twice.** After a lost connection the app waits for the booth’s position and does not repeat the command.
- **Every command is checked.** The engine compares each command with the rundown version and position the operator saw.
- **One browser in control.** Several browsers can watch, one controls, and control can move between them.
- **Live controls above every window.** The next slide and clear buttons stay visible and usable over every dialog.
- **It asks before it stops.** Closing the app, ending Live or restarting for an update asks first when something is on air.
- **A damaged library opens its backup.** The app opens the backup when the library or settings file cannot be read.

### Readiness before the service

- **The whole rundown, drawn and measured.** Readiness draws every slide off air as the service will show it and lists what goes wrong, card by card.
- **Text problems.** Find lines that wrap, text outside the safe area, text under an LED mask and text that is too small.
- **Contrast over moving video.** Text is measured against its background, also at several moments of a video.
- **Missing files and fonts.** Find missing or broken files and repair one file for every card that uses it.
- **Language checks.** Lists spelling suggestions, words for God, verses that differ from the Bible and unchecked lyrics.
- **Two scores.** Read a Content and a System score from 0 to 100, with the open points behind them.
- **Go to the problem.** Select a finding and its slide and screen open.
- **Respects the speaker’s file.** The app does not comment on the words in a guest’s PDF, PowerPoint or Canva file.
- **System health.** Checks displays, driver, sound device, frame time, video decoding and network of the booth computer.

### Help and practice

- **Emergency on F9.** Pick what you see, such as an empty screen. The app looks for the cause and offers the fix.
- **The guide is in the app.** Read and search the full operator guide and the list of keys without leaving the show.
- **Ask.** Ask in Indonesian or English. The answer comes from the guide and from what is on air. Needs internet and an Anthropic API key.
- **Changes wait for your click.** The assistant can propose a change, but only the operator’s button runs it.
- **A 5-minute practice.** Learn the main keys on sample slides that never reach the screens.
- **Plain help texts.** Help pages follow the rules of Simplified Technical English, and a program checks them.

## Three screens

### All screens

- **Audience, Stage and Broadcast.** The same slide in three designs at once: full lyrics in the room, lower text on the stream, notes on stage.
- **Straight to the display.** Send a screen to a projector, LED processor or TV as a full-screen window without a border.
- **It never covers the operator.** When a display is unplugged its output hides, and it returns with the display.
- **Identify displays.** Show a number on each display before you assign roles.
- **NDI with transparency.** Send Broadcast as an NDI source with an alpha channel, ready to lay over the cameras.
- **Lyrics on green for a switcher.** Connect HDMI to a switcher such as an ATEM Mini. The lyrics show on green or black without a background, and the switcher puts the camera in place of the colour.
- **SDI with key and fill.** Send the lyrics through a DeckLink or UltraStudio card, with their key on a second connector for a switcher such as an ATEM.
- **OMT output.** Choose OMT in place of NDI for a screen without transparency, up to 3840 × 2160.
- **Frame rates.** Run every output at 29.97, 30, 59.94 or 60 fps from one clock.
- **Its own size, name and role.** Add outputs, name them, and set the size and role of each one.
- **Settings apply while running.** Change outputs, frame rate, NDI sound or the network address without a restart.
- **Safe area.** Set margins for each screen so text stays off the cropped edge.
- **Broadcast monitor window.** Open a large Broadcast preview, full screen or kept above other windows, while you edit.
- **Black, logo or transparent.** Outputs with an alpha channel turn transparent on a clear, so the stream never shows a black box.

### Stage

- **Three layouts.** There is a layout for the worship leader, the speaker and the host.
- **Change only Stage.** Switch the Stage layout and leave the other screens alone.
- **Messages to the stage.** Send a typed or ready message. The congregation does not see it.
- **Stage notes.** Place a prepared note in the rundown and send it when the service gets there.
- **A timer per segment.** The speaker’s timer starts with the first card and shows overtime with a minus sign.
- **Notes and the next slide.** Show the current slide, the next slide and the speaker notes from PowerPoint.
- **Build your own.** Place text, notes, clock, timers, song part, video time left or a live picture of another screen.
- **Several stage screens.** Give each stage screen its own layout.
- **Wide and 4:3 monitors.** The next slide sits beside the current one on a wide monitor and below it on a 4:3 monitor.

### Broadcast

- **Lower text for the stream.** Lyrics and verses sit low in the camera picture, separate from the screens in the room.
- **vMix and OBS cross-check.** Compare frame rate, size, sources, sound, colour, encoder and bitrate in myPresenter, vMix and OBS.
- **Fixes you approve.** One click applies a proposed vMix or OBS fix. It is logged, can be undone, and never starts or stops a stream.
- **Tally.** See when a receiver has a screen on air (PGM) or in preview (PVW).
- **Stutter warning.** Get a warning when a screen with a receiver misses more than 1% of its frames in 20 seconds.
- **Transparency test.** Send two numbered test frames to one receiver in preview to check the key.
- **Firewall fix.** The app adds the Windows rule that NDI and a speaker’s laptop need, after one confirmation.

## Songs and lyrics

### Songs

- **Paste and it is ready.** Paste full lyrics. The app finds the sections and splits them into slides that fit your real screens.
- **Check against references.** Compare a new or saved song with lyrics published online, then accept or keep each suggestion.
- **Works offline.** Add a song without internet. It stays marked Not checked until you check it.
- **Forgiving search.** Find a song by a line of its lyrics, whatever the capitals, accents, hyphens or apostrophes.
- **Section markers.** Write [Verse 1] to start a section and leave a line empty to start a slide.
- **Song order per service.** Drag, repeat or remove sections for this service. The order in the library stays the same.
- **Saved arrangements.** Switch a card to another saved arrangement of the song.
- **Two or more languages.** Put a translation under each line. The app suggests the language and finds the empty line.
- **Songs in 37 languages.** Choose the language of a song from 37, from Afrikaans to Zulu. Section names such as Coro, Strophe or 副歌 start a section too. *(In the next version.)*
- **Saves by itself.** Lyrics save as you type. A draft stays on the device for up to three days.
- **Suggested splits.** Get a proposed slide break where the lyrics do not fit a screen.
- **Chorus suggestion.** The app proposes which unnamed section is the chorus, from how often it repeats.
- **Same song, different look.** Use one song on two cards with different backgrounds and orders.
- **Check every repeat of a chorus.** Choose which time a chorus is sung and see on the Stage preview the slide that follows it.
- **Lyrics checked by a language model.** Uncertain wording goes to Claude with the published references. Without a clear answer your text stays. Needs internet and an Anthropic API key.

### Lyric motion

- **22 ways for lyrics to appear.** By line, word or letter: fades, focus, a light sweep, bounce, falling letters and more.
- **Follows the mood of the song.** The app reads the title and lyrics, in Indonesian or English, and picks one of 10 worship and gospel styles.
- **A chorus that builds.** A chorus that comes back gets a stronger treatment than the first time.
- **Vertical scroll.** Lyrics move upward, with the lines before and after still dimly in view.
- **Slow drift.** The text moves gently for eight seconds after it has appeared.
- **Its own animation for one screen.** Give Broadcast a different entrance from the room.
- **Shorter for dense lyrics.** A slide with many words uses a shorter animation.
- **Set at four levels.** Choose the animation for all songs, one song card, one slide or one screen.
- **Fast keys stay smooth.** Quick presses during a scroll continue from the current position.

### Spelling

- **Correction while typing.** Built-in rules correct Indonesian spelling after each finished word.
- **Undo that is remembered.** Undo a correction and the app leaves that word alone from then on.
- **Suggestions with one key.** Accept an uncertain correction with Alt+Enter or keep your word.
- **Protected songs.** In a checked song, a change to a pronoun or a name for God waits for your approval.
- **The same rules at every door.** Text that is typed, pasted, imported or sent through the API passes the same rules.

## Moving backgrounds

- **262 ready backgrounds.** Moving backgrounds that the app draws itself, with no video files. 150 of them are made for the church year.
- **A camera behind the lyrics.** Use a camera, an HDMI capture device or an NDI source as the background of a song. If its picture stops, the automatic background of the song takes its place.
- **24 styles of drawing.** Stained glass, line engraving, layered paper, a sea of candles, clouds and more. Change the style, symbol, colours and light.
- **Sketches and line art.** Landscapes, reliefs and plants drawn only with lines, and pencil sketches, one-line drawings, whirling skies and cross-hatching.
- **In church calendar order.** The season of today comes first, from Advent and Christmas to Good Friday, Easter and Pentecost.
- **Preview with your words.** Point at a background to see it move behind the words of that song.
- **Background maker.** Combine up to 8 layers and 6 filters from 116 patterns, 50 objects and 38 filters.
- **Every ready background can change.** Add layers and filters, or change its colours, light and motion. This includes the backgrounds of the church year.
- **Clear lyrics in one press.** The app says when lyrics are hard to read on a background. One button darkens the part behind them just enough.
- **18 variations.** Ask for 18 other versions of the background you are making.
- **Styles and moods.** In a layered background, change everything at once with 9 object styles and 26 moods.
- **Drag objects in the picture.** Move an object in the preview and size it with the mouse wheel.
- **Made by your church.** Save your own backgrounds in a group of the Library and use them on any song.
- **Safe while live.** A background on air cannot be deleted, and the app says when a save changes the screens.
- **Your own pictures and videos.** Use your own files as backgrounds, also by drag and drop in the browser.
- **A loop for each part of a song.** Name your loops after a song and its verse, chorus or bridge, and each part gets its own.
- **Light follows the words.** The light behind the lyrics is computed for the words on each screen.
- **A background for transparent screens.** Show a background on an audience screen that is otherwise transparent.

## Bible and liturgy

- **11 translations on the computer.** Indonesian, English and Chinese translations are on the booth computer and open without internet.
- **References as you say them.** Type “1 Kor 13” or “Mzm 23; 24:1”, the Indonesian short names, and get the verses.
- **Chinese Bible in both scripts.** The Union Version of 1919 (和合本) comes in traditional and simplified characters. *(In the next version.)*
- **Book names in 15 languages.** Type Juan 3:16, Johannes 3:16 or 約翰福音 3:16. The app finds the book in the translation you use. *(In the next version.)*
- **Bible translation from a file.** Add a translation that your church may use, from an OSIS, Zefania, OpenSong, USFM or JSON file.
- **Search the Bible by words.** Find a verse by a few of its words.
- **Fits every screen.** The app counts the slides a passage needs on every screen, or you choose the word where a slide breaks.
- **Verse width and font per screen.** Set the text width and font of one scripture card on one screen.
- **Compared with the Bible.** Readiness reports a verse on a slide that differs from the Bible text.
- **Responsive readings.** Start a line with Leader, Congregation or All, and it opens a slide of its own with that role.
- **One reading, several stream parts.** The room keeps the full page while the stream steps through it a few lines at a time.
- **Verse format.** Turn verse numbers and the short name of the translation on or off.
- **Saved verses.** Use a passage again from the Library.

## Design and type

### Presets and elements

- **A preset per kind of content.** Lyrics, scripture, announcements and sermons each get their own look and Stage layout automatically.
- **Compare all screens.** See the same slide on Audience, Broadcast and Stage side by side while you design.
- **Design by dragging.** Move and size text boxes in the preview, by mouse or by 1 and 10 pixels with the arrow keys.
- **Safe editing during a service.** Presets stay locked in a service until you unlock them, and one save applies to all screens together.
- **Preview or use now.** Preview a preset without changing the screens, or switch with Alt+1 to Alt+5.
- **Previous versions.** Go back to one of up to 12 earlier versions of a preset, after a comparison on each screen.
- **20 ready-made elements.** Speaker name, sermon title, verse card, song title, news ticker, LIVE badge, offering QR, countdown or welcome design.
- **Text filled from the rundown.** An element shows the speaker, topic, segment, service name, clock or countdown by itself.
- **Shapes that follow the text.** A bar or box grows with the length of a name, with set spacing on each side.
- **14 shapes.** Rectangles, ellipses, polygons, stars, arrows, hearts, bubbles and lines with gradient, stroke, rotation, shadow and blur.
- **Text backgrounds.** Put a box, a box per line, blurred glass or a soft fade behind the text.
- **One card can differ.** Change the layout or background of one card. The rest still follows the preset.
- **Copy a text style.** Copy the font, size and colour of one text box to another.
- **Speaker name and sermon point.** Show a lower third for 1 to 600 seconds, filled from the card. It never appears by itself.
- **Picture banner.** Put a PNG behind the verse text on Broadcast.
- **Copy and rename presets.** Duplicate a preset with its Audience and Stage layouts. A new name follows everywhere it is used.

### Type

- **A font list with live samples.** Search fonts drawn in their own shape and preview each one on the slide with the arrow keys.
- **15 font families included.** Use the fonts that come with the app, so another computer shows the same slide.
- **Missing font warning.** See which fonts the library uses that this computer does not have.
- **Shrinks to a limit.** Long text gets smaller to fit, but never below the size you set.
- **Styles for lyrics and translation.** Set separate fonts, sizes and colours for the sung language and its translation, on each screen.
- **Translation above or below.** Choose where the second language goes for each preset.
- **Highlighted words.** Give single words on a slide their own style.

## Slides and video

### Presentation files

- **PDF.** Import a PDF with exact pages. The text stays available for search and Stage.
- **PowerPoint without PowerPoint.** Import a PPTX of up to 64 MB with its fonts, notes, click steps and transitions. Office is not needed. Complex effects are simplified.
- **Edit the PPTX in the app.** Move or delete objects, change text and fonts, and undo, straight in the file at the booth.
- **Step back and forward.** Go through the clicks of a PowerPoint or Canva slide in both directions, or jump to a slide.
- **Missing fonts are fetched.** A missing font is downloaded from a fixed catalogue, checked by its digest and kept for later imports.
- **Canva link.** Import a public Canva design with its animations and clips, and update it later from the same link. Needs Chrome or Edge.
- **Google Drive link.** Import a PDF, PPTX, picture or video from a public Drive link. The file is scanned first.
- **Google Slides in myPlan.** Paste a public Google Slides link and get still PDF slides.
- **Pictures to slides.** Turn a set of pictures into one presentation.
- **Reorder slides.** Change the slide order of a presentation for every card that uses it, with undo.
- **Video between slides.** Drag a video between slide 5 and 6. The presentation goes on when the video ends.
- **Replace a file in place.** Swap the PDF or PPTX of a card, or only a page range, and keep the title, note and preset.
- **Browse by cover.** Pick a presentation from its cover, filter by slide text, and check each slide large.
- **ProPresenter library.** Import songs, presentations, looks and playlists from ProPresenter 7.
- **Single ProPresenter files.** Add songs from .pro files (ProPresenter 7) or .pro6 files (ProPresenter 6) without replacing the library. Chinese, Japanese and Korean words come in too. *(In the next version.)*
- **Songs from other programs.** Move your songs from OpenLP, EasyWorship, FreeShow, OpenSong, OpenLyrics and ChordPro. The app finds the programs on the computer and skips songs that you already have.

### Pictures and video

- **File types.** PNG, JPG and WebP pictures and MP4 video. On the booth also Hap Alpha, ProRes 4444 with transparency, HEVC and H.264.
- **Trim on a timeline.** Set start and end with I and O or exact times, and zoom in on a short selection.
- **When the video ends.** Hold the last picture, loop, or go to the next card.
- **Volume, fades and fit.** Set clip volume from 0 to 150%, sound fades of up to 5 seconds, and fit or fill.
- **Silent check.** Preview a clip in the app without sound and without touching the screens.
- **A new cut while on air.** A saved trim does not interrupt the clip. You choose when the new version plays.
- **Loops without a gap.** The next pass of a loop is decoded before the current one ends.
- **Prepare media in the service.** Choose a file during the service and it becomes the next cue.
- **Send from the browser.** Upload pictures of up to 24 MB and videos of up to 512 MB to the booth from the Web app.
- **Media collections.** Group pictures and videos in collections.

## Music and sound

- **Music for a segment.** Play a list of tracks for a whole segment, with shuffle and a crossfade of 0 to 20 seconds.
- **Music makes room for video.** Music pauses for a video with sound and goes on at the same point.
- **Level meter.** See the level after the volume control, an amber warning near full scale and a Clip mark.
- **No-device warning.** See an amber triangle when sound plays and no device carries it.
- **Device, channels, delay, gain.** Choose the sound device and set its channels, delay and gain.
- **Reconnects by itself.** The app looks once a second for a sound device that went away and opens it again.
- **Sound in step with the picture.** Audio follows the video’s frame clock and is resampled to the device’s own speed.
- **Sound over NDI.** Send the sound with an NDI output, or switch it off when the mixer has it already.
- **Test sound.** Play a test sound from setup or from the audio settings.

## Remote and guest speakers

- **myPresenter Remote.** Give each speaker a 4-character code or a QR. They open it in the app for Android or iPhone, or in a browser, without an account.
- **Send slides from home.** The speaker uploads or replaces material before the service, also when the booth computer is off.
- **Rehearse.** The speaker practises on the phone with private notes and a duration.
- **Control only on their turn.** The phone moves slides only while the speaker’s own card is on air.
- **Get ready.** The phone tells the speaker two cards before their turn and vibrates once.
- **Speaker view.** See the current and next slide, the timer and where the service is.
- **The speaker’s laptop without a cable.** Show a guest’s laptop with sound through Chrome or Edge and a 4-digit code. Nothing to install.
- **Direct path first.** The picture goes straight over the local network when it can, and through a relay when it cannot.
- **The laptop drops, the picture stays.** The screens keep the last picture and the laptop connects again by itself.
- **Never on air by surprise.** The laptop shows only when the operator selects its picture. The page tells the speaker when it is on air.

## Planning and remote

### myPlan

- **One app on Web, iPhone, iPad and Android.** Plan a service on any device with the same screens and data.
- **Plan while the booth is off.** Build the rundown at home. The booth receives it when it connects, outside a live service.
- **Songs, lyrics and verses.** Search and edit the church’s songs, set their order and add readings from 11 translations.
- **Attach files to a card.** Send PDF, PPTX, pictures and video from the device, a Drive link or a Canva link.
- **Uploads that resume.** An interrupted upload goes on from the last saved part and is checked with SHA-256.
- **Virus scan.** The server scans each uploaded file before a booth gets it.
- **Conflicts per field.** When planner and operator change the same card, both values are shown to choose from.
- **See what reached the booth.** Tell apart a draft, a copy on the server and a file the booth has received.
- **Preview the service.** Go through the planned service and its slides without touching the live screens.
- **Print and export.** Print a short or detailed run sheet, save it as PDF or export CSV.
- **Speaker links.** Share the speaker’s Remote invitation as a link or QR.
- **Sign-in by phone number.** Planners sign in with a one-time code, and an admin gives and withdraws access.
- **Delete requests.** A planner asks to delete a rundown the booth has worked on, and the operator decides.
- **Team rules and reports.** Planners accept team rules and can report a problem to an admin.
- **Placement note.** A planner can say where an item belongs, before or after another card.
- **Receipts on the phone.** The planner’s phone can report when the booth has received a file.

### Operator in the browser

- **The same app in the browser.** Open the booth’s operator app in a browser with an access ID and a passcode.
- **Watch, prepare or control.** Follow the live pictures, edit the rundown, or take control from another room.
- **Smaller pictures on slow links.** Preview pictures adapt to the connection, and a slow upload does not hold up a click.
- **Device list.** See the browsers and phones that are connected and disconnect one.
- **Off switch.** Turn remote access off on the booth computer. The choice is kept.
- **Access log.** See when myPlan or a browser opened the booth, and from which device.

## Install, update, back up

### Updates, backup, security

- **Updates on your terms.** The app downloads updates in the background and installs only when the operator restarts.
- **Download only what changed.** An update reuses unchanged files from the last package. It saves a lot on Windows and little on a Mac.
- **Signed updates.** Each update is checked against an Ed25519 signature on the booth, also from a USB folder.
- **Offline update.** Update a computer without internet from a folder.
- **Nightly backup.** The library is copied every midnight and before each update.
- **myPresenter Sync.** A separate program saves texts, settings and the coming service to the cloud, and waits with media during a live service.
- **Restore while running.** Restore a backup from Settings without reinstalling.
- **Move to a new computer.** Transfer the library over the local network, by cloud for 6 hours, or on a drive.
- **Closed by default.** A new installation accepts API connections only from its own computer.
- **The token never travels.** Clients prove the token with a challenge and response.
- **Limited browser rights.** A browser operator can send only the commands on an allowed list.

### Installation

- **Windows, macOS and Web from one codebase.** The same operator app on Windows x64, macOS 13 or later and in the browser.
- **Apple silicon and Intel.** One installer package holds both Mac versions.
- **Nothing else to install.** The installer brings the engine, FFmpeg, NDI, the PDF reader, Bibles and spelling data.
- **No administrator needed.** Install on Windows without administrator rights.
- **The screens outlive the window.** Close the operator window on a Mac with Command-W and the screens keep running.
- **Start at sign-in.** Let the app open when the user signs in.
- **Checkable downloads.** The download page lists version, size and SHA-256 digest of each installer.

### Language and comfort

- **Indonesian and English.** The operator app, the guide, myPlan and Remote come in both languages.
- **Your own shortcuts.** Change the keys for Live and Edit.
- **Larger text, high contrast, less motion.** Adjust the operator window without changing the screens.
- **Clock in the computer’s format.** The stage clock follows the time format of the computer.

## Engine

### How the engine works

- **Drawn on the GPU.** A Rust engine draws every screen on the GPU through Vulkan, DirectX 12 or Metal, and reuses finished layers.
- **Text from curves.** Letters are computed from their outlines on the GPU, so they stay sharp at any size.
- **Exact frame clock.** Every frame has a fixed due time, so 29.97 fps does not drift during a long service.
- **Still pictures cost little.** An unchanged screen is not drawn again, and NDI gets it about once per second.
- **NDI without the alpha load.** Screens without transparency are sent without the alpha plane, which saves work at both ends.
- **NDI off the frame clock.** Separate workers compress and send NDI, so a slow receiver does not delay the drawing.
- **Video decoded on the GPU.** H.264 stays on the GPU with Vulkan Video. HEVC can use NVDEC on NVIDIA cards. Other files use FFmpeg on the CPU.
- **Hap Alpha direct to the GPU.** Hap Alpha frames go to the GPU in compressed form.
- **Decoders that let go.** A decoder that is no longer used is released after half a second.
- **When GPU memory runs out.** The background on air stays, and the app tries again every two seconds.
- **Previews through shared memory.** The operator’s monitors read the real output pictures, and a slow window never blocks the engine.
- **Files never on the frame thread.** Saves, backups and the opening of video and sound run on other threads.
- **One supervisor.** A small program watches the engine and the window and restarts the one that fails, after 1 to 30 seconds.
- **A local flight log.** The booth records timings, positions and command types for diagnosis, without texts, paths or addresses.
- **The Mac display stays awake.** During a presentation the Mac app tells macOS not to turn off the display.
- **A clean cross-dissolve.** A fade between two slides is never darker than either of them.

### For developers

- **One API for everything.** The operator app itself uses the same WebSocket API that other tools can use.
- **Binary or JSON.** Speak Protobuf for speed or proto3 JSON for quick scripts.
- **Stable versions.** Within a major version the protocol only grows by additions.
- **Resume after a drop.** A client that reconnects gets the missed events or a new snapshot.
- **Edits that cannot clash.** Each edit names the revision it was based on, and an old one is refused.
- **Live telemetry.** Follow position, timers and output state, at most once per frame and without a backlog.
- **Real output pictures.** Ask the engine for the picture of any slide on any screen without going on air.
