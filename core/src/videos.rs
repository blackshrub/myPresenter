//! Videos opened on worker threads, since opening one blocks for 25 ms to a second while the
//! decoder starts, and kept in a small LRU (each open video holds a decoder thread and its frames).
//! A newly opened video waits on its first frame until it is drawn, then plays from its beginning.

use crate::check::{Files, Source};
use renderer::video::{Clip, HwVideo, VideoSource};
use renderer::{MediaId, Renderer};
use std::collections::{HashMap, VecDeque};
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{Receiver, Sender, channel};
use std::thread::JoinHandle;

/// Open videos kept at once: backgrounds and slide videos together.
const MAX_VIDEOS: usize = 4;
const OPENERS: usize = 2;
const RECENT_REPORTS: usize = 128;

enum State {
    Opening(u64, String),
    Ready(MediaId, Source),
    Missing(Source),
}

struct Job {
    ticket: u64,
    key: String,
    path: String,
    fps: f64,
    clip: Clip,
    hw: Option<HwVideo>,
}

pub struct Videos {
    entries: HashMap<String, (State, u64)>, // key -> state, last use
    prepared_edit: Option<String>,
    draft: Option<crate::draft_output::DraftFiles>,
    /// The list of cameras (cameras::version) that refused ones were tried with.
    cameras: u64,
    tick: u64,
    jobs: Option<Sender<Job>>,
    // Workers only receive a job when a slot is free. Until then jobs
    // can be cancelled or promoted without blocking the frame thread.
    in_flight: usize,
    pending: VecDeque<Job>,
    done: Receiver<(String, u64, Source, Result<VideoSource, String>)>,
    closing: Arc<AtomicBool>,
    workers: Vec<JoinHandle<()>>,
    /// Recent video opens (codec and decode path), for reports.
    pub info: VecDeque<String>,
}

impl Default for Videos {
    fn default() -> Self {
        let (jobs, queue) = channel::<Job>();
        let (out, done) = channel();
        let queue = std::sync::Arc::new(std::sync::Mutex::new(queue));
        let closing = Arc::new(AtomicBool::new(false));
        let mut workers = Vec::with_capacity(OPENERS);
        for i in 0..OPENERS {
            let (queue, out, closing) = (queue.clone(), out.clone(), closing.clone());
            workers.push(
                std::thread::Builder::new()
                    .name(format!("video opener {i}"))
                    .spawn(move || {
                        loop {
                            let Ok(job) = queue.lock().expect("open queue").recv() else {
                                return;
                            };
                            if closing.load(Ordering::Relaxed) {
                                return;
                            }
                            let source = Source::read(&job.path);
                            let opened = if job.path == crate::laptop::KEY {
                                Ok(crate::laptop::input().video_source())
                            } else if crate::cameras::is_camera(&job.path) {
                                crate::cameras::view(&job.path)
                            } else {
                                renderer::video::guarded(|| VideoSource::open_clip(
                                    std::path::Path::new(&job.path),
                                    job.fps,
                                    job.hw,
                                    job.clip,
                                ))
                            };
                            if out.send((job.key, job.ticket, source, opened)).is_err() {
                                return;
                            }
                        }
                    })
                    .expect("opener thread"),
            );
        }
        Self {
            entries: HashMap::new(),
            prepared_edit: None,
            draft: None,
            cameras: 0,
            tick: 0,
            jobs: Some(jobs),
            in_flight: 0,
            pending: VecDeque::new(),
            done,
            closing,
            workers,
            info: VecDeque::new(),
        }
    }
}

impl Drop for Videos {
    fn drop(&mut self) {
        self.closing.store(true, Ordering::Relaxed);
        drop(self.jobs.take());
        for worker in self.workers.drain(..) {
            let _ = worker.join();
        }
        for (_, _, _, source) in self.done.try_iter() {
            if let Ok(source) = source {
                let _ = source.retire().join();
            }
        }
    }
}

impl Videos {
    fn dispatch(&mut self) {
        if self.pending.is_empty() { return; }
        self.pending.retain(|job| {
            matches!(self.entries.get(&job.key), Some((State::Opening(ticket, _), _)) if *ticket == job.ticket)
        });
        // Live and Next take precedence over a saved edit. If the operator
        // scrubs across cards, open the most recently requested one first.
        let priority = |job: &Job| (
            self.prepared_edit.as_ref() != Some(&job.key),
            self.entries[&job.key].1,
        );
        self.pending.make_contiguous().sort_unstable_by_key(priority);
        while self.in_flight < OPENERS {
            let Some(job) = self.pending.pop_back() else { break; };
            if let Err(stopped) = self.jobs.as_ref().expect("active opener").send(job) {
                self.entries.remove(&stopped.0.key);
                break;
            }
            self.in_flight += 1;
        }
        // Jobs dropped here have not started a thread or opened a file.
        // A later real request can immediately ask for them again.
        while self.pending.len() > MAX_VIDEOS {
            let job = self.pending.pop_front().unwrap();
            self.entries.remove(&job.key);
        }
    }

    pub(crate) fn refresh(&mut self, files: &Files, r: &mut Renderer) -> bool {
        let before = self.entries.len();
        self.entries.retain(|_, (state, _)| match state {
            State::Ready(id, source) if source.changed(files) => {
                r.unload(*id);
                false
            }
            State::Missing(source) => !source.changed(files),
            State::Opening(_, path) => !files.contains_key(path),
            _ => true,
        });
        self.entries.len() != before
    }

    pub(crate) fn begin_draft(&mut self) {
        self.draft.get_or_insert_default().begin(|key| self.entries.contains_key(key));
    }

    pub(crate) fn draft_status(&self, r: &Renderer) -> (bool, bool) {
        let (mut pending, mut missing) = (false, false);
        if let Some(draft) = &self.draft {
            for key in draft.requested() {
                let id = self.id(key);
                let failed = self.missing(key) || id.is_some_and(|id| r.video_failed(id));
                pending |= !failed && (self.opening(key) || id.is_some_and(|id| !r.video_ready(id)));
                missing |= failed;
            }
        }
        (pending, missing)
    }

    /// The video's id once it is open; None while it opens (opening starts on the first call) or
    /// when the file cannot be opened. `key` names the use (a background, one slide's video), so the
    /// same file can play in two places.
    pub fn want(
        &mut self,
        key: &str,
        path: &str,
        fps: f64,
        clip: Clip,
        r: &Renderer,
    ) -> Option<MediaId> {
        if self.prepared_edit.as_deref() == Some(key) {
            self.prepared_edit = None; // the live or queued card now owns it
        }
        if let Some(draft) = &mut self.draft
            && draft.changed(key, path, Some(clip))
            && let Some((State::Ready(id, _), _)) = self.entries.remove(key)
        {
            draft.retire(id);
        }
        self.tick += 1;
        let tick = self.tick;
        let entry = self.entries.entry(key.to_owned()).or_insert_with(|| {
            let job = Job {
                ticket: tick,
                key: key.to_owned(),
                path: path.to_owned(),
                fps,
                clip,
                hw: r.video_device(),
            };
            self.pending.push_back(job);
            (State::Opening(tick, path.to_owned()), tick)
        });
        entry.1 = tick;
        let id = match entry.0 {
            State::Ready(id, _) => Some(id),
            _ => None,
        };
        if self.in_flight < OPENERS || self.pending.len() > MAX_VIDEOS {
            self.dispatch();
        }
        id
    }

    /// The id of an open video, without marking it used or opening it.
    pub fn id(&self, key: &str) -> Option<MediaId> {
        match self.entries.get(key) {
            Some((State::Ready(id, _), _)) => Some(*id),
            _ => None,
        }
    }

    pub fn missing(&self, key: &str) -> bool {
        matches!(self.entries.get(key), Some((State::Missing(_), _)))
    }

    /// Still opening (as opposed to open, or unreadable).
    pub fn opening(&self, key: &str) -> bool {
        matches!(self.entries.get(key), Some((State::Opening(..), _)))
    }

    /// Closes a slide video that has been on screen, so the next want() opens it again and its slide
    /// plays it from the beginning, as each time a slide goes live in ProPresenter. The speaker's
    /// laptop has no beginning: its view closes only with the picture of a share that has ended.
    /// False while a screen still shows it: try again later.
    pub fn restart_if_shown(&mut self, key: &str, now: f64, r: &mut Renderer) -> bool {
        if let Some((State::Ready(id, _), _)) = self.entries.get(key) {
            let again = if r.video_live(*id) {
                r.video_ready(*id) && !crate::laptop::input().showing()
            } else {
                r.video_shown(*id)
            };
            if again || r.video_failed(*id) {
                if r.video_last_shown(*id).is_some_and(|t| now - t < 0.5) { return false; }
                r.unload(*id);
                self.entries.remove(key);
            }
        } else if self.missing(key) {
            self.entries.remove(key);
        }
        true
    }

    /// Takes videos that finished opening; closes the least recently used past MAX_VIDEOS.
    pub fn poll(&mut self, r: &mut Renderer) {
        if let Some(draft) = &mut self.draft { draft.release(r); }
        let cameras = crate::cameras::version();
        if std::mem::replace(&mut self.cameras, cameras) != cameras {
            // A camera that was not in the settings can be there now, and one that is gone shows no more.
            self.entries.retain(|key, (state, _)| {
                let Some(path) = key.strip_prefix("bg:").filter(|p| crate::cameras::is_camera(p)) else { return true };
                match state {
                    State::Ready(id, _) if crate::cameras::name(path).is_none() => { r.unload(*id); false }
                    State::Missing(_) => false,
                    _ => true,
                }
            });
        }
        while let Ok((key, ticket, origin, opened)) = self.done.try_recv() {
            self.in_flight -= 1;
            let Some(entry) = self.entries.get_mut(&key)
                .filter(|(state, _)| matches!(state, State::Opening(id, _) if *id == ticket)) else {
                // An earlier request for this key can finish after its replacement.
                if let Ok(source) = opened { let _ = source.retire(); }
                continue;
            };
            entry.0 = match opened {
                Ok(source) => {
                    let (id, info) = r.add_video(source);
                    if self.info.len() == RECENT_REPORTS {
                        self.info.pop_front();
                    }
                    self.info.push_back(format!("{key}: {info}"));
                    State::Ready(id, origin)
                }
                Err(e) => {
                    eprintln!("video not shown: {key}: {e}");
                    State::Missing(origin)
                }
            };
        }
        self.dispatch();
        while self.loaded() > MAX_VIDEOS {
            let oldest = self
                .entries
                .iter()
                .filter(|(_, e)| matches!(e.0, State::Ready(..)))
                .min_by_key(|(k, e)| (self.prepared_edit.as_ref() != Some(*k), e.1))
                .map(|(k, _)| k.clone())
                .expect("a video to close");
            if let Some((State::Ready(id, _), _)) = self.entries.remove(&oldest) {
                r.unload(id); // its decoder thread stops
            }
        }
    }

    /// Do not keep decoding a loop for the rest of the service just because
    /// it once appeared on screen. A short grace period covers transitions
    /// and quick reversals. Preloaded clips have no last frame and stay primed.
    pub fn retire_idle(&mut self, r: &mut Renderer, now: f64, keep: impl Fn(&str) -> bool) -> bool {
        let mut changed = false;
        self.entries.retain(|key, (state, _)| {
            if let State::Ready(id, _) = *state
                && r.video_last_shown(id).is_some_and(|t| now - t >= 0.5)
                && !keep(key)
            {
                r.unload(id);
                changed = true;
                return false;
            }
            true
        });
        changed
    }

    /// Keep at most one supersedable edit. A stale worker result cannot
    /// replace a newer trim because poll checks the opener ticket.
    pub(crate) fn prepare_edit(&mut self, edit: Option<(String, &str, Clip)>, fps: f64, r: &mut Renderer) {
        if let Some(previous) = &self.prepared_edit {
            if edit.as_ref().is_some_and(|(key, _, _)| key == previous) && self.entries.contains_key(previous) {
                return;
            }
            if let Some((State::Ready(id, _), _)) = self.entries.remove(previous) {
                r.unload(id);
            }
            self.prepared_edit = None;
        }
        let Some((key, path, clip)) = edit else { return; };
        if self.entries.contains_key(&key) ||
            self.entries.values().filter(|(state, _)| !matches!(state, State::Missing(_))).count() >= MAX_VIDEOS {
            return;
        }
        self.want(&key, path, fps, clip, r);
        self.prepared_edit = Some(key);
    }

    /// Videos open now.
    pub fn loaded(&self) -> usize {
        self.entries
            .values()
            .filter(|e| matches!(e.0, State::Ready(..)))
            .count()
    }
}

pub use engine::model::is_video;

#[cfg(test)]
mod tests {
    use super::*;
    use renderer::{Fill, Scene, SlideState, Transition};

    #[test]
    fn quick_switches_bound_the_queue_and_cancel_superseded_work() {
        let mut videos = Videos::default();
        // Occupy both slots without touching the GPU or filesystem.
        videos.in_flight = OPENERS;
        for ticket in 1..=100 {
            let key = ticket.to_string();
            videos.entries.insert(key.clone(), (State::Opening(ticket, String::new()), ticket));
            videos.pending.push_back(Job {
                ticket, key, path: String::new(), fps: 30., clip: Clip::default(), hw: None,
            });
            videos.dispatch();
        }
        assert_eq!(videos.pending.len(), MAX_VIDEOS);
        assert_eq!(videos.entries.len(), MAX_VIDEOS);
        videos.prepared_edit = Some("100".into());
        videos.entries.remove("99"); // cancelled
        videos.entries.get_mut("97").unwrap().1 = 101; // taken live
        videos.dispatch();
        assert_eq!(videos.pending.iter().map(|j| j.ticket).collect::<Vec<_>>(), [100, 98, 97]);
    }

    #[test]
    #[ignore = "requires Vulkan Video and ffmpeg with 10-bit libx264 on PATH"]
    fn first_frame_fallback_and_loop_retirement() {
        let mut r = Renderer::new(
            include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(),
            false,
        );
        assert!(r.hardware_video());
        let path = std::env::temp_dir().join(format!("mp-profile-{}.mp4", std::process::id()));
        for format in ["yuv420p10le", "yuv444p", "yuv420p"] {
            let status = std::process::Command::new("ffmpeg")
                .args([
                    "-v",
                    "error",
                    "-f",
                    "lavfi",
                    "-i",
                    "testsrc2=s=640x360:r=30",
                    "-frames:v",
                    "24",
                    "-c:v",
                    "libx264",
                    "-threads",
                    "2",
                    "-pix_fmt",
                    format,
                    "-y",
                ])
                .arg(&path)
                .status()
                .unwrap();
            assert!(status.success());
            let mut video = VideoSource::open_with(&path, 30.0, r.video_device(), false).unwrap();
            assert!(video.prime().is_some(), "no first frame for {format}");
            assert_eq!(video.accelerated, format == "yuv420p");
            assert_eq!(
                video.info.contains("hardware decode"),
                format == "yuv420p",
                "{}",
                video.info
            );
            video.retire().join().unwrap();
        }

        let mut videos = Videos::default();
        let mut out = r.output(320, 180);
        for (n, key) in ["old", "live", "sound", "next"].iter().enumerate() {
            let (id, _) = r.load_video(&path, 30.0).unwrap();
            videos
                .entries
                .insert(key.to_string(), (State::Ready(id, Source::read(path.to_str().unwrap())), n as u64));
        }
        let scene = |id| Scene {
            background: Some(Fill::Media(id)),
            slide_media: &[],
            slide: SlideState {
                current: None,
                previous: None,
                progress: 1.0,
                transition: Transition::Cut,
            },
            props: None,
            message: None,
            backdrop: None,
            column: &[],
        };
        r.update(10.0);
        for key in ["old", "live", "sound"] {
            r.render(&mut out, &scene(videos.id(key).unwrap()));
        }
        r.update(10.4);
        assert!(!videos.retire_idle(&mut r, 10.4, |_| false));
        assert_eq!(videos.loaded(), 4);
        let file = path.to_str().unwrap();
        let cut = Clip { start_ms: 200, end_ms: Some(650), looping: true };
        videos.prepare_edit(Some(("pending".into(), file, cut)), 30., &mut r);
        assert!(!videos.entries.contains_key("pending"), "an edit cannot evict a live or queued video");
        r.render(&mut out, &scene(videos.id("live").unwrap()));
        r.update(10.6);
        assert!(videos.retire_idle(&mut r, 10.6, |key| key == "sound"));
        assert_eq!(videos.loaded(), 3);
        assert!(videos.id("old").is_none());
        assert!(r.video_epoch(videos.id("next").unwrap()).is_none());
        videos.prepare_edit(Some(("superseded".into(), file, Clip::default())), 30., &mut r);
        videos.prepare_edit(Some(("pending".into(), file, cut)), 30., &mut r);
        let deadline = std::time::Instant::now() + std::time::Duration::from_secs(10);
        while videos.opening("pending") && std::time::Instant::now() < deadline {
            std::thread::sleep(std::time::Duration::from_millis(5));
            videos.poll(&mut r);
        }
        assert!(!videos.entries.contains_key("superseded"));
        let pending = videos.id("pending").unwrap();
        assert!(r.video_epoch(pending).is_none(), "the saved version started before the operator took it");
        assert_eq!(videos.want("pending", file, 30., cut, &r), Some(pending));
        videos.prepare_edit(None, 30., &mut r);
        assert_eq!(videos.id("pending"), Some(pending), "a take keeps its primed decoder");
        r.wait();
        drop(videos);
        drop(r);
        let _ = std::fs::remove_file(path);
    }
}
