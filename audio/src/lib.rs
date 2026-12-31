//! Audio for myPresenter: media audio decoded with FFmpeg, mixed on the master frame clock and sent
//! to NDI screens, audio devices and WAV files.
//!
//! The program timeline runs at 48 kHz on the frame clock: program sample k is due k / 48000 s after
//! the clock started, exactly like video frame n is due n * den / num s after it. The core calls
//! [`Engine::render`] once per frame; it mixes every playing source up to the end of that frame and
//! leaves one planar block per output. NDI screens send that block with the frame's video, so NDI
//! needs no resampling at all; device outputs push it into a [`device::DeviceOut`], which follows
//! the device's own crystal with an adaptive resampler; [`wav::Wav`] writes it to a file.

pub mod device;
#[cfg(target_os = "macos")]
mod core_audio;
pub mod source;
#[cfg(windows)]
mod wasapi;
pub mod wav;

pub use source::Source;

/// Program sample rate: what NDI, vMix and the church's audio interface run at.
pub const RATE: u32 = 48_000;

/// Playback speed as media-time stretch, the same rule the video decoder uses
/// (renderer/src/video.rs `retime`, kept identical so pictures and sound stretch alike): integer-rate
/// media into an NTSC output plays 1001/1000 slower, NTSC media into an integer output 1000/1001
/// faster, everything else as it is. Returned as an exact ratio for the resampler.
pub fn retime(media_fps: f64, output_fps: f64) -> (u32, u32) {
    let is_integer = |f: f64| (f - f.round()).abs() < 0.01;
    let related = |a: f64, b: f64| {
        let r = a / b;
        [r, 1.0 / r]
            .iter()
            .any(|x| (x - x.round()).abs() < 0.002 && x.round() >= 1.0)
    };
    match (is_integer(media_fps), is_integer(output_fps)) {
        (true, false) if related(media_fps, output_fps * 1001.0 / 1000.0) => (1001, 1000),
        (false, true) if related(media_fps * 1001.0 / 1000.0, output_fps) => (1000, 1001),
        _ => (1, 1),
    }
}

/// Where a source's channels go: (source channel, output channel) pairs, 0-based, each with the
/// route's gain. An empty map means the default: mono to both channels, stereo straight across.
#[derive(Clone, Debug)]
pub struct Route {
    pub output: usize,
    pub gain: f32,
    pub map: Vec<(usize, usize)>,
}

/// Mono to both channels, stereo straight across.
fn default_map(channels: usize) -> Vec<(usize, usize)> {
    if channels == 1 {
        vec![(0, 0), (0, 1)]
    } else {
        vec![(0, 0), (1, 1)]
    }
}

impl Route {
    pub fn to(output: usize) -> Self {
        Route {
            output,
            gain: 1.0,
            map: Vec::new(),
        }
    }
}

/// A gain that moves to its target linearly over one block, so changes never click.
#[derive(Clone, Copy)]
struct Ramp {
    now: f32,
    target: f32,
}

impl Ramp {
    fn new(g: f32) -> Self {
        Ramp { now: g, target: g }
    }
    /// Gain at sample `i` of a block of `len`, then call `done` after the block.
    fn at(&self, i: usize, len: usize) -> f32 {
        self.now + (self.target - self.now) * (i + 1) as f32 / len as f32
    }
    fn done(&mut self) {
        self.now = self.target;
    }
}

struct Output {
    channels: usize,
    gain: f32,
    mute: bool,
    ramp: Ramp,
    /// Planar: channel c is block[c * len..(c + 1) * len].
    block: Vec<f32>,
    len: usize,
    peak: Vec<f32>,
}

/// What a source does when its fade ends.
#[derive(Clone, Copy, PartialEq)]
enum Then {
    Keep,
    /// Removed.
    Stop,
    /// Holds its place (see [`Engine::pause`]).
    Pause,
}

/// A linear level change on the program timeline, applied per sample.
struct Fade {
    from: f32,
    to: f32,
    start: u64,
    samples: u64,
    then: Then,
}

struct Playing {
    id: u64,
    source: Source,
    /// Program sample where media time zero plays; None while armed.
    start: Option<u64>,
    /// Source frames taken so far (played or skipped).
    taken: u64,
    gain: f32,
    mute: bool,
    fade: Option<Fade>,
    /// Gain and mute changes, spread over one block.
    ramp: Ramp,
    routes: Vec<Route>,
    /// Not read: it keeps its place until resumed.
    paused: bool,
    /// Program samples to fade out before the source ends.
    edge: u64,
}

impl Playing {
    /// Recompute the tail from the media start because a pause moves it.
    /// Keep it separate from a pause, resume or stop on the program clock.
    fn tail(&self, end: u64) -> Option<u64> {
        if self.edge == 0 { return None; }
        let last = self.start? + (self.source.duration? * self.source.stretch() * RATE as f64) as u64;
        (last.saturating_sub(self.edge) < end).then_some(last)
    }

    fn level_at(&self, at: u64, tail: Option<u64>) -> f32 {
        let level = self.fade_at(at);
        tail.map_or(level, |last| level.min(last.saturating_sub(at) as f32 / self.edge as f32))
    }

    /// The fade's level at program sample `at` (1 without a fade).
    fn fade_at(&self, at: u64) -> f32 {
        self.fade.as_ref().map_or(1.0, |f| {
            if f.samples == 0 {
                return f.to;
            }
            let p = (at.saturating_sub(f.start) as f32 / f.samples as f32).min(1.0);
            f.from + (f.to - f.from) * p
        })
    }

    fn fade_done(&self, end: u64, then: Then) -> bool {
        self.fade
            .as_ref()
            .is_some_and(|f| f.then == then && end >= f.start + f.samples)
    }
}

/// What a playing source reports to the UI.
pub struct Status {
    pub id: u64,
    pub info: String,
    /// Seconds of media played so far.
    pub media_time: f64,
    /// Length of the file in media seconds, when known.
    pub duration: Option<f64>,
    /// Program samples that had to be played as silence because the decoder was behind.
    pub late: u64,
    /// Why decoding stopped early (a damaged file); the source then ends where the damage starts.
    pub error: Option<String>,
}

/// The mixer on the program timeline.
pub struct Engine {
    num: u64,
    den: u64,
    /// The rate in force from frame `base` on, whose first sample is `base_sample`.
    base: u64,
    base_sample: u64,
    pos: u64,
    /// First program sample of the last rendered block.
    block_start: u64,
    outputs: Vec<Output>,
    playing: Vec<Playing>,
    next_id: u64,
    scratch: Vec<f32>,
}

impl Engine {
    /// `rate` is the master clock's frame rate as (num, den), e.g. (30000, 1001).
    pub fn new(rate: (u64, u64)) -> Self {
        Engine {
            num: rate.0,
            den: rate.1,
            base: 0,
            base_sample: 0,
            pos: 0,
            block_start: 0,
            outputs: Vec::new(),
            playing: Vec::new(),
            next_id: 1,
            scratch: Vec::new(),
        }
    }

    /// Program samples due before frame `n` starts: exact integer arithmetic, so 29.97 runs the
    /// 1602/1601/1602/1601/1602 cadence (8008 samples per 5 frames) forever without drift.
    pub fn samples_before(&self, n: u64) -> u64 {
        let k = n.saturating_sub(self.base) as u128;
        self.base_sample + (k * RATE as u128 * self.den as u128 / self.num as u128) as u64
    }

    /// The master clock runs at `rate` from frame `from` on (FrameClock::retime): the timeline goes
    /// on without a gap or a repeated sample.
    pub fn set_rate(&mut self, rate: (u64, u64), from: u64) {
        self.base_sample = self.samples_before(from);
        self.base = from;
        (self.num, self.den) = rate;
    }

    /// Every playing sound goes to `routes` from now on (outputs added or taken away while it plays).
    pub fn reroute(&mut self, routes: &[Route]) {
        let outputs = self.outputs.len();
        for p in &mut self.playing {
            let channels = p.source.channels;
            p.routes = routes
                .iter()
                .filter(|r| r.output < outputs)
                .cloned()
                .map(|mut r| {
                    if r.map.is_empty() {
                        r.map = default_map(channels);
                    }
                    r
                })
                .collect();
        }
    }

    /// Next program sample to render.
    pub fn position(&self) -> u64 {
        self.pos
    }

    pub fn add_output(&mut self, channels: usize) -> usize {
        self.outputs.push(Output {
            channels,
            gain: 1.0,
            mute: false,
            ramp: Ramp::new(1.0),
            block: Vec::new(),
            len: 0,
            peak: vec![0.0; channels],
        });
        self.outputs.len() - 1
    }

    pub fn set_output(&mut self, output: usize, gain: f32, mute: bool) {
        let o = &mut self.outputs[output];
        (o.gain, o.mute) = (gain, mute);
    }

    /// Plays `source` with media time zero at `at` seconds on the frame clock. A start in the past
    /// skips the part that should already have played, so sound and picture stay together.
    pub fn play(&mut self, source: Source, at: f64, routes: Vec<Route>) -> u64 {
        let id = self.arm(source, routes);
        self.start(id, at);
        id
    }

    /// Adds `source` silent and unstarted. A media file's sound belongs to its picture: call
    /// [`Engine::start`] with the clock time the video shows its first frame (its epoch, see
    /// renderer::video::VideoSource::epoch), before rendering that frame's audio.
    pub fn arm(&mut self, source: Source, routes: Vec<Route>) -> u64 {
        let id = self.next_id;
        self.next_id += 1;
        let channels = source.channels;
        let routes = routes
            .into_iter()
            .filter(|r| r.output < self.outputs.len())
            .map(|mut r| {
                if r.map.is_empty() {
                    r.map = default_map(channels);
                }
                let out = self.outputs[r.output].channels;
                r.map.retain(|&(s, o)| s < channels && o < out);
                r
            })
            .collect();
        self.playing.push(Playing {
            id,
            source,
            start: None,
            taken: 0,
            gain: 1.0,
            mute: false,
            fade: None,
            ramp: Ramp::new(0.0), // the first block fades in from silence: no click on a mid-wave start
            routes,
            paused: false,
            edge: 0,
        });
        id
    }

    /// Starts an armed source: media time zero plays at `at` seconds on the frame clock.
    pub fn start(&mut self, id: u64, at: f64) {
        self.start_with_edges(id, at, 0.0);
    }

    /// As [`Engine::start`], fading in over `edge` seconds from its start and out over the same
    /// before its end, so a video's own sound never clicks.
    pub fn start_with_edges(&mut self, id: u64, at: f64, edge: f64) {
        self.start_with_fades(id, at, edge, edge);
    }

    /// A song can start at a segment boundary but end in a playlist crossfade.
    /// Fit both fades into short clips so the tail never silences the whole clip.
    pub fn start_with_fades(&mut self, id: u64, at: f64, fade_in: f64, fade_out: f64) {
        if let Some(p) = self.playing.iter_mut().find(|p| p.id == id) {
            let start = (at.max(0.0) * RATE as f64).round() as u64;
            p.start = Some(start);
            let total = fade_in + fade_out;
            let scale = p.source.duration.map(|d| d * p.source.stretch())
                .filter(|&d| d < total && total > 0.0).map_or(1.0, |d| d / total);
            p.edge = (fade_out * scale * RATE as f64).round() as u64;
            let samples = (fade_in * scale * RATE as f64).round() as u64;
            if samples > 0 {
                p.fade = Some(Fade { from: 0.0, to: 1.0, start, samples, then: Then::Keep });
            }
        }
    }

    /// Fades the source out over `seconds` and holds its place: [`Engine::resume`] plays on from
    /// where it stopped (background music around a video with sound).
    pub fn pause(&mut self, id: u64, seconds: f64) {
        self.fade_then(id, 0.0, seconds, Then::Pause);
    }

    /// Plays a paused source on from where it stopped, fading in over `seconds`; one still fading out
    /// fades back in from where its level is.
    pub fn resume(&mut self, id: u64, seconds: f64) {
        let pos = self.pos;
        if let Some(p) = self.playing.iter_mut().find(|p| p.id == id)
            && p.paused
        {
            p.paused = false;
            p.start = Some(pos - p.taken); // the next sample is the one after the last played
        }
        self.fade_then(id, 1.0, seconds, Then::Keep);
    }

    /// The source is still in the mixer (not ended, not faded out and removed).
    pub fn has(&self, id: u64) -> bool {
        self.playing.iter().any(|p| p.id == id)
    }

    pub fn set_gain(&mut self, id: u64, gain: f32, mute: bool) {
        if let Some(p) = self.playing.iter_mut().find(|p| p.id == id) {
            (p.gain, p.mute) = (gain, mute);
        }
    }

    /// Fades the source's level (0..1, on top of its gain) to `to` over `seconds`; with `stop` the
    /// source is removed when the fade ends.
    pub fn fade(&mut self, id: u64, to: f32, seconds: f64, stop: bool) {
        self.fade_then(id, to, seconds, if stop { Then::Stop } else { Then::Keep });
    }

    fn fade_then(&mut self, id: u64, to: f32, seconds: f64, then: Then) {
        let pos = self.pos;
        if let Some(p) = self.playing.iter_mut().find(|p| p.id == id) {
            let from = if p.paused { 0.0 } else { p.level_at(pos, p.tail(pos)) };
            let mut samples = (seconds * RATE as f64) as u64;
            if then == Then::Stop && let (Some(start), Some(d)) = (p.start, p.source.duration) {
                // A late stop must still reach silence before the file runs out.
                let end = start + (d * p.source.stretch() * RATE as f64) as u64;
                samples = samples.min(end.saturating_sub(pos));
            }
            p.fade = Some(Fade {
                from,
                to,
                start: pos,
                samples,
                then,
            });
        }
    }

    pub fn status(&self) -> Vec<Status> {
        self.playing
            .iter()
            .map(|p| Status {
                id: p.id,
                info: p.source.info.clone(),
                media_time: p.taken as f64 / RATE as f64 / p.source.stretch(),
                duration: p.source.duration,
                late: p.source.late,
                error: p.source.error(),
            })
            .collect()
    }

    /// The block `output` got from the last render: planar samples and frames per channel.
    pub fn block(&self, output: usize) -> (&[f32], usize) {
        let o = &self.outputs[output];
        (&o.block, o.len)
    }

    /// Program sample (48 kHz, from the clock's start) of the last block's first sample.
    pub fn block_start(&self) -> u64 {
        self.block_start
    }

    /// Clock time of the last block's first sample in 100 ns units: the NDI timecode for the
    /// block, matching a video frame's timecode due(n) to within one sample.
    pub fn block_timecode(&self) -> i64 {
        (self.block_start as u128 * 10_000_000 / RATE as u128) as i64
    }

    /// Peak level per channel since the last call (for meters).
    pub fn take_peaks(&mut self, output: usize) -> Vec<f32> {
        let o = &mut self.outputs[output];
        std::mem::replace(&mut o.peak, vec![0.0; o.channels])
    }

    /// Mixes everything up to the end of frame `n` (more than one frame if the loop skipped some).
    /// Returns the frames rendered per channel, also available through [`Engine::block`].
    pub fn render(&mut self, n: u64) -> usize {
        let end = self.samples_before(n + 1).max(self.pos);
        let len = (end - self.pos) as usize;
        for o in &mut self.outputs {
            o.len = len;
            o.block.clear();
            o.block.resize(o.channels * len, 0.0);
            o.ramp.target = if o.mute { 0.0 } else { o.gain };
        }
        let pos = self.pos;
        self.block_start = pos;
        for p in &mut self.playing {
            p.ramp.target = if p.mute { 0.0 } else { p.gain };
            // a pause takes hold at its fade's last sample exactly: nothing after it is read
            let pause_at = p.fade.as_ref().filter(|f| f.then == Then::Pause).map(|f| f.start + f.samples);
            p.paused |= pause_at.is_some_and(|s| s <= pos);
            if p.paused {
                continue;
            }
            let Some(start) = p.start.filter(|&s| s < end && len > 0) else {
                continue;
            };
            let tail = p.tail(end);
            let first = start.max(pos);
            let offset = (first - pos) as usize;
            let frames = (pause_at.map_or(end, |s| s.min(end)).max(first) - first) as usize;
            p.paused |= pause_at.is_some_and(|s| s <= end);
            // keep to the timeline: frames the decoder missed are skipped, never played late
            let behind = (first - start).saturating_sub(p.taken);
            p.taken += p.source.skip(behind as usize) as u64;
            let ch = p.source.channels;
            self.scratch.resize(frames * ch, 0.0);
            let got = p.source.read(&mut self.scratch[..frames * ch]);
            p.taken += got as u64;
            if got < frames && !p.source.ended() {
                p.source.late += (frames - got) as u64; // silence now, skipped when it arrives
            }
            self.scratch[got * ch..].fill(0.0);
            for route in &p.routes {
                let o = &mut self.outputs[route.output];
                for &(s, c) in &route.map {
                    let dst = &mut o.block[c * len + offset..c * len + offset + frames];
                    for (i, d) in dst.iter_mut().enumerate() {
                        let fade = p.level_at(first + i as u64, tail);
                        let g = p.ramp.at(offset + i, len) * fade * route.gain;
                        *d += self.scratch[i * ch + s] * g;
                    }
                }
            }
        }
        for p in &mut self.playing {
            p.ramp.done();
        }
        for o in &mut self.outputs {
            for c in 0..o.channels {
                let mut peak = o.peak[c];
                for (i, s) in o.block[c * len..(c + 1) * len].iter_mut().enumerate() {
                    *s *= o.ramp.at(i, len);
                    peak = peak.max(s.abs());
                }
                o.peak[c] = peak;
            }
            o.ramp.done();
        }
        self.pos = end;
        self.playing.retain(|p| !(p.fade_done(end, Then::Stop) || p.source.ended()));
        len
    }
}

#[cfg(test)]
mod tests {
    // Same table as renderer/src/video.rs: picture and sound must stretch by the same factor.
    #[test]
    fn retime_matches_the_video_rule() {
        let (ntsc30, ntsc60) = (30000.0 / 1001.0, 60000.0 / 1001.0);
        let (slower, faster) = ((1001, 1000), (1000, 1001));
        assert_eq!(super::retime(30.0, ntsc30), slower);
        assert_eq!(super::retime(60.0, ntsc60), slower);
        assert_eq!(super::retime(30.0, ntsc60), slower);
        assert_eq!(super::retime(60.0, ntsc30), slower);
        assert_eq!(super::retime(ntsc30, 30.0), faster);
        assert_eq!(super::retime(ntsc30, 60.0), faster);
        assert_eq!(super::retime(ntsc30, ntsc30), (1, 1));
        assert_eq!(super::retime(30.0, 60.0), (1, 1));
        assert_eq!(super::retime(25.0, ntsc30), (1, 1));
    }

    // Walk-in music around a video with sound (owner, 2026-12-11): it fades out over 1 s and holds
    // its place, then plays on from the next sample, fading in over 1.5 s; a video's own sound fades
    // in and out over 150 ms at its ends. Measured in samples: the left channel carries the source's
    // sample number, the right channel 1.0, so right is the gain and left / right the position.
    #[test]
    fn pause_and_resume_keep_the_place_and_fade_to_the_sample() {
        use super::{Engine, RATE, Route, Source};
        let n = 10 * RATE as usize;
        let samples: Vec<f32> = (0..n).flat_map(|i| [i as f32, 1.0]).collect();
        let mut e = Engine::new((30, 1)); // 1600 samples per frame
        let out = e.add_output(2);
        let id = e.play(Source::from_samples(&samples, 2), 0.0, vec![Route::to(out)]);
        let mut left = Vec::new();
        let mut gain = Vec::new();
        let mut run = |e: &mut Engine, frames: u64, from: u64| {
            for f in from..from + frames {
                let len = e.render(f);
                let (b, _) = e.block(out);
                left.extend_from_slice(&b[..len]);
                gain.extend_from_slice(&b[len..2 * len]);
            }
        };
        run(&mut e, 30, 0); // 1 s at full level
        e.pause(id, 1.0);
        run(&mut e, 60, 30); // the fade, then 1 s paused
        e.resume(id, 1.5);
        run(&mut e, 90, 90); // the fade back, then full level
        let r = RATE as usize;
        for k in [0, 12_000, 24_000, 47_999] {
            assert!((gain[r + k] - (1.0 - k as f32 / 48_000.0)).abs() < 1e-4, "fade out at {k}: {}", gain[r + k]);
        }
        let silent_from = (r..3 * r).find(|&i| gain[i] == 0.0).unwrap();
        assert_eq!(silent_from - r, 48_000, "the fade out lasts 48000 samples");
        assert!(gain[silent_from..3 * r].iter().all(|&g| g == 0.0));
        let last = (left[silent_from - 1] / gain[silent_from - 1]).round() as usize;
        assert_eq!(last, silent_from - 1, "nothing was read past the fade");
        for k in [1, 18_000, 36_000, 71_999] {
            let at = 3 * r + k;
            assert!((gain[at] - k as f32 / 72_000.0).abs() < 1e-4, "fade in at {k}: {}", gain[at]);
        }
        assert_eq!(gain[3 * r + 72_000], 1.0, "the fade in lasts 72000 samples");
        for k in [1usize, 100, 72_000, 100_000] {
            let at = 3 * r + k;
            assert_eq!((left[at] / gain[at]).round() as usize, last + 1 + k, "plays on from the next sample");
        }

        // a video's own sound: 150 ms (7200 samples) in at its start and out before its end
        let mut e = Engine::new((30, 1));
        let out = e.add_output(2);
        let id = e.arm(Source::from_samples(&samples[..2 * r], 2), vec![Route::to(out)]);
        e.start_with_edges(id, 0.0, 0.15);
        let mut g = Vec::new();
        for f in 0..31 {
            let len = e.render(f);
            g.extend_from_slice(&e.block(out).0[len..2 * len]);
        }
        assert!(g[0] == 0.0 && (g[3_600] - 0.5).abs() < 1e-3 && g[7_200] == 1.0, "{} {} {}", g[0], g[3_600], g[7_200]);
        assert!((g[r - 3_600] - 0.5).abs() < 1e-3 && g[r - 1] < 2e-4 && g[r] == 0.0, "{} {}", g[r - 3_600], g[r - 1]);
    }

    #[test]
    fn the_end_fade_survives_a_pause_and_never_cancels_it() {
        use super::{Engine, RATE, Route, Source};
        for pause in [24, 36] {
            let mut e = Engine::new((30, 1));
            let out = e.add_output(2);
            let id = e.arm(Source::from_samples(&vec![1.; 2 * RATE as usize], 1), vec![Route::to(out)]);
            e.start_with_fades(id, 0., 0., 1.);
            // A half-second pause ramp starts either side of the one-second tail.
            let held = pause + 15;
            for frame in 0..held + 30 {
                if frame == pause {
                    e.pause(id, 0.5);
                }
                e.render(frame);
                if frame >= held {
                    assert!(e.block(out).0.iter().all(|&x| x == 0.), "audible at {frame}");
                }
            }
            assert!((e.status()[0].media_time - held as f64 / 30.).abs() < 1e-6);
            e.resume(id, 0.1);
            for frame in held + 30..90 {
                e.render(frame);
            }
            let (last, len) = e.block(out);
            assert!(last[0] > 0. && last[len - 1] < 0.0001, "last sample {}", last[len - 1]);
        }
    }

    #[test]
    fn short_music_and_late_stops_reach_silence_without_cutting_the_last_sample() {
        use super::{Engine, RATE, Route, Source};
        let rate = RATE as usize;
        for stop in [false, true] {
            let mut e = Engine::new((30, 1));
            let out = e.add_output(2);
            let id = e.arm(Source::from_samples(&vec![1.; 2 * rate], 1), vec![Route::to(out)]);
            e.start_with_fades(id, 0., 3., 3.);
            let mut samples = Vec::new();
            for frame in 0..60 {
                if stop && frame == 45 {
                    e.fade(id, 0., 3., true);
                }
                let len = e.render(frame);
                samples.extend_from_slice(&e.block(out).0[..len]);
            }
            assert_eq!(samples[rate], 1.);
            assert_eq!(samples[rate / 2], 0.5);
            assert_eq!(samples[rate + rate / 2], 0.5);
            assert!(samples[2 * rate - 1] < 0.0001);
        }
    }

    // NDI gets exactly the samples of each frame: 8008 per 5 frames at 29.97.
    #[test]
    fn frame_cadence_is_exact() {
        let e = super::Engine::new((30000, 1001));
        let per_frame: Vec<u64> = (0..5)
            .map(|n| e.samples_before(n + 1) - e.samples_before(n))
            .collect();
        assert_eq!(per_frame.iter().sum::<u64>(), 8008);
        assert!(per_frame.iter().all(|&s| s == 1601 || s == 1602));
    }

    // The frame rate changed while the show runs: the samples go on from where they were, and from
    // the change on each frame gets the new rate's share (800 per frame at 60).
    #[test]
    fn a_new_rate_continues_the_timeline() {
        let mut e = super::Engine::new((30000, 1001));
        let at = e.samples_before(100);
        e.set_rate((60, 1), 100);
        assert_eq!(e.samples_before(100), at);
        assert_eq!(e.samples_before(160) - at, 48_000);
        assert_eq!(e.samples_before(101) - at, 800);
    }
}
