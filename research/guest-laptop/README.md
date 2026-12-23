# Guest laptop over WebRTC (prototype only)

This bench checks the path picked for a guest's laptop: Chrome on the laptop shares its screen,
and the booth receives the stream directly over the LAN, with no relay. It is not production code.

- `src/main.rs`: the receiver. It serves `sender.html`, answers the browser's SDP offer on
  `POST /whip` with str0m 0.26 (ICE-lite, one host candidate), and decodes every frame with FFmpeg
  (low delay, slice threads), like the booth would. From each frame it reads the time code that
  the sender drew and prints one JSON line per second, then a summary.
- `sender.html`: the sender. It draws a 1920x1080 test scene on a canvas: a moving gradient,
  squares, scrolling text, an optional noise patch, and a row of black and white cells that
  carries `Date.now()` and a frame counter. It can share the real screen instead (`src=screen`).
  Each second it posts Chrome's `outbound-rtp` stats to the receiver.
- `run.mjs`: starts the receiver and headless Chrome for five settings and writes
  `results/<name>.json`.

Latency here means the time from drawing a frame to the end of its decode at the receiver. It
leaves out the laptop's screen capture (about one frame) and the booth's GPU upload and display
(up to one output frame). Both ends must share one clock, so run the sender and the receiver on
the same machine, or measure across machines with a light marker as was done for the cameras.

## Run

```sh
cd research/guest-laptop
. /scratch/work/ffmpeg/env.sh   # FFMPEG_DIR, PKG_CONFIG_PATH
cargo build --release
LD_LIBRARY_PATH=$FFMPEG_DIR/lib BENCH_IP=<this machine's LAN address> BENCH_NAME=<name> node run.mjs 20
```

Sender options, as query parameters: `codec` (h264, vp8), `fps`, `kbps` (the encoder's maximum),
`scene` (slides, video), `hint` (motion, detail: Chrome's content hint), `src` (canvas, screen),
`start=0` (leave out the start bitrate hint in the answer).

## Results on the build server, 18 December 2026

Intel Xeon Gold 6138 VM (64 vCPU, no GPU), headless Chrome 158 with its software encoders, sender
and receiver on one machine through its LAN address, 20 seconds per setting.

| Setting | Shown fps | Latency median / p95 / max (ms) | Arrival to decoded (ms) | Decode median (ms) | Sender: fps, encode, Mbit/s | Picture |
| --- | --- | --- | --- | --- | --- | --- |
| H.264 60 fps, slides | 39.7 | 60 / 78 / 118 | 10.6 | 7.9 | 37.4, 23.9 ms, 9.9 | 1080p, then 720p (CPU) |
| H.264 60 fps, video | 43.4 | 32 / 44 / 63 | 8.9 | 6.1 | 41.1, 15.2 ms, 11.2 | mostly 720p |
| VP8 60 fps, slides | 46.5 | 46 / 61 / 167 | 10.7 | 8.6 | 44.3, 17.7 ms, 10.7 | 1080p |
| H.264 30 fps, slides, 8 Mbit/s | 30.1 | 62 / 84 / 123 | 12.8 | 10.2 | 28.6, 28.2 ms, 7.8 | 1080p |
| H.264 60 fps, no start bitrate hint | 51.1 | 32 / 66 / 95 | 6.0 | 3.8 | 49.1, 10.1 ms, 8.9 | mostly 360p |

What the numbers say:

1. The network and the receiver are fast. From the first packet of a frame to its decoded picture
   took 6 to 13 ms (median), and a 1080p frame decoded in 4 to 10 ms on the CPU. That is well
   inside one frame at 60 fps (16.7 ms).
2. The sender was the limit. This server has no video encoder, so Chrome encoded in software at
   10 to 28 ms a frame and dropped to 37 to 49 fps, and Chrome said so (`qualityLimitationReason`
   "cpu"). Laptops encode H.264 in hardware (Intel Quick Sync, Apple VideoToolbox, AMD and NVIDIA
   encoders), so a laptop must be measured before we claim 60 fps.
3. Without a start bitrate in the answer, Chrome starts low and shrinks the picture to 360p for
   most of the first 20 seconds. The booth's answer must carry a start bitrate.
4. Encode time drives the latency. Where Chrome encoded faster, the median fell to about 32 ms.

## In myPresenter, on the build server, 18 December 2026

The same path now runs in the core (`core/src/laptop.rs`), checked with
`core/examples/laptop_loopback.rs` and headless Chrome on this server, which has
no video encoder:

- H.264 at 60 fps asked: 35 to 51 fps decoded, limited by Chrome's software encoder
  (21 to 24 ms a frame). Latency median 44 to 83 ms. Every decoded picture filled
  1920x1080, also while Chrome sent 640x360 at the start.
- VP8 at 30 fps: 30 fps, latency median 56 to 60 ms.
- Opus: 48,000 samples a second reached the audio source, with no short reads.
- A still slide for 25 seconds kept the laptop connected. The first version
  counted only pictures and would have dropped a still slide after 10 seconds.
- The real page through a local gateway and a test booth: live with sound. A
  second laptop got `busy` while the first was sharing, and connected 4 seconds
  after the first stopped.

## Still to measure

- A real laptop (Windows and Mac) sending to the booth PC over the church LAN, at the frame rate
  of the booth's output setting, with a light marker from the laptop screen to the LED wall.
- Wi-Fi during a full service, and whether the guest Wi-Fi can reach the booth PC at all.
- Audio and lip sync, with Opus from the shared screen or tab.
