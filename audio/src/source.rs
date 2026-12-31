//! One media file's audio as program-rate samples. A decoder thread demuxes and decodes with FFmpeg,
//! lines the audio up with the file's video (media time zero is the video's first frame), applies the
//! same 1000/1001 retime as the video and resamples to 48 kHz with soxr (inside swresample), then
//! fills a lock-free ring that the mixer reads by timeline position.

use crate::RATE;
use ff::ffi;
use ffmpeg_next as ff;
use std::path::Path;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::thread::JoinHandle;
use std::time::{Duration, Instant};

/// Decoded audio kept ready ahead of the mixer.
const AHEAD: f64 = 0.5;

pub struct Source {
    ring: rtrb::Consumer<f32>,
    pub channels: usize,
    /// One line: codec, rate, channels, retime, resampler.
    pub info: String,
    /// Length of the file in media seconds, when the file says.
    pub duration: Option<f64>,
    stretch: (u32, u32),
    /// Program samples played as silence because the decoder was behind (the mixer counts them).
    pub late: u64,
    finished: Arc<AtomicBool>,
    /// Why decoding stopped early (a damaged file), once it has.
    error: Arc<Mutex<Option<String>>>,
    /// Pushed by a live stream (Source::live), which keeps its own level: the mixer never skips it.
    live: bool,
    _thread: Option<JoinHandle<()>>,
}

struct Opened {
    channels: usize,
    info: String,
    duration: Option<f64>,
    stretch: (u32, u32),
}

impl Source {
    /// Opens `path` for an output running at `output_fps`. With `looping` the audio repeats with
    /// the video's period, so a looping background keeps its sound on the picture. Returns once a
    /// little audio is decoded, so playback can start on the next frame.
    pub fn open(path: &Path, output_fps: f64, looping: bool) -> Result<Self, String> {
        Self::open_clip(path, output_fps, looping, 0, None)
    }

    /// The same source-time interval as the video, before resampling and retiming.
    pub fn open_clip(path: &Path, output_fps: f64, looping: bool, start_ms: u32, end_ms: Option<u32>) -> Result<Self, String> {
        Self::open_clip_with_setup(path, output_fps, looping, start_ms, end_ms, || {})
    }

    /// Set the decoder thread's priority for playback or file inspection before it starts work.
    pub fn open_clip_with_setup(
        path: &Path, output_fps: f64, looping: bool, start_ms: u32, end_ms: Option<u32>,
        setup: impl FnOnce() + Send + 'static,
    ) -> Result<Self, String> {
        ff::init().map_err(|e| format!("ffmpeg init: {e}"))?;
        let path = path.to_owned();
        // the ring holds AHEAD seconds of the largest layout we produce (stereo)
        let (tx, ring) = rtrb::RingBuffer::new((AHEAD * RATE as f64 * 1.002) as usize * 2);
        let (ready_tx, ready_rx) = std::sync::mpsc::sync_channel(1);
        let finished = Arc::new(AtomicBool::new(false));
        let error = Arc::new(Mutex::new(None));
        let (done, failed) = (finished.clone(), error.clone());
        let thread = std::thread::Builder::new()
            .name("audio-decode".into())
            .spawn(move || {
                setup();
                let r = decode(&path, output_fps, looping, start_ms, end_ms, tx, &ready_tx);
                if let Err(e) = r {
                    *failed.lock().expect("error") = Some(e.clone());
                    let _ = ready_tx.try_send(Err(e));
                }
                done.store(true, Ordering::Release);
            })
            .map_err(|e| e.to_string())?;
        let opened: Opened = ready_rx
            .recv()
            .map_err(|_| "decoder thread ended".to_owned())??;
        let source = Source {
            ring,
            channels: opened.channels,
            info: opened.info,
            duration: opened.duration,
            stretch: opened.stretch,
            late: 0,
            finished,
            error,
            live: false,
            _thread: Some(thread),
        };
        let deadline = Instant::now() + Duration::from_secs(1);
        let enough = (0.2 * RATE as f64) as usize * source.channels;
        while source.ring.slots() < enough
            && !source.finished.load(Ordering::Acquire)
            && Instant::now() < deadline
        {
            std::thread::sleep(Duration::from_millis(1));
        }
        Ok(source)
    }

    /// A stereo sine of `hz` at `dbfs` for `seconds`, with 10 ms fades (no clicks): the test sound
    /// the first run and Settings play through the audio device.
    pub fn tone(hz: f64, dbfs: f64, seconds: f64) -> Self {
        let frames = (seconds * RATE as f64) as usize;
        let (mut tx, ring) = rtrb::RingBuffer::new(frames * 2);
        let (amp, fade) = (10f64.powf(dbfs / 20.0), 0.010 * RATE as f64);
        for i in 0..frames {
            let edge = (i as f64 / fade).min((frames - i) as f64 / fade).min(1.0);
            let v = (amp * edge * (std::f64::consts::TAU * hz * i as f64 / RATE as f64).sin()) as f32;
            let _ = tx.push(v);
            let _ = tx.push(v);
        }
        Source {
            ring,
            channels: 2,
            info: format!("test tone {hz:.0} Hz {dbfs:.0} dBFS"),
            duration: Some(seconds),
            stretch: (1, 1),
            late: 0,
            finished: Arc::new(AtomicBool::new(true)),
            error: Arc::new(Mutex::new(None)),
            live: false,
            _thread: None,
        }
    }

    /// Live sound pushed by another thread (the speaker's laptop): no end and no retime. Starts
    /// with `ahead` frames of silence, so the mixer has a margin before the first packet.
    pub fn live(channels: usize, capacity: usize, ahead: usize) -> (Self, Live) {
        let (mut tx, ring) = rtrb::RingBuffer::new(capacity * channels);
        for _ in 0..ahead.min(capacity) * channels {
            let _ = tx.push(0.0);
        }
        let source = Source {
            ring,
            channels,
            info: "live sound".into(),
            duration: None,
            stretch: (1, 1),
            late: 0,
            finished: Arc::new(AtomicBool::new(false)),
            error: Arc::new(Mutex::new(None)),
            live: true,
            _thread: None,
        };
        (source, Live { tx, channels })
    }

    /// Interleaved `samples` as a finished source (tests).
    #[cfg(test)]
    pub(crate) fn from_samples(samples: &[f32], channels: usize) -> Self {
        let (mut tx, ring) = rtrb::RingBuffer::new(samples.len().max(1));
        for &v in samples {
            let _ = tx.push(v);
        }
        Source {
            ring,
            channels,
            info: "test samples".into(),
            duration: Some((samples.len() / channels) as f64 / RATE as f64),
            stretch: (1, 1),
            late: 0,
            finished: Arc::new(AtomicBool::new(true)),
            error: Arc::new(Mutex::new(None)),
            live: false,
            _thread: None,
        }
    }

    /// Media seconds per program second's worth of media: 1.001 when retimed slower.
    pub fn stretch(&self) -> f64 {
        self.stretch.0 as f64 / self.stretch.1 as f64
    }

    /// Fills `out` (interleaved) with the next frames; returns how many frames were available.
    pub fn read(&mut self, out: &mut [f32]) -> usize {
        let frames = (self.ring.slots() / self.channels).min(out.len() / self.channels);
        let (got, _) = self
            .ring
            .pop_partial_slice(&mut out[..frames * self.channels]);
        got.len() / self.channels
    }

    /// Drops up to `frames` frames; returns how many were dropped.
    pub fn skip(&mut self, frames: usize) -> usize {
        if self.live {
            return frames; // a stall is made up by the stream's backlog, not by dropping sound
        }
        let n = (self.ring.slots() / self.channels).min(frames);
        if let Ok(chunk) = self.ring.read_chunk(n * self.channels) {
            chunk.commit_all();
        }
        n
    }

    /// Why decoding stopped before the end of the file, if it did.
    pub fn error(&self) -> Option<String> {
        self.error.lock().expect("error").clone()
    }

    /// The file has played to its end (never true while looping).
    pub fn ended(&self) -> bool {
        self.finished.load(Ordering::Acquire) && self.ring.is_empty()
    }
}

/// Owned SwrContext.
/// The writing end of a live source.
pub struct Live {
    tx: rtrb::Producer<f32>,
    channels: usize,
}

impl Live {
    /// Appends interleaved frames; drops what does not fit (the mixer stopped reading).
    pub fn push(&mut self, interleaved: &[f32]) {
        let room = self.tx.slots() / self.channels * self.channels;
        if let Ok(chunk) = self.tx.write_chunk_uninit(room.min(interleaved.len())) {
            chunk.fill_from_iter(interleaved.iter().copied());
        }
    }

    /// Frames waiting for the mixer.
    pub fn buffered(&self) -> usize {
        (self.tx.buffer().capacity() - self.tx.slots()) / self.channels
    }

    /// The mixer dropped its source.
    pub fn abandoned(&self) -> bool {
        self.tx.is_abandoned()
    }
}

/// Opus packets from a live stream (the speaker's laptop), decoded with FFmpeg into a [`Live`]
/// source. The two computers' clocks differ by up to a few hundred ppm, so the resampler stretches
/// or squeezes the sound by at most 0.1 % (inaudible) to keep `ahead` frames for the mixer.
pub struct OpusLive {
    decoder: ff::decoder::Audio,
    resample: Swr,
    out: Vec<Vec<f32>>,
    interleaved: Vec<f32>,
    ahead: usize,
    /// The lowest level seen before a push since the last check: what a late packet would meet.
    low: usize,
    checked: Instant,
}

// SAFETY: the decoder and the resampler belong to one decode thread at a time.
unsafe impl Send for OpusLive {}

impl OpusLive {
    pub fn new(ahead: usize) -> Result<Self, String> {
        ff::init().map_err(err("ffmpeg init"))?;
        let codec = ff::decoder::find(ff::codec::Id::OPUS).ok_or("FFmpeg has no Opus decoder")?;
        let mut context = ff::codec::context::Context::new_with_codec(codec);
        // SAFETY: fields of a context that is not open yet. WebRTC Opus is 48 kHz, one or two channels.
        unsafe {
            let ctx = context.as_mut_ptr();
            (*ctx).sample_rate = RATE as i32;
            ffi::av_channel_layout_default(&mut (*ctx).ch_layout, 2);
        }
        let decoder = context.decoder().audio().map_err(err("Opus decoder"))?;
        // SAFETY: a zeroed layout is the documented starting state for av_channel_layout_default.
        let (layout, format) = unsafe {
            let mut layout: ffi::AVChannelLayout = std::mem::zeroed();
            ffi::av_channel_layout_default(&mut layout, 2);
            (layout, (*decoder.as_ptr()).sample_fmt)
        };
        // "res" starts the resampler at once, so compensation never re-initialises it mid-stream.
        let resample = Swr::new(&layout, format, &layout, RATE as i32, RATE as i32, &[("flags", "res")])?;
        Ok(Self { decoder, resample, out: vec![Vec::new(), Vec::new()], interleaved: Vec::new(), ahead, low: usize::MAX, checked: Instant::now() })
    }

    /// Decodes one packet into `live`; without a listener the sound is dropped.
    pub fn decode(&mut self, packet: &[u8], live: Option<&mut Live>) {
        if self.decoder.send_packet(&ff::Packet::copy(packet)).is_err() {
            return;
        }
        let mut frame = ff::frame::Audio::empty();
        while self.decoder.receive_frame(&mut frame).is_ok() {
            // SAFETY: a decoded frame's extended_data holds one plane of `samples` floats per channel.
            let input = unsafe { (*frame.as_ptr()).extended_data as *const *const u8 };
            self.resample.convert(input, frame.samples(), &mut self.out);
        }
        let Some(live) = live else {
            self.out.iter_mut().for_each(Vec::clear);
            return;
        };
        self.interleaved.clear();
        for i in 0..self.out[0].len().min(self.out[1].len()) {
            self.interleaved.extend([self.out[0][i], self.out[1][i]]);
        }
        self.out.iter_mut().for_each(Vec::clear);
        let level = live.buffered();
        self.low = self.low.min(level);
        // Over 100 ms more than wanted: the mixer is not reading yet (armed) or has stopped.
        if level < self.ahead + RATE as usize / 10 {
            live.push(&self.interleaved);
        }
        if self.checked.elapsed() >= Duration::from_millis(500) && self.low != usize::MAX {
            let error = self.low as i64 - self.ahead as i64;
            (self.checked, self.low) = (Instant::now(), usize::MAX);
            // Within 2 ms nothing changes; past it an eighth of the gap closes in the next half
            // second, at most 0.5 % faster or slower (a pitch change nobody hears).
            let delta = if error.abs() > 96 { (-error / 8).clamp(-120, 120) as i32 } else { 0 };
            // SAFETY: an initialised context; a zero delta ends compensation.
            unsafe { ffi::swr_set_compensation(self.resample.0, delta, 24_000) };
        }
    }
}

struct Swr(*mut ffi::SwrContext);

impl Swr {
    fn new(
        layout: &ffi::AVChannelLayout,
        in_fmt: ffi::AVSampleFormat,
        in_layout: &ffi::AVChannelLayout,
        in_rate: i32,
        out_rate: i32,
        opts: &[(&str, &str)],
    ) -> Result<Self, String> {
        // SAFETY: plain swresample setup; the context is freed in Drop.
        unsafe {
            let mut ctx = std::ptr::null_mut();
            let r = ffi::swr_alloc_set_opts2(
                &mut ctx,
                layout,
                ffi::AVSampleFormat::AV_SAMPLE_FMT_FLTP,
                out_rate,
                in_layout,
                in_fmt,
                in_rate,
                0,
                std::ptr::null_mut(),
            );
            if r < 0 {
                return Err(format!("swr_alloc_set_opts2: {}", ff::Error::from(r)));
            }
            let swr = Swr(ctx);
            for (k, v) in opts {
                let (k, v) = (
                    std::ffi::CString::new(*k).expect("key"),
                    std::ffi::CString::new(*v).expect("value"),
                );
                let r = ffi::av_opt_set(ctx as *mut _, k.as_ptr(), v.as_ptr(), 0);
                if r < 0 {
                    return Err(format!("swresample option {k:?}: {}", ff::Error::from(r)));
                }
            }
            let r = ffi::swr_init(ctx);
            if r < 0 {
                return Err(format!("swr_init: {}", ff::Error::from(r)));
            }
            Ok(swr)
        }
    }

    /// Converts `count` input frames at `input` (null to flush) and appends the output to `out`.
    fn convert(&mut self, input: *const *const u8, count: usize, out: &mut [Vec<f32>]) {
        let mut first = true;
        loop {
            let room = 4096;
            let mut ptrs: Vec<*mut u8> = out
                .iter_mut()
                .map(|c| {
                    let len = c.len();
                    c.resize(len + room, 0.0);
                    // SAFETY: just resized; swr writes at most `room` samples per channel here.
                    unsafe { c.as_mut_ptr().add(len) as *mut u8 }
                })
                .collect();
            // SAFETY: input pointers come from a decoded frame of `count` samples (or are null).
            let made = unsafe {
                ffi::swr_convert(
                    self.0,
                    ptrs.as_mut_ptr(),
                    room as i32,
                    // Zero samples drain buffered output. NULL signals end of input
                    // to soxr and must be reserved for the caller's final flush.
                    input,
                    if first { count as i32 } else { 0 },
                )
            }
            .max(0) as usize;
            for c in out.iter_mut() {
                c.truncate(c.len() - room + made);
            }
            first = false;
            // more output may be pending only when this call filled all the room
            if made < room || (input.is_null() && made == 0) {
                break;
            }
        }
    }
}

impl Drop for Swr {
    fn drop(&mut self) {
        // SAFETY: we own the context.
        unsafe { ffi::swr_free(&mut self.0) };
    }
}

fn err(what: &'static str) -> impl Fn(ff::Error) -> String {
    move |e| format!("{what}: {e}")
}

fn decode(
    path: &Path,
    output_fps: f64,
    looping: bool,
    start_ms: u32,
    end_ms: Option<u32>,
    mut tx: rtrb::Producer<f32>,
    ready: &std::sync::mpsc::SyncSender<Result<Opened, String>>,
) -> Result<(), String> {
    let mut input = ff::format::input(path).map_err(err("open"))?;
    let (index, time_base, audio_start) = {
        let s = input
            .streams()
            .best(ff::media::Type::Audio)
            .ok_or("no audio stream")?;
        (s.index(), f64::from(s.time_base()), s.start_time())
    };
    // Media time zero is the first video frame, as on the video side; looping repeats with the
    // video's length so both loop at the same instant.
    let video = input
        .streams()
        .best(ff::media::Type::Video)
        // cover art in an audio file is a one-picture "video" stream, not a picture to follow
        .filter(|v| {
            !v.disposition()
                .contains(ff::format::stream::Disposition::ATTACHED_PIC)
        })
        .map(|v| {
            let tb = f64::from(v.time_base());
            let rate = v.avg_frame_rate();
            let fps = if rate.numerator() > 0 {
                f64::from(rate)
            } else {
                30.0
            };
            let start = if v.start_time() == ffi::AV_NOPTS_VALUE {
                0.0
            } else {
                v.start_time() as f64 * tb
            };
            let duration = (v.duration() > 0).then(|| v.duration() as f64 * tb);
            (fps, start, duration)
        });
    let stretch = video.map_or((1, 1), |(fps, ..)| crate::retime(fps, output_fps));
    let zero = video
        .map(|v| v.1)
        .unwrap_or(if audio_start == ffi::AV_NOPTS_VALUE {
            0.0
        } else {
            audio_start as f64 * time_base
        });
    let stream = input.stream(index).expect("audio stream");
    let context =
        ff::codec::context::Context::from_parameters(stream.parameters()).map_err(err("codec"))?;
    let mut decoder = context.decoder().audio().map_err(err("decoder"))?;
    let in_rate = decoder.rate() as i32;
    let channels = if decoder.channels() == 1 { 1 } else { 2 };
    // shortcut: more than two channels are downmixed to stereo; give Source a channel count when a
    // cue needs discrete surround channels.
    let (layout, in_layout, in_fmt) = unsafe {
        let mut layout: ffi::AVChannelLayout = std::mem::zeroed();
        ffi::av_channel_layout_default(&mut layout, channels as i32);
        let ctx = decoder.as_ptr();
        let mut in_layout = (*ctx).ch_layout;
        if in_layout.order == ffi::AVChannelOrder::AV_CHANNEL_ORDER_UNSPEC {
            ffi::av_channel_layout_default(&mut in_layout, (*ctx).ch_layout.nb_channels);
        }
        (layout, in_layout, (*ctx).sample_fmt)
    };
    let mut to_float = Swr::new(&layout, in_fmt, &in_layout, in_rate, in_rate, &[])?;
    // Rates scaled by the retime ratio: 48 kHz * 1001 out per media rate * 1000 in plays 0.1 % slower.
    let (from, to) = (in_rate * stretch.1 as i32, RATE as i32 * stretch.0 as i32);
    let float = ffi::AVSampleFormat::AV_SAMPLE_FMT_FLTP;
    let (mut resample, engine) = match Swr::new(
        &layout,
        float,
        &layout,
        from,
        to,
        &[("resampler", "soxr"), ("precision", "28")],
    ) {
        Ok(s) => (s, "soxr VHQ"),
        // FFmpeg built without libsoxr: swresample's own filter, measured 108 dB SINAD at 10 kHz
        Err(_) => (
            Swr::new(
                &layout,
                float,
                &layout,
                from,
                to,
                &[("filter_size", "64"), ("phase_shift", "12")],
            )?,
            "swresample filter 64",
        ),
    };
    let codec = decoder
        .codec()
        .map(|c| c.name().to_owned())
        .unwrap_or_default();
    let start = f64::from(start_ms) / 1000.0;
    let length = video.and_then(|v| v.2)
        .or_else(|| (input.duration() > 0).then(|| input.duration() as f64 / 1e6));
    // Match the picture's clip check, including the rounding of a duration to milliseconds.
    let end = end_ms.map(|v| f64::from(v) / 1000.0);
    if end.is_some_and(|t| t <= start) || length.is_some_and(|d| start >= d || end.is_some_and(|t| t > d + 0.001)) {
        return Err("The selected range is outside the audio.".into());
    }
    let duration = end.or(length).map(|t| t - start);
    let seek = ((zero + start) * 1e6).floor() as i64;
    if start_ms > 0 { input.seek(seek, ..seek).map_err(err("seek"))?; }
    let _ = ready.send(Ok(Opened {
        channels,
        // A loop has no final fade. The mixer keeps the initial edge and fades on a manual cut.
        duration: duration.filter(|_| !looping),
        info: format!(
            "{codec} {in_rate} Hz {}ch{} -> 48 kHz ({engine})",
            decoder.channels(),
            if stretch != (1, 1) {
                format!(", retimed {}/{} to the output rate", stretch.0, stretch.1)
            } else {
                String::new()
            }
        ),
        stretch,
    }));

    // Input-domain bookkeeping per pass over the file: `offset` lines the first audio sample up with
    // media time zero (positive: silence first, negative: samples dropped), `period` is the loop
    // length in input frames.
    let period = duration.filter(|_| looping || end_ms.is_some() || video.is_some())
        .map(|d| ((d * in_rate as f64).round() as i64).max(1));
    let mut native: Vec<Vec<f32>> = vec![Vec::new(); channels];
    let mut out: Vec<Vec<f32>> = vec![Vec::new(); channels];
    let mut interleaved: Vec<f32> = Vec::new();
    let mut frame = ff::frame::Audio::empty();
    let silence = |resample: &mut Swr, out: &mut [Vec<f32>], n: usize| {
        let pad = vec![0.0f32; n];
        let ptrs: Vec<*const u8> = (0..channels).map(|_| pad.as_ptr() as *const u8).collect();
        resample.convert(ptrs.as_ptr(), n, out);
    };
    loop {
        let mut fed: i64 = 0; // input frames of this pass handed to the resampler
        let mut skip: Option<i64> = None; // input frames still to drop before media time zero
        let mut eof = false;
        let mut packets = input.packets();
        'packets: loop {
            match packets.next() {
                Some((s, packet)) if s.index() == index => {
                    decoder.send_packet(&packet).map_err(err("send packet"))?;
                }
                Some(_) => continue,
                None if !eof => {
                    decoder.send_eof().map_err(err("eof"))?;
                    eof = true;
                }
                None => break,
            }
            while decoder.receive_frame(&mut frame).is_ok() {
                let count = frame.samples();
                // SAFETY: extended_data holds `count` samples per plane in the decoder's format.
                let data = unsafe { (*frame.as_ptr()).extended_data as *const *const u8 };
                for c in &mut native {
                    c.clear();
                }
                to_float.convert(data, count, &mut native);
                let first = frame.timestamp().map_or(0, |ts| {
                    ((ts as f64 * time_base - zero - start) * in_rate as f64).round() as i64
                });
                if skip.is_none() {
                    let padding = first.min(period.unwrap_or(i64::MAX));
                    while fed < padding {
                        let n = (padding - fed).min(4096);
                        silence(&mut resample, &mut out, n as usize);
                        if !push(&mut tx, &mut out, &mut interleaved) { return Ok(()); }
                        fed += n;
                    }
                }
                let skip = skip.get_or_insert(first.saturating_neg().max(0));
                let from = (*skip).min(native[0].len() as i64) as usize;
                *skip -= from as i64;
                let mut n = native[0].len() - from;
                if let Some(p) = period {
                    n = n.min((p - fed).max(0) as usize);
                }
                if n > 0 {
                    let ptrs: Vec<*const u8> = native
                        .iter()
                        .map(|c| c[from..].as_ptr() as *const u8)
                        .collect();
                    resample.convert(ptrs.as_ptr(), n, &mut out);
                    fed += n as i64;
                }
                if !push(&mut tx, &mut out, &mut interleaved) {
                    return Ok(()); // the mixer dropped the source
                }
                if period.is_some_and(|p| fed >= p) { break 'packets; }
            }
        }
        if !looping {
            resample.convert(std::ptr::null(), 0, &mut out);
            push(&mut tx, &mut out, &mut interleaved);
            return Ok(());
        }
        // A loop with no samples and no duration would keep seeking without ever reaching the mixer.
        if fed == 0 && period.is_none() {
            return Err("No audio in the selected range.".into());
        }
        if let Some(p) = period
            && fed < p
        {
            while fed < p {
                let n = (p - fed).min(4096);
                silence(&mut resample, &mut out, n as usize);
                if !push(&mut tx, &mut out, &mut interleaved) { return Ok(()); }
                fed += n;
            }
        }
        input.seek(seek, ..seek).map_err(err("seek"))?;
        decoder.flush();
    }
}

/// Moves `out` into the ring (interleaved), waiting while it is full. False once the mixer is gone.
fn push(tx: &mut rtrb::Producer<f32>, out: &mut [Vec<f32>], interleaved: &mut Vec<f32>) -> bool {
    let ch = out.len();
    interleaved.clear();
    for i in 0..out[0].len() {
        for c in out.iter() {
            interleaved.push(c[i]);
        }
    }
    for c in out.iter_mut() {
        c.clear();
    }
    let mut rest: &[f32] = interleaved;
    while !rest.is_empty() {
        let (_, left) = tx.push_partial_slice(rest);
        // keep frames whole: the ring capacity is a multiple of the channel count
        debug_assert_eq!(left.len() % ch, 0);
        rest = left;
        if !rest.is_empty() {
            if tx.is_abandoned() {
                return false;
            }
            // the mixer frees about one frame (33 ms) at a time; shorter naps only add wake-ups
            std::thread::sleep(Duration::from_millis(25));
        }
    }
    !tx.is_abandoned()
}
