# Keeping every frame when other programs load the PC, and staying light

In short: the frame thread's time went mostly to NDI's compression (about 5 ms per 1080p screen,
15 ms of the 33.4 ms budget for three), not to waiting for the GPU, and no GPU or queue priority
setting helped measurably. The core now hands frames to NDI without waiting for the compression,
does no GPU work for a screen that did not change (its last NDI frame is sent again about once a
second without being converted or read back again), sends opaque pictures on alpha screens without the
alpha plane, and writes a preview only when it changed.

Measured on the server with real NDI, with the core's own NDI thread sending the screens one
after another: a song over video went from 265 skipped frames in 150 s to none, at 110.9 % of a
core against 117.3 % before in the same run (106.8 % in an earlier, quieter run); a still slide
went from 100 % to 80 % of a core and from 9 % to under 1 % of the GPU, and to 19 % of a core
sent once a second, the default since 22 December 2026 ("Still screens once a second"). The PC
check of the final code (`efficiency.yml`, about 15 minutes) has not run: load testing on the
church PC is paused.

## The problem

The 4-hour soak on the church PC (run 48666274387, 2026-12-11, RTX 3080 Ti, driver 610.88,
Windows 11) skipped 97 frames, all after about 08:30 WIB, when another program (vMix or
ProPresenter playing video) started using the same GPU:

| | before 08:30 | after 08:30 |
|---|---|---|
| GPU memory used (whole GPU) | 4.7 GB | 6.0 GB (none of it ours) |
| GPU load | about 55 % | 60-75 % |
| Video decoder load | about 3 % | 20-25 % |
| Core work per frame, p99 | 15-22 ms | about 37 ms |
| Skipped frames | 0 | 97, slowest frame 309 ms |

The budget at 29.97 fps is 33.4 ms. "Work" is the frame thread's time per frame, and most of it
under contention is the wait for the GPU: `read_ndi_batch` submits the NDI conversion of the three
NDI screens and blocks until the GPU has finished everything queued so far, including the four
screen renders of that frame.

## How it was measured

Everything ran on the church PC with the core built
once and each option chosen at start by an environment variable, so every option ran the same
binary.

- Scene: the Nicene Creed ("Pengakuan Iman Nicea-Konstantinopel", 11 slides) with its looping
  H.264 background (Prismatic Gradients Shine, decoded on the GPU), advancing every 2 s, on the
  church's four screens: three NDI screens (Broadcast and Screen with alpha, BG Only) and the
  1024x768 stage screen offscreen. NDI names are "myPresenter <screen>", which vMix does not use.
  Sound went nowhere and the API listened on 127.0.0.1 only.
- Synthetic load in place of vMix, the same for every option:
  - FFmpeg 8.1 decoding church videos on the GPU (D3D11VA, real-time pace, looped): one 4K file
    and three HD Prismatic backgrounds for the heavy load, the 4K file and one HD file for the
    medium load;
  - `gpu_load` (renderer/src/bin/gpu_load.rs, DX12): twelve full-screen layers per frame into a
    4K target at 60 fps, calibrated at start so one frame costs 8 ms of GPU time alone (heavy)
    or 4 ms (medium).
- Each option ran for 3 minutes per round, two rounds, the order reversed in the second round,
  while the load kept running. `nvidia-smi` sampled GPU and decoder load every second.
- Measures, all from the core: skipped frames (frames the clock jumped over), start lateness
  (how late the frame thread woke), work per frame, the NDI readback (submit to data in hand),
  and "out after due": how long after its due time each NDI frame was handed to NDI. The last
  one is the output latency an option adds or removes.
- Windows settings were read, never changed.

## The options

1. **GPU priority class of the process.** `D3DKMTSetProcessSchedulingPriorityClass` (gdi32,
   in windows-sys under `Wdk_Graphics_Direct3D`) raises the priority Windows' GPU scheduler gives
   every GPU context of the process, Vulkan ones included. OBS Studio does this in its D3D11
   renderer (`libobs-d3d11/d3d11-subsystem.cpp`): HIGH when hardware-accelerated GPU scheduling
   (HAGS) is on, REALTIME when it is off, and it logs "failed (not admin?)" when Windows refuses.
   Microsoft's documentation names no privilege; the CPU equivalent needs
   SeIncreaseBasePriorityPrivilege for realtime only, so it was measured without admin rights at
   both levels. A report on NVIDIA's developer forum ("NVENC encoder hangs on Windows when using
   D3D11 in real-time mode") describes NVENC freezes and driver crashes with the realtime class,
   more often with HAGS on; vMix encodes with NVENC, so realtime carries that risk even when
   granted. Code: `core/src/gpu.rs`.
2. **Priority of our Vulkan queue.** `VK_KHR_global_priority` (core in Vulkan 1.4) asks for a
   HIGH or REALTIME queue when the device is created; a driver may refuse with
   `VK_ERROR_NOT_PERMITTED`. wgpu 30 has no setting for it, and our device is created by gpu-video
   (`request_device_with_video_support`), so it needs a patched gpu-video. The measurement used
   `tools/gpu-contention/gpu-video-priority.patch` on a copy of gpu-video 0.5.0. A DX12 queue with
   `D3D12_COMMAND_QUEUE_PRIORITY_HIGH` was not measured: the core runs on Vulkan because hardware
   H.264 decoding goes through gpu-video (Vulkan Video), and wgpu's DX12 backend has no priority
   setting either.
3. **Not blocking the frame thread on the GPU.** Two variants, both with two staging buffers per
   NDI screen:
   - one frame late: each frame sends the previous frame's NDI data, so the GPU has a whole frame
     more to finish. This is the ring an earlier session ruled out for its added latency; it was
     measured again here because the question now is what that latency buys;
   - until the deadline ("adaptive"): the frame thread waits for this frame's readback only until
     4 ms before the next frame is due. In time, the frame goes out as today; late, it goes out at
     the start of the next frame, after the GPU finishes it, instead of making the clock skip.
4. **Less GPU work when nothing changed.** Not built. With a moving background (the measured
   scene, and the scenes with looping backgrounds in the soak) every NDI screen changes every
   frame, so skipping unchanged screens saves nothing there. It would help still slides only.
5. **Windows settings.** Read, never changed: see the next section.
6. **Software video decoding (diagnosis, not a fix).** gpu-video makes our render queue wait for
   each decoded frame's semaphore: every decoded frame adds a wait to the next submit on our queue
   (`WgpuQueueWaitSemaphore::add_wait`, stage ALL_COMMANDS), including frames decoded ahead that
   are not drawn yet. When another program keeps the GPU's video decoder busy, our renders could
   wait for it. `MYPRESENTER_NO_HW_VIDEO=1` decodes on the CPU instead and shows how much of the
   problem comes from that coupling.
7. **NDI compression off the frame thread.** Added after run 1 showed where the frame's time
   goes. First with `NDIlib_send_send_video_async_v2`, which returns once NDI has the frame and
   compresses it on NDI's own threads; measured with real NDI, three screens sent that way cost a
   third more CPU than sent one after another. So the core now has one NDI thread of its own
   (`core/src/ndi_out.rs`) that sends every screen and its sound with the synchronous call, one
   after another, while the frame thread only hands the frames over.

## The PC as measured

Read by the workflow on 2026-12-11, never changed:

- Hardware-accelerated GPU scheduling: `HwSchMode` is not set, so Windows' default applies.
- Game Mode: not set (default). Per-app GPU preference: vMix64.exe is set to high performance.
- RTX 3080 Ti, driver 610.88. With only ProPresenter running (seven processes, vMix closed), the
  GPU was 57 % busy and the video decoder 12 %.
- The runner account is the operator's ("GKBJ Taman Kencana") and runs elevated; it holds
  SeIncreaseBasePriorityPrivilege, disabled. Every priority request below was granted, but as
  administrator. The app started from the desktop runs without elevation (see "What was not
  verified").

## Run 1: GPU load only, no previews (run 48704459074)

Old frame loop (NDI sent synchronously), heavy load of 4 decodes plus 7.5 ms of GPU work per 60 fps
frame. Each row is two 3-minute runs; skipped frames are summed, times in ms are means of the two
runs except the max columns.

| option | skipped | work p50 | work p99 | work max | out p50 | out p99 | out max |
|---|---|---|---|---|---|---|---|
| no load, base | 0 | 24.6 | 31.9 | 37.3 | 7.3 | 10.3 | 17.1 |
| base | 2 | 25.2 | 33.7 | 61.8 | 7.8 | 13.2 | 43.8 |
| D3DKMT high | 1 | 26.2 | 37.9 | 66.5 | 8.7 | 17.8 | 42.8 |
| D3DKMT realtime | 2 | 24.4 | 35.5 | 69.6 | 6.6 | 12.0 | 45.3 |
| Vulkan queue high | 3 | 25.1 | 38.4 | 80.1 | 6.8 | 14.6 | 48.2 |
| Vulkan queue realtime | 3 | 24.7 | 36.1 | 73.0 | 6.6 | 13.2 | 47.7 |
| one frame late | 0 | 22.7 | 33.0 | 62.3 | 38.1 | 42.1 | 67.1 |
| D3DKMT high + one frame late | 2 | 22.9 | 33.2 | 72.4 | 38.2 | 42.7 | 60.9 |
| software decode | 1 | 24.1 | 33.3 | 70.4 | 7.3 | 11.3 | 43.6 |

What it showed:

- Under this load no priority setting did better than base. The skips (0 to 3 in 6 minutes) and
  the p99 differences are within what two runs of the same option differ by.
- Software decoding changed nothing, so the decoder wait gpu-video puts on our queue was not what
  cost time here.
- The frame's time is not mostly the GPU. Even with no load, work was 24.6 ms median and 31.9 ms
  p99, while the NDI frames were in hand 7.3 ms after their due time (readback p99 9.3 ms). The
  remaining 17 ms per frame is `NDIlib_send_send_video_v2`, which compresses each of the three
  NDI screens on the frame thread (render-check's ndi_check: 2.99 ms per 1080p RGBA frame on
  this PC, and these are full-motion frames). With a moving background the core already ran at
  p99 31.9 ms against a 33.4 ms budget before any other program touched the GPU. Anything that
  slows the GPU or the CPU a little then costs frames. That led to option 7 below.

## Run 2: the same, with the operator app's previews (run 48706702779)

Rebased on the preview channel; the core made the previews the app asks for during a service
(`--ui-previews`: program 640x360 at 30 fps, its Next and the stage at 480x270 at 15 fps). The
heavy load calibrated to 9.9 ms of GPU work per 60 fps frame this time.

| option | skipped | work p50 | work p99 | work max | out p50 | out p99 | out max |
|---|---|---|---|---|---|---|---|
| no load, base | 0 | 26.0 | 41.3 | 52.3 | 7.5 | 19.0 | 31.2 |
| base | 1 | 26.6 | 36.6 | 79.8 | 8.9 | 16.4 | 33.7 |
| D3DKMT high | 5 | 27.3 | 41.3 | 78.5 | 8.7 | 21.6 | 47.1 |
| D3DKMT realtime | 0 | 26.5 | 44.4 | 58.6 | 7.2 | 22.5 | 36.9 |
| Vulkan queue high | 1 | 25.7 | 40.1 | 84.7 | 7.3 | 17.1 | 40.7 |
| Vulkan queue realtime | 0 | 24.8 | 33.9 | 44.1 | 6.9 | 11.8 | 23.6 |
| one frame late | 0 | 23.4 | 34.5 | 54.7 | 37.2 | 44.6 | 64.7 |
| until the deadline | 11 | 27.7 | 41.9 | 134.0 | 9.5 | 27.2 | 145.1 |
| D3DKMT high + until the deadline | 6 | 26.9 | 40.7 | 71.0 | 9.4 | 29.4 | 76.5 |
| software decode | 6 | 25.5 | 35.0 | 72.4 | 8.9 | 16.1 | 41.5 |

- With the previews, the core alone ran at work p99 41.3 ms with no load at all, over the budget,
  at 82 % of one core. It did not skip only because a skip needs the loop to fall a whole frame
  behind.
- Again no priority setting stood out: the realtime rows look better here and worse in run 1, the
  high rows worse in both. Waiting "until the deadline" made things worse: the wait spends the
  slack the frame loop uses to catch up, and one stall then costs several frames.
- One frame late kept every frame in both runs, for 28 to 30 ms more latency into vMix on every
  frame.

## Run 3: GPU and CPU load (run 48723507764, stopped by the runner)

The heavy load gained two software decodes of the 4K file, the CPU side of a mixer playing media.
The runner went offline after the medium phase, so only base was measured; the async send was
measured by ndi_check and the soak instead.

| phase | skipped | work p50 | work p99 | NDI send p99 | out p50 | out p99 | core CPU | PC load |
|---|---|---|---|---|---|---|---|---|
| no load | 0 | 28.2 | 43.6 | 31.4 | 9.3 | 28.3 | 83.9 % | GPU 54 %, CPU 28 % |
| medium (2 hardware + 1 software decode, 4.9 ms GPU) | 0 | 25.4 | 34.6 | 22.8 | 9.1 | 16.0 | 72.0 % | GPU 58 %, CPU 31 % |

"NDI send" is the frame thread's time handing the three frames to NDI with the synchronous call:
up to 31 ms of the 33.4 ms budget on its own.

## NDI on the PC (ndi_check, run 48723507764)

ndi_check renders on the PC's GPU and receives its own NDI output on the same PC.

| measurement | result |
|---|---|
| 1080p UYVA frame, synchronous send (calling thread, back to back) | 5.19 ms |
| the same, asynchronous send, back to back | 5.05 ms (each call waits for the frame before) |
| the same, asynchronous send paced at 29.97 fps, as the core sends | 0.077 ms, max 4.4 ms |
| asynchronous against synchronous, picture at the receiver | mean difference 0.000 |
| opaque 1080p picture as UYVA | 5.01 ms |
| the same picture as UYVY | 3.41 ms |
| UYVA and UYVY of one picture alternating every 15 frames, 4 s | 122 frames, largest gap 49 ms, no change in the picture, no black frame |
| a still picture every frame, then once a second | 59 frames in 2 s (gaps up to 49 ms, timecode steps 33.4 ms); then 5 frames in 5 s (gaps 1010 ms, timecode steps 1001 ms) |

- The compression NDI does inside the send is the cost: about 5 ms per 1080p screen. With three
  NDI screens that was 15 ms of the frame thread's 33.4 ms, before any GPU work.
- Sent asynchronously, the frame thread hands a frame over in under 0.1 ms; NDI compresses on its
  own threads while the next frame renders. The CPU work is the same; it just leaves the frame
  thread.
- The alpha plane costs 1.6 ms of compression per frame per screen (5.01 against 3.41 ms), and a
  third of the raw data (3 against 2 bytes per pixel). NDI's standard SDK reports no byte counts and
  a receiver on the same PC does not use the network card, so the bandwidth was not measured.
- NDI's documentation for the sender says "all formats can be changed frame-to-frame", and a
  receiver that connects gets the last frame sent. ndi_check's receiver took the switch between
  UYVA and UYVY with no gap, no flash and no black frame; it asks NDI for RGBX/RGBA and got the same
  pixels either way.
- A receiver takes a still picture sent once a second as it is: frames arrive a second apart with
  timecodes a second apart. NDI's documentation says nothing on variable frame rates. On the vMix
  forum a user quotes vMix support: "dropped frames is normal for NDI Scan Converter as they don't
  send new frames when nothing changes on screen" (thread "NDI Screen capture stuttering and Low
  FPS"). So vMix shows such a source and counts the gaps as dropped frames.

## Memory

What holds memory, from the code and from the server (Tesla T4, Linux), where it could be measured
without the PC:

- The ten Bibles: the core's resident memory was 522 MB with them and 469 MB without (the same
  still song, 10 s), so about 53 MB for 37 MB of JSON. Loading only the Bibles in use would save
  most of that; not changed here.
- Pictures: decoded on worker threads, uploaded, and the decoded copy dropped right after the
  upload (`core/src/slides.rs`, `Media::poll`). No CPU copy stays behind.
- Pictures on the GPU: at most 768 MB by size (`MAX_IMAGE_BYTES`), each scaled to at most
  2048x1152 (9.4 MB), so about 80 pictures: a whole sermon deck and the announcements. Preload is
  one slide ahead (the next slide of the playlist), which keeps every forward step instant. A
  smaller budget would cost a decode of 20-80 ms (held on the previous slide meanwhile) when the
  operator jumps back past it, so it trades VRAM for CPU and for instant back jumps. Kept as is.
- Rendered slide layers: up to 48 at output size (`LAYER_CACHE`), about 8.3 MB each at 1080p,
  so up to 400 MB of VRAM. A service needs the
  current, previous and next layer per screen; going back further costs a re-render of about
  1.5 ms per layer. A cache of 16 would save up to about 270 MB of VRAM at that price. Not changed
  without a measurement on the PC.
- Videos: background videos decoded in software keep up to 8 frames in their queue and FFmpeg's
  own frame threads (one per CPU thread, 20 on the PC), each with its own frames; hardware-decoded
  ones keep their frames on the GPU.
- The soak's 1.3 GB at 1,800 s, back to about 300 MB by 3,000 s: in the soak's order the first
  video in that window is `Cathedral_02_4K.mp4` (presentation 146, "Matius 19_8-9 (TJB)", about
  1,520 s in), and the first videos loaded then (the report counted 2). A 4K file on the software
  path, with frame threads for 20 CPU threads, would hold memory of that size until the video is
  unloaded; the efficiency run that measures that file on both paths was cancelled with the pause,
  so this is not confirmed. If it is the cause, capping FFmpeg's threads for software decoding
  (they are `0`, one per CPU thread, in `renderer/src/video.rs`) is the fix to measure.

## The operator app, from its code

- The title bar clock rebuilds once a second, a timer reads Windows' animation setting every 5 s,
  and a 50 ms timer runs only while a request waits for an answer. All small.
- Telemetry arrives 30 times a second; the app updates its state only when a value changed.
- Previews: the Windows runner marks a preview texture as new whenever its sequence number
  changes, and the core wrote every preview at its full rate (program 30 fps, Next and stage
  15 fps) whether the picture changed or not, so on a still slide the app copied and drew about
  60 preview frames a second. The core now writes a preview when its screen was drawn (or its
  Next changed), and an unchanged one twice a second. Twice a second keeps the app's integration
  test working: it waits up to 3 s for two new frames (`fresh()` in
  `ui/test/integration/core_test.dart`).
- The app itself could not be measured on the server: its Linux build needs clang, ninja and the
  GTK development packages, which the server does not have, and installing system packages there
  was not part of this task. The efficiency workflow kept on the experiment branch (commit
  6f540c2) measures it on the PC when nobody uses the PC.

## What was chosen

1. **NDI on a thread of ours** (`core/src/ndi_out.rs`). It removes the largest single cost from
   the frame: about 5 ms per NDI screen, 15 ms for three, measured at up to 31 ms (p99) with the
   previews on. The frame thread hands each screen's converted frame (shared, not copied) and
   sound block to the sender thread. The sender calls the synchronous NDI API for one screen
   at a time. The earlier asynchronous implementation compressed all screens at once and cost
   a third more CPU time. During a short burst, the sender can keep the previous frame until
   its next deadline if the format and timecodes match. Older frames expire. Each screen
   reports replacements and expirations in `OutputState.dropped`.

   At 48 kHz, the audio queue holds at most 24,000 samples per channel. During a longer stall
   the sender discards the oldest samples, preserves stereo alignment and adjusts the timecode.
   The core reports the skipped interval. Readiness shows the recent audio gap for 60 seconds
   on outputs with receivers. The thread updates tally and receiver counts twice a second.
2. **No work for a screen that did not change.** A screen whose slide layers, background, props
   and transition are the same as last frame, with no video, no generated background and no live
   picture of another screen, is not drawn, converted, read back or presented again. Its last NDI
   frame goes out again about once a second, from the buffer already converted: no GPU work, no
   copy, and NDI's compression (about 5 ms of CPU per 1080p screen and frame; the standard SDK has
   no way to send a frame it already compressed) once instead of 30 or 60 times. See "Still
   screens once a second" for what OBS needs and when a screen keeps the full rate.
3. **UYVY for an opaque picture on an alpha screen.** The conversion flags any pixel below full
   alpha; an all-opaque frame goes out without the alpha plane: 1.6 ms less compression per frame
   and a third less raw data. The receiver got every frame across the switches between UYVA and
   UYVY, with the same picture and no black frame, and
   NDI documents that formats may change on any frame, so it is on by default
   (`Renderer::ndi_opaque_uyvy`).

4. **Previews only when they change**, see "The operator app" above.

Kept for checks, off by default: `MYPRESENTER_EVERY_FRAME=1` brings back the old behaviour (every
screen drawn, read back and compressed on the frame thread every frame, alpha screens always UYVA,
every preview at its full rate) for an A/B in one build, and `MYPRESENTER_GPU_PRIORITY=high` (or
`realtime`) sets the process's GPU priority class, the best of the priority options measured but
without a measurable gain.

Not chosen as default: GPU priority for the process or the queue (no measurable effect, and the realtime
class has a reported NVENC hang on NVIDIA that would put vMix at risk), reading NDI back a frame
late (28-30 ms more latency into vMix on every frame), waiting only until the next deadline
(worse), and doing less GPU work by other means (nothing left to skip on a moving background).

## Still screens once a second

The default since 22 December 2026 (owner). A screen that does not change sends the changed frame,
the same frame once more on the next tick, then one a second. A changed picture always goes out at
once. Settings files from before hold `still_once_a_second: false`, which nobody chose; the core no
longer reads that key, so installed computers get the new default too.

**OBS needs the repeats stamped far away.** With DistroAV's latency on Normal or Low, OBS plays a
source by its timecodes, on a clock that stands still while no frame waits. With true timecodes the
next slide came about 1.0 s late, and with changes less than a second apart often not at all. OBS
shows a frame at once when its timecode is over 2 s from the last one, so the repeats are stamped
10 and 20 s ahead in turn (`Cadence` in core/src/ndi_out.rs). This needs DistroAV's Source Timing,
its default, which system health checks. On Network timing OBS uses NDI's own timestamps, and the
slides came 1,022 ms late (every frame: 147 ms).

**A screen that carries sound keeps every frame.** OBS places a source's sound by its video's
timecodes. With still frames held back, 36 s of tone lost 280 to 900 ms and, with the stamped
repeats, broke 29 to 43 times; with every frame sent it did not break. So with NDI sound on
(Settings, off by default) nothing is saved on those screens.

Measured on the server, 22 December 2026: OBS 33.0.3 with DistroAV 6.2.2 in a container without a
network, software rendering, 60 fps, 23 to 29 changes per way of sending and run.

| from the sent change to OBS's program, median (longest) | every frame | held, true timecodes | held, stamped |
|---|---|---|---|
| Normal, cut | 272 (318), 125 (168) and 94 (165) ms | 1,013 to 1,066 ms, 12 of 27 never shown | 35 (48), 30 (61) and 63 (118) ms |
| Normal, 0.2 s fade | 218 (300) and 66 (118) ms | 1,031 and 1,033 ms, 11 of 23 never shown | 50 (152) and 74 (198) ms |
| Low, cut | 150 (182) ms | 1,025 ms, 12 of 27 never shown | 40 (68) ms |
| Lowest, cut | 38 (51) ms | 32 (93) ms | 31 (63) ms |

The fades showed the same number of steps either way (10.3 and 10.0 of 12; 9.1 and 8.9).

The core's own cost, one build, two 1080p60 NDI screens with a receiver each, a slide every 3 s
with its fade, 10 s per run, percent of one core:

| | every frame | once a second |
|---|---|---|
| still song | 121 % (NDI's threads 105 %) | 36 % (16 %) |
| song over video, on one of the two screens | 138 % (94 %) | 97 % (56 %) |
| each receiver of a still screen | 52 % | 8 % |

The real core into OBS on Normal, a slide every 3 s, 33 s per run: OBS showed the change 210 ms
(longest 334) after the core sent it with the core of 21 December, which sent every frame, and 67
(105) and 46 (59) ms with this one; with NDI sound on, so every frame again, 37 (138) ms. These are
4 to 9 changes per run. Runs in which OBS did not find the source are left out: cores running at
the same time disturb each other's discovery on this server, the old one too. vMix was not run.

## Remaining risk

- The readback wait stays on the frame thread: with a moving background a GPU stall longer than
  the remaining slack still costs frames. With NDI compression gone from the frame, that slack is
  about 15 ms larger.
- NDI compresses on the NDI thread, one screen after another. If the CPU is so busy that it
  cannot send three screens within a frame, frames are dropped there (the newest wins) instead of
  the frame thread falling behind; `OutputState.dropped` and the core's report count them, so a
  soak shows it. Each output can queue up to half a second of sound. A
  longer stall discards the oldest queued audio blocks and logs that loss.
- vMix may count the gaps of a still screen as dropped frames in its input statistics, as it does
  for NDI Screen Capture. It was not run with them. `"ndi": { "still_every_frame": true }` in
  settings.json brings the full rate back on that computer.
- OBS on the streaming computer and vMix were not tested with the UYVA/UYVY switch; NDI's receiver
  on the PC was.

## What was not verified

- The real event: the synthetic load stands in for vMix or ProPresenter playing video; it never
  produced the soak's p99 of 37 ms with the old code, so the options were compared under a milder
  load than the one that cost 97 frames.
- Priority without administrator rights: the runner is elevated, so every priority request was
  granted. The app started from the desktop is not.
- Bandwidth with and without the alpha plane: the standard SDK reports no byte counts, and a
  receiver on the same PC does not use the network card.
- vMix and OBS themselves: no test drives them.
- The final code on the PC: the NDI thread, still screens, UYVY for opaque pictures and the
  preview change were measured on the server only (the async send that came before was checked on
  the PC by ndi_check). `efficiency.yml` checks them on the PC in about 15 minutes when the lead
  allows it.
- The app's integration test with previews written twice a second when nothing changes: it
  needs the PC (ui-build) and was not run.
- The soak's 1.3 GB at 1,800 s: see "Memory"; the probe that would show it did not run.

## On the server: before and after, same build

The owner paused load testing on the church PC, so the final code was measured on the server's
Tesla T4 (Linux) without a synthetic load: one build, before (`MYPRESENTER_EVERY_FRAME=1`) and
after, 75 s each, two rounds in alternating order, the app's previews on, a slide change every 8 s.
The church's video files are not on the server, so the Prismatic backgrounds were replaced by a
1080p H.264 test video (decoded on the GPU). The server has no NDI runtime: the NDI conversion and
readback run, NDI's compression does not, so these numbers leave out the largest cost the PC has
(about 5 ms of compression per screen per frame, measured above).

| scene | | core CPU (one core) | RSS MB | GPU (SM) | GPU memory MB | skipped | lateness p99 | work p50 / p99 | NDI out p50 | screens drawn |
|---|---|---|---|---|---|---|---|---|---|---|
| still song | before | 34.4 % | 559 | 11.9 % | 459 | 3 | 0.68 | 12.9 / 23.9 | 12.8 | every frame |
| still song | after | 12.1 % | 484 | 0.3 % | 459 | 1 | 0.57 | 1.7 / 15.8 | 1.7 | 4.4 % of frames |
| song over video | before | 41.0 % | 535 | 13.1 % | 577 | 4 | 1.06 | 14.6 / 23.8 | 14.6 | every frame |
| song over video | after | 35.7 % | 511 | 8.7 % | 577 | 0 | 0.54 | 11.4 / 19.5 | 11.4 | keyed lyrics 4.4 %, others every frame |
| sermon (full picture over video) | before | 41.9 % | 519 | 12.2 % | 577 | 1 | 0.54 | 15.0 / 23.6 | 15.0 | every frame |
| sermon (full picture over video) | after | 39.0 % | 515 | 12.9 % | 577 | 0 | 0.33 | 13.9 / 21.5 | 13.9 | every frame |

These runs sent still screens once a second, the default then. Without an NDI runtime a send does
nothing on the server, so the numbers hold for the steady sending of 0.4.22 and before too. Skipped frames are summed
over both rounds; the other columns are their means (times in ms). One
"before" run of the still song had 628 MB resident, the other 491 MB. Preview frames handed to the
app on the still song: 59.9 a second before, 7.0 after (30 s each).

- A still slide now costs about a third of the CPU and almost no GPU; the frame work drops from
  13 to under 2 ms and NDI frames leave 11 ms sooner.
- With a video background, the screen that keys the lyrics over transparency (Broadcast here) is
  drawn only when the slide changes; the screens with the video still change every frame.
- When everything moves (the sermon look over a video) the work is the same, as expected. The
  UYVY saving is NDI compression and does not show on a server without NDI.
- Two of the twelve runs crashed on exit, after their reports, one before and one after: a
  video-decode thread inside NVIDIA's driver library (`libnvidia-eglcore`) while the process shut
  down. The server's kernel log shows the same crash in gpu-video's submit thread from earlier
  sessions, so it is an existing teardown race of the hardware video path on Linux; the PC's runs
  exited cleanly.

## On the server with real NDI (isolated network namespace)

The owner approved the NDI SDK 6.4.0 for Linux on the server, in `/scratch/work/ndi-sdk` only
(official download over https, 67,470,104 bytes, MD5 equal to the server's ETag, SHA-256
`1b066cca...eace6`; the archive was unpacked without running the installer). NDI's config cannot
make a sender listen on loopback only: with `adapters.allowed: ["127.0.0.1"]` a sender still
listened on 0.0.0.0:5960 and 0.0.0.0:5961. So every NDI process of the measurement (ndi_check, the
core and the receiver) ran inside one network namespace of its own (`unshare -n`) with only
loopback up: `ip -o addr` inside showed only 127.0.0.1 and ::1, `ss -ltnup` inside showed the two
listeners, and on the host nothing listened on 5950-5999 before, during (checked every 3 s) or
after the runs. mDNS has no multicast in such a namespace, so the receivers found sources by asking
127.0.0.1 directly (NDI's `networks.ips`). Nothing stayed running.

NDI's cost per 1080p frame (ndi_check, two runs):

| measurement | result |
|---|---|
| opaque picture, UYVA | 4.96 / 6.04 ms on the calling thread, 6.72 / 7.92 ms of CPU |
| the same picture, UYVY | 3.30 / 4.01 ms, 4.60 / 5.21 ms of CPU: a third less |
| one screen at 29.97 fps, synchronous | the calling thread waits 10.2 / 9.4 ms; 13.8 / 12.9 ms of CPU per frame |
| one screen at 29.97 fps, asynchronous | the calling thread waits 0.19 / 0.18 ms; 13.3 / 13.4 ms of CPU per frame |
| three screens at 29.97 fps, one after another (synchronous) | 28.9 ms of CPU per frame of three |
| three screens at 29.97 fps, asynchronous | 38.3 ms of CPU per frame of three: 32 % more |

The core with its three NDI screens and the app's previews, 75 s per run, two rounds, means
(before: `MYPRESENTER_EVERY_FRAME=1`; "default" in these tables is the default of that day, every
frame; once a second: `ndi.still_once_a_second`, the setting's name until 0.4.22):

| scene | mode | core CPU (one core) | GPU (SM) | skipped | frame work p50 / p99 | NDI send p99 |
|---|---|---|---|---|---|---|
| still song | before | 86.6 % | 11.8 % | 2 | 24.5 / 37.3 | 22.5 |
| still song | steady (default) | 100.7 % | 0.5 % | 1 | 1.6 / 14.4 | 0.6 |
| still song | once a second | 17.6 % | 0.5 % | 7 | 1.4 / 15.8 | 0.6 |
| song over video | before | 106.8 % | 10.8 % | 91 | 30.6 / 46.9 | 30.1 |
| song over video | steady (default) | 131.8 % | 9.8 % | 0 | 11.2 / 22.3 | 2.8 |
| song over video | once a second | 101.2 % | 8.3 % | 0 | 11.2 / 20.4 | 0.7 |

What a receiver gets (ndi_check `--watch` on the core's "myPresenter Screen", still song):

- steady: 450 frames in 14.9 s (30.07 fps), largest gap 63 ms, every timecode step 33.4 ms;
- once a second: 17 frames in 15.2 s (1.05 fps), largest gap 1,013 ms, every timecode step
  1,001 ms;
- ndi_check's own still picture: 60 frames in 2 s every frame, then 5 frames in 5 s;
- UYVA and UYVY of one picture alternating every 15 frames: 121 frames in 4 s, 8 format
  changes seen, no change in the picture and no black frame.

What it meant: with a video background the old synchronous sends cost the frame up to 30 ms and
it skipped 91 frames in 150 s; NDI's asynchronous send removed every skip but cost 14 to 25 points
of a core more, because NDI then compressed the three screens at once (38.3 against 28.9 ms of
CPU per frame of three). Still screens no longer cost GPU work (11.8 % to 0.5 %); in the steady
default they still cost NDI's compression every frame, and once a second removes it.

### The NDI thread of ours (run 4)

So the core got one NDI thread of its own (`core/src/ndi_out.rs`): the frame thread hands each
screen's frame and sound over and never waits, and the thread sends them with the synchronous
call, one screen after another. Same namespace, same scenes, two rounds of 75 s (before now means
the frame thread waiting for the NDI thread's sends, which is what it used to do itself):

| scene | mode | core CPU (one core) | GPU (SM) | skipped | frame work p50 / p99 | lateness p99 |
|---|---|---|---|---|---|---|
| still song | before | 100.0 % | 9.3 % | 8 | 28.9 / 41.8 | 17.6 |
| still song | steady (default) | 80.0 % | 0.8 % | 0 | 2.0 / 14.8 | 1.2 |
| still song | once a second | 19.4 % | 0.4 % | 2 | 2.0 / 15.8 | 0.6 |
| song over video | before | 117.3 % | 10.9 % | 265 | 34.2 / 51.9 | 32.7 |
| song over video | steady (default) | 110.9 % | 7.8 % | 0 | 11.8 / 19.9 | 0.2 |
| song over video | once a second | 94.4 % | 7.5 % | 0 | 11.9 / 21.0 | 0.8 |

ndi_check in the same run: three screens one after another take 17.6 ms per frame (max 31 ms)
and 26.0 ms of CPU; one screen 9.0 ms and 11.9 ms of CPU. The NDI thread replaced no frame in any
run (`OutputState.dropped` stayed 0). A receiver on the core's "myPresenter Screen" got 451 frames
in 15.0 s (30.01 fps, largest gap 51 ms, every timecode step 33.4 ms) in the steady default, and
17 frames in 15.6 s (1.02 fps, timecode steps 1,001 ms) once a second.

- Over video the NDI thread keeps every frame at 110.9 % of a core: 6 points less than the old
  path in the same run (117.3 %, 265 skipped) and 21 less than NDI's asynchronous send (131.8 %).
  Against run 1's old path (106.8 %, measured earlier on a quieter server; this run's old path
  skipped three times as often) it is 4 points more.
- A still song costs 80 % of a core in the steady default (100 % before in this run, 86.6 % in run
  1) and 19 % once a second.
- The frame thread's send time is under 0.2 ms (p99) in every mode but the old one.

## Load processes and the runner

The contention workflow started its load (gpu_load, FFmpeg decoders looping their files,
nvidia-smi sampling every second, a PowerShell job sampling the CPU) as separate processes and
stopped them in a `finally` block. When the runner went offline at 13:00 WIB during run 3's
medium phase, that block could not run, and the processes had no end of their own: gpu_load was
started for 10 hours and the decoders loop for ever. They may still run on the PC until stopped
by command line (gpu_load.exe; ffmpeg.exe with `-stream_loop -1`; nvidia-smi.exe with `-lms`).
Nothing in the workflows stops processes by name or touches the runner, and the load did not reset
the driver (each draw takes under 1 ms; the CPU stayed near 31 %), so they do not explain the
runner going offline.

Both workflows now give every process they start an end of their own (`-t` for FFmpeg,
`--seconds` for gpu_load, a counted loop for the CPU sampler) and stop what they started, by
process id and name, in a last step that runs even after a cancel. Neither starts on a push any
more: load testing on the PC is paused and runs only when the lead says so.

## Checking on the PC later

The run takes about 15 minutes with an incremental build: ndi_check,
ProPresenter as it runs (30 s, read only), and the core before (`MYPRESENTER_EVERY_FRAME=1`) and
after the changes on a still song and a song over a video background, and on the still song also
with `ndi.still_every_frame` on, 2 minutes each, with the app's previews, no synthetic load and
no window. Not run yet.
