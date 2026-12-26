<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/brand/final/lockup-horizontal-dark.svg">
    <img src="docs/brand/final/lockup-horizontal-light.svg" alt="myPresenter" height="56">
  </picture>
</p>

<h1 align="center">Free, open-source church presentation software</h1>

<!-- download -->
<p align="center">
  <a href="https://github.com/blackshrub/myPresenter/releases/download/v0.4.30/myPresenter-0.4.30-Windows-x64.exe"><img src="docs/readme/download-windows.svg" alt="Download for Windows, Windows 10 or 11" width="296" height="76"></a>
  <a href="https://mypresenter.gkbj.org/download/myPresenter-0.4.30-macOS-Universal.pkg"><img src="docs/readme/download-mac.svg" alt="Download for Mac, macOS 13 or later" width="296" height="76"></a>
</p>
<!-- /download -->

<p align="center">
  <a href="https://mypresenter.gkbj.org/try/">Try it in the browser</a> ·
  <a href="https://mypresenter.gkbj.org/features/">All features</a> ·
  <a href="https://mypresenter.gkbj.org/guide/">Guide</a> ·
  <a href="#compared-with-propresenter-easyworship-freeshow-and-openlp">Compare</a> ·
  <a href="#run-it-from-source">Run from source</a> ·
  <a href="CONTRIBUTING.md">Contribute</a>
</p>

<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/readme/three-screens-en-still.webp">
  <img src="docs/readme/three-screens-en.webp" alt="One song on three screens: large lyrics over a moving background for the room, the current and next lines for the stage, and a lower third for the stream">
</picture>

myPresenter shows song lyrics, Bible verses, sermon slides and video during a worship service, on Windows and macOS. One press of Space changes three screens, and each gets its own picture: large lyrics over a moving background for the room, the current and next words for the musicians, and a transparent lower third that OBS or vMix puts over the camera.

Its engine is our own: high-performance Rust that draws every screen on the graphics card. [In 1,551 slide changes at 60 fps it skipped no frame](#a-high-performance-engine-of-our-own).

myPresenter is made by GKBJ Taman Kencana, a church in Jakarta, for its own booth. The app is in English and Indonesian, and [your songs can be in 37 languages](#songs-and-bibles-in-your-language). It is free, without a subscription, under the GPL-3.0 licence.

## Three apps for one service

![myPlan on a phone, myPresenter on the booth monitor and myPresenter Remote on the phone of a speaker](docs/readme/family.webp)

| | Who uses it | What it does |
| --- | --- | --- |
| [**myPlan**](#myplan-the-service-is-ready-before-sunday) | The person who plans the service | Builds the rundown at home, with songs, readings and files |
| **myPresenter** | The operator in the booth | Shows it on every screen, and draws the pictures itself |
| [**myPresenter Remote**](#mypresenter-remote-the-speaker-holds-the-slides) | The speaker | Moves their own slides on their turn, from the app for Android or iPhone or from the browser of any phone |

## Backgrounds that the app draws

![Twenty of the backgrounds: stained glass, paper, gold line patterns, candles, stars, crowns, lilies and a dove](docs/readme/wall.webp)

262 moving backgrounds come with the app, and 150 of them follow the church year from Advent to Christ the King. Your graphics card draws them live, so there are no video loops to buy or download. Change the layers, colours and light, or make your own.

![The background library, sorted by the church year, with a preview behind the words of a song](docs/readme/backgrounds.webp)

## Lyrics that move with the song

<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/readme/lyrics-motion-still.webp">
  <img src="docs/readme/lyrics-motion.webp" alt="Six ways for the same two lines to appear, each over a different background">
</picture>

There are 22 ways for lyrics to appear, by line, word or letter. The app reads the title and the words, picks a style that fits the song, and gives a returning chorus a stronger one.

## Run the service from one screen

The red frame is on air and the green frame comes next. F1 clears everything, from any page of the app.

![The Live screen: a rundown on the left, the slides of a song in the middle, and the three outputs with the next slide on the right](docs/readme/live.webp)

**Something goes wrong?** Press F9 and choose what you see, such as a black screen or no sound. The app checks the outputs for the cause and offers the fix. If the engine itself crashes, the last picture stays on the screens while it starts again and puts the slide back.

![The emergency page with six problems to choose from](docs/readme/emergency.webp)

## Prepare it in minutes

**Paste lyrics, get slides.** The app finds the verses and the chorus, breaks the lines where they fit your real screens, and shows each slide before you save.

![A pasted song, split into sections and slides, with a preview](docs/readme/lyrics.webp)

**Arrange each screen by itself.** Edit the lyrics once. The room, the stage and the stream each keep their own layout, size and safe area.

![The layout editor with the Audience, Stage and Broadcast pictures of the same slide side by side](docs/readme/screens.webp)

**Find a verse while you are live.** Press Ctrl+K, type `isaiah 60:1`, and add it to the service. It finds the book in the language of your Bible too, such as `Juan 3:16`.

![Search with a Bible reference and its verse](docs/readme/scripture.webp)

**A large library stays fast.** A search through the lyrics of 10,720 songs takes 0.2 ms in our test, so the results keep up with your typing.

## Songs and Bibles in your language

![The Live screen with Psalm 23 in Chinese and an English translation under each line, on the room, the stage and the stream](docs/readme/languages.webp)

- **Songs in 37 languages**, from Afrikaans to Zulu, with Chinese, Japanese, Korean, Thai, Hindi and Tamil among them. The app suggests the language when you paste the words, and starts a section at names such as Coro, Strophe, 副歌 or 후렴.
- **A translation under each line.** Each language has its own font, size and colour on each screen, and the translation goes above or below.
- **The Chinese Union Version (和合本, 1919)** is included in traditional and simplified characters, next to the King James Version. Add another translation from an OSIS, Zefania, OpenSong, USFM or JSON file, if your church may use it.
- **Book names in 15 languages.** Type `約翰福音 3:16`, `Juan 3:16` or `Johannes 3:16`.
- **Search without accents.** Plain letters find a Vietnamese or Portuguese song too.

The buttons and the help are in English and Indonesian. The spelling correction works for those two languages, and leaves the words of every other language as they are.

## Bring your songs from another program

| From | What comes in |
| --- | --- |
| A ProPresenter 7 library | Songs, presentations, looks and playlists. They replace the library you have, so start with this one |
| Single ProPresenter files, `.pro` (version 7) and `.pro6` (version 6) | The words, the groups and the arrangement, also in Chinese, Japanese and Korean. They join the library you have |
| OpenLP, EasyWorship, FreeShow, OpenSong and ProPresenter 6 | All songs, with their verses, order and CCLI numbers. The app looks for these programs on the computer by itself |
| OpenLyrics and ChordPro files | The songs |
| PowerPoint, PDF and Canva | Slides |

The song import skips a song that you already have, so you can run it again. [How to bring your songs](https://mypresenter.gkbj.org/guide/import-songs-and-bibles/).

## Use the equipment you have

- **Cameras.** A USB camera, an HDMI capture device or an NDI source can be the background of a song. [How to add a camera](https://mypresenter.gkbj.org/guide/camera-behind-lyrics/).
- **Video switchers.** Send the lyrics on green or black over HDMI to a switcher such as an ATEM Mini, or with key and fill over SDI through a DeckLink or UltraStudio card. [The steps](https://mypresenter.gkbj.org/guide/lyrics-in-obs-and-vmix/).
- **MIDI and OSC.** A pedal, a pad, QLab or TouchOSC changes the slides, goes to the chorus or clears the screens. [How to connect them](https://mypresenter.gkbj.org/guide/midi-and-osc/).
- **Stream Deck.** Our module for Bitfocus Companion puts the live controls on its keys, and the keys show what is on air. The module is on the [release page](https://github.com/blackshrub/myPresenter/releases/latest).

Cameras, MIDI and OSC wait in **Settings**, under **More connections**. Nothing of this shows in the workspace until you set it up.

## myPlan: the service is ready before Sunday

![myPlan in a browser on a laptop and on a phone, with the same rundown](docs/readme/myplan.webp)

The planner builds the rundown on a phone, a tablet or in a browser, also when the booth computer is off. The booth receives it when it connects.

- Search the songs of your church, set the order of verses and choruses, and add readings.
- Attach a PDF, a PowerPoint file, pictures or video from the device, Google Drive or Canva. An interrupted upload goes on where it stopped.
- See what is still a draft, what is on the server, and what the booth has received.
- If the planner and the operator change the same card, you see both and choose.

Get it for [Android](https://play.google.com/store/apps/details?id=org.gkbj.myplan), [iPhone and iPad](https://apps.apple.com/app/id6847911756), or open it [in the browser](https://plan.gkbj.org/).

## myPresenter Remote: the speaker holds the slides

![Three phones: the speaker waits for their turn, gets the slide buttons, and goes to the next slide](docs/readme/remote.webp)

Give a speaker a code of four characters or a QR. They open it in the app for [Android](https://play.google.com/store/apps/details?id=org.gkbj.presenter.remote) or [iPhone and iPad](https://apps.apple.com/app/id6848158462), or straight in the browser of their phone. They need no account. (The App Store does not offer Remote in every country yet. The browser works in all of them.)

- It works over the internet, so the phone can use mobile data. It does not need the Wi-Fi of the booth.

- Send or replace the slides from home, and rehearse with private notes and a timer.
- The phone tells the speaker two cards before their turn. The slide buttons work only while their own card is on air, so nobody changes a screen by accident.
- See the current slide, the next one, the time left and where the service is.

A guest who brings a laptop can show it on your screens too, from Chrome or Edge, with a code and no cable.

**[See all 310 features with pictures](https://mypresenter.gkbj.org/features/)**, or read [the plain list](docs/FEATURES.md).

## A high-performance engine of our own

We wrote the engine in Rust for live screens. It draws every screen on the graphics card through Vulkan, DirectX 12 or Metal, and does not draw a screen again when nothing changed. NDI runs on its own threads, so a slow receiver does not hold up a picture. The engine is a separate program: when the operator window crashes, the screens stay on and the window comes back.

| Tested in December 2026 | Result |
| --- | --- |
| 1,551 slide changes at 60 fps on a Windows PC | **0 frames skipped** |
| Drawing a moving background in 1080p (NVIDIA Tesla T4, Linux) | **2.5 ms** median, 6 ms at most. One frame at 60 fps lasts 16.7 ms |
| Two hours with three 1080p NDI screens (NVIDIA Tesla T4, Linux) | **29 of 215,756** frames skipped |
| Operator window after a sudden stop, on a Windows PC | Back in **3.3 seconds**, and the show went on |

## Measured

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/charts/latency-dark.svg">
  <img src="docs/readme/charts/latency-light.svg" alt="From the Space key to the picture received over NDI: Audience 74.8 ms median and 93.1 ms at the 95th percentile, Broadcast 80.8 and 97.8 ms">
</picture>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/charts/budget-dark.svg">
  <img src="docs/readme/charts/budget-light.svg" alt="Engine work for one frame: 12.8 ms median and 20.3 ms at the 99th percentile in a two-hour run, 32.4 ms at the 99th percentile with three operators and a 4K video. One frame lasts 33.4 ms">
</picture>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/charts/cpu-dark.svg">
  <img src="docs/readme/charts/cpu-light.svg" alt="Engine CPU load before and after the recent changes: 121 to 36, 49 to 6 and 34.4 to 12.1 percent of one core">
</picture>
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/charts/size-dark.svg">
  <img src="docs/readme/charts/size-light.svg" alt="Size since version 0.4.21: installed 460 to 315 MB, installer 238 to 176 MB, engine memory 198 to 134 MB">
</picture>

The longest run on a Windows booth computer took eight hours, with OBS, vMix and four NDI receivers open. The engine drew 99.65 % of 1,729,343 frames on time. The longest wait at a receiver was 659 ms, once.

## Download

| System | What you get |
| --- | --- |
| Windows 10 or 11, x64 | [Installer](https://mypresenter.gkbj.org/download/) with updates that install only when you restart the app. The same program is on the [release page](https://github.com/blackshrub/myPresenter/releases/latest), with the King James and Chinese Union Bibles |
| macOS 13 or later | [One package](https://mypresenter.gkbj.org/download/) for Apple silicon and Intel |
| Browser | A second operator can work in Chrome or Edge, connected to the booth computer |
| myPlan | [Google Play](https://play.google.com/store/apps/details?id=org.gkbj.myplan), [App Store](https://apps.apple.com/app/id6847911756) or [the browser](https://plan.gkbj.org/) |
| myPresenter Remote | [Google Play](https://play.google.com/store/apps/details?id=org.gkbj.presenter.remote), [App Store](https://apps.apple.com/app/id6848158462), or the browser of any phone |

The Windows installer has no paid signing certificate yet, so Windows can show "Unknown publisher". There is no Linux package: the engine builds and runs on Linux, and we test it there, but it plays no sound on that system.

## What it does not do

- It does not stream or record. OBS or vMix does that, and myPresenter gives them a transparent picture over NDI.
- It has no CCLI report.
- Morph and 3D effects from PowerPoint are simplified.
- The myPlan that we run is for our own church, and signs people in with an Indonesian phone number. Its code is open, so another church can connect its own sign-in.
- The speaker's laptop was tested on simulated networks, and not yet on many real Wi-Fi networks.

## Compared with ProPresenter, EasyWorship, FreeShow and OpenLP

myPresenter is free with every feature, on as many computers as you need. Five years of ProPresenter cost $1,445 for each seat, and five years of EasyWorship start at $1,050.

| | myPresenter | FreeShow | OpenLP | ProPresenter | EasyWorship |
| --- | --- | --- | --- | --- | --- |
| Price | **Free, with every feature** | Free | Free | $289 a year for each seat | From $210 a year, by attendance |
| Remote for speakers | **Android, iPhone and browser. Each speaker holds their own slides, from any network** | A remote for the whole presentation and a simple slide controller, on the booth network | One remote for the whole service | One remote app for the whole presentation | One remote app for the whole service |
| Engine that draws the screens | **Our own, in Rust, on the graphics card** | Chromium, through Electron | Python with Qt | Not listed | Not listed |
| Moving backgrounds included | **262, drawn live, and all can be changed** | 23 effects and an editor | Not listed | 1,000 free media files | 52,100 backgrounds and media, in the Premium plan from $330 a year |
| Check of the whole rundown before the service | **Text, contrast, files, fonts and verses** | Not listed | Not listed | Not listed | Not listed |
| Planning from home | **myPlan, free on Android, iPhone and in a browser** | Through Planning Center or ChurchApps | Not listed | Through Planning Center or its Cloud | Planning, in beta |
| NDI output | Yes, with transparency | Yes, with transparency | No | Yes | Yes, with an alpha channel |
| Source code | Open, GPL-3.0 | Open, GPL-3.0 | Open, GPL-3.0 or later | Closed | Closed |
| Runs on | Windows, macOS | Windows, macOS, Linux | Windows, macOS, Linux, FreeBSD | Windows, macOS | Windows, macOS |
| SDI and MIDI | Both | Both | Not listed | Both | MIDI, and ATEM with key and fill |

Checked on 24 December 2026. "Not listed" means that we did not find it in the feature list of that app. [What we do better, with the sources](https://mypresenter.gkbj.org/compare/).

## Common questions

**Can I move from ProPresenter, EasyWorship, OpenLP or FreeShow?** Yes. The app imports the songs, presentations, looks and playlists of a ProPresenter 7 library, and adds single `.pro` and `.pro6` files. F1 to F6 still clear the screens. [What stays the same and what is different](https://mypresenter.gkbj.org/guide/from-propresenter/). It also imports the songs of the other three, and reads OpenSong, OpenLyrics and ChordPro. [How to bring your songs](https://mypresenter.gkbj.org/guide/import-songs-and-bibles/).

**Can we sing in Chinese, Spanish or another language?** Yes, in [37 languages](#songs-and-bibles-in-your-language), with a translation under each line. The Chinese Union Version is included in both scripts.

**Can speakers move the slides from their own phone?** Yes, with [myPresenter Remote](#mypresenter-remote-the-speaker-holds-the-slides), on Android, iPhone or in the browser. Each speaker moves only their own slides, on their turn.

**How do I put lyrics over the camera in OBS or vMix?** Add an NDI output with a transparent background in myPresenter, and add that NDI source in OBS or vMix. The app also sends the lyrics to a video switcher: on green or black over HDMI, or as key and fill over SDI. [The steps](https://mypresenter.gkbj.org/guide/lyrics-in-obs-and-vmix/).

**Does it need the internet during a service?** No. The engine, the songs, the Bibles and the backgrounds are on the booth computer.

**May another church use it and change it?** Yes. That is what the GPL-3.0 licence is for. [Tell us](https://github.com/blackshrub/myPresenter/issues/new/choose) what got in your way.

## Run it from source

With [Docker](https://docs.docker.com/get-docker/), on Linux, macOS or Windows:

```sh
git clone https://github.com/blackshrub/myPresenter.git
cd myPresenter
docker compose -f tools/demo/compose.yaml up --build
```

This builds the engine and the operator app, fills an empty library with a sample service and prints an address to open in your browser. It never opens your own myPresenter library.

To change the code, [CONTRIBUTING.md](CONTRIBUTING.md#set-up) has the setup for Windows, and for your own tools on Linux and macOS.

To control myPresenter from your own script, or to read what is on the screens, start with [the API example](docs/api.md).

## How it is built

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/readme/charts/architecture-dark.svg">
  <img src="docs/readme/charts/architecture-light.svg" alt="The operator app and the planners talk to the core over one protocol. The core keeps the library and the live state, and the renderer draws the three screens and sends them to displays, NDI and OMT">
</picture>

The engine runs in its own process. The operator window can close, or open again, while the screens go on.

| Folder | What is in it |
| --- | --- |
| [`core/`](core/) | The booth process in Rust: library, live state, imports, recovery and the API server |
| [`engine/`](engine/) | Data model, storage, spelling, lyric splitting and the choice of text animation |
| [`renderer/`](renderer/) | Drawing with wgpu: text, video, layers and NDI output |
| [`background/`](background/) | The moving backgrounds and the recipe format of the background maker |
| [`display/`](display/), [`audio/`](audio/) | Windows on the displays, and sound |
| [`api/`](api/) | The protocol between the core and every client, in Protobuf |
| [`ui/`](ui/) | The operator app in Flutter, for Windows, macOS and the browser |
| [`gateway/`](gateway/) | The Python service that connects phones, planners and speakers to a booth |
| [`apps/myplan/`](apps/myplan/), [`apps/remote/`](apps/remote/) | The planning app and the speaker's remote, in React Native and Expo |

[The philosophy](docs/philosophy.md) explains the ideas behind the operator screen.

## Contribute

You do not have to write code. A church technician who tells us where the app got in the way on a Sunday helps as much as a pull request.

- [Report a problem or suggest an idea](https://github.com/blackshrub/myPresenter/issues/new/choose)
- [Pick a first task](https://github.com/blackshrub/myPresenter/labels/good%20first%20issue)
- [Set up the project](CONTRIBUTING.md#set-up)

Report a security problem [in private](SECURITY.md).

## Licence

myPresenter is free software under the [GNU GPL, version 3 only](LICENSE), with [three added permissions](LICENSE-EXCEPTION.md) for the NDI library and the app stores. The names, logos, fonts, dictionaries and Bible texts have their own terms, listed in [NOTICE](NOTICE). The Companion module in [apps/companion](apps/companion) is under the MIT licence, which Bitfocus asks for.

NDI® is a registered trademark of Vizrt NDI AB.
