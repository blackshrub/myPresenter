# Roadmap

What we build next, in this order. Tick an item when it is on `main`, checked by `tools/check.sh`, and add the version when it is released. The owner agreed to all of it on 24 Dec 2026.

Everything that is ticked here is in version 0.4.27, unless the item says otherwise.

The aim: a church can move to myPresenter in an afternoon, with the equipment that it already has, and the operator window stays as calm as it is now. A new source or device is chosen once in Settings and stays out of sight until then.

## 1. Other churches can switch

- [x] Songs from other programs: OpenLyrics and OpenLP ([#12](https://github.com/blackshrub/myPresenter/issues/12)), OpenSong, ChordPro, EasyWorship and FreeShow. Songs already in the library are skipped, and the result says how many.
- [x] Bibles: add a translation from a file in the app (OSIS, USFM, Zefania XML, and the JSON of our own tool).
- [x] The README and the site say only what the app does today, and mark what comes with the next version.
- [x] The Windows installer on the GitHub release page, made by `tools/package/github-installer.sh`. The Mac package stays on our site.
- [ ] A winget package. Its files are in `tools/package/winget/`, and nobody has sent them to Microsoft yet: the owner decides that.
- [ ] A signed installer for Windows. Waits for the owner: it costs money and needs an identity check.

## 2. Equipment of small churches

- [x] Lyrics over black or green on an HDMI output, for a switcher such as an ATEM Mini. Tested with the pictures that the app draws, not yet with a real switcher.
- [x] A camera or an NDI source behind the lyrics. Tested with a real NDI sender and a simulated camera, not yet with a real USB camera or capture device.

## 3. Other equipment starts the slides

- [x] MIDI in: a note or a program change chooses a slide, a section, next, previous or clear.
- [x] OSC in, with the same actions.
- [x] A Bitfocus Companion module over the existing API, which also covers Stream Deck.
- [ ] The Companion module in the list of modules inside Companion. It is under MIT, passes the check of Bitfocus and runs in Companion 5.1.5. Bitfocus still has to make its repository and review it. Until then people import the file from the release page.

## 4. SDI

- [x] A DeckLink or UltraStudio output with key and fill. We have no card, so it is tested against a simulated driver only. It stays marked as untested on real hardware until somebody confirms it.

## 5. New operators

- [ ] Practice with an earlier service: the rundown runs in the operator window only, and nothing reaches the screens.
- [ ] The benchmark against FreeShow again on Windows with the operator window, before we publish any figure.

## 6. Engines

[Which engines are ours, and why](decisions.md#our-own-engines-and-the-others).

- [x] The newest wgpu, with a check that says when a newer one is out.
- [x] Search that keeps the songs of every word ready.
- [x] The last picture stays on the screens when the engine crashes, on Windows. A small window of the starter program lies under each output and keeps that picture until the engine is back. Tested with a crash in Wine, not yet on a real projector.
- [x] The same on the Mac. The engine starts a small second process for it, because the operator app can close while the show goes on. Tested with real windows on a Mac (`display/tests/last_picture_mac.rs`), not yet on a real projector.
- [ ] Compare the frame times of the DXGI swapchain that wgpu 31 offers for Vulkan on Windows. No build is needed: start the engine with `WGPU_VULKAN_SWAPCHAIN_KIND=dxgi-hwnd`. It needs a Windows computer with a GPU.

## What we leave out

These would make the app fuller without helping a service: lighting control, our own streaming encoder, chord charts for musicians, a video editor, a plugin store and the CCLI song usage report. A church that needs one of them has better separate programs for it.
