//! Settings are latched when a card goes live. A segment owns one soundtrack and
//! one clock, even when the operator skips cards or the sequence wraps.
use api::pb::{self, segment_control::Action};
use engine::model::{self as m, Item, MediaEnd, PlaylistItem};
use std::sync::Arc;

#[derive(Clone, Copy, PartialEq)]
enum TimerLayer {
    Visible,
    Hidden,
    Cleared,
}

/// What Clear all switched off. The timer keeps its layer, its clock and when that started.
#[derive(Clone, Copy, Default)]
struct Cleared {
    music: bool,
    background: bool,
    logo: bool,
    timer: Option<(TimerLayer, f64, Option<f64>)>,
}

#[derive(Clone)]
pub(crate) struct LiveSegment {
    pub rundown: String,
    // Start over can leave this picture up while a different service is selected.
    pub run_ended: bool,
    pub run_started: f64,
    pub id: String,
    pub item: String,
    /// What ready-made elements show from the rundown (1.77): the segment's name, and the live
    /// card's speaker and topic.
    pub name: String,
    pub speaker: String,
    pub topic: String,
    /// The rundown's name.
    pub service: String,
    /// Space may leave these from a deck too. The stop belongs to a speaker's deck.
    pub announcements: bool,
    pub media: Arc<m::SegmentMedia>,
    pub music: bool,
    pub track: usize,
    /// The play order of this round and of the next (indexes into music_tracks), so the next
    /// track is known early enough to prepare a YouTube stream. In file order without shuffle.
    order: Vec<usize>,
    coming: Vec<usize>,
    pub track_run: u64,
    pub background: bool,
    failed_tracks: usize,
    timer_layer: TimerLayer,
    cleared: Option<Cleared>,
    pub logo: bool,
    pub next: Option<String>,
    pub timing: Option<m::CardTiming>,
    pub video: bool,
    pub started: f64,
    pub item_started: f64,
    pub estimated_seconds: Option<u32>,
    clock: f64,
    clock_since: Option<f64>,
    paused: Option<f64>,
    delay: f64,
}

/// Slides that play by themselves have no speaker either. The name speaks for a segment made
/// without a template, as in Edit (storyboard.dart).
fn announcements(segment: &m::RundownSegment) -> bool {
    let name = segment.name.to_lowercase();
    let words: Vec<&str> = name.split(|c: char| !c.is_alphanumeric()).collect();
    segment.receives == m::Receives::Announcements
        || segment.media.as_ref().is_some_and(|m| m.advance == Some(true))
        || words.iter().any(|w| {
            matches!(*w, "pengumuman" | "warta" | "announcement" | "announcements" | "preservice" | "postservice")
        })
        || words.windows(2).any(|w| matches!(w, ["pre" | "post", "service"]))
}

/// A clock deadline is for today. A late start must never show nearly 24 hours.
fn initial_seconds(c: &m::SegmentCountdown) -> u32 {
    let Some(minute) = c.target_minute else {
        return if c.follow_service_start { 0 } else { c.seconds };
    };
    let (h, m, s) = crate::wall::now();
    (minute * 60).saturating_sub(h * 3600 + m * 60 + s)
}

impl LiveSegment {
    /// Earlier editors could leave Loop on when automatic playback was off.
    /// The runtime must not wrap a manual Next or advertise a hidden loop.
    fn for_playback(mut media: m::SegmentMedia) -> Arc<m::SegmentMedia> {
        media.repeat &= media.advance == Some(true);
        Arc::new(media)
    }

    pub fn new(rundown: &str, segment: &m::RundownSegment, now: f64) -> Self {
        let media = segment.media.clone().unwrap_or_default();
        let seconds = media.countdown.as_ref().map_or(0, initial_seconds);
        let mut live = Self {
            rundown: rundown.into(),
            run_ended: false,
            run_started: now,
            id: segment.id.clone(),
            item: String::new(),
            name: segment.name.clone(),
            speaker: String::new(),
            topic: String::new(),
            service: String::new(),
            announcements: announcements(segment),
            music: !media.music_tracks.is_empty(),
            track: 0,
            order: Vec::new(),
            coming: Vec::new(),
            track_run: 0,
            failed_tracks: 0,
            timer_layer: TimerLayer::Visible,
            cleared: None,
            background: !media.background_path.is_empty(),
            logo: media.logo.is_some(),
            media: Self::for_playback(media),
            next: None,
            timing: None,
            video: false,
            started: now,
            item_started: now,
            estimated_seconds: None,
            clock: f64::from(seconds),
            clock_since: (seconds > 0).then_some(now),
            paused: None,
            delay: 0.,
        };
        live.reshuffle(None);
        live.track = live.order.first().copied().unwrap_or(0);
        live
    }

    pub fn update_media(&mut self, segment: &m::RundownSegment, now: f64) {
        let empty = m::SegmentMedia::default();
        let next = segment.media.as_ref().unwrap_or(&empty);
        self.name.clone_from(&segment.name);
        self.announcements = announcements(segment);
        self.sync_media(next, now);
    }

    /// A countdown save must not promote other changes that the operator
    /// prepared for a later cue. Reuse the clock logic so style edits do not
    /// reset elapsed time or resume a paused clock.
    pub fn apply_countdown(&mut self, segment: &m::RundownSegment, now: f64) {
        let mut next = (*self.media).clone();
        next.countdown = segment.media.as_ref().and_then(|m| m.countdown.clone());
        self.sync_media(&next, now);
    }

    fn sync_media(&mut self, next: &m::SegmentMedia, now: f64) {
        if next == self.media.as_ref() {
            return;
        }
        let music_changed = next.music_tracks != self.media.music_tracks
            || next.play_music_once != self.media.play_music_once
            || next.music_shuffle != self.media.music_shuffle;
        let mut keep_track = false;
        if music_changed {
            // Editing a future track must not interrupt the track on air.
            if let Some(pos) = self
                .track_path()
                .and_then(|path| next.music_tracks.iter().position(|p| p == path))
                && next.play_music_once == self.media.play_music_once
                && (next.music_tracks.len() == 1) == (self.media.music_tracks.len() == 1)
            {
                self.track = pos;
                keep_track = true;
            } else {
                self.track = 0;
                self.track_run += 1;
                self.music = !next.music_tracks.is_empty();
            }
            self.failed_tracks = 0;
        }
        if next.background_path != self.media.background_path {
            self.background = !next.background_path.is_empty();
        }
        if next.logo != self.media.logo {
            self.logo = next.logo.is_some();
        }
        let clock = |c: &m::SegmentCountdown| (c.seconds, c.target_minute, c.follow_service_start);
        if next.countdown.as_ref().map(clock) != self.media.countdown.as_ref().map(clock) {
            self.timer_layer = TimerLayer::Visible;
            self.clock = next
                .countdown
                .as_ref()
                .map_or(0., |c| f64::from(initial_seconds(c)));
            self.clock_since = next.countdown.as_ref().map(|_| now);
        }
        self.media = Self::for_playback(next.clone());
        if music_changed {
            self.reshuffle(keep_track.then_some(self.track));
            if !keep_track {
                self.track = self.order.first().copied().unwrap_or(0);
            }
        }
    }

    /// One round of play order: shuffled when the segment asks, never starting with `after`
    /// (the track that ends the round before it).
    fn round(&self, after: Option<usize>) -> Vec<usize> {
        let len = self.media.music_tracks.len();
        let mut order: Vec<usize> = (0..len).collect();
        if !self.media.music_shuffle || len < 2 {
            return order;
        }
        let mut seed = getrandom::u64().unwrap_or(0x9e37_79b9_7f4a_7c15) | 1;
        for i in (1..len).rev() {
            seed ^= seed << 13;
            seed ^= seed >> 7;
            seed ^= seed << 17;
            order.swap(i, (seed % (i as u64 + 1)) as usize);
        }
        if after == Some(order[0]) {
            order.swap(0, len - 1);
        }
        order
    }

    /// A new order from now on, with `first` (the track on air) first.
    fn reshuffle(&mut self, first: Option<usize>) {
        self.order = self.round(None);
        if self.media.music_shuffle && let Some(p) = first.and_then(|t| self.order.iter().position(|&i| i == t)) {
            self.order.swap(0, p);
        }
        self.coming = self.round(self.order.last().copied());
    }

    fn position(&self) -> usize {
        self.order.iter().position(|&i| i == self.track).unwrap_or(0)
    }

    fn last_in_round(&self) -> bool {
        self.position() + 1 >= self.order.len()
    }

    fn next_round(&mut self) -> usize {
        self.order = std::mem::take(&mut self.coming);
        self.coming = self.round(self.order.last().copied());
        self.order.first().copied().unwrap_or(0)
    }

    fn following(&mut self) -> usize {
        if self.last_in_round() { self.next_round() } else { self.order[self.position() + 1] }
    }

    /// A track that cannot play yet (a YouTube song still downloading) gives its turn to the next one
    /// that can, in this round or, when the list repeats, the next; it plays in a later round. When no
    /// track can play yet, the track stays and the booth waits for its download.
    pub fn skip_unready(&mut self, playable: impl Fn(&str) -> bool) -> bool {
        let can = |s: &Self, i: usize| s.media.music_tracks.get(i).is_some_and(|p| playable(p));
        if !self.music || can(self, self.track) {
            return false;
        }
        let rest = self.order.get(self.position() + 1..).unwrap_or_default();
        let after = if self.media.play_music_once { &[][..] } else { &self.coming[..] };
        let Some(target) = rest.iter().chain(after).copied().find(|&i| can(self, i)) else { return false };
        for _ in 0..2 * self.order.len().max(1) {
            self.track = self.following();
            if self.track == target {
                break;
            }
        }
        self.track_run += 1;
        true
    }

    /// The track that plays after this one, when it is known.
    pub fn upcoming_track(&self) -> Option<&str> {
        let i = self.order.get(self.position() + 1).or_else(|| self.coming.first())?;
        self.media.music_tracks.get(*i).filter(|_| self.music && !(self.media.play_music_once && self.last_in_round()))
            .map(String::as_str)
    }

    /// Whether the track on air should fade into the next one `fade` seconds before it ends.
    pub fn crossfade(&self) -> f64 {
        let once_done = self.media.play_music_once && self.last_in_round();
        if self.media.music_tracks.len() < 2 || once_done { 0. } else { self.media.crossfade_seconds() }
    }

    pub fn select(&mut self, item: &Item, items: &[&Item], docs: &api::Library, skipped: &[String], now: f64) {
        if self.item != item.id {
            self.item_started = now;
            self.estimated_seconds = None;
            self.item.clone_from(&item.id);
        }
        self.speaker.clone_from(&item.plan.speaker);
        self.topic.clone_from(&item.plan.topic);
        self.service = docs.rundown(&self.rundown).map(|e| e.doc.name.clone()).unwrap_or_default();
        self.retarget(items, docs, skipped);
        self.reset_slide(now);
        let seconds = if self.media.seconds == 0 {
            10
        } else {
            self.media.seconds
        };
        let autoplay = self.media.advance == Some(true);
        let hold = m::CardTiming { on_end: MediaEnd::Hold, seconds: 0 };
        let inherited = if autoplay { m::CardTiming { on_end: MediaEnd::Next, seconds } } else { hold };
        self.video = matches!(&item.kind, PlaylistItem::Media { standalone: true, path, .. } if m::is_video(path));
        // A saved interval belongs to autoplay. Keep it on the card, but never
        // arm it (or an imported slide completion) in an operator-led segment.
        // A standalone video's own end action is independent of slide timing.
        self.timing = Some(match &item.kind {
            _ if !autoplay && !self.video => hold,
            PlaylistItem::Media {
                standalone: true,
                playback,
                ..
            } => {
                playback
                    .filter(|p| p.on_end != MediaEnd::Inherit)
                    .map(|p| m::CardTiming {
                        on_end: p.on_end,
                        seconds: p.image_seconds.unwrap_or(seconds),
                    })
                    .unwrap_or(inherited)
            }
            PlaylistItem::Presentation { timing, .. } => timing.unwrap_or(inherited),
            _ => hold,
        });
    }

    pub fn retarget(&mut self, items: &[&Item], docs: &api::Library, skipped: &[String]) {
        let playable = |i: &&&Item| !skipped.contains(&i.id) && match &i.kind {
            PlaylistItem::Media { standalone: true, .. } | PlaylistItem::Laptop { .. } => true,
            PlaylistItem::Presentation { .. } => crate::cue::Cue::card_entry(docs, &i.kind, false).is_ok(),
            _ => false,
        };
        self.next = items.iter().position(|i| i.id == self.item).and_then(|at| {
            items[at + 1..]
                .iter()
                .find(playable)
                .or_else(|| {
                    if self.media.repeat {
                        items.iter().find(playable)
                    } else {
                        None
                    }
                })
                .map(|i| i.id.clone())
        });
    }

    pub fn track_path(&self) -> Option<&str> {
        self.media
            .music_tracks
            .get(self.track)
            .filter(|_| self.music)
            .map(String::as_str)
    }

    pub fn advance_track(&mut self, failed: bool) {
        let count = self.media.music_tracks.len();
        self.failed_tracks = if failed { self.failed_tracks + 1 } else { 0 };
        if self.failed_tracks >= count || (self.last_in_round() && self.media.play_music_once) {
            self.music = false;
            if failed {
                self.failed_tracks = count;
            }
        } else {
            self.track = self.following();
            self.track_run += 1;
        }
    }

    fn timer(&self) -> Option<&m::SegmentCountdown> {
        self.media.countdown.as_ref().filter(|c| !c.follow_service_start || c.target_minute.is_some())
    }

    fn timer_has_content(&self, now: f64) -> bool {
        self.timer().is_some_and(|c| self.left(now) > 0 || !c.finish_text.is_empty())
    }

    pub fn show_timer(&self, now: f64) -> bool {
        self.timer_layer == TimerLayer::Visible && self.timer_has_content(now)
    }

    pub fn reset_slide(&mut self, now: f64) {
        self.paused = self.paused.map(|_| now);
        self.delay = 0.;
    }

    pub fn left(&self, now: f64) -> u32 {
        (self.clock - self.clock_since.map_or(0., |start| (now - start).max(0.)))
            .ceil()
            .max(0.) as u32
    }

    pub(crate) fn preview_finished(&mut self) {
        self.clock = 0.;
        self.clock_since = None;
    }

    /// Clear only silences the playlist. A different track or an explicit
    /// stop since then has its own run and must not start the old song.
    pub fn restore_music(&mut self, old: &Self) -> bool {
        if self.track_run != old.track_run || self.media.music_tracks != old.media.music_tracks {
            return false;
        }
        self.music = old.music;
        self.failed_tracks = old.failed_tracks;
        true
    }

    pub fn restore_overlays(&mut self, old: &Self) {
        if self.timer_layer == TimerLayer::Cleared {
            self.timer_layer = old.timer_layer;
            self.clock = old.clock;
            self.clock_since = old.clock_since;
        }
        if let Some(was) = self.cleared {
            self.logo |= was.logo && old.logo && self.media.logo.is_some();
            self.background |= was.background && old.background && !self.media.background_path.is_empty();
        }
        self.cleared = old.cleared;
    }

    /// Clear all. A second press finds nothing on and keeps what the first one switched off.
    pub fn clear(&mut self) {
        let was = self.cleared.unwrap_or_default();
        self.cleared = Some(Cleared {
            music: self.music || was.music,
            background: self.background || was.background,
            logo: self.logo || was.logo,
            timer: was.timer.filter(|_| self.timer_layer == TimerLayer::Cleared)
                .or(Some((self.timer_layer, self.clock, self.clock_since))),
        });
        self.clock = 0.;
        self.clock_since = None;
        self.logo = false;
        self.timer_layer = TimerLayer::Cleared;
        self.background = false;
        self.music = false;
        self.failed_tracks = 0;
    }

    /// Clear all stopped the music, and the next take in this segment starts it again.
    pub fn music_returns(&self) -> bool {
        self.cleared.is_some_and(|was| was.music) && !self.media.music_tracks.is_empty()
    }

    /// The first take after Clear all puts back what it switched off: the song from its beginning,
    /// the countdown at the time it has reached by now. What the operator switched on since then
    /// stays as it is. True when the music starts again.
    pub fn resume(&mut self, silent: bool) -> bool {
        let music = silent && self.music_returns();
        let Some(was) = self.cleared.take() else { return false };
        self.background |= was.background && !self.media.background_path.is_empty();
        self.logo |= was.logo && self.media.logo.is_some();
        if self.timer_layer == TimerLayer::Cleared && let Some(timer) = was.timer {
            (self.timer_layer, self.clock, self.clock_since) = timer;
        }
        if music {
            self.music = true;
            self.track_run += 1;
        }
        music
    }

    pub fn validate(&self, command: &pb::SegmentControl) -> Result<(), String> {
        if command.rundown_id != self.rundown
            || command.segment_id != self.id
            || command
                .started
                .is_some_and(|v| (v - self.started).abs() > 1e-6 || !v.is_finite())
        {
            return Err("The live segment has changed.".into());
        }
        Ok(())
    }

    /// Apply only media from the saved, current segment. Never accept an
    /// asset path from a live command or re-cue the slide to refresh layers.
    pub fn apply_saved_media(
        &mut self,
        command: &pb::SegmentControl,
        docs: &api::Library,
        now: f64,
    ) -> Result<(), String> {
        self.validate(command)?;
        let Some(plan) = docs.rundown(&self.rundown) else {
            return Err("The live rundown is unavailable.".into());
        };
        if command.started.is_none() || command.rundown_revision != Some(plan.revision)
            || plan.doc.archived
        {
            return Err("The rundown changed. Check the segment in Live.".into());
        }
        let Some((segment, _)) = docs.segment_for_item(&self.rundown, &self.item)
            .filter(|(segment, _)| segment.id == self.id)
        else {
            return Err("The live card moved to another segment.".into());
        };
        // A shorter interval must never advance the current card under the operator.
        let mut saved = segment.media.clone().unwrap_or_default();
        saved.advance = self.media.advance;
        saved.repeat = self.media.repeat;
        saved.seconds = self.media.seconds;
        self.sync_media(&saved, now);
        Ok(())
    }

    pub fn control(&mut self, command: &pb::SegmentControl, now: f64) -> Result<(), String> {
        self.validate(command)?;
        match command.action() {
            Action::PauseAdvance if self.paused.is_none() => self.paused = Some(now),
            Action::ResumeAdvance if self.paused.is_some() => {
                self.delay += now - self.paused.take().unwrap();
            }
            Action::PauseTimer
                if self.clock_since.is_some()
                    && self.left(now) > 0
                    && self
                        .media
                        .countdown
                        .as_ref()
                        .is_some_and(|c| c.target_minute.is_none()) =>
            {
                self.clock -= now - self.clock_since.take().unwrap();
            }
            Action::ResumeTimer if self.clock_since.is_none() && self.clock > 0. => {
                self.clock_since = Some(now);
            }
            Action::RestartTimer if self.timer().is_some() => {
                self.timer_layer = TimerLayer::Visible;
                self.clock = f64::from(initial_seconds(self.media.countdown.as_ref().unwrap()));
                self.clock_since = Some(now);
            }
            Action::HideTimer if self.show_timer(now) => {
                self.timer_layer = TimerLayer::Hidden;
            }
            Action::ShowTimer if self.timer_layer == TimerLayer::Hidden && self.timer_has_content(now) => {
                self.timer_layer = TimerLayer::Visible;
            }
            Action::HideLogo | Action::ShowLogo if self.media.logo.is_some() => {
                self.logo = command.action() == Action::ShowLogo;
            }
            Action::StopMusic | Action::PlayMusic | Action::NextTrack | Action::PreviousTrack
                if !self.media.music_tracks.is_empty() =>
            {
                let len = self.order.len().max(1);
                self.music = command.action() != Action::StopMusic;
                self.track = match command.action() {
                    Action::NextTrack => self.following(),
                    Action::PreviousTrack => self.order[(self.position() + len - 1) % len],
                    Action::PlayMusic if self.media.play_music_once && self.last_in_round() => self.next_round(),
                    _ => self.track,
                };
                self.failed_tracks = 0;
                self.track_run += 1;
            }
            Action::ShowBackground | Action::HideBackground
                if !self.media.background_path.is_empty() =>
            {
                self.background = command.action() == Action::ShowBackground;
            }
            _ => return Err("This control is unavailable for the live segment.".into()),
        }
        // A deliberate stop after Clear all also cancels the automatic return.
        if let Some(was) = &mut self.cleared {
            match command.action() {
                Action::StopMusic => was.music = false,
                Action::HideLogo => was.logo = false,
                Action::HideBackground => was.background = false,
                _ => {}
            }
        }
        Ok(())
    }

    pub fn repeats_card(&self) -> bool {
        !self.video && self.timing.is_some_and(|t| t.on_end == MediaEnd::Loop)
    }

    pub fn paused(&self) -> bool {
        self.paused.is_some()
    }

    pub fn deadline(&self, since: f64, video_end: Option<f64>, last: bool) -> Option<f64> {
        let timing = self.timing?;
        if timing.on_end == MediaEnd::Hold || last && !self.repeats_card() && self.next.is_none() {
            return None;
        }
        if self.video || video_end.is_some() {
            // Missing/undecodable videos must never fire the next cue.
            return (timing.on_end != MediaEnd::Loop || !self.video)
                .then_some(video_end)
                .flatten();
        }
        Some(since + self.delay + f64::from(timing.seconds))
    }

    pub fn telemetry(&self, now: f64, at: Option<f64>, last: bool) -> Option<pb::SegmentState> {
        Some(pb::SegmentState {
            rundown_id: self.rundown.clone(),
            run_ended: self.run_ended,
            run_started: (!self.run_ended).then_some(self.run_started),
            segment_id: self.id.clone(),
            item_id: self.item.clone(),
            started: self.started,
            item_started: self.item_started,
            estimated_seconds: self.estimated_seconds,
            track_index: self.track as u32,
            countdown_visible: self.show_timer(now),
            countdown_hidden: self.timer_layer == TimerLayer::Hidden && self.timer_has_content(now),
            background_visible: self.background,
            music_failed: !self.music && self.failed_tracks > 0,
            next_item_id: if last {
                self.next.clone().unwrap_or_default()
            } else {
                String::new()
            },
            advancing: at.is_some(),
            paused: self.paused(),
            countdown: self.timer().map(|c| {
                let left = self.left(now);
                pb::TimerState {
                    name: c.label.clone(),
                    remaining: f64::from(left),
                    running: self.clock_since.is_some() && left > 0,
                }
            }),
            seconds_left: at
                .filter(|v| !self.video && v.is_finite())
                .map(|end| (end - self.paused.unwrap_or(now)).max(0.).ceil() as u32),
            music_active: self.music,
            logo_visible: self.logo,
            repeating_card: self.repeats_card(),
            media: Some(api::rundown::segment_media(&self.media)),
            ..Default::default()
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn segment() -> m::RundownSegment {
        m::RundownSegment {
            id: "closing".into(),
            media: Some(m::SegmentMedia {
                music_tracks: vec!["first.mp3".into(), "second.wav".into()],
                countdown: Some(m::SegmentCountdown {
                    seconds: 900,
                    frame: m::OverlayFrame {
                        x: 7000,
                        y: 7900,
                        width: 2400,
                        height: 1600,
                    },
                    target_minute: None,
                    follow_service_start: false,
                    label: String::new(),
                    finish_text: String::new(),
                    font: "Noto Sans".into(),
                    bold: true,
                    backing: false,
                    color_rgb: 0xffffff,
                    positions: vec![],
                }),
                ..Default::default()
            }),
            ..Default::default()
        }
    }

    fn command(action: Action) -> pb::SegmentControl {
        pb::SegmentControl {
            rundown_id: "service".into(),
            segment_id: "closing".into(),
            started: Some(10.),
            action: action as i32,
            ..Default::default()
        }
    }

    #[test]
    fn loop_requires_autoplay_on_entry_and_after_media_changes() {
        for advance in [None, Some(false)] {
            let mut source = segment();
            source.media.as_mut().unwrap().repeat = true;
            source.media.as_mut().unwrap().advance = advance;
            let mut live = LiveSegment::new("service", &source, 10.);
            assert!(!live.media.repeat);
            source.media.as_mut().unwrap().advance = Some(true);
            live.update_media(&source, 11.);
            assert!(live.media.repeat);
            source.media.as_mut().unwrap().advance = advance;
            live.update_media(&source, 12.);
            assert!(!live.media.repeat);
            assert!(source.media.as_ref().unwrap().repeat);
            assert_eq!(live.left(12.), 898);
        }
    }

    #[test]
    fn hiding_a_countdown_keeps_running_and_paused_time_across_cards() {
        let source = segment();
        let mut live = LiveSegment::new("service", &source, 10.);
        live.control(&command(Action::HideTimer), 13.).unwrap();
        live.reset_slide(18.);
        live.update_media(&source, 20.);
        let hidden = live.telemetry(22., None, false).unwrap();
        assert!(hidden.countdown_hidden && !hidden.countdown_visible);
        let clock = hidden.countdown.unwrap();
        assert!(clock.running && clock.remaining == 888.);
        live.control(&command(Action::ShowTimer), 28.).unwrap();
        assert!(live.show_timer(28.));
        assert_eq!(live.left(28.), 882);
        live.control(&command(Action::PauseTimer), 30.).unwrap();
        live.control(&command(Action::HideTimer), 32.).unwrap();
        live.control(&command(Action::ShowTimer), 120.).unwrap();
        let visible = live.telemetry(125., None, false).unwrap();
        assert!(!visible.countdown_hidden && visible.countdown_visible);
        let clock = visible.countdown.unwrap();
        assert!(!clock.running && clock.remaining == 880.);
        live.control(&command(Action::ResumeTimer), 130.).unwrap();
        assert_eq!(live.left(140.), 870);
    }

    #[test]
    fn only_a_hidden_countdown_with_content_can_be_shown_again() {
        let mut source = segment();
        let timer = source.media.as_mut().unwrap().countdown.as_mut().unwrap();
        timer.finish_text.clear();
        let mut live = LiveSegment::new("service", &source, 10.);
        live.control(&command(Action::HideTimer), 20.).unwrap();
        assert!(!live.telemetry(912., None, false).unwrap().countdown_hidden);
        assert!(live.control(&command(Action::ShowTimer), 912.).is_err());
        source.media.as_mut().unwrap().countdown.as_mut().unwrap().finish_text = "Welcome".into();
        live.update_media(&source, 914.);
        assert!(live.telemetry(914., None, false).unwrap().countdown_hidden);
        live.control(&command(Action::ShowTimer), 916.).unwrap();
        assert!(live.show_timer(916.));
        assert_eq!(live.left(916.), 0);
        live.clear();
        assert!(!live.telemetry(918., None, false).unwrap().countdown_hidden);
        assert!(live.control(&command(Action::ShowTimer), 920.).is_err());
    }

    #[test]
    fn clock_is_independent_of_card_and_style_changes_and_supports_a_finish_message() {
        let mut source = segment();
        let mut live = LiveSegment::new("service", &source, 10.);
        live.control(&command(Action::PauseAdvance), 12.).unwrap();
        assert_eq!(live.left(12.25), 898);
        live.control(&command(Action::PauseTimer), 12.25).unwrap();
        live.reset_slide(53.);
        live.control(&command(Action::ResumeAdvance), 57.).unwrap();
        assert_eq!(live.left(60.), 898);
        let countdown = source.media.as_mut().unwrap().countdown.as_mut().unwrap();
        countdown.finish_text = "Welcome".into();
        countdown.color_rgb = 0xffaa00;
        live.update_media(&source, 63.);
        live.control(&command(Action::ResumeTimer), 64.).unwrap();
        assert_eq!(live.left(961.5), 1);
        assert_eq!(live.left(961.75), 0);
        assert!(live.show_timer(970.));
        live.control(&command(Action::HideTimer), 971.).unwrap();
        assert!(!live.show_timer(971.));
        live.control(&command(Action::RestartTimer), 980.).unwrap();
        assert_eq!(live.left(980.), 900);
        let countdown = source.media.as_mut().unwrap().countdown.as_mut().unwrap();
        countdown.target_minute = Some(0);
        countdown.finish_text.clear();
        live.update_media(&source, 990.);
        assert_eq!(
            live.left(990.),
            0,
            "an elapsed wall-clock deadline cannot roll into tomorrow"
        );
        assert!(!live.show_timer(990.));
        assert!(live.control(&command(Action::PauseTimer), 991.).is_err());
    }

    #[test]
    fn a_missing_schedule_never_shows_a_false_countdown_or_finish_caption() {
        let mut source = segment();
        let c = source.media.as_mut().unwrap().countdown.as_mut().unwrap();
        c.follow_service_start = true;
        c.finish_text = "Welcome".into();
        let mut live = LiveSegment::new("service", &source, 0.);
        assert_eq!(live.left(0.), 0);
        assert!(!live.show_timer(10.));
        assert!(live.control(&command(Action::RestartTimer), 12.).is_err());
        source.media.as_mut().unwrap().countdown.as_mut().unwrap().target_minute = Some(0);
        live.update_media(&source, 15.);
        assert!(live.show_timer(15.), "the configured finish caption now applies");
    }

    #[test]
    fn music_follows_queue_order_wraps_and_stops_after_one_pass_or_all_failures() {
        let mut source = segment();
        let mut live = LiveSegment::new("service", &source, 10.);
        live.advance_track(true);
        assert_eq!(live.track_path(), Some("second.wav"));
        live.advance_track(false);
        assert_eq!(live.track_path(), Some("first.mp3"));
        live.control(&command(Action::PreviousTrack), 11.).unwrap();
        assert_eq!(live.track_path(), Some("second.wav"));
        let playing = live.track_run;
        source.media.as_mut().unwrap().music_tracks.swap(0, 1);
        live.update_media(&source, 12.);
        assert_eq!(live.track_path(), Some("second.wav"));
        assert_eq!(
            live.track_run, playing,
            "reordering a playing track must not restart it"
        );
        live.advance_track(true);
        live.advance_track(true);
        assert_eq!(live.track_path(), None);
        assert!(live.telemetry(13., None, true).unwrap().music_failed);
        source.media.as_mut().unwrap().play_music_once = true;
        live.update_media(&source, 15.);
        live.advance_track(false);
        live.advance_track(false);
        assert_eq!(live.track_path(), None);
        assert!(!live.telemetry(17., None, true).unwrap().music_failed);
        live.control(&command(Action::PlayMusic), 18.).unwrap();
        assert_eq!(live.track_path(), Some("second.wav"));
    }

    #[test]
    fn shuffle_plays_every_track_once_a_round_and_names_the_next_one_early() {
        let mut source = segment();
        let media = source.media.as_mut().unwrap();
        media.music_tracks = (0..6).map(|i| format!("{i}.mp3")).collect();
        media.music_shuffle = true;
        let mut live = LiveSegment::new("service", &source, 10.);
        let mut played = vec![live.track_path().unwrap().to_owned()];
        for _ in 0..17 {
            let next = live.upcoming_track().map(str::to_owned);
            live.advance_track(false);
            assert_eq!(live.track_path().map(str::to_owned), next, "the prepared stream is the one that plays");
            played.push(live.track_path().unwrap().to_owned());
        }
        for round in played.chunks(6) {
            let mut sorted = round.to_vec();
            sorted.sort();
            assert_eq!(sorted, (0..6).map(|i| format!("{i}.mp3")).collect::<Vec<_>>());
        }
        assert!(played.windows(2).all(|w| w[0] != w[1]), "a new round never repeats the last track");
        assert_eq!(live.crossfade(), 3.);
        source.media.as_mut().unwrap().play_music_once = true;
        live.update_media(&source, 20.);
        for _ in 0..5 { live.advance_track(false); }
        assert_eq!((live.crossfade(), live.upcoming_track()), (0., None), "the last track of one pass ends by itself");
        live.advance_track(false);
        assert_eq!(live.track_path(), None);
    }

    #[test]
    fn a_song_still_downloading_gives_its_turn_to_one_on_this_computer() {
        let mut source = segment();
        let media = source.media.as_mut().unwrap();
        media.music_tracks = (0..4).map(|i| format!("{i}.webm")).collect();
        let mut live = LiveSegment::new("service", &source, 10.);
        let run = live.track_run;
        assert!(!live.skip_unready(|_| true), "the first one is here");
        assert!(live.skip_unready(|p| p == "2.webm"));
        assert_eq!((live.track_path(), live.track_run), (Some("2.webm"), run + 1));
        assert!(live.skip_unready(|p| p == "1.webm"), "the list repeats: the next round");
        assert_eq!(live.track_path(), Some("1.webm"));
        assert!(!live.skip_unready(|_| false), "nothing here yet: wait for this one");
        assert_eq!(live.track_path(), Some("1.webm"));

        source.media.as_mut().unwrap().play_music_once = true;
        let mut once = LiveSegment::new("service", &source, 20.);
        once.advance_track(false);
        once.advance_track(false);
        assert!(!once.skip_unready(|p| p == "0.webm"), "one pass never goes back");
        assert_eq!(once.track_path(), Some("2.webm"));
    }
}
