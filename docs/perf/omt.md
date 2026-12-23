# Open Media Transport (OMT) against NDI for the three outputs

In short: no, not under the owner's rule. OMT does what the paid NDI Advanced SDK would do for a
still slide, for free and through its public API: a frame compressed once with libvmx and sent
again every frame cost 2.6-2.8 ms of CPU per frame of three 1080p screens, against 27.6-30.4 ms
with the standard NDI SDK we use now (8 % of a core against 83-91 %). It does not match Advanced on
video. OMT has no GPU encoding, and its codec (VMX) costs more CPU per frame than NDI's SpeedHQ:
three moving screens cost 34.3-49.1 ms of CPU per frame, however VMX was called, against
24.6-25.8 ms with NDI. Over a video background, where two of the church's three screens move, OMT
comes out at 24-34 ms per frame against 26-27 ms for standard NDI, so at best equal, and Advanced
would also move the opaque moving screen to NVENC. Picture quality and alpha matched NDI's at 3-4 %
more bandwidth; tally works; the receiver count and the OBS side are weaker.

Everything was measured on the server (Xeon Gold 6138, Tesla T4, Linux), inside network
namespaces with only loopback. Nothing ran on the church PC.

## The question

myPresenter sends three 1080p screens over NDI: to vMix 30.0.0.42 on the same PC (the LED wall,
lyrics keyed with alpha) and to OBS 33.0.3 on the streaming PC (lower-third lyrics with alpha).
With the standard SDK every screen is compressed again every frame, still or not
(docs/perf/gpu-contention.md: 80 % of a core on a still song, 111 % over video). The Advanced SDK
would add (a) sending frames we compressed ourselves, so a still slide is compressed once, and (b)
GPU encoding (NVENC, NDI|HX). The owner's rule: adopt OMT only if it matches or beats what Advanced
would give; equal to standard NDI means no.

## What OMT is

| part | what it is | licence | Windows | Linux |
|---|---|---|---|---|
| libomtnet | the protocol, sender, receiver and discovery, .NET Standard 2.0 | MIT | yes | yes |
| libomt | C API over libomtnet, built with .NET NativeAOT into one native library | MIT | prebuilt (x64, ARM64) | from source |
| libvmx | the VMX codec, C++ with SSE4.2 and AVX2 | MIT | prebuilt (built with the Intel compiler) | from source (clang) |
| omtplugin | OBS source and output | MIT | prebuilt | from source |

Prebuilt binaries are in libomtnet's releases (v1.0.0.19, 2026-08-24, Windows and macOS). For
the measurements, libvmx (31724bb) was built here with clang 22 from the Zig 0.17.1 toolchain and
the official Linux flags, and libomt (bb4b67b, on libomtnet 27aa7ee) with the .NET 8.0.428 SDK
(NativeAOT, gcc as linker), all under `/scratch/work/omt-eval`. The Linux libomt is 8.6 MB.

From Rust the core would load libomt and libvmx through the C API (`libomt.h`). libomt carries a
.NET runtime with its own garbage collector and threads into our process. A pure Rust OMT stack
exists (openmediatransport-rs and vmx-rs, MIT, community projects started in August 2026, not
official).

On Linux libomtnet aborted at the first sender when no avahi-daemon runs (it passes a null Avahi
client to `avahi_service_browser_new`). Two guard lines in `linux/OMTDiscoveryAvahi.cs`, local to
`/scratch`, fixed it for the measurement. Windows uses libomtnet's own mDNS client and is not
affected. Not reported upstream.

## (a) Sending frames compressed once

This needs no patch. `omt_send` takes compressed frames: "Video: Uncompressed pixel data (or
compressed VMX1 data when sending and Codec set to VMX1)" (`libomt.h`). In `OMTSend.SendVideo` a
VMX1 frame is copied into the send buffer and sent without touching the codec. We encode with
libvmx (`VMX_EncodeUYVA`, then `VMX_SaveTo`), the same library and settings OMT's sender uses.

Three things to know:

- The encoder starts at quality 80 and its rate control climbs by 1-2 per frame to 98-99 on our
  pictures. A frame compressed once must have its quality set first (`VMX_SetQuality`). Without it,
  the keyed lyric came out at 43.1 dB luma PSNR and an alpha error of up to 49 levels; at quality
  98 it is 59.4 dB and 6 levels, the same as NDI.
- Receivers ask the sender for a quality; with compressed frames that request is ignored, so we
  choose it.
- Preview receivers (OMT's 1/8 preview mode) get the whole frame.

Receivers took the repeats: on the keyed lyric sent 899 times to each of three receivers, every
frame arrived (30.0 fps, largest gap 43-59 ms), each decoded to the same picture (59.43 dB, alpha
error 6) and none was dropped. VMX is intra-only and every frame carries its own timestamp, so a
repeat is an ordinary frame to libomtnet's receiver. vMix and OBS were not tested with repeats.

A receiver still decodes every frame: VMX decoding cost 2.4-3.1 ms of CPU per 1080p frame here,
paid by vMix on the church PC for each screen it takes, as it pays for NDI's decoding now (NDI's
decoding cost was not measured).

## The codec alone: CPU per 1080p frame

300 frames back to back, two rounds, process CPU (all threads). The pictures come from the
renderer: the keyed lyric of `render_frame` (text with outline and shadow over transparency) and
four frames of a lyric over the Prismatic video background rendered on the church PC
(`program-video-060/299.png`), converted to UYVY/UYVA (BT.709) and spread over 16 buffers so the
cache does not hold them. NDI is the same SDK call ndi_check measures (synchronous send, no
receiver).

| picture | VMX (OMT_SQ, 2 codec threads, OMT's default) | VMX, 1 codec thread | NDI SpeedHQ |
|---|---|---|---|
| lyric over video, UYVY | 7.12 / 7.63 ms | 6.95 / 7.78 ms | 6.32 / 6.59 ms (6.34 / 6.71) |
| keyed lyric, UYVA | 8.86 / 9.19 ms | 7.93 / 8.03 ms | 7.42 / 7.33 ms (8.52 / 7.47) |
| lyric over video, UYVA (opaque alpha) | 9.31 / 8.73 ms | | 8.06 / 8.16 ms |

NDI in brackets: the runs beside the 1-thread VMX runs. With OMT's two codec threads VMX used
7-25 % more CPU than SpeedHQ in every pair; with one codec thread, from 7 % less to 16 % more.
The NDI figures in the brief (4.6-5.2 ms UYVY, 6.7-7.9 ms UYVA) were measured on ndi_check's
simpler picture.

Size and error at OMT_SQ (OMT's default): keyed lyric 193 KB per frame (46.3 Mbit/s at 29.97 fps),
59.4 dB luma, alpha error up to 6; lyric over video 289 KB per frame on average (69.2 Mbit/s),
48.0-55.8 dB luma depending on the frame. OMT_HQ was within the noise for CPU and up to 9 %
larger.

## Three screens on one thread at 29.97 fps

This is how the core's NDI thread works (`core/src/ndi_out.rs`): every screen sent one after
another on one thread, paced at 29.97 fps, here with one receiver per screen in its own process.
30 s per case, two rounds per case; NDI ran again beside each later OMT case (in brackets). CPU
is the sender process only; "% of a core" is CPU per frame divided by the 33.37 ms frame.

| case | CPU per frame of 3 | % of a core | send time per frame, mean / p99 |
|---|---|---|---|
| NDI, keyed lyric (UYVA) | 27.62 / 28.70 ms (28.32 / 30.42) | 83-91 % | 18.7-22.9 / 26.8-45.0 ms |
| OMT, keyed lyric compressed once | 2.60 / 2.78 ms | 8 % | 1.3-1.4 / 3.0-4.9 ms |
| OMT, keyed lyric, encoded by libomt every frame | 46.59 / 49.72 ms | 140-149 % | 27.0-28.4 / 36.2-36.9 ms |
| OMT, keyed lyric, encoded with libvmx by us, 2 codec threads | 48.93 / 41.64 ms | 125-147 % | 28.2-29.2 / 36.4-79.2 ms |
| the same, 1 codec thread | 40.56 / 41.01 ms | 122-123 % | 39.1-41.5 / 54.9-76.7 ms; ran at 24-26 fps |
| NDI, lyric over video (UYVY) | 24.71 / 25.53 ms (25.04 / 24.61, 25.80 / 24.74) | 74-77 % | 17.0-18.1 / 26.2-30.0 ms |
| OMT, lyric over video, encoded by libomt | 42.50 / 47.66 ms | 127-143 % | 24.2-27.0 / 38.4-40.8 ms |
| OMT, lyric over video, libvmx by us, 2 codec threads | 49.14 / 44.24 ms | 133-147 % | 25.1-27.5 / 40.1-40.7 ms |
| the same, 1 codec thread | 35.64 / 34.26 ms | 103-107 % | 32.4-33.1 / 53.8-56.2 ms |

The one-off encode of the keyed lyric cost 13.2 / 20.6 ms of CPU, once per screen per slide
change.

- A still slide is where OMT wins: 8 % of a core for three screens against 83-91 % with NDI.
  Sent once a second, the default since 22 December 2026, NDI gets to 19 % (gpu-contention.md),
  at the price of vMix counting the gaps as dropped frames.
- Encoding every frame cost 1.4 to 2.0 times NDI's CPU, and the send time went over the 33.4 ms
  frame at p99, which would make our NDI thread drop frames. It made no difference whether
  libomt or our own thread called libvmx, so the cost is the codec, not libomt's .NET layer.
  libomt's codec timer showed 7.3-9.0 ms of encoding per frame and screen, against 4.0-5.0 ms back
  to back in the codec runs: paced at 29.97 fps the codec slowed down more than NDI did. With one
  codec thread it used less CPU, but three screens no longer fit in a frame.

Over a video background two screens move (Screen with the video, BG Only) and the keyed Broadcast
screen stays still. From the per-screen figures above, a frame costs about 24-34 ms with OMT (two
VMX encodes at 11.4-16.4 ms each and a repeat at 0.9 ms) against about 26-27 ms with NDI (two
SpeedHQ compressions at 8.2-8.6 ms and the keyed screen at 9.2-10.1 ms). With the Advanced SDK's
compressed-once send it would be about 17-18 ms, before any NVENC.

## Alpha

OMT carries the alpha plane through VMX (4:2:2:4) like NDI's UYVA. The flags `Alpha` and
`PreMultiplied` travel with each frame and only tell the receiving program how to read it; the
codec treats alpha like the other planes (Martin of vMix in libomtnet#56). Measured on the keyed
lyric, straight alpha as we send it now: largest alpha error 6 levels with VMX and 6 with NDI,
luma 59.43 against 59.19 dB.

- **vMix**: "vMix automatically supports alpha channel when it is detected on an NDI or OMT
  source"; premultiplied sources need a checkbox in the input's Colour Adjust tab (vMix help,
  "Alpha Channel Support"). Straight, as now, needs nothing.
- **OBS**: the plugin asks for BGRA when a frame has alpha and hands it to OBS without reading
  `PreMultiplied` (omtplugin#7, closed 2026-10-15 as an OBS limitation). OBS treats such frames as
  straight alpha; the advice from vMix's developer is to send straight alpha and set the source's
  Blending Method to "SRGB Off" (libomtnet#56). That is the same as NDI through DistroAV today,
  which also offers an "Alpha Blending Fix" filter. So alpha in OBS is no better and no worse.
- **OBS 32/33**: the forum report (bOMBA, 2025-09-23, OBS 32.0.0, plugin 1.0.0.12) was about OBS
  locking some settings while the plugin's OMT *output* runs; the plugin's developer answered that
  OBS does this for any active output, NDI's included. We would use only the OMT *source* on the
  streaming PC. A user reported 33.0.0 RC working (2026-10-30). The README asks for OBS 31 or
  newer; the latest release is 1.0.0.19 (2026-08-24).

## What we would lose or change against NDI

- **Tally**: OMT has program and preview tally both ways. Measured: each receiver set program and
  every sender read it, as with NDI. vMix's help says nothing about sending tally over OMT (for NDI
  it is not verified either). The OBS plugin's tally was merged on 2026-09-03, after the last
  release, so released OBS sends none.
- **Receiver count**: `omt_send_connections` counts connections, and "Receivers establish one
  connection for video/metadata and a second for audio" (`libomt.h`). Our video-only receivers
  showed 1 each; vMix taking sound would show 2. The health panel would show connections, not
  receivers. NDI counts receivers.
- **Discovery**: DNS-SD (`_omt._tcp`) or an OMT discovery server; senders listen on TCP 6400-6600.
  vMix and OBS find OMT sources. The church PC would need a firewall rule for 6400-6600 for the
  streaming PC.
- **Audio**: 32-bit float planar, up to 32 channels: what we send to NDI now.
- **Latency**, send to received on loopback, three receivers, p50 / p99 (largest):
  NDI keyed 13.5-15.2 / 18.2-22.5 ms (34); NDI video 13.3-16.0 / 25.8-31.5 ms (39);
  OMT keyed encoded by libomt 14.4-15.6 / 20.4-22.5 ms (99); OMT video 13.7-16.0 / 26.8-29.9 ms
  (85); OMT compressed once 6.0-7.0 / 10.4-14.4 ms (58). The same as NDI at p50, with larger
  worst cases; a frame compressed once arrives 7 ms sooner because there is nothing to encode.
- **Bandwidth and quality**: per screen at 29.97 fps, from the namespace's loopback counter
  (everything both ways): keyed lyric 46.2-46.4 Mbit/s with OMT against 45.2 with NDI; lyric over
  video 69.0 against 66.6 Mbit/s. Quality at that bandwidth: keyed 59.4 against 59.2 dB with the
  same alpha error; over video VMX 48.0-55.8 dB per frame, NDI no frame below 49.3 dB. OMT used
  3-4 % more bytes for the same picture quality.
- **Maturity**: version 1.0.0.x, first released in 2025; the Linux crash above; a tally string with
  a typo kept for compatibility (libomtnet#51); an OBS plugin outside OBS's own installer.

## (b) GPU encoding

OMT has none. libvmx and libomtnet contain no GPU code (no CUDA, NVENC, Direct3D or Vulkan); VMX
is designed as a CPU codec ("encoding 2160p60 on a single Intel i7 core", libvmx README).

The community vmx-rs 0.3.1 does the DCT and quantisation in a wgpu compute shader and the entropy
coding on the CPU. Measured on the Tesla T4 from a texture already on the GPU, two rounds, process
CPU per 1080p frame:

| | keyed lyric (with alpha) | lyric over video (opaque) |
|---|---|---|
| vmx-rs on the CPU (from BGRA) | 11.8 / 11.9 ms | 11.1 / 11.1 ms |
| vmx-rs, GPU DCT, synchronous | 14.8 / 15.5 ms | 12.0 / 12.3 ms |
| vmx-rs, GPU DCT, two frames in flight | 11.5 / 12.2 ms | 10.3 / 10.6 ms |

The GPU step saved no CPU: entropy coding and the readback of coefficients stay on the CPU, and
both paths used more CPU than libvmx (7-9 ms; vmx-rs starts from BGRA and converts the colours
itself). Its own documentation says the GPU path mainly
avoids transfers when the frame is already on a discrete GPU.

## The comparison

| | NDI standard (now) | NDI Advanced (paid) | OMT |
|---|---|---|---|
| CPU, still slide, 3 screens | 27.6-30.4 ms per frame, 83-91 % of a core (measured) | compressed once, then sending only: about OMT's figure (not measured) | 2.6-2.8 ms, 8 % (measured) |
| CPU, video (2 moving + 1 still) | about 26-27 ms per frame, 77-82 % | about 17-18 ms (2 compressions + 1 repeat), less with NVENC on the opaque screen (estimated) | about 24-34 ms, 71-101 %; no GPU encoding |
| CPU per 1080p encode, alone | 6.3-6.7 ms UYVY, 7.3-8.5 ms UYVA | the same SpeedHQ on the CPU; NVENC (HX) moves it to the GPU | 7.0-7.8 ms UYVY, 7.9-9.2 ms UYVA |
| Alpha in vMix | straight, works (in use) | the same; NDI lists HX alpha as 4:2:0:4 and limited to some software | straight or premultiplied, documented by vMix; not tested |
| Alpha in OBS | straight, DistroAV; "SRGB Off" or its fix filter | the same | straight, omtplugin; "SRGB Off"; `PreMultiplied` ignored; plugin to install |
| Tally | program/preview, receiver count | the same | program/preview; connections instead of receivers; OBS tally not released |
| Latency, loopback p50 / p99 | 13-16 / 18-32 ms | not measured | 14-16 / 20-30 ms encoded by libomt, 6-7 / 10-14 ms compressed once; worst cases up to 99 ms |
| Bandwidth per 1080p screen | 45 Mbit/s keyed, 67 Mbit/s video | the same for SpeedHQ; HX much less | 46 Mbit/s keyed, 69 Mbit/s video, same quality |
| Licence and cost | NDI SDK licence, free | free to develop; commercial use needs a vendor ID through NDI sales; price not published | MIT, free |

## Verdict

OMT matches Advanced's (a) and beats standard NDI by about 75 points of a core on a still slide.
It has nothing for (b): over video it costs at least as much CPU as standard NDI (24-34 against
26-27 ms per frame), while Advanced would bring the still-screen saving there too, and NVENC on
top. Under the owner's rule (match or beat Advanced) the answer is no. Moving to OMT would also
cost the receiver count in the health panel, an OBS plugin install on the streaming PC, and a .NET
runtime inside the core.

The still-slide saving alone did not need Advanced: a still screen goes out once a second since
22 December 2026 (19 % of a core on a still song), checked with OBS
([gpu-contention.md](gpu-contention.md#still-screens-once-a-second)).

## How it was measured

- Tools: `tools/omt-bench/omt_bench.c` (codec runs, OMT and NDI senders and receivers),
  `tools/omt-bench/run.sh` (the network cases), `tools/omt-bench/build.sh`,
  `tools/omt-bench/vmxrs_cpu_gpu.rs` (vmx-rs, run from a vmx-rs checkout). Raw results:
  `/scratch/work/omt-eval/results` (not kept).
- Network: every case ran in a namespace of its own (`unshare -n`, only `lo` up). Inside, the
  OMT senders listened on `*:6400-6402` and NDI on 5960-5963 (`*.ns-listeners.txt`). On the host,
  `ss -ltnup` every 2 s before, during and after showed no `omt_bench` listener in 5950-5999 or
  6400-6600 in any round. NDI found its sources through `networks.ips` 127.0.0.1
  (`/scratch/work/ndi-sdk/config-direct`); OMT receivers connected to `omt://127.0.0.1:640x`.
  OMT logs and settings went to `OMT_STORAGE_PATH` under `/scratch`.
- Latency: each frame carried its send time (CLOCK_MONOTONIC) in its per-frame metadata; the
  receiver subtracted it on arrival. Picture checks: every 15th frame compared with its source.
- The server is shared and was busy with other work during the runs; the two rounds of a case
  differed by up to 17 %.

## What was not verified

- vMix and OBS receiving OMT, with or without repeated frames; tally from vMix over OMT.
- The church PC (i7-12700F, Windows): load testing there is paused and this evaluation stayed on
  the server. The Windows libvmx is built with the Intel compiler and may be faster than the clang
  build here; NDI ran on the same CPU in every comparison.
- NDI Advanced: not licensed here, so its column is from NDI's documentation and the brief.
- NDI's decoding cost on the receiver.

## Sources

- libomtnet: github.com/openmediatransport/libomtnet (27aa7ee, 2026-11-27; PROTOCOL.md;
  `src/OMTSend.cs`, `src/OMTReceive.cs`); release v1.0.0.19 (2026-08-24).
- libomt: github.com/openmediatransport/libomt (bb4b67b, 2026-08-24; `libomt.h`).
- libvmx: github.com/openmediatransport/libvmx (31724bb, 2026-10-20; README, `vmxcodec_common.h`
  bitrate table, `thread_tasks.h`).
- omtplugin: github.com/openmediatransport/omtplugin (b6356ee, 2026-09-03;
  `src/OBSReceiveInstance.cs`); issues omtplugin#7, libomtnet#51, libomtnet#56.
- OBS forum, "omtplugin" thread: obsproject.com/forum/threads/omtplugin.189059/
- vMix help: help29/NDIAlphaChannel.html, help29/NDIandOMT1.html; knowledge base article 380,
  "Video quality settings for OMT".
- NDI: docs.ndi.video, "Advanced SDK / Licensing", "What are the differences between the NDI SDK
  and the NDI Advanced SDK", "NDI video codecs and format matrix".
- vmx-rs: github.com/MikanseiLaboratory/vmx-rs (0.3.1, b78d4a8, 2026-11-21);
  openmediatransport-rs: github.com/MikanseiLaboratory/openmediatransport-rs.
