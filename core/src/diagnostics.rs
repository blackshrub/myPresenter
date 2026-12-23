//! Bounded measurements from the renderer. Publication is best effort. The
//! frame thread never waits for a slow receiver, GPU probe or studio poll.
use api::pb::{AudioSink, BoothHealth};
use std::collections::VecDeque;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

#[derive(Clone, Default)]
pub struct Probe(Arc<Mutex<Option<(Instant, BoothHealth)>>>, Arc<std::sync::atomic::AtomicBool>, pub(crate) Arc<crate::studio::pattern::Preview>);

impl Probe {
    pub fn set_live(&self, live: bool) {
        self.1.store(live, std::sync::atomic::Ordering::Release);
        if live { self.2.cancel(); }
    }

    pub fn pattern(&self, screen: &engine::model::Screen, preview_only: impl FnOnce() -> bool) -> Option<Arc<Vec<u8>>> {
        self.2.image(screen, || !self.is_live() && preview_only())
    }

    pub fn is_live(&self) -> bool {
        self.1.load(std::sync::atomic::Ordering::Acquire)
    }

    pub fn publish(&self, sample: BoothHealth) {
        if let Ok(mut last) = self.0.try_lock() {
            *last = Some((Instant::now(), sample));
        }
    }

    pub fn latest(&self) -> Option<BoothHealth> {
        let last = self.0.lock().ok()?;
        let (at, data) = last.as_ref()?;
        if at.elapsed() > Duration::from_secs(5) {
            Some(BoothHealth {
                stale: true,
                ..Default::default()
            })
        } else {
            Some(data.clone())
        }
    }
}

/// Last ten seconds of scheduled frame slots, including those that the
/// clock skipped. Do not mix two frame rates in one budget measurement.
#[derive(Default)]
pub struct FrameWindow {
    frames: VecDeque<FrameWork>,
    work: Vec<u32>,
    slots: u32,
    budget: u32,
    audio_lost: Option<Instant>,
}

struct FrameWork {
    work_us: u32,
    readback_us: u32,
    slots: u32,
}

impl FrameWindow {
    pub fn push(&mut self, fps: f64, ms: f64, readback_ms: f64, missed: u64) {
        let budget = (1e6 / fps).round() as u32;
        if self.budget != budget {
            self.budget = budget;
            self.frames.clear();
            self.slots = 0;
        }
        let limit = (fps * 10.).round().clamp(1., 2400.) as u32;
        let slots = (missed.min(u64::from(limit - 1)) + 1) as u32;
        self.frames.push_back(FrameWork {
            work_us: (ms * 1000.).round() as u32,
            readback_us: (readback_ms * 1000.).round() as u32,
            slots,
        });
        self.slots += slots;
        while self.slots > limit {
            let Some(frame) = self.frames.front_mut() else {
                break;
            };
            let removed = frame.slots.min(self.slots - limit);
            self.slots -= removed;
            frame.slots -= removed;
            if frame.slots == 0 {
                self.frames.pop_front();
            }
        }
    }

    fn sink(&mut self, enabled: bool, playing: bool, now: Instant) -> AudioSink {
        if enabled && !playing {
            let since = self.audio_lost.get_or_insert(now);
            return if now.duration_since(*since) >= Duration::from_secs(3) {
                AudioSink::Unavailable
            } else {
                AudioSink::Starting
            };
        }
        self.audio_lost = None;
        if enabled {
            AudioSink::Playing
        } else {
            AudioSink::Disabled
        }
    }

    pub fn sample(&mut self, enabled: bool, playing: bool) -> BoothHealth {
        self.work.clear();
        self.work.extend(self.frames.iter().map(|f| f.work_us));
        // Always report the copy on the same frame, never two independent maxima.
        let peak = self.frames.iter().max_by_key(|f| f.work_us);
        let frames = self.work.len() as u32;
        let work_p99_us = if frames == 0 {
            0
        } else {
            let rank = (frames * 99).div_ceil(100) - 1;
            *self.work.select_nth_unstable(rank as usize).1
        };
        BoothHealth {
            frames,
            work_p99_us,
            peak_work_us: peak.map_or(0, |f| f.work_us),
            peak_readback_us: peak.map_or(0, |f| f.readback_us),
            frame_budget_us: self.budget,
            missed: self.slots - frames,
            audio: self.sink(enabled, playing, Instant::now()).into(),
            ..Default::default()
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn recent_work_is_bounded_and_retiming_starts_clean() {
        let mut window = FrameWindow::default();
        for _ in 0..610 {
            window.push(60., 9.25, 6., 0);
        }
        window.push(60., 18., 3.125, 3);
        let data = window.sample(false, false);
        assert_eq!((data.frames, data.missed, data.work_p99_us), (597, 3, 9250));
        assert_eq!((data.peak_work_us, data.peak_readback_us), (18000, 3125));
        for _ in 0..6 {
            window.push(60., 20., 7., 0);
        }
        assert_eq!(window.sample(false, false).work_p99_us, 20000);
        window.push(30., 8., 0., 0);
        assert_eq!(window.sample(false, false).peak_work_us, 8000);
        let data = window.sample(false, false);
        assert_eq!(
            (data.frames, data.missed, data.frame_budget_us),
            (1, 0, 33333)
        );
        window.push(30., 5., 0., u64::MAX);
        assert_eq!(window.sample(false, false).peak_work_us, 5000);
        assert_eq!(window.sample(false, false).missed, 299);
    }

    #[test]
    fn silent_route_is_not_a_failure_and_unplug_gets_a_grace_period() {
        let mut window = FrameWindow::default();
        let t = Instant::now();
        let later = t + Duration::from_secs(4);
        assert_eq!(window.sink(false, false, t), AudioSink::Disabled);
        assert_eq!(window.sink(true, false, t), AudioSink::Starting);
        assert_eq!(window.sink(true, false, later), AudioSink::Unavailable);
        assert_eq!(window.sink(true, true, later), AudioSink::Playing);
        assert_eq!(window.sink(true, false, later), AudioSink::Starting);
    }

    #[test]
    fn busy_reader_does_not_block_and_old_samples_are_not_reused() {
        let probe = Probe::default();
        assert!(probe.latest().is_none());
        let mut guard = probe.0.lock().unwrap();
        probe.publish(BoothHealth::default());
        assert!(guard.is_none());
        *guard = Some((
            Instant::now() - Duration::from_secs(6),
            BoothHealth {
                failed_videos: 3,
                ..Default::default()
            },
        ));
        drop(guard);
        let last = probe.latest().unwrap();
        assert!(last.stale);
        assert_eq!(last.failed_videos, 0);
    }
}
