---
title: Audio runs on the master frame clock; devices follow it through an adaptive resampler
author: Blackshrub
date: 2026-12-10
branch: audio
id: l-f976e46c
scope: repo
status: active
src: agent
touches:
  - audio/src/lib.rs
  - audio/src/source.rs
  - audio/src/device.rs
  - audio/src/wasapi.rs
  - renderer/src/video.rs
  - renderer/src/ndi.rs
  - core/src/bin/mypresenter.rs
---

## Decided
- Audio lives in the audio crate. The program timeline is 48 kHz on the master frame clock: sample k is due k/48000 s after the clock start, like frame n at n*den/num s. Engine::render(n) mixes up to the end of frame n with integer arithmetic, so 29.97 runs the 1602/1601/1602/1601/1602 cadence (8008 samples per 5 frames) with no drift.
- The frame clock is the master. NDI audio needs no resampling: each screen's block goes out with Sender::send_audio after the frame's send_uyva, both with explicit timecodes on the clock in 100 ns units: the video frame's due(n), the audio block's first sample (Engine::block_timecode, within one sample of the frame's).
- A media file's sound starts at its video's epoch (VideoSource::epoch, the clock time of the first frame_at): Engine::arm adds the source silent, Engine::start(id, epoch) after the videos advance and before Engine::render for that frame. av_check --start 2.7 opens a clip mid-run: clicks within 0.03 ms of their frames.
- Media audio follows the video's retime: audio::retime is a copy of renderer/src/video.rs retime, and the source resamples media rate * 1000 to 48000 * 1001 (or the reverse) in one swresample call. Media time zero is the first video frame, so audio pts offsets and AAC priming are honoured. Measured: clicks land within 0.021 ms (one sample) of their frames for 30 fps into 29.97, 29.97 into 29.97, and across loop points.
- Source resampler: swresample with the soxr engine at precision 28, already linked (BtbN builds include libsoxr). Measured on the server, stereo, 44.1k to 48.048k: 151 dB SINAD at 0.27 % of one core, against rubato Fft 135 dB at 0.24 %, rubato async sinc 256 135 dB at 1.3 %, swresample's own filter 101-117 dB at 0.11 %, speexdsp q10 136 dB at 13 %.
- Device resampler: rubato Async sinc, 256 taps, cubic, BlackmanHarris2, ratio nudged by a PI loop (KP 0.2/s, KI = KP²/4, 10 s time constant) on the measured latency: when a sample is heard minus when it is due on the frame clock, minus the set delay. Errors over 5 ms are fixed with one skip or hold. Simulated 2 h at -200 ppm: no underrun, no jump, clicks within 0.3 ms, correction -199.0 ppm.
- Device backend: WASAPI shared mode, event driven, endpoint mix format (float), via the wasapi crate (HEnquist, also rubato and CamillaDSP). When-heard comes from IAudioClock position plus QPC plus stream latency, as cpal 0.18 does. A lost device is reopened every second while the feed keeps consuming in real time. "null" is a PC-clock device with optional crystal error that can record to WAV.
- Device delay is a setting on purpose: speakers get the sound at once while the picture still goes through vMix and the LED processor, so the sound must wait for the wall. Calibrate it at the church.
- These choices wait for the owner's decision before merge (see the branch report): device backend (WASAPI shared vs ASIO vs exclusive), resamplers, master clock, routing model.

## Tried and ruled out
- NDI's synthesized timecodes (NDIlib_send_timecode_synthesize) for audio sent right after its frame: on the church PC the receiver saw every click 2.49 ms before its flash. The docs say both get the same timecode; on Windows they did not.
- Unfiltered latency error into the PI loop: 0.3 ms of timestamp jitter became 60 ppm of ratio noise per callback, phase noise that cost about 50 dB of SINAD. The error is low-passed over 1 s first.
- swresample soft compensation (swr_set_compensation) for drift: 49 dB SINAD at 1 kHz, and the soxr engine has no compensation at all. rubato Slip (drop or insert with a crossfade): 28 dB. speexdsp: 13 % of a core per stream, ratio only in whole Hz steps in the Rust port.
- rubato Fft for the source stage: needs integer rates, and 1000/1001 at 44.1 kHz reduces to 147147:160000 chunks.
- ASIO for now: the Focusrite ASIO driver is generally single-client (vMix could not share it), the SDK is GPLv3 or Steinberg's proprietary licence, and a driver crash takes the core process down. Low latency does not help here because the sound has to be delayed to the picture anyway.

## Watch out
- renderer/src/video.rs frame_at had no slack: clock deadlines are floored to whole nanoseconds and frame times carry f64 rounding, so 2 of every 3 frames of 29.97 and retimed 30 fps media showed one tick late (one frame doubled, the next never shown). av_check found it; main fixed it with 1 us of slack (9d2731a).
- Media at a rate unrelated to the output (25 fps into 29.97) still shows each frame at the next tick, so its sound leads the picture by 0 to 33 ms.
- Source::open blocks (25 ms to open, up to 1 s while it decodes 0.2 s ahead). Call it off the frame thread, then Engine::play on it.
- NDI float audio: the NDI spec puts +4 dBu (-20 dBFS) at 1.0, but vMix reads 1.0 as 0 dBFS unless its "20dB Boost" box is ticked. We send 1.0 = 0 dBFS; check the level in vMix.
- On the server VM the same decode work costs 5 to 10 times more CPU in real time than flat out (sleeping threads wake cold), so the 8 % of one core audio adds to the core process there is mostly that; measure on the church PC.
- The test profile is opt-level 3: the clock test runs the resampler for 2 x 300 s of audio. AUDIO_SOAK_SECONDS=7200 runs the 2 h soak.
- ffmpeg-sys-next cannot be cross-built for Windows on the server (bindgen needs MSVC headers); /scratch/work/audio-wincheck compiles device.rs, wav.rs and wasapi.rs for x86_64-pc-windows-msvc without FFmpeg.
