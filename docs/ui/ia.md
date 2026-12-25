# Information architecture, screens and flows

How the operator UI is organised, what each screen holds, and how the top tasks are done, with the keyboard path for each. Rules and sources: [guidelines.md](guidelines.md). Visual tokens: [design-system.md](design-system.md). The prototype implements Show, Plan, Edit and a static Screens page: prototype/index.html.

Owner decisions of 2026-12-11 are built in: own design system (A), click on a slide goes live, English default, no light theme, ProPresenter's keys, Clear all includes audio, vMix tally and NDI receivers shown, group jump letters on, edits to the song on air reach the screens as you type. Practice mode is still open. Window sizes, scaling and output setups: [adaptive.md](adaptive.md). First run and Settings: [setup-and-settings.md](setup-and-settings.md).

## The model in one paragraph

The booth core owns the show. **Live** runs the service. **Edit** prepares the rundown and its content. The title bar keeps both modes, search and Readiness in reach. The footer keeps output controls in the same place in both modes. F1–F6 work while typing. Space and the arrow keys move through slides in Live when focus is outside a text field or menu.

```
Window
├── Title bar    Live · Edit │ Search (Ctrl+K) │ Readiness · Help · Settings
├── Live         Rundown │ Cards │ On air and Stage timer
├── Edit         Library and rundowns │ Storyboard │ Card details
│   └── Editors  Lyrics · Display presets · Outputs
├── Footer       Status and Undo │ Tools and next cue │ Clear all · Hide slide · More
└── Overlays     Search, Help and dialogs
```

Settings (this computer's displays, outputs, audio, remote control and backup; the operator's language, click behaviour and keys) open with the gear in the title bar or Ctrl+,. They are an overlay page, not a workspace, because nobody visits them during a service. First run sets the same things up on a new computer. Both: [setup-and-settings.md](setup-and-settings.md).

## Words the UI uses for things

| Thing | Name in the UI | Notes |
| --- | --- | --- |
| Content stored once | library (Pustaka) | songs, readings, decks, pictures, videos |
| The pattern of one kind of event | template (Templat) | "Ibadah Minggu": segments and the content that stays |
| One dated event made from a template | rundown | "Ibadah Minggu · 14 Des 2026"; never "playlist" (owner) |
| A part of the event | segment (Segmen) | Pre-service, Opening, Praise & Worship, Firman, Penutup, Pengumuman |
| One piece of content in a segment | item; a card on screen | the same card in Live and Edit |
| What is on the screens now | live / on air | tag LIVE, red |
| What Space sends next | next | tag NEXT, green |
| Removing a layer from the screens | clear | never "delete" or "hapus" |
| What all three screens show | display preset (Preset tampilan) | was "look"; one preset covers Layar jemaat, Broadcast and Layar stage |
| The three screens | Layar jemaat, Broadcast, Layar stage | the same words in both languages |

## Screens

Layout v2 (owner, 2026-12-11; prototype "myPresenter operator layout v2", canvas artifact Ghjzswvh94AmjSkbUP8W1J). One grid ([design-system.md](design-system.md#layout-grid-layout-v2-owner-2026-12-11)), two tabs of equal size at the top left: **Live** and **Edit**, switched with F12. The service map under the title bar is the master: the rundown's segments in a row, with done marks and how far the segment on air is.

### Live (F12)

Live is for picking and clicking cards, and for the strip's tools. A quick change to the card in view opens beside its slides.

- **Left rail: the rundown by segment.** Segment rows open or closed (done segments close themselves), item rows with type icon, name and "Lyrics · 8 slides · arrangement"; LIVE on the item on air, NEXT on the item Space goes to when it is another one, a check on items done in this run. Click or ↑/↓ shows an item without sending anything; Enter or a double click cues its first slide.
- **Centre: the item, shaped by its kind.** A 40 px header (name, kind and count, slide size), then the cards: slide cards for presentations, one card for a picture or video item. The slides fill the centre with the largest words that fit ([adaptive.md](adaptive.md)). NEXT is marked in the grid, also when Space crosses into the next item (its first slide joins the grid). A video that plays once shows its name, place and length with Start again (no pause: the renderer cannot hold a video). When the item shown is not on air, one line says so with "Show the live item" (Ctrl+L).
- **Beside the slides: one panel at a time.** Background, Card appearance, Song order, Edit lyrics or Verses. The rundown and the monitors stay in view. In a narrow window the panel takes the place of the rundown. A saved change to the card on air reaches the screens with **Apply to Live**.
- **Verses, beside a presentation.** Opens by itself in a sermon segment. It lists the passages that the file names and the readings of the segment, and it has a search field (Ctrl+K goes there first). A click shows a verse, a right-click or Enter prepares it. The slides stay in the centre, and the slide to which Space goes back says **Return here**.
- **The row of segments** also shows the time: what is left of the segment on air, when the next segments start and when the service ends. It needs a duration on each card.
- **Right rail: the multiview.** Under it stands the picture of the next slide.  Layar jemaat and Broadcast at full rail width, Layar stage at 4:3 with the item's tools beside it (a song's arrangement, a countdown with "Then Space sends …"); at 1366 Broadcast and Layar stage share a row. Each monitor's label carries its tally once (vMix PGM, receivers, or an amber "No receiver").
- **Live footer.** Keep the next cue visible beside Display and Message. Show the audio button while sound plays or the audio panel is open. Esc closes the open panel. Start saved music from **Music and audio** in search. Start a speaker timer from the Stage monitor.
- **Output controls.** Keep **Clear all** and **Hide slide** at the right. Show the menu beside them when a background, independent graphic, music track or Stage message is active. Each choice names its effect. Show shortcuts in tooltips and menus.

### Edit (F12)

Edits apply at once, except display presets and outputs, which wait for Apply and keep Undo.

- **Left rail:** New rundown (from the template, next Sunday's date); Rundowns; Templates (+); Screens: Display presets (one row per preset when open) and Outputs; the archive of imported ProPresenter playlists.
- **Centre: the storyboard.** With pictures in a window of 1200 epx or more, and as a list below that or by choice. The pictures show the first slide of each card on its own background, in blocks per segment with the planned start and length, at the size with which the whole service fits. The pointer moves through the slides of a card. The list has one row per segment (name, item count or "From template", rename, ↑ ↓, remove), item cards in the same component as Live (first slide over its background, the background file's name, Remove or the template's lock). Empty segments show a card that says what goes there (decks, pictures and videos, songs and readings). Delete and Ctrl+Z, Alt+←/→ or drag to move, Check rundown, "Segment" adds one.
- **Right rail:** On air, small and read only; then **Item** (the clicked card as Layar jemaat shows it, its display preset with Change, background with Replace, arrangement, "In Live: a card in …", the slides) or **Library** (search, Add into the segment that takes the kind, Picture or video… copied into the library's media folder, Import deck…).
- **Display presets:** the preset's three screens side by side over the look and stage layout editors, Apply with Undo, locked during a service.
- **Lyrics** (Ctrl+3, Ctrl+E, Edit lyrics in the inspector) and the whole **Screens** page (Ctrl+4) take the full width with their own navigation; the Edit tab brings the storyboard back.

### Audio

The booth sends music and video sound to the selected audio device. The operator can select a different device on each computer. When sound plays, the audio button opens the current track and meter.

- **A track from an audio playlist:** note icon, playlist and track name, elapsed and remaining time (tabular), Next track, Stop (F5).
- **Video sound:** film icon, "Video sound:" and the file name with elapsed and remaining time; it stops with its layer (F2 for a slide video, F3 for a background video), as the core's sound follows the picture.
- **When silent**, press Ctrl+K and choose **Music and audio**. For scheduled playback, set **Background music** in **Segment media**.
- **Level meter:** two thin bars (left, right) of the output after gain, in neutral grey; the part above −6 dBFS turns amber behind a 2 px gap and a tick at −6, because headroom is running out. A clip (0 dBFS) shows a crossed-circle icon and "Clip", latched until clicked. No green, no red bars: green means next and red means on air in this app. Common meters put the yellow zone around −18 to −6 dBFS and red near 0 [S59][S60]; we keep the −6 dBFS step and the clip latch, in our colours.
- **Device trouble only:** the device name appears only when something is wrong ("Radial USB Pro is not connected. Sound plays nowhere until it is back.").

**Stop music** (F5) stops the track. **Clear all** (F1) also stops video sound. Undo restarts a restored music track from the beginning, and so does the next take in the segment after **Clear all**.

### Lyrics (Ctrl+3, or Ctrl+E on an item)

Lyrics and slide text, text first.

- **Left:** the presentation's groups with colour, slide count and jump key; the arrangement (group order); a two-line reminder of the text rules.
- **Centre:** the lyric text. `[Verse 1]` on its own line starts a group; a blank line starts a new slide. Slides without text (the blank first slide that sets the look) are kept and not shown in the text.
- On the right, show the slides as the operator types. Preview the selected occurrence on the chosen output. Open the card layout from the preview and show the effective preset in the Card appearance menu beside the screen selector. Show a warning only where Readiness measured a wrapped line in this revision of the card on this screen.
- **When the presentation is on air** (decided: ProPresenter behaviour, changes reach the screens as you type): a bar says "This song is on air. What you type reaches the screens after each finished word, as in ProPresenter." The one safeguard, my recommendation: the slide on air updates when a word is finished (space, punctuation, Enter) or after a 1-second pause, never in the middle of a word. Most people type 30–60 words a minute, about 170–330 ms between keys [S61], so a 1-second pause means typing has stopped; the congregation sees "Tuhan", never "Tuh". The prototype does this; the headless check confirms a half-typed word does not reach the slide on air.
- **Spelling** (docs/text/spelling.md): the core corrects finished words as they arrive; the field shows the corrected words with a quiet dotted underline and the status line says "Spelling corrected in … : n places." with Undo (Ctrl+Z right after a correction). Held suggestions have an amber wavy underline; a line under the lyrics shows the one under the cursor with Accept (Alt+Enter) and Keep as typed, otherwise how many there are. Nothing is shown when there is nothing (dark cockpit).
- **Verified** (the owner's "Kunci"): a switch next to the name. In a verified song, a change to ku, mu, Mu, nya, Nya or a name for God is held: a bar over the lyrics names the words and offers "Keep my change" and "Put the words back". It is inline, never a dialog, and nothing of the song is saved until the operator chooses.
- **Paste lyrics** (button next to the name, and the empty state): the same three columns. Left: name (the first line if left empty), library, lines per slide (2 by default, the church's house style), the spelling corrections made, Save in (library) and Cancel. Centre: the pasted text; labels such as Verse 1, Bait 2, Reff or Bridge start a group, otherwise blank lines do, and the block that comes back most often is the chorus; a label on its own line plays that section again. Right: the proposed slides and the order they play in. Nothing is saved before Save; the saved song then opens in the editor.
- Compact windows hide the left pane.
- Designed slides (pictures, positioned text boxes) open the slide canvas instead of the lyric text: [editors.md](editors.md#3-slide-canvas-edit).

### Screens (Ctrl+4)

Outputs and their behaviour: each screen's kind (NDI or display), destination, format, status and vMix's tally. During a service the page is **locked**: "Unlock outputs" is explicit, and changes apply only with Apply. The look editor and the stage layout editor are specified in [editors.md](editors.md); in layout v2 they sit under a display preset's three screens.

### Command palette (Ctrl+K)

With an empty search, the operator can browse rundown items and open panels without changing the screens. These panels include **Stage timer** on a compatible booth with a Stage display and **Music and audio** for saved tracks. Type a name, a lyric, a Bible passage or a shortcut such as F1 to find a specific result or command. Enter runs the highlighted entry. A command that changes the output must be visible before Enter can run it. Esc closes search and returns focus.

For a Bible reference, **Cue saved card** selects the matching reading in the current rundown. This keeps the operator's slide breaks. The translation and verse text must match. If several cards match, the prepared card takes priority. Select the Bible result to add another copy. **Find Scripture** and the segment picker still add to the selected destination.

Built (ui/lib/show/search.dart): one ranked list, no groups. The title is the query, then starts with it, holds it, a lyric line holds it, every word somewhere (Bible verses found by their words rank there too); within a rank, playlist items, actions, then the library (at most 12). Spaces between words are optional from the start of a word, so "disiksa" finds "di siksa" and "setiamu" finds "setia-Mu"; an elision's apostrophe is also read as a dropped "e", so "segala" finds "s'gala". Each row names its kind (Song, Reading, Playlist item, Action, Bible) and a song its matching line; actions carry their key. The footer says what Enter does for the highlighted row. A Bible reference keeps its own path: Enter puts the passage after the live item as next.

### Help (? and F9)

One panel covers the rundown and the centre. The multiview stays in view. F9 opens Emergency even while typing. Pick one symptom. In the booth app, the core checks the show and can offer a fix. Only the operator can apply it with Run. On the Web, the same choices give local steps and a link to the relevant guide page. If the booth reports a relevant hidden output, the steps name it while connected.

Both apps have Guide (the searchable pages in `docs/guide`) and Keys (shortcuts by task). The booth app also has Ask, which uses the guide and the current show. While Help is open its field or buttons hold the keys, F1–F6 still clear, and Esc closes it or cancels a proposed fix first.

F9 can interrupt Search, Settings or an Edit field. The monitors remain available. Hidden controls leave keyboard and screen reader navigation. Closing Help restores the interrupted field. The query and draft stay intact. An Enter waiting on search results cannot cue an item during or after this interruption.

## Flows

Each flow gives the mouse path and the keyboard path. "Live" means the screens change.

### 1. Prepare a rundown

Goal: next Sunday's rundown, checked, before Saturday.

1. Edit (F12). New rundown: it is made from the template "Ibadah Minggu" with next Sunday's date; Pre-service and Opening already hold the template's items, locked, marked "From template".
2. Add songs and readings: click a card in the segment, Library, type part of the title or a line the worship leader sent ("besar setia"), Add. It goes to the end of that segment.
3. Pictures and videos: Library, Picture or video…, or click the empty Pengumuman card. The file is copied into the library's media folder and goes to the segment that receives announcements. Decks: Import deck… goes to Firman.
4. Order: Alt+←/→ or drag a card. Segments: rename, ↑ ↓, remove, Segment adds one. Delete removes a card; Ctrl+Z brings it back.
5. Arrangement: in the inspector, choose which arrangement the song plays.
6. Check rundown: lists anything that would fail on Sunday, each with what happens if it is left. Each line opens its item.
7. Done. Every change is saved and in Live at once; nothing goes on air by itself.

### 2. Run a service live

Before the service (pre-flight, about 2 minutes):

1. Screens shows every output "Sending" with a receiver, or the monitor connected; the status bar is grey (dark cockpit). Anything amber or red is listed in the status bar and Screens.
2. Live (F12). The first item is selected; its first slide carries NEXT; the program monitor says "Nothing on the screen yet. Press Space to show the first slide."

During the service:

| Task | Keyboard | Mouse | What the operator sees |
| --- | --- | --- | --- |
| Next slide | Space, → | click the NEXT tile | LIVE follows the confirmed frame. Holding the key has no further effect. In a segment with a presentation, click a destination slide to leave the segment. Space leaves announcements and a repeating segment after the last slide. |
| Previous slide | ←, Shift+Space | click the previous tile | same |
| Speaker remote | Page Up, Page Down | Slide remote → Enable for this presentation | Works only on the card on air. Testing the remote changes no screen. Leaving the card ends control. |
| Into the next item | Space past the last slide | | the playlist moves its LIVE tag; the slide grid follows the live item unless you were looking at another one |
| Jump within the song | group key: C chorus, V next verse, B bridge, P pre-chorus, E ending, T tag | click the arrangement chip or the tile | goes live at once; "C" picks the next chorus after the current slide, so repeated choruses work |
| Jump to slide number | type the number, then Enter (Esc cancels) | | a small "Go to slide 12" box while typing |
| Look at another item without touching air | ↑/↓ in the playlist, or click it | click | grid shows it; a bar says it is not on air; Space still continues the live song |
| Cue another item | Enter on it, Ctrl+↓ (next item), Ctrl+↑ (previous item), double-click | | its first slide gets NEXT; the Next monitor shows it with the item's name |
| Back to the live item | Ctrl+L | "Show the live item" in the bar | |
| Hide slide | F2 | Hide slide | The verse, reference and PNG banner disappear together. The background stays. |
| Show the cleared slide again | Space or Ctrl+Z | Undo | |
| Hide background, hide graphics, stop music, hide Stage message | F3, F4, F5, F6 | Menu beside Hide slide | Each action has Undo. F4 leaves the verse and its banner on air. |
| Clear all | F1 | Clear all | Clear the screens and stop sound and timers. Alpha outputs become transparent. The next take in the same segment brings back its music, background, logo and countdown. Next says "Music starts again". |
| A verse in a sermon | Ctrl+K, type the reference, Enter, Space | a click on the verse in **Verses** | The verse is on air and the slides stay in the centre. Space goes back to the marked slide. |
| A song that is not in the playlist | Ctrl+K, type title or a line, Enter | search box | opens in Show as a temporary item marked "Not in playlist"; its first slide is cued, nothing goes live until Space |
| Change look by hand | Alt+1–6 | Look buttons | every screen restyles; status line with Undo |
| Stage layout by hand | click | segmented control per stage screen | |
| Message to the stage | M, type, Enter; F6 hides | presets, Show, Hide | the Stage Screen monitor shows it; the strip says what is on the stage screen |
| Time a speaker | Ctrl+K, Stage timer | Timer beside Stage, then Start timer | Only Stage displays show the timer. |
| Walk-in or offering music | Ctrl+K, Music and audio | Choose a track and play it | The audio button appears while music plays. |
| Stop the music | F5 | Stop | track row disappears; status line "Audio stopped." with Undo |
| Announcement video with sound | Space onto its slide | | video sound row and meter; F2 stops picture and sound |

"Click = live" is the ProPresenter behaviour and the default. The owner may choose "click = cue" (a click makes the slide NEXT; Space or a second click sends it); the prototype has both, see [decisions-for-owner.md](decisions-for-owner.md#2-what-a-click-on-a-slide-does).

### 3. Edit lyrics and slides

Before the service:

1. Select the song in Plan or Show, Ctrl+E (or Ctrl+3).
2. Edit the text. `[Chorus]` starts a group. A blank line starts a slide. The right side updates as you type. A triangle marks a measured line wrap on the selected screen.
3. Switch the preview between Screen and Broadcast to see both outputs.
4. Change the arrangement: drag chips, or select a chip and Alt+←/→; Insert adds a group, Delete removes it from the arrangement (not from the song).
5. Saved as you go; Ctrl+Z undoes text edits.

During the service, fixing a typo on the song that is on air:

1. Ctrl+E. The bar says the song is on air and that typing reaches the screens after each finished word.
2. Fix the word. When the word is finished (or after a 1-second pause), the slide on air updates in place.
3. Esc leaves the text field, F12 returns to Live. F1–F6 worked the whole time.

### 4. Switch looks and stage layouts

- Most changes are automatic: nearly every slide in the church's library carries a look and a stage layout action. The tile shows a badge only where the slide changes the current look or layout, so the operator can see where the Broadcast feed will go empty ("Not Show Broadcast") or the scripture graphic will appear ("Ayat").
- By hand: Alt+1–6 or the Look buttons; stage layouts per stage screen in the controls strip. Both act at once and can be undone (Ctrl+Z).
- Hovering a look lists what it does per screen ("Screen: slide text. Broadcast: lower third. BG Only: background").

### 5. Stage display, timers and messages

- **Stage Screen monitor** in the air pane shows exactly what the stage monitor shows (4:3, layout Lirik by default), including messages.
- **Message:** M focuses the field; type; Enter shows it on the stage screen. One row of one-click chips: the next two items of the order of service ("Berikutnya: Berita Anugerah"), "5 menit lagi", "Waktu habis, mohon diakhiri", "Ulangi chorus", and "More messages" for the full set (order of service and stage notes, time, mic, flow). Presets are Indonesian because the stage team reads Indonesian; the research and the list are in [copy.md](copy.md#stage-messages). F6 or Hide removes it. The strip always states what is on the stage screen now.
- **Stage timer.** Click the timer beside Stage and select **Start timer**. The default is 30 minutes. The operator can enter minutes or a time such as 2:30. Pause, resume or end the timer in the same panel. A negative time shows how far the speaker has gone over. F2 and F6 leave the timer running. F1 stops it. See [Stage timer](../guide/en/06-timers.md).
- **Segment countdown.** Use [Segment media](../guide/en/20-loops.md) when the countdown belongs to a segment.

### 6. Set up a new computer

First run (seven steps: language, displays, outputs, audio, library, remote control, check and finish) starts when the computer has no settings file. Details and wording: [setup-and-settings.md](setup-and-settings.md).

### 7. Manage screens and outputs

1. Screens (Ctrl+4). Each output's status reads in words: "Sending · 1 receiver", "Monitor 3 connected", "Stopped".
2. To change something during a service: Unlock outputs, change, Apply. The page names what the audience will see during the change ("vMix shows black on Screen for about 1 second").
3. Outside a service the page is unlocked.
4. Identify (shows each screen's name on that output for 3 seconds) and Test pattern are only available while unlocked, and never while that output is on vMix's program bus.

## How errors and latency are shown

| Situation | Where | What it says | What the operator can do |
| --- | --- | --- | --- |
| Normal | status bar, grey | "Core 2 ms · 29.97 fps · 0 skipped" | nothing |
| Core slow to confirm (> 150 ms) | target tile shows a grey "sent" frame; status bar "Waiting for the core…" with a triangle | | wait; keys still work and queue in order |
| Core not answering (> 1 s) | banner at the top of the air pane, status bar red icon | "The core is not answering. The outputs hold the last frame. myPresenter tries to reconnect every second." | Restart core (confirmation names the 2 s of black) |
| A command could not be sent | status message line, red icon | "Not sent. The core is not answering, so the screens still show the previous slide." | |
| Core restarted by its supervisor | status line | "The core restarted at 09.41 and restored the show. On air now: Besar Setia-Mu, slide 7." | |
| An NDI output has no receiver | small monitor label and Screens, amber triangle | "Broadcast: no receiver. vMix is not reading NDI 1." | check vMix |
| Stage monitor unplugged | Stage Screen monitor label, amber | "Stage Screen monitor not connected. The stage display comes back when it is." | |
| A video or picture is missing | tile badge, Check playlist, status line when it goes live | "The video Shimmering Symbols … is not on this PC. The previous background stays on air." | find the file |
| Frames skipped | status bar counter turns amber | "3 frames skipped in the last minute" | if it keeps rising, tell the lead |
| Audio device missing | audio area, amber triangle | "Radial USB Pro is not connected. Sound plays nowhere until it is back." | reconnect, or choose another device in Settings |
| Audio clipped | meter, crossed circle and "Clip", latched | | lower the gain in Settings or the source; click to reset |
| NDI tally not reported | monitor label shows the receiver count in grey instead of "vMix PGM" | "1 receiver" | nothing: this is normal for receivers that do not send tally |

Rules: only abnormal states are coloured; every message names what the screens show now; persistent conditions stay until they end, one-off events leave the status line after 8–10 seconds; nothing covers slides or monitors.

## Never one click away

| Action | Why it is dangerous | Guard |
| --- | --- | --- |
| Closing the app while outputs run | every output stops; vMix shows black | dialog: "Close myPresenter? Screen, Broadcast, BG Only and the stage screen stop." Buttons: Keep running (default), Close and stop outputs |
| Restarting the core | about 2 s of black | dialog naming the black |
| Changing an output (size, rate, alpha, NDI name, monitor) during a service | breaks vMix inputs | Screens locked; Unlock, change, Apply |
| Identify or test pattern on an output vMix has on program | the pattern goes to the LED wall or stream | not offered while the output is on vMix program |
| Editing text of the presentation on air | half-typed words on screen | ProPresenter behaviour (decided), with the slide on air updated per finished word or after a 1-second pause, never mid-word |
| Removing the item that is on air from the playlist | the next key has nowhere to go | refused with "This item is on air. Clear it first, then remove it." |
| Deleting a presentation or playlist | data loss | moves to a bin (tombstone); Undo in the status line; the bin keeps 30 days |
| Clear all | blacks every screen | one key on purpose (panic), on its own row away from Next, undoable |
| End a running timer | stops the speaker timer | undoable |
| Turning stage screens off | the band loses lyrics | only in Screens, while unlocked |

Browsing the playlist, opening the editor, searching and changing workspaces never change the screens.

## Keyboard map

ProPresenter keys kept as they are; Windows conventions elsewhere; everything remappable in Settings. Single letters work only in Show and only when no text field has focus (WCAG 2.1.4).

| Keys | Action | Where |
| --- | --- | --- |
| Space, → | next slide | Show |
| ←, Shift+Space | previous slide | Show |
| Page Up, Page Down | previous or next page of the current presentation | Live and Edit while Slide remote is enabled |
| F1 / F2 / F3 / F4 / F5 / F6 | Clear all / Hide slide / Hide background / Hide graphics / Stop music / Hide stage message | everywhere, also while typing |
| digits, Enter | go to slide number in the item you view | Show |
| C V B P E T O R | jump to chorus, next verse, bridge, pre-chorus, ending, tag, outro, refrain | Show |
| Ctrl+↓ / Ctrl+↑ | cue next / previous playlist item | Show |
| Enter (on a playlist item) | cue its first slide | Show |
| Ctrl+L | show the live item | Show |
| Alt+1–5, Alt+6 | display preset 1–5, Auto | Live |
| M | write a stage message | Show |
| Ctrl+Z / Ctrl+Y | undo / redo (clears, look changes, ending a timer, editing text and removing items) | everywhere |
| Ctrl+K | search songs, lyrics and actions | everywhere |
| F12 | Live / Edit | everywhere |
| Ctrl+1 / 2 / 3 / 4 | Live / Edit: rundown / lyrics / screens (not shown on any control) | everywhere |
| Ctrl+E | edit the selected presentation | Show, Plan |
| Alt+← / Alt+→ | move the selected card | Edit |
| Ctrl+, | Settings | everywhere |
| Ctrl+B | open or close the playlist drawer (compact windows) | Show |
| Alt+↑ / Alt+↓ | move the selected playlist item | Plan |
| Delete | remove from the playlist, with Undo | Plan |
| Enter, double-click | rename a section, edit a stage note | Plan |
| Ctrl+− / Ctrl++ | smaller / larger slide tiles | Show |
| Ctrl+F6 / Ctrl+Shift+F6 | next / previous pane | everywhere |
| Tab / Shift+Tab | next / previous control | everywhere |
| Enter | activate the focused button (Space does not, in Show) | everywhere |
| Esc | close the top overlay, leave a text field, cancel a slide number; never touches the screens | everywhere |
| ? | Help (Emergency, Guide, Keys and, in the booth app, Ask) | everywhere outside text fields |
| F9 | Help, Emergency | everywhere, also while typing |

Auto-repeat never drives the screens: holding Space sends one slide.

## What the UI needs from the core

Most of this exists in `core/src/cue.rs` (commands, events, per-frame telemetry). The rest is listed so it can be planned with the API work:

1. **A command id and an acknowledgement per command**, so the UI can draw "sent" and time the round trip (latency readout, the 150 ms and 1 s thresholds).
2. **Snapshot and restore of layers** for Undo after Clear all and other clears (the core already re-shows a cleared slide on Next; F1 also clears media, graphics, audio, the Stage message and timers).
3. **NDI receiver count and tally per NDI screen** (decided; the core will report on program / on preview and the number of receivers). The UI treats tally as "unknown" until a receiver reports it, and then shows the receiver count instead. Whether vMix sends tally back for NDI inputs is being verified on the church PC.
4. **Text edits on the presentation on air** applied in place (the UI sends them per finished word), keeping the slide index on air.
5. **Look descriptions:** per look, which layers each screen shows, for the tooltip and the Screens page.
6. **Timer set-duration** and an over-time value (negative seconds already exist in telemetry).
7. **Health:** a heartbeat with frame rate and skipped frames per minute; a "restarted" event with the restored state.
8. **Temporary items:** play a presentation that is not in the playlist without editing the playlist. Built without a new request: GoSlide plays any presentation and the core keeps its place in the playlist, so Next after the song's last slide goes on from there.
9. **Practice mode** (owner decision): run the playlist with outputs held, for training volunteers.
10. **Slide thumbnails** for picture slides (PPT decks are one image per slide) through the shared-memory path or a cached file.
11. **Audio telemetry:** the track on air (`Telemetry.audio` exists) with elapsed time and duration; video sound on air (file, elapsed, duration); the output level per channel in dBFS (peak, about 10 times a second, latest value only) and a clip flag; device present or missing. Commands: `PlayAudio {audio playlist id, index}` and `Clear(Audio)` exist; "next track" can be `PlayAudio` with index + 1.
12. **Stage notes in the playlist** (proposal): a playlist item type with a message and no slides, skipped by Next.
13. **Message presets in the library**, editable, with the church's saved message imported from ProPresenter.
14. **Per-computer settings, displays, audio devices, token and first-run support:** listed in [setup-and-settings.md](setup-and-settings.md#what-the-core-must-provide-for-this).
15. **Output list with roles** (main audience screen, stage, other) from settings, so the air column draws this computer's outputs.
