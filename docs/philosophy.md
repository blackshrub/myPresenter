# How myPresenter works

Status: agreed with the owner on 11 December 2026. The operator screen layout in section 6 is built (layout v2).

This page explains the thinking behind myPresenter. Read it before you use the app for the first time. After this page you know where each thing is kept and where to change it.

## 1. One event, moving forward

myPresenter is always used for an event. Every event runs from start to end in a planned order. A Sunday service at GKBJ Taman Kencana runs like this:

1. **Pre-service**: a slideshow of announcements before the service.
2. **Opening**: a countdown and the opening video.
3. **Praise & Worship**: song lyrics, the Apostles' Creed, a litany prayer.
4. **Sermon**: the preacher with their slides.
5. **Closing**: the closing songs.
6. **Announcements**: a slideshow of announcements.

The operator moves forward in that order. Space always goes to the next step: the next slide, then the next item, then the next segment.

## 2. The structure

| Level | What it holds | Example |
| --- | --- | --- |
| Library | All content, stored once | the song "Amazing Grace", the opening video, a sermon deck |
| Template | The pattern of one kind of event: its segments and the content that never changes | "Sunday Service", "Christmas Service", "Conference" |
| Rundown | One dated event, made from a template | "Sunday Service · 13 Dec 2026" |
| Segment | A part of the event | Pre-service, Opening, Praise & Worship, Sermon, Closing, Announcements |
| Item | One piece of content in a segment | a song, a video, a slideshow, a deck, a reading, a countdown |
| Slide | One step inside an item | a part of a song, a page of a deck, a picture in a slideshow |
| Screen | Where slides show | Audience, Broadcast, Stage |

Content is stored once, in the Library. Templates and rundowns only point to it. When you correct the spelling of a song in the Library, every rundown that uses the song gets the correction.

## 3. The template keeps what stays, the rundown keeps what changes

- Content that is the same every week goes in the template. Examples: the Pre-service slideshow and the Opening video.
- A segment whose content changes every week stays empty in the template. Examples: Praise & Worship and Sermon.
- A new rundown is made from a template. The template's content appears at once, and the operator fills only the empty segments.
- Content that stays is changed in the template, not in the rundown. In a rundown, template content shows locked, marked **From template**.
- Every item belongs to one of two levels: the template level or the rundown level.
- For an event with another pattern, the operator makes a new template or duplicates an existing one.

## 4. One rundown for one Sunday

One Sunday has several services in exactly the same order. All the services of that day use one rundown.

Between two services, the operator chooses **Start again from the top**. The position goes back to the first item, the done marks go, the timers go back to their start and the stage message is cleared. A fix made during the first service, such as a typo in a lyric, stays for the next services.

## 5. Every item shows on three screens at once

- **Audience**: the LED wall in the church, through vMix.
- **Broadcast**: text on a transparent background for the YouTube stream, through OBS.
- **Stage**: the screen in front of the stage for the preacher, the worship leader and the musicians.

One **display preset** decides what all three screens show. The preset is chosen from the kind of content: **Songs**, **Scripture**, **Announcements** or **Sermon**. This rule is set once and runs by itself. The operator changes the preset only for special cases.

## 6. The operator screen

The rule: what is on air and what comes next are always the brightest. Everything else stays quiet until you need it.

Give each operator goal one place, one name, and one way to act. Keep status,
findings, and fixes in one flow. A link from a card or screen opens the same
action. Confirm the result when evidence arrives. Put rundown and system
findings in **Readiness**. Label each score with its scope.

- **Top**: the service map. The segments that are done, the one running and the ones to come.
- **Left**: the rundown, grouped by segment. LIVE and NEXT are always in view.
- **Centre**: the content of the item that is running. Its shape follows the kind of item: a slide grid for songs and decks, a player for videos, a slideshow for announcements, a countdown for the opening.
- The **right** shows each screen with its controls. Keep the stage timer with the stage screen.
- The **bottom** shows the next cue, **Next** and the controls to clear the screens. Group display and message controls on the left. Show other tools when they are active or need attention.

A solid red tag or frame marks live output. Green marks the next cue. Amber signals a problem. Use red text and icons for actions that can remove or overwrite work or interrupt control. Name the consequence. Distinguish keyboard focus from the current selection.

## 7. Rules are set once

myPresenter does the repeated work:

- display presets follow the kind of content;
- lyric spelling is corrected to the church's rules and compared with the lyrics published online;
- scripture slides are compared with the church’s Bible translation;
- the system health panel checks vMix and OBS and offers fixes.

The operator approves, the app does the work. Before anything changes a screen that is on air, the app asks first.

## 8. Live and Edit

Two tabs of the same size are at the top left: **Live** and **Edit**. F12 switches between them.

- **Live** runs the event. A right-click opens actions for that slide, card or segment. Keep the slides, screen monitors and **Next** in view during a quick edit.
- **Edit** provides the full tools for lyrics, pictures and videos, the rundown, templates, display presets and outputs.
- Group rundowns with templates. Keep display presets and outputs together at the bottom. When Edit has no selection in the same rundown, open the card in view in Live. Keep an existing selection.
- In the **Library**, select the content. Use **Add to rundown…** to select its destination segment. Apply a background to a card.
- A repeated Chorus appears in the Live grid immediately. Keep the current slide on air. **Next** follows the saved order unless the operator has set a different cue.
- New cards are ready to select in Live. Adding a card does not put it on air. Hold a change to the lyric on air until the operator selects **Apply to Live**, the main button. **Save without showing** keeps the correction for the next time the lyric is selected or occurs.
- F8 advances the show in either workspace, even while the operator types. Space inserts a space in a text field. Keep the draft open on the same item.
- Media removed while it is on air stays on air until the operator moves on.
- Edit shows the screens on air small, read only. F1 to F6 work in both tabs.
- Live and Edit use the same cards. In Live a click puts the card on air. In Edit a click opens the card to change it.

## 9. Display presets

One display preset sets all three screens at once: Audience, Broadcast and Stage. An example is **Songs**: text over the background on Audience, a band at the bottom of the stream, the current and next lines on Stage.

- In Live, the **Display** tool shows each preset as a card with a picture of the three screens and one plain sentence.
- **Auto** picks the preset from the kind of content. The operator's choice holds until another item goes on air, or until Auto is chosen again.
- In Edit, open **Screens > Display presets** to change a preset. Its three screens show side by side.
- One preset changes all three screens, so a change to a preset waits for **Apply**, with Undo after it. During a service the page stays locked until you unlock it.
