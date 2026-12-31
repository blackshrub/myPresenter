//! What should sound, made so every frame: the sound of each video on air, from the clock time the
//! video showed its first frame, and the audio track on air. Files open on a worker thread (opening
//! takes up to a few hundred ms); the mixer itself runs on the frame thread (audio::Engine).

use audio::{Engine, Route, Source};
use renderer::{MediaId, Renderer};
use std::collections::{HashMap, HashSet};
use std::sync::mpsc::{Receiver, Sender, channel};

/// Starting or stopping music, including a change of segment. The two fades overlap.
const MUSIC_FADE: f64 = 3.0;
/// A video's own sound fades in and out over this at its ends and when its slide leaves the air.
const VIDEO_EDGE: f64 = 0.15;
/// The audio track (walk-in music) fades out and pauses while a video's own sound plays, then comes
/// back where it stopped (owner, 2026-12-11).
const MUSIC_OUT: f64 = 1.0;
const MUSIC_IN: f64 = 1.5;

/// Read the start of an audio file for import or readiness, below Live priority.
pub fn probe(path: &std::path::Path) -> Result<Source, String> {
    Source::open_clip_with_setup(path, 30., false, 0, None, crate::system::awaited_thread)
}

/// Only a change of song within the same run of a segment uses the playlist setting.
#[derive(Clone, Copy)]
pub struct Playlist {
    pub started: f64,
    pub crossfade: f64,
    pub has_next: bool,
}

/// A sound that should be on air. `video`: the picture it belongs to, which sets its start; None
/// starts it as soon as it is open (an audio track).
#[derive(Clone)]
pub struct Want {
    pub key: String,
    pub path: String,
    pub looping: bool,
    pub video: Option<MediaId>,
    pub playlist: Option<Playlist>,
    pub playback: engine::model::MediaPlayback,
}

enum State {
    Opening,
    /// No sound in the file, or unreadable.
    Silent,
    Armed(u64),
    Playing(u64),
}

type Opened = (String, Option<MediaId>, Result<Source, String>);

pub struct Sound {
    pub mixer: Engine,
    routes: Vec<Route>,
    jobs: Sender<Want>,
    done: Receiver<Opened>,
    sounds: HashMap<String, (State, Option<MediaId>)>,
    /// The audio track is paused for a video's sound.
    ducked: bool,
    /// The music is fading but the next video is not on air yet.
    fading_ahead: bool,
    /// Tracks fading out into the next one (a crossfade can last 20 s).
    leaving: Vec<u64>,
    /// Remember the last track that actually started while its replacement opens.
    music_segment: Option<f64>,
    /// The master frame rate new sounds are opened for (f64 bits; the opener thread reads it).
    fps: std::sync::Arc<std::sync::atomic::AtomicU64>,
}

impl Sound {
    /// `routes`: the outputs every sound goes to (NDI screens, a device).
    pub fn new(mixer: Engine, routes: Vec<Route>, fps: f64) -> Self {
        let (jobs, queue) = channel::<Want>();
        let (out, done) = channel();
        let rate = std::sync::Arc::new(std::sync::atomic::AtomicU64::new(fps.to_bits()));
        let opener_rate = rate.clone();
        std::thread::Builder::new()
            .name("sound opener".into())
            .spawn(move || {
                crate::system::live_thread();
                for Want { key, path, looping, video, playback, .. } in queue {
                    let fps =
                        f64::from_bits(opener_rate.load(std::sync::atomic::Ordering::Relaxed));
                    let open = move |path: &str| Source::open_clip_with_setup(
                        std::path::Path::new(path), fps, looping, playback.start_ms, playback.end_ms,
                        crate::system::live_thread,
                    );
                    if engine::model::is_music_link(&path) {
                        // a YouTube song plays from its downloaded file; one not downloaded yet is
                        // downloaded first, on its own thread, never holding a video's sound behind it
                        let out = out.clone();
                        std::thread::spawn(move || {
                            crate::system::live_thread();
                            let opened = crate::music::wait(&path).and_then(|file| {
                                open(&file.to_string_lossy()).inspect_err(|_| crate::music::forget(&path))
                            });
                            let _ = out.send((key, video, opened));
                        });
                        continue;
                    }
                    let opened = if let Some(share) = crate::laptop::share_in(&path) {
                        Ok(crate::laptop::input().audio(share))
                    } else {
                        open(&path)
                    };
                    if out.send((key, video, opened)).is_err() {
                        return;
                    }
                }
            })
            .expect("sound opener thread");
        Self {
            mixer,
            routes,
            jobs,
            done,
            sounds: HashMap::new(),
            ducked: false,
            fading_ahead: false,
            leaving: Vec::new(),
            music_segment: None,
            fps: rate,
        }
    }

    /// The master frame rate changed: sounds opened from now on follow it (one playing keeps its own).
    pub fn set_fps(&self, fps: f64) {
        self.fps
            .store(fps.to_bits(), std::sync::atomic::Ordering::Relaxed);
    }

    /// The outputs every sound goes to, playing ones included (NDI sound turned on or off, NDI
    /// screens added or taken away).
    pub fn set_routes(&mut self, routes: Vec<Route>) {
        self.mixer.reroute(&routes);
        self.routes = routes;
    }

    /// The sounds playing now: (key, seconds played, length when known). Keys start with "track:"
    /// for the audio track, "bg:" or "slide:" for video sound.
    pub fn playing(&self) -> Vec<(&str, f64, Option<f64>)> {
        let status = self.mixer.status();
        self.sounds
            .iter()
            .filter_map(|(key, (state, _))| {
                let State::Playing(id) = state else {
                    return None;
                };
                let s = status.iter().find(|s| s.id == *id)?;
                Some((key.as_str(), s.media_time, s.duration))
            })
            .collect()
    }

    /// Even a very short clip gets to play before the next one starts.
    pub fn crossfade_due(&self, key: &str, seconds: f64) -> bool {
        if self.ducked || seconds <= 0. { return false; }
        let Some((State::Playing(id), _)) = self.sounds.get(key) else { return false };
        self.mixer.status().into_iter().any(|s| s.id == *id &&
            s.duration.is_some_and(|d| d - s.media_time <= seconds.min(d / 2.)))
    }

    /// Whether the sound was asked for already (opening, playing or ended).
    pub fn knows(&self, key: &str) -> bool {
        self.sounds.contains_key(key)
    }

    /// None while opening, armed, paused or playing. A failed track can be
    /// skipped without repeatedly asking the worker to open the same bad file.
    pub fn track_ended(&self, key: &str) -> Option<bool> {
        match &self.sounds.get(key)?.0 {
            State::Silent => Some(true),
            State::Playing(id) if !self.mixer.has(*id) => Some(false),
            _ => None,
        }
    }

    /// Confirm the soundtrack's actual decoder state, including a track that
    /// started under a video and is waiting for its first audible sample.
    pub fn segment_status(&self, segment: &mut api::pb::SegmentState) {
        if !segment.music_active { return; }
        let Some((_, (state, _))) = self.sounds.iter().find(|(key, _)| key.starts_with("track:")) else { return; };
        segment.music_failed = matches!(state, State::Silent);
        segment.music_ready = matches!(state, State::Armed(_) | State::Playing(_));
        segment.music_paused = segment.music_ready && self.ducked && !self.fading_ahead;
    }

    /// Makes `wants` sound and fades out everything else. Call each frame before mixer.render.
    pub fn sync(&mut self, wants: &[Want], r: &Renderer, now: f64) {
        self.sync_music(wants, r, now, None, None);
    }

    pub fn sync_music(&mut self, wants: &[Want], r: &Renderer, now: f64, pause: Option<bool>, upcoming: Option<(Want, f64)>) {
        while let Ok((key, video, opened)) = self.done.try_recv() {
            let Some(entry) = self
                .sounds
                .get_mut(&key)
                .filter(|e| matches!(e.0, State::Opening) && e.1 == video)
            else {
                continue; // left the air, or its video restarted, while it opened
            };
            entry.0 = match opened {
                Ok(source) => State::Armed(self.mixer.arm(source, self.routes.clone())),
                Err(e) => {
                    if !e.contains("no audio stream") {
                        eprintln!("sound not played: {key}: {e}");
                    }
                    State::Silent
                }
            };
        }
        // Open one upcoming clip on the existing worker. Only `wants` can
        // start a source. Cancel a stale prefetch on a pause, skip or edit.
        let queued = upcoming.as_ref().map(|(want, _)| want);
        let wanted: HashSet<&str> = wants.iter().chain(queued).map(|w| w.key.as_str()).collect();
        let track = wants.iter().find(|w| w.key.starts_with("track:"));
        let playlist = track.and_then(|w| w.playlist);
        let crossfade = playlist.filter(|p| Some(p.started) == self.music_segment)
            .map_or(MUSIC_FADE, |p| p.crossfade);
        if track.is_none() {
            self.music_segment = None;
        }
        let mixer = &mut self.mixer;
        let leaving = &mut self.leaving;
        leaving.retain(|id| mixer.has(*id));
        self.sounds.retain(|key, (state, _)| {
            let keep = wanted.contains(key.as_str());
            if let (false, State::Armed(id) | State::Playing(id)) = (keep, &state) {
                let fade = if key.starts_with("track:") {
                    leaving.push(*id);
                    crossfade
                } else {
                    VIDEO_EDGE
                };
                mixer.fade(*id, 0.0, fade, true);
                println!("sound off: {key}");
            }
            keep
        });
        for w in wants.iter().chain(queued) {
            // new on air, or its video was opened again (a slide that plays its video from the start)
            if self.sounds.get(&w.key).is_none_or(|e| e.1 != w.video) {
                if let Some((State::Armed(id) | State::Playing(id), _)) = self.sounds.get(&w.key) {
                    self.mixer.fade(*id, 0.0, VIDEO_EDGE, true);
                }
                self.sounds.insert(w.key.clone(), (State::Opening, w.video));
                let _ = self.jobs.send(w.clone());
            }
        }
        // A laptop that has sent no picture yet is not on the screens: the music goes on.
        let audible = |w: &Want| w.video.is_some_and(|v| !r.video_live(v) || r.video_ready(v)) && self.sounds.get(&w.key).is_some_and(|(state, _)|
            matches!(state, State::Armed(id) | State::Playing(id) if self.mixer.has(*id)));
        let on_air = pause.unwrap_or_else(|| wants.iter().any(audible));
        // Finish the normal one-second fade *at* the timed cut. A silent
        // file never mutes the music. If the opener is late, use only the
        // remaining time. Pick the nearest frame even at fractional rates.
        // Manual cuts keep their existing fade.
        let ahead = upcoming.as_ref().filter(|(w, left)| {
            let fps = f64::from_bits(self.fps.load(std::sync::atomic::Ordering::Relaxed));
            *left <= MUSIC_OUT + 0.5 / fps && w.playback.pause_music != Some(false) && audible(w)
        });
        self.fading_ahead = !on_air && ahead.is_some();
        let ducking = on_air || self.fading_ahead;
        for w in wants {
            let entry = self.sounds.get_mut(&w.key).expect("inserted above");
            if let State::Playing(id) = entry.0 && w.video.is_none() {
                self.mixer.set_gain(id, w.playback.volume_percent.unwrap_or(100) as f32 / 100.0, false);
            }
            if let State::Armed(id) = entry.0 {
                let at = match w.video {
                    Some(v) => r.video_epoch(v), // not drawn yet: wait, so the sound starts with the picture
                    // a track waits for the video's sound to end, a sound of the slide plays with it
                    None if ducking && w.key.starts_with("track:") => None,
                    None => Some(now),
                };
                if let Some(at) = at {
                    self.mixer.set_gain(id, w.playback.volume_percent.unwrap_or(100) as f32 / 100.0, false);
                    if w.key.starts_with("track:") {
                        self.music_segment = playlist.map(|p| p.started);
                        // Reserve the second half of a short track for the outgoing
                        // crossfade. Only the last track needs its own final fade.
                        let (intro, tail) = match playlist {
                            Some(p) if p.has_next => {
                                let duration = self.mixer.status().into_iter()
                                    .find(|s| s.id == id).and_then(|s| s.duration);
                                (duration.map_or(crossfade, |d| crossfade.min(d / 2.)), 0.)
                            }
                            _ => (crossfade, MUSIC_FADE),
                        };
                        self.mixer.start_with_fades(id, at, intro, tail);
                    } else {
                        let edge = w.playback.audio_fade_ms
                            .map_or(if w.video.is_some() { VIDEO_EDGE } else { 0.0 }, |ms| f64::from(ms) / 1000.0);
                        self.mixer.start_with_edges(id, at, edge);
                    }
                    entry.0 = State::Playing(id);
                    println!("sound on: {} from {at:.3} s", w.key);
                }
            }
        }
        if ducking != self.ducked {
            self.ducked = ducking;
            if ducking {
                // never two sounds at once: a song still fading into the next one stops for the video too
                for id in self.leaving.drain(..) {
                    self.mixer.fade(id, 0.0, MUSIC_OUT, true);
                }
            }
            for (key, (state, _)) in &self.sounds {
                if let (true, State::Playing(id)) = (key.starts_with("track:"), state) {
                    if ducking {
                        self.mixer.pause(*id, ahead.map_or(MUSIC_OUT, |(_, left)| left.min(MUSIC_OUT)));
                    } else {
                        self.mixer.resume(*id, MUSIC_IN);
                    }
                    println!(
                        "sound {}: {key}",
                        if ducking { "paused" } else { "resumed" }
                    );
                }
            }
        }
    }
}

/// Peak of each of the first two channels of a planar block at `gain` (linear), in dBFS (-120 for
/// silence), and whether a sample reached full scale.
pub fn peaks(planar: &[f32], len: usize, gain: f32) -> (f32, f32, bool) {
    let ch = |c: usize| {
        planar
            .get(c * len..(c + 1) * len)
            .map_or(0.0, |s| s.iter().fold(0f32, |m, x| m.max(x.abs())))
            * gain
    };
    let (l, r) = (ch(0), ch(1));
    let db = |p: f32| if p > 1e-6 { 20.0 * p.log10() } else { -120.0 };
    (db(l), db(r), l >= 0.999 || r >= 0.999)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_long_crossfade_never_skips_a_short_or_paused_track() {
        use engine::model::{RundownSegment, SegmentMedia};
        let mut sound = Sound::new(Engine::new((30, 1)), vec![], 30.);
        let mut show = crate::show::Show::new(&Default::default(), Default::default(), 0);
        show.segment = Some(crate::segment::LiveSegment::new("run", &RundownSegment {
            media: Some(SegmentMedia {
                music_tracks: vec!["one.wav".into(), "two.wav".into()],
                music_crossfade_ms: Some(3000),
                ..Default::default()
            }),
            ..Default::default()
        }, 0.));
        show.audio = Some("one.wav".into());
        let first = show.soundtrack(&sound).unwrap();
        let id = sound.mixer.play(Source::tone(440., -18., 2.), 0., vec![]);
        sound.sounds.insert(first.key, (State::Playing(id), None));
        for n in 0..30 {
            assert_eq!(show.soundtrack(&sound).unwrap().path, "one.wav", "frame {n}");
            sound.mixer.render(n);
        }
        sound.ducked = true;
        assert_eq!(show.soundtrack(&sound).unwrap().path, "one.wav");
        sound.ducked = false;
        assert_eq!(show.soundtrack(&sound).unwrap().path, "two.wav");
    }

    #[test]
    fn music_ramps_for_three_seconds_across_segments_and_stops() {
        use engine::model::{RundownSegment, SegmentMedia};
        let r = Renderer::for_slide_check(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let mut engine = Engine::new((30, 1));
        let out = engine.add_output(2);
        let mut sound = Sound::new(engine, vec![Route::to(out)], 30.);
        let mut show = crate::show::Show::new(&Default::default(), Default::default(), 0);
        let segment = |started, tracks| crate::segment::LiveSegment::new("run", &RundownSegment {
            media: Some(SegmentMedia {
                music_tracks: tracks, music_crossfade_ms: Some(0), ..Default::default()
            }),
            ..Default::default()
        }, started);
        // Isolate each song on its own channel. Feed the mixer a constant signal
        // instead of opening files so every sample measures the actual gain.
        let rate = audio::RATE as usize;
        let arm = |sound: &mut Sound, show: &mut crate::show::Show, channel| {
            show.audio = show.segment.as_ref().unwrap().track_path().map(str::to_owned);
            let track = show.soundtrack(sound).unwrap();
            let (source, mut feed) = Source::live(1, 8 * rate, 0);
            feed.push(&vec![1.; 8 * rate]);
            let id = sound.mixer.arm(source, vec![Route { map: vec![(0, channel)], ..Route::to(out) }]);
            sound.sounds.insert(track.key, (State::Armed(id), None));
        };
        for n in 0..=450 {
            let now = n as f64 / 30.;
            match n {
                0 => {
                    show.segment = Some(segment(now, vec!["solo.wav".into()]));
                    arm(&mut sound, &mut show, 0);
                }
                120 => {
                    show.segment = Some(segment(now, vec!["one.wav".into(), "two.wav".into()]));
                    arm(&mut sound, &mut show, 1);
                }
                240 => {
                    show.segment.as_mut().unwrap().advance_track(false);
                    arm(&mut sound, &mut show, 0);
                }
                360 => {
                    show.segment = Some(segment(now, vec![]));
                    show.audio = None;
                }
                _ => {}
            }
            let track = show.soundtrack(&sound);
            sound.sync(track.as_slice(), &r, now);
            let len = sound.mixer.render(n);
            let (block, _) = sound.mixer.block(out);
            for i in 0..len {
                let gain = (((n % 120) as usize * len + i) as f32 / (3 * rate) as f32).min(1.);
                // The mixer also ramps every new source over its first block to avoid clicks.
                let ramp = if n % 120 == 0 { (i + 1) as f32 / len as f32 } else { 1. };
                let (left, right) = match n {
                    0..120 => (gain * ramp, 0.),
                    120..240 => (1. - gain, gain * ramp),
                    240..360 => (ramp, 0.), // explicit cut within the same playlist
                    _ => (1. - gain, 0.),
                };
                assert!((block[i] - left).abs() < 1e-5 && (block[len + i] - right).abs() < 1e-5,
                    "frame {n}, sample {i}: {}, {} instead of {left}, {right}", block[i], block[len + i]);
            }
        }
        assert!(sound.mixer.status().is_empty());
    }

    // The meter must read true: a full-scale sine is 0 dBFS and clips, half scale is -6 dBFS.
    #[test]
    fn peaks_are_dbfs() {
        let len = 480;
        let sine = |a: f32| (0..len).map(move |i| a * (i as f32 * 0.13).sin());
        let block: Vec<f32> = sine(1.0).chain(sine(0.5)).collect();
        let (l, r, clip) = super::peaks(&block, len, 1.0);
        assert!(l > -0.1 && (r + 6.02).abs() < 0.1 && clip, "{l} {r} {clip}");
        assert_eq!(
            super::peaks(&vec![0.0; 2 * len], len, 1.0),
            (-120.0, -120.0, false)
        );
        assert!((super::peaks(&block, len, 0.5).0 + 6.02).abs() < 0.1); // the device gain counts
    }
}
