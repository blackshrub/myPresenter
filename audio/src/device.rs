//! Audio device outputs. The mixer pushes program blocks (frame clock, 48 kHz) into a lock-free ring;
//! the device thread pulls them through an adaptive resampler. The device runs on its own crystal, a
//! few tens of ppm off the PC clock that times the video, so a PI controller nudges the resampling
//! ratio until each sample is heard exactly `delay` after it is due on the frame clock. Errors larger
//! than RESYNC (start, underrun, device change) are fixed with one jump instead.
//!
//! The backend is a narrow seam: `backend_devices` and `run_backend` below. On Windows that is WASAPI
//! shared mode (wasapi.rs); "null" is a device paced by the PC clock (optionally with a simulated
//! crystal error) that can record what it plays to a WAV file, for servers without a sound card.

use crate::RATE;
use rubato::audioadapter_buffers::direct::SequentialSliceOfVecs;
use rubato::{
    Adjustable, Async, FixedAsync, Resampler, Resizable, SincInterpolationParameters,
    SincInterpolationType, WindowFunction,
};
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, AtomicI64, AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::thread::JoinHandle;
use std::time::{Duration, Instant};

/// Proportional gain of the clock controller, per second of latency error. With KI = KP²/4 the loop
/// is critically damped with a 10 s time constant.
const KP: f64 = 0.2;
const KI: f64 = KP * KP / 4.0;
/// The latency error is low-passed over this many seconds first: unfiltered, 0.3 ms of timestamp
/// jitter became 60 ppm of ratio noise per callback, phase noise that cost 50 dB of SINAD.
const SMOOTH: f64 = 1.0;
/// Largest correction: 1000 ppm is 1.7 cents of pitch, inaudible; real crystals are within 100 ppm.
const MAX_CORRECTION: f64 = 1e-3;
/// Latency errors beyond this are fixed by skipping or holding instead of resampling.
const RESYNC: f64 = 0.005;
/// Largest device buffer we fill in one go.
const MAX_CHUNK: usize = 4096;

#[derive(Clone, Debug)]
pub struct DeviceInfo {
    pub id: String,
    pub name: String,
    pub channels: usize,
    pub rate: u32,
    pub default: bool,
}

/// Output devices: the system's (WASAPI render endpoints on Windows) and "null".
pub fn devices() -> Result<Vec<DeviceInfo>, String> {
    let mut list = backend_devices()?;
    list.push(DeviceInfo {
        id: "null".into(),
        name: "null (paced by the PC clock, can record to WAV)".into(),
        channels: 2,
        rate: RATE,
        default: false,
    });
    Ok(list)
}

#[derive(Clone, Debug)]
pub struct Config {
    /// Device id or part of its name; empty for the system default; "null" for the null device.
    pub device: String,
    /// Device channel (0-based) for each output channel, e.g. [2, 3] for outputs 3-4.
    pub map: Vec<usize>,
    /// Seconds from a sample's frame-clock time to hearing it. Raise it until the sound matches the
    /// picture on the LED wall: vMix and the wall add their latency to the picture only.
    pub delay: f64,
    /// Null device only: crystal error in ppm, and a WAV file that gets what it plays.
    pub drift_ppm: f64,
    pub record: Option<PathBuf>,
    /// When the device is missing at open, keep retrying every second instead of failing: a service
    /// gets its sound once the interface is plugged in.
    pub keep_trying: bool,
}

impl Default for Config {
    fn default() -> Self {
        Config {
            device: String::new(),
            map: vec![0, 1],
            delay: 0.1,
            drift_ppm: 0.0,
            record: None,
            keep_trying: false,
        }
    }
}

/// Live numbers from the device thread.
#[derive(Default)]
pub struct Stats {
    /// Measured latency minus the target, in microseconds.
    pub error_us: AtomicI64,
    /// Current resampling correction in parts per billion.
    pub correction_ppb: AtomicI64,
    /// Device frames played as silence because the program ring ran dry after playback started.
    pub underruns: AtomicU64,
    /// Jumps after the first lock (each one is audible).
    pub resyncs: AtomicU64,
    /// Program frames lost because the ring was full (the device thread stalled).
    pub overflows: AtomicU64,
    /// Program frames taken from the ring (played or skipped).
    pub consumed: AtomicU64,
    /// Device frames written.
    pub written: AtomicU64,
    /// Device description, or the last device error while it is retried.
    pub status: Mutex<String>,
    /// The device stream runs (false while the device is missing and retried).
    pub playing: AtomicBool,
    /// Program frame of the first frame pushed: 0 for a device opened with the clock, later for one
    /// opened while the show runs (set before that frame enters the ring).
    pub base_frame: AtomicU64,
}

impl Stats {
    pub fn summary(&self) -> String {
        format!(
            "error {:+.3} ms, correction {:+.1} ppm, underruns {}, resyncs {}, overflows {}",
            self.error_us.load(Ordering::Relaxed) as f64 / 1e3,
            self.correction_ppb.load(Ordering::Relaxed) as f64 / 1e3,
            self.underruns.load(Ordering::Relaxed),
            self.resyncs.load(Ordering::Relaxed),
            self.overflows.load(Ordering::Relaxed),
        )
    }
}

/// The mixer's end of a device output.
pub struct DeviceOut {
    tx: rtrb::Producer<f32>,
    channels: usize,
    pub stats: Arc<Stats>,
    stop: Arc<AtomicBool>,
    thread: Option<JoinHandle<()>>,
    interleaved: Vec<f32>,
    pushed: bool,
}

impl DeviceOut {
    /// Opens a device output for `channels` program channels. `clock_start` is the instant the
    /// master frame clock started (frame 0 and program sample 0 are due then).
    pub fn open(cfg: &Config, channels: usize, clock_start: Instant) -> Result<Self, String> {
        // two seconds of program audio: far more than any sane delay plus a stalled frame
        let (tx, rx) = rtrb::RingBuffer::new(2 * RATE as usize * channels);
        let stats = Arc::new(Stats::default());
        let stop = Arc::new(AtomicBool::new(false));
        let mut map = cfg.map.clone();
        map.resize(channels, usize::MAX);
        let feed = Feed::new(rx, channels, map, RATE, cfg.delay, stats.clone());
        let (cfg, st, sp) = (cfg.clone(), stats.clone(), stop.clone());
        let (ready_tx, ready_rx) = std::sync::mpsc::sync_channel(1);
        let thread = std::thread::Builder::new()
            .name("audio-device".into())
            .spawn(move || {
                if cfg.device == "null" {
                    null_device(feed, &cfg, clock_start, &st, &sp, ready_tx)
                } else {
                    run_backend(feed, &cfg, clock_start, &st, &sp, ready_tx)
                }
            })
            .map_err(|e| e.to_string())?;
        ready_rx
            .recv()
            .map_err(|_| "device thread ended".to_owned())??;
        Ok(DeviceOut {
            tx,
            channels,
            stats,
            stop,
            thread: Some(thread),
            interleaved: Vec::new(),
            pushed: false,
        })
    }

    /// Queues a planar block of `len` frames from [`crate::Engine::block`].
    pub fn push(&mut self, planar: &[f32], len: usize) {
        self.push_gain(planar, len, 1.0);
    }

    /// [`DeviceOut::push`] at `gain` (linear): the device's level, changed while sound plays.
    pub fn push_gain(&mut self, planar: &[f32], len: usize, gain: f32) {
        self.push_at(planar, len, gain, 0);
    }

    /// [`DeviceOut::push_gain`] for a block whose first frame is program frame `first`
    /// ([`crate::Engine::block_start`]). The first push tells the device where the program is, so a
    /// device opened while the show runs plays in time instead of waiting for frames from before it
    /// existed.
    pub fn push_at(&mut self, planar: &[f32], len: usize, gain: f32, first: u64) {
        if !self.pushed {
            self.pushed = true;
            self.stats.base_frame.store(first, Ordering::Release);
        }
        self.interleaved.clear();
        for i in 0..len {
            for c in 0..self.channels {
                self.interleaved.push(planar[c * len + i] * gain);
            }
        }
        let (_, lost) = self.tx.push_partial_slice(&self.interleaved);
        if !lost.is_empty() {
            self.stats
                .overflows
                .fetch_add((lost.len() / self.channels) as u64, Ordering::Relaxed);
        }
    }
}

impl Drop for DeviceOut {
    fn drop(&mut self) {
        self.stop.store(true, Ordering::Relaxed);
        if let Some(t) = self.thread.take() {
            let _ = t.join();
        }
    }
}

/// The device thread's end: pulls program frames at the device's pace, resampled to its clock.
pub struct Feed {
    rx: rtrb::Consumer<f32>,
    channels: usize,
    map: Vec<usize>,
    rate: u32,
    resampler: Async<f32>,
    delay: f64,
    /// Program frames taken from the ring (fed to the resampler or skipped).
    consumed: u64,
    locked: bool,
    smoothed: f64,
    integral: f64,
    last_at: Option<f64>,
    input: Vec<Vec<f32>>,
    output: Vec<Vec<f32>>,
    popped: Vec<f32>,
    stats: Arc<Stats>,
}

fn resampler(rate: u32, channels: usize) -> Async<f32> {
    // 256-tap sinc, cubic interpolation: 135 dB SINAD at 1.2 % of one server core per stereo stream
    // (see the trail note); the cheaper variants lose 15-25 dB above 10 kHz for 0.6 % saved.
    let params = SincInterpolationParameters::new(256, WindowFunction::BlackmanHarris2)
        .interpolation(SincInterpolationType::Cubic);
    Async::new_sinc(
        rate as f64 / RATE as f64,
        1.01,
        &params,
        MAX_CHUNK,
        channels,
        FixedAsync::Output,
    )
    .expect("resampler parameters")
}

impl Feed {
    pub fn new(
        rx: rtrb::Consumer<f32>,
        channels: usize,
        map: Vec<usize>,
        rate: u32,
        delay: f64,
        stats: Arc<Stats>,
    ) -> Self {
        Feed {
            rx,
            channels,
            map,
            rate,
            resampler: resampler(rate, channels),
            delay,
            consumed: 0,
            locked: false,
            smoothed: 0.0,
            integral: 0.0,
            last_at: None,
            input: vec![vec![0.0; MAX_CHUNK * 2]; channels],
            output: vec![vec![0.0; MAX_CHUNK]; channels],
            popped: vec![0.0; MAX_CHUNK * 2 * channels],
            stats,
        }
    }

    /// Switches to a device running at `rate`; the next fill re-locks.
    pub fn set_rate(&mut self, rate: u32) {
        if rate != self.rate {
            self.rate = rate;
            self.resampler = resampler(rate, self.channels);
        }
        self.locked = false;
    }

    /// Program frames taken so far.
    pub fn consumed(&self) -> u64 {
        self.consumed
    }

    /// Fills `out` (interleaved, `dev_channels` per frame). `play_at` is when out's first frame will
    /// be heard, in seconds since the frame clock started.
    pub fn fill(&mut self, out: &mut [f32], dev_channels: usize, play_at: f64) {
        out.fill(0.0);
        if self.consumed == 0 {
            // nothing taken yet: start counting where the first pushed frame sits on the program
            self.consumed = self.stats.base_frame.load(Ordering::Acquire);
        }
        let frames = out.len() / dev_channels;
        let mut done = 0;
        while done < frames {
            let at = play_at + done as f64 / self.rate as f64;
            // program time of the next output frame: what went in, minus what the filter still holds
            let program = self.consumed as f64 / RATE as f64
                - self.resampler.output_delay() as f64 / self.rate as f64;
            let error = at - program - self.delay;
            self.stats
                .error_us
                .store((error * 1e6) as i64, Ordering::Relaxed);
            if !self.locked || error.abs() > RESYNC {
                if self.locked {
                    self.stats.resyncs.fetch_add(1, Ordering::Relaxed);
                    self.locked = false;
                }
                if error < 0.0 {
                    // early: hold silence until the next program frame is due
                    let wait = ((-error) * self.rate as f64).round() as usize;
                    if wait == 0 {
                        self.lock(error);
                        continue;
                    }
                    done += wait.min(frames - done);
                    continue;
                }
                // late: skip program frames to catch up (they may not have arrived yet)
                let want = (error * RATE as f64).round() as usize;
                let skipped = self.skip(want);
                self.consumed += skipped as u64;
                if skipped < want {
                    break; // nothing playable yet: the rest stays silent
                }
                self.lock(error - skipped as f64 / RATE as f64);
                continue;
            }
            let dt = self.last_at.map_or(0.0, |t| (at - t).clamp(0.0, 1.0));
            self.last_at = Some(at);
            self.smoothed += (error - self.smoothed) * (dt / SMOOTH).min(1.0);
            self.integral =
                (self.integral + KI * self.smoothed * dt).clamp(-MAX_CORRECTION, MAX_CORRECTION);
            let correction =
                (-KP * self.smoothed - self.integral).clamp(-MAX_CORRECTION, MAX_CORRECTION);
            self.stats
                .correction_ppb
                .store((correction * 1e9) as i64, Ordering::Relaxed);
            self.resampler
                .set_resample_ratio_relative(1.0 + correction, true)
                .expect("ratio within range");
            let n = (frames - done).min(MAX_CHUNK);
            self.resampler.set_chunk_size(n).expect("chunk size");
            let need = self.resampler.input_frames_next();
            let got = self.pop(need);
            if got < need {
                // keep going with silence; the timeline slip shows as a late error next round
                self.stats
                    .underruns
                    .fetch_add((need - got) as u64, Ordering::Relaxed);
            }
            self.consumed += got as u64;
            let input =
                SequentialSliceOfVecs::new(&self.input, self.channels, need).expect("input buffer");
            let mut output = SequentialSliceOfVecs::new_mut(&mut self.output, self.channels, n)
                .expect("output buffer");
            let (_, made) = self
                .resampler
                .process_into_buffer(&input, &mut output, None)
                .expect("resample");
            if dev_channels == 1 && self.channels == 2 && self.map.first() == Some(&0) {
                // The one physical channel carries the entire stereo program.
                // A centered signal must keep its level.
                for i in 0..made {
                    out[done + i] = (self.output[0][i] + self.output[1][i]) * 0.5;
                }
                done += made;
                continue;
            }
            for (c, &d) in self.map.iter().enumerate() {
                if d >= dev_channels {
                    continue;
                }
                for i in 0..made {
                    out[(done + i) * dev_channels + d] = self.output[c][i];
                }
            }
            done += made;
        }
        self.stats
            .written
            .fetch_add(frames as u64, Ordering::Relaxed);
        self.stats.consumed.store(self.consumed, Ordering::Relaxed);
    }

    fn lock(&mut self, error: f64) {
        self.locked = true;
        self.smoothed = error;
        self.last_at = None;
    }

    /// Pops up to `need` frames into the planar input buffer, zero-filling the rest.
    fn pop(&mut self, need: usize) -> usize {
        let ch = self.channels;
        let avail = (self.rx.slots() / ch).min(need);
        let (got, _) = self.rx.pop_partial_slice(&mut self.popped[..avail * ch]);
        let got = got.len() / ch;
        for (c, input) in self.input.iter_mut().enumerate() {
            for (i, d) in input[..got].iter_mut().enumerate() {
                *d = self.popped[i * ch + c];
            }
            input[got..need].fill(0.0);
        }
        got
    }

    fn skip(&mut self, frames: usize) -> usize {
        let n = (self.rx.slots() / self.channels).min(frames);
        if let Ok(chunk) = self.rx.read_chunk(n * self.channels) {
            chunk.commit_all();
        }
        n
    }
}

/// A device paced by the PC clock: every 10 ms it plays 480 frames, its crystal off by
/// `cfg.drift_ppm`, 20 ms after they are handed over. Records to `cfg.record` if set.
fn null_device(
    mut feed: Feed,
    cfg: &Config,
    clock_start: Instant,
    stats: &Stats,
    stop: &AtomicBool,
    ready: std::sync::mpsc::SyncSender<Result<(), String>>,
) {
    let mut wav = match cfg
        .record
        .as_deref()
        .map(|p| crate::wav::Wav::create(p, 2, RATE))
    {
        Some(Err(e)) => {
            let _ = ready.send(Err(format!("record: {e}")));
            return;
        }
        other => other.map(Result::unwrap),
    };
    stats.playing.store(true, Ordering::Relaxed);
    *stats.status.lock().expect("status") = format!(
        "null device, 48 kHz stereo, crystal {:+.1} ppm{}",
        cfg.drift_ppm,
        cfg.record
            .as_ref()
            .map_or(String::new(), |p| format!(", recording to {}", p.display()))
    );
    let _ = ready.send(Ok(()));
    let device_rate = RATE as f64 * (1.0 + cfg.drift_ppm * 1e-6);
    let (period, latency) = (480usize, 0.02);
    let started = Instant::now();
    let mut buf = vec![0.0f32; period * 2];
    let mut written = 0u64;
    while !stop.load(Ordering::Relaxed) {
        let heard = written as f64 / device_rate; // device seconds since it started
        let due = started + Duration::from_secs_f64((heard - 0.01).max(0.0));
        if let Some(wait) = due.checked_duration_since(Instant::now()) {
            std::thread::sleep(wait);
        }
        let play_at = (started - clock_start).as_secs_f64() + heard + latency;
        feed.fill(&mut buf, 2, play_at);
        if let Some(w) = wav.as_mut() {
            let _ = w.write(&buf);
        }
        written += period as u64;
    }
    if let Some(w) = wav {
        let _ = w.finish();
    }
}

#[cfg(windows)]
fn backend_devices() -> Result<Vec<DeviceInfo>, String> {
    crate::wasapi::devices()
}

/// Legacy Windows settings allow part of a name. Resolve it only once and
/// only when unambiguous, just like the device picker. Never guess a new ID.
#[cfg(any(windows, test))]
pub(crate) fn wasapi_id(devices: &[(String, String)], wanted: &str) -> Result<String, String> {
    if devices.iter().any(|(id, _)| id == wanted) {
        return Ok(wanted.to_owned());
    }
    let name = wanted.to_lowercase();
    let mut matches = devices.iter().filter(|(_, label)|
        !wanted.starts_with('{') && label.to_lowercase().contains(&name));
    let (id, _) = matches.next().ok_or_else(|| format!("no output device matching {wanted:?}"))?;
    if matches.next().is_some() {
        return Err(format!("More than one audio device matches {wanted:?}"));
    }
    Ok(id.clone())
}

#[cfg(windows)]
fn run_backend(
    feed: Feed,
    cfg: &Config,
    clock_start: Instant,
    stats: &Stats,
    stop: &AtomicBool,
    ready: std::sync::mpsc::SyncSender<Result<(), String>>,
) {
    crate::wasapi::run(feed, cfg, clock_start, stats, stop, ready)
}

#[cfg(target_os = "macos")]
use crate::core_audio::{devices as backend_devices, run as run_backend};

/// Resolve a default or a legacy name once. Reopening only by UID prevents a disconnected
/// interface from handing the program to a laptop speaker (including a new system default).
#[cfg(any(target_os = "macos", test))]
pub(crate) fn pin_device(list: &[DeviceInfo], wanted: &mut String) -> Result<usize, String> {
    let by_id = list.iter().any(|d| d.id == *wanted);
    let mut matches = list.iter().enumerate().filter(|(_, d)| {
        if wanted.is_empty() {
            d.default
        } else if by_id || wanted.contains(':') {
            d.id == *wanted
        } else {
            d.name.eq_ignore_ascii_case(wanted)
        }
    });
    let (index, d) = matches.next().ok_or_else(|| format!("Audio device {wanted:?} is disconnected"))?;
    if matches.next().is_some() {
        return Err(format!("More than one audio device matches {wanted:?}"));
    }
    wanted.clone_from(&d.id);
    Ok(index)
}

#[cfg(not(any(windows, target_os = "macos")))]
fn backend_devices() -> Result<Vec<DeviceInfo>, String> {
    Ok(Vec::new())
}

#[cfg(not(any(windows, target_os = "macos")))]
fn run_backend(
    _feed: Feed,
    cfg: &Config,
    _clock_start: Instant,
    _stats: &Stats,
    _stop: &AtomicBool,
    ready: std::sync::mpsc::SyncSender<Result<(), String>>,
) {
    let _ = ready.send(Err(format!(
        "device {:?}: only \"null\" exists on this platform",
        cfg.device
    )));
}

#[cfg(test)]
mod tests {
    #[test]
    fn a_windows_name_can_resolve_only_one_output_and_never_override_an_id() {
        let devices = [
            ("{left}".into(), "USB Mixer (stage)".into()),
            ("{right}".into(), "USB Mixer (booth)".into()),
        ];
        assert!(wasapi_id(&devices, "USB Mixer").is_err());
        assert_eq!(wasapi_id(&devices, "Booth").unwrap(), "{right}");
        assert_eq!(wasapi_id(&devices, "{left}").unwrap(), "{left}");
        let other = [("{spare}".into(), "USB Mixer {right}".into())];
        assert!(wasapi_id(&other, "{right}").is_err());
    }

    #[test]
    fn a_reconnect_cannot_send_usb_audio_to_a_new_default_or_namesake() {
        let device = |id: &str, name: &str, default| super::DeviceInfo {
            id: id.into(), name: name.into(), channels: 2, rate: 48000, default,
        };
        let usb = device("coreaudio:usb1", "Desk", true);
        let other = device("coreaudio:usb2", "Desk", false);
        let laptop = device("coreaudio:builtin", "Speakers", true);
        let mut wanted = String::new();
        assert_eq!(super::pin_device(std::slice::from_ref(&usb), &mut wanted), Ok(0));
        assert_eq!(wanted, usb.id);
        assert!(super::pin_device(&[laptop, other.clone()], &mut wanted).is_err());
        assert_eq!(super::pin_device(&[other.clone(), usb.clone()], &mut wanted), Ok(1));
        assert!(super::pin_device(&[usb, other], &mut "Desk".into()).is_err());
    }

    use super::*;

    #[test]
    fn a_mono_device_keeps_both_sides_of_the_booth_mix() {
        let play = |left: f32, right: f32| {
            let (mut tx, rx) = rtrb::RingBuffer::new(8192);
            for _ in 0..4096 {
                tx.push(left).unwrap();
                tx.push(right).unwrap();
            }
            let mut feed = Feed::new(rx, 2, vec![0, usize::MAX], RATE, 0., Arc::default());
            let mut out = vec![0.; 2048];
            feed.fill(&mut out, 1, 0.);
            out[1024..].iter().sum::<f32>() / 1024.
        };
        assert!((play(0., 0.8) - 0.4).abs() < 0.001);
        assert!((play(0.8, 0.) - 0.4).abs() < 0.001);
        assert!((play(0.8, 0.8) - 0.8).abs() < 0.001);
    }

    /// Runs the program side (frame clock, 29.97) and a device whose crystal is `ppm` off, with
    /// timestamp jitter, for `seconds` of simulated time. The program is a 1 kHz sine on the left
    /// and a click every 10 s on the right. Returns the stats, what the device played (interleaved)
    /// and the program frames produced and consumed.
    fn simulate(ppm: f64, seconds: f64, delay: f64) -> (Arc<Stats>, Vec<f32>, u64, u64) {
        let (mut tx, rx) = rtrb::RingBuffer::new(2 * RATE as usize * 2);
        let stats = Arc::new(Stats::default());
        let mut feed = Feed::new(rx, 2, vec![0, 1], RATE, delay, stats.clone());
        let engine = crate::Engine::new((30000, 1001));
        let device_rate = RATE as f64 * (1.0 + ppm * 1e-6);
        let (period, latency) = (480usize, 0.02);
        let mut buf = vec![0.0f32; period * 2];
        let mut heard = Vec::with_capacity(2 * (seconds * device_rate) as usize + 2 * period);
        let (mut frame, mut produced, mut written) = (0u64, 0u64, 0u64);
        let mut seed = 0x2545_f491_u32;
        let mut jitter = || {
            seed ^= seed << 13;
            seed ^= seed >> 17;
            seed ^= seed << 5;
            (seed as f64 / u32::MAX as f64 - 0.5) * 1e-3 // +-0.5 ms timestamp noise
        };
        let frame_time = |n: u64| n as f64 * 1001.0 / 30000.0;
        loop {
            let device_time = written as f64 / device_rate - 0.01; // callback 10 ms ahead
            if device_time > seconds {
                break;
            }
            // the frame loop pushes each frame's block at its tick (one frame ahead of hearing it)
            while frame_time(frame) <= device_time {
                let end = engine.samples_before(frame + 1);
                let block: Vec<f32> = (produced..end)
                    .flat_map(|k| {
                        let s = (2.0 * std::f64::consts::PI * 1000.0 * k as f64 / RATE as f64).sin()
                            as f32
                            * 0.5;
                        [
                            s,
                            if k % (10 * RATE as u64) == 0 {
                                1.0
                            } else {
                                0.0
                            },
                        ]
                    })
                    .collect();
                let (_, lost) = tx.push_partial_slice(&block);
                assert!(lost.is_empty());
                produced = end;
                frame += 1;
            }
            let play_at = written as f64 / device_rate + latency + jitter();
            feed.fill(&mut buf, 2, play_at);
            heard.extend_from_slice(&buf);
            written += period as u64;
        }
        (stats, heard, produced, feed.consumed())
    }

    // The device path must follow the frame clock across crystal errors, with every program sample
    // played exactly once: no underruns, no jumps, a clean sine at the end, latency on target.
    #[test]
    fn device_clock_follows_the_frame_clock() {
        let seconds: f64 = std::env::var("AUDIO_SOAK_SECONDS")
            .ok()
            .and_then(|s| s.parse().ok())
            .unwrap_or(300.0);
        for ppm in [-200.0, 120.0] {
            let delay = 0.05;
            let (stats, both, produced, consumed) = simulate(ppm, seconds, delay);
            let heard: Vec<f32> = both.iter().step_by(2).copied().collect();
            let clicks: Vec<f32> = both.iter().skip(1).step_by(2).copied().collect();
            let device_rate = RATE as f64 * (1.0 + ppm * 1e-6);
            assert_eq!(stats.resyncs.load(Ordering::Relaxed), 0, "{ppm} ppm: jumps");
            assert_eq!(
                stats.underruns.load(Ordering::Relaxed),
                0,
                "{ppm} ppm: underruns"
            );
            // what is still queued is the delay minus the device's own latency, give or take a frame
            let queued = (produced - consumed) as f64 / RATE as f64;
            assert!(
                (queued - (delay - 0.02)).abs() < 0.04,
                "{ppm} ppm: {queued} s queued"
            );
            let error = stats.error_us.load(Ordering::Relaxed).abs();
            assert!(error < 1000, "{ppm} ppm: latency error {error} us");
            let correction = stats.correction_ppb.load(Ordering::Relaxed) as f64 / 1e3;
            assert!(
                (correction - ppm).abs() < 10.0,
                "{ppm} ppm: correction {correction} ppm"
            );
            // one unbroken sine from the first second on: a sine obeys x[n+1] = 2cos(w)x[n] - x[n-1],
            // so any dropped, repeated or garbled sample shows as a large residual
            let w = 2.0 * std::f64::consts::PI * 1000.0 / device_rate;
            let start = heard.iter().position(|s| *s != 0.0).expect("sound") + RATE as usize;
            let glitch = heard[start..]
                .windows(3)
                .map(|x| (x[2] as f64 - 2.0 * w.cos() * x[1] as f64 + x[0] as f64).abs())
                .fold(0.0, f64::max);
            assert!(
                glitch < 1e-3,
                "{ppm} ppm: discontinuity {glitch:.2e} (0.03 means one sample)"
            );
            // each click is heard `delay` after its frame-clock time (the device adds 20 ms itself)
            let window = (10.0 * device_rate) as usize;
            let mut worst: f64 = 0.0;
            for (i, chunk) in clicks.chunks(window).enumerate().skip(3) {
                let (j, peak) = chunk
                    .iter()
                    .enumerate()
                    .max_by(|a, b| a.1.abs().total_cmp(&b.1.abs()))
                    .expect("samples");
                if peak.abs() < 0.5 {
                    continue; // the last, partial window
                }
                let heard_at = (i * window + j) as f64 / device_rate + 0.02;
                let due = (heard_at - delay) / 10.0;
                worst = worst.max((due - due.round()).abs() * 10.0);
            }
            assert!(
                worst < 0.001,
                "{ppm} ppm: click heard {:.3} ms off",
                worst * 1e3
            );
            println!(
                "{ppm:+} ppm over {seconds} s: {}; queued {:.1} ms; largest sine residual {glitch:.1e}; clicks within {:.3} ms",
                stats.summary(),
                queued * 1e3,
                worst * 1e3
            );
        }
    }
}
