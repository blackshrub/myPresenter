<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/brand/final/lockup-horizontal-dark.svg">
    <img src="docs/brand/final/lockup-horizontal-light.svg" alt="myPresenter" height="56">
  </picture>
</p>

<p align="center"><strong>Free presentation software for church services, with an engine that draws every screen itself.</strong></p>

<p align="center">
  <a href="https://mypresenter.gkbj.org/en/download/">Download for Windows and Mac</a> ·
  <a href="docs/FEATURES.md">All features</a> ·
  <a href="docs/guide/en/00-how-it-works.md">Guide</a> ·
  <a href="#run-it-from-source">Run from source</a> ·
  <a href="CONTRIBUTING.md">Contribute</a>
</p>

<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="docs/readme/three-screens-en-still.webp">
  <img src="docs/readme/three-screens-en.webp" alt="One song on three screens: large lyrics over a moving background for the room, the current and next lines for the stage, and a lower third for the stream">
</picture>

One press of Space changes three screens, and each gets its own picture:

- **Audience**: large lyrics over a moving background.
- **Stage**: the current words, the next words, a clock and a message for the musicians.
- **Broadcast**: a transparent lower third that OBS or vMix puts over the camera.

myPresenter is made by GKBJ Taman Kencana, a church in Jakarta, for its own booth. It works in English and Indonesian.

## What it does

### Run the service from one screen

The red frame is on air and the green frame comes next. F1 clears everything, from any page of the app.

![The Live screen: a rundown on the left, the slides of a song in the middle, and the three outputs on the right](docs/readme/live.webp)

### Arrange each screen by itself

Edit the lyrics once. The room, the stage and the stream each keep their own layout, size and safe area.

![The layout editor with the Audience, Stage and Broadcast pictures of the same slide side by side](docs/readme/screens.webp)

### Backgrounds that the app draws

204 moving backgrounds come with the app and 122 of them follow the church year. Your graphics card draws them live, so there are no video loops to buy or download. Change the layers, colours and light, or make your own.

![The background library, sorted by the church year, with a preview behind the words of a song](docs/readme/backgrounds.webp)

### Paste lyrics, get slides

Paste the words of a song. The app finds the verses and the chorus, breaks the lines where they fit your real screens, and shows each slide before you save.

![A pasted song, split into sections and slides, with a preview](docs/readme/lyrics.webp)

### Find a verse while you are live

Press Ctrl+K, type `isaiah 60:1`, and add it to the service. The King James Version and the Chinese Union Version are included, and you can import others that you have the right to use.

![Search with a Bible reference and its verse](docs/readme/scripture.webp)

### Press F9 when something goes wrong

Choose what you see, such as a black screen or no sound. The app checks the outputs for the cause and offers the fix.

![The emergency page with six problems to choose from](docs/readme/emergency.webp)

### There is more

- A guest speaker shows a laptop on your screens from the browser, with a code and no cable.
- PowerPoint, PDF and Canva files become slides. ProPresenter 7 libraries can be imported.
- **myPlan** lets the person who plans the service build the rundown at home, on a phone or in a browser.
- After a crash the engine starts again and puts the last slide back.
- Before the service, the app draws every slide of the rundown and lists what is too small, hard to read or missing.

[See all 296 features](docs/FEATURES.md).

## Download

| System | What you get |
| --- | --- |
| Windows 10 or 11, x64 | [Installer](https://mypresenter.gkbj.org/en/download/) with updates that install only when you restart the app |
| macOS 13 or later | [One package](https://mypresenter.gkbj.org/en/download/) for Apple silicon and Intel |
| Browser | A second operator can work in Chrome or Edge, connected to the booth computer |

The Windows installer has no paid signing certificate yet, so Windows can show "Unknown publisher". There is no Linux package: the engine builds and runs on Linux, and we test it there, but it plays no sound on that system.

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

The longest run on a Windows booth computer took eight hours, with OBS, vMix and four NDI receivers open. The engine missed 6,037 of 1,729,343 frames (0.35 %), and a receiver once waited 659 ms for a new picture. We want that number lower.

## What it does not do

- It does not stream or record. OBS or vMix does that, and myPresenter gives them a transparent picture over NDI.
- It has no SDI output, MIDI, OSC, Stream Deck plugin or CCLI report.
- Morph and 3D effects from PowerPoint are simplified.
- The speaker's laptop was tested on simulated networks, and not yet on many real Wi-Fi networks.

If you need SDI, MIDI or a Linux booth today, look at [FreeShow](https://github.com/ChurchApps/FreeShow), which is free software too.

## Run it from source

Install the tools listed in [CONTRIBUTING.md](CONTRIBUTING.md#set-up), then:

```sh
git clone https://github.com/blackshrub/myPresenter.git
cd myPresenter
tools/demo/run
```

The script builds the engine and the operator app, fills an empty library with a sample service and prints an address to open in your browser. It never opens your own myPresenter library.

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

myPresenter is free software under the [GNU GPL, version 3 only](LICENSE), with [three added permissions](LICENSE-EXCEPTION.md) for the NDI library and the app stores. The names, logos, fonts, dictionaries and Bible texts have their own terms, listed in [NOTICE](NOTICE).

NDI® is a registered trademark of Vizrt NDI AB.
