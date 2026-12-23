# Copy: voice, language and microcopy

How myPresenter talks to its operators. Every string in the app follows this page and the owner's writing rule (no signs of AI writing; checked with the `no-ai-writing-signs` checker). The prototype's strings in English and Indonesian are in prototype/app.js (the `T` table).

## Voice

Use [ASD-STE100 Issue 9](https://www.asd-ste100.org/) for English UI instructions, help, and operator documentation. Use approved words in their approved senses, and keep a list of product terms such as *cue*, *rundown*, and *preset*. Give one action per instruction. Put the condition first when the action depends on it. Use active voice and name the object that changes. Apply the same structure to Indonesian, with words that operators use at the booth.

Use a large icon button where its symbol and position identify the action. Each icon button has a short name for assistive technology and a tooltip for pointer and keyboard users. Use short visible labels when a choice changes what goes on air, which screen receives it, or which source is edited. Keep long instructions next to the task that needs them.

The operator is busy and the room is dark. The app talks like a calm, experienced colleague standing behind them in the booth.

- **Short.** Most strings are a few words. A sentence only when something went wrong or something is about to happen that cannot be taken back.
- **Concrete.** Name the screen, the song, the slide, the key. "Broadcast has no receiver" rather than "Output error".
- **Present tense, plain verbs.** "Slide cleared." "The outputs hold the last frame."
- **No blame, no drama.** No "Oops", no exclamation marks, no "Something went wrong", no "Are you sure?".
- **Say what the audience sees.** Every message about a failure says what is on the screens now. That is the first thing an operator needs to know.
- **Same word for the same thing, everywhere.** The glossary below is binding.

## Interface language

**Decided (owner, 2026-12-11): English is the default; Indonesian is complete and switchable per operator** ([decisions-for-owner.md](decisions-for-owner.md)). Stage messages are the exception: they are written in Indonesian first, because the people on stage read Indonesian (see "Stage messages" below).

Why English first:

- The team learned on ProPresenter 18, whose interface is English. Live, Next, Clear, Look, Props, Stage and Playlist are the words in their heads and in every tutorial they have watched (Jakob's law).
- Moving software and language at the same moment doubles what volunteers relearn in the first weeks.
- English labels are about 20–30 % shorter than Indonesian ones ("Clear all" against "Kosongkan semua"), which matters in 40 px buttons and 456 px panes.

Why Indonesian must be there anyway:

- Under stress people read their first language faster. Error messages and confirmations are where that counts most.
- Some volunteers, often older ones, read English slowly. The church's own slides are mostly Indonesian.

So both locales are complete, the language is a per-operator setting, and the first-run wizard asks (English preselected).

Rules for both locales:

- **Terms of art stay as the team says them** in both languages: Live, Look, Props, Stage, Playlist, Slide, Screen, Broadcast, BG Only, NDI, vMix. Volunteers say "clear dulu slidenya", not a coined translation.
- **The tally tag LIVE stays LIVE** in both. NEXT becomes BERIKUT in Indonesian; the owner may prefer NEXT in both.
- **Verbs and sentences are translated.** "Clear" becomes "Kosongkan" (empty out). Never "Hapus", which means delete and would make clearing the screen sound like destroying data.
- **Indonesian follows the Windows Indonesian vocabulary** where Windows has a word: Urungkan (Undo), Tutup (Close), Cari (Search), Simpan (Save).
- **Numbers and times follow the PC's regional format:** 09.41 and 29,97 in Indonesian, 09.41 and 29.97 in English as the church writes times. The clock uses the Windows short time format (the stage clock already does).
- **Content is never translated.** Song titles, lyrics, group names ("Verse 1", "Chorus"), look names ("Lirik", "Not Show Broadcast") are the church's data and appear as typed.
- Built with Flutter `gen-l10n` (ARB files), one key per string; plurals with ICU messages ("{n, plural, =1{1 slide} other{{n} slides}}").

## Capitalisation and punctuation

- Sentence case everywhere: "Clear all", "Stage layout", "Apply to air". Windows and Apple both ask for it.
- Exception: the tally tags LIVE and NEXT (and BERIKUT) in capitals, as on broadcast tally lights.
- No full stop on labels, buttons, tabs or tooltips that are fragments. Full stops on sentences in messages.
- Typographic quotes in messages (“Ulangi chorus”), straight quotes nowhere in UI text.
- No em dashes. Use a full stop, a comma or a colon.
- Key names as Windows writes them: Ctrl+Z, Alt+1, Shift+Space, Page Down, Esc, Enter.

## Naming of every primary action

| Action | English | Indonesian | Key | Notes |
| --- | --- | --- | --- | --- |
| Send the next slide | Next | Berikutnya | Space, → | the tag on the cued slide is NEXT / BERIKUT |
| Send the previous slide | Previous | Sebelumnya | ←, Shift+Space | |
| Give the speaker control of the current presentation | Slide remote | Remote slide | Page Up, Page Down | stop at either end of the current card |
| Make a slide or item the next one without sending it | Cue | Siapkan | Enter, Ctrl+↓ | |
| Go to a slide by number | Go to slide | Ke slide | digits, Enter | |
| Look at the live item | Show the live item | Buka item yang tayang | Ctrl+L | |
| Remove every layer from the screens | Clear all | Kosongkan semua | F1 | |
| Remove one layer | Clear slide / media / props / audio / message (in wide windows the buttons read Slide, Media… under a "Clear" heading; in narrower windows they carry the full label) | Kosongkan slide / media / props / audio / pesan | F2–F6 | |
| Reverse the last live action | Undo | Urungkan | Ctrl+Z | |
| Change the look | (look name) | (look name) | Alt+1–6 | the section is "Look" |
| Change a stage layout | (layout name) | (layout name) | | section "Stage" |
| Put a message on the stage screen | Show | Tampilkan | Enter | section "Message to stage" / "Pesan ke stage" |
| Remove the stage message | Hide | Sembunyikan | F6 | |
| Start, pause, reset a timer | Start, Pause, Reset | Mulai, Jeda, Reset | | |
| Add a song to the playlist | Add | Tambah | Ctrl+Enter | |
| Add a heading to the playlist | Add section | Tambah bagian | Ctrl+Shift+N | |
| Check the playlist before Sunday | Check playlist | Periksa playlist | | |
| Play walk-in or offering music | Play | Putar | | from an audio playlist |
| Skip to the next track | Next track | Lagu berikutnya | | |
| Stop the audio track | Stop / Clear audio | Hentikan / Kosongkan audio | F5 | |
| Open Settings | Settings | Pengaturan | Ctrl+, | |
| Set up this computer | Set up this computer | Siapkan komputer ini | | first run |
| Show, copy or replace the API token | Show, Copy, New token | Tampilkan, Salin, Token baru | | Settings, Remote control |
| Allow output changes during a service | Unlock outputs | Buka kunci output | | |
| Restart the core | Restart core | Mulai ulang core | | dialog only |

Workspace names: Show, Plan, Edit, Screens / Tayang, Rencana, Sunting, Layar.

## Error messages

Pattern, in this order, each part as short as it can be:

1. **What happened**, naming the thing: "The core is not answering." "Broadcast has no receiver."
2. **What the screens show now**: "The outputs hold the last frame." "The previous background stays on air."
3. **What to do**, if anything: a button with a verb ("Restart core"), or one instruction ("Check that vMix is reading NDI 1.").

Never: error codes on their own (put them in the log and a "Details" link), "Error", "Failed", "Something went wrong", "Please try again later", "Invalid input".

Examples:

| Situation | English | Indonesian |
| --- | --- | --- |
| Core not answering | The core is not answering. The outputs hold the last frame. myPresenter tries to reconnect every second. [Restart core] | Core tidak menjawab. Output menahan gambar terakhir. myPresenter mencoba tersambung lagi setiap detik. [Mulai ulang core] |
| Key pressed while the core is down | Not sent. The core is not answering, so the screens still show the previous slide. | Tidak terkirim. Core tidak menjawab, jadi layar masih menampilkan slide sebelumnya. |
| NDI output without receiver | Broadcast has no receiver. vMix is not reading NDI 1. | Broadcast tidak punya penerima. vMix tidak membaca NDI 1. |
| Missing video | The video “Shimmering Symbols Balance” is not on this PC. The previous background stays on air. | Video “Shimmering Symbols Balance” tidak ada di PC ini. Latar sebelumnya tetap tayang. |
| Stage monitor unplugged | The Stage Screen monitor is not connected. The stage display comes back when it is. | Monitor Stage Screen tidak tersambung. Tampilan stage kembali begitu monitor tersambung. |
| Removing the live item | This item is on air. Clear it first, then remove it. | Item ini sedang tayang. Kosongkan dulu, lalu hapus dari playlist. |
| Search finds nothing | No song or reading matches “besar setia mu”. Search looks at titles and every lyric line; try fewer words. | Tidak ada lagu atau bacaan yang cocok dengan “besar setia mu”. Pencarian melihat judul dan setiap baris lirik; coba kata yang lebih sedikit. |
| Core restarted itself | The core restarted at 09.41 and restored the show. On air now: Besar Setia-Mu, slide 7. | Core dimulai ulang pukul 09.41 dan memulihkan tayangan. Sedang tayang: Besar Setia-Mu, slide 7. |

## Confirmations of routine actions (status message line)

Past tense, the object, and what brings it back. Shown for 8 seconds with Undo.

| Action | English | Indonesian |
| --- | --- | --- |
| F2 | Slide cleared. Space shows it again. | Slide dikosongkan. Spasi menampilkannya lagi. |
| F1 | Everything cleared. The screens show black. | Semua dikosongkan. Layar menampilkan hitam. |
| F3 | Background cleared. | Latar dikosongkan. |
| F5 | Audio stopped. | Audio dihentikan. |
| Look | Look changed to Ayat. | Look diganti ke Ayat. |
| Timer reset | Khotbah timer reset. | Timer Khotbah di-reset. |
| Playlist removal | Batu Karang Yang Teguh removed. Ctrl+Z brings it back. | Batu Karang Yang Teguh dihapus dari playlist. Ctrl+Z mengembalikannya. |
| Audio started | (none: the track row and meter appear) | |
| Settings: new token | New token made. Programs on other computers need it to connect again. | Token baru dibuat. Program di komputer lain perlu token ini untuk tersambung lagi. |

Successful sends (Next, Previous, jumps) get no message: the moving LIVE frame is the confirmation.

## Stage messages

What people on stage read in the middle of a service. The church's ProPresenter data holds exactly one saved message: a reminder to the worship leader not to forget the intercessory prayer and the offering prayer, on a lower-third template. So their real use is reminding people on stage of the order of service. The research below adds what other churches send.

### What the sources say

- ProPresenter's stage messages appear only on the stage display; they are typed by the operator, can be hidden without being deleted, and the message box can flash or not [S56].
- Church Visuals: use messages sparingly and agree on scenarios with the worship leader beforehand, so a message is never a surprise; their example messages are "KEEP SINGING" and "WE ARE READY", used to buy time on a delayed feed [S57].
- Faithlife's survey of Proclaim users (Logos blog): the most common cue to a preacher is time, with "10 minutes" the most common, "5 minutes" almost as common, "1 minute" less; many techs simply say when to finish. Most churches used Proclaim's preset messages; the presets include "Slow down", "Speak louder", "Adjust microphone", "Switch microphones" and "Speak softer" [S58].
- I found no source listing "repeat the chorus" as a stage message; worship teams usually get that cue from the worship leader. It is in the presets as a proposal for the operator to send when the leader asks the booth to cue the band.

### Proposed presets (Indonesian, the stage team's language)

| Group | Preset | Meaning | Source |
| --- | --- | --- | --- |
| Urutan ibadah (order of service) | Berikutnya: *next item's name* (three, generated from the playlist) | "Next: Doa Syafaat" | church data (their reminder) |
| | Jangan lupa doa syafaat dan doa persembahan | their saved message | church data |
| Waktu (time) | 10 menit lagi | 10 minutes left | [S58] |
| | 5 menit lagi | 5 minutes left | [S58] |
| | 1 menit lagi | 1 minute left | [S58] |
| | Waktu habis, mohon diakhiri | time is up, please finish | [S58] |
| Mic | Mic belum menyala | your mic is not on | [S58] (adjust microphone) |
| | Lebih dekat ke mic | closer to the mic | [S58] (speak louder) |
| | Ganti mic | switch microphones | [S58] |
| | Bicara lebih lambat | slow down | [S58] |
| Alur (flow) | Teruskan menyanyi | keep singing | [S57] |
| | Kami siap | we are ready | [S57] |
| | Ulangi chorus | repeat the chorus | proposal |
| | Tunggu aba-aba | wait for the cue | proposal |

"Bicara lebih lambat" rather than "bicara lebih pelan": in Indonesian *pelan* means both slow and quiet, and a message must not be ambiguous.

### Messages from the order of service

- The message panel always offers **one-click "Berikutnya: …"** chips for the next items in the playlist after the one on air ("Berikutnya: Doa Syafaat"). They change as the service moves.
- **Stage notes in the playlist (proposal):** a playlist entry of type "Stage note" that holds a reminder ("Jangan lupa doa syafaat dan doa persembahan"). It has no slides and Next skips it; when the live item reaches it, its chip is highlighted first in the message panel. The operator still decides when to send it; nothing appears on stage by itself.
- Presets are part of the library (shared by every computer); the owner or lead edits them in the message panel's "Edit presets".

### Rules for message text

- Short: about 40 characters, so it fits one line on the 1024×768 stage monitor at reading distance (their saved message has 44 characters and still fits two lines).
- Sentence case, no exclamation marks, no full stop on fragments.
- Say what to do, not what went wrong: "Lebih dekat ke mic", not "Suara tidak terdengar".
- On the stage screen the message appears as a bar on the current layout (or on the lower-third template, as their ProPresenter does), pulses twice over 2 seconds to be noticed (under three flashes per second, WCAG 2.3.1), then stays steady until hidden (F6). The operator UI shows "On the stage screen: “…”" the whole time.

## Audio, settings and setup strings

| Where | English | Indonesian |
| --- | --- | --- |
| Audio area, idle | No sound on air · [Walk-in ▾] [Play] | Tidak ada suara yang tayang · [Walk-in ▾] [Putar] |
| Audio area, track | ♪ Walk-in: Instrumental piano 01 · 00:42 / −02:52 · [Next track] [Stop F5] | ♪ Walk-in: Instrumental piano 01 · 00:42 / −02:52 · [Lagu berikutnya] [Hentikan F5] |
| Audio area, video | Video sound: Pengumuman Natal 2026.mp4 · 00:12 / −01:23 · F2 | Suara video: Pengumuman Natal 2026.mp4 · 00:12 / −01:23 · F2 |
| Device missing | Radial USB Pro is not connected. Sound plays nowhere until it is back. | Radial USB Pro tidak tersambung. Suara tidak keluar ke mana pun sampai perangkat kembali. |
| Clip (meter) | Clip | Clip |
| NDI without receiver | Not connected to a screen | Belum tersambung ke layar |
| Tally unknown | 1 receiver | 1 penerima |
| Status bar outputs | 6 outputs sending · 1 without receiver | 6 output mengirim · 1 tanpa penerima |
| Settings lock | A service is running. These settings change what the outputs or the sound do. Unlock to change them; changes apply when you choose Apply. | Ibadah sedang berjalan. Pengaturan ini mengubah output atau suara. Buka kunci untuk mengubahnya; perubahan berlaku setelah Anda memilih Terapkan. |
| Where saved | Saved on this computer in %LOCALAPPDATA%\myPresenter\settings.json | Tersimpan di komputer ini, di %LOCALAPPDATA%\myPresenter\settings.json |
| Token help | Programs on this computer never need the token. Programs on other computers need it. | Program di komputer ini tidak perlu token. Program di komputer lain memerlukannya. |
| New token | A new token disconnects every program that used the old one. | Token baru memutus semua program yang memakai token lama. |
| First run, welcome | Seven short steps set up this computer. Each has a default you can keep, and everything can be changed later in Settings. | Tujuh langkah singkat menyiapkan komputer ini. Setiap langkah punya pilihan bawaan yang bisa Anda pakai, dan semuanya bisa diubah nanti di Pengaturan. |
| First run, test sound | Play a test sound. Quiet 1 kHz tone, 2 seconds. Check the mixer before you press it. | Putar suara uji. Nada 1 kHz pelan, 2 detik. Periksa mixer sebelum menekannya. |
| Wizard buttons | Back: Displays · Next: Audio · Start using myPresenter | Kembali: Layar · Lanjut: Audio · Mulai memakai myPresenter |

## Dialogs

Only where nothing can be undone. Title is a question that names the action; body says what the audience will see; buttons are verbs, the safe one first and focused.

> **Close myPresenter?**
> Screen, Broadcast, BG Only and the stage screen stop. vMix shows black on its three inputs.
> [Keep running] [Close and stop outputs]

> **Restart the core?**
> The outputs go black for about 2 seconds while the core starts again. vMix shows black on Screen, Broadcast and BG Only during that time.
> [Keep waiting] [Restart core]

Indonesian:

> **Tutup myPresenter?**
> Screen, Broadcast, BG Only, dan layar stage berhenti. vMix menampilkan hitam di ketiga input-nya.
> [Tetap jalankan] [Tutup dan hentikan output]

## Empty states and hints

- Program monitor before the first slide: "Nothing on the screen yet" and under it "Press Space to show the first slide".
- Next monitor at the end of the playlist: "End of playlist".
- Message strip: "No message on the stage screen" or “On the stage screen: “Ulangi chorus””.
- Field placeholders say what goes in, not "Enter text": "Type a message for the stage screen", "Search by title or any lyric line".
- Editing the song on air: "This song is on air. What you type reaches the screens after each finished word, as in ProPresenter."
- Audio area with nothing playing: "No sound on air".
- The status bar always says where keys go: "Keys drive the show: Space ← F1–F6 ?" or "Typing in Message to stage. Esc gives the keys back to the show".

## Tooltips

On lyric animation tiles, keep the instructions below the grid. A tooltip would cover the preview (owner, 21 December 2026).
Pictures to choose from in the background library, picker and maker follow the same rule: the preview shows the effect, and the panel beside it has the instructions. A name that does not fit still shows in full.

Other buttons have a tooltip that says what a press does (owner, 18 December 2026). Write up to three short sentences in this order, in ASD-STE100 like the guide (see the rules above):

1. The name: the label or the accessible name. The button adds its key after the name: "Delete element (Del)."
2. What happens, and where: which screens change, or which saved data changes. "Removes this element from the layout."
3. The way back, or the risk: "Ctrl+Z restores it.", "You cannot undo this.", "The screens do not change."

Write the third sentence when a person could fear a loss or a change on the screens. Check each claim in the code that runs on the press: say Ctrl+Z only where undo works for that action, and say what undo does ("Undo removes it" after an add).

- "Cancel. Closes the editor without saving. The saved song does not change."
- "Logo (F7). Shows the logo on all screens except Stage, which keeps the lyrics and timers. Press F7 again to restore the screens."
- "Hapus elemen (Del). Menghapus elemen ini dari tata letak. Ctrl+Z mengembalikannya."

Tooltips appear after 500 ms on hover and at once on keyboard focus. A task never depends on a tooltip alone: the screen or the guide also says it. `ui/test/tooltip_test.dart` fails on a button without a tooltip, or with a tooltip that only repeats its name. The core test `every_tooltip_follows_the_writing_rules` runs the guide's STE check (`core/src/help/ste.rs`) on every string whose key ends in `Tip`, after the name: one instruction in a sentence, no phrasal verbs ("brings it back" becomes "restores it"), no passive voice in an instruction, and only approved words.

## Layout v2 words (owner, 2026-12-11)

- **Live** and **Edit** are the two tabs, the same words in Indonesian. Never "Show", "Plan", "Tayang" or "Rencana" for them.
- **Rundown**, never "playlist", in every visible string (the archive says "imported from ProPresenter"). Segments are **Segment** / **Segmen**; templates **Template** / **Templat**.
- **Display preset** / **Preset tampilan** replaces "look". The strip part is **Display** / **Tampilan**; its tool shows "Display · auto" and the preset on air.
- Name the three screens **Audience**, **Broadcast** and **Stage** in English and **Layar jemaat**, **Broadcast** and **Stage** in Indonesian (owner, 22 December 2026). Keep the operator’s own output names as entered.
- Put **Back to rundown** / **Kembali ke rundown** next to the workspace tabs in full-screen lyrics and Scripture editors. Inside a new lyric draft opened from a song, use **Back to song** / **Kembali ke lagu**.
- Segments and their cards share one table: name, details, then the actions in fixed places at the right. A click on a segment name renames it. The three-dot button at the end of the row opens its menu, in the same column as the menu of each card. An empty segment has one add target, a labelled button in the details column. A filled segment has a plus sign. Each action has its own column: add, music and countdown, then the menu. Show Remove on hover, keyboard focus or touch selection. Keep it hidden during multiple selection.
- Keys are never printed on tabs or buttons, only in tooltips, menus, Ctrl+K and the Keys page. The exceptions are F1–F6 on the clears and Space (F8 while typing) on **Next** (owner, 18 December 2026).
- Say **Saved** only after the change is confirmed. A draft, a pending correction and a failed save need distinct status. Display presets and outputs wait for Apply.
- Empty segments say what goes there ("Pictures and videos go here"); everything else empty stays quiet (a dash or nothing).
- Every EN and ID string passes the writing check (no-ai-writing-signs check.mjs); guide pages also pass the STE checker (core/src/help/ste.rs).

## Glossary

| English | Indonesian | Means | Do not use |
| --- | --- | --- | --- |
| live, on air | live, tayang | on the screens now | "active", "playing" |
| next | berikut | what Space sends | "preview" (reserved for the editor's preview) |
| cue | siapkan | make something next without sending it | "select" |
| clear | kosongkan | take a layer off the screens | "delete", "hapus", "remove" |
| playlist | playlist | the order of one service | "setlist", "rundown" |
| section | bagian | a heading in the playlist | "header" |
| item | item | one entry in the playlist | |
| presentation | presentasi | a song, reading or deck in the library | "document", "file" |
| slide | slide | one screenful | "page" |
| group | grup | Verse 1, Chorus… | "part", "block" |
| arrangement | aransemen | the order groups play in | "sequence" |
| look | look | which layers each screen shows | "scene", "theme" |
| stage layout | layout stage | what the stage monitor shows | |
| message | pesan | text for the stage screen | "alert" |
| screen | screen / layar | one output (Screen, Broadcast, BG Only, Stage Screen) | "display" for outputs |
| core | core | the engine process | "server", "backend" |
