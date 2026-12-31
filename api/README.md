# api: the core's WebSocket API

One WebSocket per client at `ws://<pc>:4710/api` (or `/`). The schema is
`proto/mypresenter/api/v1/api.proto`; `src/pb.rs` is generated from it by `tools/api-codegen`
(protox, prost-build, pbjson-build; no protoc and nothing in build.rs):

    cargo run --manifest-path tools/api-codegen/Cargo.toml    # from the repo root

On the development server, regeneration and `tools/check.sh` compare changes in
`api/proto` with the merge base of `HEAD` and `origin/main`. Run
`tools/api-codegen/check-compat.sh <commit>` to compare with another revision.
The first schema change downloads and verifies Buf 1.76.0 on Linux x86-64.
On other platforms, install that version to run the script. Buf checks the
schema locally. Its `PACKAGE` rules protect names, numbers, types and JSON
names. Keep old fields in v1 and add new ones with unused numbers.

Passing the tool `--serde-attrs` also writes the derive-based JSON types that `examples/convert.rs`
compares against.

## Protocol

Native tools connect directly to the core. Browser traffic uses the access gateway. The core rejects
WebSocket upgrades with a browser `Origin` header, including on loopback.

1. The client sends `Hello` first. A binary frame makes the connection protobuf, a text frame makes
   it canonical proto3 JSON (`?format=json` or `?format=proto` in the URL overrides that).
2. The server answers `Welcome` (protocol version, `session`, current `seq`, `resumed`), then either
   the events the client missed (when `Hello.resume_session` matches and the gap is within the last
   1,000 events) or a `Snapshot` (library index, playlists with revisions, screens, looks, timers,
   stage layouts).
3. After that: `Event`s (reliable, `seq` + 1 each), `Response`s to the client's `Request`s (matched by
   `id`), and `Telemetry` if `Hello.telemetry` is set. An edit's event always arrives before its
   `Done`.
   In protocol 1.29, send `ListPlanAttachments` with a document ID and no item ID to list the received
   files for saved cards in that document. Each file has an `itemId`. Query the template separately
   for locked cards. Older clients can still list a single card. Attach files in myPlan. The booth
   downloads and verifies them. `ImportPlanAttachment` prepares a specific version for local use.
   The server rejects the legacy `PublishPlanAttachment` command.
4. Library: `ListPresentations` (index with revisions), `GetPresentation`, `GetPlaylists`.
   `EditPresentation` / `EditPlaylist` carry the revision they were made against; a stale one gets
   `ERROR_CODE_STALE_REVISION` with `current_revision`. Other clients receive the same ops as a
   `PresentationChanged` / `PlaylistChanged` event and apply them to their copy.
   From protocol 1.33, a successful media import or collection change sends
   `MediaShelfChanged`. This includes a picture or video imported from a myPlan attachment.
   The event contains no file paths. If a media picker is open, repeat `ListMedia` with the
   current connection's permissions. Keep the selection and search text when the list changes.
   Protocol 1.34 lets the browser in control request a silent video preview with
   `MediaPosterRequest.motion` for a video that the booth has shared. Set `startMs` and
   `endMs` to a positive interval of at most 1,000 ms. Display the returned frames at
   equal intervals over that range, excluding its end. Each response contains at most
   12 frames. Keep only the current interval and the next one. Read-only browsers
   can request stills. A preview does not change the Live cue.
5. Telemetry: at most one per output frame, only when something other than frame, time and wall clock
   changed. A client that cannot keep up gets the newest one, never a backlog (the socket send buffer
   is 64 KiB; what does not fit waits in a one-message slot that newer telemetry overwrites).

### Beats of a browser in protocol 1.96

A Web client on the booth bridge sends a `Request` without a body every second. The bridge answers it
with `Done`. Without that answer for three and a half seconds the client counts as offline: it stops
its controls and says so, and a later answer brings them back on the same connection. Each Live command
carries the `id` of the last answered beat in `Request.beat`. A command that arrives more than five
seconds after that beat waited in a line that stood still. The booth refuses it with `CORE_UNAVAILABLE`,
because the operator has seen since then that it was not sent. Without `beat` nothing is refused.

### Screens drawn in the browser in protocol 1.95

A Web client on the booth bridge can draw its previews itself. It sets `PreviewRequest.scene` to the
scene format of its engine. When the booth has the same format, `PreviewInfo.scene` repeats it and
the bridge sends `WebScene` messages: every slide once, then only what changes. The data is for the
engine of myPresenter compiled to WebAssembly (`web/`), and its format can change in any release. With
another format, an older booth or a screen that shows a video or a camera, the same preview comes as
`WebPreviewFrame`. Other programs should use those pictures.

### Lyric entrances in protocol 1.80

`LookInfo.entrance` and the per-screen `TextMotion.entrance` accept focus by character
or word, word pop, character wave, sliding or zooming lines, light sweep, center
reveal, masked rise, letter spacing, cascade, swing, bounce, fold, scatter and stretch.
The cue clock,
direction and optional drift still apply. Song moods are editor shortcuts.
A card can store `LookInfo.slide_motions` by slide ID and optional screen ID.
For each screen, the slide wins over the card, then the song preset. Only screens
without their own choice follow shared settings in that same order. Stage only
uses explicit screen choices and only animates the current lyric, without drift.
Clients expose these controls on 1.80 or later.

### Space and Clear all in protocol 1.79

`Next` at the last slide of a repeating segment goes on to the next card after
the segment. It goes round only when nothing follows. `SegmentState.next_item_id`
still names the card that the timer takes. `Telemetry.deck_boundary` is false for
a presentation in an announcement segment, so `deck_navigation` alone does not
mean a stop.

After `Clear` of every layer, the next take in the same segment starts the media
that the clear stopped. `CuePreview.restarts_music` says that the segment's music
is part of it.

### Standby in protocol 1.74

`LiveCommand.standby` set to true fades every screen except Stage to black. These
screens then show `Settings.standby_picture`, whole and centred on black, or only
black when it is empty. A keyed (alpha) output shows nothing. Stage continues. Send
false to show the service again. A slide or a background taken live also ends
standby. `Telemetry.standby` reports the state and `Telemetry.standby_logo` whether
standby shows the picture, also to Web clients that cannot read Settings. The
picture is a library path, for example the result of `ImportMedia` with
`background`. Settings from older clients without the field keep the saved picture.
From 1.75, standby stays on when the core starts again, for example after a crash.

### Speaker name and title in protocol 1.75

`Item.speaker` and `Item.topic` tell who gives a sermon, seminar or session and
its title. Each holds up to 160 characters without control characters. The core
trims them and refuses longer values. The gateway sends them from myPlan only to
a booth on 1.75 or later and checks a conflict per field. Live tools start the
name banner from the live card, else the next card with either field, else the
last one before it. Nothing goes to a screen until the operator shows the banner.

### Speaker's laptop in protocol 1.75

A rundown or playlist card can show a guest's laptop. `Item.laptop` and
`PlaylistItem.laptop` hold the card's name, up to 160 characters. With Web access
on, the gateway gives the booth a 4-digit code, and `Telemetry.laptop`
(`LaptopStatus`) reports the code, the page address, the state, the picture size,
the fps and whether sound arrives. The guest opens `/laptop` on the gateway,
enters the code and shares a screen or a tab. The gateway relays only the WebRTC
offer and answer (`GET` and `POST /laptop/api/{code}`) over the booth's control
socket. Pictures and sound go straight from the laptop to the booth PC when
possible, with a TURN relay as a fallback. The core uses ICE, decodes H.264
or VP8 and Opus, and the page asks for the booth's output frame
rate. One laptop connects at a time, and a second one gets `busy`.
`DisconnectLaptop` ends the session and keeps the code.

From 1.97, `LaptopStatus.holdingPrevious` means the card still shows the
last picture of an earlier share. A new share stays in preview without sound
on the outputs until the operator takes the card again. Reconnecting the
same share after a network interruption needs no new take.

A laptop card goes on air only when the operator takes it. Until the first
picture arrives the outputs stay as they were, and if the laptop drops while live,
they keep its last picture. myPlan offers the card only to a booth on 1.75
or later (plan feature `laptop`), and the gateway refuses to turn another card
into a laptop card or back.

### Library uploads from the Web in protocol 1.75

On the Web, a picture or MP4 video for the library goes through the gateway, not
through a card. The browser that has control sends the file to `POST /access/media`
with the `X-File-Name` header. The gateway checks and scans the file and answers
`{"upload": "<32 hex>", "name": "..."}`. The client then sends `ImportMedia` with
`upload` and optionally `background`. The booth fetches the file once and answers
`Done` with the library path, as for a local import. A newer upload replaces a file
the booth has not fetched, and an unfetched file is removed after an hour.

### Songs added without internet in protocol 1.72

`ProposeSong` prepares a new song when the online lyric check cannot answer.
The proposal has `review.status` unavailable and `presentation.lyricsUnchecked`.
Save it as any other song. A replace keeps the mark of a saved song. Send the
`lyricsChecked` operation when `CheckLyrics` answered with a match or no match.
`PresentationSummary.lyricsUnchecked` and the `LYRICS_UNCHECKED` finding show
which songs still need the check.

### Saved lyric edits in protocol 1.71

The booth advertises `lyricDelete` when it can check explicit slide deletions.
Send `EditPresentation.deletedSlideIds` in the original slide order. Keep the
merged IDs separate in the myPlan request. A merge retains the preceding cue.
A deletion must leave a slide in its section. The booth checks the current
revision and rejects changes to protected or referenced slides.

### Booth updates in protocol 1.70

Installed booths report `update_checking` during the check and download.
`update_download_percent` measures the transfer only. Wait for `update_ready`
before offering a restart. During a live rundown, confirm the current
`cue_preview.position` even after Clear all. End Live releases this guard
when all outputs have stopped.

### End Live in protocol 1.69

Send `SegmentControl.END_LIVE` with the current visit, revision and
`RunChange.from_position` from the confirmed preview. The booth checks the
position again before it clears the output, releases the speaker session and
removes the recovery frame. The rundown keeps its progress and skipped cards.
`Clear all` keeps the session open. `Start again` resets the run.

### File sync in protocol 1.68

The booth and its paired Web operator can request `GetPlanSync`. Each row
describes the next incoming file for one card or the next outgoing original.
`count` includes that file. Match progress to both ID and version. A full
byte count still needs verification. Use `ListPlanAttachments` for receipts
and the rundown revision for placement. Never play a queue entry.

### Booth access in protocol 1.67

Only the local operator can read `BoothAccess.devices`. To disconnect one device,
send its opaque ID in `SetBoothAccess.disconnectDevice` without other fields.
The response confirms removal after the gateway revokes that device for this booth.
The server rejects writes to the legacy passcode field.

From protocol 1.94, `SetBoothAccess.newPasscode` without other fields makes a new
passcode. The core chooses it. Every phone and browser then has to connect again.
`BoothAccess.planLink` opens the first screen of myPlan with the booth and its
passcode filled in. It holds the passcode, so show it only together with it.

### Test library in protocol 1.66

Show **Use test library** only when `SetupInfo.test_library_available` is true.
The local booth checks the internal feed again on `RestoreBackup.test_library`.
Public installations and older cores omit this capability.

### Restart confirmation in protocol 1.65

Send `ApplyUpdate` from the booth computer. Set `version` to the downloaded
version that the operator selected. If an output is active, ask the operator
to confirm the restart. Include the `CuePreview.position` from that prompt
in `confirmed_position` only after the operator selects **Restart now**.
Omit the position when all outputs are clear.

If the booth returns `STALE_REVISION`, check the latest output and version.
Wait for a new operator action. Clients through 1.64 can still send an
empty `ApplyUpdate` while all outputs are clear.

### Operator preferences in protocol 1.64

On the booth computer, use `GetSetup` and `SetSettings` to read and change
`operator.ctrl_tab`, `text_percent`, `high_contrast` and `reduce_motion`.
An omitted field keeps the saved value. Text size is a minimum for the operator
window. System accessibility settings take precedence. The preferences leave
all presentation outputs unchanged.

### PowerPoint editing in protocol 1.63

Keep the `Welcome.session` value from when the editor opened. Send it as
`ImportDeck.editSession` on every in-place write (`editBase` is nonzero).
After a booth restart, keep the draft and reopen the source before applying
changes. A revision number alone can match a different version after restart.
A reconnect to the same booth session preserves the usual revision checks.

### myPlan presentation files in protocol 1.59

A booth that advertises `planMaterials` accepts a batch of pictures on
one saved card. Send `ImportPlanAttachment.card`, `image_title` and
`image_slides` in source order. Each entry needs only its attachment ID
and received version. Leave the single-file fields empty. The core verifies
each file against the card manifest before it creates one presentation in
the PPT library. A retry with the same ordered versions returns the same ID.
Use the existing single-file request for a document or a clip.

### Presentation order in protocol 1.58

Adjacent cards with the same nonempty `Item.sequence_id` form one sequence
in Edit. The booth still plays each card with its own controls. A custom
`SlideRange.slide_order` lists source slide IDs in playback order before
the range is applied. An empty list follows the library. Keep all builds of
one page together. Slide order in another rundown remains unchanged.

### Backup progress in protocol 1.57

An installed booth can include `HealthReport.backup` in Readiness. The mode
identifies the text library (`data`), active service (`event`) or full transfer
(`lan`, `local`, `move`). Display `done` and `total` in bytes and `speed` in
bytes per second. Only `saved` and `dataSaved` confirm cloud commits. They
and `expires` use Unix seconds. Zero means there is no confirmation. A
completed byte counter can still be waiting for verification. The installed
operator controls transfers locally. This report contains no recovery code.

### Stage timers per segment in protocol 1.56

On a booth with protocol 1.56 or later, set `SegmentMedia.stage_timer_seconds`
to 1 through 86400 seconds. Omit the field to disable the automatic timer.
The first live card starts the Stage timer. Changing segments suspends it.
Returning to the same segment with the same duration restores the remaining time.
The existing Stage timer commands and telemetry control the active timer.
A manual timer takes priority. The segment countdown overlay is independent.

For a presentation, enable `StageLayoutInfo.speaker_monitor` to fit the
current and next slides to the monitor. A screen variant can override this
choice. The built-in presentation layout enables it by default. A custom
layout keeps its elements when the operator switches modes. Send
`RenderOutput.speaker_position` with the page, total, step, step count and
language to preview the deck with only two slides in the request.

### Canva progress and PowerPoint playback in protocol 1.56

With `Hello.protocol_minor` at least 56, a Canva import or manual refresh
can report `CANVA_QUEUED`, `CANVA_LINK`, `CANVA_OPENING`, `CANVA_SLIDES`,
`CANVA_MEDIA`, `CANVA_FINISHING` and `SAVING`. Use `completed / total` only
when the total is positive. It measures saved slide images. Extra clicks
increase `canva_steps` on the same slide. A progress update can repeat while
a clip plays. Keep the request open until the response arrives. An unchanged
verified design can return an existing presentation ID.

Booths that advertise `canvaPackages` can receive a prepared myPlan
presentation while the operator works. `CanvaSync.transfer_percent`
measures the file bytes received. Only a matching library entry confirms
that the booth has verified the package and saved the presentation.
An interrupted transfer can retry without replacing a slide on air.

For PowerPoint, `DeckImported.pptx_pages` counts physical slides.
`slides` counts selectable states and `pptx_transitions` counts animated
page changes. Live commands use the state index. The initial state has
label `N`. Each additional click has label `N.K`, where K starts at 1.
Group these states when moving a page. Use physical page numbers in
`GetDeckPage`, in import corrections and in review findings.

Preserve `Slide.pptx_phases` when saving a slide. The booth plays these
effects on the cue clock. Each `delay_ms` starts at the end of the preceding
effect or at the take for the first effect. Optional `bounds` contain x, y,
width and height as fractions of the slide. A phase does not consume a
remote command or change the selected state.

For in-place PowerPoint edits, set `edit_base` to the revision when the
editor opened. Send all changes relative to that base. Set `source_revision`
to the latest confirmed revision each time. Save requests run in sequence.
A request with no changes restores the base during that editing session.
A stale revision or a file changed outside the editor stops the write.
An empty `edit_base` retains the earlier copy workflow.

### Live acknowledgements in protocol 1.55

`Done.live_frame` identifies the frame in which the core processed a
Live command. Use telemetry at or after that frame to confirm the position.
An earlier frame can still be in transit when the reply arrives. Several
commands can share a frame. Show only the position reported by the booth.
Older cores omit the field.

### Local display status in protocol 1.55

`HealthReport.booth.displays` contains the logical screens with physical
output windows. Use the screen ID to look up the screen name. A zero
size means that the monitor is absent. If `window_failed` is true, the
renderer could not open the output. A stale or absent sample gives no
information about display connections. No Windows device paths are sent.
The dimensions describe the monitor as Windows sees it. Check the final
image at the projector or LED panel.

### PowerPoint import progress in protocol 1.54

Set `Hello.protocol_minor` to 54 or later to receive `DeckProgress` on
the requesting connection. Match `request_id` to an outstanding
`ImportDeck` or `ImportPlanAttachment`. The phase can be `CHECKING`,
`DOWNLOADING` (with the catalog family), `RENDERING` (completed slide
images and total), or `SAVING`. Intermediate messages can be skipped.
Use the final response to confirm the save. Ignore updates for closed
or completed requests.

### Service preparation and live outputs in protocol 1.49

- `DeckImport` reports pages to review and possible text overflow. Each
  `MissingFont` lists alternatives ranked on the booth. For an editable
  source, send `ImportDeck.source_id` and corrections with an empty path.
  Page numbers start at 1. Paragraphs start at 0 and must match the original
  text. The result is a separate presentation. To replace a single card,
  update its reference in a revision-checked rundown edit.
- `RundownProgress.resume` identifies a confirmed position in the playing
  order. Verify the revision, slide, occurrence, visibility and current booth
  state before preparing it. A new take requires a separate operator action.
- An absent screen `motion` follows the shared entrance. Stage text appears
  immediately. On stage, `next_title` identifies the next playable card even
  when the next slide belongs to the current one.
- `Prop.graphic` targets one audience output. With `on` set, it replaces
  the current graphic and starts a new timer. Zero seconds holds the graphic.
  Read `Telemetry.graphic` for the confirmed state. Clearing props also
  clears the graphic.

### Text entrances in protocol 1.48

`LookInfo.entrance` accepts `ENTRANCE_LINES`, `ENTRANCE_WORDS` and
`ENTRANCE_CHARACTERS` for audience screens. Offer these values only when the
booth supports 1.48 or later. A card override stores the same choice as a
shared preset. Stage screens and the static preview show the finished text.
`entranceDurationMs` sets the full duration from 100 to 10000 ms. Zero uses
1440 ms for groups or the existing 250 ms for Fade and Rise. `revealDirection`
orders the groups from the start, the center or the end of the text.
`afterMotion` and `motionAmount` control a single eight-second movement once
the text has appeared. Each new take interrupts the previous clock.

On the automatic lyric preset, `lyricDefault` lets songs in Song and SING
with `ENTRANCE_NONE` inherit that preset's animation, even with a private
layout. `ENTRANCE_OFF` keeps the slide transition. An explicit effect always
wins. Only a new take picks up a change to the animation.

### Countdown visibility in protocol 1.47

`HIDE_TIMER` hides the segment countdown without changing its clock.
`SHOW_TIMER` shows the current time or final caption. Offer it only when
`SegmentState.countdown_hidden` is true. A countdown that expired without
a caption has nothing to show. `RESTART_TIMER` still resets the time.
Earlier booths stop the countdown on `HIDE_TIMER` and cannot restore it.

### Preset history timestamps in protocol 1.46

`PresetVersion.replaced_ms` stays a Unix timestamp. To show the date and
time at the booth, add `booth_offset_minutes` to the UTC time of that
version. An older core can omit the offset. In that case, show UTC and
label it explicitly.

### Live service timing and omissions in protocol 1.45

Use `Telemetry.booth_second` for the local clock at the booth. The active
card's elapsed time is `time - segment.item_started`. A `CHANGE_ESTIMATE`
command sets the total estimated duration of this visit, in seconds.
Omit the value to use the plan again. It leaves the output and timers alone.
Send the existing estimate in `expected_seconds`, including its absence.

`SKIP_ITEMS` and `RESTORE_ITEMS` change `progress.skipped` for this run.
Automatic playback, Next, Previous and the Stage preview follow those marks.
A direct take restores that card. Start again resets the marks.
All three commands require the segment visit, rundown revision, run number,
live card ID and card visit. Discard a stale action and show the new state.

### Screen layout and saved versions in protocol 1.44

Each audience output can define safe margins and a minimum percentage for automatic
text resizing. `RenderOutput` reports text outside the safe area. `FitText` can
measure a verse against an unsaved preset without changing the library or Live.
For `GetDisplayPresets`, set `history_for` to the preset ID to get up to 12
previous versions, newest first. Restore through the normal checked preset edit.
With `expected`, send all screen rows. Omitted rows and designs are removed.
Without a snapshot, omitted settings retain their previous values.

### Booth measurements in protocol 1.43

`HealthReport.booth` is optional. It reports the active adapter, texture cache size,
local audio output, current video sources and work per frame over up to ten seconds.
Frame work ends at submission. It excludes sleep and downstream display latency.
An absent or stale sample cannot confirm device health. Older clients can still use
the findings and score. A CPU video decoder alone is not a failed playback.

### myPlan manuscripts in protocol 1.42

An item in the `Liturgi` category can carry up to 20,000 characters of
`liturgy_text` from the PIC. The operator prepares a presentation from this
text in Edit. Saving a manuscript never changes the playing presentation.
Keep the source on the item when linking the prepared slides.
For a song, `sung_language` (id, en, zh or empty) records the PIC's choice
for that service. The operator reviews it before setting display roles.

### Song styles and liturgy in protocol 1.41

A song with `Slide.lyric_languages` keeps the original lyrics in the slide
text box. Each translation has one line for every source line. The primary
language is the one the congregation sings. All outputs use the same slide
breaks. The renderer adds parentheses around the other languages. For each
output, the preset uses its template font for a single language and
`ScreenDesign.lyric_main` and `lyric_translation` for multiple languages.

When `Presentation.liturgy_screen_id` identifies a broadcast output, each
group is one audience page. The broadcast output shows one slide of that
group at a time. The audience page uses the same lines in the same order.
The next group starts a new page on both outputs.

### Live lyric edits in protocol 1.40

For an automatic save, set `EditPresentation.protect_live_lyrics`. The booth
checks the result of all operations against the slide on air before it
commits the edit. It matches the source slide ID and its occurrence in
the song order. If the edit would change or remove the displayed slide,
the booth returns `ERROR_CODE_REJECTED` with `LIVE_LYRICS_CHANGED`. It writes
no revision and emits no change event. Keep the draft for the operator
to review. Clear the flag for an explicit **Apply to Live**.

Older cores can ignore the field. Update the booth and client together.

### Video background samples in protocol 1.39

`RenderOutput.background_sample` can request the video moment from a
contrast finding. The core resolves the background as usual and compares
its path with the sample. A different video, a still or a solid fill uses
the normal preview. Only a successful match returns
`OutputPicture.background_at_ms`. The request does not seek a live player.

### Sender status in protocol 1.38

For each active NDI or OMT output, `OutputState.video_overrun_permille`
reports a warning in tenths of a percent. The core counts missed render
deadlines and frames replaced in the sender queue over 20 seconds. The
denominator is the number of frames due, excluding deliberate holds of a
still image. It sends zero without a receiver, during an incomplete sample,
when fewer than 100 frames were due,
or when the rate is at most 1%. Reconnecting starts a new sample.
The health report groups affected outputs in `OUTPUT_VIDEO_OVERRUN`.
The cumulative `dropped` count still measures queue replacements alone.

### Visual media in protocol 1.37

`MediaShelf.assets` has one entry per path. A file can appear in both
galleries. Include it in backgrounds when `background` is true. Include
it in posters and videos when `foreground` is true or `background` is
false. This also works with older cores that omit `foreground`.

### Stage mirrors in protocol 1.98

When a Stage layout refers to a missing or preview-only screen, the booth
uses the active output in `SetupInfo.stage_fallback_screen`. An empty ID
means that the area stays blank. Older booths omit this field. The saved
layout keeps its original link so the screen can reconnect.

### Display defaults in protocol 1.36

`GetLooks` includes the resolved choices for each content type in
`LookList.effective_auto`. An empty screen ID identifies the audience preset.
A stage screen ID identifies its layout. Use `stage_start` for a stage screen
without an applicable rule. An explicit slide cue or card override still takes
precedence. The fields contain display names and IDs only. Web clients do not
need access to local device settings.

### Presentation controls in protocol 1.35

Use these controls only when the core reports protocol 1.35 or later.

- For a speaker remote, use `Telemetry.deckNavigation` on an imported PDF or PowerPoint presentation.
  Each available direction has a zero-based page index in the current card's playing order.
  Check for the presence of `previous` and `next`. Zero is a valid index.
  A single page can have a token with neither direction.
- Send `LiveCommand.deckStep` with the current `token`, `fromSlide` from `Telemetry.slide`, and `previous`
  set to true for the previous page. Wait for the new live position before you send another step.
  From protocol 1.63, include `expected.fromPosition` from the same `Telemetry.cuePreview.position`.
  If the preview has a rundown revision, also include the live rundown ID, revision and run.
  For a standalone presentation or legacy playlist, send only the position in `expected`.
  Discard a pending step after the position changes, even if the same page is visible again.
  The core checks the token and position when it applies the command. A step skips disabled pages.
  It cannot leave the card or take an operator's prepared cue.
- Stop remote control if the token changes or disappears. After a rejection, read the current live state.
  Never retry with `next` or `previous`. These commands can change cards.
- For the operator, `Telemetry.deckBoundary` protects the entire segment, including inserted clips.
  In a legacy playlist or a standalone presentation, it protects the current card.
  This protection also applies to automatic playback and older PPT records without import data.
  Require an explicit selection to leave. Send `goItemId`, `goItem` or `goSlide` with the selected target.

Versioning rules for external tools are at the top of the .proto file: same major required, additive
changes only within a major, unknown fields and enum values ignored, JSON is proto3 canonical JSON
(lowerCamelCase, enums by name, 64-bit integers as strings).

## Wiring it to the core

```rust
let mut library = api::Library::from_model(&model_library);
let (queue, commands) = std::sync::mpsc::channel();
let (api, _server) = api::start(api::Config::default(), &library, std::sync::Arc::new(queue))?;
// every frame, on the core thread:
while let Ok((command, reply)) = commands.try_recv() {
    let result = match api.apply_edit(&mut library, &command) {
        Some(edit) => edit, // applied, published and broadcast
        None => /* Command::Live: map to core::cue::Command, cue.apply(..); api.live(..) per cue::Event;
                   Err(text) becomes api::library::error(pb::ErrorCode::Rejected, text) */ todo!(),
    };
    let _ = reply.send(result);
}
api.telemetry(/* cue.telemetry(now) mapped to pb::Telemetry, plus frame, time, wall clock */);
```

`pb::LiveCommand`, `pb::LiveEvent` and `pb::Telemetry` mirror `core::cue::{Command, Event, Telemetry}`
case for case. `api::Library` hands out `Arc<engine::model::Presentation>`; the cue engine borrows
`&Library` today, so applying edits to what is live needs it to hold Arc'd documents.

## Measured choices (examples/, real library, this server)

- Server: axum. Round trip and CPU at 1,000 messages/s equal to plain tokio-tungstenite
  (`examples/ws_servers.rs`), and it gives one port for the WebSocket, `?format=` and later the
  browser stage page. fastwebsockets writes every frame with its own syscall: 60 times the CPU on a
  burst (2.4 s against 40 ms per 100,000 messages).
- JSON: pbjson (canonical proto3 JSON, readable by protobuf-es, Dart's protobuf and any proto3 JSON
  parser) over prost-build serde attributes (Rust-specific shapes, enums as numbers). Encode speed is
  the same; pbjson decodes slower (median song 209 us against 46 us), which only matters for
  whole-document edits sent as JSON (`examples/convert.rs`).
- Snapshots: imbl::OrdMap. An edit while the API thread holds the previous snapshot costs 7 us (of
  which 5.7 us is cloning the edited presentation) and keeps 1.5 KB extra, against 26 us and 22 KB
  for a plain Arc<Vec>, 55 us and 68 KB for a plain Arc<HashMap> (`examples/snapshots.rs`).
- Converter (model <-> protobuf): 22 ms plus 10 ms encoding for all 1,340 presentations, 10 us plus
  6.5 us for the median song, 0.4 ms for the library index. Exact round trip on the real library.
