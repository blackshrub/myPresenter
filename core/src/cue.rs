//! The cue engine: everything the operator does to what is live, as commands applied to the one live
//! show (the core is the only writer), and the events and per-frame telemetry the API sends out.

use crate::show::{Kind, Layer, LayerChange, Show, StageTimerOp, StageTimerUndo, TimerOp};
use engine::model::{
    Action, CompletionTarget, Element, Group, Item, Library, Look, MediaEnd, MediaPlayback, PlaylistItem, PlaylistNode,
    Presentation, Progress, Slide, SlideRange, Transition,
};
use std::hash::{Hash, Hasher};
use std::sync::Arc;

pub const STALE_TARGET: &str = "The rundown or slide changed. Select the slide again.";
pub const STALE_GRAPHIC: &str = "The graphic has changed. Check the live screen.";

#[derive(Clone, Debug, PartialEq)]
pub enum Command {
    Graphic(api::pb::LiveGraphic),
    HideGraphic(api::pb::LiveGraphic),
    AtRundown { expected: api::pb::RundownTarget, action: Box<Command> },
    SegmentControl(api::pb::SegmentControl),
    /// A speaker can move one enabled page within the current deck only.
    DeckStep(api::pb::DeckStep),
    /// Slide `index` (playing order) of any presentation.
    GoSlide {
        presentation_id: String,
        index: usize,
        /// The selected playlist's item the slide is clicked in: its arrangement sets the order.
        item: Option<usize>,
    },
    /// The next section of this name or letter in the card on air; past the last one, the first.
    GoSection(String),
    /// The slide with this number in the card on air: 1 is the first.
    GoNumber(usize),
    /// The next slide; past the last one, the next item of the selected playlist. Under standby
    /// it shows the covered slide again.
    Next,
    /// A slide timer's Next, which goes on under standby.
    Advance,
    /// The previous slide; before the first, the last slide of the previous playlist item.
    Previous,
    /// A rundown (or an old playlist): the live position is its stored one, nothing goes on air.
    SelectPlaylist {
        id: String,
    },
    /// Item `index` of the selected playlist: a presentation's first slide, or media on the background.
    GoItem {
        index: usize,
    },
    /// An item of the selected rundown by id, as GoItem.
    GoItemId {
        id: String,
    },
    /// GoSlide in the selected rundown's item `item_id`: its arrangement sets the order.
    GoSlideIn {
        presentation_id: String,
        index: usize,
        item_id: String,
    },
    /// "Start again from the top": position before the first item, done marks cleared, timers back to
    /// their start, stage message cleared, the run counted on. Nothing on air changes.
    StartOver,
    /// The operator's display preset: the look and, on every stage screen, the stage layout of that name.
    SetDisplayPreset {
        name: String,
    },
    /// The look and every stage screen follow the slides again.
    AutoDisplayPreset,
    SetOutputVisible { screen_id: String, visible: bool },
    /// Screens other than Stage show the standby picture (on) or the show again.
    Standby(bool),
    /// The background that Clear(Background) took off the card on air shows again.
    ShowBackground,
    NextItem,
    PreviousItem,
    Clear(Layer),
    /// The operator's temporary look, until AutoLook, a new card or a newer card design.
    SetLook {
        name: String,
    },
    /// The look follows the slides again: a slide's own look, else the one for what it shows.
    AutoLook,
    SetStageLayout {
        screen_id: String,
        name: String,
    },
    /// One stage screen's layout follows the slides again.
    AutoStageLayout {
        screen_id: String,
    },
    Timer {
        name: String,
        op: TimerOp,
    },
    StageMessage {
        text: Option<String>,
    },
    StageTimer { op: StageTimerOp, run_id: u64 },
    Prop {
        name: String,
        on: bool,
    },
    /// Puts back what the last clear, look change or timer reset/set/restart changed.
    Undo,
    /// Item `index` of an audio playlist plays as the audio track, replacing the one playing.
    PlayAudio {
        playlist_id: String,
        index: usize,
    },
}

#[derive(Clone, Debug, PartialEq)]
pub enum Event {
    SlideChanged {
        presentation_id: String,
        index: usize,
    },
    PlaylistSelected {
        id: String,
    },
    PlaylistItemChanged {
        index: usize,
    },
    RundownSelected {
        id: String,
    },
    /// The selected rundown's item now at the live position.
    ItemChanged {
        id: String,
    },
    StartedOver {
        run: u32,
    },
    BackgroundChanged {
        path: Option<String>,
    },
    Cleared(Layer),
    LookChanged {
        name: String,
    },
    StageLayoutChanged {
        screen_id: String,
        name: String,
    },
    TimerChanged {
        name: String,
    },
    StageMessageChanged {
        text: Option<String>,
    },
    PropChanged {
        name: String,
        on: bool,
    },
    AudioChanged {
        path: Option<String>,
    },
}

/// What is live, for clients every frame (the latest value replaces an unsent one).
#[derive(Clone, Debug, PartialEq)]
pub struct Telemetry {
    pub presentation_id: String,
    /// The slide on air, absent before the first take and after a clear.
    pub slide: Option<usize>,
    pub cue_preview: Option<api::pb::CuePreview>,
    pub deck_navigation: Option<api::pb::DeckNavigation>,
    pub deck_boundary: bool,
    pub deck_copy_id: String,
    pub stage_after_clear: bool,
    pub slides: usize,
    pub transition_progress: f32,
    pub look: Option<String>,
    /// The look follows what the slides show (`kind`), not a slide action or the operator.
    pub look_auto: bool,
    /// The operator picked the look currently on air.
    pub look_picked: bool,
    pub kind: Option<Kind>,
    /// name, seconds left (negative when over), running
    pub timers: Vec<(String, f64, bool)>,
    pub stage_timer: Option<(f64, bool, u64)>,
    pub stage_message: Option<String>,
    pub props: Vec<String>,
    pub graphic: Option<api::pb::LiveGraphic>,
    pub background: Option<String>,
    /// stage screen id, layout name, chosen by kind, picked by the operator
    pub stage_layouts: Vec<(String, String, bool, bool)>,
    /// A playlist item's arrangement the live presentation plays in (None: its selected one).
    pub arrangement: Option<String>,
    pub group_order: Vec<String>,
    pub slide_range: Option<SlideRange>,
    pub revised_slide: Option<usize>,
    pub on_air_revision: Option<u64>,
    pub playlist: Option<String>,
    pub playlist_item: Option<usize>,
    /// The selected rundown (None: none, or an old playlist) and its position, done marks and run.
    pub rundown: Option<String>,
    pub progress: Option<Progress>,
    /// The audio track on air.
    pub audio: Option<String>,
    /// Clock time the slide on air goes on by itself (INFINITY: when its video ends, not known yet).
    pub advance_at: Option<f64>,
    pub segment: Option<api::pb::SegmentState>,
    pub advance_after_video: bool,
    /// The slide on air's video that plays once: (start, end) in clock seconds, once its length is known.
    pub video: Option<(f64, f64)>,
}

#[derive(Clone)]
pub struct Cue {
    /// Looks, props, screens, stage layouts, timers, audio playlists: not edited while a show runs.
    lib: Arc<Library>,
    /// Presentations and playlists as edited (the API's library; a snapshot is cheap to clone).
    docs: api::Library,
    /// The operator took a different lyric after validation and before commit.
    /// Keep the projected words intact until an explicit repeat or a step.
    pending_lyrics: Option<(String, u64)>,
    pub show: Show,
    position: u64,
    preview: Option<api::pb::CuePreview>,
    interrupted: Option<ReadingReturn>,
    /// Selected playlist id (looked up in `docs`, so playlist edits apply).
    playlist: Option<String>,
    item: Option<usize>,
    /// The live item's id in a rundown: its index follows edits (rundown_edited).
    item_id: Option<String>,
    resume: Option<engine::model::ResumePoint>,
    // Commands from several operators can change services before the frame is saved.
    pending_progress: std::collections::HashMap<String, Progress>,
    /// One visit to one imported deck. The playlist cursor can outlive an
    /// item when the operator takes a standalone presentation.
    deck: Option<LiveDeck>,
    // Derived from the active card on a library change, never by scanning
    // slide ranges during a render tick. Cleared on every change of visit.
    deck_copy_id: String,
    segment_has_deck: bool,
    /// Rundown items that went live in this run, and the run (from 1).
    done: Vec<String>,
    skipped: Vec<String>,
    run: u32,
    /// Layers before each undoable command, newest last.
    undo: Vec<UndoStep>,
    /// The on-air slide's video end as the last tick saw it (Cache::video_end).
    video_end: Option<f64>,
    /// The slide on air (by when it went live) whose completion already fired.
    advanced: Option<f64>,
    picture_since: Option<f64>,
}

#[derive(Clone)]
struct ReadingReturn {
    reading: String,
    card: String,
    deck: String,
    slide: String,
    index: usize,
    occurrence: u32,
    revision: u64,
    /// The time of the interrupted card runs on during the reading.
    started: f64,
    estimated_seconds: Option<u32>,
}

type CardOrder = (Arc<Presentation>, u64, Vec<(usize, usize)>);

#[derive(Clone)]
struct LiveDeck {
    token: Arc<str>,
    in_item: bool,
}

/// Undo steps kept: a service's worth of clears and look changes.
const UNDO_STEPS: usize = 20;

#[derive(Clone)]
struct UndoStep {
    layers: Option<crate::show::Layers>,
    stage_timer: Option<StageTimerUndo>,
}

fn find_playlist<'a>(nodes: &'a [PlaylistNode], id: &str) -> Option<&'a PlaylistNode> {
    nodes.iter().find_map(|n| {
        if n.id == id {
            Some(n)
        } else {
            find_playlist(&n.children, id)
        }
    })
}

fn standalone_playback(settings: Option<MediaPlayback>) -> MediaPlayback {
    settings.unwrap_or(MediaPlayback { on_end: MediaEnd::Inherit, ..Default::default() })
}

fn media_slide_id(item: &str, index: usize, path: &str, playback: MediaPlayback) -> String {
    let mut key = std::hash::DefaultHasher::new();
    (item, index, path, playback).hash(&mut key);
    format!("media-item:{:016x}", key.finish())
}

impl Cue {
    /// A show starting on presentation `first` of `docs` (None when it is not there), or with
    /// nothing on air when `first` is None: a fresh install, or the core started for a service.
    pub fn new(lib: &Library, docs: api::Library, first: Option<&str>) -> Option<Self> {
        Self::new_with_auto(Arc::new(crate::show::stage_part(lib)), docs, first, crate::show::AutoRules::learn(lib))
    }

    pub fn new_with_auto(lib: Arc<Library>, docs: api::Library, first: Option<&str>, auto: crate::show::AutoRules) -> Option<Self> {
        let show = match first {
            Some(id) => {
                let e = docs.presentation(id)?;
                Show::with_auto(lib.clone(), e.doc.clone(), e.revision, auto)
            }
            None => Show::with_auto(lib.clone(), Arc::new(Presentation::default()), 0, auto),
        };
        let mut cue = Self {
            lib,
            docs,
            pending_lyrics: None,
            position: {
                let mut bytes = [0; 8];
                let _ = getrandom::fill(&mut bytes);
                (u64::from_le_bytes(bytes) & ((1 << 51) - 1)) + 1
            },
            preview: None,
            interrupted: None,
            show,
            playlist: None,
            item: None,
            item_id: None,
            resume: None,
            pending_progress: Default::default(),
            deck: None,
            segment_has_deck: false,
            deck_copy_id: String::new(),
            done: Vec::new(),
            skipped: Vec::new(),
            run: 1,
            undo: Vec::new(),
            video_end: None,
            advanced: None,
            picture_since: Some(0.),
        };
        cue.enter_deck(false);
        Some(cue)
    }

    /// A new library while the show runs: `lib` (looks, props, screens, stage layouts, timers, audio
    /// playlists) and `docs` (presentations and playlists). Nothing on air changes: the slide on air
    /// keeps the presentation it came from until it leaves, even when the new library has another
    /// version of it or none; Undo still puts back what it took.
    pub fn rebase(&mut self, lib: Arc<Library>, docs: api::Library) {
        self.pending_lyrics = None;
        self.show.saved_pages = None;
        self.update_display(lib, docs);
    }

    /// Screens, presets and backgrounds can change while a correction waits
    /// for its next take. Only replacing the library retires that revision.
    pub fn update_display(&mut self, lib: Arc<Library>, docs: api::Library) {
        self.lib = lib.clone();
        self.show.rebase(lib);
        self.docs = docs;
        self.check_deck(false);
    }

    /// A protected edit was safe at validation time. Check again at commit
    /// because Live must remain usable while a disk write is outstanding.
    pub fn commit_docs(&mut self, docs: api::Library, edit: &api::Command) {
        let protected = match edit {
            api::Command::EditPresentation(e) if e.protect_live_lyrics ||
                e.id == self.show.presentation.id && docs.presentation(&e.id)
                    .is_some_and(|entry| Self::same_pptx_pages(&self.show.presentation, &entry.doc)) => Some(e.id.as_str()),
            api::Command::Prepared(p) | api::Command::ApplyLyricFit(p) => Some(p.id.as_str()),
            _ => None,
        };
        if let Some(id) = protected && id == self.show.presentation.id
            && let Some(e) = docs.presentation(id)
            && !self.show.preserves_live_lyrics(&e.doc)
        {
            self.pending_lyrics = Some((id.to_owned(), e.revision));
        }
        self.set_docs(docs);
    }

    // An in-place autosave preserves the speaker's route through the deck.
    // A reorder, disabled page or change to playback still invalidates control.
    fn same_pptx_pages(old: &Presentation, new: &Presentation) -> bool {
        let editable = |p: &Presentation| p.deck.as_ref().is_some_and(|d| d.editable_source &&
            d.pictures == engine::model::DeckPictures::Renderer) && p.groups.len() == 1;
        editable(old) && editable(new) && old.groups[0].slides.len() == new.groups[0].slides.len()
            && old.groups[0].slides.iter().zip(&new.groups[0].slides).all(|(a,b)|
                a.id == b.id && a.enabled == b.enabled && a.actions == b.actions
                    && a.completion == b.completion && a.playback == b.playback)
    }

    fn pending_lyrics(&self, revision: u64) -> bool {
        self.pending_lyrics.as_ref().is_some_and(|(id, r)| id == &self.show.presentation.id && *r == revision)
    }

    /// Puts back what was on air when the core stopped without a clean exit: the slide, the hidden
    /// outputs and the preset. `since` is the Unix ms at which that run started: a page from an
    /// earlier service stays off. An error says why nothing went on air.
    pub fn take_again(&mut self, since: i64, now: f64) -> Result<(), String> {
        let (rundown, item, point) = self.docs.last_on_air().ok_or("nothing was on air")?;
        if point.confirmed_ms < since { return Err("nothing was on air in that run".into()); }
        if self.docs.rundown(rundown).is_none_or(|r| r.doc.archived || r.doc.progress.skipped.iter().any(|i| i == item))
            || self.docs.segment_for_item(rundown, item).is_none_or(|(s, _)| s.id != point.segment_id)
        {
            return Err("the service or card has changed".into());
        }
        if self.docs.presentation(&point.presentation_id).is_none_or(|p| p.revision != point.revision) {
            return Err("the slide has changed".into());
        }
        let mut next = self.clone();
        next.apply(Command::SelectPlaylist { id: rundown.to_owned() }, now)?;
        // These outputs were already hidden. A fresh fade would reveal the slide for one frame.
        for screen in &point.hidden { next.show.set_output_visible(screen, false, f64::NEG_INFINITY); }
        next.apply(Command::GoSlideIn {
            presentation_id: point.presentation_id.clone(), index: point.index as usize, item_id: item.to_owned(),
        }, now)?;
        if next.show.on_air().is_none_or(|s| !s.enabled || s.id != point.slide_id)
            || next.show.current_occurrence() != point.occurrence
        {
            return Err("the slide order has changed".into());
        }
        if next.show.look_name().is_some_and(|name| name != point.preset) {
            next.apply(Command::SetLook { name: point.preset.clone() }, now).ok();
            next.show.recover_animation();
        }
        next.resume = None; // on air in this run: the next save confirms it anew
        *self = next;
        Ok(())
    }

    /// The presets that can come on air: the one on air, the automatic choices, and what the cards of
    /// the selected rundown and their slides ask for. By id.
    pub fn looks_in_use(&self) -> std::collections::BTreeSet<String> {
        let mut used: std::collections::BTreeSet<String> = self.show.automatic_looks().map(|l| l.id.clone()).collect();
        for item in self.items().unwrap_or_default() {
            if let PlaylistItem::Media { standalone: true, display_preset_id, .. } = &item.kind {
                used.extend(display_preset_id.clone());
            }
            let PlaylistItem::Presentation { presentation_id, display_preset_id, .. } = &item.kind else { continue; };
            used.extend(display_preset_id.clone());
            let Some(p) = presentation_id.as_deref().and_then(|id| self.docs.presentation(id)) else { continue; };
            for action in p.doc.groups.iter().flat_map(|g| &g.slides).flat_map(|s| &s.actions) {
                if let engine::model::Action::AudienceLook { name } = action {
                    used.extend(self.show.looks().find(|(_, n)| n == name).map(|(l, _)| l.id.clone()));
                }
            }
        }
        used
    }

    /// Refresh the library without restarting transitions or slide actions.
    pub fn set_docs(&mut self, docs: api::Library) {
        if self.item_id.is_some()
            && let (Some(PlaylistItem::Presentation {
                presentation_id: Some(id), display_preset_id: old_preset, display_override: old, ..
            }), Some(PlaylistItem::Presentation {
                presentation_id: Some(next), display_preset_id: new_preset, display_override: new, background_path, ..
            })) = (self.live_card(), self.live_card_in(&docs))
            && id == next && id == &self.show.presentation.id
        {
            let audience = old_preset != new_preset || old.as_ref().map(|d| &d.look) != new.as_ref().map(|d| &d.look);
            let stage = old_preset != new_preset || old.as_ref().and_then(|d| d.stage.as_ref()) != new.as_ref().and_then(|d| d.stage.as_ref());
            self.show.card_design_saved(audience, stage, new_preset.as_ref(), new.as_deref(), background_path.as_ref());
        }
        let revision = self.show.revision;
        let mut refreshed_canva = false;
        if let Some(e) = docs.presentation(&self.show.presentation.id) {
            if e.revision != self.show.revision && !self.pending_lyrics(e.revision) {
                let is_canva = |p: &Presentation| p.deck.as_ref().is_some_and(|d|
                    d.pictures == engine::model::DeckPictures::Canva) && p.id.starts_with("canva-");
                refreshed_canva = is_canva(&e.doc) && is_canva(&self.show.presentation);
                self.show.replace(e.doc.clone(), e.revision);
                if refreshed_canva { self.show.settle(); }
            }
        } // a deleted presentation stays on air until the operator moves on
        self.docs = docs;
        if !self.show.start_pending && self.show.presentation.deck.is_none()
            && matches!(self.show.presentation.library.as_str(), "Song" | "SING")
            && let Some(PlaylistItem::Presentation {
                presentation_id: Some(id), arrangement, group_order, slide_range, ..
            }) = self.live_card()
            && *id == self.show.presentation.id && slide_range.as_ref() == self.show.slide_range()
            && (arrangement.as_deref() != self.show.arrangement() || group_order != self.show.group_order())
        {
            let (name, groups) = (arrangement.clone(), group_order.clone());
            self.show.follow_song_order(name, groups);
        }
        self.show.saved_pages = self.saved_pages();
        // The same public design and card keep the clicker and phone visit.
        // A different card, order or range still revokes control.
        self.check_deck(self.show.revision != revision && !refreshed_canva);
    }

    fn saved_pages(&self) -> Option<crate::show::SavedPages> {
        let show = &self.show;
        if show.start_pending { return None; }
        if self.pending_lyrics.is_some() && let Some(entry) = self.docs.presentation(&show.presentation.id)
            && entry.revision != show.revision && self.pending_lyrics(entry.revision)
        {
            return show.prepare_lyrics(entry.doc.clone(), entry.revision);
        }
        if self.item_id.is_none() || show.presentation.bible_reference.is_none() { return None; }
        let PlaylistItem::Presentation { presentation_id: Some(id), arrangement, group_order, slide_range, .. } =
            self.live_card()? else { return None; };
        if id != &show.presentation.id || arrangement.as_deref() != show.arrangement() || group_order != show.group_order()
            || slide_range.as_ref() == show.slide_range() { return None; }
        let entry = self.docs.presentation(id)?;
        if entry.revision != show.revision { return None; }
        show.prepare_verse(entry.doc.clone(), slide_range.as_ref())
    }

    // The library is authoritative for native slides and imports alike.
    pub(crate) fn speaker_deck(p: &Presentation) -> bool {
        p.library == "PPT"
    }

    fn enter_deck(&mut self, in_item: bool) {
        self.deck_copy_id.clear();
        let source = &self.show.presentation;
        // A timed legacy show can resume on its own. Keep it operator-only
        // even when the current excerpt contains only manual slides.
        self.deck = Self::speaker_deck(source).then_some(()).and_then(|_| {
            if source.deck.is_none() && source.groups.iter().flat_map(|g| &g.slides)
                .any(|s| s.enabled && (s.playback.is_some() || s.completion.is_some())) {
                return None;
            }
            let mut bytes = [0; 16];
            getrandom::fill(&mut bytes).ok()?;
            Some(LiveDeck { token: format!("{:032x}", u128::from_le_bytes(bytes)).into(), in_item })
        });
    }

    /// Check only the card that actually went on air. Notes, insertions,
    /// other songs and changes to the rest of the rundown do not revoke it.
    fn live_card(&self) -> Option<&PlaylistItem> {
        self.live_card_in(&self.docs)
    }

    fn live_card_in<'a>(&self, docs: &'a api::Library) -> Option<&'a PlaylistItem> {
        let list = self.playlist.as_deref()?;
        if let Some(id) = self.item_id.as_ref() {
            if docs.rundown(list)?.doc.archived { return None; }
            docs.segment_for_item(list, id)
                .filter(|(s, _)| self.show.segment.as_ref().is_some_and(|live|
                    live.id == s.id && live.rundown == list && live.item == *id))
                .and_then(|(_, items)| items.into_iter().find(|item| item.id == *id))
                .map(|item| &item.kind)
        } else {
            // Legacy playlists have no item ids. playlist_edited tracks
            // insertions and moves, and drops the cursor if the item left.
            find_playlist(docs.playlists(), list).and_then(|p| p.items.get(self.item?))
        }
    }

    fn same_deck_card(&self) -> bool {
        matches!(self.live_card(), Some(PlaylistItem::Presentation {
            presentation_id: Some(id), arrangement, group_order, slide_range, ..
        }) if *id == self.show.presentation.id && arrangement.as_deref() == self.show.arrangement()
            && group_order == self.show.group_order() && slide_range.as_ref() == self.show.slide_range())
    }

    // Corrections can change page text, titles, fonts and image paths.
    // Only a confirmed copy from the same PPTX with the very same page
    // positions is safe to follow. Names or equal page counts do not suffice.
    fn corrected_deck(&self) -> Option<String> {
        let PlaylistItem::Presentation {
            presentation_id: Some(id), arrangement, group_order, slide_range, ..
        } = self.live_card()? else { return None; };
        let before = &self.show.presentation;
        if id == &before.id || self.item_id.is_none() || self.show.start_pending { return None; }
        let after = &self.docs.presentation(id)?.doc;
        let root = |p: &Presentation| p.deck.as_ref().map(|d|
            if d.original_id.is_empty() { p.id.clone() } else { d.original_id.clone() });
        if root(before)? != root(after)? { return None; }
        let old = crate::show::playing_range(before, self.show.arrangement(), self.show.group_order(), self.show.slide_range());
        let new = crate::show::playing_range(after, arrangement.as_deref(), group_order, slide_range.as_ref());
        if old.is_empty() || old != new || old.iter().any(|&(g, s)|
            before.groups[g].slides[s].enabled != after.groups[g].slides[s].enabled) {
            return None;
        }
        Some(id.clone())
    }

    fn needs_deck_page(&self) -> bool {
        if self.deck.is_some() || !self.deck_copy_id.is_empty() || self.show.presentation.deck.is_none()
            || self.show.start_pending || self.item_id.is_none() { return false; }
        matches!(self.live_card(), Some(PlaylistItem::Presentation { presentation_id: Some(id), .. })
            if id != &self.show.presentation.id && self.docs.presentation(id).is_some_and(|p| p.doc.deck.is_some()))
    }

    /// Previous within this card, in the same order that the next take will use.
    pub(crate) fn previous_page(&self) -> Option<usize> {
        if self.show.start_pending || self.needs_deck_page() { return None; }
        let show = &self.show;
        show.saved_pages.as_ref()
            .map_or_else(|| show.enabled_from(show.index as isize - 1, -1), |saved| saved.previous)
    }

    fn check_deck(&mut self, revised: bool) {
        // Edits can add protection. Only a new segment can remove it, even
        // when the operator deletes an interleaved clip while it is playing.
        self.segment_has_deck = self.segment_has_deck || self.show.segment.as_ref().is_some_and(|live| {
            self.docs.segment_for_item(&live.rundown, &live.item)
                .is_some_and(|(s, items)| s.id == live.id && self.contains_deck(&items))
        });
        if self.deck.as_ref().is_some_and(|d| d.in_item) || !self.deck_copy_id.is_empty() {
            self.deck_copy_id = self.corrected_deck().unwrap_or_default();
        }
        let Some(deck) = &self.deck else { return };
        if self.docs.presentation(&self.show.presentation.id)
            .is_none_or(|e| !Self::speaker_deck(&e.doc) || e.revision != self.show.revision
                && !(self.pending_lyrics(e.revision) && self.show.saved_pages.is_some()
                    && Self::same_pptx_pages(&self.show.presentation, &e.doc)))
            || deck.in_item && !self.same_deck_card()
        {
            self.deck = None;
        } else if revised {
            self.enter_deck(deck.in_item);
        }
    }

    fn contains_deck(&self, items: &[&Item]) -> bool {
        items.iter().any(|item| matches!(&item.kind,
            PlaylistItem::Presentation { presentation_id: Some(id), .. }
                if self.docs.presentation(id).is_some_and(|p| Self::speaker_deck(&p.doc))))
    }

    /// Unlike the speaker, the operator may step through an inserted clip
    /// and continue the sermon. Leaving the segment needs a specific target.
    /// Announcements have no speaker, so Space leaves them.
    fn deck_boundary(&self) -> bool {
        !self.show.start_pending && (self.segment_has_deck || Self::speaker_deck(&self.show.presentation))
            && !self.show.segment.as_ref().is_some_and(|s| s.announcements)
    }

    fn can_step_to(&self, target: &str) -> bool {
        !self.deck_boundary() || self.in_live_segment(target)
    }

    /// The timer stays within these cards, whatever Space may do.
    fn in_live_segment(&self, target: &str) -> bool {
        let Some(live) = &self.show.segment else { return false };
        self.playlist.as_ref() == Some(&live.rundown) && self.item_id.as_ref() == Some(&live.item)
            && self.docs.rundown(&live.rundown).is_some_and(|r| !r.doc.archived)
            && self.docs.segment_for_item(&live.rundown, &live.item).is_some_and(|(segment, items)| {
                segment.id == live.id && items.iter().any(|item| item.id == target)
            })
    }

    fn deck_navigation(&self) -> Option<api::pb::DeckNavigation> {
        let deck = self.deck.as_ref()?;
        let show = &self.show;
        let timing = show.segment.as_ref().and_then(|s| s.timing);
        // A paused automatic segment can resume. It is not a manual deck.
        if show.start_pending || timing.is_some_and(|t| t.on_end != MediaEnd::Hold) {
            return None;
        }
        let manual = |s: &Slide| s.enabled && s.playback.is_none()
            && (timing.is_some() || s.completion.is_none())
            && s.actions.iter().all(|a| matches!(a, Action::SlideDestination { stage_only: false }
                | Action::Media { foreground: false, .. }));
        if !manual(show.on_air()?) { return None; }
        let neighbor = |step| {
            let i = show.enabled_from(show.index as isize + step, step)?;
            // Never jump past an enabled page that would start autoplay.
            manual(show.slide_at(i)?).then_some(i as u32)
        };
        let (page, pages) = show.on_air().and_then(crate::import::page_number)
            .zip(show.presentation.groups.last().and_then(|g| g.slides.last()).and_then(crate::import::page_number))
            .or_else(|| show.source_page()).unwrap_or_default();
        Some(api::pb::DeckNavigation {
            token: deck.token.to_string(), previous: neighbor(-1), next: neighbor(1),
            page, pages,
            ..Default::default()
        })
    }

    fn step_deck(&mut self, step: api::pb::DeckStep, now: f64) -> Result<Vec<Event>, String> {
        // The live command queue is shared with the operator. Recheck at
        // execution and never fall back to Next, Previous or a queued cue.
        let nav = self.deck_navigation().filter(|n| {
            n.token == step.token && self.show.index == step.from_slide as usize
        }).ok_or("The live deck or slide changed.")?;
        let target = if step.previous { nav.previous } else { nav.next }
            .ok_or("There are no more slides in this direction.")?;
        self.go_live_page(target as usize, now)
    }

    /// An edit of playlist `id` was applied. When it is the selected playlist, the live item keeps
    /// its place: an item inserted, removed or moved before it does not change what Next plays.
    pub fn playlist_edited(&mut self, id: &str, ops: &[api::pb::PlaylistOp]) {
        use api::pb::playlist_op::Op;
        if self.playlist.as_deref() != Some(id) {
            return;
        }
        for op in ops {
            let Some(i) = self.item else { return };
            self.item = match op.op.as_ref() {
                Some(Op::Insert(x)) if x.index as usize <= i => Some(i + 1),
                Some(Op::Remove(at)) if *at as usize == i => None, // the live item left the playlist
                Some(Op::Remove(at)) if (*at as usize) < i => Some(i - 1),
                Some(Op::Move(m)) => {
                    let (from, to) = (m.from as usize, m.to as usize);
                    Some(if from == i {
                        to
                    } else if from < i && to >= i {
                        i - 1
                    } else if from > i && to <= i {
                        i + 1
                    } else {
                        i
                    })
                }
                _ => Some(i),
            };
        }
    }

    /// A rundown or template edit was applied (after set_docs): the live item keeps its place by id.
    /// When it left the rundown, the position stays where it was, so Next plays the item now there.
    pub fn rundown_edited(&mut self) {
        if let (Some(id), Ok(items)) = (&self.item_id, self.items()) {
            if let Some(i) = items.iter().position(|x| x.id == *id) {
                self.item = Some(i);
            }
        }
        if let Some(s) = self.show.segment.as_mut() {
            // A move or deletion must not let an old timer cross a segment boundary.
            if let Some((segment, items)) = self.docs.segment_for_item(&s.rundown, &s.item)
                && segment.id == s.id
            {
                let skipped: &[String] = if Some(&s.rundown) == self.playlist.as_ref() { &self.skipped } else {
                    self.pending_progress.get(&s.rundown)
                        .or_else(|| self.docs.rundown(&s.rundown).map(|r| &r.doc.progress))
                        .map_or(&[], |p| &p.skipped)
                };
                s.retarget(&items, &self.docs, skipped);
            } else {
                s.next = None;
                // A card loop re-enters by ID, bypassing next. Hold this
                // picture until the operator takes the moved card again.
                if s.repeats_card() && let Some(timing) = &mut s.timing {
                    timing.on_end = MediaEnd::Hold;
                }
            }
        }
    }

    /// Check before changing the library. Selecting another run of the same
    /// segment, moving the live card or archiving the service cancels the edit.
    pub fn accepts_countdown_target(&self, edit: &api::pb::EditRundown) -> bool {
        let Some(target) = &edit.apply_countdown else { return true };
        let (Some(live), Some(api::pb::edit_rundown::Change::Replace(r))) =
            (&self.show.segment, &edit.change) else { return false };
        if r.archived || r.id != edit.id || edit.id != live.rundown || target.segment_id != live.id
            || self.playlist.as_ref() != Some(&live.rundown) || self.item_id.as_ref() != Some(&live.item)
            || !target.started.is_some_and(|at| at.is_finite() && (at - live.started).abs() <= 1e-6)
            || !self.docs.segment_for_item(&live.rundown, &live.item).is_some_and(|(s, _)| s.id == live.id)
        {
            return false;
        }
        let mut matches = r.segments.iter().filter(|s| s.id == live.id);
        let Some(segment) = matches.next() else { return false };
        matches.next().is_none() && segment.items.iter().any(|card| card.id == live.item)
            && r.segments.iter().flat_map(|s| &s.items).filter(|card| card.id == live.item).count() == 1
    }

    /// Call only after a validated, revision-checked save, on this same tick.
    pub fn apply_saved_countdown(&mut self, now: f64) {
        if let Some(live) = &mut self.show.segment
            && let Some((segment, _)) = self.docs.segment_for_item(&live.rundown, &live.item)
            && segment.id == live.id
        {
            live.apply_countdown(segment, now);
        }
    }

    pub fn changes_live_range(&self, edit: &api::pb::EditRundown) -> bool {
        use api::pb::{edit_rundown::Change, item::Kind};
        let Some(live) = self.show.segment.as_ref().filter(|s| !s.run_ended && s.rundown == edit.id) else { return false; };
        let Some(Change::Replace(replacement)) = &edit.change else { return false; };
        let Some(items) = self.docs.rundown_items(&edit.id) else { return false; };
        let id = &live.item;
        let Some(active) = items.iter().find(|card| &card.id == id) else { return false; };
        let incoming = replacement.segments.iter().flat_map(|segment| &segment.items);
        let selected = incoming.clone().find(|card| &card.id == id);
        // A clip can advance automatically. Keep its neighbours and their
        // slide ranges together until the operator leaves this sequence.
        let sequence = &active.plan.sequence_id;
        if !sequence.is_empty() {
            let before = items.iter().filter(|i| &i.plan.sequence_id == sequence)
                .map(|i| (i.id.as_str(), api::rundown::item(i, false).kind));
            let after = incoming.filter(|i| &i.sequence_id == sequence)
                .map(|i| (i.id.as_str(), i.kind.clone()));
            if before.ne(after) { return true; }
        } else if selected.is_some_and(|card| !card.sequence_id.is_empty()) {
            return true;
        }
        let Some(Kind::Presentation(next)) = selected.and_then(|card| card.kind.as_ref()) else { return false; };
        let PlaylistItem::Presentation { presentation_id, slide_range, .. } = &active.kind else { return false; };
        // A replacement deck owns different page ids. The on-air version
        // and its order stay latched. Only a new explicit take loads the copy.
        let deck = |id: Option<&str>| id.and_then(|id| self.docs.presentation(id)).is_some_and(|p| p.doc.deck.is_some());
        if *presentation_id != next.presentation_id && deck(presentation_id.as_deref()) && deck(next.presentation_id.as_deref()) {
            return false;
        }
        // Allow validated word breaks on this exact passage. Cutting a
        // different range out of a shared deck still needs a new take.
        if *presentation_id == next.presentation_id && presentation_id.as_deref() == Some(&self.show.presentation.id)
            && self.show.presentation.bible_reference.is_some()
            && slide_range.as_ref().is_none_or(|r| r.first_slide_id.is_none() && r.last_slide_id.is_none())
            && next.slide_range.as_ref().is_none_or(|r| r.first_slide_id.is_none() && r.last_slide_id.is_none())
        {
            return false;
        }
        slide_range.as_ref().map(api::convert::slide_range_pb) != next.slide_range
    }

    fn resume_point(&self, item: Option<&str>, previous: Option<&engine::model::ResumePoint>,
        confirmed_ms: i64) -> Option<engine::model::ResumePoint> {
        let show = &self.show;
        if show.waiting_for_picture() { return None; }
        let segment = show.segment.as_ref()?;
        let slide = show.on_air().filter(|s| !s.id.is_empty() && !segment.run_ended
            && item == Some(segment.item.as_str())
            && !segment.video && segment.timing.is_none_or(|t| t.on_end == MediaEnd::Hold)
            && s.playback.is_none()
            // A background cue can leave the last lyric visible. It is not
            // a slide of that media card and cannot be resumed there.
            && self.docs.segment_for_item(&segment.rundown, &segment.item)
                .is_some_and(|(group, cards)| group.id == segment.id && cards.iter().any(|card|
                    card.id == segment.item && matches!(card.kind, PlaylistItem::Presentation { .. })))
            && self.docs.presentation(&show.presentation.id).is_some())?;
        let mut hidden = show.hidden_outputs();
        hidden.sort_unstable();
        let mut point = engine::model::ResumePoint {
            content: api::library::resume_content(slide),
            segment_id: segment.id.clone(), presentation_id: show.presentation.id.clone(),
            revision: show.revision, slide_id: slide.id.clone(), index: show.index as u32,
            occurrence: show.current_occurrence(), confirmed_ms,
            preset: show.look_name().unwrap_or_default(), hidden,
        };
        if let Some(old) = previous {
            point.confirmed_ms = old.confirmed_ms;
            if *old == point { return Some(point); }
        }
        point.confirmed_ms = confirmed_ms;
        Some(point)
    }

    fn checkpoint(&mut self, confirmed_ms: i64) {
        let Some(id) = self.live_rundown() else { return; };
        if self.playlist.as_deref() == Some(id) {
            self.resume = self.resume_point(self.item_id.as_deref(), self.resume.as_ref(), confirmed_ms);
        } else {
            // Steps and clears still affect the held song while browsing another service.
            let id = id.to_owned();
            self.resume = None;
            if let Some(mut p) = self.pending_progress.remove(&id)
                .or_else(|| self.docs.rundown(&id).map(|r| r.doc.progress.clone()))
            {
                p.resume = self.resume_point(p.item.as_deref(), p.resume.as_ref(), confirmed_ms);
                self.pending_progress.insert(id, p);
            }
        }
    }

    /// Commit every cursor touched in this frame, with one recovery point
    /// for the picture that was actually composed. Previews never call this.
    pub fn save_progress(&mut self, docs: &mut api::Library, last_service: &mut Option<String>, confirmed_ms: i64) -> Vec<String> {
        self.checkpoint(confirmed_ms);
        if last_service.is_some() && self.live_rundown().is_none() { self.resume = None; }
        let mut updates = Vec::new();
        let selected = self.progress();
        for (id, progress) in self.pending_progress.drain().chain(selected) {
            if docs.set_progress(&id, &progress) { updates.push(id); }
        }
        let live = self.live_rundown();
        if last_service.as_deref() != live {
            for retired in docs.clear_other_checkpoints(live) {
                if !updates.contains(&retired) { updates.push(retired); }
            }
            *last_service = live.map(str::to_owned);
        }
        updates
    }

    /// Keep guest uploads locked across slide clears, breaks and changes of selection.
    /// A reset ends this run even if the last frame is still on screen.
    pub fn live_rundown(&self) -> Option<&str> {
        self.show.segment.as_ref().filter(|s| !s.run_ended)
            .map(|s| s.rundown.as_str())
    }

    /// Selecting another service can leave the last picture on the screens.
    /// Retire older recovery points only after an actual take in that service.
    pub fn confirmed_rundown(&self) -> Option<&str> {
        let live = self.show.segment.as_ref()?;
        (!live.run_ended && !self.show.start_pending && Some(&live.rundown) == self.playlist.as_ref()
            && Some(&live.item) == self.item_id.as_ref()).then_some(live.rundown.as_str())
    }

    /// The selected rundown's id and its progress, for the library and the store.
    pub fn progress(&self) -> Option<(String, Progress)> {
        let id = self
            .playlist
            .clone()
            .filter(|id| self.docs.rundown(id).is_some())?;
        Some((
            id,
            Progress {
                resume: self.resume.clone(),
                item: self.item_id.clone(),
                done: self.done.clone(),
                skipped: self.skipped.clone(),
                run: self.run,
            },
        ))
    }

    /// The selected rundown's (or playlist's) items in playing order; a playlist's have no ids.
    fn items(&self) -> Result<Vec<Item>, String> {
        let id = self.playlist.as_deref().ok_or("no rundown selected")?;
        if let Some(items) = self.docs.rundown_items(id) {
            return Ok(items);
        }
        let p =
            find_playlist(self.docs.playlists(), id).ok_or_else(|| format!("no rundown {id}"))?;
        Ok(p.items
            .iter()
            .map(|kind| Item {
                id: String::new(),
                kind: kind.clone(),
                operator_note: String::new(),
                plan: Default::default(),
            })
            .collect())
    }

    /// The live item's index: by id in a rundown (it may have moved), else as last set.
    fn live_index(&self, items: &[Item]) -> Option<usize> {
        match &self.item_id {
            Some(id) => items.iter().position(|x| x.id == *id),
            None => self.item,
        }
    }

    /// Search forward from this slot or backward just before it. If the
    /// card disappeared, its old slot is known only during the same run.
    fn step_boundary(&self, current: Option<usize>, count: usize, forward: bool) -> Option<usize> {
        if let Some(index) = current {
            Some(index + usize::from(forward))
        } else if self.item_id.is_some() {
            self.item.map(|slot| slot.min(count))
        } else {
            Some(if forward { 0 } else { count })
        }
    }

    fn repeat_target(&self) -> Option<&str> {
        let segment = self.show.segment.as_ref()?;
        let next = segment.next.as_deref()?;
        (segment.media.repeat && self.in_live_segment(next)).then_some(next)
    }

    /// The show as `commands` would leave it, settled, without changing this one: the Next monitor.
    pub fn ahead(&self, commands: &[Command], now: f64) -> Result<Show, String> {
        let mut c = self.clone();
        c.undo.clear();
        for command in commands {
            // An app selects its rundown with the first take. The picture of that take is wanted before it.
            if let Command::AtRundown { expected, .. } = command
                && !expected.rundown_id.is_empty() && c.playlist.as_ref() != Some(&expected.rundown_id)
            {
                c.apply(Command::SelectPlaylist { id: expected.rundown_id.clone() }, now)?;
            }
            c.apply(command.clone(), now)?;
        }
        c.show.settle();
        Ok(c.show)
    }

    /// The saved version of the current clip can be primed without taking it.
    /// A new file or another card at the old position must never be substituted.
    pub(crate) fn edited_video(&self) -> Option<(String, &str, MediaPlayback)> {
        let slide = self.show.on_air()?;
        let playing = slide.playback?;
        let Element::Video { path: current, .. } = slide.elements.first()? else { return None; };
        let live = self.show.segment.as_ref()?;
        let id = self.item_id.as_ref()?;
        if live.item != *id || self.playlist.as_ref() != Some(&live.rundown) { return None; }
        let (segment, items) = self.docs.segment_for_item(&live.rundown, id)?;
        let item = items.into_iter().find(|i| i.id == *id)?;
        let PlaylistItem::Media { path, standalone: true, playback, .. } = &item.kind else { return None; };
        let saved = standalone_playback(*playback);
        if segment.id != live.id || path != current || saved == playing { return None; }
        Some((media_slide_id(id, self.item?, path, saved), path, saved))
    }

    /// The update decision must use this command's output, even if the
    /// current frame's new preview has not reached the operator yet.
    pub fn restart_position(&self, now: f64) -> Option<u64> {
        (self.live_rundown().is_some() || self.show.anything_on_air(now)).then_some(self.position)
    }

    fn bump_position(&mut self) {
        self.position += 1;
        self.preview = None;
    }

    fn return_point(&self) -> Option<&ReadingReturn> {
        let saved = self.interrupted.as_ref()?;
        let rundown = self.confirmed_rundown()?;
        let (segment, items) = self.docs.segment_for_item(rundown, &saved.reading)?;
        if self.docs.rundown(rundown)?.doc.archived || self.item_id.as_ref() != Some(&saved.reading)
            || self.show.segment.as_ref()?.id != segment.id || self.skipped.contains(&saved.card)
        {
            return None;
        }
        // A rundown edit can move the original card or change its playing
        // order without changing the presentation revision.
        let card = items.iter().find(|item| item.id == saved.card)?;
        let (doc, revision, order) = Self::card_order(&self.docs, &card.kind).ok()?;
        let &(group, page) = order.get(saved.index)?;
        let slide = &doc.groups[group].slides[page];
        (doc.id == saved.deck && revision == saved.revision && slide.enabled && slide.id == saved.slide
            && crate::show::occurrence_at(&order, saved.index) == saved.occurrence)
            .then_some(saved)
    }

    fn interrupt(&self, target: &str) -> Option<ReadingReturn> {
        let rundown = self.confirmed_rundown()?;
        let live = self.show.segment.as_ref()?;
        let (seg, _) = self.docs.segment_for_item(rundown, target)?;
        if seg.id != live.id || target == live.item { return None; }
        if let Some(saved) = self.return_point() {
            return Some(ReadingReturn { reading: target.to_owned(), ..saved.clone() });
        }
        // Media cards have no addressable page to return to. A video has
        // a synthetic slide, and a background may still show the last song.
        if !matches!(self.live_card(), Some(PlaylistItem::Presentation { .. })) { return None; }
        let show = &self.show;
        Some(ReadingReturn {
            reading: target.to_owned(), card: live.item.clone(), deck: show.presentation.id.clone(),
            slide: show.on_air()?.id.clone(), index: show.index,
            occurrence: show.current_occurrence(), revision: show.revision,
            started: live.item_started, estimated_seconds: live.estimated_seconds,
        })
    }

    // Check the exact occurrence of a repeated group before switching back.
    // A reordered or removed card must never fall through to the next segment.
    fn resume_reading(&mut self, now: f64) -> Result<Vec<Event>, String> {
        let saved = self.return_point().ok_or(STALE_TARGET)?;
        let mut next = self.clone();
        let events = next.apply_one(Command::GoSlideIn {
            item_id: saved.card.clone(), presentation_id: saved.deck.clone(), index: saved.index,
        }, now)?;
        if next.show.on_air().is_none_or(|slide| slide.id != saved.slide) {
            return Err(STALE_TARGET.into());
        }
        *self = next;
        Ok(events)
    }

    /// Stage and the media preloader share the natural next cue at a rundown boundary.
    /// A media item occupies its own step, even without a stage display connected.
    pub fn refresh_stage_next(&mut self, now: f64) {
        let returning = self.return_point();
        let restore = self.show.cleared && !self.show.start_pending;
        self.preview = Some(api::pb::CuePreview {
            position: self.position,
            revision: self.playlist.as_deref().and_then(|id| self.docs.rundown(id)).map_or(0, |r| r.revision),
            restore,
            restarts_music: restore && self.show.audio.is_none()
                && self.show.segment.as_ref().is_some_and(|s| s.music_returns()),
            return_item_id: returning.map(|p| p.card.clone()).unwrap_or_default(),
            return_slide: returning.map(|p| p.index as u32),
            ..Default::default()
        });
        self.show.set_stage_next_item(None);
        self.show.stage_title = None;
        self.show.next_title.clear();
        self.show.speaker_video = None;
        if self.playlist.is_some() && (!self.show.cleared || self.show.start_pending)
            && let Ok(items) = self.items()
        {
            let current = self.live_index(&items).filter(|_| !self.show.start_pending || self.item_id.is_some());
            // The selected rundown controls the next step. Stage and the
            // speaker portal describe the card that is actually on screen.
            let live = self.show.segment.as_ref().filter(|s| !s.run_ended && !self.show.cleared);
            let held = live.filter(|s| Some(&s.rundown) != self.playlist.as_ref())
                .map(|s| self.docs.rundown_items(&s.rundown).unwrap_or_default());
            let stage = held.as_deref().unwrap_or(&items);
            let active = live.and_then(|s| stage.iter().position(|item| item.id == s.item));
            self.show.stage_title = active.map(|n| &stage[n])
                .filter(|item| !item.plan.planning_title.trim().is_empty())
                .map(|item| item.plan.planning_title.clone());
            if self.interrupted.is_none() && let Some(n) = active && let Some(item) = stage.get(n)
                && !item.plan.sequence_id.is_empty() && self.show.upcoming().is_none()
            {
                let playing = live.is_some_and(|s| s.video);
                let clip = if playing { Some(item) } else {
                    stage[n+1..].iter().find(|next| !self.skipped.contains(&next.id))
                };
                if let Some(clip) = clip && clip.plan.sequence_id == item.plan.sequence_id
                    && let PlaylistItem::Media { path, standalone:true, .. } = &clip.kind
                    && crate::videos::is_video(path)
                    && (playing || held.is_none() && self.can_step_to(&clip.id))
                    && let Some(root) = stage.iter().find(|i| i.plan.sequence_id == item.plan.sequence_id
                        && matches!(i.kind, PlaylistItem::Presentation { .. }))
                {
                    self.show.speaker_video = Some(crate::show::SpeakerVideo {
                        root: root.id.clone(), item: clip.id.clone(), playing, duration: clip.plan.duration_seconds,
                    });
                }
            }
            let start = if self.interrupted.is_some() {
                self.preview.as_ref().filter(|p| p.return_slide.is_some())
                    .and_then(|p| items.iter().position(|item| item.id == p.return_item_id))
            } else {
                self.repeat_target().and_then(|id| items.iter().position(|item| item.id == id))
                    .or_else(|| self.step_boundary(current, items.len(), true))
            };
            let Some(start) = start else { self.predict_step(now); return; };
            // MC view follows the next playable card, even mid-song. It
            // respects omitted cards and the manual sermon boundary.
            for item in items.iter().skip(start) {
                if !self.can_step_to(&item.id) { break; }
                if self.skipped.contains(&item.id) { continue; }
                let title = match &item.kind {
                    PlaylistItem::Presentation { name, .. } if Self::card_entry(&self.docs, &item.kind, false).is_ok() => name,
                    PlaylistItem::Media { name, .. } | PlaylistItem::Laptop { name } => name,
                    _ => continue,
                };
                self.show.next_title = if item.plan.planning_title.trim().is_empty() {
                    title.clone()
                } else { item.plan.planning_title.clone() };
                break;
            }
        }
        self.predict_step(now);
    }

    fn predict_step(&mut self, now: f64) {
        let show = &self.show;
        // No copy or document traversal for a normal step inside an unchanged card.
        if !show.start_pending && show.saved_pages.is_none() && self.deck_copy_id.is_empty()
            && !self.pending_lyrics.as_ref().is_some_and(|(id, revision)|
                id == &show.presentation.id && *revision != show.revision)
            && let Some(index) = if show.cleared || show.covered() { Some(show.index) }
                else { show.enabled_from(show.index as isize + 1, 1) }
        {
            let p = self.preview.as_mut().unwrap();
            p.item_id = self.item_id.clone().unwrap_or_default();
            p.presentation_id = show.presentation.id.clone();
            p.presentation_revision = show.revision;
            p.slide = Some(index as u32);
            return;
        }
        let mut next = self.clone();
        let Ok(events) = next.apply(Command::Advance, now) else { return; };
        let p = self.preview.as_mut().unwrap();
        p.item_id = next.item_id.clone().unwrap_or_default();
        if !events.iter().any(|e| matches!(e, Event::SlideChanged { .. })) {
            // A legacy background has a single cue but no slide of its own.
            // Do not describe the previous song or video as its content.
            if events.iter().any(|e| matches!(e, Event::BackgroundChanged { .. })) {
                p.slide = Some(0);
            }
            return;
        }
        p.presentation_id = next.show.presentation.id.clone();
        p.presentation_revision = next.show.revision;
        p.slide = Some(next.show.index as u32);
        p.returning = p.return_slide.is_some() && p.item_id == p.return_item_id;
        if let Some(slide) = next.show.on_air()
            && let Some(settings) = slide.playback
            && let Some(Element::Video { path, .. }) = slide.elements.first()
            && crate::videos::is_video(path)
        {
            p.video = true;
            p.muted = settings.volume_percent == Some(0);
            p.seconds = settings.end_ms.and_then(|end| end.checked_sub(settings.start_ms))
                .map(|ms| ms.div_ceil(1000)).or_else(|| next.items().ok()?.get(next.item?)?.plan.duration_seconds);
        }
        if self.playlist.is_some() && self.show.upcoming().is_none() && !p.restore {
            // Left alone, a loop goes round: Stage and the preloader follow the timer, not Space.
            if let Some(id) = self.repeat_target() {
                let round = Command::GoItemId { id: id.to_owned() };
                next = self.clone();
                if next.apply(round, now).is_err() { return; }
            }
            self.show.set_stage_next_item(Some(&next.show));
        }
    }

    fn presentation(&self, id: &str) -> Result<(Arc<Presentation>, u64), String> {
        self.docs
            .presentation(id)
            .map(|e| (e.doc.clone(), e.revision))
            .ok_or_else(|| format!("no presentation {id}"))
    }

    fn card_order(docs: &api::Library, card: &PlaylistItem) -> Result<CardOrder, String> {
        let PlaylistItem::Presentation {
            presentation_id: Some(id), name, arrangement, group_order, slide_range, ..
        } = card else { return Err("the item is not a presentation".into()); };
        let entry = docs.presentation(id).ok_or_else(|| format!("{name} is not in the library"))?;
        let doc = engine::bible::paginate(entry.doc.clone(), slide_range.as_ref())?;
        let order = crate::show::playing_range(&doc, arrangement.as_deref(), group_order, slide_range.as_ref());
        Ok((doc, entry.revision, order))
    }

    /// One source of truth for a card's entry point. Skip a missing
    /// presentation, a stale range and a card with no enabled slides before
    /// changing the active look, position, or segment.
    pub(crate) fn card_entry(
        docs: &api::Library, card: &PlaylistItem, last: bool,
    ) -> Result<(Arc<Presentation>, u64, usize), String> {
        let (doc, revision, order) = Self::card_order(docs, card)?;
        let enabled = |&(g, s): &(usize, usize)| doc.groups[g].slides[s].enabled;
        let position = if last { order.iter().rposition(enabled) } else { order.iter().position(enabled) };
        let index = position.ok_or_else(|| {
            let name = if let PlaylistItem::Presentation { name, .. } = card { name } else { &doc.name };
            format!("{name} has no enabled slides in this card")
        })?;
        Ok((doc, revision, index))
    }

    /// The selected rundown's item `id`, by index.
    fn item_index(&self, id: &str) -> Result<usize, String> {
        self.items()?
            .iter()
            .position(|x| x.id == id)
            .ok_or_else(|| format!("the rundown has no item {id}"))
    }

    /// Keep the visible slide untouched while editing. At the next take
    /// (including a repeat), resolve settings from the card that is on air.
    /// Never re-enter the segment, restart its clocks or follow a reused slot.
    fn refresh_live_card(&mut self, now: f64) {
        let Some(live) = self.show.segment.as_ref() else { return; };
        if self.show.start_pending || self.playlist.as_ref() != Some(&live.rundown)
            || self.item_id.as_ref() != Some(&live.item)
            || self.docs.rundown(&live.rundown).is_none_or(|r| r.doc.archived)
        {
            return;
        }
        let Some((segment, items)) = self.docs.segment_for_item(&live.rundown, &live.item)
            .filter(|(s, _)| s.id == live.id) else { return; };
        let Some(&card) = items.iter().find(|c| c.id == live.item) else { return; };
        let PlaylistItem::Presentation {
            presentation_id: Some(id), display_preset_id, display_override, background_path, ..
        } = &card.kind else { return; };
        if *id != self.show.presentation.id { return; }
        self.show.refresh_item_style(display_preset_id.as_ref(), display_override.as_deref(), background_path.as_ref());
        let live = self.show.segment.as_mut().unwrap();
        let was_music = live.music;
        live.update_media(segment, now);
        live.select(card, &items, &self.docs, &self.skipped, now);
        if live.music || was_music { self.show.audio = live.track_path().map(str::to_owned); }
    }

    fn go_live_page(&mut self, index: usize, now: f64) -> Result<Vec<Event>, String> {
        if !self.deck_copy_id.is_empty() {
            return self.apply_one(Command::GoSlide {
                presentation_id: self.deck_copy_id.clone(), index, item: self.item,
            }, now);
        }
        let show = &self.show;
        if let Some(saved) = &show.saved_pages {
            return self.go(
                (saved.presentation.clone(), saved.revision),
                (show.arrangement().map(str::to_owned), show.group_order().to_vec(), saved.range.clone()),
                index, now, |cue| cue.refresh_live_card(now),
            );
        }
        if self.docs.presentation(&show.presentation.id)
            .is_some_and(|e| e.revision != show.revision && self.pending_lyrics(e.revision))
        {
            return self.apply_one(Command::GoSlide {
                presentation_id: show.presentation.id.clone(), index, item: self.item,
            }, now);
        }
        self.go(
            (show.presentation.clone(), show.revision),
            (show.arrangement().map(str::to_owned), show.group_order().to_vec(), show.slide_range().cloned()),
            index, now, |cue| cue.refresh_live_card(now),
        )
    }

    fn go(
        &mut self,
        (presentation, revision): (Arc<Presentation>, u64),
        (arrangement, group_order, range): (Option<String>, Vec<String>, Option<SlideRange>),
        index: usize,
        now: f64,
        prepare: impl FnOnce(&mut Self),
    ) -> Result<Vec<Event>, String> {
        let same_order = presentation.id == self.show.presentation.id && revision == self.show.revision
            && arrangement.as_deref() == self.show.arrangement()
            && group_order == self.show.group_order() && range.as_ref() == self.show.slide_range();
        let count = if same_order { self.show.len() } else {
            crate::show::playing_range(&presentation, arrangement.as_deref(), &group_order, range.as_ref()).len()
        };
        if index >= count {
            return Err(format!(
                "{} has {count} slides, no slide {index}",
                presentation.name
            ));
        }
        // A stale page request must not change the design of the next valid slide.
        let audio = self.show.audio.clone();
        prepare(self);
        let presentation_id = presentation.id.clone();
        self.video_end = None;
        self.advanced = None;
        self.picture_since = Some(now);
        if let Some(s) = &mut self.show.segment { s.reset_slide(now); }
        if same_order {
            self.show.go(index, now);
        } else {
            self.show
                .switch(presentation, revision, arrangement, group_order, range, index, now);
        }
        self.bump_position();
        let mut events = vec![Event::SlideChanged { presentation_id, index }];
        if self.show.audio != audio {
            events.push(Event::AudioChanged { path: self.show.audio.clone() });
        }
        Ok(events)
    }

    /// Item `index` of the selected playlist, if it can go live.
    fn go_item(&mut self, index: usize, last_slide: bool, now: f64) -> Result<Vec<Event>, String> {
        let Item {
            id: item_id,
            kind: item,
            ..
        } = self
            .items()?
            .get(index)
            .cloned()
            .ok_or_else(|| format!("the rundown has no item {index}"))?;
        let mut events = match &item {
            PlaylistItem::Presentation {
                presentation_id: Some(_),
                arrangement,
                group_order,
                slide_range,
                background_path,
                display_preset_id,
                display_override,
                ..
            } => {
                let (doc, revision, index) = Self::card_entry(&self.docs, &item, last_slide)?;
                let events = self.go(
                    (doc, revision), (arrangement.clone(), group_order.clone(), slide_range.clone()), index, now,
                    |cue| {
                        let show = &mut cue.show;
                        show.release_picks();
                        show.set_item_preset(display_preset_id.clone(), display_override.as_deref());
                    },
                )?;
                self.show.set_item_background(background_path.clone());
                events
            }
            PlaylistItem::Media { name, path, standalone: true, playback, display_preset_id, display_override } => {
                let playback = standalone_playback(*playback);
                let rect = [0.0, 0.0, 1920.0, 1080.0];
                let element = if crate::videos::is_video(path) {
                    Element::Video {
                        name: name.clone(), rect, path: path.clone(), opacity: 1.0,
                        looping: playback.on_end == MediaEnd::Loop,
                    }
                } else {
                    Element::Image { group: String::new(), name: name.clone(), rect, path: path.clone(), opacity: 1.0 }
                };
                // A full picture is a cue of its own. Leaving it follows the normal next-item path.
                let id = media_slide_id(&item_id, index, path, playback);
                let events = self.go((Arc::new(Presentation {
                    id: id.clone(),
                    name: name.clone(),
                    groups: vec![Group {
                        slides: vec![Slide {
                            id,
                            label: name.clone(),
                            enabled: true,
                            size: [1920.0, 1080.0],
                            elements: vec![element],
                            playback: Some(playback),
                            actions: vec![Action::Clear { target: "background".into() }],
                            transition: Some(Transition { name: "cut".into(), duration: 0.0, direction: None }),
                            ..Default::default()
                        }],
                        ..Default::default()
                    }],
                    ..Default::default()
                }), 0), (None, vec![], None), 0, now, |cue| {
                    let show = &mut cue.show;
                    show.release_picks();
                    show.set_item_preset(display_preset_id.clone(), display_override.as_deref());
                })?;
                self.show.set_item_background(None);
                events
            }
            PlaylistItem::Laptop { name } => {
                // The speaker's laptop (laptop.rs): a live picture that fills the screen like a video card.
                let playback = MediaPlayback { on_end: MediaEnd::Hold, ..Default::default() };
                let path = crate::laptop::input().path();
                let id = media_slide_id(&item_id, index, &path, playback);
                let element = Element::Video {
                    name: name.clone(), rect: [0.0, 0.0, 1920.0, 1080.0],
                    path, opacity: 1.0, looping: false,
                };
                let events = self.go((Arc::new(Presentation {
                    id: id.clone(),
                    name: name.clone(),
                    groups: vec![Group {
                        slides: vec![Slide {
                            id,
                            label: name.clone(),
                            enabled: true,
                            size: [1920.0, 1080.0],
                            elements: vec![element],
                            playback: Some(playback),
                            actions: vec![Action::Clear { target: "background".into() }],
                            transition: Some(Transition { name: "cut".into(), duration: 0.0, direction: None }),
                            ..Default::default()
                        }],
                        ..Default::default()
                    }],
                    ..Default::default()
                }), 0), (None, vec![], None), 0, now, |cue| {
                    let show = &mut cue.show;
                    show.release_picks();
                    show.set_item_preset(None, None);
                })?;
                self.show.set_item_background(None);
                events
            }
            PlaylistItem::Media { path, .. } => {
                self.show.release_picks();
                self.show.set_item_background(None);
                self.show.set_background(Some(path.clone()));
                self.bump_position();
                vec![Event::BackgroundChanged {
                    path: Some(path.clone()),
                }]
            }
            PlaylistItem::Presentation { name, .. } => {
                return Err(format!("{name} is not in the library"));
            }
            PlaylistItem::Header { name }
            | PlaylistItem::Placeholder { name }
            | PlaylistItem::Cue { name }
            | PlaylistItem::StageNote { text: name } => {
                return Err(format!("{name} cannot go live")); // stepping skips it
            }
        };
        self.show.start_pending = false;
        self.item = Some(index);
        events.push(Event::PlaylistItemChanged { index });
        self.mark_live(item_id, &mut events, now);
        if matches!(item, PlaylistItem::Presentation { .. }) {
            self.enter_deck(true);
        } else {
            self.deck = None;
        }
        Ok(events)
    }

    /// Rundown item `id` is at the live position now (a playlist's items have no id).
    fn mark_live(&mut self, id: String, events: &mut Vec<Event>, now: f64) {
        // An inserted reading is a detour. Once we leave it, normal traversal
        // must pass over it, including the timer and the next preview. As with
        // any skipped card, a direct take can bring it back in this run.
        let mut resumed = None;
        if let Some(saved) = &self.interrupted && saved.reading != id {
            if saved.card == id { resumed = Some((saved.started, saved.estimated_seconds)); }
            if self.item_id.as_ref() == Some(&saved.reading) && !self.skipped.contains(&saved.reading) {
                self.skipped.push(saved.reading.clone());
            }
            self.interrupted = None;
        }
        self.show.saved_pages = None;
        self.deck_copy_id.clear();
        if events.iter().any(|event| matches!(event, Event::SlideChanged { .. })) {
            self.show.card_entrance();
        }
        let mut previous = self.show.segment.take();
        let mut entered = true;
        let protected = std::mem::take(&mut self.segment_has_deck);
        let before = self.show.audio.clone();
        if previous.as_ref().is_some_and(|s| s.music) { self.show.audio = None; }
        if let Some(rundown) = &self.playlist
            && let Some((segment, items)) = self.docs.segment_for_item(rundown, &id)
            && let Some(item) = items.iter().find(|v| v.id == id)
        {
            // Start over leaves the current picture on air, but the first cue
            // of the new run must start its own clock and soundtrack.
            entered = self.item_id.is_none() || previous.as_ref().is_none_or(|s| {
                s.run_ended || s.rundown != *rundown || s.id != segment.id
            });
            self.segment_has_deck = protected && !entered || self.contains_deck(&items);
            let mut live = if entered {
                let mut next = crate::segment::LiveSegment::new(rundown, segment, now);
                if let Some(prior) = previous.as_ref().filter(|s| !s.run_ended && s.rundown == *rundown) {
                    next.run_started = prior.run_started;
                }
                next
            } else {
                previous.take().unwrap()
            };
            live.update_media(segment, now);
            // A deliberate direct take restores the card. Next, Previous and
            // the automatic timer never target an omitted card themselves.
            self.skipped.retain(|skipped| skipped != &id);
            live.select(item, &items, &self.docs, &self.skipped, now);
            if let Some((started, estimate)) = resumed {
                live.item_started = started;
                live.estimated_seconds = estimate;
            }
            if live.music { self.show.audio = live.track_path().map(str::to_owned); }
            self.show.segment = Some(live);
        }
        if entered {
            self.show.change_stage_segment(previous.as_ref(), now);
        }
        if before != self.show.audio {
            events.push(Event::AudioChanged { path: self.show.audio.clone() });
        }
        if id.is_empty() {
            self.item_id = None;
            return;
        }
        if !self.done.contains(&id) {
            self.done.push(id.clone());
        }
        self.item_id = Some(id.clone());
        events.push(Event::ItemChanged { id });
    }

    /// The nearest item from `from` stepping by `step` that can go live.
    fn step_item(&mut self, step: isize, last_slide: bool, now: f64) -> Result<Vec<Event>, String> {
        let list = self.items()?;
        let items = list.len() as isize;
        let current = self.live_index(&list);
        let start = self.step_boundary(current, list.len(), step > 0).ok_or(STALE_TARGET)?;
        let mut i = start as isize - isize::from(step > 0);
        loop {
            i += step;
            if i < 0 || i >= items {
                return Err("no further item in the playlist".into());
            }
            if !self.can_step_to(&list[i as usize].id) {
                return Err("Select a card to leave this presentation.".into());
            }
            if self.skipped.contains(&list[i as usize].id) { continue; }
            if let Ok(events) = self.go_item(i as usize, last_slide, now) {
                return Ok(events);
            }
        }
    }

    /// A visit estimate never drives playback. Omission marks travel with
    /// the existing per-service progress, independent of the saved card data.
    fn change_run(&mut self, command: &api::pb::SegmentControl, now: f64) -> Result<Vec<Event>, String> {
        use api::pb::segment_control::Action as Control;
        let change = command.run_change.as_ref().ok_or("Missing run details.")?;
        let s = self.show.segment.as_ref().ok_or("No segment is live.")?;
        s.validate(command)?;
        let entry = self.docs.rundown(&s.rundown).ok_or("The rundown is unavailable.")?;
        if self.playlist.as_ref() != Some(&s.rundown) || self.item_id.as_ref() != Some(&s.item)
            || change.item_id != s.item || change.run != self.run || command.started.is_none()
            || !change.item_started.is_some_and(|v| (v - s.item_started).abs() <= 1e-6)
            || command.rundown_revision != Some(entry.revision) || entry.doc.archived
            || self.docs.segment_for_item(&s.rundown, &s.item).is_none_or(|(segment, _)| segment.id != s.id)
        {
            return Err("The service or the live card changed.".into());
        }
        if command.action() == Control::EndLive {
            if s.run_ended || change.from_position != Some(self.position) || !change.item_ids.is_empty()
                || change.expected_seconds.is_some() || change.estimated_seconds.is_some()
            {
                return Err(STALE_TARGET.into());
            }
            // End this visit, not the saved run. An Undo or a queued phone step
            // must never resurrect the retired picture or its speaker controls.
            self.show.end_live(now);
            self.segment_has_deck = false;
            self.interrupted = None;
            self.deck = None;
            self.deck_copy_id.clear();
            self.resume = None;
            self.undo.clear();
            self.bump_position();
            return Ok(vec![Event::Cleared(Layer::All)]);
        }
        if command.action() == Control::ChangeEstimate {
            if change.expected_seconds != s.estimated_seconds || !change.item_ids.is_empty()
                || change.estimated_seconds.is_some_and(|seconds| seconds > 86_400)
            {
                return Err("Check the estimated duration again.".into());
            }
            self.show.segment.as_mut().unwrap().estimated_seconds = change.estimated_seconds;
            return Ok(Vec::new());
        }
        let items = self.items()?;
        let at = self.live_index(&items).ok_or("The live card moved.")?;
        let restore = command.action() == Control::RestoreItems;
        let ids: std::collections::HashSet<_> = change.item_ids.iter().collect();
        if ids.is_empty() || ids.len() != change.item_ids.len() || change.expected_seconds.is_some()
            || change.estimated_seconds.is_some() || ids.iter().any(|id| self.skipped.contains(id) != restore)
            || items.iter().enumerate().filter(|(i, it)| (restore || *i > at) && ids.contains(&it.id)).count() != ids.len()
        {
            return Err("Check the cards to skip or restore.".into());
        }
        if restore {
            self.skipped.retain(|id| !ids.contains(id));
        } else {
            self.skipped.extend(change.item_ids.iter().cloned());
        }
        // The current frame can be identical while Next now has a different target.
        self.bump_position();
        self.rundown_edited();
        Ok(Vec::new())
    }

    /// Applies one command at clock time `now`. An error leaves the live show unchanged.
    pub fn apply(&mut self, command: Command, now: f64) -> Result<Vec<Event>, String> {
        let change = match &command {
            Command::Undo => return self.undo(now),
            Command::Clear(layer) => Some(LayerChange::Clear(*layer)),
            Command::ShowBackground => Some(LayerChange::ShowBackground),
            Command::SetLook { .. } | Command::AutoLook => Some(LayerChange::Look),
            Command::SetDisplayPreset { name } => Some(if self.show.find_stage_layout(name).is_some() {
                LayerChange::Preset
            } else {
                LayerChange::Look
            }),
            Command::AutoDisplayPreset => Some(LayerChange::Preset),
            Command::Timer { name, op: TimerOp::Reset | TimerOp::Set(_) | TimerOp::Restart } =>
                Some(LayerChange::Timer(name.clone())),
            _ => None,
        };
        let mut layers = change.map(|change| self.show.layers_for(change));
        let stage_timer = match command {
            Command::Clear(Layer::All) | Command::StartOver | Command::StageTimer { op: StageTimerOp::End, .. } =>
                self.show.stage_timer_undo(now),
            _ => None,
        };
        let forget = matches!(command, Command::StartOver | Command::Clear(Layer::All | Layer::Slide));
        let mut result = self.apply_one(command, now);
        if forget && result.is_ok() { self.resume = None; }
        // The first take after Clear all starts the layers of its segment again.
        let silent = self.show.audio.is_none();
        if let Ok(events) = &mut result
            && events.iter().any(|e| matches!(e, Event::SlideChanged { .. } | Event::ItemChanged { .. }))
            && let Some(s) = &mut self.show.segment
            && s.resume(silent)
        {
            self.show.audio = s.track_path().map(str::to_owned);
            events.push(Event::AudioChanged { path: self.show.audio.clone() });
        }
        // A slide or media taken live ends standby: the operator moved on.
        if let Ok(events) = &result && self.show.standby_on() {
            if events.iter().any(|e| matches!(e, Event::SlideChanged { .. })) {
                self.show.leave_standby(now);
            } else if events.iter().any(|e| matches!(e, Event::BackgroundChanged { path: Some(_) })) {
                self.show.set_standby(false, now);
            }
        }
        if result.is_ok() && (layers.is_some() || stage_timer.is_some()) {
            if let Some(layers) = &mut layers { layers.applied(&self.show); }
            self.undo.push(UndoStep { layers, stage_timer });
            if self.undo.len() > UNDO_STEPS {
                self.undo.remove(0);
            }
        }
        result
    }

    fn undo(&mut self, now: f64) -> Result<Vec<Event>, String> {
        let step = self.undo.pop().ok_or("nothing to undo")?;
        let restored_timer = step.stage_timer.is_some_and(|t| self.show.restore_stage_timer(t, now));
        let Some(layers) = step.layers else {
            return if restored_timer { Ok(Vec::new()) } else { Err("The Stage timer state has changed.".into()) };
        };
        let r = self.show.restore(&layers, now);
        let mut events = Vec::new();
        if r.slide {
            self.bump_position();
            events.push(Event::SlideChanged {
                presentation_id: self.show.presentation.id.clone(),
                index: self.show.index,
            });
        }
        if let Some(name) = r.look {
            events.push(Event::LookChanged { name });
        }
        events.extend(
            r.stage_layouts
                .into_iter()
                .map(|(screen_id, name)| Event::StageLayoutChanged { screen_id, name }),
        );
        if let Some(path) = r.background {
            events.push(Event::BackgroundChanged { path });
        }
        if let Some(text) = r.stage_message {
            events.push(Event::StageMessageChanged { text });
        }
        if let Some(path) = r.audio {
            events.push(Event::AudioChanged { path });
        }
        events.extend(
            r.props
                .into_iter()
                .map(|(name, on)| Event::PropChanged { name, on }),
        );
        events.extend(
            r.timers
                .into_iter()
                .map(|name| Event::TimerChanged { name }),
        );
        Ok(events)
    }

    fn apply_one(&mut self, command: Command, now: f64) -> Result<Vec<Event>, String> {
        if self.show.start_pending && matches!(command, Command::GoNumber(_) | Command::GoSection(_) | Command::Previous) {
            return Err(STALE_TARGET.into());
        }
        if matches!(&command, Command::Next | Command::Previous) && self.needs_deck_page() {
            return Err(STALE_TARGET.into());
        }
        let show = &mut self.show;
        match command {
            Command::AtRundown { expected, action } => {
                if expected.from_position.is_some_and(|pos| pos != self.position) {
                    return Err(STALE_TARGET.into());
                }
                // Standalone and legacy decks still have a booth position, but
                // no rundown revision. Never accept this shorter guard for a
                // real rundown, a different command or any additional fields.
                if expected.rundown_id.is_empty() && expected.from_position.is_some()
                    && matches!(*action, Command::DeckStep(_))
                    && self.playlist.as_deref().and_then(|id| self.docs.rundown(id)).is_none()
                    && expected == (api::pb::RundownTarget {
                        from_position: Some(self.position), ..Default::default()
                    })
                {
                    return self.apply(*action, now);
                }
                if self.playlist.as_ref() != Some(&expected.rundown_id)
                    || self.run != expected.run
                    || self.docs.rundown(&expected.rundown_id).is_none_or(|r|
                        r.doc.archived || r.revision != expected.revision)
                    || !expected.presentation_id.is_empty() && self.docs.presentation(&expected.presentation_id)
                        .is_none_or(|p| p.revision != expected.presentation_revision)
                {
                    return Err(STALE_TARGET.into());
                }
                let bookmark = if expected.temporary_reading {
                    let id = match action.as_ref() {
                        Command::GoItemId { id } | Command::GoSlideIn { item_id: id, .. } => id,
                        _ => return Err(STALE_TARGET.into()),
                    };
                    self.interrupt(id)
                } else { None };
                let events = self.apply(*action, now)?;
                if bookmark.is_some() { self.interrupted = bookmark; }
                Ok(events)
            }
            Command::DeckStep(step) => self.step_deck(step, now),
            Command::SegmentControl(command) => {
                use api::pb::segment_control::Action as Control;
                if matches!(command.action(), Control::ChangeEstimate | Control::SkipItems | Control::RestoreItems | Control::EndLive) {
                    return self.change_run(&command, now);
                }
                let s = show.segment.as_mut().ok_or("No segment is live.")?;
                let before = s.track_run;
                let was_music = s.music;
                if command.action() == api::pb::segment_control::Action::ApplyMedia {
                    if self.playlist.as_ref() != Some(&s.rundown) || self.item_id.as_ref() != Some(&s.item) {
                        return Err("The live card has changed.".into());
                    }
                    s.apply_saved_media(&command, &self.docs, now)?;
                } else {
                    s.control(&command, now)?;
                }
                if s.track_run != before && (was_music || s.music) {
                    show.audio = s.track_path().map(str::to_owned);
                    return Ok(vec![Event::AudioChanged { path: show.audio.clone() }]);
                }
                Ok(Vec::new())
            }
            Command::SetOutputVisible { screen_id, visible } => {
                if !show.set_output_visible(&screen_id, visible, now) {
                    return Err(format!("no output {screen_id}"));
                }
                Ok(Vec::new())
            }
            Command::Standby(on) => {
                show.set_standby(on, now);
                Ok(Vec::new())
            }
            Command::ShowBackground => {
                show.show_background();
                Ok(Vec::new())
            }
            Command::GoSlide {
                presentation_id,
                index,
                item,
            } => {
                if item == self.item && presentation_id == self.show.presentation.id && !self.deck_copy_id.is_empty() {
                    return self.go_live_page(index, now);
                }
                if (item.is_none() || item == self.item) && presentation_id == self.show.presentation.id && self.show.saved_pages.is_some() {
                    return self.go_live_page(index, now);
                }
                // Replaying the on-air media cue uses its latched clip, even if the
                // operator has since trimmed or replaced the file in Edit.
                let p = if self.show.presentation.id == presentation_id
                    && self.show.current().is_some_and(|s| s.playback.is_some())
                {
                    (self.show.presentation.clone(), self.show.revision)
                } else {
                    self.presentation(&presentation_id)?
                };
                // Use the order confirmed by the show. A saved song order follows
                // the current lyric, while a deck keeps its original page range.
                let same = presentation_id == self.show.presentation.id;
                // A deleted card leaves its index behind for Next. A newly
                // selected rundown can also have a cursor at the same index.
                // Neither makes this the card that actually went on air.
                let current = same && item.is_some() && item == self.item && self.live_card().is_some();
                let (arrangement, group_order, range, background, preset, display) = match item {
                    Some(_) if current => (self.show.arrangement().map(str::to_owned), self.show.group_order().to_vec(), self.show.slide_range().cloned(), None, None, None),
                    Some(i) => match self.items()?.get(i).map(|x| &x.kind) {
                        Some(PlaylistItem::Presentation {
                            presentation_id: Some(id),
                            arrangement,
                            group_order,
                            slide_range,
                            background_path,
                            display_preset_id,
                            display_override,
                            ..
                        }) if *id == presentation_id => (arrangement.clone(), group_order.clone(), slide_range.clone(), background_path.clone(), display_preset_id.clone(), display_override.clone()),
                        _ => return Err(format!("playlist item {i} is not {}", p.0.name)),
                    },
                    // the same presentation keeps the order it plays in
                    None if same => {
                        (self.show.arrangement().map(str::to_owned), self.show.group_order().to_vec(), self.show.slide_range().cloned(), None, None, None)
                    }
                    None => (None, Vec::new(), None, None, None, None),
                };
                let new_item = item.filter(|_| !current);
                let p = if same && range.as_ref() == self.show.slide_range() && range.as_ref().is_some_and(|r| !r.verses.is_empty()) {
                    (self.show.presentation.clone(), self.show.revision)
                } else {
                    (engine::bible::paginate(p.0, range.as_ref())?, p.1)
                };
                let mut events = self.go(p, (arrangement, group_order, range), index, now, |cue| {
                    if new_item.is_some() { cue.show.release_picks(); }
                    if new_item.is_some() || !same {
                        cue.show.set_item_preset(preset, display.as_deref());
                    } else {
                        cue.refresh_live_card(now);
                    }
                })?;
                if new_item.is_some() || !same {
                    self.show.set_item_background(background);
                }
                if let Some(i) = new_item {
                    self.item = Some(i);
                    events.push(Event::PlaylistItemChanged { index: i });
                    let id = self.items()?.swap_remove(i).id;
                    self.mark_live(id, &mut events, now);
                } else if item.is_none() && !same && self.show.segment.is_some() {
                    self.mark_live(String::new(), &mut events, now);
                }
                if !same || new_item.is_some() || self.deck.is_none() && Self::speaker_deck(&self.show.presentation) {
                    self.enter_deck(item.is_some());
                    if item.is_some() && self.deck.is_some() && !self.same_deck_card() {
                        self.deck = None;
                    }
                }
                Ok(events)
            }
            Command::GoSlideIn {
                presentation_id,
                index,
                item_id,
            } => {
                let item = self.item_index(&item_id)?;
                self.apply_one(
                    Command::GoSlide {
                        presentation_id,
                        index,
                        item: Some(item),
                    },
                    now,
                )
            }
            Command::GoItemId { id } => {
                let index = self.item_index(&id)?;
                self.go_item(index, false, now)
            }
            Command::StartOver => {
                let selected = self.playlist.as_ref().ok_or("no rundown selected")?;
                if let Some(live) = self.show.segment.as_mut().filter(|s| s.rundown == *selected) {
                    live.run_ended = true;
                }
                self.interrupted = None;
                self.show.saved_pages = None;
                self.deck = None;
                self.deck_copy_id.clear();
                self.item = None;
                self.item_id = None;
                self.done.clear();
                self.skipped.clear();
                self.show.start_pending = true;
                // Only the explicit Stage timer undo can cross into the next service.
                self.undo.clear();
                self.show.reset_stage_timers();
                self.run += 1;
                let mut events = vec![Event::StartedOver { run: self.run }];
                for t in &self.lib.timers {
                    self.show.timer(&t.name, TimerOp::Reset, now);
                    events.push(Event::TimerChanged {
                        name: t.name.clone(),
                    });
                }
                if self.show.stage_message.take().is_some() {
                    events.push(Event::StageMessageChanged { text: None });
                }
                Ok(events)
            }
            Command::SetDisplayPreset { name } => {
                let mut events = self.apply_one(Command::SetLook { name: name.clone() }, now)?;
                if self.show.find_stage_layout(&name).is_some() {
                    for s in self.lib.screens.iter().filter(|s| s.stage) {
                        self.show.pick_stage_layout(&s.id, &name);
                        events.push(Event::StageLayoutChanged {
                            screen_id: s.id.clone(),
                            name: name.clone(),
                        });
                    }
                }
                Ok(events)
            }
            Command::AutoDisplayPreset => {
                let mut events = self.apply_one(Command::AutoLook, now)?;
                let lib = self.lib.clone();
                for s in lib.screens.iter().filter(|s| s.stage) {
                    events.extend(self.apply_one(
                        Command::AutoStageLayout {
                            screen_id: s.id.clone(),
                        },
                        now,
                    )?);
                }
                Ok(events)
            }
            Command::Next | Command::Advance if show.start_pending => self.step_item(1, false, now),
            Command::Next if show.covered() => {
                show.set_standby(false, now);
                Ok(Vec::new())
            }
            Command::Next | Command::Advance => {
                let next = if let Some(saved) = &show.saved_pages {
                    if show.cleared { Some(saved.slide) } else { saved.next }
                } else if show.cleared {
                    Some(show.index)
                } else {
                    show.enabled_from(show.index as isize + 1, 1)
                };
                match next {
                    Some(index) => self.go_live_page(index, now),
                    None if self.interrupted.is_some() => self.resume_reading(now),
                    // A loop is for the timer. Space goes on, and goes round when nothing follows.
                    None => self.step_item(1, false, now).or_else(|end| match self.repeat_target() {
                        Some(id) => self.apply_one(Command::GoItemId { id: id.to_owned() }, now),
                        None => Err(end),
                    }),
                }
            }
            Command::Previous => match self.previous_page() {
                Some(index) => self.go_live_page(index, now),
                None if self.interrupted.is_some() => self.resume_reading(now),
                None => self.step_item(-1, true, now),
            },
            Command::SelectPlaylist { id } => {
                let rundown = self.docs.rundown(&id);
                if rundown.is_none() && find_playlist(self.docs.playlists(), &id).is_none() {
                    return Err(format!("no rundown {id}"));
                }
                // A second operator may select the same service before this frame's
                // progress reaches the library. Keep the live cursor and remote visit.
                if self.playlist.as_ref() == Some(&id) {
                    return Ok(vec![if rundown.is_some() {
                        Event::RundownSelected { id }
                    } else {
                        Event::PlaylistSelected { id }
                    }]);
                }
                if let Some((outgoing, progress)) = self.progress() {
                    self.pending_progress.insert(outgoing, progress);
                }
                self.interrupted = None;
                self.show.saved_pages = None;
                self.deck = None;
                self.deck_copy_id.clear();
                self.playlist = Some(id.clone());
                self.item = None;
                // Browsing another rundown after End Live must not make the retired slide playable again.
                let ended = self.show.start_pending && self.show.segment.is_none() && self.show.cleared;
                if let Some(r) = rundown {
                    // where the rundown was left (a restart mid-service goes on from there)
                    let p = self.pending_progress.remove(&id).unwrap_or_else(|| r.doc.progress.clone());
                    self.item_id = p.item;
                    self.resume = p.resume;
                    self.done = p.done;
                    self.skipped = p.skipped;
                    self.run = p.run.max(1);
                    self.show.start_pending = ended || self.run > 1 && self.item_id.is_none() && self.done.is_empty();
                    self.rundown_edited();
                    return Ok(vec![Event::RundownSelected { id }]);
                }
                self.item_id = None;
                self.show.start_pending = ended;
                self.skipped.clear();
                Ok(vec![Event::PlaylistSelected { id }])
            }
            Command::GoItem { index } => self.go_item(index, false, now),
            Command::GoSection(section) => match self.show.section(&section) {
                Some(index) => self.go_live_page(index, now),
                None => Err(format!("The card on air has no section {section}.")),
            },
            Command::GoNumber(number) => match number.checked_sub(1) {
                Some(index) if self.show.on_air().is_some() || self.show.len() > 0 => self.go_live_page(index, now),
                _ => Err(format!("The card on air has no slide {number}.")),
            },
            Command::NextItem => self.step_item(1, false, now),
            Command::PreviousItem => self.step_item(-1, false, now),
            Command::Clear(layer) => {
                show.clear(layer, now);
                if matches!(layer, Layer::Slide | Layer::All) { self.bump_position(); }
                // Undo and a manual replay can reveal this exact page again.
                if matches!(layer, Layer::Slide | Layer::All) && let Some(deck) = &self.deck {
                    self.enter_deck(deck.in_item);
                }
                Ok(vec![Event::Cleared(layer)])
            }
            Command::Undo => unreachable!("handled in apply"),
            Command::PlayAudio { playlist_id, index } => {
                let list = find_playlist(&self.lib.audio_playlists, &playlist_id)
                    .ok_or_else(|| format!("no audio playlist {playlist_id}"))?;
                let Some(PlaylistItem::Media { path, .. }) = list.items.get(index) else {
                    return Err(format!("{} has no track {index}", list.name));
                };
                if let Some(s) = &mut show.segment { s.music = false; }
                show.audio = Some(path.clone());
                Ok(vec![Event::AudioChanged {
                    path: Some(path.clone()),
                }])
            }
            Command::SetLook { name } => {
                if !show.pick_look(&name) {
                    return Err(format!("no look {name}"));
                }
                Ok(vec![Event::LookChanged { name }])
            }
            Command::AutoLook => {
                show.auto_again(None);
                Ok(show
                    .look_name()
                    .map(|name| Event::LookChanged { name })
                    .into_iter()
                    .collect())
            }
            Command::AutoStageLayout { screen_id } => {
                if !self
                    .lib
                    .screens
                    .iter()
                    .any(|s| s.stage && s.id == screen_id)
                {
                    return Err(format!("no stage screen {screen_id}"));
                }
                show.auto_again(Some(&screen_id));
                Ok(show
                    .stage_layouts()
                    .get(&screen_id)
                    .map(|name| Event::StageLayoutChanged {
                        screen_id: screen_id.clone(),
                        name: name.clone(),
                    })
                    .into_iter()
                    .collect())
            }
            Command::SetStageLayout { screen_id, name } => {
                if show.find_stage_layout(&name).is_none() {
                    return Err(format!("no stage layout {name}"));
                }
                if !self
                    .lib
                    .screens
                    .iter()
                    .any(|s| s.stage && s.id == screen_id)
                {
                    return Err(format!("no stage screen {screen_id}"));
                }
                show.pick_stage_layout(&screen_id, &name);
                Ok(vec![Event::StageLayoutChanged { screen_id, name }])
            }
            Command::Timer { name, op } => {
                if !self.lib.timers.iter().any(|t| t.name == name) {
                    return Err(format!("no timer {name}"));
                }
                if let TimerOp::Set(seconds) = op && !seconds.is_finite() {
                    return Err("Enter a finite number of seconds.".into());
                }
                show.timer(&name, op, now);
                Ok(vec![Event::TimerChanged { name }])
            }
            Command::StageMessage { text } => {
                show.stage_message = text.clone();
                Ok(vec![Event::StageMessageChanged { text }])
            }
            Command::StageTimer { op, run_id } => show.control_stage_timer(op, run_id, now).map(|()| Vec::new()),
            Command::Graphic(graphic) => {
                show.take_graphic(graphic, now)?;
                Ok(Vec::new())
            }
            Command::HideGraphic(graphic) => {
                show.hide_graphic(&graphic, now)?;
                Ok(Vec::new())
            }
            Command::Prop { name, on } => {
                if !self.lib.props.iter().any(|p| p.name == name) {
                    return Err(format!("no prop {name}"));
                }
                show.prop(&name, on);
                Ok(vec![Event::PropChanged { name, on }])
            }
        }
    }

    /// When the slide on air goes on by itself (ProPresenter's cue completion), in clock seconds:
    /// when its video that plays once ends (INFINITY until known), else its time after it went live.
    pub fn advance_at(&self) -> Option<f64> {
        if self.show.segment.as_ref().is_some_and(|s| s.paused()) { return None; }
        self.deadline()
    }

    fn last_slide(&self) -> bool {
        if let Some(saved) = &self.show.saved_pages { return saved.next.is_none(); }
        self.show.enabled_from(self.show.index as isize + 1, 1).is_none()
    }

    fn deadline(&self) -> Option<f64> {
        if self.show.start_pending { return None; }
        let slide = self.show.on_air()?;
        if self.advanced == Some(self.show.live_since()) { return None; }
        if let Some(s) = &self.show.segment {
            if self.playlist.as_ref() != Some(&s.rundown) || self.item_id.as_ref() != Some(&s.item) {
                return None;
            }
            if s.timing.is_some() {
                return s.deadline(self.show.live_since().max(self.picture_since?), self.video_end, self.last_slide());
            }
        }
        if slide.playback.is_some_and(|p| p.on_end == MediaEnd::Next) {
            // A missing or unreadable file must never trigger the next cue.
            return self.video_end;
        }
        let c = slide.completion?;
        if c.target == CompletionTarget::Next && self.deck_boundary() && self.last_slide() { return None; }
        Some(self.video_end.unwrap_or(self.show.live_since() + c.seconds))
    }

    /// The frame loop's cue tick, once per frame before rendering: a slide whose completion is due
    /// goes on (the next slide, or the first for a loop). `video_end` is Cache::video_end for the
    /// slide on air. A manual step, a clear or an undo moves the clock it counts from.
    pub fn tick(&mut self, now: f64, video_end: Option<f64>) -> Vec<Event> {
        self.tick_ready(now, video_end, true)
    }

    pub fn tick_ready(&mut self, now: f64, video_end: Option<f64>, image_ready: bool) -> Vec<Event> {
        self.video_end = video_end;
        if !image_ready {
            self.picture_since = None;
            return Vec::new();
        }
        if self.picture_since.is_none() {
            // A pause while an image is decoding cannot extend its visible time.
            if let Some(s) = &mut self.show.segment { s.reset_slide(now); }
            self.picture_since = Some(now);
        }
        let since = self.show.live_since();
        // not in the frame the slide went live: its video is asked for while that frame renders
        if self.advanced == Some(since)
            || now <= since
            || self.advance_at().is_none_or(|at| now < at)
        {
            return Vec::new();
        }
        self.advanced = Some(since);
        self.video_end = None;
        if self.needs_deck_page() { return Vec::new(); }
        if let Some(s) = &self.show.segment && s.timing.is_some() && self.last_slide() {
            let command = if s.repeats_card() {
                Command::GoItemId { id: s.item.clone() }
            } else if let Some(id) = s.next.clone() && self.in_live_segment(&id) {
                Command::GoItemId { id }
            } else {
                return Vec::new();
            };
            return self.apply(command, now).unwrap_or_default();
        }
        let first = !self.show.segment.as_ref().is_some_and(|s| s.timing.is_some()) && self
            .show
            .current()
            .and_then(|s| s.completion)
            .is_some_and(|c| c.target == CompletionTarget::First);
        let command = match self.show.enabled_from(0, 1).filter(|_| first) {
            Some(index) => Command::GoSlide {
                presentation_id: if self.deck_copy_id.is_empty() { self.show.presentation.id.clone() } else { self.deck_copy_id.clone() },
                index,
                item: if self.deck_copy_id.is_empty() { None } else { self.item },
            },
            // past the last slide: the next playlist item, as the Next key (none left: it stays)
            None => Command::Advance,
        };
        self.apply(command, now).unwrap_or_default()
    }

    /// A look renamed in the library (its slides were renamed with it).
    pub fn rename_look(&mut self, from: &str, to: &str) {
        self.show.rename_look(from, to);
    }

    /// A stage layout renamed in the library (its slides were renamed with it).
    pub fn rename_stage_layout(&mut self, from: &str, to: &str) {
        self.show.rename_stage_layout(from, to);
        for layers in self.undo.iter_mut().filter_map(|step| step.layers.as_mut()) {
            layers.rename_stage_layout(from, to);
        }
    }

    /// What Undo would put back now (the emergency checks read it; nothing changes).
    pub fn undo_top(&self) -> Option<&crate::show::Layers> {
        self.undo.last().and_then(|step| step.layers.as_ref())
    }

    /// A look edited in Screens (layers per screen, text backdrop, entrance, background): on air at
    /// once. False when the library has no look with its id.
    pub fn edit_look(&mut self, look: Look) -> bool {
        self.show.edit_look(look)
    }

    /// A stage layout edited in Screens appears on the stage screens at once.
    pub fn edit_stage_layout(&mut self, layout: engine::model::StageLayout) -> bool {
        self.show.edit_stage_layout(layout)
    }

    pub fn telemetry(&self, now: f64) -> Telemetry {
        let show = &self.show;
        let mut stage_layouts: Vec<(String, String, bool, bool)> = show
            .stage_layouts()
            .iter()
            .map(|(k, v)| {
                (
                    k.clone(),
                    v.clone(),
                    show.stage_auto(k),
                    show.stage_picked(k),
                )
            })
            .collect();
        stage_layouts.sort();
        // Linked Stage fields show the full duration even before the first Start. Keep idle
        // readings out of the live timer list, whose last entry controls the built-in layout.
        let mut timers = show.timers(now);
        for timer in &self.lib.timers {
            if let Some(left) = timer.countdown_seconds
                && !timers.iter().any(|(name, ..)| name == &timer.name)
            {
                timers.push((timer.name.clone(), left, false));
            }
        }
        let progress = self.progress();
        Telemetry {
            presentation_id: show.presentation.id.clone(),
            slide: show.on_air().map(|_| show.index),
            cue_preview: self.preview.clone(),
            deck_navigation: self.deck_navigation(),
            deck_boundary: self.deck_boundary(),
            deck_copy_id: self.deck_copy_id.clone(),
            stage_after_clear: show.stage_after_clear(),
            slides: show.len(),
            transition_progress: show.transition_progress(now),
            look: show.look_name(),
            look_auto: show.look_auto,
            look_picked: show.look_picked(),
            kind: show.kind,
            timers,
            stage_timer: show.stage_timer(now),
            stage_message: show.stage_message.clone(),
            props: show.props_on_air(),
            graphic: show.graphic(now).cloned(),
            background: show.background_on_air().map(str::to_owned),
            stage_layouts,
            arrangement: show.arrangement().map(str::to_owned),
            group_order: show.group_order().to_vec(),
            slide_range: show.slide_range().cloned(),
            revised_slide: show.saved_pages.as_ref().map(|s| s.slide)
                .or_else(|| show.pending_card_design().then_some(show.index)),
            on_air_revision: (!show.cleared && show.revision != 0).then_some(show.revision),
            playlist: self.playlist.clone(),
            playlist_item: self.items().ok().and_then(|items| self.live_index(&items)),
            rundown: progress.as_ref().map(|p| p.0.clone()),
            progress: progress.map(|p| p.1),
            audio: show.audio.clone(),
            segment: show.segment.as_ref().and_then(|s| s.telemetry(now, self.deadline(), self.last_slide())),
            advance_at: self.advance_at().filter(|t| t.is_finite()),
            advance_after_video: self.advance_at().is_some() && self.video_end.is_some(),
            video: self.video_end.filter(|e| e.is_finite()).map(|e| (self.show.live_since(), e)),
        }
    }
}

#[cfg(test)]
mod deck_tests;

#[cfg(test)]
mod tests {
    use super::*;
    use engine::model::{Group, Slide};

    #[test]
    fn stage_budgets_follow_live_segments_not_selection_cards_or_slides() {
        use engine::model::{Rundown, RundownSegment, Screen, SegmentMedia};
        let segment = |id: &str, seconds: Option<u32>, cards: &[&str]| RundownSegment {
            id: id.into(),
            media: seconds.map(|s| SegmentMedia { stage_timer_seconds: Some(s), ..Default::default() }),
            after: cards.iter().map(|name| Item {
                id: name.to_string(), operator_note: String::new(), plan: Default::default(),
                kind: PlaylistItem::Presentation {
                    name: name.to_string(), presentation_id: Some(name.to_string()), path: String::new(),
                    arrangement: None, group_order: vec![], background_path: None, display_preset_id: None,
                    display_override: None, slide_range: None, timing: None,
                },
            }).collect(), ..Default::default()
        };
        let mut lib = Library {
            screens: vec![Screen { id: "stage".into(), stage: true, output: "display:stage".into(),
                width: 1920, height: 1080, ..Default::default() }],
            presentations: ["a", "b", "deck", "end"].iter().map(|p| presentation(p, 2)).collect(),
            rundowns: vec![Rundown { id: "service".into(), segments: vec![
                segment("pw", Some(1800), &["a", "b"]), segment("sermon", Some(2400), &["deck"]),
                segment("closing", None, &["end"]),
            ], ..Default::default() }],
            ..Default::default()
        };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        let take = |id: &str| Command::GoItemId { id: id.into() };
        let select = Command::SelectPlaylist { id: "service".into() };
        cue.apply(select.clone(), 0.).unwrap();
        assert!(cue.apply(take("missing"), 2.).is_err());
        assert!(cue.telemetry(9.).stage_timer.is_none());
        cue.apply(take("a"), 10.).unwrap();
        let pw = cue.telemetry(10.).stage_timer.unwrap().2;
        cue.apply(Command::Next, 11.).unwrap();
        cue.apply(Command::Next, 12.).unwrap();
        cue.apply(take("a"), 13.).unwrap();
        assert_eq!(cue.telemetry(14.).stage_timer, Some((1796., true, pw)));
        let manual = |op, run_id| Command::StageTimer { op, run_id };
        cue.apply(manual(StageTimerOp::Pause, pw), 15.).unwrap();
        cue.apply(take("deck"), 20.).unwrap();
        let sermon = cue.telemetry(20.).stage_timer.unwrap().2;
        assert_ne!(pw, sermon);
        assert!(cue.apply(manual(StageTimerOp::End, pw), 21.).is_err());
        cue.apply(Command::Next, 22.).unwrap();
        assert_eq!(cue.telemetry(23.).stage_timer, Some((2397., true, sermon)));
        cue.apply(take("b"), 25.).unwrap();
        let paused = cue.telemetry(40.).stage_timer.unwrap();
        assert_eq!((paused.0, paused.1), (1795., false));
        cue.apply(take("end"), 41.).unwrap();
        assert!(cue.telemetry(42.).stage_timer.is_none());
        cue.apply(take("deck"), 50.).unwrap();
        let resumed = cue.telemetry(51.).stage_timer.unwrap();
        assert_eq!((resumed.0, resumed.1), (2394., true));
        cue.apply(manual(StageTimerOp::End, resumed.2), 52.).unwrap();
        cue.apply(take("deck"), 53.).unwrap();
        assert!(cue.telemetry(54.).stage_timer.is_none());
        cue.apply(take("end"), 55.).unwrap();
        assert!(cue.apply(Command::Undo, 56.).is_err());
        cue.apply(manual(StageTimerOp::Start(60), 0), 57.).unwrap();
        cue.apply(take("a"), 58.).unwrap();
        assert_eq!(cue.telemetry(59.).stage_timer.unwrap().0, 58.);
        cue.apply(Command::StartOver, 60.).unwrap();
        cue.apply(take("a"), 61.).unwrap();
        assert_eq!(cue.telemetry(61.).stage_timer.unwrap().0, 1800.);
        lib.rundowns[0].segments[0].media.as_mut().unwrap().stage_timer_seconds = Some(600);
        cue.rebase(Arc::new(lib.clone()), api::Library::from_model(&lib));
        cue.apply(take("b"), 62.).unwrap();
        assert_eq!(cue.telemetry(63.).stage_timer.unwrap().0, 1798.);
        cue.apply(take("end"), 64.).unwrap();
        cue.apply(take("a"), 65.).unwrap();
        assert_eq!(cue.telemetry(65.).stage_timer.unwrap().0, 600.);
        lib.screens.clear();
        let mut no_stage = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        no_stage.apply(select, 0.).unwrap();
        no_stage.apply(take("deck"), 1.).unwrap();
        assert!(no_stage.telemetry(2.).stage_timer.is_none());
    }

    #[test]
    fn stage_timer_rejects_conflicts_and_honors_clear_start_over_and_undo() {
        let stage = engine::model::Screen {
            id: "stage".into(), stage: true, output: "display:stage".into(), width: 1920, height: 1080,
            ..Default::default()
        };
        let lib = Library {
            screens: vec![stage],
            playlists: vec![PlaylistNode { id: "service".into(), ..Default::default() }],
            ..Default::default()
        };
        let command = |op, run_id| Command::StageTimer { op, run_id };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        cue.apply(Command::SelectPlaylist { id: "service".into() }, 0.).unwrap();
        assert!(cue.apply(command(StageTimerOp::Start(0), 0), 0.).is_err());
        assert!(cue.apply(command(StageTimerOp::Start(86_401), 0), 0.).is_err());
        assert!(cue.apply(command(StageTimerOp::Start(30), 7), 0.).is_err());
        cue.apply(command(StageTimerOp::Start(30), 0), 0.).unwrap();
        let (left, running, first) = cue.telemetry(0.).stage_timer.unwrap();
        assert_eq!(left, 30.);
        assert!(running && first != 0);
        assert!(cue.show.anything_on_air(0.));
        assert!(cue.apply(command(StageTimerOp::Start(1), 0), 1.).is_err());
        assert!(cue.apply(command(StageTimerOp::End, 0), 1.).is_err());
        cue.apply(Command::Clear(Layer::Slide), 1.).unwrap();
        assert_eq!(cue.telemetry(2.).stage_timer, Some((28., true, first)));
        cue.apply(command(StageTimerOp::Pause, first), 3.25).unwrap();
        assert!(cue.apply(command(StageTimerOp::Pause, first), 4.).is_err());
        assert!(cue.apply(command(StageTimerOp::Start(1), 0), 4.).is_err());
        assert_eq!(cue.telemetry(5.).stage_timer, Some((26.75, false, first)));
        cue.apply(command(StageTimerOp::Resume, first), 5.).unwrap();
        assert!(cue.apply(command(StageTimerOp::Resume, first), 6.).is_err());
        assert_eq!(cue.telemetry(33.).stage_timer, Some((-1.25, true, first)));
        cue.apply(Command::Clear(Layer::All), 33.).unwrap();
        assert!(cue.telemetry(33.).stage_timer.is_none());
        cue.apply(Command::Undo, 40.).unwrap();
        let (left, running, restored) = cue.telemetry(40.).stage_timer.unwrap();
        assert_eq!(left, -1.25);
        assert!(running && restored != first);
        assert!(cue.apply(command(StageTimerOp::End, first), 40.).is_err());
        cue.apply(Command::StartOver, 41.).unwrap();
        assert!(cue.telemetry(41.).stage_timer.is_none());
        cue.apply(Command::Undo, 42.).unwrap();
        assert_eq!(cue.run, 2, "Undo restores only the timer after Start Over");
        let (left, _, restored) = cue.telemetry(42.).stage_timer.unwrap();
        assert_eq!(left, -2.25);
        cue.apply(command(StageTimerOp::End, restored), 43.).unwrap();
        assert!(cue.apply(command(StageTimerOp::End, restored), 43.).is_err());
        cue.apply(command(StageTimerOp::Start(4), 0), 43.).unwrap();
        let new = cue.telemetry(43.).stage_timer;
        assert!(cue.apply(Command::Undo, 43.).is_err(), "an old undo must not overwrite a new timer");
        assert_eq!(cue.telemetry(43.).stage_timer, new);
        assert!(cue.telemetry(43.).timers.is_empty());
    }

    #[test]
    fn a_slide_taken_live_ends_standby_and_a_clear_does_not() {
        let lib = Library { presentations: vec![presentation("song", 3)], ..Default::default() };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), Some("song")).unwrap();
        cue.apply(Command::GoSlide { presentation_id: "song".into(), index: 0, item: None }, 0.).unwrap();
        cue.apply(Command::Standby(true), 1.).unwrap();
        assert!(cue.show.standby_on());
        cue.apply(Command::Clear(Layer::Slide), 2.).unwrap();
        assert!(cue.show.standby_on());
        cue.apply(Command::Next, 3.).unwrap();
        assert!(!cue.show.standby_on());
    }

    #[test]
    fn a_controller_goes_to_a_section_or_a_slide_number_of_the_card_on_air() {
        let mut song = presentation("song", 0);
        let slide = |id: &str| presentation(id, 1).groups[0].slides[0].clone();
        song.groups = [("Verse 1", 2), ("Chorus", 2), ("Verse 2", 1), ("Reff", 1), ("Bridge", 1)].iter().enumerate()
            .map(|(g, &(name, count))| engine::model::Group {
                id: format!("g{g}"), name: name.into(),
                slides: (0..count).map(|s| engine::model::Slide { id: format!("{g}-{s}"), ..slide("one") }).collect(),
                ..presentation("one", 1).groups[0].clone()
            }).collect();
        song.groups[4].slides[0].enabled = false;
        let lib = Library { presentations: vec![song], ..Default::default() };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), Some("song")).unwrap();
        let mut go = |command: Command, at: f64| cue.apply(command, at).map(|_| cue.show.index);
        let section = |name: &str| Command::GoSection(name.into());
        go(Command::GoSlide { presentation_id: "song".into(), index: 0, item: None }, 0.).unwrap();
        assert_eq!(go(section("c"), 1.), Ok(2));
        assert_eq!(go(section("C"), 2.), Ok(5), "the next chorus");
        assert_eq!(go(section("C"), 3.), Ok(2), "after the last one, the first again");
        assert_eq!(go(section("Verse 2"), 4.), Ok(4));
        assert_eq!(go(section("verse 1"), 5.), Ok(0));
        assert_eq!(go(section("chorus 3"), 6.), Ok(2), "no section has this name, so its letter counts");
        assert!(go(section("B"), 7.).is_err(), "every slide of it is off");
        assert!(go(section(""), 7.).is_err());
        assert_eq!(go(Command::GoNumber(4), 8.), Ok(3));
        assert!(go(Command::GoNumber(0), 9.).is_err());
        assert!(go(Command::GoNumber(8), 9.).is_err());
        assert_eq!(cue.show.index, 3, "a wrong key changes nothing on air");
    }

    #[test]
    fn next_under_standby_shows_the_covered_slide_and_a_slide_timer_goes_on() {
        let lib = Library { presentations: vec![presentation("song", 3)], ..Default::default() };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), Some("song")).unwrap();
        cue.apply(Command::GoSlide { presentation_id: "song".into(), index: 0, item: None }, 0.).unwrap();
        cue.apply(Command::Standby(true), 1.).unwrap();
        assert!(cue.apply(Command::Next, 2.).unwrap().is_empty());
        assert!(!cue.show.standby_on());
        assert_eq!(cue.show.index, 0);
        cue.apply(Command::Next, 3.).unwrap();
        assert_eq!(cue.show.index, 1);
        cue.apply(Command::Standby(true), 4.).unwrap();
        cue.apply(Command::Advance, 5.).unwrap();
        assert_eq!(cue.show.index, 2);
    }

    #[test]
    fn stage_timer_needs_a_routed_stage_even_without_a_slide() {
        let lib = Library {
            screens: vec![engine::model::Screen {
                id: "disabled stage".into(), stage: true, output: "none".into(), width: 1920, height: 1080,
                ..Default::default()
            }], ..Default::default()
        };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        assert!(cue.apply(Command::StageTimer { op: StageTimerOp::Start(30), run_id: 0 }, 0.).is_err());
        assert!(cue.telemetry(0.).stage_timer.is_none());
    }

    #[test]
    fn a_take_during_a_write_keeps_the_lyric_until_repeat_next_or_previous() {
        let song = presentation("song", 3);
        let lib = Library { presentations: vec![song.clone()], ..Default::default() };
        let mut stored = api::Library::from_model(&lib);
        let mut cue = Cue::new(&lib, stored.clone(), Some("song")).unwrap();
        let take = |index| Command::GoSlide { presentation_id: "song".into(), index, item: None };
        cue.apply(take(0), 0.).unwrap();
        let mut corrected = song;
        corrected.groups[0].slides[1].label = "saved".into();
        let edit = api::Prepared {
            id: "song".into(), base_revision: 1, doc: Arc::new(corrected), corrections: vec![],
        };
        stored.apply_prepared(&edit).unwrap();
        cue.apply(Command::Next, 1.).unwrap();
        cue.commit_docs(stored.clone(), &api::Command::Prepared(edit));
        cue.set_docs(stored); // Live progress or a second, independent save
        assert_eq!(cue.show.index, 1);
        assert_eq!(cue.show.revision, 1);
        assert_eq!(cue.show.on_air().unwrap().label, "");
        for (command, index) in [(take(1), 1), (Command::Next, 2), (Command::Previous, 0)] {
            let mut run = cue.clone();
            run.apply(command, 2.).unwrap();
            assert_eq!(run.show.index, index);
            assert_eq!(run.show.revision, 2);
            assert_eq!(run.show.presentation.groups[0].slides[1].label, "saved");
        }
    }

    #[test]
    fn deferred_lyric_correction_preserves_the_frame_and_guards_follow_up_edits() {
        use api::pb::{EditPresentation, PresentationOp, presentation_op::Op, ErrorCode};
        let mut song = presentation("song", 3);
        song.library = "Song".into();
        let lib = Library { presentations: vec![song.clone()], ..Default::default() };
        let mut docs = api::Library::from_model(&lib);
        let mut cue = Cue::new(&lib, docs.clone(), Some("song")).unwrap();
        let take = Command::GoSlide { presentation_id: "song".into(), index: 1, item: None };
        cue.apply(take.clone(), 0.).unwrap();
        let edit = |p: &Presentation, base_revision, defer| EditPresentation {
            id: p.id.clone(), base_revision, protect_live_lyrics: true, save_lyrics_for_next_take: defer,
            ops: vec![PresentationOp { op: Some(Op::Replace(api::convert::presentation(p))) }], ..Default::default()
        };
        song.groups[0].slides[1].label = "Approved".into();
        let approved = edit(&song, 1, true);
        let mut unsafe_request = approved.clone();
        unsafe_request.protect_live_lyrics = false;
        assert_eq!(docs.apply_presentation(&unsafe_request).unwrap_err().code, ErrorCode::BadRequest as i32);
        assert!(!cue.show.accepts_lyric_save(&song, false));
        docs.apply_presentation_if(&approved, None, |p| cue.show.accepts_lyric_save(p, true)).unwrap();
        cue.commit_docs(docs.clone(), &api::Command::EditPresentation(approved));
        cue.update_display(cue.lib.clone(), docs.clone());
        // A later unrelated edit must not put the saved text on air either.
        cue.set_docs(docs.clone());
        assert_eq!(cue.telemetry(1.).revised_slide, Some(1));
        assert_eq!(cue.telemetry(1.).on_air_revision, Some(1));
        assert_eq!(cue.show.on_air().unwrap().label, "");
        // Editing a different slide is still safe. A second correction
        // to the pending one requires fresh approval.
        song.groups[0].slides[2].label = "Later".into();
        let other = edit(&song, 2, false);
        docs.apply_presentation_if(&other, None, |p| cue.show.accepts_lyric_save(p, false)).unwrap();
        cue.commit_docs(docs.clone(), &api::Command::EditPresentation(other));
        song.groups[0].slides[1].label = "Draft".into();
        assert!(!cue.show.accepts_lyric_save(&song, false));
        song.groups[0].slides.remove(1);
        assert!(!cue.show.accepts_lyric_save(&song, true));
        assert_eq!(cue.show.on_air().unwrap().label, "");
        let mut advance = cue.clone();
        advance.apply(Command::Next, 2.).unwrap();
        assert_eq!(advance.show.on_air().unwrap().label, "Later");
        cue.apply(take, 2.).unwrap();
        assert_eq!(cue.show.on_air().unwrap().label, "Approved");
        assert_eq!(cue.telemetry(2.).revised_slide, None);
        assert_eq!(cue.telemetry(2.).on_air_revision, Some(3));
    }

    #[test]
    fn inserting_a_slide_keeps_the_second_chorus_and_rejects_a_late_autosave() {
        use api::pb::{EditPresentation, PresentationOp, presentation_op::Op, ErrorCode};
        let song = presentation("chorus", 1);
        let lib = Library { presentations: vec![song.clone()], ..Default::default() };
        let mut docs = api::Library::from_model(&lib);
        let mut show = Show::new(&lib, Arc::new(song.clone()), 1);
        show.follow_song_order(None, vec!["chorus-g".into(), "chorus-g".into()]);
        show.index = 1;
        let mut updated = song;
        updated.groups[0].slides.push(presentation("added", 1).groups.remove(0).slides.remove(0));
        let edit = |p: &Presentation, revision| EditPresentation {
            id: p.id.clone(), base_revision: revision, protect_live_lyrics: true,
            ops: vec![PresentationOp { op: Some(Op::Replace(api::convert::presentation(p))) }],
            ..Default::default()
        };
        docs.apply_presentation_if(&edit(&updated, 1), None, |p| show.preserves_live_lyrics(p)).unwrap();
        show.replace(docs.presentation("chorus").unwrap().doc.clone(), 2);
        assert_eq!((show.index, show.len()), (2, 4));
        assert_eq!(show.on_air().unwrap().id, "chorus-0");
        updated.groups[0].slides[1].enabled = false;
        let mut pending = edit(&updated, 2);
        assert!(show.preserves_live_lyrics(&updated));
        show.index = 3; // Next overtook the write on another client.
        let err = docs.apply_presentation_if(&pending, None, |p| show.preserves_live_lyrics(p)).unwrap_err();
        assert_eq!(err.code, ErrorCode::Rejected as i32);
        assert_eq!(err.message, "LIVE_LYRICS_CHANGED");
        assert_eq!(docs.presentation("chorus").unwrap().revision, 2);
        assert!(docs.presentation("chorus").unwrap().doc.groups[0].slides[1].enabled);
        pending.protect_live_lyrics = false;
        docs.apply_presentation_if(&pending, None, |p| show.preserves_live_lyrics(p)).unwrap();
        assert_eq!(docs.presentation("chorus").unwrap().revision, 3);
    }

    #[test]
    fn saved_song_order_follows_the_live_occurrence_without_taking_a_slide() {
        use api::pb::{self, edit_rundown::Change, item::Kind};
        use engine::model::{Rundown, RundownSegment};
        let mut song = presentation("verse", 4);
        song.library = "Song".into();
        song.groups.push(presentation("chorus", 1).groups.remove(0));
        song.groups.push(presentation("bridge", 1).groups.remove(0));
        let card = |id: &str| Item {
            id: id.into(), operator_note: String::new(), plan: Default::default(),
            kind: PlaylistItem::Presentation {
                name: "Song".into(), presentation_id: Some("verse".into()), path: String::new(),
                arrangement: None, group_order: vec!["chorus-g".into(), "chorus-g".into()],
                background_path: None, display_preset_id: None, display_override: None, slide_range: None, timing: None,
            },
        };
        let lib = Library {
            presentations: vec![song],
            rundowns: vec![Rundown {
                id: "service".into(),
                segments: vec![RundownSegment {
                    id: "medley".into(), after: vec![card("a"), card("b")], ..Default::default()
                }],
                ..Default::default()
            }],
            ..Default::default()
        };
        let mut docs = api::Library::from_model(&lib);
        let mut cue = Cue::new(&lib, docs.clone(), None).unwrap();
        cue.apply(Command::SelectPlaylist { id: "service".into() }, 0.).unwrap();
        cue.apply(Command::GoItem { index: 0 }, 1.).unwrap();
        cue.apply(Command::Next, 2.).unwrap();
        let saved = cue.show.segment.clone().unwrap();
        let mut save = |cue: &mut Cue, item: usize, order: &[&str]| {
            let mut r = docs.rundown_pb(docs.rundown("service").unwrap());
            let Some(Kind::Presentation(card)) = &mut r.segments[0].items[item].kind else { panic!() };
            card.group_order = order.iter().map(|s| s.to_string()).collect();
            docs.apply_rundown(&pb::EditRundown {
                id: r.id.clone(), base_revision: r.revision, change: Some(Change::Replace(r)), ..Default::default()
            }).unwrap();
            cue.set_docs(docs.clone());
            cue.rundown_edited();
        };
        save(&mut cue, 1, &["verse-g"]);
        assert_eq!((cue.show.index, cue.show.len()), (1, 2), "same song, other card");
        save(&mut cue, 0, &["chorus-g", "verse-g", "chorus-g", "bridge-g"]);
        let air = cue.telemetry(3.);
        assert_eq!((air.slide, air.slides), (Some(5), 7));
        assert_eq!(air.group_order, ["chorus-g", "verse-g", "chorus-g", "bridge-g"]);
        assert_eq!(cue.show.current().unwrap().id, "chorus-0");
        assert_eq!(cue.show.live_since(), 2.);
        assert_eq!(cue.show.segment.as_ref().unwrap().started, saved.started);
        assert_eq!(cue.ahead(&[Command::Next], 3.).unwrap().current().unwrap().id, "bridge-0");
        cue.apply(Command::Next, 4.).unwrap();
        assert_eq!(cue.show.current().unwrap().id, "bridge-0");
        cue.apply(Command::Previous, 5.).unwrap();
        assert_eq!(cue.show.index, 5);
        save(&mut cue, 0, &["verse-g", "bridge-g"]);
        assert_eq!(cue.show.current().unwrap().id, "chorus-0", "never replace the live lyric");
        save(&mut cue, 0, &[]);
        assert_eq!((cue.show.index, cue.show.len()), (4, 6), "back to the library order");
        assert!(cue.show.group_order().is_empty());
    }

    #[test]
    fn repeating_a_song_keeps_the_entrance_on_each_card() {
        let mut song = presentation("song", 2);
        song.library = "Song".into();
        for slide in &mut song.groups[0].slides {
            slide.elements.push(engine::model::Element::Text(engine::model::TextBox {
                text: slide.id.clone(), ..Default::default()
            }));
        }
        let card = PlaylistItem::Presentation {
            name: "Song".into(), presentation_id: Some(song.id.clone()), path: String::new(),
            arrangement: None, group_order: vec![], background_path: None, display_preset_id: None,
            display_override: None, timing: None, slide_range: None,
        };
        let lib = Library {
            presentations: vec![song],
            playlists: vec![PlaylistNode {
                id: "service".into(), items: vec![card.clone(), card], ..Default::default()
            }],
            ..Default::default()
        };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        cue.apply(Command::SelectPlaylist { id: "service".into() }, 0.0).unwrap();
        for (step, (command, progress)) in [
            (Command::GoItem { index: 0 }, 0.0),
            (Command::Next, 1.0),
            (Command::Next, 0.0),
            (Command::Previous, 0.0),
            (Command::GoSlide { presentation_id: "song".into(), item: Some(1), index: 0 }, 0.0),
            (Command::Next, 1.0),
        ].into_iter().enumerate() {
            let now = step as f64 + 1.0;
            cue.apply(command, now).unwrap();
            assert_eq!(cue.show.transition_progress(now), progress, "step {step}");
        }
    }

    #[test]
    fn only_consecutive_posters_use_the_incoming_display_preset_dissolve() {
        let media = |path: &str, preset: &str| PlaylistItem::Media {
            name: path.into(), path: path.into(), standalone: true, display_preset_id: Some(preset.into()),
            display_override: None, playback: None,
        };
        let lib = Library {
            presentations: vec![presentation("song", 1)],
            looks: vec![
                engine::model::Look { id: "fade".into(), name: "Pengumuman".into(), poster_dissolve: true, ..Default::default() },
                engine::model::Look { id: "cut".into(), name: "Full".into(), ..Default::default() },
            ],
            playlists: vec![PlaylistNode {
                id: "service".into(),
                items: vec![media("first.jpg", "fade"), media("next.png", "fade"), media("third.webp", "cut"),
                    media("clip.mp4", "fade"), media("last.jpg", "fade")],
                ..Default::default()
            }],
            ..Default::default()
        };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        cue.apply(Command::SelectPlaylist { id: "service".into() }, 0.0).unwrap();
        for index in 0..5 {
            cue.apply(Command::GoItem { index }, index as f64).unwrap();
            let progress = cue.show.transition_progress(index as f64 + 0.15);
            assert!((progress - if index == 1 { 0.5 } else { 1.0 }).abs() < 0.01, "{index}: {progress}");
        }
    }

    #[test]
    fn standalone_media_replaces_the_lyrics_and_next_leaves_the_video() {
        let song = |id: &str| PlaylistItem::Presentation {
            name: id.into(), presentation_id: Some(id.into()), path: String::new(),
            arrangement: None, group_order: vec![], background_path: None,
            display_preset_id: None,
            display_override: None,
            timing: None,
            slide_range: None,
        };
        let lib = Library {
            presentations: vec![presentation("song", 2), presentation("reading", 1)],
            playlists: vec![PlaylistNode {
                id: "service".into(),
                items: vec![song("song"), PlaylistItem::Media {
                    name: "Announcement".into(), path: "announcement.mp4".into(), standalone: true, display_preset_id: None, display_override: None, playback: None,
                }, song("reading")],
                ..Default::default()
            }],
            ..Default::default()
        };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        cue.apply(Command::SelectPlaylist { id: "service".into() }, 0.0).unwrap();
        cue.apply(Command::GoItem { index: 0 }, 0.0).unwrap();
        cue.apply(Command::Next, 1.0).unwrap();
        assert_eq!(cue.show.presentation.id, "song");
        assert_eq!(cue.show.index, 1);

        cue.apply(Command::Next, 2.0).unwrap();
        let slide = cue.show.current().unwrap();
        assert!(matches!(&slide.elements[..], [Element::Video { path, looping: false, .. }] if path == "announcement.mp4"));
        assert_eq!(cue.show.background(), None);
        assert_eq!(cue.telemetry(2.0).playlist_item, Some(1));

        cue.apply(Command::Next, 3.0).unwrap();
        assert_eq!(cue.show.presentation.id, "reading");
        assert_eq!(cue.telemetry(3.0).playlist_item, Some(2));
    }

    #[test]
    fn the_speakers_laptop_card_shows_the_live_picture_and_next_leaves_it() {
        let song = |id: &str| PlaylistItem::Presentation {
            name: id.into(), presentation_id: Some(id.into()), path: String::new(),
            arrangement: None, group_order: vec![], background_path: None,
            display_preset_id: None, display_override: None, timing: None, slide_range: None,
        };
        let lib = Library {
            presentations: vec![presentation("song", 1), presentation("reading", 1)],
            playlists: vec![PlaylistNode {
                id: "service".into(),
                items: vec![song("song"), PlaylistItem::Laptop { name: "Speaker's laptop".into() }, song("reading")],
                ..Default::default()
            }],
            ..Default::default()
        };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        cue.apply(Command::SelectPlaylist { id: "service".into() }, 0.0).unwrap();
        cue.apply(Command::GoItem { index: 0 }, 0.0).unwrap();
        cue.refresh_stage_next(0.0);
        assert_eq!(cue.show.next_title, "Speaker's laptop");
        cue.apply(Command::Next, 1.0).unwrap();
        let slide = cue.show.current().unwrap();
        assert!(matches!(&slide.elements[..], [Element::Video { path, .. }] if crate::laptop::share_in(path).is_some()));
        assert_eq!(cue.telemetry(1.0).playlist_item, Some(1));
        cue.refresh_stage_next(1.0);
        assert_eq!(cue.show.next_title, "reading");
        cue.apply(Command::Next, 2.0).unwrap();
        assert_eq!(cue.show.presentation.id, "reading");
    }

    #[test]
    fn the_picture_of_the_first_take_is_known_before_its_rundown_is_selected() {
        use engine::model::{Rundown, RundownSegment};
        let guest = Item {
            id: "guest".into(), operator_note: String::new(), plan: Default::default(),
            kind: PlaylistItem::Laptop { name: "Speaker's laptop".into() },
        };
        let lib = Library {
            rundowns: vec![Rundown {
                id: "service".into(),
                segments: vec![RundownSegment { id: "sermon".into(), after: vec![guest], ..Default::default() }],
                ..Default::default()
            }],
            ..Default::default()
        };
        let docs = api::Library::from_model(&lib);
        let revision = docs.rundown("service").unwrap().revision;
        let mut cue = Cue::new(&lib, docs, None).unwrap();
        let take = |rundown: &str| Command::AtRundown {
            expected: api::pb::RundownTarget { rundown_id: rundown.into(), revision, run: cue.run, ..Default::default() },
            action: Box::new(Command::GoItemId { id: "guest".into() }),
        };
        let (first, other) = (take("service"), take("other"));
        let ahead = cue.ahead(std::slice::from_ref(&first), 0.).unwrap();
        assert!(matches!(&ahead.current().unwrap().elements[..], [Element::Video { path, .. }] if crate::laptop::share_in(path).is_some()));
        assert!(cue.ahead(&[other], 0.).is_err());
        assert_eq!(cue.playlist, None, "a picture selects nothing");
        assert!(cue.apply(first, 0.).is_err(), "a take still needs its rundown");
    }

    #[test]
    fn edited_video_primes_only_the_saved_cut_and_keeps_the_live_clip_latched() {
        use engine::model::{Rundown, RundownSegment};
        let card = |id: &str, path: &str, playback| Item {
            id: id.into(), operator_note: String::new(), plan: Default::default(),
            kind: PlaylistItem::Media {
                name: id.into(), path: path.into(), standalone: true, playback,
                display_preset_id: None, display_override: None,
            },
        };
        let clip = |start_ms, end_ms, on_end| MediaPlayback {
            start_ms, end_ms: Some(end_ms), on_end, ..Default::default()
        };
        let original = clip(3000, 7000, MediaEnd::Hold);
        let saved = clip(4000, 6500, MediaEnd::Loop);
        let mut lib = Library {
            presentations: vec![presentation("intro", 1)],
            rundowns: vec![Rundown {
                id: "service".into(), segments: vec![RundownSegment {
                    id: "news".into(), after: vec![card("clip", "welcome.mp4", Some(original))],
                    ..Default::default()
                }], ..Default::default()
            }], ..Default::default()
        };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        cue.apply(Command::SelectPlaylist { id: "service".into() }, 0.).unwrap();
        let take = Command::GoItemId { id: "clip".into() };
        cue.apply(take.clone(), 1.).unwrap();
        let live = cue.show.presentation.id.clone();
        assert!(cue.edited_video().is_none());
        for (item, path) in [("clip", "other.mp4"), ("other", "welcome.mp4"), ("clip", "welcome.mp4")] {
            lib.rundowns[0].segments[0].after = vec![
                card("first", "welcome.mp4", None), card(item, path, Some(saved)),
            ];
            cue.set_docs(api::Library::from_model(&lib));
            cue.rundown_edited();
            assert_eq!(cue.edited_video().is_some(), item == "clip" && path == "welcome.mp4");
        }
        let (key, _, pending) = cue.edited_video().unwrap();
        assert_eq!(pending, saved);
        assert_ne!(key, live);
        cue.apply(Command::GoSlide { presentation_id: live, index: 0, item: None }, 7.).unwrap();
        assert_eq!(cue.show.on_air().unwrap().playback, Some(original));
        cue.apply(take, 12.).unwrap();
        assert_eq!(cue.show.presentation.id, key);
        assert_eq!(cue.show.on_air().unwrap().playback, Some(saved));
        assert!(cue.edited_video().is_none());
    }

    #[test]
    fn media_playback_is_per_card_and_auto_next_waits_for_a_real_video_end() {
        let clip = |end| PlaylistItem::Media {
            name: "Opening".into(), path: "welcome.mp4".into(), standalone: true,
            display_preset_id: None, display_override: None,
            playback: Some(engine::model::MediaPlayback {
                start_ms: 500, end_ms: Some(4250), on_end: end, ..Default::default()
            }),
        };
        let lib = Library {
            presentations: vec![presentation("prelude", 1)],
            playlists: vec![PlaylistNode {
                id: "service".into(),
                items: vec![clip(MediaEnd::Next), clip(MediaEnd::Loop), clip(MediaEnd::Hold)],
                ..Default::default()
            }],
            ..Default::default()
        };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        cue.apply(Command::SelectPlaylist { id: "service".into() }, 0.0).unwrap();
        cue.apply(Command::GoItem { index: 0 }, 1.0).unwrap();
        assert!(cue.tick(2.0, None).is_empty());
        assert!(cue.tick(3.0, Some(f64::INFINITY)).is_empty());
        assert!(cue.tick(4.0, Some(4.75)).is_empty());
        assert!(cue.telemetry(4.0).advance_after_video);
        assert!(!cue.tick(4.75, Some(4.75)).is_empty());
        let slide = cue.show.on_air().unwrap();
        assert!(matches!(slide.elements[0], Element::Video { looping: true, .. }));
        assert_eq!(slide.playback.unwrap().start_ms, 500);
        assert!(cue.tick(12.0, None).is_empty());
        let replay = Command::GoSlide { presentation_id: cue.show.presentation.id.clone(), index: 0, item: None };
        cue.apply(replay, 12.5).unwrap();
        assert_eq!(cue.show.live_since(), 12.5);
        assert_eq!(cue.show.on_air().unwrap().playback.unwrap().on_end, MediaEnd::Loop);
        cue.apply(Command::Next, 13.0).unwrap();
        assert_eq!(cue.show.on_air().unwrap().playback.unwrap().on_end, MediaEnd::Hold);
        assert!(cue.tick(19.0, Some(16.75)).is_empty());
    }

    // The owner chose ProPresenter's behaviour: an edit to the song on air shows at once, on the
    // same slide, without a transition; going on to another slide uses the new text too.
    #[test]
    fn an_edit_to_the_presentation_on_air_shows_at_once() {
        let mut song = presentation("a", 3);
        for s in &mut song.groups[0].slides {
            s.elements
                .push(engine::model::Element::Text(engine::model::TextBox {
                    text: "old".into(),
                    ..Default::default()
                }));
        }
        let lib = Library {
            presentations: vec![song],
            ..Default::default()
        };
        let mut docs = api::Library::from_model(&lib);
        let mut cue = Cue::new(&lib, docs.clone(), Some("a")).unwrap();
        cue.apply(
            Command::GoSlide {
                presentation_id: "a".into(),
                index: 1,
                item: None,
            },
            1.0,
        )
        .unwrap();
        let text = |c: &Cue| match c.show.current().map(|s| &s.elements[0]) {
            Some(engine::model::Element::Text(t)) => t.text.clone(),
            _ => String::new(),
        };
        let op = |slide: &str, text: &str| api::pb::PresentationOp {
            op: Some(api::pb::presentation_op::Op::SetSlideText(
                api::pb::SlideText {
                    slide_id: slide.into(),
                    element: 0,
                    text: text.into(),
                },
            )),
        };
        docs.apply_presentation(&api::pb::EditPresentation {
            id: "a".into(),
            base_revision: 1,
            ops: vec![op("a-1", "new"), op("a-2", "next")],
            ..Default::default()
        })
        .unwrap();
        cue.set_docs(docs.clone());
        assert_eq!(
            (
                text(&cue),
                cue.show.index,
                cue.show.revision,
                cue.show.transition_progress(1.5)
            ),
            ("new".into(), 1, 2, 1.0)
        );
        cue.apply(Command::Next, 5.0).unwrap();
        assert_eq!(text(&cue), "next");
    }

    // F1 Clear all is undoable (owner, 2026-12-11): Ctrl+Z after it brings back the slide, the
    // background, the props, the audio track, the stage message and the look; a timer reset comes
    // back running; with nothing left, undo says so and changes nothing.
    #[test]
    fn setting_time_left_counts_from_the_edit_and_keeps_the_running_state() {
        let lib = Library {
            presentations: vec![presentation("a", 1)],
            timers: vec![engine::model::Timer {
                id: "timer".into(), name: "Talk".into(), countdown_seconds: Some(600.), allows_overrun: true,
            }],
            ..Default::default()
        };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), Some("a")).unwrap();
        assert_eq!(cue.telemetry(0.).timers, [("Talk".into(), 600., false)]);
        assert!(cue.show.timers(0.).is_empty(), "reading the editor must not select a timer on Stage");
        let timer = |op| Command::Timer { name: "Talk".into(), op };
        cue.apply(timer(TimerOp::Start), 1.).unwrap();
        cue.apply(timer(TimerOp::Set(90.)), 61.).unwrap();
        assert_eq!(cue.telemetry(62.).timers, [("Talk".into(), 89., true)]);
        assert!(cue.apply(timer(TimerOp::Set(f64::NAN)), 63.).is_err());
        cue.apply(Command::Undo, 64.).unwrap();
        assert_eq!(cue.telemetry(64.).timers, [("Talk".into(), 537., true)]);
        cue.apply(timer(TimerOp::Stop), 65.).unwrap();
        cue.apply(timer(TimerOp::Set(20.)), 70.).unwrap();
        assert_eq!(cue.telemetry(87.).timers, [("Talk".into(), 20., false)]);
    }

    #[test]
    fn undo_restores_only_the_affected_timer_and_leaves_new_live_content_alone() {
        let mut lib = church();
        lib.props.push(presentation("Logo", 1));
        let mut cue = on_item(&lib, 1);
        let graphic = |name: &str| Command::Graphic(api::pb::LiveGraphic {
            screen_id: lib.screens.iter().find(|s| s.name == "Broadcast").unwrap().id.clone(),
            headline: name.into(), ..Default::default()
        });
        let timer = |name: &str, op| Command::Timer { name: name.into(), op };
        let message = |text: &str| Command::StageMessage { text: Some(text.into()) };
        cue.apply(graphic("First"), 2.).unwrap();
        cue.apply(timer("P&W", TimerOp::Start), 3.).unwrap();
        cue.apply(timer("P&W", TimerOp::Reset), 4.).unwrap();
        assert!(cue.undo_top().unwrap().look_name().is_none());
        cue.apply(timer("Khotbah", TimerOp::Start), 5.).unwrap();
        cue.apply(message("Next"), 5.).unwrap();
        cue.apply(graphic("Second"), 6.).unwrap();
        cue.apply(Command::Prop { name: "Logo".into(), on: true }, 6.).unwrap();
        cue.show.set_background(Some("next.mp4".into()));
        cue.show.audio = Some("next.mp3".into());
        let events = cue.apply(Command::Undo, 7.).unwrap();
        assert_eq!(events, [Event::TimerChanged { name: "P&W".into() }]);
        assert_eq!(cue.show.timer_left("P&W", 7.), Some(2996.));
        assert_eq!(cue.show.timers(7.).last(), Some(&("Khotbah".into(), 2398., true)));
        assert_eq!(cue.show.graphic(7.).unwrap().headline, "Second");
        assert_eq!(cue.show.stage_message.as_deref(), Some("Next"));
        assert_eq!(cue.show.props_on_air(), ["Logo"]);
        assert_eq!(cue.show.audio.as_deref(), Some("next.mp3"));
        assert_eq!(cue.show.background(), Some("next.mp4"));

        cue.apply(Command::Clear(Layer::All), 8.).unwrap();
        cue.apply(message("New"), 9.).unwrap();
        cue.apply(graphic("Third"), 9.).unwrap();
        cue.show.audio = Some("new.mp3".into());
        cue.show.set_background(Some("new.mp4".into()));
        cue.apply(Command::Undo, 10.).unwrap();
        assert_eq!(cue.show.graphic(10.).unwrap().headline, "Third");
        assert_eq!(cue.show.stage_message.as_deref(), Some("New"));
        assert_eq!(cue.show.props_on_air(), ["Logo"]);
        assert_eq!(cue.show.audio.as_deref(), Some("new.mp3"));
        assert_eq!(cue.show.background(), Some("new.mp4"));
        cue.apply(Command::Clear(Layer::Props), 11.).unwrap();
        cue.apply(Command::StartOver, 12.).unwrap();
        assert!(cue.apply(Command::Undo, 13.).is_err());
        assert!(cue.show.graphic(13.).is_none());
    }

    #[test]
    fn undo_puts_back_what_a_clear_or_reset_took() {
        use engine::model::{Look, PlaylistItem, Timer};
        let look = |n: &str| Look {
            id: n.into(),
            name: n.into(),
            ..Default::default()
        };
        let lib = Library {
            presentations: vec![presentation("a", 3)],
            props: vec![presentation("Logo", 1)],
            looks: vec![look("Lirik"), look("Khotbah")],
            timers: vec![Timer {
                id: "t".into(),
                name: "P&W".into(),
                countdown_seconds: Some(600.0),
                allows_overrun: true,
            }],
            audio_playlists: vec![PlaylistNode {
                id: "walkin".into(),
                name: "Walk-in".into(),
                children: vec![],
                items: vec![PlaylistItem::Media {
                    name: "piano".into(),
                    path: "piano.mp3".into(),
                    standalone: false, display_preset_id: None, display_override: None, playback: None,
                }],
            }],
            ..Default::default()
        };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), Some("a")).unwrap();
        for c in [
            Command::GoSlide {
                presentation_id: "a".into(),
                index: 2,
                item: None,
            },
            Command::Prop {
                name: "Logo".into(),
                on: true,
            },
            Command::PlayAudio {
                playlist_id: "walkin".into(),
                index: 0,
            },
            Command::StageMessage {
                text: Some("5 menit lagi".into()),
            },
            Command::SetLook {
                name: "Khotbah".into(),
            },
            Command::Timer {
                name: "P&W".into(),
                op: TimerOp::Start,
            },
        ] {
            cue.apply(c, 1.0).unwrap();
        }
        cue.show.set_background(Some("loop.mp4".into()));
        let state = |c: &Cue| {
            let t = c.telemetry(10.0);
            (
                t.slide,
                t.background,
                t.props,
                t.audio,
                t.stage_message,
                t.look,
                t.timers[0].1.round(),
            )
        };
        let before = state(&cue);
        cue.apply(Command::Clear(Layer::All), 2.0).unwrap();
        cue.apply(
            Command::Timer {
                name: "P&W".into(),
                op: TimerOp::Reset,
            },
            3.0,
        )
        .unwrap();
        assert_ne!(state(&cue), before);
        cue.apply(Command::Undo, 4.0).unwrap(); // the timer reset
        cue.apply(Command::Undo, 5.0).unwrap(); // the clear
        assert_eq!(state(&cue), before);
        cue.apply(Command::Undo, 6.0).unwrap(); // the look change made while setting up
        assert_eq!(cue.telemetry(10.0).look.as_deref(), Some("Lirik"));
        assert!(cue.apply(Command::Undo, 7.0).is_err());
        assert_eq!(cue.telemetry(10.0).look.as_deref(), Some("Lirik"));
    }

    // ProPresenter actions found in the church's library: a slide destined for the stage only
    // keeps the audience on the slide before (and the audience fades from that one afterwards); a
    // "Clear All" clear group clears background, props and audio but keeps its own slide on air.
    #[test]
    fn stage_only_slides_and_the_clear_all_group() {
        use engine::model::{Action, PlaylistItem};
        let mut song = presentation("a", 4);
        song.groups[0].slides[1]
            .actions
            .push(Action::SlideDestination { stage_only: true });
        song.groups[0].slides[3].actions.push(Action::ClearGroup {
            name: "Clear All".into(),
        });
        let lib = Library {
            presentations: vec![song],
            props: vec![presentation("Logo", 1)],
            audio_playlists: vec![PlaylistNode {
                id: "w".into(),
                name: "W".into(),
                children: vec![],
                items: vec![PlaylistItem::Media {
                    name: "m".into(),
                    path: "m.mp3".into(),
                    standalone: false, display_preset_id: None, display_override: None, playback: None,
                }],
            }],
            ..Default::default()
        };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), Some("a")).unwrap();
        let ids = |c: &Cue| {
            let (on, prev) = c.show.audience_view();
            (
                on.map(|s| s.0.id.clone()),
                prev.map(|s| s.0.id.clone()),
                c.show.current().map(|s| s.id.clone()),
            )
        };
        let some = |x: &str| Some(x.to_owned());
        cue.apply(
            Command::GoSlide {
                presentation_id: "a".into(),
                index: 0,
                item: None,
            },
            1.0,
        )
        .unwrap();
        cue.apply(Command::Next, 2.0).unwrap(); // stage only: the audience keeps slide 0
        assert_eq!(ids(&cue), (some("a-0"), None, some("a-1")));
        cue.apply(Command::Next, 3.0).unwrap(); // back for everyone, fading from what the audience saw
        assert_eq!(ids(&cue), (some("a-2"), some("a-0"), some("a-2")));
        cue.apply(
            Command::Prop {
                name: "Logo".into(),
                on: true,
            },
            4.0,
        )
        .unwrap();
        cue.apply(
            Command::PlayAudio {
                playlist_id: "w".into(),
                index: 0,
            },
            4.0,
        )
        .unwrap();
        cue.show.set_background(Some("loop.mp4".into()));
        cue.apply(Command::Next, 5.0).unwrap(); // carries the Clear All group
        let t = cue.telemetry(6.0);
        assert_eq!(
            (t.slide, t.background, t.props.len(), t.audio),
            (Some(3), None, 0, None)
        );
    }

    // A playlist item plays in its own arrangement (the church's IBADAH names one per item, e.g.
    // "Reprise" of Doa Bapa Kami), and next/previous skip disabled slides, as in ProPresenter.
    #[test]
    fn items_play_their_arrangement_and_disabled_slides_are_skipped() {
        use engine::model::Arrangement;
        let slide = |id: &str, enabled: bool| Slide {
            id: id.into(),
            enabled,
            size: [1920.0, 1080.0],
            ..Default::default()
        };
        let group = |id: &str, slides: Vec<Slide>| Group {
            id: id.into(),
            name: id.into(),
            color: None,
            slides,
        };
        let arr = |id: &str, groups: &[&str]| Arrangement {
            id: id.into(),
            name: id.into(),
            groups: groups.iter().map(|g| g.to_string()).collect(),
        };
        let song = Presentation {
            id: "s".into(),
            name: "Song".into(),
            groups: vec![
                group("V1", vec![slide("v1a", true), slide("v1b", false)]),
                group("C", vec![slide("c", true)]),
                group("V2", vec![slide("v2", true)]),
            ],
            arrangements: vec![
                arr("normal", &["V1", "C", "V2"]),
                arr("reprise", &["C", "C"]),
            ],
            selected_arrangement: Some("normal".into()),
            ..Default::default()
        };
        let item = |arrangement: Option<&str>| PlaylistItem::Presentation {
            name: "Song".into(),
            presentation_id: Some("s".into()),
            path: String::new(),
            arrangement: arrangement.map(Into::into),
            group_order: Vec::new(),
            background_path: (arrangement == Some("reprise")).then(|| "Sunday.png".into()),
            display_preset_id: None,
            display_override: None,
            timing: None,
            slide_range: None,
        };
        let lib = Library {
            presentations: vec![song],
            playlists: vec![PlaylistNode {
                id: "p".into(),
                name: "P".into(),
                children: vec![],
                items: vec![item(Some("reprise")), item(Some("deleted-one"))],
            }],
            ..Default::default()
        };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        let on = |c: &Cue| c.show.current().map(|s| s.id.clone()).unwrap_or_default();
        cue.apply(
            Command::GoSlide {
                presentation_id: "s".into(),
                index: 0,
                item: None,
            },
            1.0,
        )
        .unwrap();
        cue.apply(Command::Next, 2.0).unwrap(); // the disabled second slide of V1 is skipped
        assert_eq!(on(&cue), "c");
        cue.apply(Command::Previous, 3.0).unwrap();
        assert_eq!(on(&cue), "v1a");
        cue.apply(Command::SelectPlaylist { id: "p".into() }, 4.0)
            .unwrap();
        cue.apply(Command::GoItem { index: 0 }, 5.0).unwrap(); // Reprise: chorus, chorus
        assert_eq!(cue.show.background(), Some("Sunday.png"));
        cue.apply(Command::Clear(Layer::Background), 5.1).unwrap();
        assert_eq!(cue.show.background(), None);
        cue.apply(Command::Undo, 5.2).unwrap();
        assert_eq!(cue.show.background(), Some("Sunday.png"));
        assert_eq!(
            (
                on(&cue),
                cue.show.len(),
                cue.telemetry(5.0).arrangement.as_deref()
            ),
            ("c".into(), 2, Some("reprise"))
        );
        cue.apply(Command::Next, 6.0).unwrap();
        assert_eq!((on(&cue), cue.show.index), ("c".into(), 1));
        cue.apply(Command::Next, 7.0).unwrap(); // past the end: the next item, whose arrangement is gone: every group
        assert_eq!(cue.show.background(), None, "the next use inherits the library background");
        assert_eq!(
            (on(&cue), cue.show.len(), cue.telemetry(7.0).playlist_item),
            ("v1a".into(), 4, Some(1))
        );
        cue.apply(
            Command::GoSlide {
                presentation_id: "s".into(),
                index: 1,
                item: Some(0),
            },
            8.0,
        )
        .unwrap(); // a click in item 0
        assert_eq!(
            (on(&cue), cue.show.len(), cue.telemetry(8.0).playlist_item),
            ("c".into(), 2, Some(0))
        );
    }

    /// Real slides from the church's library (core/tests/data/church-autolook.json, made from the
    /// ProPresenter import) with its looks, screens and stage layouts, and a test playlist of them:
    /// 0 Fajar Baru (song, its own Lirik look), 1 Tari Kelas Kecil (two pictures in the Song
    /// library, no look action), 2 Tuntun Langkahku (song, no look action), 3 1 Korintus 15_17 (Ayat
    /// look), 4 Kejadian 1_1 (pictures going on after 5 s), 5 Pengumuman SMA33 (pictures, Khotbah),
    /// 6 WOW - SLD BREAK TIME 2 (16 pictures: next after 7 s, the last back to the first), 7 WOW -
    /// SLD LUNCH (19 pictures, then a 201.8 s video, first after 200 s), 8 DOA (Ayat library, its own
    /// "Not Show Broadcast" look), 9 DBU VIDEOS FOR LK3 (pictures in the PPT library, no actions),
    /// 10 Laporan_Majelis_Gereja_Images (pictures in Others, no actions).
    fn church() -> Library {
        serde_json::from_str(include_str!("../tests/data/church-autolook.json")).expect("fixture")
    }

    const STAGE: &str = "d5600763-0652-40aa-ac91-eebd44202896"; // "Stage Screen", the singers' monitor
    const FRAME: f64 = 1001.0 / 30000.0;

    fn on_item(lib: &Library, item: usize) -> Cue {
        let mut cue = Cue::new(lib, api::Library::from_model(lib), None).unwrap();
        cue.apply(
            Command::SelectPlaylist {
                id: "test-ibadah".into(),
            },
            0.0,
        )
        .unwrap();
        cue.apply(Command::GoItem { index: item }, 1.0).unwrap();
        cue
    }

    /// Frames from `from` until `until` holds or `to`; returns the time and each (time, slide) change.
    fn run(
        cue: &mut Cue,
        from: f64,
        to: f64,
        video_end: Option<f64>,
        until: impl Fn(&Cue) -> bool,
    ) -> (f64, Vec<(f64, usize)>) {
        let (mut t, mut changes) = (from, Vec::new());
        while t < to && !until(cue) {
            t += FRAME;
            if !cue.tick(t, video_end).is_empty() {
                changes.push((t, cue.show.index));
            }
        }
        (t, changes)
    }

    // ProPresenter's cue completion, as the church's announcement loops use it: each slide goes on
    // after 7 s in the frame loop's tick, the last one back to the first. A manual step restarts the
    // time from the new slide, a clear stops it, Undo brings the slide and its time back.
    #[test]
    fn the_break_time_loop_goes_on_every_7_seconds_and_back_to_its_first_slide() {
        let lib = church();
        let mut cue = on_item(&lib, 6);
        assert_eq!(cue.telemetry(1.0).advance_at, Some(8.0));
        let (t, changes) = run(&mut cue, 1.0, 200.0, None, |c| {
            c.show.index == 0 && c.show.live_since() > 1.0
        });
        let slides: Vec<usize> = changes.iter().map(|c| c.1).collect();
        assert_eq!(
            slides,
            (1..16).chain([0]).collect::<Vec<_>>(),
            "15 steps, then back to the first"
        );
        let mut since = 1.0;
        for (at, _) in &changes {
            assert!(
                *at >= since + 7.0 && *at < since + 7.0 + FRAME + 1e-9,
                "after 7 s, in the next frame: {since} -> {at}"
            );
            since = *at;
        }
        assert_eq!(
            cue.telemetry(t).playlist_item,
            Some(6),
            "the loop stays in its item"
        );

        cue.apply(Command::Next, t + 2.0).unwrap();
        assert_eq!(
            (cue.show.index, cue.telemetry(t).advance_at),
            (1, Some(t + 9.0))
        );
        cue.apply(Command::Clear(Layer::Slide), t + 3.0).unwrap();
        assert_eq!(cue.telemetry(t + 3.0).advance_at, None);
        run(&mut cue, t + 3.0, t + 30.0, None, |_| false);
        assert_eq!(
            (cue.show.index, cue.telemetry(t + 30.0).slide),
            (1, None),
            "cleared: it stays"
        );
        cue.apply(Command::Undo, t + 30.0).unwrap();
        assert_eq!(cue.telemetry(t + 30.0).advance_at, Some(t + 37.0));
        run(&mut cue, t + 30.0, t + 38.0, None, |_| false);
        assert_eq!(cue.show.index, 2);
    }

    // Next after its time on a presentation's last slide goes to the next playlist item, as the Next
    // key does (the church's Slideshow Door Open 2 - WOWCon ends so); with no item left it stays.
    #[test]
    fn next_on_the_last_slide_goes_to_the_next_item() {
        let mut lib = church();
        let last = lib.presentations[6].groups[0].slides.last_mut().unwrap();
        last.completion.as_mut().unwrap().target = engine::model::CompletionTarget::Next;
        let mut cue = on_item(&lib, 6);
        cue.apply(
            Command::GoSlide {
                presentation_id: lib.presentations[6].id.clone(),
                index: 15,
                item: Some(6),
            },
            2.0,
        )
        .unwrap();
        run(&mut cue, 2.0, 9.1, None, |_| false);
        let t = cue.telemetry(9.1);
        assert_eq!(
            (t.playlist_item, t.slide),
            (Some(7), Some(0)),
            "WOW - SLD LUNCH, its first slide"
        );
    }

    // A video that plays once holds its slide until it ends (owner, 2026-12-11), not the slide's
    // time: LUNCH's last slide goes back to the first when its 201.8 s video ends, not after 200 s.
    #[test]
    fn a_video_slide_goes_on_when_its_video_ends() {
        let lib = church();
        let mut cue = on_item(&lib, 7);
        let id = lib.presentations[7].id.clone();
        cue.apply(
            Command::GoSlide {
                presentation_id: id,
                index: 19,
                item: Some(7),
            },
            2.0,
        )
        .unwrap();
        run(&mut cue, 2.0, 2.0 + 205.0, Some(f64::INFINITY), |_| false);
        let t = cue.telemetry(207.0);
        assert_eq!(
            (t.slide, t.advance_at, t.advance_after_video),
            (Some(19), None, true),
            "it waits for the video"
        );
        cue.tick(207.1, Some(203.8)); // the video showed its last frame at 203.8 s
        assert_eq!(cue.show.index, 0);
    }

    // The look follows what the slides show when neither the slide nor the operator chose: a song
    // with its own Lirik look, two pictures without a look (the full-picture look, Khotbah in this
    // library), a song without a look (back to Lirik, and no change within it).
    #[test]
    fn the_look_follows_what_the_slides_show() {
        let lib = church();
        let mut cue = on_item(&lib, 0);
        let look = |c: &Cue| {
            let t = c.telemetry(0.0);
            (t.look.unwrap_or_default(), t.look_auto, t.kind)
        };
        assert_eq!(
            look(&cue),
            ("Lirik".into(), false, Some(Kind::Lyrics)),
            "the song's own look"
        );
        cue.apply(Command::NextItem, 2.0).unwrap();
        assert_eq!(
            look(&cue),
            ("Khotbah".into(), true, Some(Kind::FullPicture))
        );
        cue.apply(Command::NextItem, 3.0).unwrap();
        assert_eq!(look(&cue), ("Lirik".into(), true, Some(Kind::Lyrics)));
        cue.apply(Command::Next, 4.0).unwrap();
        assert_eq!(look(&cue), ("Lirik".into(), true, Some(Kind::Lyrics)));
        cue.apply(Command::NextItem, 5.0).unwrap();
        assert_eq!(
            look(&cue),
            ("Ayat".into(), false, Some(Kind::Scripture)),
            "1 Korintus: its own Ayat"
        );
        assert!(
            cue.apply(Command::Undo, 6.0).is_err(),
            "automatic changes are not undo steps"
        );
    }

    // Precedence: the slide's own look, then the operator's pick (until another item goes live or
    // Auto), then the automatic one.
    #[test]
    fn the_slides_own_look_wins_and_a_pick_holds_until_the_next_item() {
        let lib = church();
        let cue = on_item(&lib, 8); // DOA: scripture with its own "Not Show Broadcast"
        assert_eq!(
            cue.telemetry(1.0).look.as_deref(),
            Some("Not Show Broadcast")
        );

        let mut cue = on_item(&lib, 2); // Tuntun Langkahku: no look of its own
        cue.apply(
            Command::SetLook {
                name: "Khotbah".into(),
            },
            2.0,
        )
        .unwrap();
        cue.apply(Command::Next, 3.0).unwrap();
        cue.apply(Command::Next, 4.0).unwrap();
        assert_eq!(
            (
                cue.telemetry(4.0).look.as_deref(),
                cue.telemetry(4.0).look_auto
            ),
            (Some("Khotbah"), false),
            "the pick holds"
        );
        cue.apply(Command::AutoLook, 5.0).unwrap();
        assert_eq!(
            (
                cue.telemetry(5.0).look.as_deref(),
                cue.telemetry(5.0).look_auto
            ),
            (Some("Lirik"), true),
            "Auto"
        );
        cue.apply(Command::Undo, 6.0).unwrap();
        assert_eq!(
            (
                cue.telemetry(6.0).look.as_deref(),
                cue.telemetry(6.0).look_auto
            ),
            (Some("Khotbah"), false),
            "Auto is undone like a pick"
        );
        cue.apply(Command::NextItem, 7.0).unwrap(); // 1 Korintus
        cue.apply(Command::NextItem, 8.0).unwrap(); // Kejadian 1_1: pictures, no look of their own
        assert_eq!(
            (
                cue.telemetry(8.0).look.as_deref(),
                cue.telemetry(8.0).look_auto
            ),
            (Some("Khotbah"), true),
            "another item: the pick is gone"
        );

        let mut cue = on_item(&lib, 6); // BREAK TIME 2: every slide carries Khotbah
        cue.apply(
            Command::SetLook {
                name: "Lirik".into(),
            },
            2.0,
        )
        .unwrap();
        cue.apply(Command::Next, 3.0).unwrap();
        assert_eq!(
            cue.telemetry(3.0).look.as_deref(),
            Some("Khotbah"),
            "the slide's own look wins over a pick"
        );
    }

    // A display preset covers every screen, so its Undo puts back the stage layouts with the look.
    #[test]
    fn undo_of_a_display_preset_puts_back_every_screen() {
        let lib = church();
        let mut cue = on_item(&lib, 1); // Tari Kelas Kecil: pictures, stage Full by kind
        let screens = |c: &Cue| {
            let t = c.telemetry(0.0);
            (t.look, t.look_auto, t.look_picked, t.stage_layouts)
        };
        let before = screens(&cue);
        cue.apply(
            Command::SetDisplayPreset {
                name: "Lirik".into(),
            },
            2.0,
        )
        .unwrap();
        let (look, _, _, stage) = screens(&cue);
        assert_eq!(look.as_deref(), Some("Lirik"));
        assert!(
            !stage.is_empty() && stage.iter().all(|s| s.1 == "Lirik" && s.3),
            "{stage:?}"
        );
        let events = cue.apply(Command::Undo, 3.0).unwrap();
        assert_eq!(screens(&cue), before);
        assert!(
            events
                .iter()
                .any(|e| matches!(e, Event::StageLayoutChanged { name, .. } if name == "Full"))
        );
    }

    #[test]
    fn preset_undo_follows_a_renamed_layout_and_leaves_new_screens_alone() {
        let mut lib = church();
        let mut cue = on_item(&lib, 1);
        cue.apply(Command::SetDisplayPreset { name: "Lirik".into() }, 2.0).unwrap();
        let mut extra = lib.screens.iter().find(|s| s.id == STAGE).unwrap().clone();
        extra.id = "new-stage".into();
        extra.stage_layout = Some("Lirik".into());
        lib.screens.push(extra);
        cue.rebase(Arc::new(lib.clone()), api::Library::from_model(&lib));
        cue.rename_stage_layout("Full", "Whole slide");
        cue.apply(Command::Undo, 3.0).unwrap();
        assert_eq!(cue.show.stage_layouts()[STAGE], "Whole slide");
        assert_eq!(cue.show.stage_layouts()["new-stage"], "Lirik");
    }

    // Stage layouts per stage screen by the same rules, with the owner's layouts for the singers'
    // monitor (2026-12-11): Lirik for songs and scripture, Full for announcements and videos, Slide
    // for decks (picture slides of the PPT library), whatever the library does most.
    #[test]
    fn stage_layouts_follow_what_the_slides_show() {
        let lib = church();
        let stage = |c: &Cue| {
            c.telemetry(0.0)
                .stage_layouts
                .into_iter()
                .find(|s| s.0 == STAGE)
                .map(|s| (s.1, s.2))
                .unwrap_or_default()
        };
        let mut cue = on_item(&lib, 1); // Tari Kelas Kecil: pictures, no stage action
        assert_eq!(stage(&cue), ("Full".into(), true));
        cue.apply(Command::NextItem, 2.0).unwrap(); // Tuntun Langkahku: every slide picks Lirik itself
        assert_eq!(stage(&cue), ("Lirik".into(), false));
        cue.apply(Command::NextItem, 3.0).unwrap(); // 1 Korintus: scripture, no stage action
        assert_eq!(stage(&cue), ("Lirik".into(), true));
        cue.apply(
            Command::SetStageLayout {
                screen_id: STAGE.into(),
                name: "Full".into(),
            },
            4.0,
        )
        .unwrap();
        cue.apply(Command::Next, 5.0).unwrap();
        assert_eq!(
            stage(&cue),
            ("Full".into(), false),
            "the operator's layout holds within the item"
        );
        cue.apply(
            Command::AutoStageLayout {
                screen_id: STAGE.into(),
            },
            6.0,
        )
        .unwrap();
        assert_eq!(stage(&cue), ("Lirik".into(), true));
        cue.apply(
            Command::SetStageLayout {
                screen_id: STAGE.into(),
                name: "Slide".into(),
            },
            7.0,
        )
        .unwrap();
        cue.apply(Command::NextItem, 8.0).unwrap(); // Kejadian 1_1: pictures
        assert_eq!(
            stage(&cue),
            ("Full".into(), true),
            "another item: the pick is gone"
        );
        let mut cue = on_item(&lib, 5); // Pengumuman SMA33: its first slide picks Full itself
        assert_eq!(stage(&cue), ("Full".into(), false));
        cue.apply(Command::Next, 2.0).unwrap();
        assert_eq!(stage(&cue), ("Full".into(), false), "same kind: no change");

        let deck = on_item(&lib, 9); // DBU VIDEOS FOR LK3: a picture deck in the PPT library
        let t = deck.telemetry(1.0);
        assert_eq!(
            (stage(&deck), t.kind, t.look.as_deref(), t.look_auto),
            (
                ("Slide".into(), true),
                Some(Kind::Presentation),
                Some("Khotbah"),
                true
            ),
            "a deck: the presenter's Slide layout, the full-picture look"
        );
        let mut cue = on_item(&lib, 10); // Laporan_Majelis_Gereja_Images: announcement pictures
        assert_eq!(stage(&cue), ("Full".into(), true));
        assert_eq!(cue.telemetry(1.0).kind, Some(Kind::FullPicture));
        cue.apply(Command::GoItem { index: 9 }, 2.0).unwrap(); // to the deck: another kind
        assert_eq!(stage(&cue), ("Slide".into(), true));
    }

    // At the cutover every slide's stage action goes (owner, 2026-12-11) and the automatic rule
    // decides the same way everywhere: BREAK TIME 2's announcements, which picked Slide themselves,
    // show Full; a deck slide that picked Full shows Slide; look actions stay.
    #[test]
    fn without_slide_stage_actions_the_rule_decides_everywhere() {
        let mut lib = church();
        assert_eq!(
            lib.strip_stage_layouts().len(),
            57,
            "every stage action in these real slides"
        );
        let stage = |c: &Cue| {
            let t = c.telemetry(1.0);
            let s = t.stage_layouts.into_iter().find(|s| s.0 == STAGE).unwrap();
            (s.1, s.2, t.look)
        };
        let some = |l: &str| Some(l.to_owned());
        let cue = on_item(&lib, 6); // WOW - SLD BREAK TIME 2: each slide picked Slide and Khotbah
        assert_eq!(stage(&cue), ("Full".into(), true, some("Khotbah")));
        let cue = on_item(&lib, 5); // Pengumuman SMA33: a deck whose first slide picked Full
        assert_eq!(stage(&cue), ("Slide".into(), true, some("Khotbah")));
        let cue = on_item(&lib, 2); // Tuntun Langkahku: every slide picked Lirik
        assert_eq!(stage(&cue), ("Lirik".into(), true, some("Lirik")));
        let cue = on_item(&lib, 8); // DOA: scripture with its own look
        assert_eq!(
            stage(&cue),
            ("Lirik".into(), true, some("Not Show Broadcast"))
        );
    }

    // Renaming a stage layout is one step too (Screens, owner 2026-12-11): "Full" becomes
    // "Pengumuman" while the show runs; a slide that switches to it, the automatic choice for
    // pictures and the operator's pick all name it by its new name and show the same layout.
    #[test]
    fn a_renamed_stage_layout_keeps_every_screen_on_the_same_layout() {
        let lib = church();
        let mut docs = api::Library::from_model(&lib);
        let mut cue = on_item(&lib, 1); // Tari Kelas Kecil: pictures, the automatic Full
        let rename = api::pb::RenameStageLayout {
            from: "Full".into(),
            to: "Pengumuman".into(),
        };
        let (event, _) = docs.rename_stage_layout(&rename).unwrap();
        let api::pb::event::Kind::StageLayoutRenamed(r) = event else {
            panic!("{event:?}")
        };
        assert_eq!(
            r.presentations.len(),
            2,
            "Tari Kelas Kecil and SMA33 switch to it"
        );
        cue.set_docs(docs.clone());
        cue.rename_stage_layout("Full", "Pengumuman");
        let full = lib.stage_layouts.iter().find(|l| l.name == "Full").unwrap();
        let stage = |c: &Cue| {
            let name = c.show.stage_layouts()[STAGE].clone();
            let same = c
                .show
                .find_stage_layout(&name)
                .is_some_and(|l| l.id == full.id && l.size == full.size);
            (name, same)
        };
        assert_eq!(
            stage(&cue),
            ("Pengumuman".into(), true),
            "on air: renamed, same layout"
        );
        cue.apply(Command::GoItem { index: 5 }, 2.0).unwrap(); // SMA33: its own action
        assert_eq!(stage(&cue), ("Pengumuman".into(), true));
        cue.apply(Command::GoItem { index: 10 }, 3.0).unwrap(); // announcement pictures: automatic
        assert_eq!(stage(&cue), ("Pengumuman".into(), true));
        let pick = |name: &str| Command::SetStageLayout {
            screen_id: STAGE.into(),
            name: name.into(),
        };
        assert!(
            cue.apply(pick("Full"), 4.0).is_err(),
            "the old name is gone"
        );
        cue.apply(pick("Lirik"), 5.0).unwrap();
        cue.apply(pick("Pengumuman"), 6.0).unwrap();
        assert_eq!(stage(&cue), ("Pengumuman".into(), true));
        assert!(
            docs.rename_stage_layout(&api::pb::RenameStageLayout {
                from: "Lirik".into(),
                to: "Slide".into()
            })
            .is_err(),
            "a name in use"
        );
    }

    // Renaming a look is one step for the whole library and the live show: the church's full-picture
    // look "Khotbah" becomes "Full Picture" (the owner's choice); every slide that switched to it
    // switches to the same look under the new name, and the automatic choice follows.
    #[test]
    fn a_renamed_look_keeps_every_slide_on_the_same_look() {
        let lib = church();
        let khotbah = lib.looks.iter().position(|l| l.name == "Khotbah").unwrap();
        let mut docs = api::Library::from_model(&lib);
        let mut cue = on_item(&lib, 5);
        let rename = api::pb::RenameLook {
            from: "Khotbah".into(),
            to: "Full Picture".into(),
        };
        let (event, _) = docs.rename_look(&rename).unwrap();
        let api::pb::event::Kind::LookRenamed(r) = event else {
            panic!("{event:?}")
        };
        assert_eq!(
            r.presentations.len(),
            3,
            "SMA33, BREAK TIME 2 and LUNCH switch to it"
        );
        cue.set_docs(docs.clone());
        cue.rename_look("Khotbah", "Full Picture");
        assert!(
            docs.presentations()
                .all(|e| !format!("{:?}", e.doc).contains("\"Khotbah\""))
        );
        for item in [5, 6, 7, 1] {
            cue.apply(Command::GoItem { index: item }, 2.0 + item as f64)
                .unwrap();
            let t = cue.telemetry(0.0);
            assert_eq!(t.look.as_deref(), Some("Full Picture"), "item {item}");
            assert_eq!(cue.show.look.as_ref().unwrap().id, lib.looks[khotbah].id, "the same look, item {item}");
        }
        assert!(
            cue.telemetry(0.0).look_auto,
            "Tari Kelas Kecil: chosen by kind, under the new name"
        );
        assert!(
            cue.apply(
                Command::SetLook {
                    name: "Khotbah".into()
                },
                9.0
            )
            .is_err()
        );
    }

    pub(super) fn presentation(id: &str, slides: usize) -> Presentation {
        let slides = (0..slides)
            .map(|i| Slide {
                id: format!("{id}-{i}"),
                enabled: true,
                size: [1920.0, 1080.0],
                ..Default::default()
            })
            .collect();
        Presentation {
            id: id.into(),
            name: id.into(),
            groups: vec![Group {
                id: format!("{id}-g"),
                name: "Verse".into(),
                color: None,
                slides,
            }],
            ..Default::default()
        }
    }

    #[test]
    fn emergency_previous_names_the_enabled_page_and_never_offers_a_different_card() {
        let mut song = presentation("song", 4);
        song.groups[0].slides[0].enabled = false;
        song.groups[0].slides[2].enabled = false;
        let lib = Library { presentations: vec![song], ..Default::default() };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), Some("song")).unwrap();
        cue.apply(Command::GoSlide { presentation_id: "song".into(), index: 3, item: None }, 1.).unwrap();
        let suggestion = |cue: &Cue| {
            let facts = crate::help::facts(cue, &lib, &[], &Default::default(), false, false, 2.);
            let result = crate::help::diagnose(api::pb::HelpSymptom::WrongSlide, &facts, &Default::default());
            result.causes[0].fix.as_ref().map(|fix| fix.actions[0].position)
        };
        let offered = suggestion(&cue);
        cue.apply(Command::Previous, 2.).unwrap();
        assert_eq!(offered, Some(cue.show.index as u32 + 1));
        assert_eq!(offered, Some(2));
        assert_eq!(suggestion(&cue), None);
    }

    #[test]
    fn verse_breaks_take_effect_on_repeat_step_and_auto_without_replacing_the_live_frame() {
        use engine::model::{Rundown, RundownSegment, SegmentMedia, TextBox, VerseBreaks};
        let mut source = presentation("reading", 2);
        source.bible_reference = Some("John 3:16–17".into());
        let text = |name: &str, text: &str| Element::Text(TextBox { name: name.into(), text: text.into(), ..Default::default() });
        for (i, slide) in source.groups[0].slides.iter_mut().enumerate() {
            slide.elements = vec![
                text(engine::bible::VERSE_BOX, ["First half second half", "Following verse"][i]),
                text(engine::bible::REFERENCE_BOX, &format!("John 3:{}", 16 + i)),
            ];
        }
        let library = |cuts: &[u32]| Library {
            presentations: vec![source.clone()],
            rundowns: vec![Rundown { id: "service".into(), segments: vec![RundownSegment {
                id: "section".into(), media: Some(SegmentMedia { advance: Some(true), seconds: 7, ..Default::default() }),
                after: vec![Item {
                    id: "passage".into(), operator_note: String::new(), plan: Default::default(),
                    kind: PlaylistItem::Presentation {
                        name: "Reading".into(), presentation_id: Some("reading".into()), path: String::new(),
                        arrangement: None, group_order: vec![], background_path: None,
                        display_preset_id: None, display_override: None, timing: None,
                        slide_range: (!cuts.is_empty()).then(|| SlideRange {
                            verses: vec![VerseBreaks { first_slide_id: "reading-0".into(), source_slides: 1, after_characters: cuts.to_vec() }],
                            ..Default::default()
                        }),
                    },
                }], ..Default::default()
            }], ..Default::default() }], ..Default::default()
        };
        let lib = library(&[]);
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        cue.apply(Command::SelectPlaylist { id: "service".into() }, 0.).unwrap();
        cue.apply(Command::GoItem { index: 0 }, 1.).unwrap();
        let update = |cue: &mut Cue, cuts: &[u32]| {
            let docs = api::Library::from_model(&library(cuts));
            let replacement = docs.rundown_pb(docs.rundown("service").unwrap());
            let edit = api::pb::EditRundown { id: "service".into(),
                change: Some(api::pb::edit_rundown::Change::Replace(replacement)), ..Default::default() };
            assert!(!cue.changes_live_range(&edit));
            cue.set_docs(docs);
            cue.rundown_edited();
        };
        let take = |index| Command::GoSlide { presentation_id: "reading".into(), index, item: Some(0) };
        let words = |cue: &Cue| match &cue.show.on_air().unwrap().elements[0] {
            Element::Text(t) => t.text.clone(), _ => unreachable!(),
        };
        update(&mut cue, &[5, 10]);
        update(&mut cue, &[10]);
        cue.update_display(cue.lib.clone(), cue.docs.clone());
        assert_eq!(words(&cue), "First half second half");
        assert_eq!(cue.telemetry(2.).revised_slide, Some(0));
        assert_eq!(cue.show.len(), 2);
        assert!(cue.apply(take(3), 2.).is_err());
        assert_eq!(cue.advance_at(), Some(8.));
        let mut repeat = cue.clone();
        repeat.apply(take(0), 2.).unwrap();
        assert_eq!(words(&repeat), "First half");
        assert_eq!(repeat.telemetry(2.).revised_slide, None);
        let mut auto = cue.clone();
        auto.tick(8., None);
        assert_eq!(words(&auto), "second half");
        cue.apply(Command::Next, 3.).unwrap();
        assert_eq!(words(&cue), "second half");
        update(&mut cue, &[]);
        assert_eq!(cue.telemetry(4.).revised_slide, Some(0));
        assert_eq!(words(&cue), "second half");
        cue.apply(Command::Next, 5.).unwrap();
        assert_eq!(words(&cue), "Following verse");
        update(&mut cue, &[10]);
        assert_eq!(cue.telemetry(6.).revised_slide, Some(2));
        cue.apply(Command::Previous, 6.).unwrap();
        assert_eq!(words(&cue), "second half");
        update(&mut cue, &[]);
        cue.apply(Command::Clear(Layer::Slide), 7.).unwrap();
        cue.apply(Command::Next, 8.).unwrap();
        assert_eq!(words(&cue), "First half second half");
    }

    #[test]
    fn clear_slide_leaves_segment_and_stage_protected_until_clear_all() {
        use engine::model::{RundownSegment, Screen, SegmentCountdown, SegmentMedia};
        for stage in [false, true] {
            let lib = Library {
                presentations: vec![presentation("song", 2)],
                screens: vec![Screen { id: "out".into(), stage, ..Default::default() }],
                ..Default::default()
            };
            let mut cue = Cue::new(&lib, api::Library::from_model(&lib), Some("song")).unwrap();
            cue.apply(Command::GoSlide { presentation_id: "song".into(), index: 0, item: None }, 0.).unwrap();
            cue.show.segment = Some(crate::segment::LiveSegment::new("service", &RundownSegment {
                id: "open".into(),
                media: Some(SegmentMedia {
                    countdown: Some(SegmentCountdown {
                        seconds: 15, positions: vec![], label: String::new(), font: "Noto Sans".into(),
                        frame: engine::model::OverlayFrame { x: 100, y: 100, width: 2500, height: 1800 },
                        bold: true, backing: true, color_rgb: 0xffffff, target_minute: None,
                        follow_service_start: false, finish_text: String::new(),
                    }),
                    ..Default::default()
                }),
                ..Default::default()
            }, 0.));
            cue.apply(Command::Clear(Layer::Slide), 1.).unwrap();
            assert!(cue.telemetry(1.).slide.is_none());
            assert_eq!(cue.telemetry(1.).stage_after_clear, stage);
            assert!(cue.show.anything_on_air(1.));
            assert_eq!(cue.show.anything_on_air(16.), stage);
            cue.apply(Command::Clear(Layer::All), 2.).unwrap();
            assert!(!cue.show.anything_on_air(2.));
            assert!(!cue.telemetry(2.).stage_after_clear);
            cue.apply(Command::Undo, 3.).unwrap();
            assert!(cue.show.anything_on_air(3.));
            assert!(cue.telemetry(3.).slide.is_none());
            assert_eq!(cue.telemetry(3.).stage_after_clear, stage);
        }
    }

    #[test]
    fn saved_segment_media_is_explicit_and_preserves_the_current_cue() {
        use api::pb::{SegmentControl, segment_control::Action as Control};
        use engine::model::{OverlayFrame, Rundown, RundownSegment, SegmentCountdown, SegmentMedia};
        let card = Item {
            id: "song-card".into(), operator_note: String::new(), plan: Default::default(),
            kind: PlaylistItem::Presentation {
                name: "Song".into(), presentation_id: Some("song".into()), path: String::new(),
                arrangement: None, group_order: vec![], background_path: None, display_preset_id: None,
                display_override: None, slide_range: None, timing: None,
            },
        };
        let mut lib = Library {
            presentations: vec![presentation("song", 4)],
            rundowns: vec![Rundown {
                id: "service".into(),
                segments: vec![RundownSegment {
                    id: "opening".into(), after: vec![card],
                    media: Some(SegmentMedia {
                        music_tracks: vec!["intro.wav".into()], advance: Some(false), ..Default::default()
                    }),
                    ..Default::default()
                }],
                ..Default::default()
            }],
            ..Default::default()
        };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        cue.apply(Command::SelectPlaylist { id: "service".into() }, 0.).unwrap();
        cue.apply(Command::GoItem { index: 0 }, 1.).unwrap();
        cue.apply(Command::Next, 4.).unwrap();
        let template = cue.telemetry(5.).segment.unwrap();
        let original_run = cue.show.segment.as_ref().unwrap().track_run;
        let saved = lib.rundowns[0].segments[0].media.as_mut().unwrap();
        saved.advance = Some(true);
        saved.seconds = 1;
        saved.countdown = Some(SegmentCountdown {
            seconds: 900, positions: vec![], label: String::new(), font: "Noto Sans".into(),
            frame: OverlayFrame { x: 100, y: 100, width: 2500, height: 1800 },
            bold: true, backing: true, color_rgb: 0xffffff, target_minute: None,
            follow_service_start: false, finish_text: String::new(),
        });
        let docs = api::Library::from_model(&lib);
        let revision = docs.rundown("service").unwrap().revision;
        cue.set_docs(docs);
        cue.rundown_edited();
        let apply = |version, started| Command::SegmentControl(SegmentControl {
            rundown_id: template.rundown_id.clone(), segment_id: template.segment_id.clone(),
            started, action: Control::ApplyMedia as i32, rundown_revision: Some(version), ..Default::default()
        });
        assert!(cue.apply(apply(revision + 1, Some(1.)), 7.).is_err());
        assert!(cue.apply(apply(revision, Some(2.)), 7.).is_err());
        assert!(cue.apply(apply(revision, None), 7.).is_err());
        assert!(!cue.telemetry(8.).segment.unwrap().countdown_visible);
        assert!(cue.apply(apply(revision, Some(1.)), 9.).unwrap().is_empty());
        assert!(cue.apply(apply(revision, Some(1.)), 12.).unwrap().is_empty());
        let live = cue.telemetry(14.).segment.unwrap();
        assert_eq!(live.countdown.unwrap().remaining, 895.);
        assert!(live.countdown_visible && live.music_active && !live.advancing);
        assert_eq!(live.started, template.started);
        assert_eq!(cue.show.index, 1);
        assert_eq!(cue.show.audio.as_deref(), Some("intro.wav"));
        assert_eq!(cue.show.segment.as_ref().unwrap().track_run, original_run);
        assert!(cue.tick_ready(20., None, true).is_empty());
        lib.rundowns[0].segments[0].id = "another".into();
        cue.set_docs(api::Library::from_model(&lib));
        cue.rundown_edited();
        assert!(cue.apply(apply(revision, Some(1.)), 21.).is_err());
        assert_eq!(cue.telemetry(21.).segment.unwrap().countdown.unwrap().remaining, 888.);
    }

    #[test]
    fn segment_countdown_save_is_scoped_to_the_live_run_and_keeps_the_card() {
        use api::pb::{self, edit_rundown::Change, segment_control::Action};
        use engine::model::{Rundown, RundownSegment, SegmentMedia};
        let card = Item {
            id: "card".into(), operator_note: String::new(), plan: Default::default(),
            kind: PlaylistItem::Presentation {
                name: "Song".into(), presentation_id: Some("song".into()), path: String::new(),
                arrangement: None, group_order: vec![], background_path: None, display_preset_id: None,
                display_override: None, slide_range: None, timing: None,
            },
        };
        let lib = Library {
            presentations: vec![presentation("song", 4)],
            rundowns: vec![Rundown {
                id: "plan".into(),
                segments: vec![RundownSegment {
                    id: "opening".into(), after: vec![card],
                    media: Some(SegmentMedia { music_tracks: vec!["intro.wav".into()], ..Default::default() }),
                    ..Default::default()
                }],
                ..Default::default()
            }],
            ..Default::default()
        };
        let mut docs = api::Library::from_model(&lib);
        let mut cue = Cue::new(&lib, docs.clone(), None).unwrap();
        cue.apply(Command::SelectPlaylist { id: "plan".into() }, 0.).unwrap();
        cue.apply(Command::GoItem { index: 0 }, 1.).unwrap();
        cue.apply(Command::Next, 2.).unwrap();
        let initial = cue.show.segment.as_ref().unwrap().clone();
        let get = |docs: &api::Library| docs.rundown_pb(docs.rundown("plan").unwrap());
        let edit = |r: pb::Rundown| pb::EditRundown {
            id: r.id.clone(), base_revision: r.revision, change: Some(Change::Replace(r)),
            apply_countdown: Some(pb::LiveCountdownTarget { segment_id: "opening".into(), started: Some(1.) }),
        };
        let save = |cue: &mut Cue, docs: &mut api::Library, request: &pb::EditRundown, now| {
            assert!(cue.accepts_countdown_target(request));
            docs.apply_rundown(request).unwrap();
            cue.set_docs(docs.clone());
            cue.rundown_edited();
            cue.apply_saved_countdown(now);
        };
        let mut r = get(&docs);
        let media = r.segments[0].media.as_mut().unwrap();
        media.music_tracks = vec!["later.wav".into()];
        media.advance = Some(true);
        media.seconds = 1;
        media.countdown = Some(pb::SegmentCountdown {
            seconds: 900, font: "Noto Sans".into(), finish_text: "Welcome".into(),
            frame: Some(pb::OverlayFrame { x: 0, y: 0, width: 3000, height: 1400 }), ..Default::default()
        });
        let enable = edit(r.clone());
        for wrong in [None, Some(9.), Some(f64::NAN)] {
            let mut other = enable.clone();
            other.apply_countdown.as_mut().unwrap().started = wrong;
            assert!(!cue.accepts_countdown_target(&other));
        }
        let mut moved = r.clone();
        moved.segments[0].items.clear();
        assert!(!cue.accepts_countdown_target(&edit(moved)));
        let mut duplicate = r.clone();
        duplicate.segments.push(r.segments[0].clone());
        assert!(!cue.accepts_countdown_target(&edit(duplicate)));
        save(&mut cue, &mut docs, &enable, 4.);
        let active = cue.telemetry(6.).segment.unwrap();
        assert!(active.countdown_visible && active.music_active && !active.advancing);
        assert_eq!(active.countdown.unwrap().remaining, 898.);
        assert!(docs.apply_rundown(&enable).is_err());
        let control = |action: Action| Command::SegmentControl(pb::SegmentControl {
            rundown_id: "plan".into(), segment_id: "opening".into(), started: Some(1.),
            action: action as i32, ..Default::default()
        });
        cue.apply(control(Action::PauseTimer), 9.).unwrap();
        let mut restyled = get(&docs);
        restyled.segments[0].media.as_mut().unwrap().countdown.as_mut().unwrap().bold = true;
        save(&mut cue, &mut docs, &edit(restyled), 13.);
        let paused = cue.telemetry(19.).segment.unwrap().countdown.unwrap();
        assert_eq!(paused.remaining, 895.);
        assert!(!paused.running);
        let mut off = get(&docs);
        off.segments[0].media = None;
        save(&mut cue, &mut docs, &edit(off), 22.);
        let stopped = cue.telemetry(23.).segment.unwrap();
        assert!(!stopped.countdown_visible && stopped.countdown.is_none());
        assert!(stopped.media.unwrap().countdown.is_none());
        assert!(cue.apply(control(Action::RestartTimer), 24.).is_err());
        assert_eq!(cue.show.index, 1);
        assert_eq!(cue.show.audio.as_deref(), Some("intro.wav"));
        assert_eq!(cue.show.segment.as_ref().unwrap().track_run, initial.track_run);
        cue.apply(Command::Next, 25.).unwrap();
        assert!(cue.telemetry(26.).segment.unwrap().countdown.is_none());
        assert_eq!(cue.show.index, 2);
    }

    #[test]
    fn medley_skips_disabled_songs_and_checks_past_the_loop() {
        use engine::model::{Rundown, RundownSegment, SegmentMedia};
        let card = |id: &str, order: &[&str]| Item {
            id: id.into(), operator_note: String::new(), plan: Default::default(),
            kind: PlaylistItem::Presentation {
                name: id.into(), presentation_id: Some(id.into()), path: String::new(), arrangement: None,
                group_order: order.iter().map(|s| s.to_string()).collect(),
                background_path: None, display_preset_id: None, display_override: None, slide_range: None, timing: None,
            },
        };
        let mut disabled = presentation("skipped", 1);
        disabled.groups[0].slides[0].enabled = false;
        let mut second = presentation("b", 1);
        let mut chorus = presentation("chorus", 2).groups.remove(0);
        chorus.name = "Chorus".into();
        chorus.slides[0].enabled = false;
        second.groups.push(chorus);
        let lib = Library {
            presentations: vec![presentation("a", 1), disabled, second, presentation("reading", 1)],
            rundowns: vec![Rundown {
                id: "sunday".into(),
                segments: vec![
                    RundownSegment {
                        id: "medley".into(),
                        media: Some(SegmentMedia { advance: Some(true), seconds: 4, repeat: true, ..Default::default() }),
                        after: vec![card("a", &[]), card("skipped", &[]),
                            card("unavailable", &[]), card("b", &["chorus-g", "b-g"])],
                        ..Default::default()
                    },
                    RundownSegment { id: "next".into(), after: vec![card("reading", &[])], ..Default::default() }
                ],
                ..Default::default()
            }],
            ..Default::default()
        };
        let docs = api::Library::from_model(&lib);
        let mut cue = Cue::new(&lib, docs.clone(), None).unwrap();
        cue.apply(Command::SelectPlaylist { id: "sunday".into() }, 0.).unwrap();
        cue.apply(Command::GoItem { index: 0 }, 1.).unwrap();
        assert_eq!(cue.telemetry(1.).segment.unwrap().next_item_id, "b");
        assert!(cue.apply(Command::GoItem { index: 1 }, 1.1).is_err());
        assert_eq!(cue.show.presentation.id, "a");
        let mut manual = cue.clone();
        manual.apply(Command::Next, 2.).unwrap();
        assert_eq!(manual.show.current().unwrap().id, "chorus-1");
        assert!(!cue.tick_ready(5.1, None, true).is_empty());
        assert_eq!(cue.show.current().unwrap().id, "chorus-1");
        cue.apply(Command::Next, 6.).unwrap();
        assert_eq!(cue.show.current().unwrap().id, "b-0");
        let mut left_alone = cue.clone();
        assert!(!left_alone.tick_ready(10.1, None, true).is_empty());
        assert_eq!(left_alone.show.current().unwrap().id, "a-0", "the timer goes round");
        cue.apply(Command::Next, 7.).unwrap();
        assert_eq!(cue.show.current().unwrap().id, "reading-0", "Space goes on");

        let mut r = renderer::Renderer::for_slide_check(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let report = crate::check::run(&lib, &docs, "sunday", &mut r).unwrap();
        assert_eq!(report.slides, 4); // A, Chorus B, Verse B and the next segment
    }

    #[test]
    fn segment_autoplay_gates_stored_picture_slide_and_imported_intervals() {
        use engine::model::{CardTiming, Completion, CompletionTarget, MediaPlayback, Rundown, RundownSegment, SegmentMedia};
        let card = |id: &str, kind| Item {
            id: id.into(), operator_note: String::new(), plan: Default::default(), kind,
        };
        let deck = |id: &str, timing| card(id, PlaylistItem::Presentation {
            name: id.into(), presentation_id: Some("news".into()), path: String::new(),
            arrangement: None, group_order: vec![], background_path: None, display_preset_id: None,
            display_override: None, slide_range: None, timing,
        });
        let mut news = presentation("news", 2);
        news.groups[0].slides[0].completion = Some(Completion { target: CompletionTarget::Next, seconds: 1. });
        let mut lib = Library {
            presentations: vec![news],
            rundowns: vec![Rundown {
                id: "service".into(),
                segments: vec![RundownSegment {
                    id: "announcements".into(),
                    after: vec![
                        card("picture", PlaylistItem::Media {
                            name: "Welcome".into(), path: "welcome.jpg".into(), standalone: true,
                            playback: Some(MediaPlayback {
                                on_end: MediaEnd::Next, image_seconds: Some(5), ..Default::default()
                            }), display_preset_id: None, display_override: None,
                        }),
                        deck("slides", Some(CardTiming { on_end: MediaEnd::Loop, seconds: 3 })),
                        deck("imported", None),
                    ],
                    ..Default::default()
                }], ..Default::default()
            }], ..Default::default()
        };
        for advance in [None, Some(false), Some(true)] {
            lib.rundowns[0].segments[0].media = advance.map(|v| SegmentMedia {
                advance: Some(v), seconds: 8, ..Default::default()
            });
            let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
            cue.apply(Command::SelectPlaylist { id: "service".into() }, 0.).unwrap();
            for (id, start, seconds) in [("picture", 1., 5.), ("slides", 30., 3.), ("imported", 60., 8.)] {
                cue.apply(Command::GoItemId { id: id.into() }, start).unwrap();
                cue.tick_ready(start, None, true);
                assert_eq!(cue.advance_at(), (advance == Some(true)).then_some(start + seconds), "{id}");
                if advance != Some(true) {
                    assert!(cue.tick_ready(start + 20., None, true).is_empty());
                    assert_eq!(cue.item_id.as_deref(), Some(id));
                    assert_eq!(cue.show.index, 0);
                }
            }
            if advance == Some(true) {
                cue.apply(Command::GoItemId { id: "slides".into() }, 80.).unwrap();
                cue.tick(80., None);
                cue.tick(83., None);
                assert_eq!(cue.show.index, 1);
                assert_eq!(cue.advance_at(), Some(86.));

                // The loop must not silently start the service's next segment.
                let mut edited = lib.clone();
                let segments = &mut edited.rundowns[0].segments;
                let slides = segments[0].after.remove(1);
                segments.push(RundownSegment { id: "closing".into(), after: vec![slides], ..Default::default() });
                cue.set_docs(api::Library::from_model(&edited));
                cue.rundown_edited();
                assert_eq!(cue.advance_at(), None);
                assert!(!cue.telemetry(85.).segment.unwrap().repeating_card);
                assert!(cue.tick(87., None).is_empty());
                assert_eq!(cue.show.index, 1);
                assert_eq!(cue.show.segment.as_ref().unwrap().id, "announcements");
                cue.apply(Command::GoItemId { id: "slides".into() }, 88.).unwrap();
                assert_eq!(cue.show.segment.as_ref().unwrap().id, "closing");
                assert_eq!(cue.show.index, 0);
            }
        }
    }

    #[test]
    fn service_adjustments_are_guarded_reversible_and_do_not_move_the_picture() {
        use api::pb::{RunChange, SegmentControl, segment_control::Action as Control};
        use engine::model::{Rundown, RundownSegment, SegmentMedia};
        let card = |name: &str| Item {
            id: name.into(), operator_note: String::new(), plan: Default::default(),
            kind: PlaylistItem::Media {
                name: name.into(), path: name.into(), standalone: true, playback: None,
                display_preset_id: None, display_override: None,
            },
        };
        let lib = Library {
            rundowns: vec![Rundown {
                id: "service".into(),
                segments: vec![
                    RundownSegment {
                        id: "intro".into(),
                        media: Some(SegmentMedia { advance: Some(true), seconds: 10, ..Default::default() }),
                        after: vec![card("a.png"), card("video.mov"), card("b.png")],
                        ..Default::default()
                    },
                    RundownSegment { id: "skipped".into(), after: vec![card("c.png"), card("d.png")], ..Default::default() },
                    RundownSegment { id: "close".into(), after: vec![card("e.png")], ..Default::default() },
                ], ..Default::default()
            }],
            ..Default::default()
        };
        let mut docs = api::Library::from_model(&lib);
        let rev = docs.rundown("service").unwrap().revision;
        let mut cue = Cue::new(&lib, docs.clone(), None).unwrap();
        cue.apply(Command::SelectPlaylist { id: "service".into() }, 0.).unwrap();
        cue.apply(Command::Next, 1.).unwrap();
        cue.tick(1., None);
        let change = |action: Control, ids: &[&str], prior, estimate| Command::SegmentControl(SegmentControl {
            rundown_id: "service".into(), segment_id: "intro".into(), started: Some(1.),
            action: action as i32, rundown_revision: Some(rev),
            run_change: Some(RunChange {
                item_id: "a.png".into(), item_started: Some(1.), run: 1,
                expected_seconds: prior, estimated_seconds: estimate, from_position: None,
                item_ids: ids.iter().map(|s| s.to_string()).collect(),
            }),
        });
        let estimate = change(Control::ChangeEstimate, &[], None, Some(915));
        let skip = |ids: &[&str]| change(Control::SkipItems, ids, None, None);
        assert!(cue.apply(estimate.clone(), 2.).unwrap().is_empty());
        assert_eq!(cue.telemetry(2.).segment.unwrap().estimated_seconds, Some(915));
        assert!(cue.apply(estimate.clone(), 2.).is_err());
        assert!(cue.apply(change(Control::ChangeEstimate, &[], Some(915), None), 3.).is_ok());
        assert_eq!(cue.telemetry(3.).segment.unwrap().estimated_seconds, None);
        assert!(cue.apply(skip(&["video.mov", "a.png"]), 3.).is_err());
        assert!(cue.apply(skip(&["video.mov", "deleted"]), 3.).is_err());
        assert!(cue.progress().unwrap().1.skipped.is_empty());
        cue.apply(skip(&["video.mov"]), 3.).unwrap();
        assert_eq!(cue.telemetry(3.).segment.unwrap().next_item_id, "b.png");
        cue.refresh_stage_next(3.);
        let preview = cue.telemetry(3.).cue_preview.unwrap();
        cue.apply(change(Control::RestoreItems, &["video.mov"], None, None), 4.).unwrap();
        assert!(cue.apply(Command::AtRundown {
            expected: api::pb::RundownTarget { rundown_id: "service".into(), revision: preview.revision, run: cue.run,
                from_position: Some(preview.position), ..Default::default() },
            action: Box::new(Command::Next),
        }, 4.).is_err());
        assert_eq!(cue.item_id.as_deref(), Some("a.png"));
        assert_eq!(cue.telemetry(4.).segment.unwrap().next_item_id, "video.mov");
        cue.apply(skip(&["video.mov", "c.png", "d.png"]), 4.).unwrap();
        assert_eq!(cue.advance_at(), Some(11.));
        assert_eq!(cue.progress().unwrap().1.done, ["a.png"]);
        assert!(docs.set_progress("service", &cue.progress().unwrap().1));
        let mut reconnect = Cue::new(&lib, docs, None).unwrap();
        reconnect.apply(Command::SelectPlaylist { id: "service".into() }, 5.).unwrap();
        reconnect.apply(Command::Next, 6.).unwrap();
        assert_eq!(reconnect.item_id.as_deref(), Some("b.png"));
        cue.tick(11., None);
        assert_eq!(cue.item_id.as_deref(), Some("b.png"));
        assert!(cue.apply(estimate, 12.).is_err());
        cue.apply(Command::Next, 13.).unwrap();
        assert_eq!(cue.item_id.as_deref(), Some("e.png"));
        cue.apply(Command::Previous, 14.).unwrap();
        assert_eq!(cue.item_id.as_deref(), Some("b.png"));
        cue.apply(Command::GoItemId { id: "c.png".into() }, 15.).unwrap();
        assert_eq!(cue.progress().unwrap().1.skipped, ["video.mov", "d.png"]);
        cue.apply(Command::StartOver, 16.).unwrap();
        assert!(cue.progress().unwrap().1.skipped.is_empty());
        assert!(cue.apply(skip(&["video.mov"]), 17.).is_err());
    }

    #[test]
    fn native_segment_sequences_cards_and_slides_without_crossing_into_the_next_segment() {
        use api::pb::{SegmentControl, segment_control::Action as Control};
        use engine::model::{CardTiming, MediaPlayback, Rundown, RundownSegment, SegmentMedia};
        let card = |id: &str, kind| Item {
            id: id.into(), operator_note: String::new(), plan: Default::default(), kind,
        };
        let picture = |id: &str, playback| card(id, PlaylistItem::Media {
            name: id.into(), path: format!("{id}.png"), standalone: true, playback, display_preset_id: None, display_override: None,
        });
        let mut deck = presentation("news", 2);
        deck.groups[0].slides[1].actions.push(Action::Clear { target: "all".into() });
        let lib = Library {
            presentations: vec![deck],
            rundowns: vec![Rundown {
                id: "service".into(),
                segments: vec![
                    RundownSegment {
                        id: "opening".into(),
                        media: Some(SegmentMedia {
                            advance: Some(true), seconds: 10, repeat: true,
                            music_tracks: vec!["music.wav".into()], ..Default::default()
                        }),
                        after: vec![
                            picture("ten", None),
                            card("note", PlaylistItem::StageNote { text: "Welcome".into() }),
                            card("deck", PlaylistItem::Presentation {
                                name: "Announcements".into(), presentation_id: Some("news".into()),
                                path: String::new(), arrangement: None, group_order: vec![],
                                background_path: None, display_preset_id: None, display_override: None,
                                slide_range: None, timing: Some(CardTiming { on_end: MediaEnd::Next, seconds: 3 }),
                            }),
                            picture("hold", Some(MediaPlayback { on_end: MediaEnd::Hold, ..Default::default() })),
                            card("movie", PlaylistItem::Media {
                                name: "Video".into(), path: "clip.mov".into(), standalone: true, display_preset_id: None, display_override: None, playback: None,
                            }),
                            picture("five", Some(MediaPlayback {
                                on_end: MediaEnd::Next, image_seconds: Some(5), ..Default::default()
                            })),
                        ],
                        ..Default::default()
                    },
                    RundownSegment {
                        id: "closing".into(),
                        media: Some(SegmentMedia { advance: Some(true), seconds: 3, ..Default::default() }),
                        after: vec![picture("end", None)], ..Default::default()
                    },
                    RundownSegment { id: "after".into(), after: vec![picture("off", None)], ..Default::default() },
                ], ..Default::default()
            }],
            ..Default::default()
        };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        let go = |id: &str| Command::GoItemId { id: id.into() };
        let control = |action: Control| Command::SegmentControl(SegmentControl {
            rundown_id: "service".into(), segment_id: "opening".into(),
            started: Some(1.), action: action as i32, ..Default::default()
        });
        cue.apply(Command::SelectPlaylist { id: "service".into() }, 0.).unwrap();
        cue.apply(go("ten"), 1.).unwrap();
        // The ten seconds start at the first decoded picture, even if paused while opening.
        assert!(cue.tick_ready(2., None, false).is_empty());
        cue.apply(control(Control::PauseAdvance), 3.).unwrap();
        assert!(cue.tick_ready(15., None, false).is_empty());
        assert!(cue.tick_ready(16., None, true).is_empty());
        assert_eq!(cue.telemetry(22.).segment.unwrap().seconds_left, Some(10));
        cue.apply(control(Control::ResumeAdvance), 24.).unwrap();
        assert_eq!(cue.advance_at(), Some(34.));
        cue.tick(34., None);
        assert_eq!(cue.item_id.as_deref(), Some("deck"));
        assert_eq!(cue.advance_at(), Some(37.));
        cue.tick(37., None);
        assert_eq!(cue.show.index, 1);
        assert_eq!(cue.show.audio.as_deref(), Some("music.wav"));
        cue.tick(40., None);
        assert_eq!(cue.item_id.as_deref(), Some("hold"));
        assert!(cue.tick(120., None).is_empty());
        cue.apply(Command::Next, 121.).unwrap();
        assert_eq!(cue.item_id.as_deref(), Some("movie"));
        assert!(cue.tick(149., None).is_empty());
        assert!(cue.tick(150., Some(f64::INFINITY)).is_empty());
        cue.tick(152., Some(152.));
        assert_eq!(cue.item_id.as_deref(), Some("five"));
        assert_eq!(cue.advance_at(), Some(157.));
        cue.refresh_stage_next(152.);
        assert_eq!(cue.show.next_title, "ten", "Stage follows the repeat within this segment");
        cue.tick(157., None);
        assert_eq!(cue.item_id.as_deref(), Some("ten"));
        assert_eq!(cue.telemetry(157.).segment.unwrap().started, 1.);
        cue.apply(Command::StartOver, 158.).unwrap();
        assert_eq!(cue.advance_at(), None);
        cue.apply(go("ten"), 159.).unwrap();
        assert_eq!(cue.telemetry(159.).segment.unwrap().started, 159.);
        assert!(cue.apply(control(Control::StopMusic), 160.).is_err());
        cue.apply(go("end"), 161.).unwrap();
        assert!(cue.show.audio.is_none());
        assert!(cue.tick(170., None).is_empty());
        assert_eq!(cue.item_id.as_deref(), Some("end"));
        cue.apply(Command::Next, 171.).unwrap();
        assert_eq!(cue.item_id.as_deref(), Some("off"));
    }

    #[test]
    fn exact_slide_insert_keeps_one_deck_and_steps_across_media_in_both_directions() {
        use api::pb;
        use engine::model::{Rundown, RundownSegment};
        let deck = |id: &str, slide_range| Item {
            id: id.into(), operator_note: String::new(), plan: Default::default(),
            kind: PlaylistItem::Presentation {
                name: "Sermon".into(), presentation_id: Some("sermon".into()), path: String::new(),
                arrangement: None, group_order: Vec::new(), background_path: None,
                display_preset_id: None, display_override: None, slide_range, timing: None,
            },
        };
        let media = Item {
            id: "attachment".into(), operator_note: String::new(), plan: Default::default(),
            kind: PlaylistItem::Media { name: "Clip".into(), path: "clip.mp4".into(), standalone: true, display_preset_id: None, display_override: None, playback: None },
        };
        let mut lib = Library {
            presentations: vec![presentation("sermon", 4)],
            rundowns: vec![Rundown { id: "service".into(), segments: vec![RundownSegment {
                id: "section".into(), after: vec![deck("deck", None)], ..Default::default()
            }], ..Default::default() }],
            ..Default::default()
        };
        let docs = api::Library::from_model(&lib);
        let mut cue = Cue::new(&lib, docs.clone(), None).unwrap();
        let mut replacement = docs.rundown_pb(docs.rundown("service").unwrap());
        let cards = vec![deck("deck", Some(SlideRange { last_slide_id: Some("sermon-1".into()), ..Default::default() })),
            media, deck("continuation", Some(SlideRange { first_slide_id: Some("sermon-2".into()), ..Default::default() }))];
        replacement.segments[0].items = cards.iter().map(|it| api::rundown::item(it, false)).collect();
        let edit = pb::EditRundown { id: "service".into(), change: Some(pb::edit_rundown::Change::Replace(replacement)), ..Default::default() };
        cue.apply(Command::SelectPlaylist { id: "service".into() }, 0.0).unwrap();
        cue.apply(Command::GoItem { index: 0 }, 1.0).unwrap();
        cue.apply(Command::Next, 2.0).unwrap();
        assert_eq!(cue.show.current().unwrap().id, "sermon-1");
        assert_eq!(cue.show.len(), 4);
        assert!(cue.changes_live_range(&edit));
        cue.apply(Command::Clear(Layer::Slide), 3.0).unwrap();
        assert!(cue.changes_live_range(&edit), "clearing the picture keeps the active cue");

        // The persisted rundown operates with local data and shared slide IDs only.
        lib.rundowns[0].segments[0].after = cards;
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        cue.apply(Command::SelectPlaylist { id: "service".into() }, 0.0).unwrap();
        cue.apply(Command::GoItem { index: 0 }, 1.0).unwrap();
        assert_eq!(cue.show.current().unwrap().id, "sermon-0");
        cue.apply(Command::Next, 2.0).unwrap();
        assert_eq!(cue.show.current().unwrap().id, "sermon-1");
        cue.apply(Command::Next, 3.0).unwrap();
        assert!(cue.show.presentation.id.starts_with("media-item:"));
        assert!(matches!(&cue.show.current().unwrap().elements[0], Element::Video { path, .. } if path == "clip.mp4"));
        cue.apply(Command::Next, 4.0).unwrap();
        assert_eq!(cue.show.current().unwrap().id, "sermon-2");
        assert_eq!(cue.telemetry(4.0).slide_range.unwrap().first_slide_id.as_deref(), Some("sermon-2"));
        cue.apply(Command::Next, 5.0).unwrap();
        assert_eq!(cue.show.current().unwrap().id, "sermon-3");
        cue.apply(Command::Previous, 6.0).unwrap();
        cue.apply(Command::Previous, 7.0).unwrap();
        assert!(cue.show.presentation.id.starts_with("media-item:"));
        cue.apply(Command::Previous, 8.0).unwrap();
        assert_eq!(cue.show.current().unwrap().id, "sermon-1");
    }

    // Layout v2 (owner, 2026-12-11): Space walks a rundown slide by slide, item by item, segment by
    // segment across template-level and rundown-level items; edits never move the live item; an item
    // removed while on air stays until the operator moves on; Start again from the top.
    #[test]
    fn rundowns_walk_segments_keep_the_live_item_and_start_over() {
        use api::pb;
        use engine::model::{Rundown, RundownSegment, Segment, Template, Timer};
        let item = |id: &str, p: &str| Item {
            id: id.into(),
            operator_note: String::new(),
            plan: Default::default(),
            kind: PlaylistItem::Presentation {
                name: p.into(),
                presentation_id: Some(p.into()),
                path: String::new(),
                arrangement: None,
                group_order: Vec::new(),
                background_path: None,
                display_preset_id: None,
                display_override: None,
                timing: None,
                slide_range: None,
            },
        };
        let lib = Library {
            presentations: ["loop", "a", "b", "c", "d"]
                .iter()
                .map(|p| Presentation { library: "Song".into(), ..presentation(p, 2) })
                .collect(),
            timers: vec![Timer {
                id: "t".into(),
                name: "Khotbah".into(),
                countdown_seconds: Some(1800.0),
                allows_overrun: false,
            }],
            templates: vec![Template {
                id: "t".into(),
                name: "Ibadah Minggu".into(),
                segments: vec![
                    Segment {
                        id: "pre".into(),
                        name: "Pre-service".into(),
                        items: vec![item("t-loop", "loop")],
                        ..Default::default()
                    },
                    Segment {
                        id: "pw".into(),
                        name: "Praise & Worship".into(),
                        ..Default::default()
                    },
                ],
            }],
            rundowns: vec![Rundown {
                id: "r".into(),
                name: "Ibadah Minggu".into(),
                template_id: Some("t".into()),
                segments: vec![
                    RundownSegment {
                        id: "pre".into(),
                        after: vec![item("r-c", "c")],
                        ..Default::default()
                    },
                    RundownSegment {
                        id: "pw".into(),
                        after: vec![item("r-a", "a"), item("r-b", "b")],
                        ..Default::default()
                    },
                ],
                ..Default::default()
            }],
            ..Default::default()
        };
        let mut docs = api::Library::from_model(&lib);
        let mut cue = Cue::new(&lib, docs.clone(), None).unwrap();
        assert_eq!(cue.telemetry(0.).slide, None);
        cue.apply(Command::SelectPlaylist { id: "r".into() }, 0.0)
            .unwrap();
        assert_eq!(cue.live_rundown(), None);
        assert_eq!(cue.telemetry(0.).slide, None);
        let at = |cue: &Cue| {
            let t = cue.telemetry(1.0);
            (
                format!("{}{}", t.presentation_id, t.slide.unwrap_or(9)),
                t.progress.unwrap().item.unwrap_or_default(),
            )
        };
        let mut walked = Vec::new();
        for _ in 0..6 {
            cue.apply(Command::Next, 1.0).unwrap();
            assert_eq!(cue.live_rundown(), Some("r"));
            walked.push(at(&cue).0);
        }
        // the template's loop, the rundown's own item after it, then the next segment
        assert_eq!(walked, ["loop0", "loop1", "c0", "c1", "a0", "a1"]);
        assert_eq!(
            cue.telemetry(1.0).progress.unwrap().done,
            ["t-loop", "r-c", "r-a"]
        );

        // edits on air: an item before the live one in the rundown and in its template
        let edit_rundown =
            |cue: &mut Cue, docs: &mut api::Library, f: &dyn Fn(&mut pb::Rundown)| {
                let e = docs.rundown("r").unwrap();
                let mut r = docs.rundown_pb(e);
                f(&mut r);
                let edit = pb::EditRundown {
                    id: "r".into(),
                    base_revision: r.revision,
                    change: Some(pb::edit_rundown::Change::Replace(r)),
                    ..Default::default()
                };
                docs.apply_rundown(&edit).unwrap();
                cue.set_docs(docs.clone());
                cue.rundown_edited();
            };
        let new = |p: &str| pb::Item {
            kind: Some(pb::item::Kind::Presentation(pb::PresentationItem {
                name: p.into(),
                presentation_id: Some(p.into()),
                ..Default::default()
            })),
            ..Default::default()
        };
        edit_rundown(&mut cue, &mut docs, &|r| {
            r.segments[1].items.insert(0, new("d"))
        });
        let mut t = docs.templates().remove(0);
        t.segments[0].items.insert(0, new("d"));
        docs.apply_template(&pb::EditTemplate {
            id: "t".into(),
            base_revision: t.revision,
            change: Some(pb::edit_template::Change::Replace(t)),
        })
        .unwrap();
        cue.set_docs(docs.clone());
        cue.rundown_edited();
        assert_eq!(
            at(&cue),
            ("a1".into(), "r-a".into()),
            "on air and position unchanged"
        );
        assert_eq!(
            cue.telemetry(1.0).playlist_item,
            Some(4),
            "a moved down by two"
        );
        cue.apply(Command::Next, 2.0).unwrap();
        assert_eq!(
            at(&cue),
            ("b0".into(), "r-b".into()),
            "Next plays what followed a"
        );

        // b removed while on air: it stays until the operator moves on, then the item now at its place
        edit_rundown(&mut cue, &mut docs, &|r| {
            r.segments[1].items.retain(|i| i.id != "r-b");
            r.segments[1].items.push(new("c"));
        });
        assert_eq!(at(&cue).0, "b0", "still on air");
        let mut saved = docs.clone();
        saved.set_progress("r", &cue.progress().unwrap().1);
        let mut reopened = Cue::new(&lib, saved.clone(), None).unwrap();
        reopened.apply(Command::SelectPlaylist { id: "r".into() }, 2.).unwrap();
        for command in [Command::Next, Command::Previous, Command::NextItem, Command::PreviousItem] {
            assert!(reopened.apply(command, 2.).is_err(), "a missing saved ID has no known slot");
        }
        reopened.refresh_stage_next(2.);
        assert!(reopened.show.next_title.is_empty());
        reopened.apply(Command::GoItemId { id: "r-a".into() }, 3.).unwrap();
        assert_eq!(at(&reopened).0, "a0");
        let mut same_run = cue.clone();
        same_run.set_docs(saved);
        same_run.apply(Command::SelectPlaylist { id: "r".into() }, 2.).unwrap();
        same_run.apply(Command::NextItem, 3.).unwrap();
        assert_eq!(at(&same_run).0, "c0", "reselecting the same run keeps the known position");
        cue.refresh_stage_next(2.);
        assert_eq!(cue.show.next_title, "c", "announce the replacement even mid-song");
        cue.apply(Command::Next, 3.0).unwrap();
        assert_eq!(at(&cue).0, "b1", "its slides go on");
        cue.apply(Command::Next, 4.0).unwrap();
        assert_eq!(at(&cue).0, "c0", "then the item that took its place");

        // Start again from the top: position, done marks, timers and stage message; screens stay
        cue.apply(
            Command::StageMessage {
                text: Some("5 menit".into()),
            },
            4.0,
        )
        .unwrap();
        cue.apply(
            Command::Timer {
                name: "Khotbah".into(),
                op: TimerOp::Start,
            },
            4.0,
        )
        .unwrap();
        cue.apply(Command::StartOver, 10.0).unwrap();
        assert_eq!(cue.live_rundown(), None);
        let t = cue.telemetry(20.0);
        assert_eq!(
            (
                t.progress.clone().unwrap(),
                t.stage_message,
                t.timers[0].clone(),
                t.presentation_id
            ),
            (
                Progress {
                    resume: None,
                    item: None,
                    done: vec![],
                    skipped: vec![],
                    run: 2
                },
                None,
                ("Khotbah".into(), 1800.0, false),
                "c".into()
            )
        );
        assert_eq!(cue.advance_at(), None);
        let mut cleared = cue.clone();
        cleared.apply(Command::Clear(Layer::All), 20.1).unwrap();
        cleared.apply(Command::Next, 21.0).unwrap();
        assert_eq!(at(&cleared).0, "d0", "F1 then Space starts the next service");
        cue.apply(Command::Next, 21.0).unwrap();
        let (on, live) = at(&cue);
        assert_eq!(
            (on.as_str(), cue.telemetry(21.0).progress.unwrap().done),
            ("d0", vec![live]),
            "the template's first item"
        );
    }

    // Plan edits the playlist during a service: an item added before the live one must not change
    // what Next plays (the core keeps the live item by its index).
    #[test]
    fn playlist_edits_keep_the_live_item() {
        use api::pb::{self, playlist_op::Op};
        let item = |id: &str| PlaylistItem::Presentation {
            name: id.into(),
            presentation_id: Some(id.into()),
            path: String::new(),
            arrangement: None,
            group_order: Vec::new(),
            background_path: None,
            display_preset_id: None,
            display_override: None,
            timing: None,
            slide_range: None,
        };
        let lib = Library {
            presentations: vec![
                presentation("a", 1),
                presentation("b", 1),
                presentation("c", 1),
            ],
            playlists: vec![PlaylistNode {
                id: "service".into(),
                name: "Service".into(),
                children: vec![],
                items: vec![item("a"), item("b"), item("c")],
            }],
            ..Default::default()
        };
        let mut docs = api::Library::from_model(&lib);
        let mut cue = Cue::new(&lib, docs.clone(), None).unwrap();
        cue.apply(
            Command::SelectPlaylist {
                id: "service".into(),
            },
            0.0,
        )
        .unwrap();
        cue.apply(Command::GoItem { index: 1 }, 1.0).unwrap(); // b
        let mut edit = |cue: &mut Cue, revision: u64, op: Op| {
            let e = pb::EditPlaylist {
                id: "service".into(),
                base_revision: revision,
                ops: vec![pb::PlaylistOp { op: Some(op) }],
            };
            docs.apply_playlist(&e).unwrap();
            cue.playlist_edited(&e.id, &e.ops);
            cue.set_docs(docs.clone());
        };
        let header = pb::PlaylistItem {
            kind: Some(pb::playlist_item::Kind::Header("Firman".into())),
            ..Default::default()
        };
        edit(
            &mut cue,
            1,
            Op::Insert(pb::ItemInsert {
                index: 0,
                item: Some(header.clone()),
            }),
        );
        assert_eq!(
            cue.telemetry(2.0).playlist_item,
            Some(2),
            "b moved down one"
        );
        edit(&mut cue, 2, Op::Move(pb::ItemMove { from: 3, to: 0 })); // c to the top
        assert_eq!(cue.telemetry(2.0).playlist_item, Some(3));
        edit(&mut cue, 3, Op::Remove(1)); // the header
        assert_eq!(cue.telemetry(2.0).playlist_item, Some(2));
        edit(
            &mut cue,
            4,
            Op::Set(pb::ItemInsert {
                index: 0,
                item: Some(header),
            }),
        );
        assert_eq!(cue.telemetry(2.0).playlist_item, Some(2));
        // now a header, a, b: the item before b is a
        cue.apply(Command::Previous, 3.0).unwrap();
        assert_eq!(
            cue.show.presentation.id, "a",
            "previous goes to the item before b in the new order"
        );
    }

    // The operator's next/previous during a service: a wrong step puts the wrong lyrics on screen.
    #[test]
    fn next_and_previous_cross_playlist_items_and_clears() {
        let item = |id: &str| PlaylistItem::Presentation {
            name: id.into(),
            presentation_id: Some(id.into()),
            path: String::new(),
            arrangement: None,
            group_order: Vec::new(),
            background_path: None,
            display_preset_id: None,
            display_override: None,
            timing: None,
            slide_range: None,
        };
        let lib = Library {
            presentations: vec![presentation("a", 2), presentation("b", 3)],
            playlists: vec![PlaylistNode {
                id: "service".into(),
                name: "Service".into(),
                children: vec![],
                items: vec![
                    item("a"),
                    PlaylistItem::Header {
                        name: "Sermon".into(),
                    },
                    PlaylistItem::StageNote {
                        text: "Jangan lupa doa syafaat".into(),
                    },
                    item("b"),
                ],
            }],
            ..Default::default()
        };
        let mut cue = Cue::new(
            &lib,
            api::Library::from_model(&lib),
            Some(&lib.presentations[0].id),
        )
        .unwrap();
        let live = |c: &Cue| (c.show.presentation.id.clone(), c.telemetry(100.0).slide);
        cue.apply(
            Command::SelectPlaylist {
                id: "service".into(),
            },
            0.0,
        )
        .unwrap();
        cue.apply(Command::GoItem { index: 0 }, 1.0).unwrap();
        cue.apply(Command::Next, 2.0).unwrap();
        assert_eq!(live(&cue), ("a".into(), Some(1)));
        cue.apply(Command::Next, 3.0).unwrap(); // past a's last slide, over the header, into b
        assert_eq!(live(&cue), ("b".into(), Some(0)));
        cue.apply(Command::Previous, 4.0).unwrap(); // back to a's last slide
        assert_eq!(live(&cue), ("a".into(), Some(1)));
        cue.apply(Command::Clear(Layer::Slide), 5.0).unwrap();
        assert_eq!(live(&cue), ("a".into(), None));
        cue.apply(Command::Next, 6.0).unwrap(); // after a clear, next shows the slide again first
        assert_eq!(live(&cue), ("a".into(), Some(1)));
        assert!(
            cue.apply(
                Command::GoSlide {
                    presentation_id: "b".into(),
                    index: 9,
                    item: None
                },
                7.0
            )
            .is_err()
        );
        assert_eq!(
            live(&cue),
            ("a".into(), Some(1)),
            "a rejected command changes nothing"
        );
    }

    // Screens edits a look while the show runs: the look on air changes at once (its backdrop
    // reaches the next frame), Undo after a clear brings back the edited look, and a look with its
    // own background puts it on only when no background is on air.
    #[test]
    fn an_edited_look_is_on_air_at_once() {
        use engine::model::{Look, TextBackdrop};
        let look = |n: &str| Look {
            id: n.into(),
            name: n.into(),
            ..Default::default()
        };
        let lib = Library {
            presentations: vec![presentation("a", 3)],
            looks: vec![look("Lirik"), look("Natal")],
            ..Default::default()
        };
        // Identify is refused while anything is on air; a core started without a presentation has nothing
        let idle = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        assert!(!idle.show.anything_on_air(0.));
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), Some("a")).unwrap();
        assert!(cue.show.anything_on_air(0.));
        cue.apply(
            Command::SetLook {
                name: "Lirik".into(),
            },
            1.0,
        )
        .unwrap();
        let lirik = Look {
            text_backdrop: TextBackdrop::Soften,
            ..look("Lirik")
        };
        assert!(cue.edit_look(lirik));
        assert!(!cue.edit_look(look("Gone")));
        let backdrop = |c: &Cue| c.show.look.as_deref().map(|l| l.text_backdrop);
        assert_eq!(backdrop(&cue), Some(TextBackdrop::Soften));
        cue.apply(Command::Clear(Layer::All), 2.0).unwrap();
        cue.apply(Command::Undo, 3.0).unwrap();
        assert_eq!(backdrop(&cue), Some(TextBackdrop::Soften));
        assert!(cue.edit_look(Look {
            background: Some("latar:laut-tenang".into()),
            ..look("Natal")
        }));
        cue.show.set_background(Some("loop.mp4".into()));
        cue.apply(
            Command::SetLook {
                name: "Natal".into(),
            },
            4.0,
        )
        .unwrap();
        assert_eq!(
            cue.show.background(),
            Some("loop.mp4"),
            "a video on air stays"
        );
        cue.apply(Command::Clear(Layer::Background), 5.0).unwrap();
        cue.apply(
            Command::SetLook {
                name: "Lirik".into(),
            },
            6.0,
        )
        .unwrap();
        cue.apply(
            Command::SetLook {
                name: "Natal".into(),
            },
            7.0,
        )
        .unwrap();
        assert_eq!(cue.show.background(), Some("latar:laut-tenang"));
    }

    #[test]
    fn repeated_look_edits_release_the_previous_version() {
        let lib = Library {
            presentations: vec![presentation("a", 1)],
            looks: vec![engine::model::Look {
                id: "lyrics".into(),
                name: "Lirik".into(),
                ..Default::default()
            }],
            ..Default::default()
        };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), Some("a")).unwrap();
        for _ in 0..128 {
            let current = cue.show.look.as_ref().unwrap();
            let previous = Arc::downgrade(current);
            let edited = current.as_ref().clone();
            assert!(cue.edit_look(edited));
            assert!(previous.upgrade().is_none());
        }
    }

    // A ProPresenter import or a restored backup while a song is on air: the song, its slide and its
    // look stay until the operator moves on; Next within it still works; the next item comes from
    // the new library.
    #[test]
    fn a_new_library_keeps_what_is_on_air() {
        use engine::model::Look;
        let look = |n: &str| Look {
            id: n.into(),
            name: n.into(),
            ..Default::default()
        };
        let old = Library {
            presentations: vec![presentation("a", 3)],
            looks: vec![look("Lirik")],
            ..Default::default()
        };
        let mut cue = Cue::new(&old, api::Library::from_model(&old), Some("a")).unwrap();
        cue.apply(Command::Next, 1.0).unwrap();
        let mut b = presentation("b", 2);
        b.name = "New".into();
        let mut renamed = presentation("a", 1); // the import has another version of the song on air
        renamed.name = "A again".into();
        let new = Library {
            presentations: vec![renamed, b],
            looks: vec![look("Ayat"), look("Lirik")],
            ..Default::default()
        };
        let old_catalog = Arc::downgrade(&cue.lib);
        let old_look = Arc::downgrade(cue.show.look.as_ref().unwrap());
        cue.rebase(Arc::new(crate::show::stage_part(&new)), api::Library::from_model(&new));
        assert!(old_catalog.upgrade().is_none());
        assert!(old_look.upgrade().is_none());
        let on_air = |c: &Cue| (c.show.presentation.id.clone(), c.show.index, c.show.len());
        assert_eq!(
            on_air(&cue),
            ("a".into(), 1, 3),
            "the old version stays on air"
        );
        assert_eq!(cue.show.look_name().as_deref(), Some("Lirik"));
        assert_eq!(cue.show.look.as_ref().unwrap().id, new.looks[1].id, "its look is the new library's");
        cue.apply(Command::Next, 2.0).unwrap();
        assert_eq!(on_air(&cue), ("a".into(), 2, 3));
        cue.apply(
            Command::GoSlide {
                presentation_id: "b".into(),
                index: 0,
                item: None,
            },
            3.0,
        )
        .unwrap();
        assert_eq!(on_air(&cue), ("b".into(), 0, 2));
    }
}
