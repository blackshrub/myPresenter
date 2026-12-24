//! Background video. A decoder thread reads the file in a loop and hands frames to the renderer
//! through a small queue, so the next loop is already decoded when the current one ends (no gap).
//! Software path: any codec FFmpeg knows. Opaque video arrives as NV12 and is converted in the shader
//! using the file's own colour tags; video with alpha (ProRes 4444) arrives as straight-alpha RGBA.

mod hap;

use ffmpeg_next as ff;
use std::path::Path;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{Receiver, SyncSender, sync_channel};
use std::sync::Arc;
use std::thread::JoinHandle;

/// Keep the usual eight frames for HD. Limit large decode queues in RAM
/// and VRAM independently of the number of pixels in the output screen.
/// Two frames is the floor to keep decode and presentation overlapped.
/// This is a queue budget, excluding the codec DPB and current picture.
fn queue_depth(width: u32, height: u32, storage: Storage) -> usize {
    let pixels = u64::from(width) * u64::from(height);
    let bytes = match storage {
        Storage::Rgba => pixels.saturating_mul(4),
        Storage::Nv12 | Storage::Gpu => pixels.saturating_add(pixels / 2),
        Storage::Bc3 => pixels,
    };
    (48 * 1024 * 1024 / bytes.max(1)).clamp(2, 8) as usize
}

#[derive(Clone)]
pub enum Pixels {
    /// Y (width x height) and interleaved UV (half size), tightly packed.
    Nv12 { y: Vec<u8>, uv: Vec<u8> },
    /// Straight alpha, already in RGB (gamma encoded), tightly packed.
    Rgba(Vec<u8>),
    /// Hap Alpha. Four rows of RGBA pixels per row of 16-byte BC3 blocks.
    Bc3(Vec<u8>),
    /// Decoded by the GPU (Vulkan Video): NV12 planes that never left video memory.
    Gpu(gpu_video::VideoTexture),
}

/// The renderer's device and queue when they were created with Vulkan Video decode support.
#[derive(Clone)]
pub struct HwVideo {
    pub device: wgpu::Device,
    pub queue: wgpu::Queue,
}

#[derive(Clone)]
pub struct Frame {
    pub width: u32,
    pub height: u32,
    pub pixels: Pixels,
    /// Seconds on a continuous timeline; every loop adds the clip's (possibly retimed) duration.
    pub time: f64,
    /// YUV matrix and range for NV12 frames: BT.601 instead of BT.709, full instead of limited range.
    pub bt601: bool,
    pub full_range: bool,
}

pub struct VideoSource {
    rx: Receiver<Frame>,
    current: Option<Frame>,
    pending: Option<Frame>,
    pub info: String,
    pub size: (u32, u32),
    pub has_alpha: bool,
    /// True only after the first frame arrived on an accelerated path. The
    /// adapter's capabilities alone do not say how this clip was decoded.
    pub accelerated: bool,
    pub(super) storage: Storage,
    pub rotation: u8,
    failed: Arc<AtomicBool>,
    /// Times frame_at() needed a newer frame than the decoder had ready.
    pub late: u64,
    /// Clock time of the first frame_at(): the video's time zero. Frame times count from the start
    /// of the file, the clock from the start of the core.
    epoch: Option<f64>,
    /// Length in clock seconds (retimed), when the file says.
    duration: Option<f64>,
    /// Clock time the last frame of a video that plays once came up.
    ended_at: Option<f64>,
    /// A live picture (the speaker's laptop): a draw without a new frame is not late.
    live: bool,
    thread: JoinHandle<()>,
}

#[derive(Clone, Copy)]
pub(super) enum Storage {
    Nv12,
    Rgba,
    Gpu,
    Bc3,
}

struct Opened {
    rx: Receiver<Frame>,
    accelerated: bool,
    rotation: u8,
    info: String,
    size: (u32, u32),
    storage: Storage,
    duration: Option<f64>,
}

/// Source times, before the output clock's retiming. The out point is exclusive.
#[derive(Clone, Copy, Default)]
pub struct Clip {
    pub start_ms: u32,
    pub end_ms: Option<u32>,
    pub looping: bool,
}

pub const RANGE_ERROR: &str = "The selected range is outside the video.";

struct Timeline {
    origin: Option<f64>,
    start: f64,
    end: Option<f64>,
    length: Option<f64>,
    rotation: u8,
}

impl Timeline {
    fn new(input: &ff::format::context::Input, stream: &ff::Stream, clip: Clip) -> Result<Self, String> {
        let time_base = f64::from(stream.time_base());
        let origin = (stream.start_time() != ff::ffi::AV_NOPTS_VALUE).then(|| stream.start_time() as f64 * time_base);
        let length = (stream.duration() > 0).then(|| stream.duration() as f64 * time_base)
            .or_else(|| (input.duration() > 0).then(|| input.duration() as f64 / f64::from(ff::ffi::AV_TIME_BASE)));
        let start = f64::from(clip.start_ms) / 1000.0;
        let end = clip.end_ms.map(|v| f64::from(v) / 1000.0);
        if end.is_some_and(|t| t <= start) || length.is_some_and(|d| start >= d || end.is_some_and(|t| t > d + 0.001)) {
            return Err(RANGE_ERROR.into());
        }
        // Phone cameras often store a landscape raster with a display matrix.
        let rotation = stream.side_data().find_map(|data| {
            if data.kind() != ff::codec::packet::side_data::Type::DisplayMatrix { return None; }
            let mut matrix = [0i32; 9];
            bytemuck::bytes_of_mut(&mut matrix).copy_from_slice(data.data().get(..36)?);
            // SAFETY: the matrix is aligned and contains the nine i32 values FFmpeg expects.
            let degrees = unsafe { ff::ffi::av_display_rotation_get(matrix.as_ptr()) };
            Some(((-degrees / 90.0).round() as i32).rem_euclid(4) as u8)
        }).unwrap_or(0);
        Ok(Self { origin, start, end, length, rotation })
    }

    fn seek(&self, input: &mut ff::format::context::Input) -> Result<(), String> {
        let at = ((self.origin.unwrap_or_default() + self.start) * 1e6).floor() as i64;
        input.seek(at, ..at).map_err(err("seek"))
    }

    fn duration(&self) -> Option<f64> {
        self.end.or(self.length).map(|t| t - self.start)
    }

    fn past_end(&self, time: f64) -> bool {
        self.end.is_some_and(|t| time + 1e-6 >= t)
    }
}

pub struct Poster {
    pub frames: Vec<Vec<u8>>,
    pub duration: Option<f64>,
    pub width: u32,
    pub height: u32,
    pub codec: String,
    pub has_audio_track: bool,
}

/// A decoder left open after a one-second trim interval. The interval that
/// starts where it ended continues here. Seeking back to the keyframe for
/// every interval costs more than a second late in a long GOP.
pub struct Motion {
    path: std::path::PathBuf,
    next_ms: u32,
    input: ff::format::context::Input,
    decoder: ff::decoder::Video,
    origin: Option<f64>,
    seen: usize,
    /// The frame that ended the last interval opens the next one.
    carry: Option<ff::util::frame::video::Video>,
}

/// One still or a short silent sequence. Decode one stream on the caller's worker.
pub fn poster(path: &Path, motion: bool, clip: Clip) -> Result<Poster, String> {
    poster_with(&mut None, path, motion, clip)
}

/// `poster` that keeps the decoder of a trim interval in `keep` for the next interval.
pub fn poster_with(keep: &mut Option<Motion>, path: &Path, motion: bool, clip: Clip) -> Result<Poster, String> {
    // A trim request describes a short, finite interval. Sample on its own
    // clock so seeking to a keyframe well before the clip cannot consume the
    // frame budget, and adjacent intervals do not accumulate rounding drift.
    let trim_ms = clip.end_ms.and_then(|end| end.checked_sub(clip.start_ms))
        .filter(|ms| motion && (1..=1000).contains(ms));
    // Other requests on the same worker leave a kept decoder for the next interval.
    let resumed = trim_ms.and_then(|_| keep.take()).filter(|kept| kept.next_ms == clip.start_ms && kept.path == path);
    let continues = resumed.is_some();
    let (mut input, resumed) = match resumed {
        Some(Motion { input, decoder, origin, seen, carry, .. }) => (input, Some((decoder, origin, seen, carry))),
        None => {
            if !path.is_file() { return Err("The local file is unavailable.".into()); }
            ff::init().map_err(err("ffmpeg init"))?;
            (ff::format::input(path).map_err(err("open"))?, None)
        }
    };
    let has_audio_track = input.streams().best(ff::media::Type::Audio).is_some();
    let stream = input.streams().best(ff::media::Type::Video).ok_or("no video stream")?;
    let timeline = Timeline::new(&input, &stream, clip)?;
    let index = stream.index();
    let time_base = f64::from(stream.time_base());
    let frame_rate = f64::from(stream.avg_frame_rate());
    let (mut decoder, mut origin, mut seen, carry) = match resumed {
        Some(state) => state,
        None => {
            let mut context = ff::codec::context::Context::from_parameters(stream.parameters()).map_err(err("codec"))?;
            // A moving preview must decode one second within one second. A
            // 4K HEVC phone video needs more than one core for that.
            let count = if motion { std::thread::available_parallelism().map_or(4, |n| n.get().min(4)) } else { 1 };
            context.set_threading(ff::codec::threading::Config { kind: ff::codec::threading::Type::Frame, count, ..Default::default() });
            let decoder = context.decoder().video().map_err(err("decoder"))?;
            if timeline.start > 0.0 { timeline.seek(&mut input)?; }
            (decoder, timeline.origin, 0, None)
        }
    };
    let mut frame = ff::util::frame::video::Video::empty();
    let codec = decoder.codec().map(|c| c.name().to_owned()).unwrap_or_default();
    let mut images = Vec::new();
    let mut next = 0.;
    let count = trim_ms.map_or(if motion { 14 } else { 1 }, |ms| (ms * 12).div_ceil(1000) as usize);
    let period = trim_ms.map(|ms| f64::from(ms) / 1000. / count as f64);
    let frame_duration = 1. / if frame_rate.is_finite() && frame_rate > 0. { frame_rate } else { 30. };
    let mut decoded = 0;
    let mut past_end = false;
    let mut take = |frame: &ff::util::frame::video::Video| -> Result<bool, String> {
        let clock = frame.timestamp().map(|pts| pts as f64 * time_base).filter(|t| t.is_finite())
            .unwrap_or(seen as f64 / if frame_rate.is_finite() && frame_rate > 0. { frame_rate } else { 30. });
        let time = clock - *origin.get_or_insert(clock);
        if timeline.past_end(time) { past_end = true; return Ok(true); }
        seen += 1;
        if time + frame_duration <= timeline.start + 1e-6 { return Ok(false); }
        let elapsed = time - timeline.start;
        decoded += 1;
        if let Some(period) = period {
            // The source may have fewer frames than the preview. Hold the
            // displayed frame for its sample slots without decoding twice.
            let until = elapsed + frame_duration - 1e-6;
            if images.len() as f64 * period < until {
                let jpeg = preview_jpeg(frame, timeline.rotation, 576.)?;
                let slots = (until / period).ceil() as usize;
                images.resize(slots.min(count), jpeg);
            }
        } else if elapsed >= next || images.is_empty() {
            images.push(preview_jpeg(frame, timeline.rotation, if motion { 360. } else { 576. })?);
            next = elapsed.max(next) + 0.15;
        }
        Ok(images.len() >= count || decoded >= 144 || elapsed >= 2.35)
    };
    let mut done = match &carry { Some(first) => take(first)?, None => false };
    let carried = done;
    let mut step = |decoder: &mut ff::decoder::Video| -> Result<bool, String> {
        while decoder.receive_frame(&mut frame).is_ok() {
            if take(&frame)? { return Ok(true); }
        }
        Ok(false)
    };
    // A kept decoder can still hold frames. Take them before the next packet.
    if !done { done = step(&mut decoder)?; }
    // Seek starts at a keyframe. Interleaved AAC packets must not spend
    // the decoder budget before a late trim point in a long GOP is reached.
    // Bound both demux work and actual video packets on this shared worker.
    if !done {
        for (_, packet) in input.packets().take(4096).filter(|(stream, _)| stream.index() == index).take(600) {
            decoder.send_packet(&packet).map_err(err("packet"))?;
            done = step(&mut decoder)?;
            if done { break; }
        }
    }
    if !done {
        decoder.send_eof().map_err(err("end of video"))?;
        step(&mut decoder)?;
    }
    if images.is_empty() {
        // A frame held longer than the interval was shown by the last one. Seek again.
        if continues { return poster_with(keep, path, motion, clip); }
        return Err("video has no preview frames".into());
    }
    let (width, height) = if timeline.rotation % 2 == 1 {
        (decoder.height(), decoder.width())
    } else {
        (decoder.width(), decoder.height())
    };
    if let (true, Some(_), Some(next_ms)) = (done, trim_ms, clip.end_ms) {
        let carry = if !past_end { None } else if carried { carry } else { Some(frame.clone()) };
        *keep = Some(Motion { path: path.to_owned(), next_ms, input, decoder, origin, seen, carry });
    }
    Ok(Poster { frames: images, duration: timeline.length, width, height, codec, has_audio_track })
}

fn preview_jpeg(frame: &ff::util::frame::video::Video, rotation: u8, max_edge: f64) -> Result<Vec<u8>, String> {
    let (w, h) = (frame.width(), frame.height());
    let scale = (max_edge / f64::from(w.max(h))).min(1.0);
    let (width, height) = ((f64::from(w) * scale).round().max(1.0) as u32, (f64::from(h) * scale).round().max(1.0) as u32);
    let mut scaler = ff::software::scaling::Context::get(
        frame.format(), w, h, ff::format::Pixel::RGB24, width, height, ff::software::scaling::Flags::BILINEAR,
    ).map_err(err("scale"))?;
    let mut out = ff::util::frame::video::Video::empty();
    scaler.run(frame, &mut out).map_err(err("convert frame"))?;
    let pixels: Vec<u8> = out.data(0).chunks(out.stride(0)).take(height as usize).flat_map(|line| &line[..width as usize * 3]).copied().collect();
    let picture = image::RgbImage::from_raw(width, height, pixels).ok_or("invalid video preview")?;
    let picture = match rotation {
        1 => image::imageops::rotate90(&picture),
        2 => image::imageops::rotate180(&picture),
        3 => image::imageops::rotate270(&picture),
        _ => picture,
    };
    let mut jpeg = Vec::new();
    image::codecs::jpeg::JpegEncoder::new_with_quality(&mut jpeg, 76)
        .encode_image(&picture).map_err(|e| e.to_string())?;
    Ok(jpeg)
}

/// Runs a decoder's work, so that a panic over one broken file fails that file and keeps the worker.
pub fn guarded<T>(work: impl FnOnce() -> Result<T, String>) -> Result<T, String> {
    std::panic::catch_unwind(std::panic::AssertUnwindSafe(work))
        .unwrap_or_else(|_| Err("the decoder stopped on this file".into()))
}

impl VideoSource {
    /// `output_fps` is the output's frame rate; media at the matching integer rate (30 for 29.97,
    /// 60 for 59.94, 24 for 23.976) plays 0.1 % slower so every frame is shown exactly once.
    /// With `hw`, try hardware decode for H.264 and BC3 for compatible Hap Alpha files.
    /// Open a looping background on a worker. Wait for the first displayable frame.
    pub fn open(path: &Path, output_fps: f64, hw: Option<HwVideo>) -> Result<Self, String> {
        Self::open_with(path, output_fps, hw, true)
    }

    /// `looping` false plays the file once and then holds its last frame.
    pub fn open_with(
        path: &Path,
        output_fps: f64,
        hw: Option<HwVideo>,
        looping: bool,
    ) -> Result<Self, String> {
        Self::open_clip(path, output_fps, hw, Clip { looping, ..Default::default() })
    }

    pub fn open_clip(path: &Path, output_fps: f64, hw: Option<HwVideo>, clip: Clip) -> Result<Self, String> {
        ff::init().map_err(|e| format!("ffmpeg init: {e}"))?;
        let failed = Arc::new(AtomicBool::new(false));
        let failure = failed.clone();
        let (ready_tx, ready_rx) = sync_channel(1);
        let path = path.to_owned();
        let thread = std::thread::Builder::new()
            .name("video-decode".into())
            .spawn(move || {
                if let Err(e) = guarded(|| decode_loop(&path, output_fps, hw, clip, true, &ready_tx)) {
                    failure.store(true, Ordering::Release);
                    let _ = ready_tx.try_send(Err(e));
                }
            })
            .map_err(|e| e.to_string())?;
        let opened = match ready_rx.recv().unwrap_or_else(|_| Err("decoder thread ended".into())) {
            Ok(opened) => opened,
            Err(error) => {
                let _ = thread.join();
                return Err(error);
            }
        };
        Ok(Self {
            rx: opened.rx,
            current: None,
            pending: None,
            info: opened.info,
            accelerated: opened.accelerated,
            size: opened.size,
            has_alpha: matches!(opened.storage, Storage::Rgba | Storage::Bc3),
            storage: opened.storage,
            rotation: opened.rotation,
            failed,
            late: 0,
            epoch: None,
            duration: opened.duration,
            ended_at: None,
            live: false,
            thread,
        })
    }

    /// A live picture fed by another thread (the speaker's laptop), always `size` NV12. Its frames
    /// carry time 0, so each draw shows the newest one that arrived.
    pub fn live(rx: Receiver<Frame>, size: (u32, u32), info: String) -> Self {
        Self {
            rx,
            current: None,
            pending: None,
            info,
            size,
            has_alpha: false,
            accelerated: false,
            storage: Storage::Nv12,
            rotation: 0,
            failed: Arc::new(AtomicBool::new(false)),
            late: 0,
            epoch: None,
            duration: None,
            ended_at: None,
            live: true,
            thread: std::thread::spawn(|| {}),
        }
    }

    /// Disconnect the frame queue so the decoder can stop. The caller can join off the frame path.
    pub fn retire(self) -> JoinHandle<()> {
        let Self { rx, thread, .. } = self;
        drop(rx);
        thread
    }

    /// Clock time the first frame was shown (set by the first frame_at). A media file's sound
    /// starts at this instant (audio::Engine::start), so both share one time zero.
    pub fn epoch(&self) -> Option<f64> {
        self.epoch
    }

    pub fn failed(&self) -> bool {
        self.failed.load(Ordering::Acquire)
    }

    /// When a video that plays once ends, in clock seconds: when its last frame came up, or while it
    /// plays, its start plus its length. None before it is shown or when its length is unknown.
    pub fn end(&self) -> Option<f64> {
        if self.failed() { return None; }
        self.epoch.zip(self.duration).map(|(e, d)| e + d).or(self.ended_at)
    }

    /// Alive as long as this source is: the thread that feeds it can stop when nobody looks.
    pub fn in_use(&self) -> std::sync::Weak<AtomicBool> {
        Arc::downgrade(&self.failed)
    }

    /// A live picture: every draw takes the newest frame, also before it is on air (the Next monitor).
    pub fn is_live(&self) -> bool {
        self.live
    }

    /// Its first frame is decoded (shown or waiting to be).
    pub fn has_frame(&self) -> bool {
        self.current.is_some()
    }

    /// The frame to show at `time` seconds, or None when it is the same frame as last call.
    /// Before the video is first shown: its first frame, without starting its clock, so a slide
    /// that is about to go live has a picture ready and still plays from the beginning.
    pub fn prime(&mut self) -> Option<&Frame> {
        if self.current.is_some() {
            return None;
        }
        self.current = Some(self.rx.try_recv().ok()?);
        self.current.as_ref()
    }

    pub fn frame_at(&mut self, time: f64) -> Option<&Frame> {
        let clock = time;
        // without an epoch a video opened at clock time 500 s took every frame since 0 as overdue
        // and fast-forwarded until it caught up, about a minute
        let time = time - *self.epoch.get_or_insert(time);
        let mut changed = false;
        loop {
            let next = match self.pending.take() {
                Some(f) => f,
                None => match self.rx.try_recv() {
                    Ok(f) => f,
                    Err(std::sync::mpsc::TryRecvError::Disconnected) => {
                        self.ended_at.get_or_insert(clock);
                        break; // played once: hold
                    }
                    Err(_) => {
                        // Decoder is behind: keep showing the current frame.
                        if !self.live && self
                            .current
                            .as_ref()
                            .is_some_and(|c| time >= c.time + 1.0 / 20.0)
                        {
                            self.late += 1;
                        }
                        break;
                    }
                },
            };
            // 1 us of slack: clock deadlines are floored to whole ns and frame times carry f64
            // rounding, so without it 2 of every 3 frames of 29.97 (and retimed 30) media came one
            // tick late: one frame doubled and the next never shown.
            if next.time > time + 1e-6 && self.current.is_some() {
                self.pending = Some(next);
                break;
            }
            self.current = Some(next);
            changed = true;
        }
        if changed { self.current.as_ref() } else { None }
    }
}

/// Playback speed factor (as a stretch of media time) that lets every frame show once when media and
/// output belong to different rate families: integer-rate media into an NTSC output (30 into 29.97,
/// 60 or 30 into 59.94, 24 into 23.976) plays 1000/1001 slower; NTSC media into an integer output
/// plays 1000/1001 faster. Rates of the same family, or unrelated ones (25), play as they are.
fn retime(media_fps: f64, output_fps: f64) -> f64 {
    let is_integer = |f: f64| (f - f.round()).abs() < 0.01;
    let related = |a: f64, b: f64| {
        let r = a / b;
        [r, 1.0 / r]
            .iter()
            .any(|x| (x - x.round()).abs() < 0.002 && x.round() >= 1.0)
    };
    match (is_integer(media_fps), is_integer(output_fps)) {
        (true, false) if related(media_fps, output_fps * 1001.0 / 1000.0) => 1001.0 / 1000.0,
        (false, true) if related(media_fps * 1001.0 / 1000.0, output_fps) => 1000.0 / 1001.0,
        _ => 1.0,
    }
}

fn decode_loop(
    path: &Path,
    output_fps: f64,
    hw: Option<HwVideo>,
    clip: Clip,
    try_hevc: bool,
    ready: &SyncSender<Result<Opened, String>>,
) -> Result<(), String> {
    let input = ff::format::input(path).map_err(err("open"))?;
    let stream = input
        .streams()
        .best(ff::media::Type::Video)
        .ok_or("no video stream")?;
    let index = stream.index();
    let time_base = stream.time_base();
    let rate = stream.avg_frame_rate();
    let media_fps = if rate.numerator() > 0 {
        f64::from(rate)
    } else {
        30.0
    };
    let stretch = retime(media_fps, output_fps);
    let timeline = Timeline::new(&input, &stream, clip)?;
    let params = stream.parameters();
    // Vulkan Video returns NV12. Skip initialization for known incompatible
    // source formats and keep the first-frame fallback for errors discovered later.
    // SAFETY: parameters belong to the open input and are read only here.
    let format = unsafe { (*params.as_ptr()).format };
    let h264 = params.id() == ff::codec::Id::H264
        && [
            ff::ffi::AVPixelFormat::AV_PIX_FMT_YUV420P as i32,
            ff::ffi::AVPixelFormat::AV_PIX_FMT_YUVJ420P as i32,
            ff::ffi::AVPixelFormat::AV_PIX_FMT_NV12 as i32,
        ]
        .contains(&format);
    let hap = params.id() == ff::codec::Id::HAP
        && hw.as_ref().is_some_and(|h| {
            let max = h.device.limits().max_texture_dimension_2d;
            let p = unsafe { &*params.as_ptr() };
            let (w, hgt) = (p.width as u32, p.height as u32);
            p.codec_tag == u32::from_le_bytes(*b"Hap5")
                && h.device
                    .features()
                    .contains(wgpu::Features::TEXTURE_COMPRESSION_BC)
                && (4..=max).contains(&w)
                && (4..=max).contains(&hgt)
                && w.is_multiple_of(4)
                && hgt.is_multiple_of(4)
                && u64::from(w) * u64::from(hgt) <= 4096 * 2304
        });
    if let Some(hw) = hw
        && (hap || h264)
    {
        let (extradata, size) = unsafe {
            let p = params.as_ptr();
            (
                if (*p).extradata_size > 0 && !(*p).extradata.is_null() {
                    std::slice::from_raw_parts((*p).extradata, (*p).extradata_size as usize).to_vec()
                } else {
                    Vec::new()
                },
                ((*p).width as u32, (*p).height as u32),
            )
        };
        let opened = Arc::new(AtomicBool::new(false));
        let result = if hap {
            // Only the renderer needs the device for BC3. Keep driver teardown
            // off the packet-reading thread, including during shutdown.
            drop(hw);
            hap_loop(
                input,
                index,
                f64::from(time_base),
                media_fps,
                stretch,
                size,
                clip.looping,
                timeline,
                ready,
                &opened,
            )
        } else {
            hw_loop(
                input,
                index,
                f64::from(time_base),
                media_fps,
                stretch,
                &extradata,
                size,
                hw,
                clip.looping,
                timeline,
                ready,
                &opened,
            )
        };
        return match result {
            Err(error) if !opened.load(Ordering::Acquire) => {
                eprintln!("hardware decode could not open {}: {error}; use software decode", path.display());
                decode_loop(path, output_fps, None, clip, try_hevc, ready)
            }
            result => result,
        };
    }
    let decoder = try_hevc.then(|| ff::decoder::find_by_name("hevc_cuvid")).flatten()
        .filter(|_| params.id() == ff::codec::Id::HEVC)
        .filter(|_| std::env::var_os("MP_HEVC_SOFTWARE").is_none());
    let opened = std::cell::Cell::new(false);
    let decoder = decoder.filter(|_| [ff::ffi::AVPixelFormat::AV_PIX_FMT_YUV420P as i32,
        ff::ffi::AVPixelFormat::AV_PIX_FMT_YUV420P10LE as i32, ff::ffi::AVPixelFormat::AV_PIX_FMT_NV12 as i32,
        ff::ffi::AVPixelFormat::AV_PIX_FMT_P010LE as i32].contains(&format));
    let hardware = decoder.is_some();
    match decode_ffmpeg(input, index, time_base, media_fps, stretch, params, decoder, clip.looping, timeline, ready, &opened) {
        Err(error) if hardware && !opened.get() => {
            eprintln!("HEVC NVDEC could not open {}: {error}; use software decode", path.display());
            decode_loop(path, output_fps, None, clip, false, ready)
        }
        result => result,
    }
}

#[allow(clippy::too_many_arguments)]
fn decode_ffmpeg(
    mut input: ff::format::context::Input, index: usize, time_base: ff::Rational, media_fps: f64, stretch: f64,
    params: ff::codec::Parameters, hardware: Option<ff::Codec>, looping: bool, timeline: Timeline,
    ready: &SyncSender<Result<Opened, String>>, opened: &std::cell::Cell<bool>,
) -> Result<(), String> {
    let mut context = ff::codec::context::Context::from_parameters(params).map_err(err("codec"))?;
    let mut decoder = if let Some(codec) = hardware {
        let mut decoder = context.decoder();
        decoder.set_packet_time_base(time_base);
        decoder.open_as(codec).and_then(|c| c.video()).map_err(err("NVDEC"))?
    } else {
        context.set_threading(ff::codec::threading::Config {
            kind: ff::codec::threading::Type::Frame,
            // Limit the reference frames held by software decoder threads.
            count: std::thread::available_parallelism().map_or(4, |n| n.get().min(4)),
            ..Default::default()
        });
        context.decoder().video().map_err(err("decoder"))?
    };
    let duration = timeline.duration().map(|d| d * stretch);
    let codec_name = decoder.codec().map(|c| c.name().to_owned()).unwrap_or_default();
    let mut scaler = None::<((ff::format::Pixel, u32, u32, bool, bool), ff::software::scaling::Context)>;
    let mut decoded = ff::frame::Video::empty();
    let mut converted = ff::frame::Video::empty();
    let mut sender = None;
    let mut receiver = None;
    let mut loop_start = 0.0; // timeline time where the current pass over the file began
    let frame_duration = 1.0 / media_fps;
    if timeline.start > 0.0 { timeline.seek(&mut input)?; }
    loop {
        let mut first_pts = timeline.origin;
        let mut complete = false;
        let mut emitted = false;
        let mut last = 0.0;
        let mut emit = |decoder: &mut ff::decoder::Video, complete: &mut bool| -> Result<bool, String> {
            loop {
                match decoder.receive_frame(&mut decoded) {
                    Ok(()) => {}
                    Err(ff::Error::Other { errno }) if errno == ff::error::EAGAIN => break,
                    Err(ff::Error::Eof) => break,
                    Err(error) => return Err(err("receive frame")(error)),
                }
                let (width, height) = (decoded.width(), decoded.height());
                let source_format = decoded.format();
                let has_alpha = source_format.descriptor().is_some_and(|d| d.nb_components() == 4);
                let target = if has_alpha { ff::format::Pixel::RGBA } else { ff::format::Pixel::NV12 };
                let pts = decoded.timestamp().unwrap_or(0) as f64 * f64::from(time_base);
                let time = pts - *first_pts.get_or_insert(pts);
                if timeline.past_end(time) {
                    *complete = true;
                    break;
                }
                if time + frame_duration <= timeline.start + 1e-6 { continue; }
                let rel = (time - timeline.start).max(0.0);
                emitted = true;
                last = rel;
                let full_range = decoded.color_range() == ff::color::Range::JPEG
                    || matches!(
                        source_format,
                        ff::format::Pixel::YUVJ420P
                            | ff::format::Pixel::YUVJ422P
                            | ff::format::Pixel::YUVJ444P
                    );
                let bt601 = match decoded.color_space() {
                    ff::color::Space::BT470BG | ff::color::Space::SMPTE170M => true,
                    ff::color::Space::BT709 => false,
                    _ => height < 720, // untagged: the convention players use
                };
                let picture = if source_format == target {
                    &decoded
                } else {
                    // Keep full-range sources (including MJPEG deck transitions) full-range
                    // in NV12. The shader uses the range of the original decoded frame.
                    let key = (source_format, width, height, bt601, full_range);
                    if scaler.as_ref().is_none_or(|(current, _)| *current != key) {
                        let mut context = ff::software::scaling::Context::get(
                            source_format, width, height, target, width, height,
                            ff::software::scaling::Flags::BILINEAR,
                        ).map_err(err("scaler"))?;
                        if has_alpha || full_range {
                            unsafe { set_colorspace(&mut context, bt601, full_range) };
                        }
                        converted = ff::frame::Video::empty();
                        scaler = Some((key, context));
                    }
                    scaler.as_mut().unwrap().1.run(&decoded, &mut converted).map_err(err("convert"))?;
                    &converted
                };
                let w = width as usize;
                let pixels = if has_alpha {
                    Pixels::Rgba(packed(
                        picture.data(0),
                        picture.stride(0),
                        w * 4,
                        height as usize,
                    ))
                } else {
                    Pixels::Nv12 {
                        y: packed(picture.data(0), picture.stride(0), w, height as usize),
                        uv: packed(
                            picture.data(1),
                            picture.stride(1),
                            w,
                            height as usize / 2,
                        ),
                    }
                };
                let frame = Frame {
                    width,
                    height,
                    pixels,
                    time: loop_start + rel * stretch,
                    bt601,
                    full_range,
                };
                // Inspect the actual decoded format, including alpha. Some
                // containers advertise unknown dimensions or pixel format.
                let storage = if has_alpha { Storage::Rgba } else { Storage::Nv12 };
                let tx = sender.get_or_insert_with(|| {
                    let (tx, rx) = sync_channel(queue_depth(width, height, storage));
                    receiver = Some(rx);
                    tx
                });
                if tx.send(frame).is_err() {
                    return Ok(false);
                }
                if !opened.replace(true) {
                    let mode = if hardware.is_some() {
                        "NVDEC"
                    } else {
                        "software decode"
                    };
                    let info = format!(
                        "{codec_name} {width}x{height} {source_format:?} {media_fps:.3} fps, {mode}"
                    );
                    let _ = ready.send(Ok(Opened {
                        rx: receiver.take().expect("first decoded frame"),
                        accelerated: hardware.is_some(),
                        info,
                        size: (width, height),
                        storage,
                        duration,
                        rotation: timeline.rotation,
                    }));
                }
            }
            Ok(true)
        };
        for (s, packet) in input.packets() {
            if s.index() != index {
                continue;
            }
            decoder.send_packet(&packet).map_err(err("send packet"))?;
            if !emit(&mut decoder, &mut complete)? {
                return Ok(()); // renderer dropped the source
            }
            if complete { break; }
        }
        if !complete {
            decoder.send_eof().map_err(err("eof"))?;
            if !emit(&mut decoder, &mut complete)? { return Ok(()); }
        }
        if !emitted {
            return Err("decoder produced no usable frame".into());
        }
        if !looping {
            return Ok(()); // played once: the source holds the last frame
        }
        loop_start += duration.unwrap_or((last + frame_duration) * stretch);
        timeline.seek(&mut input)?;
        decoder.flush();
    }
}

/// Hap Alpha packets are independent frames. Retain the unexpanded BC3 texture
/// in the queue and let the GPU sampler read it, including its alpha channel.
#[allow(clippy::too_many_arguments)]
fn hap_loop(
    mut input: ff::format::context::Input,
    index: usize,
    time_base: f64,
    media_fps: f64,
    stretch: f64,
    size: (u32, u32),
    looping: bool,
    timeline: Timeline,
    ready: &SyncSender<Result<Opened, String>>,
    opened: &AtomicBool,
) -> Result<(), String> {
    let (width, height) = size;
    let (tx, rx) = sync_channel(queue_depth(width, height, Storage::Bc3));
    let mut first = Some(rx);
    let duration = timeline.duration().map(|d| d * stretch);
    if timeline.start > 0.0 {
        timeline.seek(&mut input)?;
    }
    let mut loop_start = 0.0;
    loop {
        let mut origin = timeline.origin;
        let mut last = None;
        for (s, packet) in input.packets() {
            if s.index() != index {
                continue;
            }
            let pts = packet
                .pts()
                .or(packet.dts())
                .ok_or("missing Hap timestamp")? as f64
                * time_base;
            let time = pts - *origin.get_or_insert(pts);
            if timeline.past_end(time) {
                break;
            }
            if time + 1.0 / media_fps <= timeline.start + 1e-6 {
                continue;
            }
            let time = (time - timeline.start).max(0.0);
            let blocks = packet
                .data()
                .and_then(|bytes| hap::blocks(bytes, (width * height) as usize))
                .ok_or("unsupported Hap Alpha packet")?;
            let frame = Frame {
                width,
                height,
                pixels: Pixels::Bc3(blocks),
                time: loop_start + time * stretch,
                bt601: false,
                full_range: false,
            };
            if tx.send(frame).is_err() {
                return Ok(());
            }
            if let Some(rx) = first.take() {
                opened.store(true, Ordering::Release);
                let _ = ready.send(Ok(Opened {
                    rx,
                    accelerated: true,
                    info: format!("Hap Alpha {width}x{height} {media_fps:.3} fps, GPU BC3"),
                    size,
                    storage: Storage::Bc3,
                    duration,
                    rotation: timeline.rotation,
                }));
            }
            last = Some(time);
        }
        let last = last.ok_or("no usable Hap frame")?;
        if !looping {
            return Ok(());
        }
        loop_start += duration.unwrap_or((last + 1.0 / media_fps) * stretch);
        timeline.seek(&mut input)?;
    }
}

/// Hardware path: FFmpeg demuxes, gpu-video decodes H.264 on the GPU through the platform backend.
/// Timestamps travel with each access unit (microseconds on the looping timeline) and come back with
/// the frame. The decoder hands frames to the channel from the feeding thread, so a full queue holds
/// the feed back, just like the software path.
#[allow(clippy::too_many_arguments)]
fn hw_loop(
    mut input: ff::format::context::Input,
    index: usize,
    time_base: f64,
    media_fps: f64,
    stretch: f64,
    extradata: &[u8],
    size: (u32, u32),
    hw: HwVideo,
    looping: bool,
    timeline: Timeline,
    ready: &SyncSender<Result<Opened, String>>,
    opened: &Arc<AtomicBool>,
) -> Result<(), String> {
    use gpu_video::parameters::{ColorRange, ColorSpace};
    use gpu_video::{EncodedInputChunk, VideoDeviceExt};
    let (headers, length_size) = avcc_headers(extradata)?;
    let stopped = Arc::new(AtomicBool::new(false));
    let (frames, rx) = sync_channel(queue_depth(size.0, size.1, Storage::Gpu));
    let stop = stopped.clone();
    let backend = if cfg!(target_os = "macos") { "VideoToolbox" } else { "Vulkan Video" };
    let video = hw
        .device
        .video()
        .map_err(|e| format!("device has no {backend} support: {e}"))?;
    let info = format!(
        "h264 {}x{} {media_fps:.3} fps{}, hardware decode ({backend})",
        size.0,
        size.1,
        if stretch != 1.0 {
            ", retimed 1000/1001 to the output rate"
        } else {
            ""
        }
    );
    if timeline.start > 0.0 { timeline.seek(&mut input)?; }
    let duration = timeline.duration().map(|d| d * stretch);
    let mut first = Some(Opened {
        rx,
        accelerated: true,
        info, size, storage: Storage::Gpu, duration, rotation: timeline.rotation,
    });
    let notify = ready.clone();
    let published = Arc::clone(opened);
    let mut decoder = video
        .create_wgpu_textures_decoder_h264(
            &hw.queue,
            gpu_video::parameters::DecoderParameters::default(),
            move |f| {
                // Preroll and trailing reference frames decode, but must not reach the output.
                let Some(pts) = f.metadata.pts else { return };
                let height = f.data.height();
                let frame = Frame {
                    width: f.data.width(),
                    height,
                    time: pts as f64 / 1e6,
                    bt601: match f.metadata.color_space {
                        ColorSpace::BT601Ntsc | ColorSpace::BT601Pal => true,
                        ColorSpace::BT709 => false,
                        _ => height < 720,
                    },
                    full_range: f.metadata.color_range == ColorRange::Full,
                    pixels: Pixels::Gpu(f.data),
                };
                if frames.send(frame).is_err() {
                    stop.store(true, Ordering::Relaxed);
                } else if let Some(info) = first.take() {
                    // No success until a usable frame is actually in the queue.
                    // A later failure must not restart the clip or its sound.
                    published.store(true, Ordering::Release);
                    let _ = notify.send(Ok(info));
                }
            },
        )
        .map_err(|e| format!("gpu-video decoder: {e}"))?;
    let mut loop_start = 0.0;
    loop {
        let mut first_pts = timeline.origin;
        let mut emitted = false;
        let mut last = 0.0f64;
        for (s, packet) in input.packets() {
            if s.index() != index {
                continue;
            }
            if stopped.load(Ordering::Relaxed) {
                return Ok(()); // renderer dropped the source
            }
            let pts = packet.pts().or(packet.dts()).unwrap_or(0);
            let pts = pts as f64 * time_base;
            let time = pts - *first_pts.get_or_insert(pts);
            // DTS crosses the boundary only after packets that can display before it.
            if let Some(dts) = packet.dts()
                && timeline.past_end(dts as f64 * time_base - first_pts.unwrap()) { break; }
            let keep = time + 1.0 / media_fps > timeline.start + 1e-6 && !timeline.past_end(time);
            let rel = (time - timeline.start).max(0.0);
            emitted |= keep;
            last = last.max(rel);
            let unit = annex_b(
                packet.data().unwrap_or_default(),
                packet.is_key(),
                &headers,
                length_size,
            );
            let micros = ((loop_start + rel * stretch) * 1e6).max(0.0) as u64;
            decoder
                .decode(EncodedInputChunk {
                    data: &unit,
                    pts: keep.then_some(micros),
                })
                .map_err(|e| format!("decode: {e}"))?;
        }
        if !emitted { return Err("decoder produced no usable frame".into()); }
        if !looping || !opened.load(Ordering::Acquire) {
            // A short clip can consist entirely of reorder-buffered frames.
            decoder.flush().map_err(|e| format!("flush: {e}"))?;
            if !opened.load(Ordering::Acquire) {
                return Err("hardware decoder produced no usable frame".into());
            }
            if !looping {
                return Ok(());
            }
        }
        loop_start += duration.unwrap_or((last + 1.0 / media_fps) * stretch);
        timeline.seek(&mut input)?;
    }
}

const START_CODE: [u8; 4] = [0, 0, 0, 1];

/// SPS and PPS from an MP4 avcC record as Annex B, plus the NAL length prefix size of the packets.
fn avcc_headers(avcc: &[u8]) -> Result<(Vec<u8>, usize), String> {
    let bad = || "H.264 without an avcC record (not from MP4/MOV)".to_owned();
    if avcc.len() < 7 || avcc[0] != 1 {
        return Err(bad());
    }
    let length_size = (avcc[4] & 3) as usize + 1;
    let mut headers = Vec::new();
    let mut pos = 5;
    for list in 0..2 {
        // SPS list (count in the low 5 bits) then PPS list, each NAL with a 16-bit length
        let count =
            (*avcc.get(pos).ok_or_else(bad)? & if list == 0 { 0x1f } else { 0xff }) as usize;
        pos += 1;
        for _ in 0..count {
            let len = u16::from_be_bytes([
                *avcc.get(pos).ok_or_else(bad)?,
                *avcc.get(pos + 1).ok_or_else(bad)?,
            ]) as usize;
            let nal = avcc.get(pos + 2..pos + 2 + len).ok_or_else(bad)?;
            headers.extend_from_slice(&START_CODE);
            headers.extend_from_slice(nal);
            pos += 2 + len;
        }
    }
    Ok((headers, length_size))
}

/// One MP4 packet (length-prefixed NAL units) as an Annex B access unit; keyframes get SPS/PPS
/// first so decoding can start (and loop back) at any keyframe.
fn annex_b(data: &[u8], key: bool, headers: &[u8], length_size: usize) -> Vec<u8> {
    let mut unit = if key {
        headers.to_vec()
    } else {
        Vec::with_capacity(data.len() + 16)
    };
    let mut p = 0;
    while p + length_size <= data.len() {
        let len = data[p..p + length_size]
            .iter()
            .fold(0usize, |n, b| n << 8 | *b as usize);
        p += length_size;
        unit.extend_from_slice(&START_CODE);
        unit.extend_from_slice(&data[p..(p + len).min(data.len())]);
        p += len;
    }
    unit
}

/// Tells swscale which YUV matrix and range the source uses (it assumes BT.601 limited otherwise).
unsafe fn set_colorspace(
    scaler: &mut ff::software::scaling::Context,
    bt601: bool,
    full_range: bool,
) {
    use ff::ffi::*;
    let cs = if bt601 { SWS_CS_ITU601 } else { SWS_CS_ITU709 };
    unsafe {
        let table = sws_getCoefficients(cs as i32);
        sws_setColorspaceDetails(
            scaler.as_mut_ptr(),
            table,
            full_range as i32,
            table,
            1,
            0,
            1 << 16,
            1 << 16,
        );
    }
}

fn err(what: &'static str) -> impl Fn(ff::Error) -> String {
    move |e| format!("{what}: {e}")
}

/// Copies `rows` rows of `row_bytes` out of a plane with padding at the end of each row.
fn packed(data: &[u8], stride: usize, row_bytes: usize, rows: usize) -> Vec<u8> {
    let mut out = Vec::with_capacity(row_bytes * rows);
    for r in 0..rows {
        out.extend_from_slice(&data[r * stride..r * stride + row_bytes]);
    }
    out
}

#[cfg(test)]
mod tests {
    #[test]
    fn decode_queues_follow_the_actual_surface_size() {
        use super::{queue_depth, Storage::*};
        assert_eq!(queue_depth(1920, 1080, Gpu), 8);
        assert_eq!(queue_depth(1920, 1080, Nv12), 8);
        assert_eq!(queue_depth(3840, 2160, Gpu), 4);
        assert_eq!(queue_depth(3840, 2160, Nv12), 4);
        assert_eq!(queue_depth(3840, 2160, Bc3), 6);
        assert_eq!(queue_depth(3840, 2160, Rgba), 2);
        assert_eq!(queue_depth(u32::MAX, u32::MAX, Rgba), 2);
    }
    #[test]
    fn a_panic_over_one_file_is_an_error_and_the_worker_goes_on() {
        let worker = std::thread::spawn(|| (super::guarded::<()>(|| panic!("broken file")), super::guarded(|| Ok(1))));
        let (broken, next) = worker.join().unwrap();
        assert!(broken.is_err());
        assert_eq!(next, Ok(1));
    }

    // A background opened mid-service must start at its first frame, not fast-forward to the clock.
    #[test]
    fn a_video_opened_late_starts_at_its_beginning() {
        let Some(dir) = std::env::var_os("MYPRESENTER_TEST_MEDIA") else {
            return; // no folder with test clips here
        };
        let path = std::path::Path::new(&dir).join("gradient-30fps.mp4");
        let mut v = super::VideoSource::open(&path, 30.0, None).expect("open clip");
        v.frame_at(500.0); // first use at clock 500 s
        std::thread::sleep(std::time::Duration::from_millis(400)); // let the decoder fill its queue
        v.frame_at(500.1);
        let shown = v.current.as_ref().expect("a frame").time;
        assert!(
            (0.1 - 1.0 / 30.0..=0.1 + 1e-6).contains(&shown),
            "showed media time {shown}"
        );
    }

    // The trim preview asks for one second at a time. A kept decoder must show the
    // frames a fresh seek shows, and a still request between intervals must not drop it.
    #[test]
    fn a_kept_trim_decoder_shows_the_frames_of_a_fresh_seek() {
        let path = std::path::Path::new(concat!(env!("CARGO_MANIFEST_DIR"), "/../marketing/assets/demo/atur-pemutaran.mp4"));
        if !path.exists() { return; }
        let clip = |start: u32| super::Clip { start_ms: start, end_ms: Some(start + 1000), looping: false };
        let mut keep = None;
        for start in [2000, 3000, 4000] {
            let kept = super::poster_with(&mut keep, path, true, clip(start)).unwrap();
            assert_eq!(kept.frames, super::poster(path, true, clip(start)).unwrap().frames, "interval at {start} ms");
            super::poster_with(&mut keep, path, false, super::Clip::default()).unwrap();
            assert!(keep.as_ref().is_some_and(|kept| kept.next_ms == start + 1000));
        }
    }

    // Retiming decides whether every frame of a background is shown; one check per case that matters.
    #[test]
    fn retime_across_rate_families() {
        let (ntsc30, ntsc60) = (30000.0 / 1001.0, 60000.0 / 1001.0);
        let (slower, faster) = (1001.0 / 1000.0, 1000.0 / 1001.0);
        assert_eq!(super::retime(30.0, ntsc30), slower);
        assert_eq!(super::retime(60.0, ntsc60), slower);
        assert_eq!(super::retime(30.0, ntsc60), slower); // each frame twice, still none dropped
        assert_eq!(super::retime(60.0, ntsc30), slower); // every other frame, evenly
        assert_eq!(super::retime(ntsc30, 30.0), faster);
        assert_eq!(super::retime(ntsc30, 60.0), faster);
        assert_eq!(super::retime(ntsc30, ntsc30), 1.0); // same family
        assert_eq!(super::retime(30.0, 60.0), 1.0);
        assert_eq!(super::retime(25.0, ntsc30), 1.0); // unrelated rates
    }
}
