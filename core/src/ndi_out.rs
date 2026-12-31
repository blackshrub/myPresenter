//! The render thread hands converted frames and sound to persistent NDI workers. Each sender
//! belongs to one worker for its lifetime. At 60 Hz four synchronous compressions can exceed
//! a single frame budget on the booth PC. Split that work on multicore Windows hosts, retaining
//! synchronous sends to keep ownership and memory bounded (docs/perf/gpu-contention.md).
//! Two adjacent frames can arrive together after GPU readback. Send both only if the first
//! is still within one frame of arrival. A stalled sender
//! keeps just the latest picture and at most half a second of sound.
//!
//! Outputs set up again while running get and lose their senders here too (open, close). Making a
//! sender (about 30 ms: it registers on the network) and destroying one (about 6 ms) run on short
//! helper threads, so this thread keeps sending the other screens on time.

use renderer::ndi::{Ndi, Sender, Tally};
use std::collections::{BTreeMap, VecDeque};
use std::sync::{Arc, Condvar, Mutex};
use std::time::{Duration, Instant};

/// A converted NDI frame (UYVY, then the alpha plane when `alpha`), shared with its screen, which
/// sends it again while the picture does not change.
pub struct Video {
    pub data: Arc<Vec<u8>>,
    pub width: u32,
    pub height: u32,
    pub alpha: bool,
    pub timecode: i64,
    /// The frame rate it was made at (the master clock's, which can change while running).
    pub rate: (i32, i32),
}

/// A stereo block of planar float samples, stamped with the clock time of its first sample.
pub struct Audio {
    pub planar: Vec<f32>,
    pub samples: usize,
    pub timecode: i64,
}

// NDI and OMT both use 48 kHz planar stereo and 100 ns timestamps. Keep the
// most recent half second, even if a single mixer block spans a longer stall.
const MAX_WAITING_AUDIO_SAMPLES: usize = 24_000;

/// Which frames of an NDI screen go out. NDI compresses every frame it is given, also one that is
/// the same as the last, so a picture that does not change goes out about once a second. A changed
/// one always goes out at once.
#[derive(Default)]
pub struct Cadence {
    /// Frames since the picture changed.
    quiet: u64,
    receivers: u32,
    far: bool,
}

/// One second of an NDI timecode.
const SECOND: i64 = 10_000_000;

impl Cadence {
    /// Whether this frame goes out, and what to add to its timecode. `steady`: every frame does,
    /// as long as somebody receives it.
    ///
    /// OBS plays a buffered source (DistroAV's Normal and Low) by its timecodes, on a clock that
    /// stands still while no frame waits. After a gap it would hold the next slide back for as long
    /// as the gap lasted: 1.0 s, measured. It shows a frame at once when the timecode is over 2 s
    /// from the last one (MAX_TS_VAR, libobs/obs-source.c), so each repeat is stamped 10 or 20 s
    /// ahead in turn. The first follows the change directly: from then on every new picture is a
    /// jump. OBS times a source's sound by its video, and both the gap and the jump break it: a
    /// screen that carries sound is `steady`.
    pub fn next(&mut self, changed: bool, steady: bool, receivers: u32, fps: u64) -> Option<i64> {
        let arrived = receivers > std::mem::replace(&mut self.receivers, receivers);
        self.quiet = if changed && receivers > 0 { 0 } else { self.quiet + 1 };
        if receivers == 0 {
            return (self.quiet % fps == 0).then_some(0); // enough to be found by
        }
        if changed || steady {
            return Some(0);
        }
        (arrived || self.quiet % fps == 1).then(|| {
            self.far = !self.far;
            if self.far { 20 * SECOND } else { 10 * SECOND }
        })
    }

    /// The picture changed on the last frame, so a deadline missed since then was a lost frame.
    pub fn moving(&self) -> bool {
        self.quiet == 0
    }
}

/// Count only intended frames. A late render can skip a deadline before a
/// frame reaches the sender. A queued frame can instead be superseded there.
/// A static screen that goes out once a second does neither.
#[derive(Default)]
pub struct VideoWindow {
    due: u64,
    skipped: u64,
    samples: VecDeque<(Instant, u64, u64)>,
}

impl VideoWindow {
    pub fn submitted(&mut self, missed_deadlines: u64) {
        self.due += 1 + missed_deadlines;
        self.skipped += missed_deadlines;
    }

    pub fn overrun(&mut self, now: Instant, active: bool, dropped: u64) -> u32 {
        let window = Duration::from_secs(20);
        let samples = &mut self.samples;
        let missed = self.skipped + dropped;
        if !active || samples.back().is_some_and(|s| missed < s.2) {
            samples.clear();
        }
        if !active {
            return 0;
        }
        samples.push_back((now, self.due, missed));
        while samples.len() > 1 && now.duration_since(samples[1].0) >= window {
            samples.pop_front();
        }
        let (start, before, previous) = samples[0];
        let total = self.due - before;
        let lost = missed - previous;
        if now.duration_since(start) < window || total < 100 || lost * 100 <= total {
            return 0;
        }
        // A frame queued just before the sample can be replaced within it.
        ((lost.min(total) * 1000 + total / 2) / total) as u32
    }
}

#[derive(Default)]
pub(super) struct AudioQueue {
    blocks: VecDeque<Audio>,
    samples: usize,
    skipped: usize,
    last_gap: Option<(Instant, usize)>,
}

impl AudioQueue {
    pub(super) fn push(&mut self, audio: Audio) {
        if audio.samples == 0 {
            return;
        }
        self.samples += audio.samples;
        self.blocks.push_back(audio);
        while self.samples > MAX_WAITING_AUDIO_SAMPLES {
            let head = self.blocks.front_mut().expect("queued audio");
            let n = head.samples;
            let cut = (self.samples - MAX_WAITING_AUDIO_SAMPLES).min(n);
            self.samples -= cut;
            self.skipped += cut;
            if cut == n {
                self.blocks.pop_front();
            } else {
                // Each channel occupies its own contiguous plane, left then right.
                head.planar.copy_within(cut..n, 0);
                head.planar.copy_within(n + cut..2 * n, n - cut);
                head.samples -= cut;
                head.planar.truncate(2 * head.samples);
                let ticks = (cut as i64 * 10_000_000 + 24_000) / 48_000;
                head.timecode = head.timecode.saturating_add(ticks);
            }
        }
    }

    pub(super) fn drain(&mut self, now: Instant) -> (VecDeque<Audio>, usize) {
        self.samples = 0;
        let skipped = std::mem::take(&mut self.skipped);
        if skipped != 0 {
            self.last_gap = Some((now, skipped));
        }
        (std::mem::take(&mut self.blocks), skipped)
    }

    pub(super) fn recent_gap(&self, now: Instant) -> u64 {
        self.last_gap
            .filter(|(t, _)| now.duration_since(*t) < Duration::from_secs(60))
            .map_or(0, |(_, n)| n as u64)
    }
}

#[derive(Default)]
struct Waiting {
    video: Option<Video>,
    // No deliberate buffering: the sender wakes on the first frame as usual.
    video_until: Option<Instant>,
    burst: Option<(Video, Instant)>,
    audio: VecDeque<Audio>,
    skipped_samples: usize,
}

#[derive(Default)]
struct Output {
    waiting: Waiting,
    audio: AudioQueue,
    tally: Tally,
    dropped: u64,
    last_video: Option<Instant>,
    pending_since: Option<Instant>,
}

impl Output {
    fn queue_video(&mut self, v: Video, now: Instant) {
        self.pending_since.get_or_insert(now);
        let (num, den) = v.rate;
        let tick = (num > 0 && den > 0).then(|| 10_000_000 * i64::from(den) / i64::from(num));
        let w = &mut self.waiting;
        if w.burst.take().is_some() {
            self.dropped += 1; // Never send a backlog.
        }
        if let Some(prev) = w.video.take() {
            if let Some(end) = w.video_until
                && now < end
                && prev.rate == v.rate && prev.width == v.width && prev.height == v.height
                && tick.is_some_and(|dt| v.timecode.saturating_sub(prev.timecode).abs_diff(dt) <= 1)
            {
                w.burst = Some((prev, end));
            } else {
                self.dropped += 1;
            }
        }
        w.video_until = tick.map(|t| now + Duration::from_nanos((t as u64 * 100).min(50_000_000)));
        w.video = Some(v);
    }

    fn take(&mut self, now: Instant) -> Waiting {
        let mut w = std::mem::take(&mut self.waiting);
        (w.audio, w.skipped_samples) = self.audio.drain(now);
        if w.burst.as_ref().is_some_and(|(_, end)| now >= *end) {
            self.dropped += 1;
            w.burst = None;
        }
        w
    }
}

#[derive(Default)]
struct State {
    // Monotonic IDs prevent a sender opened on a worker from attaching to a replacement screen.
    // Only the state for current outputs stays here.
    next_output: usize,
    outputs: BTreeMap<usize, Output>,
    /// Hand-overs so far, and how many of them are sent: a caller that waits watches these.
    queued: u64,
    sent: u64,
    stop: bool,
    /// Senders made on helper threads wait in `made` for this thread;
    /// closed indexes wait in `retire`.
    made: Vec<(usize, Sender<'static>)>,
    retire: Vec<usize>,
}

impl State {
    fn open(&mut self) -> usize {
        let id = self.next_output;
        self.next_output += 1;
        self.outputs.insert(id, Output::default());
        id
    }

    fn close(&mut self, id: usize) {
        if self.outputs.remove(&id).is_some() {
            self.retire.push(id);
        }
    }

    /// Queue a frame without waiting for compression or the network.
    fn hand_over(&mut self, frame: Vec<Packet>) -> u64 {
        let now = Instant::now();
        for (i, video, audio) in frame {
            let Some(output) = self.outputs.get_mut(&i) else {
                continue;
            };
            if let Some(v) = video {
                output.queue_video(v, now);
            }
            if let Some(a) = audio {
                output.audio.push(a);
            }
        }
        self.queued += 1;
        self.queued
    }
}

type Packet = (usize, Option<Video>, Option<Audio>);

pub struct NdiOut {
    workers: Vec<Worker>,
}

impl NdiOut {
    pub fn start() -> Self {
        let split = cfg!(windows) && std::thread::available_parallelism().is_ok_and(|n| n.get() >= 8);
        let count = if split { 2 } else { 1 };
        Self { workers: (0..count).map(|_| Worker::start()).collect() }
    }

    // Interleave the workers' monotonic indices. Closing or replacing an output
    // never changes the route for another screen or reuses a stale index.
    fn route(&self, id: usize) -> (&Worker, usize) {
        (&self.workers[id % self.workers.len()], id / self.workers.len())
    }

    pub fn open(&self, name: String) -> usize {
        let (lane, worker) = self.workers.iter().enumerate()
            .min_by_key(|(_, w)| w.shared.0.lock().expect("NDI state").outputs.len())
            .expect("NDI worker");
        worker.open(name) * self.workers.len() + lane
    }

    pub fn close(&self, id: usize) {
        let (worker, local) = self.route(id);
        worker.close(local);
    }

    pub fn delivery(&self, id: usize, now: Instant) -> (Option<u32>, Option<u32>) {
        let (worker, local) = self.route(id);
        let age = |at: Instant| now.saturating_duration_since(at).as_millis().min(u32::MAX as u128) as u32;
        worker.shared.0.lock().expect("NDI state").outputs.get(&local)
            .map(|o| (o.last_video.map(age), o.pending_since.map(age))).unwrap_or_default()
    }

    pub fn state(&self, id: usize) -> (Tally, u64, u64) {
        let (worker, local) = self.route(id);
        worker.state(local)
    }

    pub fn send(&self, mut frame: Vec<Packet>, wait: bool) {
        if self.workers.len() == 1 {
            self.workers[0].send(frame, wait);
            return;
        }
        let other = frame.extract_if(.., |p| {
            let second = p.0 % 2 == 1;
            p.0 /= 2;
            second
        }).collect();
        self.workers[0].send(frame, wait);
        self.workers[1].send(other, wait);
    }
}

struct Worker {
    shared: Arc<(Mutex<State>, Condvar)>,
    thread: Option<std::thread::JoinHandle<()>>,
}

impl Worker {
    fn start() -> Self {
        let shared = Arc::new((Mutex::new(State::default()), Condvar::new()));
        let theirs = Arc::clone(&shared);
        let thread = std::thread::Builder::new()
            .name("ndi-out".into())
            .spawn(move || { crate::system::live_thread(); run(&theirs) })
            .expect("NDI thread");
        Self {
            shared,
            thread: Some(thread),
        }
    }

    /// Hands over this frame's video (for the screens that send one now) and sound. With `wait` it
    /// returns once they are sent, as the frame thread used to wait (for A/B checks).
    fn send(&self, frame: Vec<Packet>, wait: bool) {
        if frame.is_empty() { return; }
        let (lock, wake) = &*self.shared;
        let mut s = lock.lock().expect("NDI state");
        let mine = s.hand_over(frame);
        wake.notify_all();
        while wait && s.sent < mine {
            s = wake.wait(s).expect("NDI state");
        }
    }

    /// A consistent snapshot of tally, replaced frames and any recent audio loss.
    fn state(&self, i: usize) -> (Tally, u64, u64) {
        self.shared
            .0
            .lock()
            .expect("NDI state")
            .outputs
            .get(&i)
            .map_or_else(Default::default, |o| {
                (o.tally, o.dropped, o.audio.recent_gap(Instant::now()))
            })
    }

    /// A new sender named `name`; its index is valid at once. It is made on a helper thread (the
    /// NDI runtime loads first when no output sent NDI yet); what is handed over for it until it
    /// exists is not sent. A network permission prompt or a waking interface
    /// can leave a loaded runtime unable to open a sender for a while.
    fn open(&self, name: String) -> usize {
        let i = self.shared.0.lock().expect("NDI state").open();
        let shared = Arc::clone(&self.shared);
        std::thread::spawn(move || {
            crate::system::live_thread();
            if name.contains('\0') {
                eprintln!("NDI output {i}: invalid source name");
                return;
            }
            open_sender(&shared, i, Duration::from_secs(5), || {
                runtime().ok_or("runtime unavailable")?.sender(&name, false)
            });
        });
        i
    }

    /// Closes sender `i`: it leaves the network (a helper thread destroys it); nothing more is sent.
    fn close(&self, i: usize) {
        self.shared.0.lock().expect("NDI state").close(i);
        self.shared.1.notify_all();
    }
}

fn open_sender(
    shared: &(Mutex<State>, Condvar),
    id: usize,
    delay: Duration,
    mut create: impl FnMut() -> Result<Sender<'static>, &'static str>,
) {
    let (lock, wake) = shared;
    let mut reported = false;
    loop {
        {
            let state = lock.lock().expect("NDI state");
            if state.stop || !state.outputs.contains_key(&id) {
                return;
            }
        }
        // Creation and teardown can block. Never hold the frame queue lock
        // while inside the runtime and never attach to a replacement output.
        match create() {
            Ok(sender) => {
                let mut state = lock.lock().expect("NDI state");
                if !state.stop && state.outputs.contains_key(&id) {
                    state.made.push((id, sender));
                    wake.notify_all();
                }
                return;
            }
            Err(error) if !reported => {
                eprintln!("NDI output {id}: {error}, retrying");
                reported = true;
            }
            Err(_) => {}
        }
        std::thread::sleep(delay);
    }
}

/// The NDI runtime, loaded once for the life of the process (its threads outlive NDIlib_destroy);
/// tried again on the next call when it is missing (NDI Tools installed while running).
pub fn runtime() -> Option<&'static Ndi> {
    static NDI: Mutex<Option<&'static Ndi>> = Mutex::new(None);
    static TOLD: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
    let mut ndi = NDI.lock().expect("NDI runtime");
    if ndi.is_none() {
        match Ndi::load() {
            Ok(n) => *ndi = Some(Box::leak(Box::new(n))),
            Err(e) if !TOLD.swap(true, std::sync::atomic::Ordering::Relaxed) => {
                eprintln!("NDI off: {e}");
            }
            Err(_) => {}
        }
    }
    *ndi
}

/// Destroys a sender on a helper thread: NDIlib_send_destroy waits for the network (about 6 ms).
fn retire(sender: Sender<'static>) {
    std::thread::spawn(move || crate::system::awaited_work(|| drop(sender)));
}

impl Drop for Worker {
    fn drop(&mut self) {
        self.shared.0.lock().expect("NDI state").stop = true;
        self.shared.1.notify_all();
        if let Some(t) = self.thread.take() {
            let _ = t.join(); // what is waiting goes out first
        }
    }
}

fn run(shared: &(Mutex<State>, Condvar)) {
    let (lock, wake) = shared;
    let mut senders: BTreeMap<usize, Sender<'static>> = BTreeMap::new();
    let mut tallied = Instant::now();
    let mut delivered = Vec::new();
    loop {
        let (work, upto) = {
            let mut s = lock.lock().expect("NDI state");
            while s.sent == s.queued && !s.stop && s.made.is_empty() && s.retire.is_empty() {
                s = wake.wait(s).expect("NDI state");
            }
            // closed first: a sender made for an index closed meanwhile goes as well
            for i in std::mem::take(&mut s.retire) {
                if let Some(old) = senders.remove(&i) {
                    retire(old);
                }
            }
            for (i, sender) in std::mem::take(&mut s.made) {
                if s.outputs.contains_key(&i) {
                    senders.insert(i, sender);
                } else {
                    retire(sender);
                }
            }
            if s.sent == s.queued {
                if s.stop {
                    return; // stopped, nothing left
                }
                continue;
            }
            let now = Instant::now();
            let work: Vec<_> = s
                .outputs
                .iter_mut()
                .map(|(&id, o)| (id, o.take(now)))
                .collect();
            (work, s.queued)
        };
        // sent outside the lock: the frame thread hands over meanwhile
        // Keep the screens in step if readback returned two frames together.
        for (i, w) in &work {
            if let Some((v, _)) = &w.burst && let Some(sender) = senders.get(i) {
                sender.send_uyva(&v.data, v.width, v.height, v.rate, v.alpha, v.timecode);
            }
        }
        for (i, w) in work {
            let Some(sender) = senders.get(&i) else {
                continue; // not made yet, or closed
            };
            if w.skipped_samples != 0 {
                eprintln!(
                    "NDI output {i}: skipped {} audio samples after a sender stall",
                    w.skipped_samples
                );
            }
            if let Some(v) = w.video {
                sender.send_uyva(&v.data, v.width, v.height, v.rate, v.alpha, v.timecode);
                delivered.push(i);
            }
            for a in w.audio {
                sender.send_audio(&a.planar, 2, a.samples, a.timecode);
            }
        }
        let tally = (tallied.elapsed() >= Duration::from_millis(500)).then(|| {
            tallied = Instant::now();
            senders
                .iter()
                .map(|(&id, sender)| (id, sender.tally()))
                .collect::<Vec<_>>()
        });
        let mut s = lock.lock().expect("NDI state");
        s.sent = upto;
        let sent_at = Instant::now();
        for i in delivered.drain(..) {
            if let Some(o) = s.outputs.get_mut(&i) {
                o.last_video = Some(sent_at);
                o.pending_since = o.waiting.video.as_ref().map(|_| sent_at);
            }
        }
        for (i, t) in tally.into_iter().flatten() {
            if let Some(output) = s.outputs.get_mut(&i) {
                output.tally = t;
            }
        }
        wake.notify_all();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_refused_sender_retries_without_blocking_or_reopening_a_replaced_output() {
        let shared = (Mutex::new(State::default()), Condvar::new());
        let id = shared.0.lock().unwrap().open();
        let mut calls = 0;
        open_sender(&shared, id, Duration::ZERO, || {
            calls += 1;
            let mut state = shared.0.try_lock().expect("other outputs can still queue");
            if calls == 2 {
                state.close(id);
                assert_ne!(state.open(), id);
            }
            assert!(calls <= 2);
            Err("network unavailable")
        });
        assert_eq!(calls, 2);
        assert!(shared.0.lock().unwrap().made.is_empty());
    }

    #[test]
    fn independent_workers_keep_video_and_audio_with_their_screen_after_replacement() {
        // Hold both workers still so each queued packet can be inspected.
        let workers = (0..2).map(|_| {
            let mut state = State::default();
            state.open();
            state.open();
            Worker { shared: Arc::new((Mutex::new(state), Condvar::new())), thread: None }
        }).collect();
        let out = NdiOut { workers };
        out.close(1);
        let mut lane = out.workers[1].shared.0.lock().unwrap();
        assert_eq!(lane.open(), 2);
        lane.outputs.get_mut(&2).unwrap().dropped = 7;
        drop(lane);
        out.send([5, 3, 1, 0, 2].into_iter().map(|id| {
            let timecode = id as i64;
            let v = Video { data: Arc::new(vec![0; 8]), width: 4, height: 1, alpha: false,
                timecode, rate: (60, 1) };
            let a = Audio { planar: vec![0.0; 2], samples: 1, timecode };
            (id, Some(v), Some(a))
        }).collect(), false);
        for (i, worker) in out.workers.iter().enumerate() {
            let lane = worker.shared.0.lock().unwrap();
            assert_eq!(lane.outputs.len(), 2);
            for (slot, screen) in &lane.outputs {
                let expected = (2 * slot + i) as i64;
                assert_eq!(screen.waiting.video.as_ref().unwrap().timecode, expected);
                assert_eq!(screen.audio.blocks[0].timecode, expected);
            }
        }
        assert_eq!(out.state(5).1, 7);
        assert_eq!(out.state(1).1, 0);
    }

    #[test]
    fn only_sustained_video_loss_with_a_receiver_raises_a_warning() {
        let mut window = VideoWindow::default();
        let start = Instant::now();
        let at = |second| start + Duration::from_secs(second);
        assert_eq!(window.overrun(start, false, 120), 0);
        assert_eq!(window.overrun(at(1), true, 200), 0);
        for _ in 0..600 { window.submitted(0); }
        assert_eq!(window.overrun(at(20), true, 206), 0);
        assert_eq!(window.overrun(at(21), true, 206), 0); // exactly 1%
        for _ in 0..600 { window.submitted(0); }
        assert_eq!(window.overrun(at(41), true, 221), 25);
        for _ in 0..600 { window.submitted(0); }
        assert_eq!(window.overrun(at(61), true, 221), 0);
        assert_eq!(window.overrun(at(62), false, 600), 0);
        assert_eq!(window.overrun(at(63), true, 600), 0);
        for _ in 0..20 { window.submitted(0); }
        assert_eq!(window.overrun(at(83), true, 601), 0); // occasional still
        assert_eq!(window.overrun(at(84), true, 0), 0); // a new sender
    }

    /// OBS's clock for a buffered source (ready_async_frame, libobs/obs-source.c 33.0.3), in 100 ns.
    #[derive(Default)]
    struct Obs {
        waiting: VecDeque<(i64, usize)>,
        clock: Option<i64>,
        shown: usize,
    }

    impl Obs {
        fn tick(&mut self, frame: i64) {
            let Some(&(next, _)) = self.waiting.front() else { return };
            let ready = match self.clock {
                Some(at) if at.abs_diff(next) <= 2 * SECOND as u64 => {
                    self.clock = Some(at + frame);
                    at + frame >= next
                }
                _ => {
                    self.clock = Some(next);
                    true
                }
            };
            if ready {
                self.shown = self.waiting.pop_front().unwrap().1;
            }
        }
    }

    #[test]
    fn a_held_picture_goes_out_once_a_second_and_never_delays_the_next_slide_in_obs() {
        let frame = SECOND / 60;
        for gap in [1_usize, 2, 3, 30, 59, 60, 61, 62, 119, 120, 121, 300] {
            let (mut cadence, mut obs, mut sent) = (Cadence::default(), Obs::default(), 0);
            let (mut picture, mut late) = (0, 0);
            for n in 0..3000 {
                let changed = n % gap == 0;
                picture += usize::from(changed);
                if let Some(shift) = cadence.next(changed, false, 1, 60) {
                    obs.waiting.push_back((n as i64 * frame + shift, picture));
                    sent += 1;
                }
                obs.tick(frame);
                late = if obs.shown == picture { 0 } else { late + 1 };
                assert!(late <= 1, "a change every {gap} frames is {late} frames late at {n}");
            }
            // each change, the frame after it, then one a second
            let most = (3000 / gap + 1) * (1 + (gap - 1).div_ceil(60));
            assert!(sent <= most, "{sent} frames for a change every {gap}");
        }
    }

    #[test]
    fn a_new_receiver_gets_the_held_picture_at_once_and_an_unheard_one_is_sent_once_a_second() {
        let mut c = Cadence::default();
        assert_eq!(c.next(true, false, 1, 60), Some(0));
        assert!(c.next(false, false, 1, 60).is_some());
        assert_eq!((0..50).filter(|_| c.next(false, false, 1, 60).is_some()).count(), 0);
        assert!(c.next(false, false, 2, 60).is_some());
        assert_eq!((0..600).filter(|n| c.next(n % 2 == 0, true, 0, 60).is_some()).count(), 10);
        assert_eq!((0..600).filter(|_| c.next(false, true, 1, 60) == Some(0)).count(), 600);
    }

    #[test]
    fn skipped_deadlines_and_replaced_frames_share_the_same_budget() {
        let start = Instant::now();
        let at = |second| start + Duration::from_secs(second);
        let mut window = VideoWindow::default();
        window.submitted(90); // no receiver yet
        assert_eq!(window.overrun(start, true, 15), 0);
        for _ in 0..590 { window.submitted(0); }
        window.submitted(9); // 600 scheduled, 591 submitted, 6 then replaced
        assert_eq!(window.overrun(at(20), true, 21), 25);
        for _ in 0..1199 { window.submitted(0); }
        window.submitted(20); // no queue loss, only missed deadlines
        assert_eq!(window.overrun(at(40), true, 21), 16);
        for _ in 0..600 { window.submitted(0); }
        assert_eq!(window.overrun(at(60), true, 21), 0);
    }

    // When the NDI thread falls behind, the newest frame of a screen wins and the one it replaced
    // counts as dropped; sound survives a short stall.
    #[test]
    fn newest_frame_wins_and_sound_is_kept() {
        let mut s = State::default();
        let first = s.open();
        let second = s.open();
        let video = |timecode| Video {
            data: Arc::new(vec![0; 8]),
            width: 4,
            height: 1,
            alpha: false,
            timecode,
            rate: (30000, 1001),
        };
        let audio = |timecode| Audio {
            planar: vec![0.0; 4],
            samples: 2,
            timecode,
        };
        s.hand_over(vec![
            (first, Some(video(1)), Some(audio(1))),
            (second, None, None),
        ]);
        let n = s.hand_over(vec![
            (first, Some(video(2)), Some(audio(2))),
            (second, Some(video(2)), None),
        ]);
        assert_eq!(n, 2);
        let (first, second) = (&s.outputs[&first], &s.outputs[&second]);
        assert_eq!((first.dropped, second.dropped), (1, 0));
        assert_eq!(first.waiting.video.as_ref().map(|v| v.timecode), Some(2));
        assert_eq!(first.audio.blocks.len(), 2);
        assert_eq!(second.waiting.video.as_ref().map(|v| v.timecode), Some(2));
    }

    #[test]
    fn adjacent_frames_share_a_burst_but_never_wait_for_it() {
        let mut output = Output::default();
        let t = Instant::now();
        let video = |timecode| Video {
            data: Arc::new(vec![0; 8]), width: 4, height: 1, alpha: false,
            timecode, rate: (30_000, 1001),
        };
        output.queue_video(video(0), t);
        let single = output.take(t);
        assert_eq!(single.video.unwrap().timecode, 0);
        assert!(single.burst.is_none());
        output.queue_video(video(333_666), t);
        output.queue_video(video(667_333), t + Duration::from_millis(12));
        let pair = output.take(t + Duration::from_millis(18));
        assert_eq!(pair.burst.unwrap().0.timecode, 333_666);
        assert_eq!(pair.video.unwrap().timecode, 667_333);
        assert_eq!(output.dropped, 0);

        output.queue_video(video(1_001_000), t);
        output.queue_video(video(1_334_666), t + Duration::from_millis(12));
        let late = output.take(t + Duration::from_millis(34));
        assert!(late.burst.is_none());
        assert_eq!(late.video.unwrap().timecode, 1_334_666);
        assert_eq!(output.dropped, 1);
        for n in 0..5 {
            output.queue_video(video(n * 333_666), t);
        }
        let latest = output.take(t);
        assert_eq!(latest.burst.unwrap().0.timecode, 3 * 333_666);
        assert_eq!(latest.video.unwrap().timecode, 4 * 333_666);
        assert_eq!(output.dropped, 4);
    }

    #[test]
    fn a_stalled_sender_keeps_only_recent_audio() {
        let mut s = State::default();
        let id = s.open();
        for timecode in 0..120 {
            s.hand_over(vec![(
                id,
                None,
                Some(Audio {
                    planar: vec![0.0; 3200],
                    samples: 1600,
                    timecode,
                }),
            )]);
        }
        let waiting = &s.outputs[&id].audio;
        assert_eq!(waiting.samples, 24_000);
        assert_eq!(waiting.blocks.front().unwrap().timecode, 105);
        assert_eq!(waiting.blocks.back().unwrap().timecode, 119);
        assert_eq!(waiting.skipped, 168_000);
    }

    #[test]
    fn a_long_mixer_block_retains_both_planes_and_advances_its_timestamp() {
        let mut q = AudioQueue::default();
        let now = Instant::now();
        q.push(Audio { planar: vec![0.0; 3200], samples: 1600, timecode: 0 });
        // Reproduce the 36,837-sample block seen in the three-output run.
        let n = 36_837;
        q.push(Audio {
            planar: (0..2 * n).map(|i| i as f32).collect(),
            samples: n,
            timecode: 400_000,
        });
        let (kept, skipped) = q.drain(now);
        assert_eq!(skipped, 1600 + 12_837);
        assert_eq!(kept.len(), 1);
        let tail = &kept[0];
        assert_eq!(tail.samples, 24_000);
        assert_eq!(tail.planar.len(), 48_000);
        assert_eq!(tail.timecode, 400_000 + 2_674_375);
        for i in 0..24_000 {
            assert_eq!(tail.planar[i], (12_837 + i) as f32);
            assert_eq!(tail.planar[24_000 + i], (n + 12_837 + i) as f32);
        }
        assert_eq!(q.drain(now).1, 0);
        assert_eq!(q.recent_gap(now + Duration::from_secs(59)), skipped as u64);
        assert_eq!(q.recent_gap(now + Duration::from_secs(60)), 0);
    }

    #[test]
    fn closing_output_releases_its_queue_and_id_is_not_reused() {
        let mut s = State::default();
        let kept = s.open();
        for _ in 0..128 {
            let id = s.open();
            s.close(id);
            assert_eq!(s.retire.pop(), Some(id));
            assert_eq!(s.outputs.len(), 1);
            assert!(!s.outputs.contains_key(&id));
            assert!(s.next_output > id);
        }
        assert!(s.outputs.contains_key(&kept));
    }
}
