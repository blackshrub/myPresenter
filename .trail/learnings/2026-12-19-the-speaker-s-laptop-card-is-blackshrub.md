---
title: "The speaker's laptop card is only proven with the real booth, the real speaker page and the app together"
author: Blackshrub
date: 2026-12-19
id: l-fda33ecd
scope: repo
status: active
src: agent
touches:
  - api/README.md
  - api/examples/support/pb_serde_attrs.rs
  - api/proto/mypresenter/api/v1/api.proto
  - api/src/lib.rs
  - api/src/pb.rs
  - apps/myplan/tests/service.json
  - core/src/bin/mypresenter.rs
  - core/src/cue.rs
  - core/src/laptop.rs
  - core/src/music.rs
  - core/src/show.rs
  - core/src/videos.rs
---

## Decided
- A slide whose picture or video is not ready leaves the audience screens as they were before the take: the show keeps the show before it and draws that. Holding only the slide was not enough: the held lyrics moved to the card's design and lost their background, because a screen draws its slide with the design of the show on air now.
- A slide waits for its picture only until a screen has shown it once. After that a new design with a picture, a file that opens again or Undo of a clear never brings an older slide back. Words never wait for a picture in their design: the decoding queue can be long.
- The card asks the booth for one more "Next" picture instead of a stream of its own, so the desktop and the Web share it.
- Logo ends when the picture, video or laptop taken under it is ready: ending it at the take brought the old slide back. Words end it at once. A slide for Stage only does not end it.
- A video that a screen still draws is never closed to start it again. It is prepared again after the screens let go of it.

## Tried and ruled out
- Checking the card against a fake booth. It passed, and the card was black in the released 0.4.14 for three reasons the fake did not have: the picture of the next slide drops every video so that a clip does not start early, the Web gets a limited number and kind of pictures, and no picture came before the first take because the app selects its rundown only with that take.
- Holding the old picture on screens whose new design hides the slide. It would open videos nobody sees and stop the automatic advance.
- Judging "still on the screens" from the last take only. With Logo switched on after the card already waited, the booth forgot the held video and closed it. The show now learns it from each drawn frame.

## Watch out
- A still laptop screen sends no new picture. A view that opens later needs the share's last one.
- A new Mac has no sound output chosen, so everything is silent there without an error.
- The booth program has no version or help switch. Any start runs a booth on the default data folder, so give it a folder of its own.
- Going back from a video to a laptop card without a laptop made the released 0.4.15 flash black about once a second, and the software renderer used for tests here did not show it. Next is prepared only in the spare time of a frame, and that renderer leaves none. The server's graphics card showed it in the same scenario.
- A media card in a rundown is a background unless it is marked as standalone. A test library needs that mark for a video on the whole screen.

In the code: core/src/show.rs (before, kept, shown_take, waiting, standby_leaves, drawn, frame, frame_ahead, preload), core/src/laptop.rs (Pictures, on_card), core/src/remote/web_preview.rs (COUNT), core/src/cue.rs (ahead), ui/lib/show/previews.dart (laptopPreview). To run it all here: `unshare -rn`, a dummy interface with 10.9.9.1/24 and a default route, tools/qa/gateway.py with a release core, and two Chrome windows. Replace only getDisplayMedia on the speaker's page, by a canvas stream and a tone. `VK_DRIVER_FILES=/usr/share/vulkan/icd.d/nvidia_icd.json` runs the core on the graphics card.
