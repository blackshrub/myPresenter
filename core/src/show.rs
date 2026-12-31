//! What is live and how each screen shows it: the current slide, the previous one while a transition
//! runs, background media, the audience look, running timers, each stage screen's layout. Slide
//! actions (look, media, timer, stage layout) apply when their slide goes live, as in ProPresenter.

mod carousel;
mod song;
pub use song::song_plan;

use crate::slides::{self, Media};
use engine::model::{
    self, Action, Element as ModelElement, Entrance, Library, Look, Presentation, Screen, Slide,
    StageLayout, StageLink, TextBackdrop,
};
use renderer::{Backdrop, Element, Fill, HAlign, MediaId, Renderer, Style, Transition, VAlign};
use std::collections::{HashMap, VecDeque};
use std::hash::{BuildHasher, Hash, Hasher, RandomState};
use std::sync::{Arc, LazyLock};
use std::sync::atomic::{AtomicU64, Ordering};

/// The church's default slide transition when a document names none (from their settings: 0.3 s).
const DEFAULT_TRANSITION: (Transition, f64) = (Transition::Dissolve, 0.3);
/// Length of a look's quiet text entrance (renderer::Transition::Enter), and how far its text rises,
/// as a share of the screen height (16 px at 1080p).
const ENTRANCE_SECS: f64 = 0.25;
const ENTRANCE_RISE: f32 = 0.015;
/// Fixed deadline for the last glyph, independent of lyric length.
const REVEAL_SECS: f64 = 1.44;
const DRIFT_SECS: f64 = 8.;

/// A layer the operator can clear.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Layer {
    All,
    Slide,
    Background,
    Props,
    Messages,
    Audio,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum TimerOp {
    Start,
    Stop,
    /// From its full length, running.
    Restart,
    /// To its full length, stopped.
    Reset,
    /// Seconds left, keeping whether it runs.
    Set(f64),
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum StageTimerOp {
    Start(u32),
    Pause,
    Resume,
    End,
}

#[derive(Clone, Copy)]
pub(crate) struct StageTimerUndo {
    run: u64,
    left: f64,
    running: bool,
}

/// A countdown: seconds `left` at `since` while running (since is when it last started), or left
/// as is while stopped.
#[derive(Clone, Debug)]
struct TimerState {
    name: String,
    left: f64,
    since: Option<f64>,
    stop_at_zero: bool,
}

impl TimerState {
    fn stage(left: f64, since: Option<f64>) -> Self {
        Self { name: String::new(), left, since, stop_at_zero: false }
    }

    /// Seconds left and whether the timer is still running, including between commands.
    fn reading(&self, now: f64) -> (f64, bool) {
        let left = self.since.map_or(self.left, |since| self.left - (now - since));
        if self.stop_at_zero && left <= 0. { (0., false) } else { (left, self.since.is_some()) }
    }
}

/// Resolve a cue to its complete audience page in constant time. The index is
/// shared by the held and next frames. Ordinary presentations allocate nothing.
#[derive(Clone, Default)]
struct Reading(Option<Arc<HashMap<String, Arc<Slide>>>>);

impl Reading {
    fn new(doc: &Presentation) -> Self {
        if doc.liturgy_screen_id.is_empty() { return Self::default(); }
        let Ok(pages) = doc.liturgy_pages() else { return Self::default(); };
        let mut index = HashMap::new();
        for (group, page) in doc.groups.iter().zip(pages) {
            let page = Arc::new(page);
            for part in &group.slides {
                index.insert(part.id.clone(), page.clone());
            }
        }
        Self(Some(Arc::new(index)))
    }

    fn for_screen<'a>(&'a self, doc: &Presentation, screen: &Screen, part: &'a Slide) -> &'a Slide {
        if !screen.stage && doc.liturgy_screen_id != screen.id
            && let Some(page) = self.0.as_ref().and_then(|pages| pages.get(&part.id)) {
            return page;
        }
        part
    }
}

/// A PowerPoint phase is sampled from the take clock. There is no scheduled
/// Next command to survive a rewind, a jump or a new card.
struct PowerPointPhase {
    start: f64,
    end: f64,
    effect: Transition,
    bounds: Option<[f32; 4]>,
    // The final image is the original cue, which is also used for seeking.
    image: Option<Slide>,
}

impl PowerPointPhase {
    // PowerPoint stores integer milliseconds. Converting 1.2f32 directly
    // to f64 makes the end fall just after frame 36 at 30 Hz (72 at 60 Hz).
    fn seconds(duration: f32) -> f64 {
        (f64::from(duration) * 1000.).round() / 1000.
    }

    fn sequence(slide: &Slide) -> Option<Arc<[Self]>> {
        if slide.pptx_phases.is_empty() || slide.pptx_phases.len() > 13
            || crate::import::pptx_page(slide).is_none() {
            return None;
        }
        let mut elapsed = 0.;
        let mut phases = Vec::with_capacity(slide.pptx_phases.len());
        for (i, phase) in slide.pptx_phases.iter().enumerate() {
            let seconds = Self::seconds(phase.transition.duration);
            let start = elapsed + f64::from(phase.delay_ms) / 1000.;
            if !(0.0..=10.0).contains(&seconds) || start > 30.001 {
                return None;
            }
            elapsed = start + seconds;
            phases.push(Self {
                start, end: elapsed, effect: transition(&phase.transition),
                bounds: phase.bounds.filter(|[x,y,w,h]| *x >= 0. && *y >= 0. && *w > 0. && *h > 0.
                    && x+w <= 1.0001 && y+h <= 1.0001),
                image: (i + 1 < slide.pptx_phases.len()).then(|| crate::import::phase_slide(slide, i)),
            });
        }
        Some(phases.into())
    }
}

/// A slide as it was when it was on air, with its document: a transition out of it still runs after
/// the presentation is edited or another one goes live.
#[derive(Clone)]
struct Held {
    reading: Reading,
    presentation: Arc<Presentation>,
    revision: u64,
    layer_revision: u64,
    at: (usize, usize),
    look: Option<Arc<Look>>,
    style_revision: u64,
}

impl Held {
    fn for_screen(&self, screen: &Screen) -> &Slide {
        self.reading.for_screen(&self.presentation, screen, self.slide())
    }

    fn slide(&self) -> &Slide {
        &self.presentation.groups[self.at.0].slides[self.at.1]
    }
}

pub(crate) fn occurrence_at(order: &[(usize, usize)], index: usize) -> u32 {
    let Some(at) = order.get(index) else { return 0; };
    order[..=index].iter().filter(|p| *p == at).count() as u32
}

/// (group, slide) indexes in playing order: `arrangement` (a playlist item's) when the presentation
/// has it, else its selected arrangement, else every group once. References to deleted arrangements
/// fall through, as in ProPresenter.
pub fn playing_order(p: &Presentation, arrangement: Option<&str>, group_order: &[String]) -> Vec<(usize, usize)> {
    let find = |id: &str| p.arrangements.iter().find(|a| a.id == id);
    let indexes = |order: &[String]| {
        order.iter().filter_map(|g| p.groups.iter().position(|x| &x.id == g)).collect::<Vec<_>>()
    };
    let mut groups = indexes(group_order);
    if groups.is_empty() {
        groups = match arrangement.and_then(find).or_else(|| p.selected_arrangement.as_deref().and_then(find)) {
            Some(a) => indexes(&a.groups),
            None => (0..p.groups.len()).collect(),
        };
    }
    groups
        .into_iter()
        .flat_map(|g| (0..p.groups[g].slides.len()).map(move |s| (g, s)))
        .collect()
}

pub fn playing_range(p: &Presentation, arrangement: Option<&str>, groups: &[String], range: Option<&model::SlideRange>) -> Vec<(usize, usize)> {
    let mut order = playing_order(p, arrangement, groups);
    let Some(range) = range else { return order; };
    let id_at = |&(group, slide): &(usize, usize)| p.groups[group].slides[slide].id.as_str();
    if !range.slide_order.is_empty() {
        let rank: std::collections::HashMap<_, _> = range.slide_order.iter().enumerate()
            .map(|(n, id)| (id.as_str(), n)).collect();
        // Keep newly synced pages in their original relative order at the end.
        order.sort_by_key(|at| rank.get(id_at(at)).copied().unwrap_or(usize::MAX));
    }
    let first = match range.first_slide_id.as_deref() {
        Some(id) => order.iter().position(|at| id_at(at) == id),
        None => Some(0),
    };
    let end = match range.last_slide_id.as_deref() {
        Some(id) => order.iter().rposition(|at| id_at(at) == id).map(|last| last + 1),
        None => Some(order.len()),
    };
    let (Some(first), Some(end)) = (first, end) else { return Vec::new(); };
    if first >= end { return Vec::new(); }
    order.truncate(end);
    order.drain(..first);
    order
}

pub use engine::kind::{Kind, kind};

/// The letter of a section, as `jumpLetter` in the operator app.
fn section_letter(name: &str) -> Option<char> {
    let name: String = name.chars().filter(char::is_ascii_alphabetic).collect::<String>().to_ascii_lowercase();
    [("prechorus", 'P'), ("chorus", 'C'), ("reff", 'C'), ("verse", 'V'), ("bridge", 'B'), ("ending", 'E'),
        ("tag", 'T'), ("outro", 'O'), ("refrain", 'R')]
        .into_iter().find(|(start, _)| name.starts_with(start)).map(|(_, letter)| letter)
}

/// A change to the breaks on a live song or scripture card must not replace the
/// projected page. Resolve its new neighbours once, when the save commits.
#[derive(Clone)]
pub(crate) struct SavedPages {
    pub presentation: Arc<Presentation>,
    pub revision: u64,
    pub range: Option<model::SlideRange>,
    pub slide: usize,
    pub previous: Option<usize>,
    pub next: Option<usize>,
}

impl SavedPages {
    fn new(presentation: Arc<Presentation>, revision: u64, range: Option<model::SlideRange>,
        order: &[(usize, usize)], slide: usize) -> Self {
        let enabled = |&i: &usize| {
            let (g, s) = order[i];
            presentation.groups[g].slides[s].enabled
        };
        let previous = (0..slide).rev().find(enabled);
        let next = (slide + 1..order.len()).find(enabled);
        Self { presentation, revision, range, slide, previous, next }
    }
}
use engine::kind::LOOK_DEFAULTS;

/// The owner's look and stage layout per kind (2026-12-11): one word for the kind, its look and its
/// stage layout. Lirik (the singers' current and next lines), Ayat, Pengumuman (announcements and
/// videos: the program picture), Khotbah (decks: current and next slide, clock, sermon timer). They
/// win over what the library does most, where the library has the name; the names after them are
/// the church's before the cutover renames them (engine::cutover). Stage layouts apply on a stage
/// screen that starts on one of them or whose slides chose among them (the singers' Stage Screen);
/// a screen that shows something else (Multiview) keeps its own.
const STAGE_DEFAULTS: [(Kind, &[&str]); 4] = [
    (Kind::Lyrics, &["Lirik"]),
    (Kind::Scripture, &["Ayat", "Lirik"]),
    (Kind::FullPicture, &["Pengumuman", "Full"]),
    (Kind::Presentation, &["Khotbah", "Slide"]),
];

/// The automatic look and stage layout per kind: what the library's slides of that kind switch to
/// most often (among those that switch at all), as api::scripture::house_start does for typed
/// scripture; this computer's settings can override each.
#[derive(Clone, Debug, Default)]
pub struct AutoRules {
    pub on: bool,
    /// kind -> index in the library's looks (an index, so a renamed look keeps its rules)
    looks: std::collections::BTreeMap<Kind, usize>,
    /// (stage screen id, kind) -> layout name
    stage: std::collections::BTreeMap<(String, Kind), String>,
}

impl AutoRules {
    /// Learned from `lib`; on.
    pub fn learn(lib: &Library) -> Self {
        use std::collections::BTreeMap;
        let mut looks: BTreeMap<(Kind, usize), usize> = BTreeMap::new();
        let mut stage: BTreeMap<(String, Kind, &str), usize> = BTreeMap::new();
        for p in &lib.presentations {
            for s in p.groups.iter().flat_map(|g| g.slides.iter()) {
                let Some(k) = kind(p, s) else { continue };
                let look = s.actions.iter().find_map(|a| match a {
                    Action::AudienceLook { name } => lib.looks.iter().position(|l| &l.name == name),
                    _ => None,
                });
                if let Some(i) = look {
                    // a deck's look is the full picture's (owner)
                    let lk = if k == Kind::Presentation {
                        Kind::FullPicture
                    } else {
                        k
                    };
                    *looks.entry((lk, i)).or_default() += 1;
                }
                for a in &s.actions {
                    if let Action::StageLayout { screen_id, name } = a
                        && lib.screens.iter().any(|x| x.stage && &x.id == screen_id)
                        && lib.stage_layouts.iter().any(|l| &l.name == name)
                    {
                        *stage.entry((screen_id.clone(), k, name)).or_default() += 1;
                    }
                }
            }
        }
        let mut rules = AutoRules {
            on: true,
            ..Default::default()
        };
        for ((k, i), n) in &looks {
            if rules.looks.get(k).is_none_or(|j| looks[&(*k, *j)] < *n) {
                rules.looks.insert(*k, *i);
            }
        }
        for ((screen, k, name), n) in &stage {
            let key = (screen.clone(), *k);
            if rules
                .stage
                .get(&key)
                .is_none_or(|l| stage[&(screen.clone(), *k, l.as_str())] < *n)
            {
                rules.stage.insert(key, name.to_string());
            }
        }
        for (k, name) in LOOK_DEFAULTS {
            if let Some(i) = lib.looks.iter().position(|l| l.name == name) {
                rules.looks.insert(k, i);
            }
        }
        let owners: Vec<&str> = STAGE_DEFAULTS
            .iter()
            .flat_map(|d| d.1.iter().copied())
            .collect();
        // the screens that start on one of these layouts, or whose slides chose among them (after the
        // cutover no slide carries a stage action, so the start layout is what is left)
        let starts = lib
            .screens
            .iter()
            .filter(|s| {
                s.stage
                    && (s.stage_layout.is_none() && crate::presets::default_stage(lib) || s.stage_layout
                        .as_deref()
                        .is_some_and(|l| owners.contains(&l)))
            })
            .map(|s| s.id.clone());
        let screens: std::collections::BTreeSet<String> = rules
            .stage
            .iter()
            .filter(|(_, l)| owners.contains(&l.as_str()))
            .map(|((s, _), _)| s.clone())
            .chain(starts)
            .collect();
        for screen in screens {
            for (k, names) in STAGE_DEFAULTS {
                if let Some(name) = names
                    .iter()
                    .find(|n| lib.stage_layouts.iter().any(|l| l.name == **n))
                {
                    rules.stage.insert((screen.clone(), k), (*name).to_owned());
                }
            }
        }
        rules
    }

    /// This computer's choices over the learned ones (names that do not exist are ignored).
    /// `looks` and `stages` are the library's look and stage layout names now (Show::look_names,
    /// Show::stage_names): a name renamed while the show runs still counts.
    pub fn with(mut self, s: &crate::settings::Auto, looks: &[String], stages: &[String]) -> Self {
        self.on = s.on;
        for (k, name) in &s.looks {
            if let Some(i) = looks.iter().position(|l| l == name) {
                self.looks.insert(*k, i);
            }
        }
        for (screen, by_kind) in &s.stage_layouts {
            for (k, name) in by_kind {
                if stages.contains(name) {
                    self.stage.insert((screen.clone(), *k), name.clone());
                }
            }
        }
        self
    }

    /// A stage layout renamed while the show runs.
    pub fn rename_stage_layout(&mut self, from: &str, to: &str) {
        for name in self.stage.values_mut().filter(|n| *n == from) {
            *name = to.to_owned();
        }
    }

    /// The look (index in the library) and the stage layouts per screen for `kind`.
    pub fn look(&self, kind: Kind) -> Option<usize> {
        let deck = (kind == Kind::Presentation).then_some(Kind::FullPicture);
        self.looks
            .get(&kind)
            .or_else(|| deck.and_then(|k| self.looks.get(&k)))
            .copied()
    }

    /// Every look choice (kind, index in the library's looks), and every stage layout choice
    /// (stage screen id, kind, layout name): what Settings shows as the library's own.
    pub fn look_choices(&self) -> impl Iterator<Item = (Kind, usize)> + '_ {
        self.looks.iter().map(|(k, i)| (*k, *i))
    }

    pub fn stage_choices(&self) -> impl Iterator<Item = (&str, Kind, &str)> {
        self.stage
            .iter()
            .map(|((screen, k), name)| (screen.as_str(), *k, name.as_str()))
    }

    pub fn stage_layouts(&self, kind: Kind) -> impl Iterator<Item = (&str, &str)> {
        self.stage
            .iter()
            .filter(move |((_, k), _)| *k == kind)
            .map(|((screen, _), name)| (screen.as_str(), name.as_str()))
    }
}

#[derive(Clone)]
struct StageSelection {
    screen: String,
    layout: Option<String>,
    automatic: bool,
    manual: bool,
    pending: bool,
}

#[derive(Clone, PartialEq)]
struct MediaLayer {
    path: String,
    from_song_slide: bool,
}

#[derive(Default)]
struct ScreenBackground<'a> {
    media: Option<&'a str>,
    color: Option<[f32; 4]>,
    song: Option<&'a str>,
}

/// The backgrounds that a clear took off a card. After Clear all its next take puts them back.
#[derive(Clone)]
struct ClearedBackground {
    presentation: String,
    media: Option<MediaLayer>,
    /// The card's own background or the song's scene was on.
    item: bool,
    /// The segment's background was on.
    segment: bool,
}

/// A Live undo step owns only the layers its command can change. Other
/// commands (such as taking a speaker's name live) don't enter this history.
#[derive(Clone)]
pub(crate) enum LayerChange {
    Snapshot,
    Clear(Layer),
    ShowBackground,
    Look,
    Preset,
    Timer(String),
}

/// The layers an operator clears or changes in one step, as they were before (for Undo).
#[derive(Clone)]
pub struct Layers {
    change: LayerChange,
    applied_background: Option<MediaLayer>,
    stage: Vec<StageSelection>,
    /// presentation id and slide index while the slide layer was not cleared
    on_air: Option<(String, usize)>,
    stage_cleared: bool,
    look: Option<Arc<Look>>,
    /// (chosen automatically, picked by the operator)
    look_choice: (bool, bool),
    card_style_epoch: u64,
    pending_look: bool,
    background: Option<MediaLayer>,
    item_background: (u64, bool),
    /// Take number and F3 state of the picture still on screen while that take loads.
    held_background: Option<(u64, bool)>,
    cleared_background: Option<ClearedBackground>,
    hidden_background: Option<ClearedBackground>,
    timers: Vec<TimerState>,
    stage_message: Option<String>,
    audio: Option<String>,
    segment: Option<crate::segment::LiveSegment>,
    props: Vec<Arc<Presentation>>,
    graphic: Option<(api::pb::LiveGraphic, f64)>,
}

impl Layers {
    pub(crate) fn applied(&mut self, show: &Show) {
        self.applied_background = show.background.clone();
    }

    fn clears(&self, layer: Layer) -> bool {
        matches!(self.change, LayerChange::Snapshot | LayerChange::Clear(Layer::All))
            || matches!(self.change, LayerChange::Clear(c) if c == layer)
    }

    fn display(&self) -> bool {
        matches!(self.change, LayerChange::Snapshot | LayerChange::Look | LayerChange::Preset)
    }

    pub(crate) fn rename_stage_layout(&mut self, from: &str, to: &str) {
        for choice in &mut self.stage {
            if choice.layout.as_deref() == Some(from) {
                choice.layout = Some(to.to_owned());
            }
        }
    }

    /// The audio track this undo step would bring back (the emergency checks).
    pub fn audio(&self) -> Option<&str> {
        self.audio.as_deref().filter(|_| self.clears(Layer::Audio))
    }

    /// The look this undo step would bring back.
    pub fn look_name(&self) -> Option<&str> {
        self.look.as_deref().filter(|_| self.display()).map(|l| l.name.as_str())
    }
}

/// What Show::restore put back.
#[derive(Default)]
pub struct Restored {
    pub slide: bool,
    pub look: Option<String>,
    pub background: Option<Option<String>>,
    pub stage_message: Option<Option<String>>,
    pub audio: Option<Option<String>>,
    /// prop name, on air now
    pub props: Vec<(String, bool)>,
    pub stage_layouts: Vec<(String, String)>,
    pub timers: Vec<String>,
}

#[derive(Clone, Debug, PartialEq)]
pub(crate) struct SpeakerVideo {
    pub root: String,
    pub item: String,
    pub duration: Option<u32>,
    pub playing: bool,
}

#[derive(Clone)]
pub struct Show {
    reading: Reading,
    lib: Arc<Library>,
    pub presentation: Arc<Presentation>,
    /// A playlist item's arrangement in force (None: the presentation's selected one).
    arrangement: Option<String>,
    group_order: Vec<String>,
    slide_range: Option<model::SlideRange>,
    /// The live presentation's revision: converted slides are cached by it, so an edit shows at once.
    pub revision: u64,
    order: Vec<(usize, usize)>,
    pub index: usize,
    /// The place in the order this presentation came from at the last take ([`Show::beside`]).
    pub(crate) came_from: Option<usize>,
    /// The slide on air before the current one (from any presentation), while a transition runs.
    previous: Option<Held>,
    /// The show before a slide with a picture: what the audience sees until that picture is ready.
    before: Option<Arc<Show>>,
    /// A screen still shows `before` (see `drawn`).
    waiting: bool,
    stage_next_item: Option<Held>,
    pub(crate) saved_pages: Option<SavedPages>,
    // Effective backgrounds of the simulated Next, including per-output overrides.
    next_backgrounds: Arc<[String]>,
    /// Start over arms the first card while the previous image can remain on air.
    pub(crate) start_pending: bool,
    /// The slide layer was cleared: nothing on air until the next go.
    pub cleared: bool,
    /// F1 blanks the stage (including mirrors). F2 only clears the slide.
    stage_cleared: bool,
    /// The current slide shows on stage screens only (ProPresenter's slide destination "stage
    /// only"); the audience screens keep `audience_hold`, what they showed before it.
    stage_only: bool,
    audience_hold: Option<Held>,
    changed_at: f64,
    /// Counts the slides taken (Cache::shown_take).
    take: u64,
    transition: (Transition, f64),
    pptx: Option<Arc<[PowerPointPhase]>>,
    direct_lyric: bool,
    // Snapshot at the take. Saving a new preset must never replay or retime the current cue.
    animation: Option<Arc<Look>>,
    /// The same choice as saved since that take: see `restyle_column`.
    restyled: Option<Arc<Look>>,
    song_plans: Option<Arc<song::Plans>>,
    song_outputs: Arc<HashMap<String, song::Output>>,
    pub look: Option<Arc<Look>>,
    background: Option<MediaLayer>,
    item_background: Option<String>,
    item_background_hidden: bool,
    item_background_epoch: u64,
    cleared_background: Option<ClearedBackground>,
    /// What F3 took off this card, for [`Show::show_background`].
    hidden_background: Option<ClearedBackground>,
    item_preset: Option<String>,
    item_display: Option<(Arc<Look>, Option<Arc<StageLayout>>)>,
    /// The card on air follows its preset with a background or movement of its own.
    item_own: Option<Arc<model::CardDisplay>>,
    /// The preset such a card is on, and the two together as `look` has them.
    followed: Option<(Arc<Look>, Arc<Look>)>,
    plain_look: Option<Arc<Look>>,
    output_fades: HashMap<String, (f32, bool, f64)>,
    /// Standby is on, and the clock second its dip to black started.
    standby: (bool, f64),
    /// Standby ends when the picture or video of the slide on air is ready.
    standby_leaves: bool,
    /// The library picture standby shows (Settings.standby_picture); None: black.
    pub standby_picture: Option<String>,
    timers: Vec<TimerState>,
    stage_timer: Option<TimerState>,
    stage_timer_run: u64,
    // The assigned duration is latched on entry. None denotes a manual timer.
    stage_timer_budget: Option<u32>,
    suspended_stage_timers: Arc<HashMap<(String, String), (u32, StageTimerUndo)>>,
    /// Text shown by stage layouts' stage message elements.
    pub stage_message: Option<String>,
    /// The audio track on air (a file from an audio playlist); video sound follows its video.
    pub audio: Option<String>,
    pub(crate) segment: Option<crate::segment::LiveSegment>,
    /// stage screen id -> layout name
    stage: HashMap<String, String>,
    /// Props on air, in the order they were triggered.
    pub(crate) props: Vec<Arc<Presentation>>,
    graphic: Option<(api::pb::LiveGraphic, f64)>,
    pub(crate) stage_title: Option<String>,
    pub(crate) next_title: String,
    /// The editor's still: ready-made elements keep their own words instead of the rundown's.
    pub(crate) sample_text: bool,
    pub(crate) speaker_video: Option<SpeakerVideo>,
    /// The library's look names now, by index: a look renamed while the show runs keeps its Look.
    look_names: Arc<Vec<String>>,
    /// The library's stage layout names now, by index: renamed while the show runs, same layout.
    stage_names: Arc<Vec<String>>,
    /// The library's looks now, by index: one edited in Screens while the show runs replaces its
    /// entry (Cue::edit_look).
    looks: Arc<Vec<Arc<Look>>>,
    /// The library's stage layouts now, by index: one edited in Screens replaces its entry.
    stage_layouts: Arc<Vec<Arc<StageLayout>>>,
    // Stage text and the audience templates change independently. A stage
    // preview of a slide also carries that slide's own layer ID.
    stage_revision: u64,
    style_revision: u64,
    pub auto: Arc<AutoRules>,
    /// The kind of the last slide that had one: the automatic choice changes only when it does, so
    /// nothing flickers within a song.
    pub kind: Option<Kind>,
    /// Automatic look or a temporary choice in Live.
    pub look_auto: bool,
    look_manual: bool,
    /// The on-air card and the version of its design used at the last take.
    card_style_epoch: u64,
    pending_background: bool,
    replace_pick_on_take: bool,
    /// Stage screens whose layout was chosen by kind, or picked by the operator.
    stage_auto: std::collections::BTreeSet<String>,
    stage_manual: std::collections::BTreeSet<String>,
    replace_stage_on_take: std::collections::BTreeSet<String>,
    /// The screen a stage element shows when the output it names is not on this computer (the
    /// church's Full layout names a deleted one). Empty selects the main audience screen. None disables fallback.
    pub stage_fallback: Option<String>,
}

/// Keep the stage catalog separate from the documents and indexes owned by the API.
pub fn stage_part(lib: &Library) -> Library {
    Library {
        screens: lib.screens.clone(),
        looks: lib.looks.clone(),
        timers: lib.timers.clone(),
        props: lib.props.clone(),
        stage_layouts: lib.stage_layouts.clone(),
        audio_playlists: lib.audio_playlists.clone(),
        media_playlists: lib.media_playlists.clone(),
        messages: lib.messages.clone(),
        backgrounds: lib.backgrounds.clone(),
        ..Default::default()
    }
}

// Layouts can be freed and their addresses reused while renderer caches are still live.
fn next_style_revision() -> u64 {
    static NEXT: AtomicU64 = AtomicU64::new(1);
    NEXT.fetch_add(1, Ordering::Relaxed)
}

fn motion_slot<'a>(look: &'a mut Look, id: &str) -> &'a mut Option<model::TextMotion> {
    let index = look.screens.iter().position(|row| row.screen_id == id).unwrap_or_else(|| {
        look.screens.push(model::ScreenLook { screen_id: id.into(), ..Default::default() });
        look.screens.len() - 1
    });
    &mut look.screens[index].design.get_or_insert_default().motion
}

impl Show {
    pub fn new(lib: &Library, presentation: Arc<Presentation>, revision: u64) -> Self {
        Self::with_auto(Arc::new(stage_part(lib)), presentation, revision, AutoRules::learn(lib))
    }

    pub(crate) fn with_auto(lib: Arc<Library>, presentation: Arc<Presentation>, revision: u64, auto: AutoRules) -> Self {
        let looks: Vec<_> = lib.looks.iter().cloned().map(Arc::new).collect();
        let mut show = Show {
            reading: Reading::new(&presentation),
            lib: lib.clone(),
            order: playing_order(&presentation, None, &[]),
            arrangement: None,
            group_order: Vec::new(),
            slide_range: None,
            stage_next_item: None,
            saved_pages: None,
            next_backgrounds: Arc::default(),
            start_pending: false,
            presentation,
            revision,
            index: 0,
            came_from: None,
            previous: None,
            before: None,
            waiting: false,
            cleared: false,
            stage_cleared: false,
            stage_only: false,
            audience_hold: None,
            changed_at: f64::NEG_INFINITY,
            take: 0,
            transition: DEFAULT_TRANSITION,
            pptx: None,
            direct_lyric: false,
            animation: None,
            restyled: None,
            song_plans: None,
            song_outputs: Arc::default(),
            look: looks.first().cloned(),
            background: None,
            item_background: None,
            item_background_hidden: false,
            cleared_background: None,
            hidden_background: None,
            item_background_epoch: 0,
            item_preset: None,
            item_display: None,
            item_own: None,
            followed: None,
            plain_look: None,
            output_fades: HashMap::new(),
            standby: (false, f64::NEG_INFINITY),
            standby_leaves: false,
            standby_picture: None,
            timers: Vec::new(),
            stage_timer: None,
            stage_timer_run: 0,
            stage_timer_budget: None,
            suspended_stage_timers: Arc::default(),
            stage_message: None,
            audio: None,
            segment: None,
            stage: lib
                .screens
                .iter()
                .filter_map(|s| Some((s.id.clone(), s.stage_layout.clone()?)))
                .collect(),
            props: Vec::new(),
            graphic: None,
            stage_title: None,
            next_title: String::new(),
            sample_text: false,
            speaker_video: None,
            look_names: Arc::new(lib.looks.iter().map(|l| l.name.clone()).collect()),
            stage_names: Arc::new(lib.stage_layouts.iter().map(|l| l.name.clone()).collect()),
            looks: Arc::new(looks),
            stage_layouts: Arc::new(lib.stage_layouts.iter().cloned().map(Arc::new).collect()),
            stage_revision: next_style_revision(),
            style_revision: next_style_revision(),
            auto: Arc::new(auto),
            kind: None,
            look_auto: false,
            look_manual: false,
            card_style_epoch: 0,
            pending_background: false,
            replace_pick_on_take: false,
            stage_auto: Default::default(),
            stage_manual: Default::default(),
            replace_stage_on_take: Default::default(),
            stage_fallback: Some(String::new()),
        };
        show.go(0, 0.0);
        show
    }

    /// A look of the library by its name now.
    fn find_look(&self, name: &str) -> Option<Arc<Look>> {
        self.look_names
            .iter()
            .position(|n| n == name)
            .map(|i| self.looks[i].clone())
    }

    fn name_of(&self, look: &Look) -> String {
        let i = self.looks.iter().position(|l| std::ptr::eq(l.as_ref(), look));
        i.map_or_else(|| look.name.clone(), |i| self.look_names[i].clone())
    }

    /// The library's looks as they are now (Screens may have edited some), with their names now.
    pub fn looks(&self) -> impl Iterator<Item = (&Look, &str)> {
        self.looks
            .iter()
            .map(Arc::as_ref)
            .zip(self.look_names.iter().map(String::as_str))
    }

    /// The look on air and, with automatic presets on, the one of each kind of content.
    pub fn automatic_looks(&self) -> impl Iterator<Item = &Look> {
        let chosen = self.auto.on.then(|| self.auto.look_choices().map(|(_, i)| self.looks[i].as_ref()));
        self.look.as_deref().into_iter().chain(chosen.into_iter().flatten())
    }

    /// A look edited while the show runs: it replaces the look with its id, on air at once when it
    /// is the look on air. False when the library has no such look.
    pub fn edit_look(&mut self, look: Look) -> bool {
        let Some(i) = self.looks.iter().position(|l| l.id == look.id) else {
            return false;
        };
        let picked = self.look.as_ref().is_some_and(|l| Arc::ptr_eq(l, &self.looks[i]));
        let followed = self.shared_look().is_some_and(|l| Arc::ptr_eq(&l, &self.looks[i]));
        let look = Arc::new(look);
        Arc::make_mut(&mut self.looks)[i] = look.clone();
        self.style_revision = next_style_revision();
        if picked {
            self.look = Some(look);
        } else if followed {
            self.look = Some(self.with_own(look));
        }
        self.restyle_column();
        true
    }

    /// The look comes on; its own background goes on air when no background is (F3 clears it).
    fn put_look(&mut self, look: Arc<Look>) {
        if self.background.is_none() {
            self.set_background(look.background.clone());
        }
        self.look = Some(look);
    }

    /// The preset on air, without what a card that follows it chose itself.
    fn shared_look(&self) -> Option<Arc<Look>> {
        match (&self.look, &self.followed) {
            (Some(look), Some((preset, card))) if Arc::ptr_eq(look, card) => Some(preset.clone()),
            (look, _) => look.clone(),
        }
    }

    /// `preset` as the card on air shows it.
    fn with_own(&mut self, preset: Arc<Look>) -> Arc<Look> {
        let Some(own) = &self.item_own else { return preset };
        if let Some((from, card)) = &self.followed && Arc::ptr_eq(from, &preset) { return card.clone(); }
        let card = Arc::new(crate::presets::card::over(&preset, own));
        self.followed = Some((preset, card.clone()));
        card
    }

    /// Clearing the slide leaves the stage layout (next slide, clock, etc.)
    /// on its monitor until Clear All. An idle startup clock is not a cue.
    pub fn stage_after_clear(&self) -> bool {
        self.cleared && !self.stage_cleared && self.current().is_some() && self.lib.screens.iter().any(|s| s.stage)
    }

    /// Include the layers that can outlive their card. Identify, readiness
    /// and file replacement must not cover or invalidate a running segment.
    pub fn anything_on_air(&self, now: f64) -> bool {
        self.on_air().is_some()
            || self.stage_after_clear()
            || self.background.is_some()
            || !self.props.is_empty()
            || self.graphic(now).is_some()
            || self.stage_message.is_some()
            || self.stage_timer.is_some()
            || self.audio.is_some()
            || self.segment.as_ref().is_some_and(|s| s.background || s.music || s.logo || s.show_timer(now))
    }

    /// The library's look and stage layout names now, by index.
    pub fn look_names(&self) -> &[String] {
        &self.look_names
    }

    pub fn stage_names(&self) -> &[String] {
        &self.stage_names
    }

    /// A stage layout of the library by its name now.
    pub fn find_stage_layout(&self, name: &str) -> Option<&StageLayout> {
        if let Some(layout) = self.item_display.as_ref().and_then(|(_, stage)| stage.as_deref()).filter(|l| l.name == name) {
            return Some(layout);
        }
        self.stage_names
            .iter()
            .position(|n| n == name)
            .map(|i| self.stage_layouts[i].as_ref())
    }

    /// The library's stage layouts as they are now (Screens may have edited some), with their names.
    pub fn stage_layouts_now(&self) -> impl Iterator<Item = (&StageLayout, &str)> {
        self.stage_layouts
            .iter()
            .map(Arc::as_ref)
            .zip(self.stage_names.iter().map(String::as_str))
    }

    /// A stage layout edited while the show runs: it replaces the layout with its id; a stage screen
    /// showing it shows the edit at once. False when the library has no such layout.
    pub fn edit_stage_layout(&mut self, layout: StageLayout) -> bool {
        let Some(i) = self.stage_layouts.iter().position(|l| l.id == layout.id) else {
            return false;
        };
        Arc::make_mut(&mut self.stage_layouts)[i] = Arc::new(layout);
        self.stage_revision = next_style_revision();
        true
    }

    /// A stage layout renamed while the show runs: the screens showing it and the automatic choices
    /// follow (the library's slides were renamed with it).
    pub fn rename_stage_layout(&mut self, from: &str, to: &str) {
        if let Some(i) = self.stage_names.iter().position(|n| n == from) {
            Arc::make_mut(&mut self.stage_names)[i] = to.to_owned();
        }
        for name in self.stage.values_mut().filter(|n| *n == from) {
            *name = to.to_owned();
        }
        Arc::make_mut(&mut self.auto).rename_stage_layout(from, to);
    }

    /// The name now of the library's look at `index`.
    pub fn look_name_at(&self, index: usize) -> &str {
        &self.look_names[index]
    }

    /// The look on air, by its name now.
    pub fn look_name(&self) -> Option<String> {
        self.shared_look().map(|l| self.name_of(&l))
    }

    /// The library replaced while the show runs (outputs set up again, an import, a restored backup).
    /// Private and plain card styles can have the same name as a shared
    /// preset. Their identity belongs to the card, even on a library reload.
    fn card_look(&self, look: &Arc<Look>) -> bool {
        self.item_display.as_ref().is_some_and(|(l, _)| Arc::ptr_eq(l, look))
            || self.plain_look.as_ref().is_some_and(|l| Arc::ptr_eq(l, look))
            || self.followed.as_ref().is_some_and(|(_, l)| Arc::ptr_eq(l, look))
    }

    /// What is on air stays: its look and props follow the new library by id or name, and stay as
    /// they are until they leave when the new library has no such look or prop. A new stage screen
    /// starts on its layout; the automatic choices are the caller's to set again.
    pub fn rebase(&mut self, lib: Arc<Library>) {
        let looks: Vec<_> = lib.looks.iter().cloned().map(Arc::new).collect();
        if let Some(look) = self.shared_look().filter(|look| !self.card_look(look)) {
            let now = self.name_of(&look);
            if let Some(new) = looks.iter().find(|l| !look.id.is_empty() && l.id == look.id)
                .or_else(|| looks.iter().find(|l| l.name == now))
            {
                self.look = Some(if self.look.as_ref().is_some_and(|l| Arc::ptr_eq(l, &look)) { new.clone() }
                    else { self.with_own(new.clone()) });
            }
        }
        for p in &mut self.props {
            if let Some(n) = lib.props.iter().find(|n| n.name == p.name) {
                *p = Arc::new(n.clone());
            }
        }
        // Keep visibility across edits and renames. A removed output must
        // not leave a hidden destination with no corresponding control.
        self.output_fades.retain(|id, _| Self::output_enabled(&lib, id));
        let stage_exists = |id: &str| lib.screens.iter().any(|s| s.stage && s.id == id);
        self.stage.retain(|id, _| stage_exists(id));
        self.stage_auto.retain(|id| stage_exists(id));
        self.stage_manual.retain(|id| stage_exists(id));
        for screen in lib.screens.iter().filter(|s| s.stage) {
            if let Some(layout) = &screen.stage_layout {
                self.stage
                    .entry(screen.id.clone())
                    .or_insert_with(|| layout.clone());
            }
        }
        self.look_names = Arc::new(lib.looks.iter().map(|l| l.name.clone()).collect());
        self.looks = Arc::new(looks);
        self.stage_names = Arc::new(lib.stage_layouts.iter().map(|l| l.name.clone()).collect());
        self.stage_layouts = Arc::new(lib.stage_layouts.iter().cloned().map(Arc::new).collect());
        self.style_revision = next_style_revision();
        self.stage_revision = self.style_revision;
        // nothing keeps the old library
        if let Some(held) = &mut self.previous { (held.look, held.style_revision) = (self.look.clone(), self.style_revision); }
        if let Some(before) = &mut self.before { Arc::make_mut(before).rebase(lib.clone()); }
        self.lib = lib;
        if !self.has_stage_output() {
            self.stage_timer = None;
            self.stage_timer_run = 0;
            self.stage_timer_budget = None;
            self.suspended_stage_timers = Arc::default();
        }
    }

    /// A look renamed while the show runs (the library's slides were renamed with it).
    pub fn rename_look(&mut self, from: &str, to: &str) {
        if let Some(i) = self.look_names.iter().position(|n| n == from) {
            Arc::make_mut(&mut self.look_names)[i] = to.to_owned();
        }
    }

    /// Clock time the slide on air went live (or came back with Undo): its completion counts from here.
    pub fn live_since(&self) -> f64 {
        self.changed_at
    }

    /// Stage screens whose layout follows the slides' kind now.
    pub fn stage_auto(&self, screen_id: &str) -> bool {
        self.stage_auto.contains(screen_id)
    }

    /// The operator's picks that hold: the look, a stage screen's layout.
    pub fn look_picked(&self) -> bool {
        self.look_manual
    }

    pub fn stage_picked(&self, screen_id: &str) -> bool {
        self.stage_manual.contains(screen_id)
    }

    pub fn hidden_outputs(&self) -> Vec<String> {
        self.output_fades.iter().filter(|(_, (_, on, _))| !*on).map(|(id, _)| id.clone()).collect()
    }

    fn output_enabled(lib: &Library, id: &str) -> bool {
        lib.screens.iter().any(|s| s.id == id && s.output != "none")
    }

    fn mirror_source(screen: &Screen) -> bool {
        screen.output != "none" && screen.width >= 4 && screen.height > 0
    }

    /// Resolve against the current screens. A saved fallback itself can be unplugged.
    pub fn stage_fallback_screen(&self) -> Option<&Screen> {
        let id = self.stage_fallback.as_deref()?;
        let active = |s: &&Screen| !s.stage && Self::mirror_source(s);
        self.lib.screens.iter().find(|s| s.id == id && active(s))
            .or_else(|| self.lib.main_screen().filter(active))
            .or_else(|| self.lib.screens.iter().find(active))
    }

    pub(crate) fn stage_source(&self, stage: &str, target: &str) -> Option<&Screen> {
        self.lib.screens.iter().find(|s| s.id == target && s.id != stage && Self::mirror_source(s))
            .or_else(|| self.stage_fallback_screen())
    }

    pub fn set_output_visible(&mut self, id: &str, on: bool, now: f64) -> bool {
        if !Self::output_enabled(&self.lib, id) { return false; }
        if self.output_fades.get(id).map_or(true, |(_, visible, _)| *visible) != on {
            self.output_fades.insert(id.to_owned(), (self.visibility(id, now), on, now));
        }
        true
    }

    pub fn output_opacity(&self, id: &str, now: f64) -> f32 {
        let dip = if self.lib.screens.iter().any(|s| s.id == id && !s.stage) { self.standby_dip(now) } else { 1.0 };
        self.visibility(id, now) * dip
    }

    fn visibility(&self, id: &str, now: f64) -> f32 {
        let Some(&(from, on, start)) = self.output_fades.get(id) else { return 1.0; };
        let t = ((now - start) / 0.22).clamp(0.0, 1.0) as f32;
        let ease = t * t * (3.0 - 2.0 * t);
        let to = if on { 1.0 } else { 0.0 };
        from + (to - from) * ease
    }

    pub fn standby_on(&self) -> bool {
        self.standby.0
    }

    /// At startup the first frame must already cover the recovered slide.
    pub fn restore_standby(&mut self) {
        self.standby = (true, f64::NEG_INFINITY);
        self.standby_leaves = false;
    }

    /// A slide is on air under standby, and no new one is about to end it.
    pub fn covered(&self) -> bool {
        self.standby.0 && !self.standby_leaves && !self.cleared && self.current().is_some()
    }

    /// Screens other than Stage fade to black, change between the slides and the standby
    /// picture, and fade in again. False when standby already was `on`.
    pub fn set_standby(&mut self, on: bool, now: f64) -> bool {
        self.standby_leaves = false;
        if self.standby.0 == on { return false; }
        // A change during the dip continues from the picture and level on screen.
        let e = (now - self.standby.1) / STANDBY_DIP;
        self.standby = (on, if (0.0..2.0).contains(&e) { now - (2.0 - e) * STANDBY_DIP } else { now });
        true
    }

    /// Ends standby for the slide just taken: at once, or when its picture or video is ready, so that
    /// nothing older shows in between. A stage-only slide leaves it on.
    pub(crate) fn leave_standby(&mut self, now: f64) {
        if self.stage_only { return; }
        if self.on_air().is_some_and(has_picture) {
            self.standby_leaves = true;
        } else {
            self.set_standby(false, now);
        }
    }

    /// Whether screens other than Stage draw the standby picture at `now`.
    fn standby_shown(&self, now: f64) -> bool {
        self.standby.0 != ((now - self.standby.1) / STANDBY_DIP < 1.0)
    }

    fn standby_dip(&self, now: f64) -> f32 {
        let e = (now - self.standby.1) / STANDBY_DIP;
        if !(0.0..2.0).contains(&e) { return 1.0; }
        let x = (if e < 1.0 { 1.0 - e } else { e - 1.0 }) as f32;
        x * x * (3.0 - 2.0 * x)
    }

    /// The automatic look and stage layouts for `kind`, where neither the slide's own actions
    /// (`own_look`, `own_stage` screens) nor the operator chose.
    fn choose(&mut self, kind: Kind, own_look: bool, own_stage: &[String]) {
        let auto = self.auto.clone();
        if !auto.on {
            return;
        }
        if let Some(i) = auto.look(kind).filter(|_| !own_look && !self.look_manual) {
            self.put_look(self.looks[i].clone());
            self.look_auto = true;
        }
        for (screen, layout) in auto.stage_layouts(kind) {
            if !own_stage.iter().any(|s| s == screen) && !self.stage_manual.contains(screen) {
                self.stage.insert(screen.to_owned(), layout.to_owned());
                self.stage_auto.insert(screen.to_owned());
            }
        }
    }

    /// Precedence for the slide going live: its own look and stage layout actions (already run),
    /// then the operator's pick, then the automatic choice when its kind changed.
    fn follow(&mut self, p: &Presentation, slide: &Slide) {
        let own_look = slide
            .actions
            .iter()
            .any(|a| matches!(a, Action::AudienceLook { name } if self.find_look(name).is_some()));
        if own_look {
            self.look_auto = false;
        }
        let own_stage: Vec<String> = slide
            .actions
            .iter()
            .filter_map(|a| match a {
                Action::StageLayout { screen_id, .. } => Some(screen_id.clone()),
                _ => None,
            })
            .collect();
        for s in &own_stage {
            self.stage_auto.remove(s);
        }
        if let Some(k) = kind(p, slide).filter(|k| Some(*k) != self.kind) {
            self.kind = Some(k);
            self.choose(k, own_look, &own_stage);
        }
        self.apply_item_preset();
    }

    /// The show as Auto would have it now, the operator's picks dropped: the current presentation's
    /// slides played again up to the one on air, so each slide's own look and stage layout and the
    /// choice per kind apply as the cue engine applies them. The emergency checks compare with it.
    pub fn without_picks(&self, now: f64) -> Show {
        let mut s = self.clone();
        s.look_manual = false;
        s.stage_manual.clear();
        s.kind = None; // the first slide chooses for its kind, as after another item
        for i in 0..=self.index.min(self.order.len().saturating_sub(1)) {
            s.go(i, now);
        }
        s
    }

    /// A Live choice made after a card save still takes precedence.
    pub fn pick_look(&mut self, name: &str) -> bool {
        let ok = self.set_look(name);
        if ok {
            (self.look_auto, self.look_manual) = (false, true);
            self.replace_pick_on_take = false;
        }
        ok
    }

    /// The operator picked a stage layout for one screen.
    pub fn pick_stage_layout(&mut self, screen_id: &str, name: &str) {
        self.set_screen_stage_layout(screen_id, name);
        self.stage_auto.remove(screen_id);
        self.stage_manual.insert(screen_id.to_owned());
        self.replace_stage_on_take.remove(screen_id);
    }

    /// Auto: the look (or one stage screen's layout) follows the slide on air again: its own
    /// action, else the choice for what it shows (or what the slides before it showed).
    pub fn auto_again(&mut self, stage_screen: Option<&str>) {
        let Some(slide) = self.current() else {
            return;
        };
        let k = kind(&self.presentation, slide).or(self.kind);
        let own = slide.actions.iter().find_map(|a| match (a, stage_screen) {
            (Action::AudienceLook { name }, None) => Some(name.clone()),
            (Action::StageLayout { screen_id, name }, Some(s)) if screen_id == s => {
                Some(name.clone())
            }
            _ => None,
        });
        let auto = self.auto.clone();
        match stage_screen {
            None => {
                self.look_manual = false;
                if let Some(look) = own.as_deref().and_then(|n| self.find_look(n)) {
                    self.put_look(look);
                    self.look_auto = false;
                } else if let Some(i) = k.filter(|_| auto.on).and_then(|k| auto.look(k)) {
                    self.put_look(self.looks[i].clone());
                    self.look_auto = true;
                }
            }
            Some(screen) => {
                self.stage_manual.remove(screen);
                let chosen = k.filter(|_| auto.on).and_then(|k| {
                    auto.stage_layouts(k)
                        .find(|(s, _)| *s == screen)
                        .map(|(_, l)| l.to_owned())
                });
                if let Some(name) = own {
                    self.stage.insert(screen.to_owned(), name);
                    self.stage_auto.remove(screen);
                } else if let Some(name) = chosen {
                    self.stage.insert(screen.to_owned(), name);
                    self.stage_auto.insert(screen.to_owned());
                }
            }
        }
        self.apply_item_preset();
    }

    pub fn set_item_preset(&mut self, id: Option<String>, display: Option<&model::CardDisplay>) {
        self.item_preset = id;
        self.plain_look = None;
        self.look = self.shared_look();
        self.followed = None;
        self.item_own = display.filter(|d| d.own_backgrounds.is_some()).map(|d| Arc::new(d.clone()));
        self.item_display = display.map(|d| (Arc::new(d.look.clone()), d.stage.as_ref().map(|s| Arc::new(s.clone()))));
        if self.item_display.is_some() {
            self.style_revision = next_style_revision();
            self.stage_revision = self.style_revision;
        }
    }

    /// Keep the currently projected preset, including its tally, until a
    /// valid take. A subsequent Live choice cancels this for that output.
    pub(crate) fn card_design_saved(&mut self, audience: bool, stage: bool,
        preset: Option<&String>, display: Option<&model::CardDisplay>, background: Option<&String>) {
        let changed = self.item_preset.as_ref() != preset;
        if audience {
            self.replace_pick_on_take = self.look_manual || changed ||
                self.item_display.as_ref().map(|(l, _)| l.as_ref()) != display.map(|d| &d.look) || self.own_changed(display);
        }
        if stage {
            let different = changed || self.item_display.as_ref().and_then(|(_, s)| s.as_deref())
                != display.and_then(|d| d.stage.as_ref());
            self.replace_stage_on_take = self.lib.screens.iter()
                .filter(|s| s.stage && (different || self.stage_manual.contains(&s.id)))
                .map(|s| s.id.clone()).collect();
        }
        self.pending_background = self.item_background.as_ref() != background;
    }

    fn own_changed(&self, display: Option<&model::CardDisplay>) -> bool {
        self.item_own.as_ref().and_then(|d| d.own_backgrounds.as_ref()) != display.and_then(|d| d.own_backgrounds.as_ref())
    }

    pub(crate) fn pending_card_design(&self) -> bool {
        self.replace_pick_on_take || !self.replace_stage_on_take.is_empty() || self.pending_background
    }

    /// Re-resolve card settings between takes. An unrelated edit must not
    /// undo a Live choice, unhide a cleared backdrop or invalidate text.
    pub(crate) fn refresh_item_style(&mut self, preset: Option<&String>, display: Option<&model::CardDisplay>, background: Option<&String>) {
        self.pending_background = false;
        if self.item_background.as_ref() != background {
            self.set_item_background(background.cloned());
        }
        let same = match (&self.item_display, display) {
            (Some((look, stage)), Some(d)) => **look == d.look && stage.as_deref() == d.stage.as_ref() && !self.own_changed(display),
            (None, None) => true,
            _ => false,
        };
        let replace = self.replace_pick_on_take || !self.replace_stage_on_take.is_empty();
        if same && self.item_preset.as_ref() == preset && !replace { return; }
        self.card_style_epoch += 1;
        if std::mem::take(&mut self.replace_pick_on_take) { self.look_manual = false; }
        for id in std::mem::take(&mut self.replace_stage_on_take) { self.stage_manual.remove(&id); }
        self.kind = None; // choose the automatic layout again when an override is removed
        if !self.look_manual && preset.is_none() && display.is_none_or(|d| d.own_backgrounds.is_some()) {
            self.look = self.looks.first().cloned();
            self.look_auto = false;
        }
        if display.and_then(|d| d.stage.as_ref()).is_none() {
            for screen in self.lib.screens.iter().filter(|s| s.stage && !self.stage_manual.contains(&s.id)) {
                if let Some(layout) = &screen.stage_layout {
                    self.stage.insert(screen.id.clone(), layout.clone());
                } else {
                    self.stage.remove(&screen.id);
                }
                self.stage_auto.remove(&screen.id);
            }
        }
        self.set_item_preset(preset.cloned(), display);
    }

    fn apply_item_preset(&mut self) {
        let preset = self.item_preset.as_deref()
            .or(self.presentation.library.eq_ignore_ascii_case("Liturgi").then_some(""));
        let mut layout = self.item_display.as_ref().and_then(|(_, stage)| stage.as_ref()).map(|s| s.name.clone());
        let shared = |show: &Self| show.shared_look().filter(|_| show.item_own.is_some());
        let look = if let Some((look, _)) = self.item_display.as_ref().filter(|_| self.item_own.is_none()) {
            Some(look.clone())
        } else if preset == Some("") {
            if !self.look_manual && self.plain_look.is_none() {
                self.plain_look = self.shared_look().map(|l| Arc::new(crate::presets::card::plain(&l)));
            }
            self.plain_look.clone()
        } else if let Some(id) = preset {
            let look = self.looks.iter().find(|l| l.id == id).cloned();
            layout = layout.or_else(|| look.as_ref().map(|l| self.name_of(l)).filter(|name| self.stage_names.contains(name)));
            look.or_else(|| shared(self)) // a preset that is gone: the card keeps its own background
        } else {
            shared(self)
        };
        if let Some(look) = look.filter(|_| !self.look_manual) {
            let own_preset = preset.is_some() || self.item_own.is_none();
            let look = self.with_own(look);
            self.put_look(look);
            if own_preset { self.look_auto = false; }
        }
        if let Some(layout) = layout {
            for out in self.lib.screens.iter().filter(|out| out.stage && !self.stage_manual.contains(&out.id)) {
                self.stage.insert(out.id.clone(), layout.clone());
                self.stage_auto.remove(&out.id);
            }
        }
    }

    /// A new playlist item goes live: the operator's picks stop holding, the next slide chooses.
    pub fn release_picks(&mut self) {
        self.card_style_epoch += 1;
        self.pending_background = false;
        self.look_manual = false;
        self.stage_manual.clear();
        self.replace_pick_on_take = false;
        self.replace_stage_on_take.clear();
        self.kind = None;
        self.item_preset = None;
        self.item_display = None;
        self.item_own = None;
        self.followed = None;
        self.plain_look = None;
    }

    pub fn len(&self) -> usize {
        self.order.len()
    }

    /// The playlist item's arrangement this presentation plays in, if one was asked for.
    pub fn arrangement(&self) -> Option<&str> {
        self.arrangement.as_deref()
    }

    pub fn group_order(&self) -> &[String] {
        &self.group_order
    }

    /// Follow a card's saved song order without taking a slide. In particular, do
    /// not restart the transition, slide actions, segment clock or background.
    pub(crate) fn follow_song_order(&mut self, arrangement: Option<String>, groups: Vec<String>) {
        if arrangement == self.arrangement && groups == self.group_order { return; }
        let Some(&live) = self.order.get(self.index) else { return };
        let order = playing_range(&self.presentation, arrangement.as_deref(), &groups, self.slide_range.as_ref());
        // Inserting a long verse before the second chorus must not send us back
        // to the first chorus. Match the occurrence, then the last one left.
        let occurrence = self.order[..self.index].iter().filter(|&&at| at == live).count();
        let Some(index) = order.iter().enumerate().filter(|&(_, &at)| at == live)
            .take(occurrence + 1).last().map(|(i, _)| i) else {
            // A remote edit might have removed every copy. Never substitute an
            // unrelated lyric for the one on screen.
            return;
        };
        self.index = index;
        self.order = order;
        self.arrangement = arrangement;
        self.group_order = groups;
    }

    pub fn slide_range(&self) -> Option<&model::SlideRange> { self.slide_range.as_ref() }

    pub(crate) fn prepare_verse(&self, source: Arc<Presentation>, range: Option<&model::SlideRange>) -> Option<SavedPages> {
        if range == self.slide_range() || source.bible_reference.is_none()
            || range.into_iter().chain(self.slide_range()).any(|r| r.first_slide_id.is_some() || r.last_slide_id.is_some())
        {
            return None;
        }
        let presentation = engine::bible::paginate(source, range).ok()?;
        let order = playing_order(&presentation, self.arrangement(), self.group_order());
        let at = |i: usize| {
            let (g, s) = order[i];
            &presentation.groups[g].slides[s]
        };
        // Native parts have their own ids. Reflowed ones are generated
        // from the first part. Match the passage, verse and part number
        // across both forms, clamping to the last part after a merge.
        let current = self.current()?;
        let group = self.order[self.index].0;
        let same = |g: usize, slide: &Slide| g == group && match (current.elements.get(1), slide.elements.get(1)) {
            (Some(ModelElement::Text(a)), Some(ModelElement::Text(b))) if a.name == engine::bible::REFERENCE_BOX =>
                b.name == a.name && b.text == a.text,
            _ => current.id == slide.id,
        };
        let part = self.order[..=self.index].iter().filter(|&&(g, s)| same(g, &self.presentation.groups[g].slides[s])).count();
        let slide = (0..order.len()).filter(|&i| same(order[i].0, at(i))).take(part).last()?;
        Some(SavedPages::new(presentation, self.revision, range.cloned(), &order, slide))
    }

    pub(crate) fn prepare_lyrics(&self, song: Arc<Presentation>, revision: u64) -> Option<SavedPages> {
        let order = playing_range(&song, self.arrangement(), self.group_order(), self.slide_range());
        // The first fragment keeps its id, including in a repeated chorus.
        let slide = self.live_occurrence(&song, &order)?;
        Some(SavedPages::new(song, revision, self.slide_range.clone(), &order, slide))
    }

    /// The first slide from `from` stepping by `step` (1 or -1) that is not disabled: next and
    /// previous skip disabled slides, as in ProPresenter.
    pub fn enabled_from(&self, from: isize, step: isize) -> Option<usize> {
        let mut i = from;
        while i >= 0 && (i as usize) < self.order.len() {
            if self.slide_at(i as usize).is_some_and(|s| s.enabled) {
                return Some(i as usize);
            }
            i += step;
        }
        None
    }

    /// The slide a section name or its letter leads to: the next section after the slide on air,
    /// from the top again after the last one. The operator app has the same rule (`songParts`).
    pub(crate) fn section(&self, wanted: &str) -> Option<usize> {
        let wanted = wanted.trim();
        let (song, order, current) = match &self.saved_pages {
            Some(saved) => (&saved.presentation,
                playing_range(&saved.presentation, self.arrangement(), self.group_order(), saved.range.as_ref()), saved.slide),
            None => (&self.presentation, self.order.clone(), self.index),
        };
        let starts: Vec<usize> = (0..order.len()).filter(|&i| i == 0 || order[i].1 == 0).collect();
        let find = |fits: &dyn Fn(&str) -> bool| {
            let parts: Vec<(usize, usize)> = starts.iter().enumerate().filter_map(|(n, &start)| {
                let end = starts.get(n + 1).copied().unwrap_or(order.len());
                let slide = (start..end).find(|&i| song.groups[order[i].0].slides[order[i].1].enabled)?;
                fits(&song.groups[order[start].0].name).then_some((start, slide))
            }).collect();
            parts.iter().find(|(start, _)| *start > current).or(parts.first()).map(|&(_, slide)| slide)
        };
        let letter = match wanted.as_bytes() {
            [one] => Some(one.to_ascii_uppercase() as char),
            _ => section_letter(wanted),
        };
        find(&|name| name.trim().eq_ignore_ascii_case(wanted))
            .or_else(|| find(&|name| letter.is_some() && section_letter(name) == letter))
    }

    /// Absolute position for a PDF or picture sequence split across several cards.
    /// Repeated groups and arrangements have their own playing order.
    pub(crate) fn source_page(&self) -> Option<(u32, u32)> {
        let [group] = self.presentation.groups.as_slice() else { return None; };
        if self.slide_range().is_none() || !self.group_order().is_empty() || !self.presentation.arrangements.is_empty() {
            return None;
        }
        Some((self.order.get(self.index)?.1 as u32 + 1, group.slides.len() as u32))
    }

    /// Slide `i` in playing order.
    pub fn slide_at(&self, i: usize) -> Option<&Slide> {
        let &(g, s) = self.order.get(i)?;
        Some(&self.presentation.groups[g].slides[s])
    }

    // Copied presentations can share slide IDs and document revisions.
    // Two cards can also split the same verse differently without editing
    // the document. Keep those pixels separate in both renderer caches.
    fn layer_revision(&self) -> u64 {
        let breaks = self.slide_range.as_ref().map_or(&[][..], |r| r.verses.as_slice());
        key((&self.presentation.id, self.revision, breaks))
    }

    fn held(&self) -> Option<Held> {
        Some(Held {
            reading: self.reading.clone(),
            presentation: self.presentation.clone(),
            revision: self.revision,
            layer_revision: self.layer_revision(),
            at: *self.order.get(self.index)?,
            look: self.look.clone(),
            style_revision: self.style_revision,
        })
    }

    /// The slide that was on air before, with the revision it was converted at.
    pub fn previous_slide(&self) -> Option<(&Slide, u64)> {
        self.previous.as_ref().map(|h| (h.slide(), h.revision))
    }

    /// What audience screens show: the slide on air and the one transitioning out. While a
    /// stage-only slide is current they keep the slide they showed before it, without a transition.
    pub fn audience_view(&self) -> (Option<(&Slide, u64)>, Option<(&Slide, u64)>) {
        if self.stage_only && !self.cleared {
            (
                self.audience_hold.as_ref().map(|h| (h.slide(), h.revision)),
                None,
            )
        } else {
            (
                self.on_air().map(|s| (s, self.revision)),
                self.previous_slide(),
            )
        }
    }

    pub(crate) fn audience_for(&self, screen: &Screen) -> (Option<(&Slide, u64)>, Option<(&Slide, u64)>) {
        if self.stage_only && !self.cleared {
            return (self.audience_hold.as_ref().map(|h| (h.for_screen(screen), h.layer_revision)), None);
        }
        let current = self.on_air().map(|part| (self.reading.for_screen(&self.presentation, screen, part), self.layer_revision()));
        let previous = self.previous.as_ref().map(|h| (h.for_screen(screen), h.layer_revision));
        (current, previous)
    }

    /// What a take starts from: the slide the audience has on air, and the show it sees, which is
    /// still the one before that slide while its picture is not ready.
    fn at_take(&self) -> (Option<Held>, Arc<Show>) {
        let mut seen = self.waiting.then(|| self.kept()).flatten().unwrap_or_else(|| self.clone());
        seen.before = None;
        (self.leaving(), Arc::new(seen))
    }

    /// The slide the audience has on air, if any, to transition out of: not a stage-only slide,
    /// which it never saw.
    fn leaving(&self) -> Option<Held> {
        if self.cleared || !self.changed_at.is_finite() {
            None
        } else if self.stage_only {
            self.audience_hold.clone()
        } else {
            self.held()
        }
    }

    /// The show before the take, while a screen still shows it.
    fn still_shown(&self) -> Option<&Show> {
        self.before.as_deref().filter(|_| self.waiting)
    }

    /// What the audience sees while the picture or video of the slide on air is not ready: the show
    /// before the take, under the layers that do not come with a slide.
    fn kept(&self) -> Option<Show> {
        let mut show = Show::clone(self.before.as_ref()?);
        show.props = self.props.clone();
        show.graphic = self.graphic.clone();
        if let (Some(live), Some(held)) = (&self.segment, &mut show.segment)
            && (&live.rundown, &live.id) == (&held.rundown, &held.id)
        {
            // the words of its own card stay with the slide
            let card = (std::mem::take(&mut held.speaker), std::mem::take(&mut held.topic));
            *held = live.clone();
            (held.speaker, held.topic) = card;
        }
        Some(show)
    }

    /// At least one screen still shows the picture before the take.
    pub fn waiting_for_picture(&self) -> bool {
        self.waiting
    }

    /// After the screens are drawn, once a frame: whether one of them still shows the show before
    /// the take, because the picture or video of the slide on air is not ready.
    pub fn drawn(&mut self, waiting: bool, now: f64) {
        self.waiting = waiting;
        if self.standby_leaves && !waiting && self.on_air().is_some() {
            self.set_standby(false, now);
        }
    }

    /// Makes slide `index` live at clock time `now` and runs its actions.
    pub fn go(&mut self, index: usize, now: f64) {
        if self.order.is_empty() {
            return;
        }
        self.enter(index, now, self.at_take());
    }

    /// Puts slide `index` of the current presentation on air after what [`Show::at_take`] found.
    fn enter(&mut self, index: usize, now: f64, (leaving, before): (Option<Held>, Arc<Show>)) {
        let index = index.min(self.order.len().saturating_sub(1));
        if self.order.is_empty() {
            return;
        }
        let sequential = !self.cleared && !self.stage_only && self.index + 1 == index
            && leaving.as_ref().is_some_and(|h| Arc::ptr_eq(&h.presentation, &self.presentation)
                && self.order.get(self.index) == Some(&h.at) && !has_picture(h.slide()));
        let elapsed = now - self.changed_at;
        self.saved_pages = None;
        let p = self.presentation.clone(); // the slide borrows this, not self
        if let Some(was) = self.cleared_background.take().filter(|was| was.presentation == p.id) {
            self.item_background_hidden &= !was.item;
            if self.background.is_none() { self.background = was.media; }
        }
        let (g, s) = self.order[index];
        let slide = &p.groups[g].slides[s];
        self.cleared = false;
        self.stage_cleared = false;
        self.start_pending = false;
        if index != self.index || leaving.as_ref().is_none_or(|h| h.presentation.id != p.id) {
            self.came_from = leaving.as_ref()
                .filter(|h| h.presentation.id == p.id && self.order.get(self.index) == Some(&h.at)).map(|_| self.index);
        }
        self.index = index;
        self.stage_only = slide
            .actions
            .iter()
            .any(|a| matches!(a, Action::SlideDestination { stage_only: true }));
        if self.stage_only {
            // the audience keeps its slide, also one that still waits for its picture
            self.changed_at = now;
            self.audience_hold = leaving;
            self.previous = None;
        } else {
            self.audience_hold = None;
            self.previous = before.leaving();
            // The laptop's card taken again goes on: its picture has no beginning.
            if !(crate::laptop::on_card(slide) && leaving.is_some_and(|h| h.slide().id == slide.id)) {
                self.changed_at = now;
                self.take += 1;
                self.waiting = false;
                self.before = has_picture(slide).then_some(before);
            }
        }
        let authored = slide.transition.as_ref().or(p.transition.as_ref());
        self.transition = authored.map_or(DEFAULT_TRANSITION, |t| {
            let duration = if crate::import::pptx_page(slide).is_some() {
                PowerPointPhase::seconds(t.duration)
            } else {
                f64::from(t.duration)
            };
            (transition(t), duration)
        });
        // Never replay a forward entrance when returning to an earlier build.
        let previous = self.previous.as_ref().filter(|held| held.presentation.id == p.id).map(|held| held.slide());
        self.pptx = None;
        if !crate::import::can_animate(slide, previous) {
            self.transition = (Transition::Cut, 0.);
        } else if !self.stage_only && let Some(phases) = PowerPointPhase::sequence(slide) {
            self.transition = (Transition::Cut, phases.last().unwrap().end);
            self.pptx = Some(phases);
        }
        // Consecutive lines must land on the beat. Keep the first entrance, authored transitions,
        // graphics and clears intact. The cue clock still starts at the real take time.
        self.direct_lyric = authored.is_none()
            && matches!(p.library.as_str(), "Song" | "SING")
            && self.previous.as_ref().is_some_and(|prev| {
                prev.presentation.id == p.id && lyric_text(prev.slide()) && lyric_text(slide)
            });
        for action in &slide.actions {
            match action {
                Action::AudienceLook { name } => {
                    if let Some(look) = self.find_look(name) {
                        self.put_look(look);
                    }
                }
                Action::Media {
                    path,
                    foreground: false,
                    ..
                } => self.set_slide_background(path.clone(), matches!(p.library.as_str(), "Song" | "SING")),
                Action::Timer { name } => self.timer(name, TimerOp::Restart, now),
                Action::StageLayout { screen_id, name } => {
                    self.stage.insert(screen_id.clone(), name.clone());
                }
                Action::Prop { name } => {
                    if let Some(prop) = self.lib.props.iter().find(|p| &p.name == name) {
                        if !self.props.iter().any(|p| p.id == prop.id) {
                            self.props.push(Arc::new(prop.clone()));
                        }
                    }
                }
                Action::Clear { target } if target == "props" => { self.props.clear(); self.graphic = None; }
                Action::Clear { target } if target == "background" => self.background = None,
                // ProPresenter's clear all (a Clear action, or a clear group named so) clears the
                // other layers; the slide that carries it stays on air
                Action::Clear { target } if target == "all" => {
                    self.background = None;
                    self.props.clear();
                    self.graphic = None;
                    // A slide action clears slide-owned content. Only the
                    // operator's explicit clear can stop the segment playlist.
                    if !self.segment.as_ref().is_some_and(|s| s.music) { self.audio = None; }
                }
                Action::ClearGroup { name } if name.eq_ignore_ascii_case("clear all") => {
                    self.background = None;
                    self.props.clear();
                    self.graphic = None;
                    if !self.segment.as_ref().is_some_and(|s| s.music) { self.audio = None; }
                }
                _ => {}
            }
        }
        // the audience does not see a stage-only slide: it changes no look
        if !self.stage_only {
            self.follow(&p, slide);
            // Latch the incoming preset at the take. Deck pages, video, and the
            // first poster after other content keep their authored transition.
            let poster = |p: &Presentation, s: &Slide| p.id.starts_with("media-item:")
                && s.playback.is_some() && matches!(s.elements.as_slice(), [ModelElement::Image { .. }]);
            if self.look.as_ref().is_some_and(|look| look.poster_dissolve)
                && poster(&p, slide) && self.previous.as_ref().is_some_and(|prev| poster(&prev.presentation, prev.slide())) {
                self.transition = DEFAULT_TRANSITION;
            }
            self.animation = self.animation_for(&p, slide);
            self.restyled = None;
            self.direct_song(&p, slide, sequential, elapsed, None);
        } else {
            self.animation = None;
        }
    }

    /// The preset picked before a crash comes back after its slide. The slide takes its motion too.
    pub(crate) fn recover_animation(&mut self) {
        let p = self.presentation.clone();
        let Some(&(g, s)) = self.order.get(self.index) else { return; };
        let slide = &p.groups[g].slides[s];
        self.animation = self.animation_for(&p, slide);
        self.direct_song(&p, slide, false, 0., None);
    }

    fn animation_for(&self, p: &Presentation, slide: &Slide) -> Option<Arc<Look>> {
        // Resolve only at the take. Saving a preset mid-reveal must not
        // change which transition the audience sees on this page.
        // Only the incoming slide decides whether its text can animate. A
        // poster, deck page or video on the way out must not cancel the cue.
        if has_picture(slide)
            || !slide.elements.iter().any(|e| matches!(e, ModelElement::Text(_))) {
            return None;
        }
        let song = matches!(p.library.as_str(), "Song" | "SING") && kind(p, slide) == Some(Kind::Lyrics);
        // A deliberate text effect beats the imported transition on its
        // own output. Outputs without one still use the original wipe or
        // fade-through. Keep authored transitions on unrelated material.
        if !song && !matches!(self.transition.0, Transition::Cut | Transition::Dissolve | Transition::Fade)
            && (self.look_manual || !self.look.as_ref().is_some_and(|look| {
                self.card_look(look)
                    || self.item_preset.as_ref().is_some_and(|id| !id.is_empty() && id == &look.id)
            }))
        {
            return None;
        }
        let separate = |look: &Look| look.screens.iter().any(|s| s.design.as_ref().is_some_and(|d| d.motion.is_some()));
        let default = self.auto.look(Kind::Lyrics).and_then(|i| self.looks.get(i))
            .filter(|l| l.lyric_default && (separate(l) || l.entrance != Entrance::None));
        // Only the automatic lyrics preset supplies defaults. Respect card exceptions, including
        // a deliberate opt-out. A song preset left selected cannot animate scripture or liturgy.
        if let Some(look) = &self.look {
            // Resolve once per take. A screen-specific choice always protects that
            // output from a shared change, even a shared emphasis on just one slide.
            let entries = || look.slide_motions.iter().filter(|m| m.slide_id == slide.id);
            let parent = default.filter(|p| !Arc::ptr_eq(p, look));
            if song && (entries().next().is_some() || parent.is_some_and(|p| separate(p) || (separate(look) && look.entrance == Entrance::None))) {
                let mut result = look.clone();
                let merged = Arc::make_mut(&mut result);
                if let Some(parent) = parent {
                    if merged.entrance == Entrance::None {
                        merged.entrance = parent.entrance;
                        merged.entrance_duration_ms = parent.entrance_duration_ms;
                        merged.reveal_direction = parent.reveal_direction;
                        merged.after_motion = parent.after_motion;
                        merged.motion_amount = parent.motion_amount;
                        merged.around_opacity = parent.around_opacity;
                    }
                    for row in &parent.screens {
                        if let Some(m) = row.design.as_ref().and_then(|d| d.motion.as_ref()) {
                            let target = motion_slot(merged, &row.screen_id);
                            target.get_or_insert_with(|| m.clone());
                        }
                    }
                }
                for entry in entries() {
                    let m = &entry.motion;
                    if entry.screen_id.is_empty() {
                        merged.entrance = m.entrance;
                        merged.entrance_duration_ms = Some(m.duration_ms);
                        merged.reveal_direction = m.direction;
                        merged.after_motion = m.after;
                        merged.motion_amount = m.amount;
                        merged.around_opacity = m.around_opacity;
                    } else {
                        *motion_slot(merged, &entry.screen_id) = Some(m.clone());
                    }
                }
                return Some(result);
            }
            if separate(look) && (song || !look.lyric_default) { return Some(look.clone()); }
            if look.entrance == Entrance::Off { return None; }
            if look.entrance != Entrance::None {
                return (song || !look.lyric_default).then(|| look.clone());
            }
        }
        if song { default.cloned() } else { None }
    }

    pub fn next(&mut self, now: f64) {
        self.go((self.index + 1) % self.order.len().max(1), now);
    }

    /// Shows layout `name` on every stage screen (until a slide action changes it).
    pub fn set_stage_layout(&mut self, name: &str) {
        for screen in self.lib.screens.iter().filter(|s| s.stage) {
            self.stage.insert(screen.id.clone(), name.to_owned());
        }
    }

    pub fn start_timer(&mut self, name: &str, now: f64) {
        self.timer(name, TimerOp::Restart, now);
    }

    /// Starts, stops, restarts or sets a countdown timer of the library.
    pub fn timer(&mut self, name: &str, op: TimerOp, now: f64) {
        let Some(def) = self.lib.timers.iter().find(|t| t.name == name) else {
            return;
        };
        let full = def.countdown_seconds.unwrap_or(0.0);
        let i = match self.timers.iter().position(|t| t.name == name) {
            Some(i) => i,
            None => {
                self.timers.push(TimerState {
                    name: name.to_owned(),
                    left: full,
                    since: None,
                    stop_at_zero: def.countdown_seconds.is_some() && !def.allows_overrun,
                });
                self.timers.len() - 1
            }
        };
        let t = &mut self.timers[i];
        let (left, running) = t.reading(now);
        match op {
            TimerOp::Start => {
                t.left = left;
                t.since = Some(now);
            }
            TimerOp::Stop => {
                t.left = left;
                t.since = None;
            }
            TimerOp::Restart => {
                t.left = full;
                t.since = Some(now);
            }
            TimerOp::Reset => {
                t.left = full;
                t.since = None;
            }
            TimerOp::Set(seconds) => {
                t.left = seconds;
                t.since = running.then_some(now);
            }
        }
        // the timer touched last is the one the built-in stage display shows
        let touched = self.timers.remove(i);
        self.timers.push(touched);
    }

    /// Seconds left on a timer now: running, stopped, or its full length if never started.
    pub fn timer_left(&self, name: &str, now: f64) -> Option<f64> {
        match self.timers.iter().find(|t| t.name == name) {
            Some(t) => Some(t.reading(now).0),
            None => self
                .lib
                .timers
                .iter()
                .find(|t| t.name == name)
                .map(|t| t.countdown_seconds.unwrap_or(0.0)),
        }
    }

    /// Timers that have been used: name, seconds left, running.
    pub fn timers(&self, now: f64) -> Vec<(String, f64, bool)> {
        self.timers
            .iter()
            .map(|t| {
                let (left, running) = t.reading(now);
                (t.name.clone(), left, running)
            })
            .collect()
    }

    fn has_stage_output(&self) -> bool {
        self.lib.screens.iter().any(|s| s.stage && s.output != "none" && !s.output.is_empty()
            && s.width >= 4 && s.height != 0)
    }

    pub(crate) fn control_stage_timer(&mut self, op: StageTimerOp, run_id: u64, now: f64) -> Result<(), String> {
        if !self.has_stage_output() { return Err("Set up a Stage output first.".into()); }
        if let StageTimerOp::Start(seconds) = op {
            if run_id != 0 { return Err("The Stage timer state has changed.".into()); }
            if !(1..=86_400).contains(&seconds) { return Err("Enter a timer length from 1 second to 24 hours.".into()); }
            if self.stage_timer.is_some() { return Err("End the current Stage timer before starting another.".into()); }
            self.stage_timer_budget = None;
            self.stage_timer_run = new_stage_timer_run();
            self.stage_timer = Some(TimerState::stage(f64::from(seconds), Some(now)));
            return Ok(());
        }
        let timer = self.stage_timer.as_mut().ok_or("There is no active Stage timer.")?;
        if run_id == 0 || run_id != self.stage_timer_run { return Err("The Stage timer state has changed.".into()); }
        match op {
            StageTimerOp::Pause if timer.since.is_some() => {
                timer.left = timer.reading(now).0;
                timer.since = None;
            }
            StageTimerOp::Resume if timer.since.is_none() => timer.since = Some(now),
            StageTimerOp::End => self.end_stage_timer(),
            _ => return Err("The Stage timer state has changed.".into()),
        }
        Ok(())
    }

    pub(crate) fn end_stage_timer(&mut self) { self.stage_timer = None; }

    pub(crate) fn reset_stage_timers(&mut self) {
        self.end_stage_timer();
        self.suspended_stage_timers = Arc::default();
    }

    /// Called only on a successful take into a different segment. An accidental
    /// skip and return must neither grant more time nor charge time spent away.
    pub(crate) fn change_stage_segment(&mut self, previous: Option<&crate::segment::LiveSegment>, now: f64) {
        if let Some(budget) = self.stage_timer_budget.take() {
            if let Some(old) = previous && let Some(timer) = self.stage_timer_undo(now) {
                Arc::make_mut(&mut self.suspended_stage_timers)
                    .insert((old.rundown.clone(), old.id.clone()), (budget, timer));
            }
            self.end_stage_timer();
            // An Undo or pause for the previous segment must never affect the new one.
            self.stage_timer_run = 0;
        }
        // A manual timer remains under the operator's control across segments.
        if self.stage_timer.is_some() || !self.has_stage_output() { return; }
        let Some(next) = &self.segment else { return };
        let saved = Arc::make_mut(&mut self.suspended_stage_timers)
            .remove(&(next.rundown.clone(), next.id.clone()));
        let Some(seconds @ 1..=86_400) = next.media.stage_timer_seconds else { return };
        let (left, running) = saved.filter(|(budget, _)| *budget == seconds)
            .map_or((f64::from(seconds), true), |(_, timer)| (timer.left, timer.running));
        self.stage_timer_budget = Some(seconds);
        self.stage_timer_run = new_stage_timer_run();
        self.stage_timer = Some(TimerState::stage(left, running.then_some(now)));
    }

    pub(crate) fn stage_timer(&self, now: f64) -> Option<(f64, bool, u64)> {
        let (left, running) = self.stage_timer.as_ref()?.reading(now);
        Some((left, running, self.stage_timer_run))
    }

    pub(crate) fn stage_timer_undo(&self, now: f64) -> Option<StageTimerUndo> {
        self.stage_timer(now).map(|(left, running, run)| StageTimerUndo { run, left, running })
    }

    pub(crate) fn restore_stage_timer(&mut self, state: StageTimerUndo, now: f64) -> bool {
        if self.stage_timer.is_some() || state.run != self.stage_timer_run || !self.has_stage_output() {
            return false;
        }
        // A restored timer is a new live run. Delayed commands from before Clear cannot affect it.
        self.stage_timer_run = new_stage_timer_run();
        self.stage_timer = Some(TimerState::stage(state.left, state.running.then_some(now)));
        true
    }

    /// Makes another presentation live at `index`, keeping look, timers, background, props and stage
    /// layouts; the slide on air transitions out as the new one comes in.
    pub fn switch(
        &mut self,
        presentation: Arc<Presentation>,
        revision: u64,
        arrangement: Option<String>,
        group_order: Vec<String>,
        range: Option<model::SlideRange>,
        index: usize,
        now: f64,
    ) {
        let before = self.at_take(); // with a slide of the old presentation
        self.order = playing_range(&presentation, arrangement.as_deref(), &group_order, range.as_ref());
        self.arrangement = arrangement;
        self.group_order = group_order;
        self.slide_range = range;
        self.reading = Reading::new(&presentation);
        self.presentation = presentation;
        self.revision = revision;
        self.enter(index, now, before);
    }

    /// Unlike a temporary clear, End Live retires both the picture and its saved backgrounds.
    pub(crate) fn end_live(&mut self, now: f64) {
        self.clear(Layer::All, now);
        if self.set_standby(false, now) || self.standby_shown(now) {
            // As the logo fades, never uncover the slide that was behind it.
            self.settle();
        }
        self.hidden_background = None;
        self.cleared_background = None;
        self.segment = None;
        self.start_pending = true;
        self.saved_pages = None;
        self.speaker_video = None;
    }

    /// Clears one layer at `now`. A cleared slide transitions out with its slide's transition.
    pub fn clear(&mut self, layer: Layer, now: f64) {
        if layer == Layer::All {
            // first: it notes what the lines below switch off
            if let Some(s) = &mut self.segment { s.clear(); }
            self.stage_cleared = true;
            self.end_stage_timer();
        }
        let slide = matches!(layer, Layer::Slide | Layer::All);
        if slide && !self.cleared {
            // the audience fades out what it shows: not a stage-only slide or a card without its
            // picture, which it never saw
            if let Some(kept) = self.waiting.then(|| self.kept()).flatten() {
                (self.previous, self.transition) = (kept.leaving(), kept.transition);
            } else if self.stage_only {
                self.previous = self.audience_hold.take();
            } else {
                self.previous = self.held();
            }
            self.cleared = true;
            if self.pptx.take().is_some() { self.transition = (Transition::Cut, 0.); }
            self.direct_lyric = false;
            self.changed_at = now;
        }
        if matches!(layer, Layer::Background | Layer::All) {
            // A second press keeps what the first one took. After F3 only show_background puts it back.
            let shown = self.background_on_air().is_some();
            let was = self.cleared_background.take();
            let media = self.background.take();
            let taken = ClearedBackground {
                presentation: self.presentation.id.clone(),
                item: !self.item_background_hidden || was.as_ref().is_some_and(|w| w.item),
                segment: self.segment.as_ref().is_some_and(|s| s.background),
                media: media.or(was.and_then(|w| w.media)),
            };
            if layer == Layer::All { self.cleared_background = Some(taken); } else if shown { self.hidden_background = Some(taken); }
            self.item_background_hidden = true;
            if let Some(s) = &mut self.segment { s.background = false; }
            if let Some(before) = &mut self.before { Arc::make_mut(before).clear(Layer::Background, now); }
        }
        if matches!(layer, Layer::Props | Layer::All) {
            self.graphic = None;
            self.props.clear();
        }
        if matches!(layer, Layer::Messages | Layer::All) {
            self.stage_message = None;
        }
        if matches!(layer, Layer::Audio | Layer::All) {
            self.audio = None;
            if let Some(s) = self.segment.as_mut() { s.music = false; }
        }
    }

    /// Stable across cards and wraps. A new segment starts its own playlist.
    pub fn soundtrack(&mut self, sound: &crate::sound::Sound) -> Option<crate::sound::Want> {
        let path = self.audio.as_ref()?;
        let Some(s) = self.segment.as_mut().filter(|s| s.music) else {
            return Some(crate::sound::Want {
                key: format!("track:{path}"), path: path.clone(), looping: false, video: None, playlist: None, playback: Default::default(),
            });
        };
        let key = |s: &crate::segment::LiveSegment, path: &str| format!("track:{}:{}:{path}", s.started.to_bits(), s.track_run);
        let mut name = key(s, path);
        let fading = sound.crossfade_due(&name, s.crossfade());
        if let Some(failed) = sound.track_ended(&name).or(fading.then_some(false)) {
            s.advance_track(failed);
            self.audio = s.track_path().map(str::to_owned);
            name = key(s, self.audio.as_ref()?);
        }
        if !sound.knows(&name) && s.skip_unready(crate::music::playable) {
            self.audio = s.track_path().map(str::to_owned);
            name = key(s, self.audio.as_ref()?);
        }
        if let Some(next) = s.upcoming_track() {
            crate::music::prefetch(next);
        }
        Some(crate::sound::Want {
            key: name,
            path: self.audio.clone()?,
            looping: !s.media.play_music_once && s.media.music_tracks.len() == 1,
            video: None,
            playlist: (s.media.music_tracks.len() > 1).then(|| crate::sound::Playlist {
                started: s.started,
                crossfade: s.media.crossfade_seconds(),
                has_next: s.upcoming_track().is_some(),
            }),
            playback: model::MediaPlayback {
                volume_percent: s.media.music_volume_percent,
                ..Default::default()
            },
        })
    }

    pub fn pause_segment_music(&self) -> Option<bool> {
        self.segment.as_ref().filter(|s| s.music)?;
        self.on_air()?.playback?.pause_music
    }

    /// Puts a prop of the library on air or takes it off.
    pub fn take_graphic(&mut self, mut graphic: api::pb::LiveGraphic, now: f64) -> Result<(), String> {
        graphic.headline = graphic.headline.trim().to_owned();
        graphic.detail = graphic.detail.trim().to_owned();
        if !Self::output_enabled(&self.lib, &graphic.screen_id)
            || self.preview_source(&graphic.screen_id).is_none()
            || self.hidden_outputs().contains(&graphic.screen_id)
            || graphic.headline.is_empty() || graphic.headline.chars().count() > 64
            || graphic.detail.chars().count() > 80 || graphic.seconds > 600
            || graphic.headline.chars().chain(graphic.detail.chars()).any(char::is_control)
        {
            return Err("Check the graphic text and the selected output.".into());
        }
        // A new take replaces the previous clock as well as its text.
        let mut bytes = [0; 16];
        getrandom::fill(&mut bytes).map_err(|_| "Could not start this graphic.")?;
        graphic.take_id = format!("{:032x}", u128::from_le_bytes(bytes));
        self.graphic = Some((graphic, now));
        Ok(())
    }

    pub(crate) fn hide_graphic(&mut self, expected: &api::pb::LiveGraphic, now: f64) -> Result<(), String> {
        if expected.take_id.is_empty() || self.graphic(now) != Some(expected) {
            return Err(crate::cue::STALE_GRAPHIC.into());
        }
        self.graphic = None;
        Ok(())
    }

    pub fn graphic(&self, now: f64) -> Option<&api::pb::LiveGraphic> {
        let (graphic, start) = self.graphic.as_ref()?;
        (graphic.seconds == 0 || now - start < graphic.seconds as f64).then_some(graphic)
    }

    pub fn prop(&mut self, name: &str, on: bool) {
        self.props.retain(|p| p.name != name);
        if on {
            if let Some(prop) = self.lib.props.iter().find(|p| p.name == name) {
                self.props.push(Arc::new(prop.clone()));
            }
        }
    }

    /// Switches the audience look by name; false if the library has no such look.
    pub fn set_look(&mut self, name: &str) -> bool {
        match self.find_look(name) {
            Some(look) => {
                self.put_look(look);
                true
            }
            None => false,
        }
    }

    pub fn set_screen_stage_layout(&mut self, screen_id: &str, name: &str) {
        self.stage.insert(screen_id.to_owned(), name.to_owned());
    }

    /// Names of the props on air.
    pub fn props_on_air(&self) -> Vec<String> {
        self.props.iter().map(|p| p.name.clone()).collect()
    }

    /// F3 took the background off this card and nothing took its place.
    pub fn background_hidden(&self) -> bool {
        self.hidden_background.as_ref().is_some_and(|h| h.presentation == self.presentation.id) && self.background_on_air().is_none()
    }

    /// Puts back the background that F3 took, and nothing else that changed since.
    pub fn show_background(&mut self) {
        if !self.background_hidden() { return; }
        let Some(taken) = self.hidden_background.take() else { return };
        self.item_background_hidden &= !taken.item;
        self.background = taken.media;
        if let Some(s) = &mut self.segment { s.background |= taken.segment; }
        if let Some(before) = &mut self.before { Arc::make_mut(before).show_background(); }
    }

    /// Puts media on the background layer (a media cue), or clears it.
    pub fn set_background(&mut self, path: Option<String>) {
        self.background = path.map(|path| MediaLayer { path, from_song_slide: false });
    }

    pub(crate) fn set_slide_background(&mut self, path: String, from_song_slide: bool) {
        self.background = Some(MediaLayer { path, from_song_slide });
    }

    fn item_or_segment_background(&self) -> Option<&str> {
        self.item_background.as_deref().filter(|_| !self.item_background_hidden)
            .or_else(|| self.segment_background())
    }

    /// The background media on air.
    pub fn background(&self) -> Option<&str> {
        self.item_or_segment_background().or_else(|| self.background.as_ref().map(|layer| layer.path.as_str()))
    }

    /// The background F3 can hide now, also one that a card brings to an output by itself.
    pub fn background_on_air(&self) -> Option<&str> {
        self.background().or_else(|| {
            if self.presentation.id.is_empty() { return None; }
            self.lib.screens.iter().filter(|s| !s.stage).find_map(|s| self.screen_background(s).0)
        })
    }

    /// This background is on a screen now.
    pub fn shows_background(&self, path: &str) -> bool {
        !path.is_empty() && self.lib.screens.iter().any(|s| self.screen_background(s).0 == Some(path))
    }

    /// Per-output backgrounds are silent, and F3 hides them like the card's
    /// normal backdrop. A screen must never show another output's pending image.
    pub(crate) fn screen_background(&self, screen: &Screen) -> (Option<&str>, Option<[f32; 4]>) {
        let layers = self.screen_background_layers(screen);
        (layers.media.or(layers.song), layers.color)
    }

    fn screen_background_layers(&self, screen: &Screen) -> ScreenBackground<'_> {
        if screen.for_switcher() { return ScreenBackground::default(); } // the switcher puts the camera there
        if let Some(row) = self.look.as_ref().and_then(|l| l.screens.iter().find(|r| r.screen_id == screen.id)) {
            if !row.background { return ScreenBackground::default(); }
            if !self.item_background_hidden && let Some(design) = &row.design {
                if let Some(color) = design.background_color {
                    return ScreenBackground { color: Some(color), ..Default::default() };
                }
                if let Some(path) = design.background_path.as_deref() {
                    return ScreenBackground { media: Some(path), ..Default::default() };
                }
            }
        }
        if let Some(path) = self.item_or_segment_background() {
            return ScreenBackground { media: Some(path), ..Default::default() };
        }
        let media = self.background.as_ref().map(|layer| layer.path.as_str());
        let song = if self.background.as_ref().is_none_or(|layer| layer.from_song_slide) {
            self.song_scene(screen)
        } else { None };
        ScreenBackground { media, song, color: None }
    }

    /// The layers and filters of a background made of them ("latar:<id>"): the church's own or a ready one.
    pub(crate) fn recipe(&self, path: &str) -> Option<&background::Recipe> {
        let id = path.strip_prefix(background::PATH)?;
        self.lib.backgrounds.iter().find(|b| b.id == id).map(|b| &b.recipe).or_else(|| background::ready(id).map(|r| &r.recipe))
    }

    fn segment_background(&self) -> Option<&str> {
        self.segment.as_ref().filter(|s| s.background && !s.media.background_path.is_empty())
            .map(|s| s.media.background_path.as_str())
    }

    pub fn set_item_background(&mut self, path: Option<String>) {
        self.item_background = path;
        self.item_background_hidden = false;
        self.hidden_background = None;
        self.item_background_epoch += 1;
    }

    pub(crate) fn preview_source(&self, id: &str) -> Option<&Screen> {
        self.lib.screens.iter().find(|s| !s.stage && s.id == id)
    }

    /// Stage layout name per stage screen id.
    pub fn stage_layouts(&self) -> &HashMap<String, String> {
        &self.stage
    }

    /// The theme slide the current look applies on `screen`, if any, with its band.
    fn template_for(&self, screen: &Screen, now: Option<f64>) -> Option<Theme<'_>> {
        Self::look_theme(self.look.as_deref(), screen, self.style_revision, self.card_text(now))
    }

    /// What ready-made elements show from the rundown and the clock (1.77). Without a rundown only
    /// the title and the clock have a value. `now` is the frame time; without it no countdown shows.
    pub(crate) fn card_text(&self, now: Option<f64>) -> Card<'_> {
        let s = self.segment.as_ref();
        let (h, m, _) = crate::wall::now();
        let seconds = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map_or(0, |d| d.as_secs());
        let field = |f: fn(&crate::segment::LiveSegment) -> &str| s.map_or("", f);
        Card {
            sample: self.sample_text,
            speaker: field(|s| &s.speaker),
            topic: field(|s| &s.topic),
            segment: field(|s| &s.name),
            service: field(|s| &s.service),
            title: self.stage_title.as_deref().unwrap_or(&self.presentation.name),
            clock: (h, m),
            countdown: s.zip(now).and_then(|(s, now)| {
                let c = s.media.countdown.as_ref().filter(|_| s.show_timer(now))?;
                Some((s.left(now), c.finish_text.as_str()))
            }),
            turn: if self.sample_text { 0 } else { seconds / LINE_SECONDS },
        }
    }

    fn look_theme<'a>(look: Option<&'a Look>, screen: &Screen, revision: u64, card: Card<'a>) -> Option<Theme<'a>> {
        look.and_then(|l| {
                let s = l.screens.iter().find(|s| s.screen_id == screen.id)?;
                Some(Theme {
                    slide: s.template.as_ref()?,
                    band: s.band,
                    design: s.design.as_ref(),
                    look: if l.id.is_empty() { &l.name } else { &l.id },
                    revision,
                    card,
                })
            })
    }

    pub fn current(&self) -> Option<&Slide> {
        self.slide_at(self.index)
    }

    pub(crate) fn current_occurrence(&self) -> u32 {
        occurrence_at(&self.order, self.index)
    }

    /// The slide on air: none while the slide layer is cleared.
    pub fn on_air(&self) -> Option<&Slide> {
        if self.cleared { None } else { self.current() }
    }

    /// The slide that comes next: the following one, or the first one when this slide loops back
    /// (its completion), so the loop's first slide is prepared like any next one.
    pub fn upcoming(&self) -> Option<&Slide> {
        // Saved breaks use the simulated Next with their own layer revision.
        if self.start_pending || self.saved_pages.is_some() { return None; }
        let first = self
            .current()
            .and_then(|s| s.completion)
            .is_some_and(|c| c.target == model::CompletionTarget::First)
            && self.segment.as_ref().is_none_or(|s| s.timing.is_none());
        match self.enabled_from(0, 1).filter(|_| first) {
            Some(i) if i != self.index => self.slide_at(i),
            Some(_) => None, // a slide that loops to itself
            None => self.enabled_from(self.index as isize + 1, 1).and_then(|i| self.slide_at(i)),
        }
    }

    pub(crate) fn set_stage_next_item(&mut self, next: Option<&Show>) {
        self.stage_next_item = next.and_then(Show::held);
        let mut paths: Vec<String> = Vec::new();
        if let Some(show) = next {
            for screen in show.lib.screens.iter().filter(|s| !s.stage) {
                if let Some(path) = show.screen_background(screen).0
                    && !paths.iter().any(|p| p == path)
                {
                    paths.push(path.to_owned());
                }
            }
        }
        self.next_backgrounds = paths.into();
    }

    fn stage_upcoming(&self) -> Option<(&Slide, u64)> {
        self.upcoming().map(|slide| (slide, self.layer_revision())).or_else(|| {
            let next = self.stage_next_item.as_ref()?;
            Some((next.slide(), next.layer_revision))
        })
    }

    /// The layers as they are now, to restore with [`Show::restore`].
    pub fn layers(&self) -> Layers {
        self.layers_for(LayerChange::Snapshot)
    }

    pub(crate) fn layers_for(&self, change: LayerChange) -> Layers {
        let stage = if matches!(change, LayerChange::Preset) {
            self.lib.screens.iter().filter(|s| s.stage).map(|s| StageSelection {
                screen: s.id.clone(),
                layout: self.stage.get(&s.id).cloned(),
                automatic: self.stage_auto.contains(&s.id),
                manual: self.stage_manual.contains(&s.id),
                pending: self.replace_stage_on_take.contains(&s.id),
            }).collect()
        } else { Vec::new() };
        Layers {
            change,
            applied_background: None,
            stage,
            stage_cleared: self.stage_cleared,
            on_air: (!self.cleared && self.current().is_some())
                .then(|| (self.presentation.id.clone(), self.index)),
            look: self.look.clone(),
            look_choice: (self.look_auto, self.look_manual),
            card_style_epoch: self.card_style_epoch,
            pending_look: self.replace_pick_on_take,
            background: self.background.clone(),
            item_background: (self.item_background_epoch, self.item_background_hidden),
            held_background: self.before.as_ref().map(|held| (self.take, held.background_hidden())),
            cleared_background: self.cleared_background.clone(),
            hidden_background: self.hidden_background.clone(),
            timers: self.timers.clone(),
            stage_message: self.stage_message.clone(),
            audio: self.audio.clone(),
            segment: self.segment.clone(),
            props: self.props.clone(),
            graphic: self.graphic.clone(),
        }
    }

    fn restore_display(&mut self, l: &Layers, r: &mut Restored) {
        // Undoing a later pick also reinstates an outstanding card edit.
        // Once a new design or a different card has gone live, no older
        // history entry may silently revive the previous card's layout.
        if self.card_style_epoch != l.card_style_epoch { return; }
        self.replace_pick_on_take |= l.pending_look;
        // the look as it is now: Screens may have edited it since this step was taken
        let look = l.look.as_ref().map(|x| {
            if let Some((_, card)) = self.followed.as_ref().filter(|(_, card)| card.id == x.id) { return card.clone(); }
            if self.card_look(x) { return x.clone(); }
            self.looks.iter().find(|c| Arc::ptr_eq(c, x) || (!x.id.is_empty() && c.id == x.id))
                .or_else(|| self.looks.iter().find(|c| x.id.is_empty() && c.name == x.name))
                .unwrap_or(x).clone()
        });
        if !std::ptr::eq(
            look.as_deref().map_or(std::ptr::null(), |x| x),
            self.look.as_deref().map_or(std::ptr::null(), |x| x),
        ) {
            r.look = look.as_deref().map(|x| self.name_of(x));
            self.look = look;
        }
        for choice in &l.stage {
            let id = &choice.screen;
            if !self.lib.screens.iter().any(|s| s.stage && &s.id == id) {
                continue;
            }
            if let Some(name) = &choice.layout {
                if self.find_stage_layout(name).is_none() { continue; }
                if self.stage.get(id) != Some(name) {
                    self.stage.insert(id.clone(), name.clone());
                    r.stage_layouts.push((id.clone(), name.clone()));
                }
            } else {
                self.stage.remove(id);
            }
            self.stage_auto.remove(id);
            self.stage_manual.remove(id);
            if choice.automatic { self.stage_auto.insert(id.clone()); }
            if choice.manual { self.stage_manual.insert(id.clone()); }
            if choice.pending { self.replace_stage_on_take.insert(id.clone()); }
        }
        (self.look_auto, self.look_manual) = l.look_choice;
    }

    fn restore_timer(&mut self, timers: &[TimerState], name: &str) {
        let current = self.timers.iter().position(|t| t.name == name);
        if let Some(i) = current { self.timers.remove(i); }
        if let Some((i, timer)) = timers.iter().enumerate().find(|(_, t)| t.name == name) {
            // A timer touched more recently stays last, on the Stage display.
            let position = i.min(current.unwrap_or(self.timers.len()));
            self.timers.insert(position, timer.clone());
        }
    }

    fn restore_props(&mut self, l: &Layers, now: f64, r: &mut Restored) {
        if matches!(l.change, LayerChange::Snapshot) {
            for prop in &self.props {
                if !l.props.iter().any(|p| p.name == prop.name) {
                    r.props.push((prop.name.clone(), false));
                }
            }
            self.graphic = l.graphic.clone();
        } else if self.graphic.is_none() && let Some((graphic, start)) = &l.graphic
            && (graphic.seconds == 0 || now - start < graphic.seconds as f64)
        {
            // Keep the original expiry, but stale hide requests must not clear this take.
            let _ = self.take_graphic(graphic.clone(), *start);
        }
        let mut props = l.props.clone();
        for prop in &props {
            if !self.props.iter().any(|p| p.name == prop.name) {
                r.props.push((prop.name.clone(), true));
            }
        }
        if !matches!(l.change, LayerChange::Snapshot) {
            for prop in &self.props {
                if !props.iter().any(|p| p.name == prop.name) { props.push(prop.clone()); }
            }
        }
        self.props = props;
    }

    /// Puts back layers saved by [`Show::layers`] at `now`. The slide comes back (transitioning in)
    /// only when the same slide is still the current one and cleared: once the operator has moved
    /// on, undoing an earlier clear must not jump back.
    pub fn restore(&mut self, l: &Layers, now: f64) -> Restored {
        let mut r = Restored::default();
        if let LayerChange::Timer(name) = &l.change {
            self.restore_timer(&l.timers, name);
            r.timers.push(name.clone());
            return r;
        }
        let snapshot = matches!(l.change, LayerChange::Snapshot);
        if l.clears(Layer::Slide) && let Some((id, index)) = &l.on_air
            && self.cleared && &self.presentation.id == id && self.index == *index
        {
            self.cleared = false;
            self.previous = None;
            self.changed_at = now;
            r.slide = true;
        }
        // Undo F1 also restores a stage that was still visible after F2.
        let restore_stage = l.clears(Layer::All) && self.stage_cleared && !l.stage_cleared
            && (r.slide || l.on_air.is_none());
        if restore_stage { self.stage_cleared = false; }
        if l.display() { self.restore_display(l, &mut r); }
        if l.clears(Layer::Messages) && (snapshot || self.stage_message.is_none()) && l.stage_message != self.stage_message {
            self.stage_message = l.stage_message.clone();
            r.stage_message = Some(l.stage_message.clone());
        }
        if l.clears(Layer::Props) { self.restore_props(l, now, &mut r); }
        // Never bring the previous segment's music or logo into a later one.
        let same_segment = match (&l.segment, &self.segment) {
            (Some(old), Some(current)) => old.started == current.started && old.id == current.id && old.rundown == current.rundown,
            (None, None) => true,
            _ => false,
        };
        let background = snapshot || (l.clears(Layer::Background) || matches!(l.change, LayerChange::ShowBackground))
            && same_segment && self.item_background_epoch == l.item_background.0 && self.background == l.applied_background;
        let mut audio = l.clears(Layer::Audio) && (snapshot || self.audio.is_none())
            && (same_segment || !l.segment.as_ref().is_some_and(|s| s.music) && !self.segment.as_ref().is_some_and(|s| s.music));
        let before = self.background().map(str::to_owned);
        if background && self.item_background_epoch == l.item_background.0 {
            self.item_background_hidden = l.item_background.1;
            self.cleared_background = l.cleared_background.clone();
            self.hidden_background = l.hidden_background.clone();
            if let Some((take, hidden)) = l.held_background
                && take == self.take && let Some(held) = &mut self.before
                && hidden != held.background_hidden()
            {
                let held = Arc::make_mut(held);
                if hidden { held.clear(Layer::Background, now); } else { held.show_background(); }
            }
        }
        // A look can supply its own background when none was on air.
        if background || l.display() && self.card_style_epoch == l.card_style_epoch
            && self.item_background_epoch == l.item_background.0 && self.background == l.applied_background
        {
            self.background = l.background.clone();
        }
        if same_segment && let (Some(old), Some(current)) = (&l.segment, &mut self.segment) {
            if background && !matches!(l.change, LayerChange::Clear(Layer::All)) {
                current.background = old.background;
            }
            if audio { audio = current.restore_music(old); }
            if l.clears(Layer::All) && (r.slide || restore_stage) { current.restore_overlays(old); }
        }
        let after = self.background().map(str::to_owned);
        if before != after { r.background = Some(after); }
        if audio && l.audio != self.audio {
            self.audio = l.audio.clone();
            r.audio = Some(l.audio.clone());
        }
        if snapshot {
            for t in &l.timers {
                if !self.timers.iter().any(|x| x.name == t.name && x.left == t.left && x.since == t.since) {
                    r.timers.push(t.name.clone());
                }
            }
            self.timers.clone_from(&l.timers);
        }
        r
    }

    /// Match the occurrence as well as the source slide. An insertion into a short repeated
    /// chorus can make the first occurrence closer to the old index than the one on air.
    fn live_occurrence(&self, song: &Presentation, order: &[(usize, usize)]) -> Option<usize> {
        let live = self.current()?;
        let n = self.order[..self.index].iter().filter(|&&(g, s)|
            self.presentation.groups[g].slides[s].id == live.id).count();
        order.iter().enumerate().filter(|&(_, &(g, s))| song.groups[g].slides[s].id == live.id)
            .take(n + 1).last().map(|(i, _)| i)
    }

    fn lyric_candidate<'a>(&self, song: &'a Presentation) -> Option<&'a Slide> {
        // One liturgy cue can put every part of its page on the audience screen.
        if !self.presentation.liturgy_screen_id.is_empty() || !song.liturgy_screen_id.is_empty() { return None; }
        let order = playing_range(song, self.arrangement.as_deref(), &self.group_order, self.slide_range.as_ref());
        let (g, s) = order[self.live_occurrence(song, &order)?];
        Some(&song.groups[g].slides[s])
    }

    /// A different operator may have taken the edited slide since the client last saw telemetry.
    pub fn preserves_live_lyrics(&self, song: &Presentation) -> bool {
        self.presentation.id != song.id || self.on_air().is_none_or(|live| self.lyric_candidate(song) == Some(live))
    }

    /// Explicit approval may defer a correction, but never remove the live
    /// slide. Subsequent autosaves must preserve the approved words exactly.
    pub fn accepts_lyric_save(&self, song: &Presentation, for_next_take: bool) -> bool {
        if self.presentation.id != song.id { return true; }
        let Some(live) = self.on_air() else { return true };
        let Some(candidate) = self.lyric_candidate(song) else { return false; };
        if for_next_take {
            return matches!(self.presentation.library.as_str(), "Song" | "SING")
                && song.library == self.presentation.library && candidate.enabled && !live.id.is_empty();
        }
        if let Some(saved) = self.saved_pages.as_ref().filter(|p| p.revision != self.revision) {
            return self.lyric_candidate(&saved.presentation) == Some(candidate);
        }
        candidate == live
    }

    /// Apply a confirmed edit without restarting the transition or running slide actions again.
    pub fn replace(&mut self, presentation: Arc<Presentation>, revision: u64) {
        if presentation.id != self.presentation.id {
            return;
        }
        let Ok(presentation) = engine::bible::paginate(presentation, self.slide_range.as_ref()) else { return; };
        let order = playing_range(&presentation, self.arrangement.as_deref(), &self.group_order, self.slide_range.as_ref());
        if self.slide_range.is_some() && order.is_empty() { return; }
        let same = if let Some(current) = self.current()
            && let Some(page) = crate::import::canva::page_number(current)
        {
            // An earlier page can gain extra clicks without moving the
            // preacher. Prefer the same build and then that page's last build.
            let slide = |(g, s): (usize, usize)| &presentation.groups[g].slides[s];
            order.iter().position(|&pos| slide(pos).label == current.label)
                .or_else(|| order.iter().rposition(|&pos| crate::import::canva::page_number(slide(pos)) == Some(page)))
        } else {
            self.live_occurrence(&presentation, &order)
        };
        self.index = same.unwrap_or(self.index.min(order.len().saturating_sub(1)));
        if self.order != order { self.came_from = None; }
        self.order = order;
        self.reading = Reading::new(&presentation);
        self.presentation = presentation;
        self.revision = revision;
    }

    /// Ends the transition at once: the slide on air shows alone (an offscreen look ahead).
    pub fn settle(&mut self) {
        self.previous = None;
        self.before = None;
        self.waiting = false;
        self.pptx = None;
        self.changed_at = f64::NEG_INFINITY;
    }

    /// A new card can refer to the same song. It still gets its entrance.
    pub(crate) fn card_entrance(&mut self) {
        self.direct_lyric = false;
    }

    /// The effect latched for this take, including one inherited by a private song layout.
    pub fn active_entrance(&self) -> Entrance {
        if self.cleared { return Entrance::None; }
        self.animation.as_ref().map_or(Entrance::None, |l| l.entrance)
    }

    /// How far the current transition is, 0..1. Subsequent motion is a readable hold.
    pub fn transition_progress(&self, now: f64) -> f32 {
        self.audience_transition(now, 0, true, !self.cleared).1
    }

    /// Whether the slide layer of this look's screens drops the boxes behind slide text.
    fn plain_text(&self, screen: &Screen) -> bool {
        Self::plain_for(self.look.as_deref(), screen)
    }

    fn plain_for(look: Option<&Look>, screen: &Screen) -> bool {
        look.is_some_and(|l| {
            let design = l.screens.iter().find(|r| r.screen_id == screen.id).and_then(|r| r.design.as_ref());
            design.and_then(|d| d.text_backdrop).unwrap_or(l.text_backdrop) == TextBackdrop::Soften
        })
    }

    fn stage_entry(&self, screen: &Screen, now: f64) -> Option<(renderer::TextGroup, renderer::TextOrder, f32)> {
        use renderer::{TextGroup, TextOrder};
        if self.stage_cleared || !matches!(self.presentation.library.as_str(), "Song" | "SING")
            || kind(&self.presentation, self.on_air()?) != Some(Kind::Lyrics) { return None; }
        let row = self.animation.as_ref()?.screens.iter().find(|s| s.screen_id == screen.id)?;
        let motion = row.design.as_ref()?.motion.as_ref()?;
        if matches!(motion.entrance, Entrance::None | Entrance::Off) { return None; }
        let (transition, p) = self.output_transition(Some(&screen.id), now, screen.height, true, true);
        if p >= 1. { return None; }
        match transition {
            Transition::Reveal(g, o) => Some((g, o, p)),
            Transition::Enter(rise) => Some((if rise > 0. { TextGroup::Rise } else { TextGroup::Fade }, TextOrder::Start, p)),
            _ => None,
        }
    }

    /// The clock belongs to the take. A fast next cue replaces an unfinished entrance.
    fn audience_transition(&self, now: f64, height: u32, quiet: bool, text: bool) -> (Transition, f32) {
        self.output_transition(None, now, height, quiet, text)
    }

    fn output_transition(&self, screen: Option<&str>, now: f64, height: u32, quiet: bool, text: bool) -> (Transition, f32) {
        use model::{AfterMotion, MotionAmount, RevealDirection};
        use renderer::{TextGroup, TextOrder};
        let regular = (self.transition.0, self.progress(now));
        let Some(look) = self.animation.as_deref().filter(|_| quiet && text) else { return regular; };
        let local = screen.and_then(|id| look.screens.iter().find(|s| s.screen_id == id))
            .and_then(|s| s.design.as_ref()?.motion.as_ref());
        let order = match local.map_or(look.reveal_direction, |m| m.direction) {
            RevealDirection::Start => TextOrder::Start,
            RevealDirection::Center => TextOrder::Center,
            RevealDirection::End => TextOrder::End,
        };
        let (transition, base) = match local.map_or(look.entrance, |m| m.entrance) {
            Entrance::Lines => (Transition::Reveal(TextGroup::Line, order), REVEAL_SECS),
            Entrance::Words => (Transition::Reveal(TextGroup::Word, order), REVEAL_SECS),
            Entrance::Characters => (Transition::Reveal(TextGroup::Character, order), REVEAL_SECS),
            Entrance::FocusCharacters => (Transition::Reveal(TextGroup::FocusCharacters, order), REVEAL_SECS),
            Entrance::FocusWords => (Transition::Reveal(TextGroup::FocusWords, order), REVEAL_SECS),
            Entrance::PopWords => (Transition::Reveal(TextGroup::PopWords, order), REVEAL_SECS),
            Entrance::WaveCharacters => (Transition::Reveal(TextGroup::WaveCharacters, order), REVEAL_SECS),
            Entrance::SlideLines => (Transition::Reveal(TextGroup::SlideLines, order), REVEAL_SECS),
            Entrance::ZoomLines => (Transition::Reveal(TextGroup::ZoomLines, order), REVEAL_SECS),
            Entrance::LightSweep => (Transition::Reveal(TextGroup::LightSweep, order), REVEAL_SECS),
            Entrance::UnveilLines => (Transition::Reveal(TextGroup::UnveilLines, order), REVEAL_SECS),
            Entrance::CurtainLines => (Transition::Reveal(TextGroup::CurtainLines, order), REVEAL_SECS),
            Entrance::GatherLines => (Transition::Reveal(TextGroup::GatherLines, order), REVEAL_SECS),
            Entrance::CascadeLetters => (Transition::Reveal(TextGroup::CascadeLetters, order), REVEAL_SECS),
            Entrance::SwingWords => (Transition::Reveal(TextGroup::SwingWords, order), REVEAL_SECS),
            Entrance::BounceWords => (Transition::Reveal(TextGroup::BounceWords, order), REVEAL_SECS),
            Entrance::FoldWords => (Transition::Reveal(TextGroup::FoldWords, order), REVEAL_SECS),
            Entrance::ScatterLetters => (Transition::Reveal(TextGroup::ScatterLetters, order), REVEAL_SECS),
            Entrance::ElasticLines => (Transition::Reveal(TextGroup::ElasticLines, order), REVEAL_SECS),
            Entrance::Fade => (Transition::Enter(0.), ENTRANCE_SECS),
            Entrance::Rise => (Transition::Enter(height as f32 * ENTRANCE_RISE), ENTRANCE_SECS),
            // The column moves by itself (carousel.rs). What it replaces, and a stage lyric, fade.
            Entrance::Carousel => {
                let ms = local.map_or(look.entrance_duration_ms.unwrap_or(0), |m| m.duration_ms);
                return (Transition::Enter(0.), self.progress_over(now, carousel::secs(ms)));
            }
            Entrance::None | Entrance::Off => return regular,
        };
        let duration = local.map(|m| m.duration_ms).unwrap_or_else(|| look.entrance_duration_ms.unwrap_or(0));
        let mut secs = if duration == 0 { base } else { duration.clamp(100, 10000) as f64 / 1000. };
        if local.is_some_and(|m| m.adaptive) {
            // Keep the operator's chosen duration as an upper bound.
            let letters = self.on_air().into_iter().flat_map(|s| &s.elements).filter_map(|e| {
                if let ModelElement::Text(t) = e { Some(t.text.chars()) } else { None }
            }).flatten().take(96).count();
            secs = secs.min((1.8 - 0.012 * letters as f64).clamp(0.48, 1.44));
        }
        let after = local.map_or(look.after_motion, |m| m.after);
        let elapsed = now - self.changed_at - secs;
        if elapsed <= 0. || !elapsed.is_finite() || after == AfterMotion::None {
            return (transition, self.progress_over(now, secs));
        }
        // One quiet movement and a stable hold. The next take always interrupts it immediately.
        let t = (elapsed / DRIFT_SECS).min(1.) as f32;
        let amount = t * t * (3. - 2. * t) * match local.map_or(look.motion_amount, |m| m.amount) {
            MotionAmount::Subtle => 0.02,
            MotionAmount::Standard => 0.04,
            MotionAmount::Dramatic => 0.07,
        };
        let (scale, dy) = match after {
            AfterMotion::Grow => (1. + amount, 0.),
            AfterMotion::Shrink => (1. - amount, 0.),
            AfterMotion::Up => (1., -amount / 2.),
            AfterMotion::Down => (1., amount / 2.),
            AfterMotion::None => unreachable!(),
        };
        (Transition::Drift { scale, dy }, 1.)
    }

    /// How far a transition of `secs` from the last change would be at `now`, 0..1.
    fn progress_over(&self, now: f64, secs: f64) -> f32 {
        ((now - self.changed_at) / secs).clamp(0.0, 1.0) as f32
    }

    fn progress(&self, now: f64) -> f32 {
        if self.direct_lyric || self.transition.1 <= 0.0 {
            1.0
        } else {
            ((now - self.changed_at) / self.transition.1).clamp(0.0, 1.0) as f32
        }
    }
}

fn new_stage_timer_run() -> u64 {
    static NEXT: LazyLock<AtomicU64> = LazyLock::new(|| AtomicU64::new(RandomState::new().hash_one(0u8)));
    loop {
        let id = NEXT.fetch_add(1, Ordering::Relaxed);
        if id != 0 { return id; }
    }
}

fn has_picture(slide: &Slide) -> bool {
    slide.elements.iter().any(|e| matches!(e, ModelElement::Image { .. } | ModelElement::Video { .. }))
}

fn lyric_text(slide: &Slide) -> bool {
    !slide.elements.is_empty() && slide.elements.iter().all(|e| matches!(e, ModelElement::Text(_)))
}

fn wipe_fraction(dir: renderer::Direction, p: f32, [x,y,w,h]: [f32;4],
    [left,top,width,height]: [f32;4], screen: &Screen) -> f32 {
    use renderer::Direction;
    let (sw, sh) = (screen.width.max(1) as f32, screen.height.max(1) as f32);
    match dir {
        Direction::Left => (left + width * (x + w*p)) / sw,
        Direction::Right => 1. - (left + width * (x + w*(1.-p))) / sw,
        Direction::Top => (top + height * (y + h*p)) / sh,
        Direction::Bottom => 1. - (top + height * (y + h*(1.-p))) / sh,
    }.clamp(0.,1.)
}

/// ProPresenter's transition by name and direction. Ones not built yet dissolve.
fn transition(t: &model::Transition) -> Transition {
    use renderer::{Direction, Mask};
    let pattern = |mask| Transition::Pattern {
        mask,
        inward: t.direction.as_deref() == Some("in"),
        spokes: t.direction.as_deref().and_then(|s| s.parse().ok())
            .filter(|n| matches!(n, 1 | 2 | 3 | 4 | 8)).unwrap_or(4),
        rect: [0., 0., 1., 1.],
    };
    let side = |default: Direction| match t.direction.as_deref() {
        Some(d) if d.starts_with("top") => Direction::Top, // diagonals take their vertical side
        Some(d) if d.starts_with("bottom") => Direction::Bottom,
        Some("left") => Direction::Left,
        Some("right") => Direction::Right,
        _ => default,
    };
    let gray = 0.2158; // sRGB 128 in linear light
    match t.name.to_lowercase().as_str() {
        "" | "cut" => Transition::Cut,
        "fade" => Transition::Fade,
        "fade gray" | "fade grey" => Transition::FadeThrough([gray, gray, gray, 1.0]),
        "fade black" => Transition::FadeThrough([0.0, 0.0, 0.0, 1.0]),
        "fade white" => Transition::FadeThrough([1.0, 1.0, 1.0, 1.0]),
        "wipe" => Transition::Wipe(side(Direction::Left)),
        "fly in" => Transition::FlyIn(side(Direction::Top)),
        "push" => Transition::Push(side(Direction::Right)),
        "pull" => Transition::Pull(side(Direction::Right)),
        "iris" => Transition::Iris,
        "box" => pattern(Mask::Box),
        "circle" => pattern(Mask::Circle),
        "diamond" => pattern(Mask::Diamond),
        "plus" => pattern(Mask::Plus),
        "wheel" => pattern(Mask::Wheel),
        "wedge" => pattern(Mask::Wedge),
        "split horizontal" => pattern(Mask::SplitHorizontal),
        "split vertical" => pattern(Mask::SplitVertical),
        "blinds horizontal" => pattern(Mask::BlindsHorizontal),
        "blinds vertical" => pattern(Mask::BlindsVertical),
        "checker across" => pattern(Mask::CheckerAcross),
        "checker down" => pattern(Mask::CheckerDown),
        // shortcut: ProPresenter stores no direction for their Cube; the new face from the right is a guess, compare against ProPresenter on the PC
        "cube" => Transition::Cube(side(Direction::Right)),
        "door" => Transition::Door,
        _ => Transition::Dissolve,
    }
}

/// A look's theme slide on one screen and the band behind its text (decisions E1, E3).
#[derive(Clone, Copy)]
pub struct Theme<'a> {
    pub slide: &'a Slide,
    pub band: model::Band,
    design: Option<&'a model::ScreenDesign>,
    look: &'a str,
    revision: u64,
    /// Show::card_text: the values bound text boxes take.
    card: Card<'a>,
}

/// How long each line of a Lines text stays (TextField::Lines).
const LINE_SECONDS: u64 = 8;

/// The values a ready-made element's text can show (Show::card_text).
#[derive(Clone, Copy, Hash, Default, PartialEq, Debug)]
pub(crate) struct Card<'a> {
    /// The editor's still: each box keeps its own words, and Lines shows its first line.
    sample: bool,
    speaker: &'a str,
    topic: &'a str,
    segment: &'a str,
    service: &'a str,
    title: &'a str,
    /// Local hours and minutes.
    clock: (u32, u32),
    /// Seconds left on the live segment's countdown, and its finish text for zero.
    countdown: Option<(u32, &'a str)>,
    /// Which line a Lines text shows: seconds since 1970 over LINE_SECONDS.
    turn: u64,
}

fn shows(theme: &Slide, field: model::TextField) -> bool {
    theme.elements.iter().any(|e| matches!(e, ModelElement::Text(t) if t.field == field))
}

impl Card<'_> {
    /// Only what `theme` shows, so a clock or a turn of lines elsewhere does not draw it again.
    fn used(self, theme: &Slide) -> Self {
        let uses = |f| shows(theme, f);
        Self {
            clock: if uses(model::TextField::Clock) { self.clock } else { (0, 0) },
            countdown: if uses(model::TextField::Countdown) { self.countdown } else { None },
            turn: if uses(model::TextField::Lines) { self.turn } else { 0 },
            ..self
        }
    }
}

/// Whether a theme slide has a text box that shows a rundown value.
fn binds_text(theme: &Slide) -> bool {
    theme.elements.iter().any(|e| matches!(e, ModelElement::Text(t) if t.field != model::TextField::Typed))
}

/// The first letters of a name's first and last words, titles such as "Pdt." or "Dr." left out.
fn initials(name: &str) -> String {
    let words: Vec<&str> = name.split_whitespace().filter(|w| !w.ends_with('.')).collect();
    let first = |w: Option<&&str>| w.and_then(|w| w.chars().next()).into_iter().flat_map(char::to_uppercase);
    first(words.first()).chain(if words.len() > 1 { first(words.last()) } else { first(None) }).collect()
}

/// Fixed text boxes that show a rundown value take it from `card`. A box whose value is empty is
/// left out; so is a whole ready-made element, its shapes too, when every such box in it is empty.
/// The editor's still keeps each box's words and shows the first line of a Lines text.
fn bind_text(slide: &mut Slide, card: Card) {
    let mut bound: Vec<(String, bool)> = Vec::new();
    for e in &mut slide.elements {
        let ModelElement::Text(t) = e else { continue };
        if t.field == model::TextField::Typed || card.sample && t.field != model::TextField::Lines { continue; }
        let value = match t.field {
            model::TextField::Typed => continue,
            model::TextField::Speaker => card.speaker.to_owned(),
            model::TextField::Topic => card.topic.to_owned(),
            model::TextField::Segment => card.segment.to_owned(),
            model::TextField::Initials => initials(card.speaker),
            model::TextField::Title => card.title.to_owned(),
            model::TextField::Service => card.service.to_owned(),
            model::TextField::Clock => crate::wall::short_time(card.clock.0, card.clock.1, 0),
            model::TextField::Countdown => card.countdown
                .map_or(String::new(), |(left, finish)| if left == 0 { finish.to_owned() } else { duration_text(left) }),
            model::TextField::Lines => {
                let lines: Vec<&str> = t.text.lines().map(str::trim).filter(|l| !l.is_empty()).collect();
                lines.get((card.turn % lines.len().max(1) as u64) as usize).map_or(String::new(), |l| (*l).to_owned())
            }
        };
        t.text = value.trim().to_owned();
        bound.push((t.group.clone(), !t.text.is_empty()));
    }
    let hidden: Vec<&str> = bound.iter()
        .filter(|(g, _)| !g.is_empty() && !bound.iter().any(|(h, shown)| h == g && *shown))
        .map(|(g, _)| g.as_str()).collect();
    slide.elements.retain(|e| match e {
        ModelElement::Text(t) => !(t.field != model::TextField::Typed && t.text.is_empty()) && !hidden.contains(&t.group.as_str()),
        ModelElement::Shape { style: Some(s), .. } => !hidden.contains(&s.group.as_str()),
        ModelElement::Image { group, .. } => !hidden.contains(&group.as_str()),
        _ => true,
    });
}

/// Bind text first. Hiding a reference must leave the verse in its original slot.
pub(crate) fn themed_visible(slide: &Slide, theme: &Slide, hidden: &[u32]) -> Slide {
    let mut visible = themed(slide, theme);
    if !hidden.is_empty() {
        let mut at = 0;
        visible.elements.retain(|_| {
            let show = !hidden.contains(&at);
            at += 1;
            show
        });
    }
    visible
}

/// `slide` restyled by a look's theme slide, as ProPresenter applies a theme to a screen: the theme's
/// text boxes take the slide's text (matched by name, else in drawing order) in the theme's style and
/// place; the theme's other elements are drawn as they are; the slide's own shapes and images are
/// left out. A slide without text shows nothing on that screen.
// shortcut: whether ProPresenter still draws the theme's graphics for a slide without text is unverified; compare on the PC
pub(crate) fn themed(slide: &Slide, theme: &Slide) -> Slide {
    let texts: Vec<&model::TextBox> = slide
        .elements
        .iter()
        .filter_map(|e| match e {
            ModelElement::Text(t) if !t.text.trim().is_empty() => Some(t),
            _ => None,
        })
        .collect();
    if texts.is_empty() {
        return Slide {
            elements: Vec::new(),
            ..slide.clone()
        };
    }
    let scripture = texts.iter().find(|t| t.name == engine::bible::VERSE_BOX)
        .zip(texts.iter().find(|t| t.name == engine::bible::REFERENCE_BOX));
    let slots: Vec<_> = if scripture.is_some() {
        theme.elements.iter().enumerate().filter_map(|(i, e)| match e {
            ModelElement::Text(t) if t.name != model::FIXED_TEMPLATE_TEXT => Some((i, t)), _ => None,
        }).collect()
    } else { Vec::new() };
    // a ready-made element's boxes are named for the verse and the reference: they win over a look's older boxes
    let named = |name: &str| slots.iter().find(|(_, t)| t.name == name).map(|(i, _)| *i);
    let ref_slot = named(engine::bible::REFERENCE_BOX).or_else(|| slots.iter().find(|(_, t)| {
        let name = t.name.to_lowercase();
        name.contains("ref") || name.contains("rujuk")
    }).map(|(i, _)| *i)).or_else(|| slots.iter().min_by(|(_, a), (_, b)| {
        a.size.total_cmp(&b.size).then_with(|| b.rect[1].total_cmp(&a.rect[1]))
    }).map(|(i, _)| *i));
    let verse_slot = named(engine::bible::VERSE_BOX).or_else(|| slots.iter().filter(|(i, _)| Some(*i) != ref_slot)
        .max_by(|(_, a), (_, b)| (a.rect[2] * a.rect[3]).total_cmp(&(b.rect[2] * b.rect[3])))
        .map(|(i, _)| *i));
    let mut used = vec![false; texts.len()];
    let elements = theme
        .elements
        .iter()
        .enumerate()
        .map(|(slot, e)| match e {
            ModelElement::Text(t) if t.name == model::FIXED_TEMPLATE_TEXT => e.clone(),
            ModelElement::Text(t) if let Some((verse, reference)) = scripture => {
                let mut out = t.clone();
                (out.name, out.text) = if slots.len() == 1 && t.name != engine::bible::REFERENCE_BOX {
                    (verse.name.clone(), format!("{}\n{}", verse.text, reference.text))
                } else if Some(slot) == ref_slot {
                    (reference.name.clone(), reference.text.clone())
                } else if Some(slot) == verse_slot {
                    (verse.name.clone(), verse.text.clone())
                } else { (t.name.clone(), String::new()) };
                ModelElement::Text(out)
            }
            ModelElement::Text(t) => {
                let by_name = texts
                    .iter()
                    .enumerate()
                    .position(|(i, s)| !used[i] && !t.name.is_empty() && s.name == t.name);
                let index = by_name.or_else(|| used.iter().position(|u| !u));
                let mut styled = t.clone();
                styled.text = index.map_or(String::new(), |i| {
                    used[i] = true;
                    texts[i].text.clone()
                });
                ModelElement::Text(styled)
            }
            other => other.clone(),
        })
        .collect();
    Slide {
        elements,
        size: theme.size,
        background: theme.background,
        ..slide.clone()
    }
}

/// `slide` without the dark boxes and bars drawn behind its text, for a look whose backdrop replaces
/// them: dark shapes under half the slide, drawn before a text box that sits on them. The church's
/// lyric slides use an 85 % black box (1676 x 425) or one black bar per line.
fn without_text_boxes(slide: &Slide) -> Slide {
    let area = |r: &[f32; 4]| r[2].max(0.0) * r[3].max(0.0);
    let overlap = |a: &[f32; 4], b: &[f32; 4]| {
        let w = (a[0] + a[2]).min(b[0] + b[2]) - a[0].max(b[0]);
        let h = (a[1] + a[3]).min(b[1] + b[3]) - a[1].max(b[1]);
        w.max(0.0) * h.max(0.0)
    };
    let texts: Vec<(usize, [f32; 4])> = slide
        .elements
        .iter()
        .enumerate()
        .filter_map(|(i, e)| match e {
            ModelElement::Text(t) if !t.text.trim().is_empty() => Some((i, t.rect)),
            _ => None,
        })
        .collect();
    let half = slide.size[0] * slide.size[1] / 2.0;
    let behind_text = |i: usize, e: &ModelElement| match e {
        ModelElement::Shape { rect, color, .. } => {
            color[..3].iter().all(|c| *c <= 0.25)
                && area(rect) < half
                && texts
                    .iter()
                    .any(|(j, t)| *j > i && overlap(rect, t) >= 0.5 * area(rect).min(area(t)))
        }
        _ => false,
    };
    Slide {
        elements: slide
            .elements
            .iter()
            .enumerate()
            .filter(|(i, e)| !behind_text(*i, e))
            .map(|(_, e)| e.clone())
            .collect(),
        ..slide.clone()
    }
}

pub(crate) fn picture_slide(slide: &Slide) -> bool {
    slide.playback.is_some() || (slide.elements.iter().any(|e| matches!(e,
        ModelElement::Image { .. } | ModelElement::Video { .. })) &&
        !slide.elements.iter().any(|e| matches!(e, ModelElement::Text(t) if !t.text.trim().is_empty())))
}

/// Map the whole page in one transform so shapes and photos in a deck stay
/// aligned. A standalone card already has fit/fill baked in, so its rectangle
/// replaces that fit exactly. Clipping occurs at the output boundary.
fn position_picture(
    page: &mut renderer::Slide, videos: &mut [(MediaId, [f32; 4], f32)],
    screen: &Screen, design: Option<&model::ScreenDesign>, source: &Slide,
) {
    let (w, h) = (screen.width as f32, screen.height as f32);
    let standalone = source.playback.is_some();
    // PDF and PowerPoint pages have a source text layer, even on pages
    // without words. Preserve their proportions unless the operator placed
    // the page explicitly. The same rule applies without a display preset.
    let custom = design.and_then(|d| d.picture_rect);
    let fit = design.and_then(|d| d.picture_fill).or_else(|| {
        (!standalone && custom.is_none() && (source.source_text.is_some()
            || crate::import::pptx_page(source).is_some())).then_some(false)
    });
    let rect = if let Some(fill) = fit {
        // The native fit has already accounted for rotation and pixel aspect.
        // Keep that ratio even if the example used to edit the preset differed.
        let [iw, ih] = if standalone {
            let image = page.elements.iter().find_map(|e| match e {
                Element::Image { rect, .. } | Element::Watermark { rect, .. } => Some(*rect),
                _ => None,
            }).or_else(|| videos.first().map(|v| v.1));
            let Some([_, _, iw, ih]) = image else { return; };
            [iw, ih]
        } else { source.size };
        if iw <= 0. || ih <= 0. { return; }
        let scale = if fill { (w / iw).max(h / ih) } else { (w / iw).min(h / ih) };
        let (sx, sy) = (iw * scale / w, ih * scale / h);
        [(1. - sx) * 0.5, (1. - sy) * 0.5, sx, sy]
    } else if let Some(rect) = custom { rect } else { return; };
    let [x, y, sx, sy] = rect;
    let place = |r: &mut [f32; 4]| {
        *r = if standalone {
            [x*w, y*h, sx*w, sy*h]
        } else {
            [x*w + r[0]*sx, y*h + r[1]*sy, r[2]*sx, r[3]*sy]
        };
    };
    for (_, r, _) in videos { place(r); }
    page.id = key((page.id, rect.map(f32::to_bits)));
    for element in &mut page.elements {
        match element {
            renderer::Element::Image { rect, .. } | renderer::Element::Watermark { rect, .. }
            | renderer::Element::Layer { rect, .. } | renderer::Element::Rect { rect, .. }
            | renderer::Element::RoundedRect { rect, .. } => place(rect),
            renderer::Element::Text { .. } => {}
        }
    }
}

/// Converted slides and loaded media, per screen, kept across frames.
#[derive(Default)]
pub struct Cache {
    pub stage_indonesian: bool,
    speaker_clock: Option<(f64, f64)>,
    pub(crate) draft_speaker: Option<api::pb::SpeakerPosition>,
    slides: HashMap<u64, renderer::Slide>,
    slide_order: VecDeque<u64>,
    media: Media,
    videos: crate::videos::Videos,
    pub checked: crate::check::CheckedFiles,
    /// Media generation the converted slides were made in.
    slides_generation: u64,
    /// Slides still to warm: (slide index, screen id), next one last.
    warm_queue: Vec<(usize, String)>,
    preload_resume: usize,
    /// The background on screen, kept while a newly requested one is still opening.
    shown_background: HashMap<String, Fill>,
    /// Backgrounds made of layers that a screen shows or shows next, with when each was last asked for.
    made: HashMap<String, (MediaId, Arc<background::Recipe>, f64)>,
    /// Since when a camera behind the lyrics is asked for a picture, and when it was last asked.
    cameras: HashMap<String, (std::time::Instant, std::time::Instant)>,
    /// The last take each screen has shown with its pictures. A new design or a file that opens
    /// again then never brings an older slide back.
    shown_take: HashMap<String, u64>,
    /// A screen drew the show before the take, since the last [`Show::drawn`].
    pub waiting: bool,
    stage_video_left: Option<u32>,
    draft_video_left: Option<u32>,
    draft_background_ms: Option<u32>,
    /// The lyric column on each output that shows one.
    columns: HashMap<u64, carousel::Column>,
    last_video_prune: f64,
    /// The slide on air and when it went live, as video_end last saw it.
    live: Option<(String, f64)>,
}

const CONVERTED_SLIDES: usize = 512;

fn band_key(b: model::Band) -> (u8, [u32; 4], [u32; 3]) {
    match b {
        model::Band::None => (0, [0; 4], [0; 3]),
        model::Band::Soft { color } => (1, color.unwrap_or_default().map(f32::to_bits), [0; 3]),
        model::Band::Solid { color, radius, padding } => boxed_key(2, color, radius, padding),
        model::Band::Glass { color, radius, padding } => boxed_key(3, color, radius, padding),
        model::Band::Ribbon { color, radius, padding } => boxed_key(4, color, radius, padding),
    }
}

/// The theme's box, boxes per line or glass behind the text of `s`, drawn at `scale` output pixels per
/// slide pixel: behind every line of a translated lyric, else behind the theme's main text.
pub(crate) fn style_band(s: &mut renderer::Slide, band: model::Band, scale: f32, lyric: bool) {
    let (mode, color, radius, padding) = match band {
        model::Band::Solid { color, radius, padding } => (renderer::BandMode::Box, color, radius, padding),
        model::Band::Ribbon { color, radius, padding } => (renderer::BandMode::Lines, color, radius, padding),
        model::Band::Glass { color, radius, padding } => (renderer::BandMode::Glass, color, radius, padding),
        model::Band::None | model::Band::Soft { .. } => return,
    };
    // slide pixels to this output's: the band keeps its look on every screen size
    let [x, y] = padding.map_or([-1.0; 2], |p| p.map(|v| v * scale));
    let band = |style: &mut renderer::Style| {
        style.band = slides::linear(color);
        style.band_shape = Some([x, y, radius * scale]);
        style.band_mode = mode;
    };
    if lyric {
        for element in &mut s.elements {
            if let renderer::Element::Text { style, .. } = element { band(style); }
        }
        return;
    }
    // the box goes around the theme's main text: its largest text box
    let area = |e: &renderer::Element| match e {
        renderer::Element::Text { rect, text, .. } if !text.trim().is_empty() => rect[2] * rect[3],
        _ => -1.0,
    };
    if let Some(renderer::Element::Text { style, .. }) = s
        .elements
        .iter_mut()
        .filter(|e| area(e) >= 0.0)
        .max_by(|a, b| area(a).total_cmp(&area(b)))
    {
        band(style);
    }
}

fn boxed_key(kind: u8, color: [f32; 4], radius: f32, padding: Option<[f32; 2]>) -> (u8, [u32; 4], [u32; 3]) {
    let [x, y] = padding.unwrap_or([-1.0; 2]);
    (kind, color.map(f32::to_bits), [x, y, radius].map(f32::to_bits))
}

fn key(parts: impl Hash) -> u64 {
    let mut h = std::collections::hash_map::DefaultHasher::new();
    parts.hash(&mut h);
    h.finish()
}

/// A decoded image can arrive after the first pass, or be replaced without
/// editing the slide. The GPU caches finished layers by id, even empty ones.
/// Keep the conversion key stable and change only the rendered layer's key.
fn layer_key(mut id: u64, elements: &[Element]) -> u64 {
    for (index, element) in elements.iter().enumerate() {
        if let Element::Image { media, .. } | Element::Watermark { media, .. } = element {
            id = key((id, index, media));
        }
    }
    id
}

/// A card can be trimmed after its first frame was preloaded. Address the
/// decoder and its audio by source range, so the next take uses the new edit.
fn slide_video_key(slide: &Slide, path: &str, looping: bool) -> String {
    video_key(media_owner(slide, path), slide.playback.unwrap_or_default(), path, looping)
}

/// A video or sound of Google Slides belongs to its deck. The next click on the page shows a new
/// slide with the same file, and it plays on.
fn media_owner<'s>(slide: &'s Slide, path: &str) -> &'s str {
    if crate::import::canva::plays_on(slide, path) {
        slide.id.rsplit_once("-s").map_or(&slide.id, |(deck, _)| deck)
    } else { &slide.id }
}

/// `path` started on the slide before this one, and goes on.
fn continues(before: Option<&Slide>, slide: &Slide, path: &str) -> bool {
    before.is_some_and(|b| b.id != slide.id && media_owner(b, path) == media_owner(slide, path)
        && b.elements.iter().any(|e| matches!(e, ModelElement::Video { path: p, .. } if p == path)))
}

fn video_key(id: &str, p: model::MediaPlayback, path: &str, looping: bool) -> String {
    format!("slide:{id}:{}:{:?}:{looping}:{path}", p.start_ms, p.end_ms)
}

/// The file of a video's key: a background's ("bg:") or a slide's (`video_key`).
pub fn video_path(key: &str) -> Option<&str> {
    key.strip_prefix("bg:").or_else(|| {
        let key = key.strip_prefix("slide:")?;
        [":false:", ":true:"].iter().find_map(|looping| key.split_once(looping)).map(|(_, path)| {
            if crate::laptop::share_in(path).is_some() { crate::laptop::KEY } else { path }
        })
    })
}

impl Cache {
    /// `slide` for `screen`, restyled by the screen's theme slide when its look has one, and whether
    /// it is complete (no image it shows is still decoding). Only complete slides are kept; an
    /// incomplete one gets its own id, so its layer is never mistaken for the finished one.
    fn slide(
        &mut self,
        slide: &Slide,
        revision: u64,
        screen: &Screen,
        template: Option<Theme>,
        plain: bool,
    ) -> (renderer::Slide, bool) {
        self.slide_part(slide, revision, screen, template, plain, slides::Part::Whole)
    }

    fn slide_part(
        &mut self,
        slide: &Slide,
        revision: u64,
        screen: &Screen,
        template: Option<Theme>,
        plain: bool,
        part: slides::Part,
    ) -> (renderer::Slide, bool) {
        if self.slides_generation != self.media.generation {
            // an image was unloaded: converted slides may name it; converting again is cheap
            self.forget_slides();
            self.slides_generation = self.media.generation;
        }
        let template = template.filter(|_| !picture_slide(slide));
        let id = key((
            &slide.id,
            revision,
            // An unthemed layer is independent of the destination. The same
            // text or artwork at the same resolution needs one GPU texture,
            // even on two routes. Template designs and overrides remain
            // isolated. Picture placement is keyed after conversion.
            template.map(|_| &screen.id),
            (screen.width, screen.height), // a preview of the screen lays out at its own size
            template.map(|t| (t.look, &t.slide.id, t.revision)),
            template.map(|t| band_key(t.band)),
            (plain, part),
            template.filter(|t| binds_text(t.slide)).map(|t| t.card.used(t.slide)),
        ));
        if let Some(s) = self.slides.get(&id) {
            return (s.clone(), true);
        }
        let design = template.and_then(|t| t.design);
        let mut restyled = template.map(|t| themed_visible(slide, t.slide, design.map_or(&[], |d| &d.layers.hidden)));
        if let (Some(s), Some(t)) = (&mut restyled, template) {
            bind_text(s, t.card);
        }
        let plain = plain.then(|| without_text_boxes(restyled.as_ref().unwrap_or(slide)));
        let (mut s, complete) = slides::render_part(
            plain.as_ref().or(restyled.as_ref()).unwrap_or(slide),
            id,
            screen.width as f32,
            screen.height as f32,
            &mut self.media,
            design,
            part,
        );
        if let Some(t) = template.filter(|_| part != slides::Part::Still) {
            style_band(&mut s, t.band, screen.height as f32 / slide.size[1].max(1.0), slide.lyric_languages.is_some());
        }
        // What stays behind a carousel is often the same on every slide: one layer for all of them.
        let same = (part == slides::Part::Still).then(|| key((format!("{:?}", s.elements), complete, screen.width, screen.height)));
        let (mut s, complete) = self.cache_slide(s, complete);
        if let Some(same) = same {
            s.id = same;
            if let Some(kept) = self.slides.get_mut(&id) { kept.id = same; }
        }
        (s, complete)
    }

    fn cache_slide(&mut self, mut s: renderer::Slide, complete: bool) -> (renderer::Slide, bool) {
        let id = s.id;
        s.id = layer_key(id, &s.elements);
        if complete {
            if self.slide_order.len() == CONVERTED_SLIDES
                && let Some(oldest) = self.slide_order.pop_front()
            {
                self.slides.remove(&oldest);
            }
            self.slides.insert(id, s.clone());
            self.slide_order.push_back(id);
            (s, true)
        } else {
            (
                renderer::Slide {
                    id: key((s.id, "incomplete")),
                    ..s
                },
                false,
            )
        }
    }

    /// Position the original picture independently of its captions and artwork.
    /// The stage preview and the audience use the same conversion and cache.
    fn decorate_picture(
        &mut self, page: &mut renderer::Slide, screen: &Screen,
        design: &model::ScreenDesign, style: u64,
    ) -> bool {
        let hidden = &design.picture_layers.hidden;
        if hidden.contains(&0) {
            page.elements.clear();
            page.id = key(("hidden picture", page.id));
        }
        let Some(art) = design.picture_overlay.as_deref() else { return true; };
        let id = key(("picture overlay", style, &art.id, &screen.id, screen.width, screen.height));
        let (overlay, complete) = if let Some(layer) = self.slides.get(&id) {
            (layer.clone(), true)
        } else {
            let mut visible;
            let source = if hidden.is_empty() { art } else {
                visible = art.clone();
                let mut index = 0;
                visible.elements.retain(|_| { index += 1; !hidden.contains(&index) });
                &visible
            };
            let (layer, ready) = slides::render_slide(
                source, id, screen.width as f32, screen.height as f32, &mut self.media,
            );
            self.cache_slide(layer, ready)
        };
        page.id = key((page.id, overlay.id));
        page.elements.extend(overlay.elements);
        complete
    }

    /// Drops every converted slide (after an edit: the old revisions are not shown again).
    pub fn forget_slides(&mut self) {
        self.slides.clear();
        self.slide_order.clear();
    }

    /// Waits for every image still decoding and uploads it (tools, not the frame loop).
    pub fn finish_media(&mut self, r: &mut Renderer) {
        self.media.finish(r);
        self.made.values().for_each(|m| r.finish_made(m.0));
    }

    /// Read the trim duration from the same cached opening frame as the
    /// slide thumbnail. An editor preview must never start a playback clock.
    pub(crate) fn draft_stage_time(&mut self, show: &Show, screen: &Screen) {
        self.draft_video_left = None;
        let Some(layout) = show.stage.get(&screen.id).and_then(|name| show.find_stage_layout(name)) else { return; };
        if !layout.for_screen(&screen.id).0.iter().any(|e| matches!(e.link, StageLink::VideoRemaining)) { return; }
        let Some(slide) = show.on_air() else { return; };
        let p = slide.playback.unwrap_or_default();
        let clip = renderer::video::Clip { start_ms: p.start_ms, end_ms: p.end_ms, looping: false };
        self.draft_video_left = slide.elements.iter().filter_map(|e| {
            let ModelElement::Video { path, .. } = e else { return None; };
            self.media.video_still(path, clip)?.2
        }).max();
    }

    /// Apply the readiness worker's file versions only on a clear output.
    /// This also protects a still in a fade and a logo left over a clear slide.
    pub fn refresh_checked(&mut self, show: &Show, now: f64, r: &mut Renderer) -> bool {
        if show.anything_on_air(now) || show.progress(now) < 1. {
            return false;
        }
        let Some(files) = self.checked.take() else { return false; };
        let images = self.media.refresh(&files, r);
        let videos = self.videos.refresh(&files, r);
        if images || videos {
            self.forget_slides();
            self.shown_background.clear();
        }
        images || videos
    }

    /// Never carry an old output image over to a different draft. The media
    /// caches can reuse unchanged files and will check only visible layers.
    pub(crate) fn begin_draft(&mut self, background_ms: Option<u32>) {
        self.draft_background_ms = background_ms;
        self.forget_slides();
        self.shown_background.clear();
        self.media.begin_draft();
        self.videos.begin_draft();
    }

    pub(crate) fn draft_media(&mut self, show: &Show, screen: &Screen, r: &mut Renderer) -> (bool, bool) {
        // A failed slide video can request song artwork after the initial image pass.
        let artwork_pending = show.screen_background(screen).0.is_some_and(|path| self.background_pending(path, r));
        if artwork_pending { self.finish_media(r); }
        let (pending, missing) = self.videos.draft_status(r);
        (pending || artwork_pending, missing || self.media.draft_missing())
    }

    /// Take a completed image even on a late frame. Extra uploads use spare time.
    pub fn poll_media(&mut self, r: &mut Renderer, budget: std::time::Duration) -> bool {
        self.media.poll(r, budget)
    }

    /// Images and videos on the GPU now.
    pub fn loaded(&self) -> (usize, usize) {
        (self.media.loaded(), self.videos.loaded())
    }

    /// GPU memory taken by images, in bytes.
    pub fn image_bytes(&self) -> usize {
        self.media.bytes()
    }

    /// Takes videos that finished opening (in the frame loop's slack).
    pub fn poll_videos(&mut self, r: &mut Renderer) {
        self.videos.poll(r);
    }

    /// Even with a temporary blackout the current slide, its audio and the
    /// active segment background need an uninterrupted clock. Protect those
    /// sources in addition to the textures rendered on every screen.
    pub fn retire_idle_videos(&mut self, show: &Show, now: f64, r: &mut Renderer) -> bool {
        if now - self.last_video_prune < 0.2 { return false; }
        self.last_video_prune = now;
        let keep = |key: &str| std::iter::once(show).chain(show.still_shown()).any(|show| {
            let next = show.upcoming().or_else(|| {
                show.stage_next_item.as_ref().map(|item| item.slide())
            });
            if let Some(path) = key.strip_prefix("bg:") {
                let queued = next.is_some_and(|s| {
                    s.actions.iter().any(|a| matches!(
                        a, Action::Media { path: bg, foreground: false, .. } if bg == path
                    ))
                });
                return queued || show.next_backgrounds.iter().any(|p| p == path)
                    || Some(path) == show.background() || Some(path) == show.segment_background()
                    || show.lib.screens.iter().any(|s| !s.stage && show.screen_background(s).0 == Some(path));
            }
            [show.on_air(), next].into_iter().flatten().any(|slide| key.strip_prefix("slide:")
                .and_then(|s| s.strip_prefix(&slide.id)).is_some_and(|s| s.starts_with(':'))
                || slide.elements.iter().any(|e| matches!(e, ModelElement::Video { path, looping, .. }
                    if slide_video_key(slide, path, *looping) == key)))
        });
        self.made.retain(|path, (id, _, asked)| {
            let kept = now - *asked < 5. || keep(&format!("bg:{path}"));
            if !kept { r.unload(*id); }
            kept
        });
        self.videos.retire_idle(r, now, keep)
    }

    /// Recent video opens (codec and decode path).
    pub fn video_info(&self) -> impl Iterator<Item = &String> {
        self.videos.info.iter()
    }

    /// Count only the sources of the present cue. A bad file being browsed,
    /// preloaded or sitting in the LRU is not a failure of the current show.
    pub fn video_health(&self, show: &Show, r: &Renderer, report: &mut api::pb::BoothHealth) {
        let mut keys = std::collections::HashSet::new();
        for screen in show.lib.screens.iter().filter(|s| !s.stage) {
            if let Some(path) = show.screen_background(screen).0.filter(|p| crate::videos::is_video(p)) {
                keys.insert(format!("bg:{path}"));
            }
        }
        if let Some(slide) = show.on_air() {
            for e in &slide.elements {
                if let ModelElement::Video { path, looping, .. } = e {
                    keys.insert(slide_video_key(slide, path, *looping));
                }
            }
        }
        for key in keys {
            match self.videos.id(&key) {
                Some(id) if r.video_failed(id) => report.failed_videos += 1,
                Some(id) if r.accelerated_video(id) => report.accelerated_videos += 1,
                Some(_) => report.software_videos += 1,
                None if self.videos.missing(&key) => report.failed_videos += 1,
                None => {}
            }
        }
    }

    /// The videos whose sound should be on air, once they are open: the background, and the live
    /// slide's videos unless the slide layer is clear.
    pub fn sounding(&self, show: &Show) -> Vec<crate::sound::Want> {
        let mut wants = Vec::new();
        if let Some(path) = show.background().filter(|p| crate::videos::is_video(p) && Some(*p) != show.segment_background()) {
            let key = format!("bg:{path}");
            if let Some(id) = self.videos.id(&key) {
                wants.push(crate::sound::Want {
                    key,
                    path: path.to_owned(),
                    looping: true,
                    video: Some(id),
                    playlist: None,
                    playback: Default::default(),
                });
            }
        }
        let Some(slide) = show.on_air() else { return wants };
        let clip = crate::import::canva::plays_after(slide, show.previous_slide().map(|(s, _)| s));
        let playback = slide.playback.unwrap_or_default();
        if playback.volume_percent == Some(0) { return wants; }
        if crate::import::page_number(slide).is_some() {
            for (i, path) in slide.pptx_audio.iter().enumerate() {
                let play = slide.pptx_audio_play.get(i);
                wants.push(crate::sound::Want {
                    key: format!("pptx:{}:{path}", media_owner(slide, path)),
                    playlist: None,
                    path: path.clone(),
                    looping: play.is_some_and(|p| p.looping),
                    video: None,
                    playback: model::MediaPlayback { volume_percent: play.map(|p| p.volume_percent).or(playback.volume_percent), ..playback },
                });
            }
        }
        for e in &slide.elements {
            if let ModelElement::Video { path, looping, .. } = e && (clip || crate::import::canva::plays_on(slide, path)) {
                let key = slide_video_key(slide, path, *looping);
                if let Some(id) = self.videos.id(&key) {
                    wants.push(crate::sound::Want {
                        key,
                        path: path.clone(),
                        looping: *looping,
                        video: Some(id),
                        playlist: None,
                        playback,
                    });
                }
            }
        }
        wants
    }

    /// The preloaded video for a timed card change in this segment. Reuse
    /// the same decoder identity as the picture. A held or paused slide,
    /// including a repeat of this card, must not silence its soundtrack.
    pub fn upcoming_sound(&self, cue: &crate::cue::Cue, r: &Renderer, now: f64) -> Option<(crate::sound::Want, f64)> {
        let show = &cue.show;
        let segment = show.segment.as_ref()?;
        if !segment.music || segment.next.is_none() || segment.repeats_card() {
            return None;
        }
        let next = show.stage_next_item.as_ref()?.slide();
        let playback = next.playback?;
        if playback.volume_percent == Some(0) || show.upcoming().is_some() { return None; }
        let left = cue.advance_at()? - now;
        if !(0.0..=2.0).contains(&left) { return None; }
        let ModelElement::Video { path, looping, .. } = next.elements.first()? else { return None };
        let key = slide_video_key(next, path, *looping);
        let id = self.videos.id(&key)?;
        if r.video_shown(id) || r.video_failed(id) { return None; }
        Some((crate::sound::Want {
            key, path: path.clone(), looping: *looping, video: Some(id), playlist: None, playback,
        }, left))
    }

    /// Report the exact cue the audience sees. Library edits apply only on the next GoItem.
    pub fn media_telemetry(&mut self, show: &Show, r: &Renderer, t: &mut api::pb::Telemetry) {
        self.speaker_clock = None;
        if let Some(s) = t.segment.as_mut() && let Some(logo) = s.media.as_ref().and_then(|m| m.logo.as_ref()) {
            s.logo_failed = s.logo_visible && self.media.missing(&logo.path);
        }
        let Some(slide) = show.on_air() else { return; };
        let Some(settings) = slide.playback else { return; };
        let path: &str = match slide.elements.first() {
            Some(ModelElement::Video { path, .. }) if crate::laptop::share_in(path).is_some() => {
                if let Some(laptop) = t.laptop.as_mut() {
                    laptop.holding_previous = !crate::laptop::on_card(slide);
                }
                crate::laptop::KEY
            }
            Some(ModelElement::Image { path, .. }) => {
                t.media_failed = self.media.missing(path);
                path
            }
            Some(ModelElement::Video { path, looping, .. }) => {
                let key = slide_video_key(slide, path, *looping);
                if let Some(id) = self.videos.id(&key) {
                    t.media_failed = r.video_failed(id);
                    if let (Some(start), Some(end)) = (r.video_epoch(id), r.video_end(id)) {
                        let period = end - start;
                        if period.is_finite() && period > 0. {
                            let pass = if *looping { ((t.time - start) / period).floor().max(0.) } else { 0. };
                            t.video_start = Some(start + pass * period);
                            t.video_end = Some(end + pass * period);
                            if show.speaker_video.as_ref().is_some_and(|v| v.playing) {
                                self.speaker_clock = t.video_start.zip(t.video_end);
                            }
                        }
                    }
                } else {
                    t.media_failed = self.videos.missing(&key);
                }
                path
            }
            _ => return,
        };
        t.playing_media = Some(api::pb::MediaItem {
            name: slide.label.clone(), path: path.to_owned(), standalone: true,
            playback: (settings != model::MediaPlayback { on_end: model::MediaEnd::Inherit, ..Default::default() })
                .then(|| api::convert::media_playback(settings)),
            ..Default::default()
        });
    }

    /// Start a still's dwell interval only once it can be drawn.
    pub fn picture_ready(&self, show: &Show) -> bool {
        let Some(slide) = show.on_air().filter(|s| s.playback.is_some()) else { return true; };
        match slide.elements.first() {
            Some(ModelElement::Image { path, .. }) => self.media.dimensions(path).is_some(),
            _ => true,
        }
    }

    /// An automatic take changes the slide after we read the old video's
    /// deadline. Register the new cue before drawing it, just like a manual
    /// take. Otherwise the next tick mistakes frame one for a previous run
    /// and unloads the video (and its primed audio) immediately after the cut.
    pub fn tick_cue(&mut self, cue: &mut crate::cue::Cue, r: &mut Renderer, now: f64) -> Vec<crate::cue::Event> {
        let video_end = self.video_end(&cue.show, r);
        let events = cue.tick_ready(now, video_end, self.picture_ready(&cue.show));
        if !events.is_empty() {
            self.video_end(&cue.show, r);
        }
        events
    }

    /// When the on-air slide's videos that play once end, in clock seconds (INFINITY while that is
    /// not known yet), for the cue engine's tick; None when it has none that can be opened. A slide
    /// that comes on air again (a loop) plays its videos from the beginning, as in ProPresenter.
    pub fn video_end(&mut self, show: &Show, r: &mut Renderer) -> Option<f64> {
        let slide = show.on_air()?;
        let live = Some((slide.id.clone(), show.live_since()));
        let again = self.live != live;
        self.live = live;
        let before = show.previous_slide().map(|(s, _)| s);
        slide
            .elements
            .iter()
            .filter_map(|e| match e {
                ModelElement::Video { path, looping, .. } => {
                    let key = slide_video_key(slide, path, *looping);
                    if again && (!looping || slide.playback.is_some()) && !continues(before, slide, path) {
                        self.videos.restart_if_shown(&key, f64::INFINITY, r);
                    }
                    if *looping { return None; }
                    match self.videos.id(&key) {
                        Some(id) if r.video_failed(id) => None,
                        Some(id) => Some(r.video_end(id).unwrap_or(f64::INFINITY)),
                        None if self.videos.opening(&key) => Some(f64::INFINITY),
                        None => None, // unreadable, or not asked for yet (the frame it went live)
                    }
                }
                ModelElement::Image { path, .. } if again && slide.playback.is_some() => {
                    self.media.retry_missing(path);
                    None
                }
                _ => None,
            })
            .reduce(f64::max)
    }

    /// A background: made of layers and prepared on a worker, a video opened on one, or a picture decoded on one.
    fn background(&mut self, path: &str, now: f64, fps: f64, show: &Show, r: &mut Renderer) -> Option<MediaId> {
        if path.starts_with(background::PATH) {
            let recipe = show.recipe(path)?;
            let (id, last, asked) = self.made.entry(path.to_owned()).or_insert_with(|| {
                let recipe = Arc::new(recipe.clone());
                (r.add_made(recipe.clone()), recipe, now)
            });
            if **last != *recipe {
                *last = Arc::new(recipe.clone());
                r.set_made(*id, last.clone());
            }
            *asked = now;
            return Some(*id).filter(|id| r.made_ready(*id));
        }
        if crate::cameras::is_camera(path) {
            let key = format!("bg:{path}");
            let camera = self.videos.want(&key, path, fps, Default::default(), r).filter(|id| r.video_ready(*id));
            let now = std::time::Instant::now();
            let (since, asked) = self.cameras.entry(path.to_owned()).or_insert((now, now));
            // A camera that shows, or that comes on air again, may take its time for the next first picture.
            if camera.is_some() || now - *asked > std::time::Duration::from_secs(1) { *since = now; }
            *asked = now;
            return camera;
        }
        if crate::videos::is_video(path) {
            let clip = renderer::video::Clip {
                start_ms: self.draft_background_ms.unwrap_or_default(),
                looping: self.draft_background_ms.is_none(),
                ..Default::default()
            };
            self.videos.want(&format!("bg:{path}"), path, fps, clip, r)
        } else {
            self.media.image(path)
        }
    }

    /// Where a medium on screen comes from, for a browser that draws it itself. None: a video or a camera.
    pub fn known(&self, id: MediaId) -> Option<crate::web_scene::Known> {
        use crate::web_scene::Known;
        self.made.values().find(|m| m.0 == id).map(|m| Known::Made(m.1.clone())).or_else(|| self.media.source(id).map(Known::Picture))
    }

    /// The background a dissolve leaves, while it is still loaded.
    fn background_before(&self, path: &str) -> Option<MediaId> {
        self.made.get(path).map(|m| m.0).or_else(|| self.videos.id(&format!("bg:{path}")))
    }

    fn background_pending(&self, path: &str, r: &Renderer) -> bool {
        if path.starts_with(background::PATH) {
            self.made.get(path).is_some_and(|m| !r.made_ready(m.0))
        } else if crate::cameras::is_camera(path) {
            let key = format!("bg:{path}");
            !self.camera_missing(path) && !self.videos.id(&key).is_some_and(|id| r.video_ready(id))
        } else if crate::videos::is_video(path) {
            self.videos.opening(&format!("bg:{path}"))
        } else {
            self.media.decoding(path)
        }
    }

    /// A camera that is not in the settings, or that has not sent its first picture in time.
    fn camera_missing(&self, path: &str) -> bool {
        self.videos.missing(&format!("bg:{path}"))
            || self.cameras.get(path).is_some_and(|(since, _)| since.elapsed() >= crate::cameras::WAIT)
    }

    fn background_missing(&self, path: &str, show: &Show) -> bool {
        if path.starts_with(background::PATH) {
            show.recipe(path).is_none()
        } else if crate::cameras::is_camera(path) {
            self.camera_missing(path)
        } else if crate::videos::is_video(path) {
            self.videos.missing(&format!("bg:{path}"))
        } else {
            self.media.missing(path)
        }
    }

    /// Slide-picture links show the opening frame. A linked screen shows moving video.
    fn stage_video_stills(&mut self, slide: &Slide, screen: &Screen, layer: &mut renderer::Slide) {
        let (w, h) = (screen.width as f32, screen.height as f32);
        let (sx, sy) = (w / slide.size[0].max(1.), h / slide.size[1].max(1.));
        let settings = slide.playback.unwrap_or_default();
        let clip = renderer::video::Clip { start_ms: settings.start_ms, end_ms: settings.end_ms, looping: false };
        let mut offset = 0;
        for e in &slide.elements {
            let ModelElement::Video { rect, path, opacity, .. } = e else { continue; };
            let Some((media, size, _)) = self.media.video_still(path, clip) else { continue; };
            let rect = match slide.playback {
                Some(p) => slides::media_rect(size, w, h, p.fill),
                None => [rect[0]*sx, rect[1]*sy, rect[2]*sx, rect[3]*sy],
            };
            layer.id = key(("stage-video", layer.id, media));
            layer.elements.insert(offset, renderer::Element::Watermark { rect, media, opacity: *opacity });
            offset += 1;
        }
    }

    /// The videos inside `slide` scaled to `screen`: (media, rect, opacity), and whether all are open.
    fn slide_videos(
        &mut self,
        slide: &Slide,
        elements: &[ModelElement],
        screen: &Screen,
        fps: f64,
        r: &Renderer,
    ) -> (Vec<(MediaId, [f32; 4], f32)>, bool) {
        let (sx, sy) = (
            screen.width as f32 / slide.size[0].max(1.0),
            screen.height as f32 / slide.size[1].max(1.0),
        );
        let (mut out, mut ready) = (Vec::new(), true);
        for e in elements {
            if let ModelElement::Video {
                rect,
                path,
                opacity,
                looping,
                ..
            } = e
            {
                let key = slide_video_key(slide, path, *looping);
                let settings = slide.playback.unwrap_or_default();
                let clip = renderer::video::Clip { start_ms: settings.start_ms, end_ms: settings.end_ms, looping: *looping };
                match self.videos.want(&key, path, fps, clip, r) {
                    Some(id) => {
                        ready &= r.video_ready(id); // its first frame is decoded: no black flash
                        let rect = match (slide.playback, r.video_size(id)) {
                            (Some(p), Some(size)) => slides::media_rect(size, screen.width as f32, screen.height as f32, p.fill),
                            _ => [rect[0] * sx, rect[1] * sy, rect[2] * sx, rect[3] * sy],
                        };
                        out.push((id, rect, *opacity))
                    }
                    None => ready &= !self.videos.opening(&key), // unreadable files do not hold the slide
                }
            }
        }
        (out, ready)
    }

    /// Prepare the opening cues on each output before the clock starts.
    /// During Live, use start_warm and warm_some, which never wait for a decode.
    pub fn warm<'s>(
        &mut self,
        show: &Show,
        screens: impl Iterator<Item = &'s Screen>,
        r: &mut Renderer,
    ) {
        let screens: Vec<&Screen> = screens.collect();
        self.start_warm(show, screens.iter().copied());
        self.warm_some(show, &screens, r, std::time::Duration::MAX);
        // At startup there is no previous image to hold until the first
        // PowerPoint page loads. Wait only for this cue, never a whole deck.
        if let Some(first) = show.on_air().filter(|s| crate::import::pptx_page(s).is_some()) {
            let start = std::time::Instant::now();
            let budget = std::time::Duration::from_millis(250);
            let loading = |media: &crate::slides::Media| {
                std::iter::once(first).chain(show.pptx.iter().flat_map(|seq| seq.iter())
                    .filter_map(|phase| phase.image.as_ref())).any(|s| {
                        matches!(s.elements.first(), Some(ModelElement::Image { path, .. }) if media.decoding(path))
                    })
            };
            while loading(&self.media) && start.elapsed() < budget {
                if !self.poll_media(r, budget.saturating_sub(start.elapsed())) {
                    std::thread::sleep(std::time::Duration::from_millis(1));
                }
            }
        }
    }

    /// Queues the next slides from the live one for warming a little per frame
    /// (warm_some), so loading or advancing a presentation costs no frame. Call again after each
    /// advance: slides already converted cost nothing, and the images requested stay within the GPU
    /// image budget instead of a long PPT evicting its own first slides.
    pub fn start_warm<'s>(&mut self, show: &Show, screens: impl Iterator<Item = &'s Screen>) {
        // Animated decks can queue several full HD images per step. Keep
        // the FIFO short so an operator jump does not wait behind the sermon.
        let ahead = match show.presentation.deck.as_ref().map(|d| d.pictures) {
            Some(model::DeckPictures::Canva | model::DeckPictures::Renderer) => 4,
            _ => 40,
        };
        self.preload_resume = 0;
        self.media.next_backgrounds.clear();
        let ids: Vec<String> = screens.map(|s| s.id.clone()).collect();
        let end = (show.index + ahead).min(show.len());
        self.warm_queue = (show.index..end)
            .rev()
            .flat_map(|i| ids.iter().rev().map(move |id| (i, id.clone())))
            .collect();
    }

    fn warm_pptx(&mut self, slide: &Slide) {
        if let Some(ModelElement::Image { path, .. }) = slide.elements.first()
            && crate::import::pptx_page(slide).is_some()
        {
            let base = std::path::Path::new(path);
            if !slide.pptx_track.is_empty() {
                for ext in ["body.png", "object.png"] {
                    self.media
                        .image(&base.with_extension(ext).to_string_lossy());
                }
                if slide.pptx_alpha {
                    self.media
                        .image(&base.with_extension("key.body.png").to_string_lossy());
                }
            }
            let video = slide
                .elements
                .iter()
                .any(|e| matches!(e, ModelElement::Video { .. }));
            if video {
                self.media
                    .image(&crate::import::artwork(base, false, true).to_string_lossy());
            }
            if slide.pptx_alpha {
                self.media
                    .image(&crate::import::artwork(base, true, video).to_string_lossy());
            }
        }
        if (2..=13).contains(&slide.pptx_phases.len()) && crate::import::pptx_page(slide).is_some()
            && let Some(ModelElement::Image { path, .. }) = slide.elements.first()
        {
            for n in 0..slide.pptx_phases.len() - 1 {
                let file = crate::import::phase_path(std::path::Path::new(path), n);
                self.media.image(&file.to_string_lossy());
            }
        }
    }

    /// Warms queued slides until `budget` is spent; true when nothing is left.
    pub fn warm_some(
        &mut self,
        show: &Show,
        screens: &[&Screen],
        r: &mut Renderer,
        budget: std::time::Duration,
    ) -> bool {
        let start = std::time::Instant::now();
        let image_pages = slides::warm_image_pages(r.cache_budget().image_bytes);
        while start.elapsed() < budget {
            let Some((index, id)) = self.warm_queue.pop() else {
                return true;
            };
            if index.saturating_sub(show.index) >= image_pages
                && show.slide_at(index).is_some_and(|s| s.elements.iter().any(|e| matches!(e, ModelElement::Image { .. })))
            {
                continue;
            }
            let Some(screen) = screens.iter().find(|s| s.id == id) else {
                continue;
            };
            if screen.stage {
                let at = Show {
                    index,
                    ..show.clone()
                };
                let (s, _) = stage(&at, screen, 0.0, self);
                r.warm_glyphs(&s);
            } else if let Some(slide) = show.slide_at(index) {
                let slide = show.reading.for_screen(&show.presentation, screen, slide);
                let template = show.template_for(screen, None);
                self.warm_pptx(slide);
                let (s, _) = self.slide(slide, show.layer_revision(), screen, template, show.plain_text(screen));
                r.warm_glyphs(&s);
            }
        }
        self.warm_queue.is_empty()
    }

    /// After the live and upcoming cards, use a spare decoder for an edited
    /// version of the clip on air. Its clock starts only on an explicit take.
    pub fn preload_edit(&mut self, cue: &crate::cue::Cue, fps: f64, r: &mut Renderer) {
        let edit = cue.edited_video().map(|(id, path, playback)| {
            let looping = playback.on_end == model::MediaEnd::Loop;
            let key = video_key(&id, playback, path, looping);
            let clip = renderer::video::Clip { start_ms: playback.start_ms, end_ms: playback.end_ms, looping };
            (key, path, clip)
        });
        self.videos.prepare_edit(edit, fps, r);
    }

    fn pptx_layers(&mut self, s: &Slide, screen: &Screen) -> Option<(MediaId, MediaId)> {
        if crate::import::pptx_page(s).is_none() || s.pptx_track.len() < 2 {
            return None;
        }
        let ModelElement::Image { path, .. } = s.elements.first()? else {
            return None;
        };
        let base = std::path::Path::new(path);
        let body = if screen.alpha && s.pptx_alpha {
            "key.body.png"
        } else {
            "body.png"
        };
        let background = self.media.image(base.with_extension(body).to_str()?);
        let object = self
            .media
            .image(base.with_extension("object.png").to_str()?);
        background.zip(object)
    }

    /// Use the same conversion, picture placement and graphic layers for
    /// the predicted and live frames. Do not start a primed video's clock.
    #[allow(clippy::too_many_arguments)]
    fn audience_slide(
        &mut self, s: &Slide, revision: u64, screen: &Screen,
        look: Option<&Look>, style: u64, fps: f64, r: &Renderer, motion_at: Option<f64>, card: Card,
    ) -> (renderer::Slide, bool, Vec<(MediaId, [f32; 4], f32)>) {
        let template = Show::look_theme(look, screen, style, card);
        let plain = Show::plain_for(look, screen);
        let (mut converted, mut complete) = self.slide(s, revision, screen, template, plain);
        let picture = picture_slide(s);
        if motion_at.is_some_and(|t| !t.is_finite()) && !s.pptx_track.is_empty() {
            let _ = self.pptx_layers(s, screen);
        }
        // A text template must not blank a poster or a standalone video.
        let (recorded, media) = s.elements.split_at(crate::import::canva::media_from(s));
        let (mut videos, mut open) = if motion_at.is_some() && (template.is_none() || picture) {
            self.slide_videos(s, recorded, screen, fps, r)
        } else {
            (Vec::new(), true)
        };
        if crate::import::pptx_page(s).is_some() {
            let alpha = screen.alpha && !screen.stage && s.pptx_alpha;
            let movie = !videos.is_empty() && videos.iter().all(|v| !r.video_failed(v.0));
            if !movie {
                videos.clear();
            }
            if alpha || movie {
                let mut view = s.clone();
                view.id.push_str(match (alpha, movie) {
                    (true, true) => "-key-video",
                    (true, false) => "-key",
                    _ => "-video",
                });
                if let Some(ModelElement::Image { path, .. }) = view.elements.first_mut() {
                    *path = crate::import::artwork(path.as_ref(), alpha, movie)
                        .to_string_lossy()
                        .into_owned();
                    let path = path.clone();
                    let (art, ready) = self.slide(&view, revision, screen, template, plain);
                    if self.media.missing(&path) {
                        // Keep the complete page if the transparent overlay is unreadable.
                        videos.clear();
                    } else if ready {
                        converted = art;
                    } else {
                        complete = false;
                    }
                }
            }
        }
        // Canva keeps the completed frame for the grid, stage and immediate recovery.
        // The non-looping clip already contains the entrance and its final hold.
        if !videos.is_empty() && crate::import::canva::page_number(s).is_some() {
            if videos.iter().any(|v| r.video_failed(v.0)
                || complete && r.video_end(v.0).zip(motion_at).is_some_and(|(end, now)| now >= end)) {
                videos.clear();
                open = true;
            } else {
                converted.elements.clear();
                converted.id = key((converted.id, "animated"));
                complete = true;
            }
        }
        if !media.is_empty() && (template.is_none() || picture) {
            let (media, ready) = self.slide_videos(s, media, screen, fps, r);
            let motion = !videos.is_empty();
            // Only the frame that goes live waits for the video. After a recording the slide stands already.
            if motion_at.is_some_and(|at| !at.is_finite()) || recorded.len() == 1 { open &= ready; }
            if !motion {
                // Videos lie behind the layer of the slide. Move its picture behind them.
                videos.extend(converted.elements.drain(..).filter_map(|e| match e {
                    Element::Image { media, rect } => Some((media, rect, 1.)),
                    Element::Watermark { media, rect, opacity } => Some((media, rect, opacity)),
                    _ => None,
                }));
                converted.id = key((converted.id, "animated"));
            }
            // A video that plays stays in front of the recording of the next click. A new one waits for its end.
            videos.extend(media.into_iter().filter(|m| if motion { r.video_shown(m.0) } else { r.video_ready(m.0) }));
        }
        let design = look.and_then(|l| l.screens.iter().find(|row| row.screen_id == screen.id))
            .and_then(|row| row.design.as_ref());
        if picture {
            position_picture(&mut converted, &mut videos, screen, design, s);
            if let Some(design) = design {
                if design.picture_layers.hidden.contains(&0) { videos.clear(); }
                complete &= self.decorate_picture(&mut converted, screen, design, style);
            }
        }
        if let Some(percent) = slides::minimum_text(&mut converted, design) {
            converted.id = key((converted.id, percent));
        }
        (converted, complete && open, videos)
    }

    /// Use the predicted Next, also across card boundaries. Stop between
    /// outputs at the deadline and resume on the next tick. A real cue
    /// resets the cursor in start_warm before it can reuse an old result.
    pub fn preload<'s>(
        &mut self,
        show: &Show,
        screens: impl Iterator<Item = (&'s Screen, &'s renderer::Output)>,
        now: f64,
        fps: f64,
        r: &mut Renderer,
        budget: std::time::Duration,
    ) -> bool {
        let start = std::time::Instant::now();
        let held = show.stage_next_item.as_ref();
        let Some((next, revision)) = show.stage_upcoming() else { return true; };
        let (look, style) = held.map_or((show.look.as_deref(), show.style_revision),
            |item| (item.look.as_deref(), item.style_revision));
        let mut done = true;
        if self.preload_resume == 0 {
            // Also warm the first click of another card while it is still off air.
            self.warm_pptx(next);
            for path in show.next_backgrounds.iter() {
                self.media.next_backgrounds.insert(path.to_owned());
                self.background(path, now, fps, show, r);
            }
            if held.is_none() {
                for action in &next.actions {
                    if let Action::Media { path, foreground: false, .. } = action {
                        self.media.next_backgrounds.insert(path.to_owned());
                        self.background(path, now, fps, show, r);
                    }
                }
            }
            // Never restart an on-air decoder in a one-card loop, nor one the screens still show.
            if show.on_air().is_none_or(|current| current.id != next.id) {
                let held = show.still_shown().and_then(|s| s.audience_view().0).is_some_and(|(s, _)| s.id == next.id);
                for e in &next.elements {
                    if let ModelElement::Video { path, looping, .. } = e && !continues(show.on_air(), next, path) {
                        done &= !held && self.videos.restart_if_shown(&slide_video_key(next, path, *looping), now, r);
                    }
                }
            }
        }
        let resume = std::mem::take(&mut self.preload_resume);
        for (i, (screen, out)) in screens.filter(|(s, _)| !s.stage).enumerate().skip(resume) {
            if i > resume && start.elapsed() >= budget {
                // Retry unfinished work as well as outputs still to come.
                if done { self.preload_resume = i; }
                return false;
            }
            if look.and_then(|l| l.screens.iter().find(|row| row.screen_id == screen.id))
                .is_some_and(|row| !row.foreground) { continue; }
            let slide = held.map_or_else(
                || show.reading.for_screen(&show.presentation, screen, next),
                |item| item.for_screen(screen),
            );
            let first = ((2..=13).contains(&slide.pptx_phases.len()) && crate::import::pptx_page(slide).is_some())
                .then(|| crate::import::phase_slide(slide, 0));
            let (layer, complete, _) = self.audience_slide(first.as_ref().unwrap_or(slide), revision, screen, look, style, fps, r, Some(f64::NEG_INFINITY), show.card_text(None));
            if complete && !(held.is_none() && self.preload_verses(show, screen, out, now, r)) { r.preload(out, &layer); }
            done &= complete;
        }
        done
    }
}

/// Other screen referenced by a stage element, followed by any elements
/// drawn in front of it. Keep those visible even if the source is absent.
#[derive(Clone, Debug)]
pub struct StagePreview {
    pub screen_id: String,
    pub rect: [f32; 4],
    pub overlay: Option<renderer::Slide>,
}

impl StagePreview {
    pub fn view<'a>(&'a self, source: Option<&'a renderer::Output>) -> renderer::StageView<'a> {
        renderer::StageView { source, rect: self.rect, overlay: self.overlay.as_ref() }
    }
}

/// Everything one screen shows this frame. Owned slides, so the scene can borrow them.
pub struct Frame {
    pub background: Option<Fill>,
    /// Videos of the slides on screen: media, rect, opacity.
    pub media: Vec<(MediaId, [f32; 4], f32)>,
    pub current: Option<renderer::Slide>,
    pub previous: Option<renderer::Slide>,
    pub progress: f32,
    pub transition: Transition,
    /// Live pictures of other screens, in compositing order.
    pub previews: Vec<StagePreview>,
    /// Props on air, when this screen's look shows them.
    pub props: Option<renderer::Slide>,
    pub message: Option<renderer::Slide>,
    /// What sits behind the text, when the look replaces the slides' boxes.
    pub backdrop: Option<Backdrop>,
    /// A scrim's colour, linear RGB with its opacity (a soft band's colour; black at 55 %).
    pub scrim: [f32; 4],
    /// The slides whose text the backdrop sits behind, on a screen that does not show them (the
    /// background-only feed under a keyed lyric feed); None: `current` and `previous`.
    pub backdrop_slides: Option<(Option<renderer::Slide>, Option<renderer::Slide>)>,
    /// The verses of a lyric carousel.
    pub column: Vec<renderer::Verse>,
}

/// Layers owned by this output. A stage mirror also depends on the source
/// output's pixels for the current frame, checked separately in render_all.
#[derive(PartialEq)]
pub struct Drawn {
    background: Option<Fill>,
    media: Vec<(MediaId, [f32; 4], f32)>,
    slides: [Option<u64>; 6], // current, previous, props, message and the backdrop's two
    progress: f32,
    transition: Transition,
    backdrop: Option<Backdrop>,
    scrim: [u32; 4],
    column: u64,
    mirrors: u64,
}

impl Frame {
    /// An offscreen preview cannot tell whether a linked output changed.
    pub fn drawn(&self, r: &Renderer) -> Option<Drawn> {
        if !self.previews.is_empty() { return None; }
        self.drawn_layers(r)
    }

    /// Nothing: a screen that is hidden.
    pub fn blank() -> Self {
        Frame { background: None, media: Vec::new(), current: None, previous: None, progress: 1.0, transition: Transition::Cut, previews: Vec::new(),
            props: None, message: None, backdrop: None, scrim: [0.0; 4], backdrop_slides: None, column: Vec::new() }
    }

    pub fn drawn_layers(&self, r: &Renderer) -> Option<Drawn> {
        let moving = matches!(self.background, Some(Fill::Living(..) | Fill::Blend(..)))
            || matches!(self.background, Some(Fill::Media(id)) if r.is_moving(id))
            || self.media.iter().any(|m| r.is_moving(m.0));
        let id = |s: &Option<renderer::Slide>| s.as_ref().map(|s| s.id);
        let (bc, bp) = self
            .backdrop_slides
            .as_ref()
            .map_or((None, None), |(c, p)| (id(c), id(p)));
        (!moving).then(|| Drawn {
            background: self.background,
            media: self.media.clone(),
            slides: [
                id(&self.current),
                id(&self.previous),
                id(&self.props),
                id(&self.message),
                bc,
                bp,
            ],
            progress: self.progress,
            transition: self.transition,
            backdrop: self.backdrop,
            scrim: self.scrim.map(f32::to_bits),
            column: self.column.iter().fold(0, |hash, v| key((hash, v.slide.id, v.rect.map(f32::to_bits),
                [v.rows, v.opacity, v.window, v.beyond].map(|p| p.map(f32::to_bits)), v.feather.to_bits()))),
            mirrors: self.previews.iter().fold(0, |hash, view| {
                key((hash, &view.screen_id, view.rect.map(f32::to_bits), id(&view.overlay)))
            }),
        })
    }

    pub fn scene(&self) -> renderer::Scene<'_> {
        renderer::Scene {
            background: self.background,
            slide_media: &self.media,
            slide: renderer::SlideState {
                current: self.current.as_ref(),
                previous: self.previous.as_ref(),
                progress: self.progress,
                transition: self.transition,
            },
            props: self.props.as_ref(),
            message: self.message.as_ref(),
            backdrop: self.backdrop.map(|kind| {
                let (current, previous) = match &self.backdrop_slides {
                    Some((c, p)) => (c.as_ref(), p.as_ref()),
                    None => (self.current.as_ref(), self.previous.as_ref()),
                };
                renderer::TextBackdrop {
                    kind,
                    current,
                    previous,
                    progress: self.progress,
                    color: self.scrim,
                }
            }),
            column: &self.column,
        }
    }
}

fn pptx_position(track: &[[f32; 4]], [x, y, w, h]: [f32; 4], progress: f32) -> Option<[f32; 4]> {
    if track.len() < 2 || !progress.is_finite() {
        return None;
    }
    let t = progress.clamp(0., 1.);
    let at = t * t * (3. - 2. * t) * (track.len() - 1) as f32;
    let i = (at as usize).min(track.len() - 2);
    // Use the exact destination at the join with the stationary slide.
    let [a, b, c, d] = if t == 1. {
        *track.last()?
    } else {
        std::array::from_fn(|n| track[i][n] + (track[i + 1][n] - track[i][n]) * (at - i as f32))
    };
    if ![a, b, c, d].iter().all(|v| v.is_finite() && v.abs() <= 8.) || c <= 0. || d <= 0. {
        return None;
    }
    Some([x + a * w, y + b * h, c * w, d * h])
}

/// Half of the standby change: the fade to black, or the fade in after it.
const STANDBY_DIP: f64 = 0.22;

/// The standby picture whole and centred on black. A keyed output shows nothing.
fn standby_frame(show: &Show, screen: &Screen, cache: &mut Cache) -> Frame {
    let mut elements = Vec::new();
    if let Some(path) = show.standby_picture.as_deref().filter(|_| !screen.alpha)
        && let Some(id) = cache.media.image(path)
        && let Some((iw, ih)) = cache.media.dimensions(path)
    {
        let (w, h) = (screen.width as f32, screen.height as f32);
        let scale = (w / iw as f32).min(h / ih as f32);
        let (dw, dh) = (iw as f32 * scale, ih as f32 * scale);
        elements.push(Element::Watermark { media: id, rect: [(w - dw) * 0.5, (h - dh) * 0.5, dw, dh], opacity: 1. });
    }
    Frame {
        background: (!screen.alpha).then_some(Fill::Color([0.0, 0.0, 0.0, 1.0])),
        current: Some(renderer::Slide { id: layer_key(key(("standby", screen.width, screen.height)), &elements), elements }),
        previous: None,
        progress: 1.0,
        transition: Transition::Cut,
        previews: Vec::new(),
        props: None,
        message: None,
        media: Vec::new(),
        backdrop: None,
        scrim: [0.0; 4],
        backdrop_slides: None,
        column: Vec::new(),
    }
}

/// What `screen` shows at clock time `now` under the current look.
pub fn frame(
    show: &Show,
    screen: &Screen,
    now: f64,
    fps: f64,
    cache: &mut Cache,
    r: &mut Renderer,
) -> Frame {
    if screen.stage {
        cache.stage_video_left = show.on_air().and_then(|s| s.elements.iter().filter_map(|e| {
            let ModelElement::Video { path, looping, .. } = e else { return None; };
            let id = cache.videos.id(&slide_video_key(s, path, *looping))?;
            let end = r.video_end(id)?;
            if !end.is_finite() || r.video_failed(id) { return None; }
            let mut left = end - now;
            if *looping && left <= 0. && let Some(start) = r.video_epoch(id) && end > start {
                left = end - start - (now - start).rem_euclid(end - start);
            }
            Some(left.max(0.).ceil() as u32)
        }).max()).or(cache.draft_video_left);
        let (slide, previews) = stage(show, screen, now, cache);
        return Frame {
            background: Some(Fill::Color([0.0, 0.0, 0.0, 1.0])),
            current: Some(slide),
            previous: None,
            progress: show.stage_entry(screen, now).map_or(1., |(_, _, p)| p),
            transition: Transition::Cut,
            previews,
            props: None,
            message: None,
            media: Vec::new(),
            backdrop: None,
            scrim: [0.0; 4],
            backdrop_slides: None,
            column: Vec::new(),
        };
    }
    if let Some(path) = show.standby_picture.as_deref().filter(|_| show.standby_on() && !screen.alpha) {
        cache.media.image(path); // decode it during the dip
    }
    if show.standby_shown(now) {
        if show.standby_leaves || show.waiting {
            slide_frame(show, screen, now, fps, cache, r); // gets the picture that is waited for
        }
        return standby_frame(show, screen, cache);
    }
    slide_frame(show, screen, now, fps, cache, r)
}

/// What an audience screen shows when standby does not cover it.
fn slide_frame(
    show: &Show,
    screen: &Screen,
    now: f64,
    fps: f64,
    cache: &mut Cache,
    r: &mut Renderer,
) -> Frame {
    let look = show
        .look
        .as_deref()
        .and_then(|l| l.screens.iter().find(|s| s.screen_id == screen.id));
    let foreground = look.is_none_or(|l| l.foreground);
    let graphic = show.graphic(now).filter(|g| g.screen_id == screen.id);
    let props = (graphic.is_some() || (look.is_some_and(|l| l.props) && !show.props.is_empty())).then(|| {
        let mut elements = Vec::new();
        for prop in show.props.iter().filter(|_| look.is_some_and(|l| l.props)) {
            for slide in prop.slides_in_order() {
                elements.extend(cache.slide(slide, key(("prop", &prop.id)), screen, None, false).0.elements);
            }
        }
        let ids: Vec<&str> = show.props.iter().filter(|_| look.is_some_and(|l| l.props)).map(|p| p.id.as_str()).collect();
        let overlay = graphic.map(|g| {
            let elapsed = now - show.graphic.as_ref().unwrap().1;
            let remaining = if g.seconds == 0 { f64::INFINITY } else { g.seconds as f64 - elapsed };
            let fade = (elapsed / 0.24).min(remaining / 0.18).clamp(0., 1.) as f32;
            draw_graphic(&mut elements, g, screen.width as f32, screen.height as f32, fade);
            (&g.headline, &g.detail, g.sermon, fade.to_bits(), screen.width, screen.height)
        });
        renderer::Slide {
            id: layer_key(key(("props", &ids, &screen.id, overlay)), &elements),
            elements,
        }
    });
    let black = (!screen.alpha).then_some(Fill::Color([0.0, 0.0, 0.0, 1.0]));
    let layers = show.screen_background_layers(screen);
    // Keep requesting the original file for readiness, repair and preview warnings.
    // Only a confirmed failure of an imported slide can reveal the song scene.
    let mut path = layers.media;
    let mut media = path.and_then(|path| cache.background(path, now, fps, show, r));
    // The part of the song moves a background made of layers, also one chosen for the card.
    let elapsed = now - show.changed_at;
    let song = show.song_outputs.get(&screen.id);
    let parts = song.map_or([0.; 2], |cue| cue.parts(elapsed));
    let mut dissolve = None;
    if let Some(scene) = layers.song && media.is_none() && path.is_none_or(|p| cache.background_missing(p, show)) {
        path = Some(scene);
        media = cache.background(scene, now, fps, show, r);
        if elapsed < 1.2 { dissolve = song.and_then(|cue| cue.previous.as_deref()); }
        // A file of the church that does not open leaves the song its ready background.
        if media.is_none() && let Some(cue) = song && cache.background_missing(scene, show) {
            path = Some(&cue.fallback);
            media = cache.background(&cue.fallback, now, fps, show, r);
        }
    }
    let background = match path {
        Some(path) => match media {
            Some(id) => {
                let whole = if path.starts_with(background::PATH) { Fill::Living(id, parts) } else { Fill::Media(id) };
                if cache.shown_background.get(&screen.id) != Some(&whole) {
                    cache.shown_background.insert(screen.id.clone(), whole);
                }
                Some(match dissolve.and_then(|before| cache.background_before(before)) {
                    Some(before) => {
                        let x = (elapsed as f32 / 1.2).clamp(0., 1.);
                        Fill::Blend(before, id, x * x * (3. - 2. * x), parts)
                    }
                    None => whole,
                })
            }
            // the new background is still opening: keep the one on screen rather than go black
            None if cache.background_pending(path, r) => cache.shown_background.get(&screen.id).copied().or(black),
            None => black,
        },
        None => layers.color.map(|c| Fill::Color(slides::linear(c))).or(black),
    };
    if !matches!(background, Some(Fill::Media(_) | Fill::Living(..) | Fill::Blend(..))) {
        cache.shown_background.remove(&screen.id);
    }
    let template = show.template_for(screen, Some(now));
    let (mut on_air, mut before) = show.audience_for(screen);
    // A slide on its way out keeps the design it was shown in.
    let mut design = (show.look.as_deref(), show.style_revision);
    let mut design_before = show.previous.as_ref().map_or(design, |h| (h.look.as_deref(), h.style_revision));
    let mut timed = None;
    let mut bounds = None;
    let mut step = 0;
    if let (Some(phases), Some((_, revision))) = (&show.pptx, on_air) {
        // Frame deadlines are floored to nanoseconds. Absorb that rounding
        // when comparing the end of one effect with the next start.
        let elapsed = now - show.changed_at + 1e-9;
        if let Some(i) = phases.iter().position(|phase| elapsed < phase.end)
            && !phases.iter().filter_map(|p| p.image.as_ref()).any(|s|
                matches!(s.elements.first(), Some(ModelElement::Image { path, .. }) if cache.media.missing(path)))
        {
            let phase = &phases[i];
            step = i;
            if i > 0 {
                before = phases[i-1].image.as_ref().map(|slide| (slide, revision));
                design_before = design;
            }
            if elapsed < phase.start {
                if i == 0 && let Some(kept) = show.kept() {
                    cache.waiting = true;
                    return slide_frame(&kept, screen, now, fps, cache, r);
                }
                on_air = before.take();
                design = design_before;
                timed = Some((Transition::Cut, 1.));
            } else {
                if let Some(image) = &phase.image { on_air = Some((image, revision)); }
                let fraction = (elapsed - phase.start) / (phase.end - phase.start);
                bounds = phase.bounds;
                timed = Some((phase.effect, fraction as f32));
            }
        }
    }
    let slide = |sl: Option<(&Slide, u64)>, (look, style): (Option<&Look>, u64), cache: &mut Cache| {
        sl.map(|(s, revision)| cache.audience_slide(
            s, revision, screen, look, style, fps, r,
            crate::import::canva::plays_after(s, before.map(|(s, _)| s)).then_some(now), show.card_text(Some(now)),
        ))
    };
    // A part change inside one page must not restart a fade, wipe or entrance
    // on the congregation's screen, even with a preset that animates text.
    let same_page = show.reading.0.is_some() && on_air.zip(before).is_some_and(|((a, _), (b, _))| std::ptr::eq(a, b));
    let quiet = !on_air.is_some_and(|s| has_picture(s.0)) && !template.is_some_and(|t| has_picture(t.slide));
    let (transition, progress) = if let Some(timed) = timed {
        timed
    } else if same_page || on_air.is_some_and(|(s, _)| s.elements.len() > 1 && crate::import::canva::page_number(s).is_some()) {
        (Transition::Cut, 1.0)
    } else {
        let text = on_air.is_some_and(|(s, _)| s.elements.iter().any(|e| matches!(e, ModelElement::Text(_))));
        show.output_transition(Some(&screen.id), now, screen.height, quiet, text)
    };
    let roll = show.carousel(screen);
    let lyric = show.song_outputs.get(&screen.id).and_then(|s| s.lyric.as_ref())
        .filter(|_| roll.is_none() && progress < 1. && matches!(transition, Transition::Enter(_) | Transition::Reveal(..)));
    let (mut current, mut previous, mut media, progress) = if foreground {
        let previous = before.filter(|_| {
            design_before.0.and_then(|l| l.screens.iter().find(|s| s.screen_id == screen.id)).is_none_or(|l| l.foreground)
        });
        let current = slide(on_air, design, cache);
        let ready = current.as_ref().is_none_or(|(_, ready, _)| *ready);
        let shown = cache.shown_take.get(&screen.id) == Some(&show.take);
        if ready && !shown && on_air.is_some() && show.changed_at.is_finite() {
            cache.shown_take.insert(screen.id.clone(), show.take);
        }
        // A later step of an animated page holds the step before it.
        let waits = !ready && (!shown || step > 0) && on_air.is_some_and(|(s, _)| has_picture(s));
        // The slide's picture or video is not ready. The screen stays as it was before the take, in
        // the design and over the background it had. Words do not wait for a picture in their design.
        if waits && !shown && let Some(kept) = show.kept() {
            cache.waiting = true;
            return slide_frame(&kept, screen, now, fps, cache, r);
        }
        // Never reopen a retired loop after the transition. Keep the old
        // picture available for a fade or while the incoming media opens.
        let outgoing = transition.outgoing_opacity(progress);
        let need_previous = outgoing > 0.0 || waits || lyric.is_some_and(|l| l.continuity != 0);
        let previous = if need_previous { slide(previous, design_before, cache) } else { None };
        match (current, previous) {
            // the live slide's picture or video is not ready: hold the previous slide (a frame or
            // two) rather than flash it without them
            (Some(_), Some((held, true, videos))) if waits => (Some(held), None, videos, 1.0),
            (current, previous) => {
                let fading = progress < 1.0 && previous.is_some();
                let (old, new) = (
                    previous.as_ref().map_or(&[][..], |p| &p.2[..]),
                    current.as_ref().map_or(&[][..], |c| &c.2[..]),
                );
                // a true cross-fade of opaque videos: the old one at full strength under the new one
                // at `progress`; "over" at (1 - p) and p would let the background show through
                let old_k = if !fading {
                    0.0
                } else if new.is_empty() {
                    outgoing
                } else {
                    1.0
                };
                let new_k = if fading { progress } else { 1.0 };
                let mut media: Vec<(MediaId, [f32; 4], f32)> = old
                    .iter()
                    .filter(|_| old_k > 0.0)
                    .map(|&(id, rect, o)| (id, rect, o * old_k))
                    .collect();
                media.extend(new.iter().map(|&(id, rect, o)| (id, rect, o * new_k)));
                (current.map(|c| c.0), previous.map(|p| p.0), media, progress)
            }
        }
    } else {
        (None, None, Vec::new(), progress)
    };
    // A PowerPoint wipe traverses the actual changed pixels, including after
    // an operator positions the picture or a 16:9 page is fitted to a 4:3 output.
    let (mut transition, mut progress) = (transition, progress);
    if let (Some(lyric), Some(layer)) = (lyric, current.as_mut()) {
        if let Transition::Enter(rise) = transition {
            let group = if rise > 0. { renderer::TextGroup::Rise } else { renderer::TextGroup::Fade };
            transition = Transition::Reveal(group, renderer::TextOrder::Start);
        }
        for element in &mut layer.elements {
            if let Element::Text { style, .. } = element { style.lyric = Some(lyric.clone()); }
        }
        layer.id = key((layer.id, &lyric.phrase, lyric.accent, lyric.continuity));
    }
    if let (Some(area), Some(slide)) = (bounds, &current)
        && progress < 1.
        && let Some(Element::Image { rect, .. } | Element::Watermark { rect, .. }) = slide.elements.first()
    {
        match &mut transition {
            Transition::Wipe(dir) => progress = wipe_fraction(*dir, progress, area, *rect, screen),
            Transition::Pattern { rect: target, .. } => {
                let [x,y,w,h] = area;
                let [left, top, width, height] = *rect;
                let (sw, sh) = (screen.width.max(1) as f32, screen.height.max(1) as f32);
                *target = [(left+x*width)/sw, (top+y*height)/sh, w*width/sw, h*height/sh];
            }
            _ => {}
        }
    }
    // Interpolate the two preloaded textures directly on the program clock.
    // A seek or a missed preload keeps the normal settled slide fallback.
    if progress < 1.
        && media.is_empty()
        && let Some((s, _)) = on_air
        && let Some(layer) = current.as_mut()
        && let Some(Element::Image { rect, .. }) = layer.elements.first()
        && let Some(moved) = pptx_position(&s.pptx_track, *rect, progress)
        && let Some((bg, subject)) = cache.pptx_layers(s, screen)
    {
        media.push((bg, *rect, 1.));
        media.push((subject, moved, 1.));
        layer.elements.remove(0);
        layer.id = key((layer.id, "moving"));
        previous = None;
        progress = 1.;
        transition = Transition::Cut;
    }
    let mut words = None;
    let mut column = Vec::new();
    if foreground && let Some(shown) = cache.column(show, screen, roll, now, transition.outgoing_opacity(progress), r) {
        column = shown.verses;
        if roll.is_none() && !show.stage_only {
            // the column leaves: only what did not move is left of the old slide
            words = Some((current.clone(), shown.words));
            if previous.is_some() { previous = shown.still; }
        } else {
            current = shown.still;
            if let Some(done) = shown.after {
                words = Some((shown.words, shown.words_before));
                let same = shown.still_before.as_ref().map(|s| s.id) == current.as_ref().map(|s| s.id);
                (previous, progress) = (shown.still_before.filter(|_| !same), done);
                transition = if same { Transition::Cut } else { Transition::Dissolve };
            } else {
                words = Some((shown.words, previous.clone()));
            }
        }
    }
    let backdrop = backdrop_for(
        show.look.as_deref(),
        screen,
        matches!(background, Some(Fill::Media(_) | Fill::Living(..) | Fill::Blend(..))),
    );
    let backdrop_slides = words.or_else(|| (backdrop.is_some() && !foreground).then(|| {
        let plain = show.plain_text(screen);
        let previous = before;
        let mut text = |sl: Option<(&Slide, u64)>| {
            sl.map(|(s, revision)| cache.slide(s, revision, screen, template, plain).0)
        };
        (text(on_air), text(previous))
    }));
    Frame {
        background,
        media,
        current,
        previous,
        progress,
        transition,
        previews: Vec::new(),
        props,
        message: segment_overlay(show, screen, foreground, now, cache),
        backdrop,
        scrim: scrim_color(show.look.as_deref(), screen),
        backdrop_slides,
        column,
    }
}

// A small, isolated lower third. All coordinates are relative to the
// destination frame. Transparent pixels outside the plate stay transparent.
fn draw_graphic(elements: &mut Vec<Element>, g: &api::pb::LiveGraphic, w: f32, h: f32, fade: f32) {
    let alpha = fade * fade * (3. - 2. * fade);
    let x = w * 0.0625;
    let width = w * if g.sermon { 0.875 } else { 0.64 };
    let height = h * if g.detail.is_empty() { 0.112 } else { 0.161 };
    let edge = h * (0.084 - 0.014 * (1. - alpha));
    let y = if g.top { edge } else { h - edge - height };
    elements.push(Element::Rect { rect: [x, y, width, height], color: slides::linear([0.033, 0.068, 0.11, 0.94 * alpha]) });
    let accent = if g.sermon { [0.96, 0.73, 0.39, alpha] } else { [0.34, 0.86, 0.77, alpha] };
    elements.push(Element::Rect { rect: [x, y, w * 0.004, height], color: slides::linear(accent) });
    let line = |text: &str, top: f32, height: f32, size: f32, bold: bool| Element::Text {
        text: text.into(), font: "Segoe UI, Noto Sans".into(), bold, italic: false, wrap: false, shrink: true,
        align: HAlign::Left, valign: VAlign::Middle, rect: [x + w * 0.022, y + top * h, width - w * 0.044, height * h],
        max_size: size * h, style: Style {
            fill: if bold { [1., 1., 1., alpha] } else { slides::linear([0.82, 0.89, 0.94, alpha]) },
            min_scale: 0., outline: [0.; 4], outline_width: 0., shadow: [0.; 4], shadow_offset: [0.; 2],
            shadow_blur: 0., band: [0.; 4], band_shape: None, band_mode: Default::default(),
            stage_entry: None,
            lyric: None,
        },
    };
    elements.push(line(&g.headline, 0.018, 0.076, 0.053, true));
    if !g.detail.is_empty() { elements.push(line(&g.detail, 0.089, 0.05, 0.034, false)); }
}

/// The message layer is above props and outside slide transitions. One clock
/// supplies all outputs, including a transparent key. Never draw it on stage.
fn segment_overlay(
    show: &Show, screen: &Screen, foreground: bool, now: f64, cache: &mut Cache,
) -> Option<renderer::Slide> {
    // These belong to the segment. F2 can clear a slide while a countdown
    // or church logo stays visible. F1 explicitly clears the segment layers.
    let segment = show.segment.as_ref()?;
    let design = show.look.as_ref().and_then(|l| l.screens.iter().find(|s| s.screen_id == screen.id))
        .and_then(|s| s.design.as_ref());
    let position = |frames: &[model::OverlayPlacement], fallback| {
        if frames.is_empty() { foreground.then_some(fallback) }
        else { frames.iter().find(|p| p.screen_id == screen.id).map(|p| p.frame) }
    };
    let rect = |f: model::OverlayFrame| {
        let w = screen.width as f32 / 10_000.;
        let h = screen.height as f32 / 10_000.;
        [f.x as f32 * w, f.y as f32 * h, f.width as f32 * w, f.height as f32 * h]
    };
    let mut elements = Vec::new();
    let mut image = None;
    if let Some(logo) = segment.media.logo.as_ref().filter(|_| segment.logo && !design.is_some_and(|d| d.hide_segment_logo))
        && let Some(frame) = position(&logo.positions, logo.frame)
        && let Some(id) = cache.media.image(&logo.path)
        && let Some((iw, ih)) = cache.media.dimensions(&logo.path)
    {
        let [x, y, w, h] = rect(frame);
        let scale = (w / iw as f32).min(h / ih as f32);
        let (dw, dh) = (iw as f32 * scale, ih as f32 * scale);
        elements.push(Element::Watermark {
            media: id,
            rect: [x + (w - dw) * 0.5, y + (h - dh) * 0.5, dw, dh],
            opacity: (logo.opacity_percent as f32 / 100.).min(1.),
        });
        image = Some(id);
    }
    let left = segment.left(now);
    // A ready-made countdown in the look of the slide on air replaces this one.
    let themed = show.on_air().is_some_and(|s| !picture_slide(s))
        && show.template_for(screen, None).is_some_and(|t| shows(t.slide, model::TextField::Countdown));
    let timer = segment.media.countdown.as_ref().filter(|_| segment.show_timer(now) && !themed && !design.is_some_and(|d| d.hide_segment_countdown))
        .and_then(|c| position(&c.positions, c.frame).map(|frame| (c, frame)));
    if let Some((c, frame)) = timer {
        let [x, y, w, h] = rect(frame);
        let rgb = |shift| {
            let v = ((c.color_rgb >> shift) & 255u32) as f32 / 255.;
            if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) }
        };
        let color = [rgb(16), rgb(8), rgb(0), 1.];
        let dark = 0.2126 * color[0] + 0.7152 * color[1] + 0.0722 * color[2] < 0.23;
        let contrast = if dark { 1. } else { 0. };
        if c.backing {
            elements.push(Element::RoundedRect {
                rect: [x, y, w, h],
                color: [contrast, contrast, contrast, 0.74],
                radius: h.min(w) * 0.16,
            });
        }
        let pad = if c.backing { w.min(h) * 0.10 } else { 0. };
        let text = |text: String, top: f32, height: f32, bold: bool| Element::Text {
            text, font: c.font.clone(), bold, italic: false, wrap: false, shrink: true,
            align: HAlign::Center, valign: VAlign::Middle,
            rect: [x + pad, y + top, w - pad * 2., height],
            max_size: height * 0.80,
            style: Style {
                min_scale: 0.,
                fill: color,
                outline: [0.; 4],
                outline_width: 0.,
                shadow: [contrast, contrast, contrast, if c.backing { 0. } else { 0.78 }],
                shadow_offset: [0., (height * 0.025).max(1.)],
                shadow_blur: (height * 0.05).clamp(1., 10.),
                band: [0.; 4], band_shape: None, band_mode: Default::default(),
                stage_entry: None,
                lyric: None,
            },
        };
        let label = left > 0 && !c.label.is_empty();
        if label { elements.push(text(c.label.clone(), h * 0.06, h * 0.29, false)); }
        let time = if left == 0 { c.finish_text.clone() } else { duration_text(left) };
        let top = if label { 0.33 } else { 0.04 };
        elements.push(text(time, h * top, h * (0.96 - top), c.bold));
    }
    (!elements.is_empty()).then(|| renderer::Slide {
        id: key(("segment", &screen.id, screen.width, screen.height, image,
                 &segment.media.logo, timer, timer.map(|_| left))),
        elements,
    })
}


/// The scrim on `screen` under `look`: its soft band's colour, else black at 55 %; or its glass's tint.
pub(crate) fn scrim_color(look: Option<&Look>, screen: &Screen) -> [f32; 4] {
    let band = look.and_then(|l| l.screens.iter().find(|s| s.screen_id == screen.id)).map(|s| s.band);
    match band {
        Some(model::Band::Soft { color: Some(c) } | model::Band::Glass { color: c, .. }) => slides::linear(c),
        _ => [0.0, 0.0, 0.0, 0.55],
    }
}

/// What sits behind the text on `screen` under `look`, when the look replaces the slides' boxes:
/// Soften over a picture or video drawn on it. A keyed screen without background gets a scrim,
/// unless a background-only screen of the look softens under the same text (Lirik: vMix keys
/// Screen over BG Only); a themed lower third is laid out elsewhere, so it keeps its scrim.
pub(crate) fn backdrop_for(look: Option<&Look>, screen: &Screen, media_drawn: bool) -> Option<Backdrop> {
    // a restyled screen's soft band (decision E3) is the scrim, whatever the look's text backdrop
    let row = look.and_then(|l| l.screens.iter().find(|s| s.screen_id == screen.id));
    if row.is_some_and(|s| s.foreground && s.template.is_some() && matches!(s.band, model::Band::Soft { .. })) {
        return Some(Backdrop::Scrim);
    }
    // glass sits behind the restyled main text on any output, a tinted box where nothing is under it
    if row.is_some_and(|s| s.foreground && s.template.is_some() && matches!(s.band, model::Band::Glass { .. })) {
        return Some(Backdrop::Glass);
    }
    let look = look.filter(|l| row.and_then(|r| r.design.as_ref()?.text_backdrop)
        .unwrap_or(l.text_backdrop) == TextBackdrop::Soften)?;
    let here = look.screens.iter().find(|s| s.screen_id == screen.id);
    let foreground = here.is_none_or(|s| s.foreground);
    let themed = here.is_some_and(|s| s.template.is_some());
    let twin = look
        .screens
        .iter()
        .any(|s| s.screen_id != screen.id && s.background && !s.foreground);
    if media_drawn {
        Some(Backdrop::Soften)
    } else if screen.alpha && foreground && (themed || !twin) {
        Some(Backdrop::Scrim)
    } else {
        None
    }
}

/// What `screen` would show for `ahead`, a settled look ahead of the `live` show (the Next monitor),
/// over black. It starts no video: a slide video, or a background video not on air yet, still starts
/// from its beginning when it goes live. The speaker's laptop has no beginning, so its picture shows.
pub fn frame_ahead(
    ahead: Option<&Show>,
    live: &Show,
    screen: &Screen,
    now: f64,
    fps: f64,
    cache: &mut Cache,
    r: &mut Renderer,
) -> Frame {
    // A card can disappear between a preview request and its next frame. The
    // client keeps the same monitor, so replace the old cue on every output path.
    let Some(ahead) = ahead else {
        return Frame { background: Some(Fill::Color([0., 0., 0., 1.])), ..Frame::blank() };
    };
    let opaque = Screen {
        alpha: false,
        ..screen.clone()
    };
    let shown = cache.shown_background.get(&screen.id).copied();
    let mut f = frame(ahead, &opaque, now, fps, cache, r);
    if cache.shown_background.get(&screen.id).copied() != shown {
        match shown {
            Some(id) => { cache.shown_background.insert(screen.id.clone(), id); }
            None => { cache.shown_background.remove(&screen.id); }
        }
    }
    f.media.retain(|m| r.video_live(m.0));
    if ahead.screen_background(screen) != live.screen_background(screen)
        && ahead.screen_background(screen).0.is_some_and(crate::videos::is_video)
    {
        f.background = Some(Fill::Color([0.0, 0.0, 0.0, 1.0]));
    }
    f
}

/// The text the stage shows for a slide: its text boxes, or for a picture slide the text kept with it.
fn slide_text(slide: Option<&Slide>) -> String {
    slide.map_or(String::new(), |s| {
        let boxes = s.elements.iter().filter_map(|e| {
            if let ModelElement::Text(t) = e {
                if let Some(pair) = &s.lyric_languages && t.name != model::FIXED_TEMPLATE_TEXT && !t.text.trim().is_empty() {
                    return Some(pair.rows(&t.text).into_iter().flatten().collect::<Vec<_>>().join("\n"));
                }
                Some(t.text.trim().to_owned())
            } else {
                None
            }
        });
        let kept = s
            .source_text
            .iter()
            .flat_map(|t| &t.paragraphs)
            .map(|p| p.trim().to_owned());
        boxes
            .chain(kept)
            .filter(|t| !t.is_empty())
            .collect::<Vec<_>>()
            .join("\n")
    })
}

/// A stage screen: its current layout, or the built-in one when it has none.
const STAGE_TIMER_STRIP: f32 = 0.12;

fn stage(
    show: &Show,
    screen: &Screen,
    now: f64,
    cache: &mut Cache,
) -> (renderer::Slide, Vec<StagePreview>) {
    let layout = show.stage.get(&screen.id).and_then(|name| show.find_stage_layout(name));
    if !show.stage_cleared && let Some(slide) = show.on_air()
        && layout.is_none_or(|layout| {
            layout.screens.iter().find(|s| s.screen_id == screen.id).map(|s| s.speaker_monitor)
                .or(layout.speaker_monitor).unwrap_or_else(|| crate::presets::default_sermon(layout))
        })
    {
        if show.speaker_video.as_ref().is_some_and(|v| v.playing) {
            return sermon_stage(show, screen, now, cache, slide, 0, 0);
        }
        if let Some(p) = cache.draft_speaker.as_ref() {
            return sermon_stage(show, screen, now, cache, slide, p.page, p.pages);
        }
        if let Some(page) = crate::import::page_number(slide)
            && let Some(pages) = show.presentation.groups.last().and_then(|g| g.slides.last())
                .and_then(crate::import::page_number)
        {
            return sermon_stage(show, screen, now, cache, slide, page, pages);
        }
        if crate::cue::Cue::speaker_deck(&show.presentation) {
            let (page, pages) = show.source_page().unwrap_or((show.index as u32 + 1, show.order.len() as u32));
            return sermon_stage(show, screen, now, cache, slide, page, pages);
        }
    }
    let mut result = match layout {
        Some(layout) => stage_layout(show, layout, screen, now, cache),
        None if show.stage_cleared => (renderer::Slide { id: key("clear stage"), elements: Vec::new() }, Vec::new()),
        None => (stage_slide(show, screen, now), Vec::new()),
    };
    let timer = show.stage_timer(now);
    let (w, h) = (screen.width as f32, screen.height as f32);
    // A message is an explicit command. Built-in layouts and full mirrors
    // can have no message field. Put it above the last mirror in that case.
    // Respect a custom message field, including its hidden state.
    if let Some(body) = loose_message(show, layout, screen) {
        let layer = stage_overlay(&mut result);
        let banner = match (timer.is_some(), layout.is_some(), show.stage_cleared) {
            (true, true, _) => [0., 0., w * 0.72, h * STAGE_TIMER_STRIP],
            // stage_layout moved the layout below this strip.
            (false, true, _) => [0., 0., w, h * STAGE_TIMER_STRIP],
            // The timer and wall clock occupy either end of the built-in header.
            (true, false, false) => [w * 0.295, 0., w * 0.295, h * 0.1],
            (true, false, true) => [w * 0.295, 0., w * 0.705, h * 0.11],
            _ => [0., 0., w, h * 0.11],
        };
        layer.id = key((layer.id, "stage message", body, banner.map(f32::to_bits)));
        layer.elements.push(Element::Rect { rect: banner, color: [0.012, 0.019, 0.03, 1.] });
        layer.elements.push(slides::text(&model::TextBox {
            rect: [banner[0] + w * 0.025, h * 0.005, banner[2] - w * 0.05, banner[3] - h * 0.01], font: "Noto Sans".into(),
            size: h * 0.07, bold: true, align: model::Align::Center, color: [1., 0.87, 0.36, 1.],
            ..Default::default()
        }, body, 1., 1.));
    }
    if let Some((remaining, running, _)) = timer {
        let layer = stage_overlay(&mut result);
        let seconds = remaining.ceil() as i64;
        let side = if layout.is_some() { 0.735 } else { 0.02 };
        let badge = [w * side, h * 0.012, w * 0.245, h * 0.086];
        layer.id = key((layer.id, "stage timer", seconds, running, badge.map(f32::to_bits)));
        draw_stage_timer(&mut layer.elements, badge, seconds, running);
    }
    result
}

/// Keep the live slide at its original aspect. Use a footer on 4:3 projectors,
/// where two columns would leave most of the screen above and below the slide.
fn sermon_stage(
    show: &Show, screen: &Screen, now: f64, cache: &mut Cache,
    current: &Slide, page: u32, pages: u32,
) -> (renderer::Slide, Vec<StagePreview>) {
    let (w, h) = (screen.width as f32, screen.height as f32);
    let rect = |x: f32, y: f32, width: f32, height: f32| [w*x, h*y, w*width, h*height];
    let white = [0.96, 0.97, 0.99, 1.];
    let green = [0.25, 0.83, 0.65, 1.];
    let draft = cache.draft_speaker.as_ref();
    let id = draft.map_or(cache.stage_indonesian, |p| p.indonesian);
    let draft_steps = draft.map(|p| (p.step as usize, p.steps as usize));
    let stacked = w / h < 1.56;
    let notes = current.notes.trim();
    let message = show.stage_message.as_deref().map(str::trim).filter(|s| !s.is_empty());
    let both = !notes.is_empty() && message.is_some();
    let label = |area, body: &str, size: f32, ink, align| slides::text(&model::TextBox {
        rect: area, font: "Noto Sans".into(), size: h*size, bold: true,
        align, valign: model::VAlign::Middle, color: ink, ..Default::default()
    }, body, 1., 1.);
    let mut elements = vec![];
    let mut views = vec![];
    // Keep the speaker's notes visible during a live request. A projector
    // needs a separate message strip above the notes and the next cue.
    let main = if stacked { rect(0.016, 0.132, 0.968, if both { 0.578 } else { 0.678 }) }
        else { rect(0.02, 0.157, 0.675, 0.675) };
    let side = if stacked { rect(0.744, 0.828, 0.236, 0.156) } else { rect(0.714, 0.157, 0.266, 0.266) };
    let source = show.lib.main_screen();
    let speaker_clock = cache.speaker_clock;
    let mut picture = |slide: &Slide, area| {
        let target = source.unwrap_or(screen);
        let (layer, _) = cache.slide(slide, show.layer_revision(), target, None, false);
        let aspect = slide.size[0] / slide.size[1].max(1.);
        Element::Layer {
            slide: Box::new(layer), size: [target.width, target.height],
            rect: fit(area, if aspect > 0. { aspect } else { 16. / 9. }),
        }
    };
    if let Some(source) = source {
        views.push(StagePreview {
            screen_id: source.id.clone(),
            rect: fit(main, source.width as f32 / source.height.max(1) as f32),
            overlay: None,
        });
    } else {
        elements.push(picture(current, main));
    }
    let clip = show.speaker_video.as_ref();
    let playing = clip.is_some_and(|v| v.playing);
    let next = if playing { show.stage_upcoming().map(|(s, _)| s) } else { show.upcoming() };
    // A presentation click can reveal content on the same page. Count only the
    // enabled steps on this page, as on the speaker's remote.
    let same_page = |i: &usize| show.slide_at(*i).and_then(crate::import::page_number) == Some(page);
    let enabled = |i: &usize| show.slide_at(*i).is_some_and(|s| s.enabled);
    let step = 1 + (0..show.index).rev().take_while(same_page).filter(enabled).count();
    let steps = step + (show.index+1..show.order.len()).take_while(same_page).filter(enabled).count();
    let (step, steps) = draft_steps.unwrap_or((step, steps));
    let step_label = if id { "Langkah" } else { "Step" };
    let counter = if playing {
        match speaker_clock {
            Some((start, end)) => format!("Video  {} / {}", duration_text((now.min(end)-start) as u32),
                duration_text((end-start).round() as u32)),
            None => "Video".to_owned(),
        }
    } else { format!("Slide {page} / {pages}") };
    let (ch, cm, cs) = crate::wall::now();
    let clock = crate::wall::short_time(ch, cm, cs);
    let timer = show.stage_timer(now).map(|(left, running, _)| (left.ceil() as i64, running));
    let badge = if stacked { rect(0.02, 0.021, 0.16, 0.088) } else { rect(0.02, 0.03, 0.145, 0.092) };
    elements.push(Element::RoundedRect {
        rect: badge, color: slides::linear([0.875, 0.19, 0.22, 1.]), radius: h*0.015,
    });
    elements.push(label(badge, if id { "TAYANG" } else { "LIVE" }, if stacked { 0.043 } else { 0.052 },
        [1.;4], model::Align::Center));
    let header = if stacked { rect(0.2, 0.004, 0.385, 0.12) } else { rect(0.18, 0.004, 0.515, 0.144) };
    if steps > 1 {
        let [x, y, width, height] = header;
        let (position, build) = if stacked {
            ([x, y, width, height*0.57], [x, y+height*0.57, width, height*0.43])
        } else {
            ([x, y, width*0.62, height], [x+width*0.63, y, width*0.37, height])
        };
        elements.push(label(position, &counter, if stacked { 0.051 } else { 0.074 }, white, model::Align::Left));
        elements.push(label(build, &format!("{step_label} {step}/{steps}"), if stacked { 0.036 } else { 0.044 },
            white, if stacked { model::Align::Left } else { model::Align::Right }));
    } else {
        let size = match (playing, stacked) {
            (true,true) => 0.049, (true,false) => 0.075,
            (false,true) => 0.073, (false,false) => 0.094,
        };
        elements.push(label(header, &counter, size, white, model::Align::Left));
    }
    let upcoming = if stacked { rect(0.47, 0.835, 0.255, 0.14) } else { rect(0.714, 0.005, 0.266, 0.142) };
    if let Some(next) = next {
        let caption = if id { "Berikutnya" } else { "Next" };
        let next_page = crate::import::page_number(next);
        if step < steps {
            let [x, y, width, height] = upcoming;
            elements.push(label([x, y, width, height*0.45], caption, 0.045, green, model::Align::Left));
            elements.push(label([x, y+height*0.45, width, height*0.55],
                &format!("{step_label} {}/{steps}", step+1), 0.055, white, model::Align::Left));
        } else {
            let number = next_page.or_else(|| {
                if playing {
                    return show.stage_next_item.as_ref().filter(|s| s.presentation.library == "PPT"
                        && s.presentation.groups.len() == 1).map(|s| s.at.1 as u32+1);
                }
                if draft_steps.is_some() { return page.checked_add(1); }
                let n = show.enabled_from(show.index as isize+1, 1)?;
                Some(if show.source_page().is_some() { show.order[n].1 } else { n } as u32 + 1)
            });
            let body = number.map_or_else(|| caption.to_owned(), |n| format!("{caption}  {n}"));
            elements.push(label(upcoming, &body, if stacked { 0.047 } else { 0.058 }, green, model::Align::Left));
        }
        elements.push(picture(next, side));
    } else {
        let area = if stacked { rect(0.50, 0.843, 0.48, 0.12) } else { side };
        elements.push(Element::RoundedRect { rect: area, color: [0.015, 0.019, 0.025, 1.], radius: h*0.016 });
        if let Some(video) = clip.filter(|v| !v.playing) {
            let [x,y,w,h] = area;
            let duration = video.duration.map(|s| format!("  {}", duration_text(s))).unwrap_or_default();
            elements.push(label([x,y,w,h*0.52], &format!("Video{duration}"), 0.052, green, model::Align::Center));
            elements.push(label([x,y+h*0.52,w,h*0.48], if id { "Tunggu operator" } else { "Wait for operator" },
                0.040, white, model::Align::Center));
        } else {
            elements.push(label(area, if id { "Slide terakhir" } else { "Last slide" },
                0.060, white, model::Align::Center));
        }
    }
    if let Some((seconds, running)) = timer {
        let title = match (id, seconds < 0, running) {
            (true, true, _) => "Lewat waktu",
            (false, true, _) => "Over time",
            (true, false, false) => "Dijeda",
            (false, false, false) => "Paused",
            (true, false, true) => "Sisa waktu",
            (false, false, true) => "Time left",
        };
        if stacked {
            elements.push(label(rect(0.584, 0.009, 0.133, 0.111), title, 0.036, white, model::Align::Center));
            draw_stage_timer(&mut elements, rect(0.731, 0.013, 0.253, 0.106), seconds, running);
        } else {
            elements.push(label(rect(0.714, 0.452, 0.266, 0.078), title, 0.049, white, model::Align::Center));
            draw_stage_timer(&mut elements, rect(0.714, 0.546, 0.266, 0.153), seconds, running);
        }
    }
    if !stacked || timer.is_none() || (message.is_none() && notes.is_empty()) {
        let (area, size) = match (stacked, timer.is_some()) {
            (true, true) => (rect(0.02, 0.835, 0.415, 0.14), 0.076),
            (true, false) => (rect(0.59, 0.003, 0.39, 0.122), 0.078),
            (false, true) => (rect(0.714, 0.704, 0.266, 0.132), 0.077),
            (false, false) => (rect(0.714, 0.466, 0.266, 0.339), 0.114),
        };
        elements.push(label(area, &clock, size, white, if stacked && timer.is_some() {
            model::Align::Left
        } else if stacked { model::Align::Right } else { model::Align::Center }));
    }
    let footer = if stacked { rect(0.02, 0.823, 0.43, 0.161) } else { rect(0.02, 0.845, 0.96, 0.142) };
    if !notes.is_empty() {
        let area = if both && !stacked { rect(0.02, 0.845, 0.675, 0.142) } else { footer };
        elements.push(label(area, notes, 0.055, white,
            if stacked || both { model::Align::Left } else { model::Align::Center }));
    }
    if let Some(message) = message {
        let (area, size) = match (stacked, both) {
            (true, true) => (rect(0.02, 0.72, 0.96, 0.09), 0.062),
            (false, true) => (rect(0.714, 0.845, 0.266, 0.142), 0.064),
            (true, false) => (footer, 0.055),
            (false, false) => (footer, 0.084),
        };
        elements.push(label(area, message, size, [1., 0.87, 0.36, 1.],
            if stacked && !both { model::Align::Left } else { model::Align::Center }));
    } else if notes.is_empty() && (!stacked || timer.is_none()) {
        let progress = if playing {
            speaker_clock.map_or(0., |(start,end)| ((now-start)/(end-start)).clamp(0.,1.) as f32)
        } else { (page as f32 / pages.max(1) as f32).min(1.) };
        for (portion, color) in [(1., [0.04, 0.045, 0.05, 1.]), (progress, slides::linear(green))] {
            let bar = if stacked { rect(0.02, 0.896, 0.41 * portion, 0.019) }
                else { rect(0.02, 0.902, 0.96 * portion, 0.014) };
            elements.push(Element::Rect { rect: bar, color });
        }
    }
    let picture_ids = elements.iter().filter_map(|e| match e {
        Element::Layer { slide, .. } => Some(slide.id), _ => None,
    }).fold(0, |prev, id| key((prev, id)));
    let id = layer_key(key(("sermon", picture_ids, (&screen.id, screen.width, screen.height), &current.id, &clock, timer, (notes, message),
        (&counter, step, steps), next.map(|s| (&s.id, &s.label)), id)), &elements);
    (renderer::Slide { id, elements }, views)
}

/// A message for a layout without a message field. It gets a header strip of its own.
fn loose_message<'a>(show: &'a Show, layout: Option<&StageLayout>, screen: &Screen) -> Option<&'a str> {
    show.stage_message.as_deref().filter(|body| !body.trim().is_empty())
        .filter(|_| !layout.is_some_and(|l| l.for_screen(&screen.id).0.iter().any(|e| e.link == StageLink::Message)))
}

fn stage_overlay(result: &mut (renderer::Slide, Vec<StagePreview>)) -> &mut renderer::Slide {
    if let Some(last) = result.1.last_mut() {
        last.overlay.get_or_insert_with(|| renderer::Slide { id: key("stage banner"), elements: Vec::new() })
    } else {
        &mut result.0
    }
}

fn draw_stage_timer(elements: &mut Vec<Element>, [x, y, w, h]: [f32; 4], seconds: i64, running: bool) {
    let sign = if seconds < 0 { "-" } else { "" };
    let body = format!("{sign}{}", duration_text(seconds.unsigned_abs().min(u64::from(u32::MAX)) as u32));
    let ink = if seconds < 0 { [1., 0.48, 0.42, 1.] } else { [1., 0.87, 0.36, 1.] };
    elements.push(Element::RoundedRect {
        rect: [x, y, w, h], color: [0.012, 0.019, 0.03, 1.], radius: h * 0.18,
    });
    let mut inset = h * 0.18;
    if !running {
        for dx in [0.21, 0.39] {
            elements.push(Element::Rect { rect: [x + h * dx, y + h * 0.32, h * 0.09, h * 0.36], color: slides::linear(ink) });
        }
        inset = h * 0.55;
    }
    let mut label = slides::text(&model::TextBox {
        rect: [x + inset, y, (w - inset - h * 0.12).max(1.), h], font: "Noto Sans".into(),
        size: h * 0.78, bold: true, align: model::Align::Center, valign: model::VAlign::Middle,
        color: ink, ..Default::default()
    }, &body, 1., 1.);
    if let Element::Text { wrap, .. } = &mut label { *wrap = false; }
    elements.push(label);
}

/// A stage screen as its ProPresenter layout draws it: static text and shapes, the current and next
/// slide as text or as the audience sees them, timers, clock. Live pictures of other screens come
/// back with the elements above them for the frame loop. The layer id changes with any live text, so it is
/// rebuilt once a second for the clock and kept otherwise.
fn stage_layout(
    show: &Show,
    layout: &StageLayout,
    screen: &Screen,
    now: f64,
    cache: &mut Cache,
) -> (renderer::Slide, Vec<StagePreview>) {
    // Leave a header for an ad-hoc timer or a message without a field, so it covers no lyric line. Move the whole
    // authored layout into the remaining space at one scale so even full mirrors, clock boxes, and
    // existing countdowns stay visible at their original proportions.
    let reserve = if show.stage_timer.is_some() || loose_message(show, Some(layout), screen).is_some() {
        STAGE_TIMER_STRIP
    } else { 0. };
    let (w, h) = (screen.width as f32, screen.height as f32);
    let (sx, sy) = (w * (1. - reserve) / layout.size[0].max(1.), h * (1. - reserve) / layout.size[1].max(1.));
    let (dx, dy) = (w * reserve * 0.5, h * reserve);
    let scaled = |rc: [f32; 4]| [rc[0] * sx + dx, rc[1] * sy + dy, rc[2] * sx, rc[3] * sy];
    let translated = |mut item: Element| {
        let rect = match &mut item {
            Element::Text { rect, .. } | Element::Image { rect, .. } | Element::Watermark { rect, .. }
            | Element::Rect { rect, .. } | Element::RoundedRect { rect, .. } | Element::Layer { rect, .. } => rect,
        };
        rect[0] += dx;
        rect[1] += dy;
        item
    };
    // current/next slide pictures show the main audience screen
    let audience = show.lib.main_screen();
    let mut elements = Vec::new();
    let mut previews = Vec::new();
    let mut live: Vec<String> = Vec::new();
    let (parts, background, layers) = layout.for_screen(&screen.id);
    if !show.stage_cleared && let Some(bg) = background {
        elements.push(Element::Rect {
            rect: [0.0, 0.0, screen.width as f32, screen.height as f32],
            color: slides::linear(bg),
        });
    }
    for (index, e) in parts.iter().enumerate() {
        if layers.hidden.contains(&(index as u32)) || (show.stage_cleared && e.link != StageLink::Message) {
            continue;
        }
        let mut text = |body: String, live: &mut Vec<String>| {
            let style = match &e.element {
                Some(ModelElement::Text(t)) => t.clone(),
                _ => model::TextBox {
                    rect: e.rect,
                    size: 50.0,
                    color: [1.0; 4],
                    font: "Noto Sans".into(),
                    ..Default::default()
                },
            };
            let mut field = slides::text(&style, &body, sx, sy);
            if matches!(e.link, StageLink::SlideText { next: false, notes: false })
                && let Element::Text { style, .. } = &mut field
            {
                style.stage_entry = show.stage_entry(screen, now);
            }
            elements.push(translated(field));
            live.push(body);
        };
        match &e.link {
            StageLink::None => {
                if let Some(el) = &e.element {
                    elements.extend(slides::element(el, sx, sy, &mut cache.media).map(translated));
                }
            }
            StageLink::SlideText { next, notes } => {
                let slide = if *next {
                    show.stage_upcoming().map(|(slide, _)| slide)
                } else {
                    show.current()
                };
                let body = if *notes && let Some(s) = slide && s.notes.is_empty()
                    && let Some(page) = crate::import::page_number(s)
                    && let Some(pages) = show.presentation.groups.last().and_then(|g| g.slides.last())
                        .and_then(crate::import::page_number)
                {
                    format!("{page} / {pages}")
                } else if *notes {
                    slide.map_or(String::new(), |s| s.notes.clone())
                } else {
                    slide_text(slide)
                };
                text(body, &mut live);
            }
            StageLink::Timer { name } => text(timer_text(show.timer_left(name, now).unwrap_or_default()), &mut live),
            StageLink::Countdown => {
                if let Some(segment) = show.segment.as_ref().filter(|g| g.show_timer(now))
                    && let Some(timer) = &segment.media.countdown {
                    let left = segment.left(now);
                    text(if left == 0 { timer.finish_text.clone() } else { duration_text(left) }, &mut live);
                }
            }
            StageLink::VideoRemaining => {
                if let Some(left) = cache.stage_video_left { text(duration_text(left), &mut live); }
            }
            StageLink::Title => text(show.stage_title.clone().unwrap_or_else(|| show.presentation.name.clone()), &mut live),
            StageLink::NextTitle => text(show.next_title.clone(), &mut live),
            StageLink::Section { next } => {
                let mut label = String::new();
                if *next && let Some(held) = &show.stage_next_item {
                    let part = &held.presentation.groups[held.at.0].name;
                    label = if part == "Slides" || part.is_empty() { held.presentation.name.clone() }
                        else { format!("{} · {part}", held.presentation.name) };
                } else {
                    let idx = if *next {
                        show.upcoming().and_then(|slide| {
                            let at = |i: usize| show.slide_at(i).is_some_and(|s| std::ptr::eq(slide, s));
                            (show.index + 1..show.order.len()).find(|&i| at(i))
                                .or_else(|| (0..show.index).find(|&i| at(i)))
                        })
                    } else { Some(show.index) };
                    if let Some(i) = idx && let Some((group, _)) = show.order.get(i) {
                        label.clone_from(&show.presentation.groups[*group].name);
                        let occurrence = show.order[..=i].iter().filter(|&&(g, s)| g == *group && s == 0).count();
                        if occurrence > 1 { label.push_str(&format!(" · {occurrence}")); }
                    }
                }
                if !label.is_empty() { text(label, &mut live); }
            }
            StageLink::Clock => {
                let (h, m, s) = crate::wall::now();
                text(crate::wall::short_time(h, m, s), &mut live);
            }
            StageLink::SlideImage { next } => {
                let slide = if *next {
                    show.stage_upcoming()
                } else {
                    show.current().map(|slide| (slide, show.layer_revision()))
                };
                if let (Some((slide, revision)), Some(a)) = (slide, audience) {
                    // At card boundaries the next slide can have a different preset.
                    let (look, style) = if *next && let Some(held) = &show.stage_next_item {
                        (held.look.as_deref(), held.style_revision)
                    } else {
                        (show.look.as_deref(), show.style_revision)
                    };
                    let slide = if *next && let Some(held) = &show.stage_next_item {
                        held.for_screen(a)
                    } else {
                        show.reading.for_screen(&show.presentation, a, slide)
                    };
                    let template = Show::look_theme(look, a, style, show.card_text(Some(now)));
                    let (mut layer, _) =
                        cache.slide(slide, revision, a, template, Show::plain_for(look, a));
                    let canva = crate::import::page_number(slide).is_some();
                    if !canva && (template.is_none() || picture_slide(slide)) {
                        cache.stage_video_stills(slide, a, &mut layer);
                    }
                    let design = look.and_then(|l| l.screens.iter().find(|s| s.screen_id == a.id))
                        .and_then(|s| s.design.as_ref());
                    if picture_slide(slide) {
                        position_picture(&mut layer, &mut [], a, design, slide);
                        if let Some(design) = design {
                            cache.decorate_picture(&mut layer, a, design, style);
                        }
                    }
                    if let Some(percent) = slides::minimum_text(&mut layer, design) {
                        layer.id = key((layer.id, percent));
                    }
                    live.push(format!("image {}", layer.id));
                    let rect = fit(scaled(e.rect), a.width as f32 / a.height as f32);
                    elements.push(Element::Layer {
                        slide: Box::new(layer),
                        size: [a.width, a.height],
                        rect,
                    });
                    if *next && !canva && slide.elements.iter().any(|e| matches!(e, ModelElement::Video { .. })) {
                        let [x, y, w, h] = rect;
                        let size = (h * 0.18).min(w * 0.15);
                        let badge = [x + size * 0.2, y + size * 0.2, size * 3.2, size];
                        elements.push(Element::RoundedRect {
                            rect: badge, radius: size * 0.12, color: [0.01, 0.02, 0.04, 1.],
                        });
                        elements.push(slides::text(&model::TextBox {
                            rect: badge, font: "Noto Sans".into(), size: size * 0.72, bold: true,
                            align: model::Align::Center, valign: model::VAlign::Middle,
                            color: [1.; 4], ..Default::default()
                        }, "VIDEO", 1., 1.));
                        live.push("next-video".into());
                    }
                }
            }
            StageLink::OutputScreen { screen_id } => {
                let Some(source) = show.stage_source(&screen.id, screen_id) else { continue };
                let aspect = source.width as f32 / source.height as f32;
                previews.push((source.id.clone(), fit(scaled(e.rect), aspect), elements.len()));
            }
            StageLink::Message => {
                if let Some(message) = &show.stage_message {
                    text(message.clone(), &mut live);
                }
            }
            StageLink::Other { .. } => {}
        }
    }
    let id = layer_key(key((
        "stage", &layout.id, &layout.name, show.stage_revision, &screen.id, show.index, show.stage_cleared, reserve.to_bits(), &live,
    )), &elements);
    // Split only at a linked screen. The common stage with no links keeps
    // one layer, and a plain mirror creates no extra full-screen texture.
    let mut views = Vec::with_capacity(previews.len());
    for (index, (screen_id, rect, at)) in previews.into_iter().enumerate().rev() {
        let overlay = (at < elements.len()).then(|| renderer::Slide {
            id: key(("stage-over", id, index)),
            elements: elements.split_off(at),
        });
        views.push(StagePreview { screen_id, rect, overlay });
    }
    views.reverse();
    (renderer::Slide { id, elements }, views)
}

/// The largest rect of `aspect` (width / height) centred in `rect`, as ProPresenter letterboxes.
fn fit(rect: [f32; 4], aspect: f32) -> [f32; 4] {
    let [x, y, w, h] = rect;
    if w / h > aspect {
        let nw = h * aspect;
        [x + (w - nw) / 2.0, y, nw, h]
    } else {
        let nh = w / aspect;
        [x, y + (h - nh) / 2.0, w, nh]
    }
}

/// Minutes and seconds left on `name`: running, or its full length when not started; minus when over.
fn duration_text(left: u32) -> String {
    if left >= 3600 {
        format!("{}:{:02}:{:02}", left / 3600, left / 60 % 60, left % 60)
    } else {
        format!("{:02}:{:02}", left / 60, left % 60)
    }
}

/// Round named timers as the booth does, including the last partial second.
fn timer_text(left: f64) -> String {
    let sign = if left < 0. { "-" } else { "" };
    let seconds = left.abs().ceil() as u64;
    format!("{sign}{:02}:{:02}", seconds / 60, seconds % 60)
}

fn stage_slide(show: &Show, screen: &Screen, now: f64) -> renderer::Slide {
    let (w, h) = (screen.width as f32, screen.height as f32);
    let text =
        |text: String, rect: [f32; 4], size: f32, color: [f32; 4], align: HAlign| Element::Text {
            text,
            font: "Noto Sans".into(),
            bold: true,
            italic: false,
            wrap: true,
            shrink: true,
            align,
            valign: VAlign::Middle,
            rect,
            max_size: size,
            style: Style {
                min_scale: 0.,
                fill: color,
                outline: [0.0; 4],
                outline_width: 0.0,
                shadow: [0.0; 4],
                shadow_offset: [0.0; 2],
                shadow_blur: 1.0,
                band: [0.0; 4], band_shape: None, band_mode: Default::default(),
                stage_entry: None,
                lyric: None,
            },
        };
    let (ch, cm, cs) = crate::wall::now();
    let clock = format!("{ch:02}:{cm:02}:{cs:02}");
    let timer = show.timers.last().filter(|_| show.stage_timer.is_none()).map(|t| {
        let (left, _) = t.reading(now);
        (format!("{} {}", t.name, timer_text(left)), left < 0.)
    });
    let current = slide_text(show.current());
    let next = slide_text(show.stage_upcoming().map(|(slide, _)| slide));
    let bar = h * 0.1;
    let id = key((
        "stage",
        &screen.id,
        show.index,
        show.revision,
        &current,
        &next,
        &clock,
        &timer,
    ));
    let mut elements = vec![
        text(
            clock.clone(),
            [w * 0.6, 0.0, w * 0.38, bar],
            bar * 0.8,
            [1.0, 1.0, 1.0, 1.0],
            HAlign::Right,
        ),
        text(
            current,
            [w * 0.03, bar, w * 0.94, h * 0.55],
            h * 0.12,
            [1.0, 1.0, 1.0, 1.0],
            HAlign::Center,
        ),
        Element::Rect {
            rect: [w * 0.03, bar + h * 0.57, w * 0.94, 2.0],
            color: [0.4, 0.4, 0.45, 1.0],
        },
        text(
            next,
            [w * 0.03, bar + h * 0.6, w * 0.94, h * 0.28],
            h * 0.07,
            [0.62, 0.68, 0.78, 1.0],
            HAlign::Center,
        ),
    ];
    if let Element::Text { style, .. } = &mut elements[1] {
        style.stage_entry = show.stage_entry(screen, now);
    }
    if let Some((t, overrun)) = timer {
        elements.push(text(
            t,
            [w * 0.02, 0.0, w * 0.55, bar],
            bar * 0.8,
            if overrun {
                [1.0, 0.25, 0.2, 1.0]
            } else {
                [1.0, 0.85, 0.2, 1.0]
            },
            HAlign::Left,
        ));
    }
    renderer::Slide { id, elements }
}

#[cfg(test)]
mod kept_text_tests {
    use super::*;

    #[test]
    fn imported_pages_fit_each_output_and_honor_explicit_placement() {
        let source = Slide {
            size: [1920., 3162.],
            source_text: Some(model::SourceText::default()),
            ..Default::default()
        };
        let bounds = |source: &Slide, design: Option<&model::ScreenDesign>, width, height| {
            let screen = Screen { width, height, ..Default::default() };
            let mut page = renderer::Slide {
                id: 1,
                elements: vec![Element::Rect {
                    rect: [0., 0., width as f32, height as f32],
                    color: [1.; 4],
                }],
            };
            position_picture(&mut page, &mut [], &screen, design, source);
            let Element::Rect { rect, .. } = page.elements[0] else { unreachable!() };
            rect
        };
        let [left, top, width, height] = bounds(&source, None, 1920, 1080);
        assert!((width - 1080. * 1920. / 3162.).abs() < 0.01);
        assert!((left * 2. + width - 1920.).abs() < 0.01 && top.abs() < 0.01 && (height - 1080.).abs() < 0.01);
        let mut design = model::ScreenDesign::default();
        let wide = Slide { size: [1920., 1080.], ..source.clone() };
        assert_eq!(bounds(&wide, Some(&design), 1024, 768), [0., 96., 1024., 576.]);
        design.picture_fill = Some(true);
        let [_, y, w, h] = bounds(&source, Some(&design), 1920, 1080);
        assert!(y < 0. && (w - 1920.).abs() < 0.01 && (h - 3162.).abs() < 0.01);
        design.picture_fill = None;
        design.picture_rect = Some([0.25, 0., 0.5, 1.]);
        assert_eq!(bounds(&source, Some(&design), 1920, 1080), [480., 0., 960., 1080.]);
        let ordinary = Slide { source_text: None, ..source };
        assert_eq!(bounds(&ordinary, None, 1920, 1080), [0., 0., 1920., 1080.]);
    }

    #[test]
    fn stage_reads_a_picture_slides_kept_text() {
        let picture = Slide {
            elements: vec![ModelElement::Image { group: String::new(),
                name: "Slide".into(),
                rect: [0.0; 4],
                path: String::new(),
                opacity: 1.0,
            }],
            source_text: Some(model::SourceText {
                paragraphs: vec!["Rancangan damai".into(), " ".into(), "Firman-Nya".into()],
                clicks: Vec::new(),
            }),
            ..Default::default()
        };
        assert_eq!(slide_text(Some(&picture)), "Rancangan damai\nFirman-Nya");
        let text = Slide {
            elements: vec![ModelElement::Text(model::TextBox {
                text: "Haleluya".into(),
                ..Default::default()
            })],
            ..Default::default()
        };
        assert_eq!(slide_text(Some(&text)), "Haleluya");
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use engine::model::{ScreenLook, TextBox};

    #[test]
    fn pptx_path_uses_the_placed_page_and_has_no_rate_dependent_step() {
        let frames = [
            [0.1, 0.2, 0.3, 0.4],
            [0.6, 0.3, 0.4, 0.4],
            [0.1, 0.2, 0.3, 0.4],
        ];
        let rect = [100., 50., 1000., 500.];
        for rate in [30, 60] {
            for (n, expected) in [
                (0, [200., 150., 300., 200.]),
                (rate / 2, [700., 200., 400., 200.]),
                (rate, [200., 150., 300., 200.]),
            ] {
                assert_eq!(
                    pptx_position(&frames, rect, n as f32 / rate as f32),
                    Some(expected)
                );
            }
        }
        assert_eq!(pptx_position(&[], rect, 0.5), None);
    }

    #[test]
    fn pptx_duration_ends_on_the_same_millisecond_at_thirty_and_sixty_fps() {
        let page = |label: &str| Slide {
            id: format!("deck-clock-s{label}"), label: label.into(), enabled: true,
            elements: vec![ModelElement::Image { group: String::new(),
                name: "PowerPoint".into(), rect: [0., 0., 1920., 1080.],
                path: format!("{label}.png"), opacity: 1.,
            }],
            transition: Some(model::Transition { name: "dissolve".into(), duration: 1.2, direction: None }),
            ..Default::default()
        };
        let mut click = page("2.1");
        click.pptx_phases.push(model::PptxPhase {
            delay_ms: 0, bounds: None, transition: click.transition.clone().unwrap(),
        });
        let doc = Presentation {
            id: "deck-clock".into(), library: "PPT".into(),
            groups: vec![model::Group { slides: vec![page("1"), page("2"), click], ..Default::default() }],
            ..Default::default()
        };
        let mut show = Show::new(&Library::default(), Arc::new(doc), 1);
        for (fps, frames) in [(30., 36.), (60., 72.)] {
            show.go(0, 0.);
            for (index, start) in [(1, 2.), (2, 4.)] {
                show.go(index, start);
                assert!(show.transition_progress(start + (frames - 1.) / fps) < 1.);
                assert_eq!(show.transition_progress(start + frames / fps), 1.);
            }
        }
    }

    #[test]
    fn pptx_phases_share_the_take_clock_and_stop_on_rewind_clear_or_settle() {
        let cue = |label: &str| Slide {
            id: format!("deck-test-s{label}"), label: label.into(), enabled: true,
            elements: vec![ModelElement::Image { group: String::new(),
                name: "PowerPoint".into(), rect: [0., 0., 1920., 1080.],
                path: format!("{label}.png"), opacity: 1.,
            }],
            pptx_phases: [0, 500].map(|delay_ms| model::PptxPhase {
                delay_ms, bounds: None,
                transition: model::Transition { name: "Fade".into(), duration: 0.25, direction: None },
            }).into(),
            ..Default::default()
        };
        let doc = Presentation {
            id: "deck-test".into(), library: "PPT".into(),
            groups: vec![model::Group { slides: vec![cue("1"), cue("1.1")], ..Default::default() }],
            ..Default::default()
        };
        let mut show = Show::new(&Library::default(), Arc::new(doc), 1);
        show.go(1, 2.);
        let phases = show.pptx.as_ref().unwrap();
        assert_eq!((phases[0].start, phases[0].end), (0., 0.25));
        assert_eq!((phases[1].start, phases[1].end), (0.75, 1.));
        assert!(phases[0].image.is_some() && phases[1].image.is_none());
        show.go(0, 2.5);
        assert!(show.pptx.is_none());
        show.go(1, 3.);
        assert!(show.pptx.is_some());
        show.settle();
        assert!(show.pptx.is_none());
        show.go(0, 4.);
        show.go(1, 5.);
        assert!(show.pptx.is_some());
        show.clear(Layer::Slide, 5.1);
        assert!(show.pptx.is_none());
    }

    #[test]
    fn grouped_text_uses_the_current_cue_and_never_delays_a_clear_or_overrides_a_wipe() {
        use renderer::TextGroup;
        let line = Slide {
            enabled: true,
            elements: vec![ModelElement::Text(TextBox { text: "A line".into(), ..Default::default() })],
            ..Default::default()
        };
        let song = Presentation {
            id: "song".into(), library: "Song".into(),
            groups: vec![model::Group { slides: vec![line.clone(), line], ..Default::default() }],
            ..Default::default()
        };
        let mut show = Show::new(&Library::default(), Arc::new(song), 1);
        for (entrance, by) in [
            (Entrance::Lines, TextGroup::Line), (Entrance::Words, TextGroup::Word),
            (Entrance::Characters, TextGroup::Character),
            (Entrance::FocusCharacters, TextGroup::FocusCharacters),
            (Entrance::FocusWords, TextGroup::FocusWords),
            (Entrance::PopWords, TextGroup::PopWords),
            (Entrance::WaveCharacters, TextGroup::WaveCharacters),
            (Entrance::SlideLines, TextGroup::SlideLines),
            (Entrance::ZoomLines, TextGroup::ZoomLines),
            (Entrance::LightSweep, TextGroup::LightSweep),
            (Entrance::UnveilLines, TextGroup::UnveilLines),
            (Entrance::CurtainLines, TextGroup::CurtainLines),
            (Entrance::GatherLines, TextGroup::GatherLines),
            (Entrance::CascadeLetters, TextGroup::CascadeLetters),
            (Entrance::SwingWords, TextGroup::SwingWords),
            (Entrance::BounceWords, TextGroup::BounceWords),
            (Entrance::FoldWords, TextGroup::FoldWords),
            (Entrance::ScatterLetters, TextGroup::ScatterLetters),
            (Entrance::ElasticLines, TextGroup::ElasticLines),
        ] {
            show.look = Some(Arc::new(Look { entrance, ..Default::default() }));
            show.go(1, 3.0);
            let start = (Transition::Reveal(by, renderer::TextOrder::Start), 0.);
            assert_eq!(show.audience_transition(3.0, 1080, true, true), start);
            show.go(0, 3.1);
            assert_eq!(show.audience_transition(3.1, 1080, true, true), start);
            assert_eq!(show.audience_transition(3.82, 1080, true, true).1, 0.5);
            assert_eq!(show.audience_transition(4.55, 1080, true, true).1, 1.);
            assert_eq!(show.audience_transition(3.1, 1080, true, false).0, Transition::Dissolve);
            show.transition = (Transition::Wipe(renderer::Direction::Left), 0.5);
            assert_eq!(show.audience_transition(3.1, 1080, false, true).0, show.transition.0);
        }
    }

    #[test]
    fn the_first_text_take_after_a_deck_image_or_video_keeps_its_card_animation() {
        let element = ModelElement::Text(TextBox { text: "Sing with me".into(), ..Default::default() });
        let slide = |id: &str, elements| Slide { id: id.into(), enabled: true, elements, ..Default::default() };
        let presentation = |id: &str, library: &str, slides| Arc::new(Presentation {
            id: id.into(), library: library.into(),
            groups: vec![model::Group { slides, ..Default::default() }], ..Default::default()
        });
        let song = presentation("song", "Song", vec![slide("verse", vec![element.clone()])]);
        let rect = [0., 0., 1920., 1080.];
        for media in [
            ModelElement::Image { group: String::new(), name: "page".into(), path: "slide.png".into(), opacity: 1., rect },
            ModelElement::Video { name: "clip".into(), path: "clip.mp4".into(), opacity: 1., rect, looping: false },
        ] {
            let before = presentation("file", "PPT", vec![slide("page", vec![media, element.clone()])]);
            let mut show = Show::new(&Library::default(), before.clone(), 1);
            let private = model::CardDisplay {
                look: Look { entrance: Entrance::Words, ..Default::default() }, ..Default::default()
            };
            show.set_item_preset(None, Some(&private));
            show.go(0, 0.);
            assert_eq!(show.active_entrance(), Entrance::None, "do not animate a media page");
            show.switch(song.clone(), 1, None, vec![], None, 0, 1.);
            assert_eq!(show.active_entrance(), Entrance::Words);
            let (effect, start) = show.output_transition(Some("wall"), 1., 720, true, true);
            assert!(matches!(effect, Transition::Reveal(renderer::TextGroup::Word, _)));
            assert_eq!(start, 0.);
            assert_eq!(effect.outgoing_opacity(0.), 1.);
            assert_eq!(effect.outgoing_opacity(0.2), 0.);
            show.switch(before, 1, None, vec![], None, 0, 2.);
            assert_eq!(show.active_entrance(), Entrance::None);
        }
    }

    #[test]
    fn song_defaults_follow_saved_presets_from_the_next_take_and_allow_exceptions() {
        let line = Slide { enabled: true, elements: vec![ModelElement::Text(TextBox {
            text: "Sing".into(), ..Default::default()
        })], ..Default::default() };
        let song = Arc::new(Presentation {
            id: "song".into(), library: "Song".into(),
            groups: vec![model::Group { slides: vec![line.clone(), line.clone()], ..Default::default() }],
            ..Default::default()
        });
        let mut preset = Look { id: "1".into(), name: "Lirik".into(),
            entrance: Entrance::Words, lyric_default: true, entrance_duration_ms: Some(2000),
            reveal_direction: model::RevealDirection::End, after_motion: model::AfterMotion::Grow,
            motion_amount: model::MotionAmount::Standard, ..Default::default()
        };
        let mut show = Show::new(&Library { looks: vec![preset.clone()], ..Default::default() }, song.clone(), 1);
        let reveal = Transition::Reveal(renderer::TextGroup::Word, renderer::TextOrder::End);
        assert_eq!(show.audience_transition(1., 720, true, true), (reveal, 0.5));
        preset.entrance_duration_ms = Some(4000);
        assert!(show.edit_look(preset.clone()));
        assert_eq!(show.audience_transition(1., 720, true, true), (reveal, 0.5));
        assert_eq!(show.audience_transition(6., 720, true, true), (Transition::Drift { scale: 1.02, dy: 0. }, 1.));
        assert_eq!(show.audience_transition(10., 720, true, true), show.audience_transition(50., 720, true, true));
        let mut private = model::CardDisplay::default();
        show.set_item_preset(None, Some(&private));
        show.go(1, 7.);
        assert_eq!(show.audience_transition(8., 720, true, true), (reveal, 0.25));
        assert_eq!(show.transition_progress(8.), 0.25);
        assert_eq!(show.active_entrance(), Entrance::Words);
        for library in ["Ayat", "Liturgi", "PPT"] {
            let other = Presentation { library: library.into(), ..(*song).clone() };
            assert!(show.animation_for(&other, &line).is_none());
        }
        private.look.entrance = Entrance::Off;
        show.set_item_preset(None, Some(&private));
        show.go(0, 8.);
        assert_eq!(show.audience_transition(8., 720, true, true).1, 1.);
        private.look.entrance = Entrance::Rise;
        show.set_item_preset(None, Some(&private));
        show.go(1, 9.);
        assert!(matches!(show.audience_transition(9., 720, true, true).0, Transition::Enter(_)));
        show.clear(Layer::Slide, 9.1);
        assert_eq!(show.audience_transition(9.1, 720, true, false).0, Transition::Dissolve);
        assert_eq!(show.active_entrance(), Entrance::None);
    }

    #[test]
    fn one_output_exception_keeps_shared_motion_and_restarts_on_the_next_cue_only() {
        let line = Slide { enabled: true, elements: vec![ModelElement::Text(TextBox {
            text: "La".repeat(80), ..Default::default()
        })], ..Default::default() };
        let song = Arc::new(Presentation {
            id: "song".into(), library: "Song".into(),
            groups: vec![model::Group { slides: vec![line.clone(), line], ..Default::default() }],
            ..Default::default()
        });
        let preset = Look { id: "1".into(), name: "Lirik".into(), entrance: Entrance::Words,
            lyric_default: true, entrance_duration_ms: Some(2000), ..Default::default() };
        let mut show = Show::new(&Library { looks: vec![preset], ..Default::default() }, song, 1);
        let mut private = model::CardDisplay::default();
        for (id, entrance) in [("wall", Entrance::Off), ("stream", Entrance::Lines)] {
            private.look.screens.push(ScreenLook { screen_id: id.into(), design: Some(model::ScreenDesign {
                motion: Some(model::TextMotion { entrance, duration_ms: 4000, adaptive: true,
                    direction: model::RevealDirection::Center, ..Default::default() }), ..Default::default()
            }), ..Default::default() });
        }
        show.set_item_preset(None, Some(&private));
        show.go(1, 5.);
        let at = |id| show.output_transition(Some(id), 5.8, 720, true, true);
        assert_eq!(at("wall").1, 1.);
        assert_eq!(at("stream"), (Transition::Reveal(renderer::TextGroup::Line, renderer::TextOrder::Center), 1.));
        assert_eq!(at("other").0, Transition::Reveal(renderer::TextGroup::Word, renderer::TextOrder::Start));
        assert!((at("other").1 - 0.4).abs() < 0.001);
        show.go(0, 5.85);
        assert_eq!(show.output_transition(Some("stream"), 5.85, 720, true, true).1, 0.);
    }

    #[test]
    fn a_card_with_its_own_background_follows_each_change_of_its_preset() {
        let (dark, solid) = (model::Band::Soft { color: None }, model::Band::Soft { color: Some([1.; 4]) });
        let line = Slide { enabled: true, elements: vec![ModelElement::Text(TextBox { text: "Haleluya".into(), ..Default::default() })],
            ..Default::default() };
        let song = Arc::new(Presentation { id: "song".into(), library: "Song".into(),
            groups: vec![model::Group { slides: vec![line.clone(), line], ..Default::default() }], ..Default::default() });
        let look = |id: &str, name: &str, band| Look { id: id.into(), name: name.into(), screens: vec![ScreenLook {
            screen_id: "room".into(), foreground: true, background: true, band, ..Default::default() }], ..Default::default() };
        let lib = Library { looks: vec![look("1", "Lirik", model::Band::None), look("2", "Akustik", solid)], ..Default::default() };
        let mut show = Show::new(&lib, song, 1);
        show.auto = Arc::new(AutoRules { on: true, looks: [(Kind::Lyrics, 0)].into(), ..Default::default() });
        let mut card = model::CardDisplay { own_backgrounds: Some(vec!["room".into()]), ..Default::default() };
        card.look.id = "card:1".into();
        card.look.screens.push(ScreenLook { screen_id: "room".into(), foreground: true, background: false, ..Default::default() });
        let on_air = |show: &Show| {
            let look = show.look.as_ref().unwrap();
            (show.look_name().unwrap(), look.screens[0].band, look.screens[0].background)
        };
        show.set_item_preset(None, Some(&card));
        show.go(0, 1.);
        assert_eq!(on_air(&show), ("Lirik".into(), model::Band::None, false));
        assert!(show.look_auto, "the card still uses the automatic preset");
        // At once on the slide on air, as for every card on that preset, and on the slides after it.
        show.edit_look(look("1", "Lirik", dark));
        assert_eq!(on_air(&show), ("Lirik".into(), dark, false));
        show.go(1, 2.);
        assert_eq!(on_air(&show), ("Lirik".into(), dark, false));
        // Another preset for this card keeps the background of the card.
        show.set_item_preset(Some("2".into()), Some(&card));
        show.go(0, 3.);
        assert_eq!(on_air(&show), ("Akustik".into(), solid, false));
        // The operator's pick in Live holds whole until Auto again.
        assert!(show.pick_look("Lirik"));
        assert_eq!(on_air(&show), ("Lirik".into(), dark, true));
        show.edit_look(look("1", "Lirik", model::Band::None));
        assert_eq!(on_air(&show), ("Lirik".into(), model::Band::None, true));
        show.auto_again(None);
        assert_eq!(on_air(&show), ("Akustik".into(), solid, false));
        // A preset that was deleted meanwhile: the automatic one, still with the card's background.
        show.set_item_preset(Some("gone".into()), Some(&card));
        show.kind = None;
        show.go(1, 4.);
        assert_eq!(on_air(&show), ("Lirik".into(), model::Band::None, false));
        // The next card has nothing of its own.
        show.set_item_preset(None, None);
        show.kind = None;
        show.go(0, 5.);
        assert_eq!(on_air(&show), ("Lirik".into(), model::Band::None, true));
        // The library is replaced while such a card is on air.
        show.set_item_preset(None, Some(&card));
        show.go(1, 6.);
        show.rebase(Arc::new(Library { looks: vec![look("1", "Lirik", solid)], ..Default::default() }));
        let now = show.look.as_ref().unwrap();
        assert_eq!((now.screens[0].band, now.screens[0].background), (solid, false));
    }

    #[test]
    fn a_repeated_slide_can_emphasize_one_screen_while_stage_only_moves_the_current_line() {
        use renderer::TextGroup;
        let line = |id: &str| Slide { id: id.into(), enabled: true,
            elements: vec![ModelElement::Text(TextBox { text: id.into(), ..Default::default() })],
            ..Default::default() };
        let song = Arc::new(Presentation {
            library: "Song".into(),
            groups: vec![model::Group { slides: vec![line("chorus"), line("verse"), line("chorus")], ..Default::default() }],
            ..Default::default()
        });
        let mut preset = Look { id: "1".into(), name: "Lirik".into(), entrance: Entrance::FocusWords,
            lyric_default: true, ..Default::default() };
        let effect = |entrance| model::TextMotion { entrance, duration_ms: 1000, ..Default::default() };
        *motion_slot(&mut preset, "cast") = Some(effect(Entrance::Fade));
        let mut show = Show::new(&Library { looks: vec![preset], ..Default::default() }, song, 1);
        let stage = Screen { id: "stage".into(), stage: true, width: 1920, height: 1080, ..Default::default() };
        assert!(show.stage_entry(&stage, 0.1).is_none());
        let mut card = model::CardDisplay::default();
        card.look.entrance = Entrance::Rise;
        for (screen, entrance) in [("", Entrance::PopWords), ("stage", Entrance::Lines), ("led", Entrance::Off)] {
            card.look.slide_motions.push(model::SlideMotion {
                slide_id: "chorus".into(), screen_id: screen.into(), motion: effect(entrance),
            });
        }
        show.set_item_preset(None, Some(&card));
        for index in [0, 1, 2] {
            show.go(index, 5.);
            let at = |screen| show.output_transition(Some(screen), 5.5, 720, true, true).0;
            assert_eq!(at("cast"), Transition::Enter(0.));
            if index == 1 {
                assert!(show.stage_entry(&stage, 5.5).is_none());
                assert!(matches!(at("led"), Transition::Enter(n) if n > 0.));
            } else {
                assert!(matches!(at("other"), Transition::Reveal(TextGroup::PopWords, _)));
                assert_ne!(at("led"), at("other"));
                let frame = stage_slide(&show, &stage, 5.5);
                let active: Vec<_> = frame.elements.iter().enumerate().filter_map(|(i, e)| match e {
                    Element::Text { style, .. } => style.stage_entry.map(|(g, _, p)| (i, g, p)),
                    _ => None,
                }).collect();
                assert_eq!(active, [(1, TextGroup::Line, 0.5)]);
                assert_eq!(show.stage_entry(&stage, 6.1), None);
            }
        }
        show.clear(Layer::Slide, 5.6);
        assert_eq!(show.stage_entry(&stage, 5.7), None);
    }

    #[test]
    fn a_card_look_survives_reloading_a_same_named_preset_and_undo() {
        let shared = Look { id: "shared".into(), name: "Lyrics".into(), ..Default::default() };
        let local = Look { id: "card:song".into(), entrance: Entrance::Words, ..shared.clone() };
        let mut lib = Library { looks: vec![shared.clone()], ..Default::default() };
        let mut show = Show::new(&lib, Arc::new(Presentation::default()), 1);
        show.set_item_preset(None, Some(&model::CardDisplay { look: local.clone(), ..Default::default() }));
        show.apply_item_preset();
        show.rebase(Arc::new(lib.clone()));
        assert_eq!(show.look.as_deref(), Some(&local));
        // Imported cards can also have been copied from the shared preset.
        lib.looks[0].id = local.id.clone();
        show.rebase(Arc::new(lib.clone()));
        let held = show.layers();
        assert!(show.edit_look(Look { entrance: Entrance::Lines, ..lib.looks[0].clone() }));
        assert_eq!(show.look.as_deref(), Some(&local));
        assert!(show.pick_look(&shared.name));
        assert_eq!(show.look.as_ref().unwrap().entrance, Entrance::Lines);
        show.restore(&held, 1.);
        assert_eq!(show.look.as_deref(), Some(&local));
    }

    #[test]
    fn an_imported_transition_yields_only_to_the_text_effect_chosen_for_that_output() {
        let line = Slide { enabled: true, elements: vec![ModelElement::Text(TextBox {
            text: "New line".into(), ..Default::default()
        })], ..Default::default() };
        let song = Arc::new(Presentation {
            id: "song".into(), library: "Song".into(),
            transition: Some(model::Transition { name: "Fade Gray".into(), duration: 1., direction: None }),
            groups: vec![model::Group { slides: vec![line], ..Default::default() }],
            ..Default::default()
        });
        let mut preset = Look { id: "1".into(), name: "Lirik".into(), lyric_default: true, ..Default::default() };
        let mut show = Show::new(&Library { looks: vec![preset.clone()], ..Default::default() }, song, 1);
        let at = |show: &Show, screen, time| show.output_transition(Some(screen), time, 720, true, true).0;
        assert!(matches!(at(&show, "wall", 0.), Transition::FadeThrough(_)));
        preset.entrance = Entrance::Words;
        assert!(show.edit_look(preset.clone()));
        assert!(matches!(at(&show, "wall", 0.1), Transition::FadeThrough(_)));
        show.go(0, 1.);
        assert!(matches!(at(&show, "wall", 1.), Transition::Reveal(renderer::TextGroup::Word, _)));
        preset.entrance = Entrance::Off;
        assert!(show.edit_look(preset));
        assert!(matches!(at(&show, "wall", 1.1), Transition::Reveal(renderer::TextGroup::Word, _)));
        let mut private = model::CardDisplay::default();
        private.look.screens.push(ScreenLook { screen_id: "cast".into(), design: Some(model::ScreenDesign {
            motion: Some(model::TextMotion { entrance: Entrance::Characters, ..Default::default() }), ..Default::default()
        }), ..Default::default() });
        show.set_item_preset(None, Some(&private));
        show.go(0, 2.);
        assert!(matches!(at(&show, "cast", 2.), Transition::Reveal(renderer::TextGroup::Character, _)));
        assert!(matches!(at(&show, "wall", 2.), Transition::FadeThrough(_)));
    }

    #[test]
    fn graphics_are_scoped_replacing_timed_and_clearable_without_stepping() {
        let screen = |id: &str| Screen { id: id.into(), output: format!("ndi:{id}"), ..Default::default() };
        let lib = Library { screens: vec![screen("cast"), Screen { stage: true, ..screen("stage") }], ..Default::default() };
        let mut show = Show::new(&lib, Arc::new(Presentation::default()), 1);
        let mut title = api::pb::LiveGraphic { screen_id: "stage".into(), headline: "Speaker".into(),
            seconds: 8, ..Default::default() };
        assert!(show.take_graphic(title.clone(), 1.).is_err());
        title.screen_id = "cast".into();
        show.set_output_visible("cast", false, 1.);
        assert!(show.take_graphic(title.clone(), 1.).is_err());
        show.set_output_visible("cast", true, 2.);
        show.take_graphic(title.clone(), 2.).unwrap();
        title.headline = "Second".into();
        show.take_graphic(title.clone(), 9.).unwrap();
        assert_eq!(show.graphic(10.).unwrap().headline, "Second");
        let expired = show.graphic(10.).unwrap().clone();
        assert!(show.graphic(17.).is_none());
        assert!(show.hide_graphic(&expired, 17.).is_err());
        title.seconds = 0;
        show.take_graphic(title.clone(), 18.).unwrap();
        let first = show.graphic(18.).unwrap().clone();
        show.take_graphic(first.clone(), 19.).unwrap();
        let second = show.graphic(19.).unwrap().clone();
        assert_ne!(first.take_id, second.take_id);
        assert!(show.hide_graphic(&first, 20.).is_err());
        assert_eq!(show.graphic(20.), Some(&second));
        show.hide_graphic(&second, 20.).unwrap();
        assert!(show.graphic(20.).is_none());
        show.take_graphic(title, 21.).unwrap();
        assert!(show.graphic(900.).is_some());
        show.clear(Layer::Props, 901.);
        assert!(show.graphic(901.).is_none());
        assert_eq!(show.index, 0);
    }

    #[test]
    fn consecutive_lyrics_are_immediate_without_changing_authored_timing_or_clears() {
        let line = Slide {
            enabled: true,
            elements: vec![ModelElement::Text(TextBox { text: "A line".into(), ..Default::default() })],
            ..Default::default()
        };
        let fade = model::Transition { name: "dissolve".into(), duration: 0.8, direction: None };
        let mut song = Presentation {
            id: "song".into(), library: "Song".into(),
            groups: vec![model::Group { slides: vec![
                line.clone(), line.clone(),
                Slide { transition: Some(fade.clone()), ..line.clone() },
                Slide { enabled: true, ..Default::default() },
            ], ..Default::default() }],
            ..Default::default()
        };
        let run = |p: &Presentation| {
            let mut show = Show::new(&Library::default(), Arc::new(p.clone()), 1);
            assert_eq!(show.transition_progress(0.0), 0.0);
            show.go(1, 2.0);
            show
        };
        let mut show = run(&song);
        assert_eq!(show.transition_progress(2.0), 1.0);
        assert_eq!(show.live_since(), 2.0);
        show.clear(Layer::Slide, 3.0);
        assert_eq!(show.transition_progress(3.0), 0.0);
        show.go(1, 4.0);
        assert_eq!(show.transition_progress(4.0), 0.0);
        show.go(2, 5.0);
        assert!((show.transition_progress(5.4) - 0.5).abs() < 0.001);
        show.go(3, 6.0);
        assert_eq!(show.transition_progress(6.0), 0.0);
        song.transition = Some(fade);
        assert_eq!(run(&song).transition_progress(2.0), 0.0);
        song.transition = None;
        song.library = "PPT".into();
        assert_eq!(run(&song).transition_progress(2.0), 0.0);
    }

    #[test]
    fn liturgy_keeps_each_page_whole_on_forward_back_seek_and_clear() {
        let hall = Screen { id: "hall".into(), ..Default::default() };
        let cast = Screen { id: "video".into(), ..Default::default() };
        let part = |id: &str, text: &str| Slide {
            id: id.into(), enabled: true, size: [1920., 1080.],
            elements: vec![ModelElement::Text(TextBox {
                text: text.into(), rect: [140., 760., 1640., 240.], ..Default::default()
            })], ..Default::default()
        };
        let mut doc = Presentation {
            id: "creed".into(), library: "Liturgi".into(), liturgy_screen_id: cast.id.clone(),
            groups: vec![
                model::Group { id: "first".into(), slides: vec![part("1", "a\nb"), part("2", "c\nd"), part("3", "e\nf")], ..Default::default() },
                model::Group { id: "second".into(), slides: vec![part("4", "g\nh")], ..Default::default() },
            ], ..Default::default()
        };
        let wire = api::convert::presentation(&doc);
        let roundtrip = api::convert::presentation_back(&wire);
        assert_eq!(roundtrip.liturgy_screen_id, "video");
        let mut show = Show::new(&Library::default(), Arc::new(roundtrip), 1);
        let page = |show: &Show, screen: &Screen| slide_text(show.audience_for(screen).0.map(|s| s.0));
        let first = "a\nb\nc\nd\ne\nf";
        for (i, (target, whole, fragment)) in [(0, first, "a\nb"), (1, first, "c\nd"), (2, first, "e\nf"),
            (3, "g\nh", "g\nh"), (2, first, "e\nf"), (0, first, "a\nb")].into_iter().enumerate() {
            show.go(target, i as f64);
            assert_eq!(page(&show, &hall), whole);
            assert_eq!(page(&show, &cast), fragment);
            assert_eq!(slide_text(show.current()), fragment);
            if i > 0 {
                let (current, previous) = show.audience_for(&hall);
                assert_eq!(std::ptr::eq(current.unwrap().0, previous.unwrap().0), !matches!(i, 3 | 4));
            }
        }
        let mut edited = doc.clone();
        edited.groups[0].slides[1] = part("2", "c\nchanged");
        assert!(!show.preserves_live_lyrics(&edited));
        show.clear(Layer::Slide, 8.);
        assert!(show.preserves_live_lyrics(&edited));
        assert_eq!(page(&show, &hall), "");
        assert_eq!(page(&show, &cast), "");
        assert_eq!(slide_text(show.audience_for(&hall).1.map(|s| s.0)), first);
        doc.groups[0].slides[1].enabled = false;
        assert!(doc.liturgy_pages().is_err());
        doc.groups[0].slides[1] = part("2", " ");
        assert!(doc.liturgy_pages().is_err());
        doc.groups[0].slides[1] = part("4", "c\nd");
        assert!(doc.liturgy_pages().is_err());
    }

    #[test]
    fn liturgy_uses_authored_layout_until_a_preset_is_selected() {
        let screen = Screen { id: "audience".into(), width: 1920, height: 1080, ..Default::default() };
        let source = Slide {
            id: "response".into(), enabled: true, size: [1920.0, 1080.0],
            elements: vec![ModelElement::Text(TextBox {
                text: "Jemaat: Amin.".into(), ..Default::default()
            })],
            ..Default::default()
        };
        let preset = Look {
            id: "lyrics".into(), name: "Lirik".into(),
            screens: vec![ScreenLook { screen_id: screen.id.clone(), template: Some(source.clone()), ..Default::default() }],
            ..Default::default()
        };
        let library = Library { screens: vec![screen.clone()], looks: vec![preset], ..Default::default() };
        let document = Arc::new(Presentation {
            library: "Liturgi".into(),
            groups: vec![model::Group { slides: vec![source], ..Default::default() }],
            ..Default::default()
        });
        let mut show = Show::new(&library, document, 1);
        assert!(show.template_for(&screen, None).is_none());
        assert_eq!(slide_text(show.current()), "Jemaat: Amin.");
        show.set_item_preset(Some("lyrics".into()), None);
        show.go(0, 1.0);
        assert!(show.template_for(&screen, None).is_some());
    }

    #[test]
    fn scripture_theme_keeps_its_graphic_and_separates_the_verse_from_the_reference() {
        let source = Slide {
            elements: vec![
                ModelElement::Text(TextBox { name: engine::bible::VERSE_BOX.into(), text: "verse content".into(), ..Default::default() }),
                ModelElement::Text(TextBox { name: engine::bible::REFERENCE_BOX.into(), text: "Yohanes 3:16".into(), ..Default::default() }),
            ],
            ..Default::default()
        };
        let graphic = ModelElement::Image { group: String::new(), name: "Banner".into(), path: "banner.png".into(), rect: [0.0, 820.0, 1920.0, 260.0], opacity: 1.0 };
        let theme = Slide {
            elements: vec![
                graphic,
                ModelElement::Text(TextBox { name: "Content".into(), size: 48.0, rect: [140.0, 820.0, 1640.0, 120.0], ..Default::default() }),
                ModelElement::Text(TextBox { name: "Reference".into(), size: 30.0, ..Default::default() }),
            ],
            ..Default::default()
        };
        let output = themed(&source, &theme);
        let [ModelElement::Image { path, .. }, ModelElement::Text(verse), ModelElement::Text(reference)] = output.elements.as_slice() else {
            panic!("expected the graphic and both text fields");
        };
        assert_eq!(path, "banner.png");
        assert_eq!(verse.text, "verse content");
        assert_eq!(reference.text, "Yohanes 3:16");

        // "Label ayat" shows the reference alone
        let label = Slide { elements: vec![ModelElement::Text(TextBox { name: engine::bible::REFERENCE_BOX.into(), ..Default::default() })], ..Default::default() };
        assert!(matches!(themed(&source, &label).elements.as_slice(), [ModelElement::Text(t)] if t.text == "Yohanes 3:16"));
    }

    #[test]
    fn scripture_lower_third_clears_with_the_slide_while_stage_stays_plain() {
        const VERSE: &str = "A sample verse";
        const REFERENCE: &str = "Yohanes 3:16";
        let size = [320., 180.];
        let banner = [0., 130., 320., 50.];
        let path = std::env::temp_dir().join(format!("mp-scripture-banner-{}.png", std::process::id()));
        image::RgbaImage::from_pixel(32, 5, image::Rgba([48, 120, 192, 255]))
            .save(&path).unwrap();
        let text = |name: &str, value: &str, rect| ModelElement::Text(TextBox {
            name: name.into(), text: value.into(), rect, size: 16., color: [1.; 4],
            ..Default::default()
        });
        let slide = Slide {
            id: "verse".into(), enabled: true, size,
            elements: vec![
                text(engine::bible::VERSE_BOX, VERSE, [20., 20., 280., 64.]),
                text(engine::bible::REFERENCE_BOX, REFERENCE, [20., 84., 280., 20.]),
            ],
            ..Default::default()
        };
        let lower_third = Slide {
            id: "layout-broadcast".into(), size,
            elements: vec![
                ModelElement::Image { group: String::new(),
                    name: "Banner".into(), path: path.to_string_lossy().into_owned(),
                    rect: banner, opacity: 1.,
                },
                text("Content", "", [20., 134., 280., 23.]),
                text("Reference", "", [20., 157., 280., 20.]),
            ],
            ..Default::default()
        };
        let broadcast = Screen {
            id: "broadcast".into(), alpha: true, width: 320, height: 180,
            ..Default::default()
        };
        let stage_screen = Screen {
            id: "stage".into(), stage: true, output: "display:stage".into(),
            width: 320, height: 180, stage_layout: Some("Plain stage".into()),
            ..Default::default()
        };
        let library = Library {
            screens: vec![broadcast.clone(), stage_screen.clone()],
            looks: vec![Look {
                id: "ayat".into(), name: "Ayat".into(),
                screens: vec![ScreenLook {
                    screen_id: broadcast.id.clone(), foreground: true, props: false,
                    template: Some(lower_third), ..Default::default()
                }],
                ..Default::default()
            }],
            stage_layouts: vec![StageLayout {
                name: "Plain stage".into(), size,
                elements: vec![model::StageElement {
                    rect: [20., 35., 280., 100.], element: None,
                    link: StageLink::SlideText { next: false, notes: false },
                }],
                ..Default::default()
            }],
            props: vec![Presentation {
                id: "logo".into(), name: "Logo".into(),
                groups: vec![model::Group {
                    slides: vec![Slide {
                        id: "logo-slide".into(), enabled: true, size,
                        elements: vec![shape([0., 0., 50., 25.], [1.; 4])],
                        ..Default::default()
                    }],
                    ..Default::default()
                }],
                ..Default::default()
            }],
            ..Default::default()
        };
        let document = Arc::new(Presentation {
            id: "scripture".into(), library: "Ayat".into(), bible_reference: Some(REFERENCE.into()),
            groups: vec![model::Group { slides: vec![slide], ..Default::default() }],
            ..Default::default()
        });
        let mut show = Show::new(&library, document, 1);
        show.prop("Logo", true);
        assert_eq!(show.props_on_air(), ["Logo"]);
        show.control_stage_timer(StageTimerOp::Start(60), 0, 0.).unwrap();
        let run = show.stage_timer(0.).unwrap().2;

        let mut cache = Cache::default();
        let mut r = Renderer::for_slide_check(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let mut target = r.output(broadcast.width, broadcast.height);
        frame(&show, &broadcast, 0., 30., &mut cache, &mut r);
        cache.finish_media(&mut r);
        std::fs::remove_file(path).unwrap();

        let visible = frame(&show, &broadcast, 1., 30., &mut cache, &mut r);
        assert_eq!(visible.progress, 1.);
        assert!(visible.props.is_none());
        assert!(matches!(visible.current.as_ref().unwrap().elements.as_slice(), [
            Element::Image { rect, .. }, Element::Text { text: body, .. }, Element::Text { text: reference, .. },
        ] if *rect == banner && body == VERSE && reference == REFERENCE));
        r.render(&mut target, &visible.scene());
        let pixels = r.read_rgba(&target, renderer::AlphaMode::Straight);
        let banner_pixel = (140 * broadcast.width as usize + 4) * 4;
        assert_eq!(pixels[banner_pixel + 3], 255);
        assert_eq!(pixels[3], 0);
        let stage_on_air = frame(&show, &stage_screen, 1., 30., &mut cache, &mut r);

        // F4 clears the live prop and leaves the complete keyed slide intact.
        show.clear(Layer::Props, 2.);
        assert!(show.props_on_air().is_empty());
        let after_props = frame(&show, &broadcast, 2., 30., &mut cache, &mut r);
        r.render(&mut target, &after_props.scene());
        assert_eq!(r.read_rgba(&target, renderer::AlphaMode::Straight), pixels);

        // F2 fades out both the text and its graphic. Stage keeps the current text for the team.
        show.clear(Layer::Slide, 3.);
        let fading = frame(&show, &broadcast, 3. + DEFAULT_TRANSITION.1 / 2., 30., &mut cache, &mut r);
        r.render(&mut target, &fading.scene());
        let alpha = r.read_rgba(&target, renderer::AlphaMode::Straight)[banner_pixel + 3];
        assert!(alpha > 0 && alpha < 255);
        let cleared = frame(&show, &broadcast, 4., 30., &mut cache, &mut r);
        assert!(cleared.current.is_none());
        r.render(&mut target, &cleared.scene());
        assert!(r.read_rgba(&target, renderer::AlphaMode::Straight)
            .chunks_exact(4).all(|pixel| pixel[3] == 0));
        let stage_after_clear = frame(&show, &stage_screen, 4., 30., &mut cache, &mut r);
        for (stage, timer) in [(stage_on_air, "00:59"), (stage_after_clear, "00:56")] {
            assert!(stage.props.is_none() && stage.previews.is_empty());
            let stage_elements = stage.current.unwrap().elements;
            assert!(stage_elements.iter().all(|element| matches!(element,
                Element::Text { .. } | Element::Rect { .. } | Element::RoundedRect { .. })));
            assert!(stage_elements.iter().any(|element| matches!(element,
                Element::Text { text, .. } if text == &format!("{VERSE}\n{REFERENCE}"))));
            assert!(stage_elements.iter().any(|element| matches!(element,
                Element::Text { text, .. } if text == timer)));
        }
        assert_eq!(show.stage_timer(4.), Some((56., true, run)));
    }

    #[test]
    fn editing_in_place_invalidates_only_the_affected_layout() {
        let screen = Screen {
            id: "screen".into(),
            width: 1280,
            height: 720,
            ..Default::default()
        };
        let slide = Slide {
            id: "slide".into(),
            size: [1280.0, 720.0],
            elements: vec![ModelElement::Text(TextBox {
                text: "Kasih setia-Mu".into(),
                ..Default::default()
            })],
            ..Default::default()
        };
        let mut look = Look {
            id: "lyrics".into(),
            name: "Lirik".into(),
            screens: vec![ScreenLook {
                screen_id: screen.id.clone(),
                template: Some(slide.clone()),
                ..Default::default()
            }],
            ..Default::default()
        };
        let mut layout = StageLayout {
            id: "stage".into(),
            name: "Stage".into(),
            size: [1280.0, 720.0],
            ..Default::default()
        };
        let lib = Library {
            looks: vec![look.clone()],
            stage_layouts: vec![layout.clone()],
            ..Default::default()
        };
        let mut show = Show::new(&lib, Arc::new(Presentation::default()), 1);
        let mut cache = Cache::default();
        let convert = |show: &Show, cache: &mut Cache| {
            cache
                .slide(&slide, 1, &screen, show.template_for(&screen, None), false)
                .0
        };
        let before = convert(&show, &mut cache);
        let old_stage = stage_layout(&show, &layout, &screen, 0.0, &mut cache).0;
        look.screens[0].template.as_mut().unwrap().elements.push(
            shape([10.0, 10.0, 200.0, 100.0], [1.0, 0.0, 0.0, 1.0]),
        );
        assert!(show.edit_look(look));
        let after = convert(&show, &mut cache);
        assert_ne!(before.id, after.id);
        assert_eq!(after.elements.len(), before.elements.len() + 1);
        assert_eq!(old_stage.id, stage_layout(&show, &layout, &screen, 0.0, &mut cache).0.id);
        layout.background = Some([0.0, 1.0, 0.0, 1.0]);
        assert!(show.edit_stage_layout(layout));
        let stage = show.find_stage_layout("Stage").unwrap();
        let new_stage = stage_layout(&show, stage, &screen, 0.0, &mut cache).0;
        assert_ne!(old_stage.id, new_stage.id);
        assert_eq!(new_stage.elements.len(), 1);
        assert_eq!(after.id, convert(&show, &mut cache).id);
    }

    #[test]
    fn a_sound_is_named_by_its_file_wherever_it_plays() {
        let cut = model::MediaPlayback { start_ms: 1_500, end_ms: Some(9_000), ..Default::default() };
        let clip = r"C:\Media\clip.mp4";
        for key in [video_key("a1b2", cut, clip, true), video_key("media-item:9bce", Default::default(), clip, false), format!("bg:{clip}")] {
            assert_eq!(video_path(&key), Some(clip), "{key}");
        }
        assert_eq!(video_path(&video_key("media-item:9bce", Default::default(), crate::laptop::KEY, false)), Some("laptop:"));
        assert_eq!(video_path(&video_key("media-item:9bce", Default::default(), "laptop:79", false)), Some("laptop:"));
        assert_eq!(video_path("track:song.mp3"), None);
    }

    #[test]
    fn a_slide_on_its_way_out_keeps_its_own_design() {
        let size = [1920., 1080.];
        let text = |text: &str, top| ModelElement::Text(TextBox {
            name: "Content".into(), text: text.into(), rect: [100., top, 1720., 200.], size: 80., color: [1.; 4], ..Default::default()
        });
        let screen = Screen { id: "cast".into(), width: 480, height: 270, alpha: true, ..Default::default() };
        let look = |name: &str, foreground, top| Look {
            id: name.into(), name: name.into(),
            screens: vec![ScreenLook {
                screen_id: "cast".into(), foreground,
                template: Some(Slide { id: name.into(), size, elements: vec![text("", top)], ..Default::default() }),
                ..Default::default()
            }],
            ..Default::default()
        };
        let document = |library: &str| Arc::new(Presentation {
            id: library.into(), library: library.into(),
            groups: vec![model::Group {
                slides: vec![Slide { id: library.into(), enabled: true, size, elements: vec![text(library, 60.)], ..Default::default() }],
                ..Default::default()
            }],
            ..Default::default()
        });
        let mut r = Renderer::for_slide_check(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let mut cache = Cache::default();
        for shown in [true, false] {
            let lib = Library { screens: vec![screen.clone()], looks: vec![look("Lirik", shown, 800.), look("Ayat", true, 100.)], ..Default::default() };
            let mut show = Show::new(&lib, document("Song"), 1);
            let song = frame(&show, &screen, 1., 30., &mut cache, &mut r).current.map(|s| s.id);
            assert_eq!(song.is_some(), shown);
            show.switch(document("Ayat"), 1, None, vec![], None, 0, 2.);
            let half = 2. + DEFAULT_TRANSITION.1 / 2.;
            let fading = frame(&show, &screen, half, 30., &mut cache, &mut r);
            assert!(fading.progress < 1. && fading.current.is_some());
            assert_eq!(fading.previous.map(|s| s.id), song, "the song fades where it was");
            show.clear(Layer::Slide, 4.);
            let reading = frame(&show, &screen, 3.9, 30., &mut cache, &mut r);
            assert!(reading.previous.is_some_and(|s| Some(s.id) != song));
        }
    }

    #[test]
    fn a_slide_the_screen_has_shown_never_gives_way_to_an_older_one() {
        let size = [1920., 1080.];
        let file = std::env::temp_dir().join(format!("mp-arrived-{}.png", std::process::id()));
        image::RgbaImage::from_pixel(16, 9, image::Rgba([200, 40, 20, 255])).save(&file).unwrap();
        let picture = || ModelElement::Image {
            name: String::new(), rect: [0., 0., 1920., 1080.], path: file.to_string_lossy().into(), opacity: 1., group: String::new(),
        };
        let words = |text: &str| ModelElement::Text(TextBox {
            name: "Content".into(), text: text.into(), rect: [100., 400., 1720., 200.], size: 80., color: [1.; 4], ..Default::default()
        });
        let screen = Screen { id: "led".into(), width: 480, height: 270, ..Default::default() };
        let look = |name: &str, elements| Look {
            id: name.into(), name: name.into(),
            screens: vec![ScreenLook {
                screen_id: "led".into(), foreground: true, background: true,
                template: Some(Slide { id: name.into(), size, elements, ..Default::default() }), ..Default::default()
            }],
            ..Default::default()
        };
        let lib = Library {
            screens: vec![screen.clone()],
            looks: vec![look("Lirik", vec![words("")]), look("Ayat", vec![picture(), words("")])],
            ..Default::default()
        };
        let document = |library: &str, slides: Vec<ModelElement>| Arc::new(Presentation {
            id: library.into(), library: library.into(),
            groups: vec![model::Group {
                slides: slides.into_iter().enumerate().map(|(i, e)| Slide {
                    id: format!("{library}-{i}"), enabled: true, size, elements: vec![e], ..Default::default()
                }).collect(),
                ..Default::default()
            }],
            ..Default::default()
        });
        let mut r = Renderer::for_slide_check(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let mut cache = Cache::default();
        let seen = |show: &Show, now, cache: &mut Cache, r: &mut Renderer| frame(show, &screen, now, 30., cache, r).current.map(|s| s.id);
        // every picture has to be decoded again
        let forget = |cache: &mut Cache| { cache.media = Cache::default().media; cache.forget_slides(); };

        let mut show = Show::new(&lib, document("Song", vec![words("satu"), words("dua")]), 1);
        show.go(0, 1.);
        let first = seen(&show, 2., &mut cache, &mut r);
        show.go(1, 3.);
        let second = seen(&show, 5., &mut cache, &mut r);
        assert!(first.is_some() && second.is_some() && first != second);
        assert!(show.pick_look("Ayat"));
        let picked = seen(&show, 6., &mut cache, &mut r);
        assert!(picked.is_some() && picked != first, "a new design does not bring the line before back");
        forget(&mut cache);
        show.go(0, 7.);
        assert!(seen(&show, 9., &mut cache, &mut r) != picked, "words do not wait for the picture of their design");

        assert!(show.pick_look("Lirik"));
        let song = seen(&show, 10., &mut cache, &mut r);
        show.switch(document("Media", vec![picture()]), 1, None, vec![], None, 0, 11.);
        assert_eq!(seen(&show, 11., &mut cache, &mut r), song, "a poster waits for its picture");
        let waiting = show.layers();
        show.clear(Layer::Slide, 12.);
        assert_eq!(seen(&show, 13., &mut cache, &mut r), None);
        show.restore(&waiting, 14.);
        assert_eq!(seen(&show, 14., &mut cache, &mut r), song);
        cache.finish_media(&mut r);
        assert_ne!(seen(&show, 15., &mut cache, &mut r), song);
        forget(&mut cache);
        assert!(show.pick_look("Ayat"));
        assert_ne!(seen(&show, 16., &mut cache, &mut r), song, "a new design does not bring the song back");
        let layers = show.layers();
        show.clear(Layer::Slide, 17.);
        assert_eq!(seen(&show, 19., &mut cache, &mut r), None);
        show.restore(&layers, 20.);
        assert_ne!(seen(&show, 20., &mut cache, &mut r), song, "nor does Undo");
        std::fs::remove_file(file).unwrap();
    }

    /// A booth with one screen: a song, a note for the stage, an animated page, and clips after a poster.
    /// Pictures arrive only with `finish_media`.
    struct Booth {
        cue: crate::cue::Cue,
        screen: Screen,
        cache: Cache,
        r: Renderer,
        out: renderer::Output,
        files: std::path::PathBuf,
    }

    impl Booth {
        fn new(name: &str) -> Self {
            let files = std::env::temp_dir().join(format!("mp-booth-{name}-{}", std::process::id()));
            std::fs::create_dir_all(&files).unwrap();
            let file = |name: &str| files.join(name).to_string_lossy().into_owned();
            let picture = |name: &str| {
                image::RgbaImage::from_pixel(16, 9, image::Rgba([200, 40, 20, 255])).save(files.join(name)).unwrap();
                ModelElement::Image { name: "PowerPoint".into(), rect: [0., 0., 1920., 1080.], path: file(name), opacity: 1., group: String::new() }
            };
            let words = |text: &str| ModelElement::Text(TextBox {
                text: text.into(), rect: [100., 400., 1720., 200.], size: 80., color: [1.; 4], ..Default::default()
            });
            let clip = |name: &str| ModelElement::Video {
                name: String::new(), path: file(name), opacity: 1., rect: [0., 0., 1920., 1080.], looping: false,
            };
            let slide = |id: &str, element| Slide { id: id.into(), enabled: true, size: [1920., 1080.], elements: vec![element], ..Default::default() };
            let note = Slide { actions: vec![Action::SlideDestination { stage_only: true }], ..slide("note", words("catatan")) };
            picture("page.phase0.png");
            let page = Slide {
                label: "1".into(),
                pptx_phases: [500, 0].map(|delay_ms| model::PptxPhase {
                    delay_ms, bounds: None, transition: model::Transition { name: "Fade".into(), duration: 0.25, direction: None },
                }).into(),
                ..slide("deck-s1", picture("page.png"))
            };
            picture("wall.png");
            let document = |id: &str, slides| Presentation {
                id: id.into(), library: if id == "deck" { "PPT" } else { "Media" }.into(),
                groups: vec![model::Group { slides, ..Default::default() }], ..Default::default()
            };
            let screen = Screen { id: "led".into(), width: 480, height: 270, ..Default::default() };
            let lib = Library {
                screens: vec![screen.clone()],
                presentations: vec![
                    document("song", vec![slide("satu", words("satu")), slide("dua", words("dua"))]),
                    document("note", vec![note]),
                    document("deck", vec![page]),
                    document("poster", vec![slide("poster", picture("poster.png"))]),
                    document("clips", vec![slide("first", picture("first.png")), slide("a", clip("a.mp4")), slide("b", clip("b.mp4"))]),
                ],
                ..Default::default()
            };
            let r = Renderer::for_slide_check(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
            let cue = crate::cue::Cue::new(&lib, api::Library::from_model(&lib), Some("song")).unwrap();
            Self { cue, out: r.output(screen.width, screen.height), screen, cache: Cache::default(), r, files }
        }

        fn take(&mut self, id: &str, index: usize, now: f64) {
            self.apply(crate::cue::Command::GoSlide { presentation_id: id.into(), index, item: None }, now);
        }

        fn apply(&mut self, command: crate::cue::Command, now: f64) {
            self.cue.apply(command, now).unwrap();
        }

        /// One pass of the frame loop.
        fn frame(&mut self, now: f64) -> Frame {
            self.cache.video_end(&self.cue.show, &mut self.r);
            self.r.update(now);
            let frame = frame(&self.cue.show, &self.screen, now, 30., &mut self.cache, &mut self.r);
            self.r.render(&mut self.out, &frame.scene());
            self.cue.show.drawn(std::mem::take(&mut self.cache.waiting), now);
            self.cache.poll_videos(&mut self.r);
            frame
        }

        /// The words on the screen, or "picture".
        fn seen(&mut self, now: f64) -> String {
            words_of(&self.frame(now).current)
        }

        fn videos(&mut self, now: f64) -> Vec<MediaId> {
            self.frame(now).media.iter().map(|m| m.0).collect()
        }

        fn preload(&mut self, now: f64) -> bool {
            self.cache.preload(&self.cue.show, std::iter::once((&self.screen, &self.out)), now, 30., &mut self.r, std::time::Duration::MAX)
        }
    }

    impl Drop for Booth {
        fn drop(&mut self) {
            std::fs::remove_dir_all(&self.files).ok();
        }
    }

    fn words_of(slide: &Option<renderer::Slide>) -> String {
        slide.iter().flat_map(|s| &s.elements).filter_map(|e| match e {
            Element::Text { text, .. } => Some(text.as_str()),
            Element::Image { .. } | Element::Watermark { .. } => Some("picture"),
            _ => None,
        }).collect()
    }

    #[test]
    fn logo_covers_the_screens_until_the_slide_taken_under_it_has_its_picture() {
        use crate::cue::Command;
        let mut booth = Booth::new("logo");
        booth.take("song", 0, 1.);
        assert_eq!(booth.seen(2.), "satu");
        booth.apply(Command::Standby(true), 3.);
        booth.take("poster", 0, 5.);
        for now in [5., 5.25, 5.5, 8.] {
            assert_eq!(booth.seen(now), "", "the line before Logo came back at {now}");
        }
        assert!(booth.cue.show.standby_on());
        booth.cache.finish_media(&mut booth.r);
        booth.frame(9.);
        assert!(!booth.cue.show.standby_on());
        assert_eq!(booth.seen(9.5), "picture");

        // Only the stage shows the note. Words need no picture. A clear leaves Logo on.
        booth.apply(Command::Standby(true), 10.);
        booth.take("note", 0, 12.);
        booth.frame(12.);
        assert!(booth.cue.show.standby_on());
        booth.take("song", 1, 13.);
        assert!(!booth.cue.show.standby_on());
        booth.apply(Command::Standby(true), 15.);
        booth.take("clips", 0, 17.);
        booth.frame(17.);
        booth.apply(Command::Clear(Layer::Slide), 18.);
        booth.frame(18.);
        assert!(booth.cue.show.standby_on());
        // Pressed again while the slide waits, Logo stays until the operator ends it.
        booth.take("clips", 0, 19.);
        booth.frame(19.);
        booth.apply(Command::Standby(false), 20.);
        booth.apply(Command::Standby(true), 22.);
        booth.cache.finish_media(&mut booth.r);
        booth.frame(23.);
        assert!(booth.cue.show.standby_on());
    }

    #[test]
    fn what_comes_after_a_waiting_card_leaves_from_the_slide_the_audience_sees() {
        use crate::cue::Command;
        let mut booth = Booth::new("leave");
        booth.take("song", 0, 1.);
        booth.frame(2.);
        booth.take("poster", 0, 3.);
        assert_eq!(booth.seen(3.), "satu");
        booth.take("note", 0, 4.);
        assert_eq!(booth.seen(4.), "satu", "a note for the stage changes nothing");
        booth.take("song", 1, 5.);
        let fading = booth.frame(5.1);
        assert_eq!((words_of(&fading.previous), words_of(&fading.current)), ("satu".into(), "dua".into()));

        booth.take("poster", 0, 7.);
        assert_eq!(booth.seen(7.), "dua");
        booth.apply(Command::Clear(Layer::Slide), 8.);
        let fading = booth.frame(8.1);
        assert_eq!((words_of(&fading.previous), words_of(&fading.current)), ("dua".into(), String::new()));

        booth.take("song", 0, 10.);
        booth.frame(11.);
        booth.take("poster", 0, 12.);
        booth.frame(12.);
        booth.take("note", 0, 13.);
        booth.frame(13.);
        booth.cache.finish_media(&mut booth.r);
        assert_eq!(booth.seen(14.), "picture", "the card the note was taken over still comes");
    }

    #[test]
    fn a_held_slide_keeps_its_own_speaker_and_topic() {
        let mut booth = Booth::new("speaker");
        let card = |speaker: &str| {
            let mut live = crate::segment::LiveSegment::new("service", &model::RundownSegment { id: "sermon".into(), ..Default::default() }, 0.);
            (live.speaker, live.topic) = (speaker.into(), format!("{speaker}'s topic"));
            Some(live)
        };
        booth.take("song", 0, 1.);
        booth.cue.show.segment = card("First");
        booth.frame(1.);
        booth.take("poster", 0, 2.);
        booth.cue.show.segment = card("Second");
        let held = booth.cue.show.kept().unwrap().segment.unwrap();
        assert_eq!((held.speaker.as_str(), held.topic.as_str()), ("First", "First's topic"));
    }

    #[test]
    fn undo_of_a_background_clear_updates_the_picture_held_for_a_slow_take() {
        use crate::cue::Command;
        let mut booth = Booth::new("held-background");
        let wall = booth.files.join("wall.png").to_string_lossy().into_owned();
        booth.take("song", 0, 1.);
        booth.cue.show.set_item_background(Some(wall.clone()));
        booth.frame(1.);
        booth.cache.finish_media(&mut booth.r);
        let original = booth.frame(2.).background;
        assert!(matches!(original, Some(Fill::Media(_))));
        booth.take("deck", 0, 3.);
        booth.cue.show.set_item_background(Some(wall));
        assert_eq!(booth.frame(3.).background, original);
        assert!(booth.cue.show.waiting_for_picture());
        booth.apply(Command::Clear(Layer::Background), 3.05);
        let cleared = booth.frame(3.1).background;
        assert_ne!(cleared, original);
        booth.apply(Command::Undo, 3.15);
        assert_eq!(booth.frame(3.2).background, original, "Undo must restore the visible background");
        booth.apply(Command::Clear(Layer::Background), 3.25);
        booth.apply(Command::ShowBackground, 3.3);
        assert_eq!(booth.frame(3.35).background, original);
        booth.apply(Command::Undo, 3.4);
        assert_eq!(booth.frame(3.45).background, cleared, "Undo must hide the visible background");
        booth.apply(Command::Undo, 3.46);
        assert_eq!(booth.frame(3.47).background, original);
        booth.apply(Command::Clear(Layer::All), 3.48);
        booth.apply(Command::Undo, 3.49);
        assert_eq!(booth.frame(3.5).background, original, "Undo F1 restores the held frame too");
    }

    #[test]
    fn an_animated_page_keeps_the_old_screen_until_it_starts_with_its_picture() {
        let mut booth = Booth::new("page");
        let wall = booth.files.join("wall.png").to_string_lossy().into_owned();
        booth.take("song", 0, 1.);
        booth.cue.show.set_item_background(Some(wall));
        booth.frame(1.);
        booth.cache.finish_media(&mut booth.r);
        let song = booth.frame(2.);
        assert!(matches!(song.background, Some(Fill::Media(_))));
        booth.take("deck", 0, 3.);
        booth.cue.show.set_item_background(None);
        // The first step starts after half a second. Its picture comes later.
        for now in [3., 3.2, 3.55] {
            let held = booth.frame(now);
            assert_eq!(words_of(&held.current), "satu", "at {now}");
            assert_eq!(held.background, song.background, "at {now}");
        }
        booth.cache.finish_media(&mut booth.r);
        let page = booth.frame(3.6);
        assert_eq!(words_of(&page.current), "picture");
        assert_eq!(page.background, Some(Fill::Color([0., 0., 0., 1.])));
    }

    #[test]
    fn a_video_of_google_slides_waits_for_the_motion_and_plays_on_over_the_next_click() {
        use crate::import::canva::MEDIA;
        let mut booth = Booth::new("google");
        for (name, frames) in [("002.mov", "15"), ("003.mov", "15"), ("1-1.mp4", "150")] {
            assert!(std::process::Command::new("ffmpeg")
                .args(["-v", "error", "-f", "lavfi", "-i", "testsrc2=s=64x36:r=30", "-frames:v", frames, "-pix_fmt", "yuv420p", "-y"])
                .arg(booth.files.join(name)).status().unwrap().success());
        }
        let file = |name: &str| booth.files.join(name).to_string_lossy().into_owned();
        let (film, song) = (file("1-1.mp4"), file("1-2.mka"));
        let slides: Vec<Slide> = [("1", false, false), ("1.1", true, true), ("1.2", true, true), ("1.3", false, true), ("2", false, false)]
            .into_iter().zip(1..).map(|((label, motion, media), n)| {
            let path = file(&format!("{n:03}.png"));
            image::RgbaImage::from_pixel(16, 9, image::Rgba([200, 40, 20, 255])).save(&path).unwrap();
            let video = |name: &str, path: String, rect| ModelElement::Video { name: name.into(), path, rect, opacity: 1., looping: false };
            let mut elements = vec![ModelElement::Image { name: "Slide".into(), rect: [0., 0., 1920., 1080.], path, opacity: 1., group: String::new() }];
            if motion { elements.push(video("Canva", file(&format!("{n:03}.mov")), [0., 0., 1920., 1080.])); }
            if media { elements.push(video(MEDIA, film.clone(), [400., 200., 800., 400.])); }
            Slide { id: format!("canva-ab-s{n}"), label: label.into(), enabled: true, size: [1920., 1080.], elements,
                pptx_audio: if media { vec![song.clone()] } else { vec![] },
                pptx_audio_play: if media { vec![model::AudioPlay { volume_percent: 40, looping: true }] } else { vec![] }, ..Default::default() }
        }).collect();
        let deck = Arc::new(Presentation { id: "canva-ab".into(), groups: vec![model::Group { slides, ..Default::default() }], ..Default::default() });
        // The videos open on threads of their own.
        let until = |booth: &mut Booth, now: f64, right: &dyn Fn(&Booth, &[(MediaId, [f32; 4], f32)]) -> bool| {
            for _ in 0..500 {
                let media = booth.frame(now).media;
                if right(booth, &media) { return media; }
                std::thread::sleep(std::time::Duration::from_millis(10));
            }
            panic!("not reached at {now}: {:?}", booth.frame(now).media)
        };
        let key = format!("slide:canva-ab:0:None:false:{film}");
        booth.cue.show.switch(deck, 1, None, vec![], None, 0, 1.);
        booth.frame(1.);
        booth.cache.finish_media(&mut booth.r);
        booth.frame(1.5);

        // The click plays its recording. The video and the picture under it follow.
        booth.cue.show.go(1, 2.);
        let motion = until(&mut booth, 2., &|b, m| m.len() == 1 && b.cache.videos.id(&key).is_some_and(|id| b.r.video_ready(id) && m[0].0 != id));
        let id = booth.cache.videos.id(&key).unwrap();
        booth.cache.finish_media(&mut booth.r);
        assert_eq!(booth.frame(2.3).media, motion);
        assert!(booth.r.video_epoch(id).is_none(), "it waits for the end of the motion");
        let playing = until(&mut booth, 2.9, &|_, m| m.len() == 2);
        assert_eq!(playing[1], (id, [100., 50., 200., 100.], 1.));
        booth.frame(2.95);
        let began = booth.r.video_epoch(id).unwrap();

        // The next recording runs under the video, which goes on.
        booth.cue.show.go(2, 3.);
        let over = until(&mut booth, 3., &|_, m| m.len() == 2 && m[0].0 != playing[0].0);
        assert_eq!(over[1].0, id);
        booth.cache.finish_media(&mut booth.r);
        assert_eq!(booth.frame(3.8).media[1].0, id);
        // Longer than a second without a click: the video on air stays open.
        booth.cache.retire_idle_videos(&booth.cue.show, 3.9, &mut booth.r);
        let wants = booth.cache.sounding(&booth.cue.show);
        assert!(wants.iter().any(|w| w.path == song && w.looping && w.playback.volume_percent == Some(40)));
        let sounds: Vec<String> = wants.into_iter().map(|w| w.key).collect();
        booth.cue.show.go(3, 4.);
        booth.preload(4.);
        assert_eq!(booth.frame(4.).media[1].0, id);
        assert_eq!(booth.r.video_epoch(id), Some(began), "no click starts it again");
        let later: Vec<String> = booth.cache.sounding(&booth.cue.show).into_iter().map(|w| w.key).collect();
        assert!(later.len() == 2 && later.iter().all(|key| sounds.contains(key)), "{sounds:?} {later:?}");

        // It ends with its page, and coming back plays it from the start.
        booth.cue.show.go(4, 5.);
        booth.frame(5.);
        booth.cache.finish_media(&mut booth.r);
        booth.frame(5.5);
        assert!(booth.videos(6.).iter().all(|m| *m != id));
        booth.cue.show.go(3, 7.);
        until(&mut booth, 7., &|b, m| m.len() == 2 && b.cache.videos.id(&key) == Some(m[1].0));
        let again = booth.cache.videos.id(&key).unwrap();
        booth.frame(7.1);
        assert!(booth.r.video_epoch(again).is_some_and(|at| at >= 7.));
    }

    #[test]
    fn a_video_still_on_the_screens_is_not_started_again() {
        use crate::cue::Command;
        let mut booth = Booth::new("clips");
        for clip in ["a.mp4", "b.mp4"] {
            let made = std::process::Command::new("ffmpeg")
                .args(["-v", "error", "-f", "lavfi", "-i", "testsrc2=s=64x36:r=30", "-frames:v", "15", "-pix_fmt", "yuv420p", "-y"])
                .arg(booth.files.join(clip)).status().unwrap();
            assert!(made.success());
        }
        // it opens on a thread of its own
        let open = |booth: &mut Booth, index, now| {
            booth.take("clips", index, now);
            for _ in 0..500 {
                let shown = booth.videos(now);
                if shown.len() == 1 && booth.cache.videos.id(&slide_video_key(booth.cue.show.on_air().unwrap(),
                    &booth.files.join(["", "a.mp4", "b.mp4"][index]).to_string_lossy(), false)) == Some(shown[0]) {
                    return shown;
                }
                std::thread::sleep(std::time::Duration::from_millis(10));
            }
            panic!("clip {index} did not open")
        };
        // Back from a clip to the card before it, which waits: the clip is Next and still on the screens.
        let clip = open(&mut booth, 1, 1.);
        booth.take("clips", 0, 3.);
        assert_eq!(booth.videos(3.), clip);
        assert!(!booth.preload(3.), "it is started again later");
        assert_eq!(booth.videos(3.1), clip);
        // Logo covers it for a while.
        booth.apply(Command::Standby(true), 4.);
        assert!(booth.videos(5.5).is_empty());
        assert!(!booth.preload(5.5));
        booth.apply(Command::Standby(false), 6.);
        assert_eq!(booth.videos(6.5), clip);
        booth.cache.finish_media(&mut booth.r);
        assert!(booth.videos(7.).is_empty());
        booth.frame(8.);
        booth.preload(8.);
        assert!(booth.r.video_size(clip[0]).is_none(), "the next take plays it from its beginning");

        // Forward from a clip to a card that waits: the clip is neither on air nor Next.
        let clip = open(&mut booth, 2, 10.);
        booth.take("poster", 0, 12.);
        assert_eq!(booth.videos(12.), clip);
        booth.apply(Command::Standby(true), 13.);
        assert!(booth.videos(13.5).is_empty());
        booth.cache.retire_idle_videos(&booth.cue.show, 14.5, &mut booth.r);
        booth.apply(Command::Standby(false), 15.);
        assert_eq!(booth.videos(15.5), clip);

        // A fade between two clips that follow each other in a loop.
        booth.take("song", 0, 17.);
        booth.frame(18.);
        let second = open(&mut booth, 2, 20.);
        booth.take("clips", 1, 22.);
        let mut now = 22.;
        let both = loop {
            let shown = booth.videos(now);
            if shown.len() == 2 { break shown; }
            assert_eq!(shown, second, "at {now}");
            std::thread::sleep(std::time::Duration::from_millis(10));
            if now < 22.1 { now += 0.001; }
        };
        assert!(!booth.preload(22.1));
        assert_eq!(booth.videos(22.2), both);
        booth.frame(22.8);
        booth.preload(22.8);
        assert!(booth.r.video_size(second[0]).is_none());
    }

    #[test]
    fn standby_dips_every_screen_but_stage_and_turns_back_from_where_it_is() {
        let screen = |id: &str| Screen {
            id: id.into(), output: format!("ndi:{id}"), width: 1280, height: 720, ..Default::default()
        };
        let lib = Library { screens: vec![screen("led"), Screen { stage: true, ..screen("stage") }], ..Default::default() };
        let mut show = Show::new(&lib, Arc::new(Presentation::default()), 1);
        show.restore_standby();
        assert!(show.standby_shown(0.));
        assert_eq!(show.output_opacity("led", 0.), 1.);
        assert!(show.set_standby(false, 0.));
        assert!(show.set_standby(true, 1.));
        assert!(!show.set_standby(true, 1.05));
        // The slides fade to black, then the standby picture fades in. Stage stays.
        assert!((show.output_opacity("led", 1.11) - 0.5).abs() < 1e-5);
        assert!(show.output_opacity("led", 1.22) < 1e-6);
        assert!(!show.standby_shown(1.11) && show.standby_shown(1.23));
        assert_eq!(show.output_opacity("led", 1.5), 1.);
        assert_eq!(show.output_opacity("stage", 1.11), 1.);
        // Ending it during the fade in continues from the level and picture on screen.
        assert!(show.set_standby(false, 2.));
        assert!(show.set_standby(true, 3.));
        let level = show.output_opacity("led", 3.33);
        assert!(show.set_standby(false, 3.33));
        assert!((show.output_opacity("led", 3.33) - level).abs() < 1e-5);
        assert!(show.standby_shown(3.4) && !show.standby_shown(3.55));
        assert_eq!(show.output_opacity("led", 4.), 1.);
        show.set_standby(true, 5.);
        let level = show.output_opacity("led", 5.11);
        show.set_output_visible("led", false, 5.11);
        assert_eq!(show.output_opacity("led", 5.11), level);
        assert_eq!(show.output_opacity("led", 5.5), 0.);
    }

    #[test]
    fn standby_shows_the_picture_whole_and_centred_and_leaves_a_keyed_output_clear() {
        let logo = std::env::temp_dir().join(format!("standby-logo-{}.png", std::process::id()));
        image::RgbaImage::from_pixel(480, 135, image::Rgba([255, 255, 255, 255])).save(&logo).unwrap();
        let mut show = Show::new(&Library::default(), Arc::new(Presentation::default()), 1);
        show.standby_picture = Some(logo.to_string_lossy().into_owned());
        show.set_standby(true, 0.);
        let mut r = Renderer::new(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let mut cache = Cache::default();
        let screen = Screen { width: 1920, height: 1080, ..Default::default() };
        frame(&show, &screen, 1., 30., &mut cache, &mut r);
        cache.finish_media(&mut r);
        let shown = frame(&show, &screen, 1., 30., &mut cache, &mut r);
        std::fs::remove_file(&logo).ok();
        assert!(matches!(shown.current.as_ref().unwrap().elements[..],
            [Element::Watermark { rect, .. }] if rect == [0., 270., 1920., 540.]));
        let keyed = frame(&show, &Screen { alpha: true, ..screen }, 1., 30., &mut cache, &mut r);
        assert!(keyed.background.is_none() && keyed.current.unwrap().elements.is_empty());
    }

    #[test]
    fn output_visibility_follows_the_screen_across_slides_and_reconfiguration() {
        let screen = |id: &str| Screen {
            id: id.into(), output: format!("ndi:{id}"), width: 1280, height: 720, ..Default::default()
        };
        let mut lib = Library {
            screens: vec![screen("led"), screen("bc"), Screen { stage: true, ..screen("stage") }],
            ..Default::default()
        };
        let song = Presentation {
            groups: vec![model::Group {
                slides: vec![Slide { enabled: true, ..Default::default() }; 2],
                ..Default::default()
            }],
            ..Default::default()
        };
        let mut show = Show::new(&lib, Arc::new(song), 1);
        assert!(!show.set_output_visible("missing", false, 0.));
        assert!(show.set_output_visible("bc", false, 1.));
        assert_eq!(show.hidden_outputs(), ["bc"]);
        assert_eq!(show.output_opacity("led", 1.11), 1.);
        assert!((show.output_opacity("bc", 1.11) - 0.5).abs() < 1e-5);
        // A duplicate must not restart a fade. Reversing it starts at the
        // current opacity, even before the first fade has finished.
        assert!(show.set_output_visible("bc", false, 1.11));
        let current = show.output_opacity("bc", 1.16);
        assert!(current < 0.25);
        assert!(show.set_output_visible("bc", true, 1.16));
        assert_eq!(show.output_opacity("bc", 1.16), current);
        assert_eq!(show.output_opacity("bc", 1.5), 1.);
        show.set_output_visible("bc", false, 2.);
        show.go(1, 2.5);
        assert_eq!(show.output_opacity("bc", 2.5), 0.);
        assert_eq!(show.output_opacity("stage", 2.5), 1.);
        lib.screens[1].name = "Stream".into();
        show.rebase(Arc::new(lib.clone()));
        assert_eq!(show.hidden_outputs(), ["bc"]);
        show.set_output_visible("stage", false, 3.);
        lib.screens[1].output = "none".into();
        lib.screens.pop();
        show.rebase(Arc::new(lib));
        assert!(show.hidden_outputs().is_empty());
        assert!(!show.set_output_visible("bc", false, 4.));
        assert!(!show.set_output_visible("stage", false, 4.));
    }

    #[test]
    fn clear_all_blanks_stage_mirrors_and_a_new_message_only_shows_that_message() {
        let stage_screen = Screen { id: "stage".into(), stage: true, width: 1280, height: 720, ..Default::default() };
        let layout = StageLayout {
            name: "Mirror".into(),
            size: [1280., 720.],
            background: Some([0.4, 0.3, 0.5, 1.]),
            elements: vec![model::StageElement {
                rect: [0., 0., 1280., 720.], element: None, link: StageLink::OutputScreen { screen_id: "led".into() },
            }],
            ..Default::default()
        };
        let lib = Library {
            screens: vec![Screen { id: "led".into(), width: 1280, height: 720, ..Default::default() }, stage_screen.clone()],
            stage_layouts: vec![layout],
            ..Default::default()
        };
        let mut show = Show::new(&lib, Arc::new(Presentation::default()), 1);
        let mut cache = Cache::default();
        show.set_screen_stage_layout("stage", "Mirror");
        show.stage_message = Some("Ulangi reff".into());
        let before = show.layers();
        let (_, views) = stage(&show, &stage_screen, 0., &mut cache);
        let has_message = |page: &renderer::Slide, expected: &str| page.elements.iter().any(|e| {
            matches!(e, Element::Text { text, .. } if text == expected)
        });
        assert!(has_message(views[0].overlay.as_ref().unwrap(), "Ulangi reff"));
        show.clear(Layer::All, 1.);
        let (empty, views) = stage(&show, &stage_screen, 1., &mut cache);
        assert!(empty.elements.is_empty() && views.is_empty());
        show.stage_message = Some("Satu menit".into());
        let (banner, views) = stage(&show, &stage_screen, 2., &mut cache);
        assert!(views.is_empty() && has_message(&banner, "Satu menit"));
        show.clear(Layer::Messages, 3.);
        assert_eq!(stage(&show, &stage_screen, 3., &mut cache).0.id, empty.id);
        show.restore(&before, 4.);
        let (_, views) = stage(&show, &stage_screen, 4., &mut cache);
        assert!(has_message(views[0].overlay.as_ref().unwrap(), "Ulangi reff"));
    }

    #[test]
    fn named_timer_matches_the_booth_until_zero_on_both_stage_layouts() {
        let name = "Walk-in";
        let screen = Screen { stage: true, width: 1280, height: 720, ..Default::default() };
        let layout = StageLayout {
            size: [1280., 720.],
            elements: vec![model::StageElement {
                rect: [0., 0., 1280., 720.], element: None, link: StageLink::Timer { name: name.into() },
            }], ..Default::default()
        };
        let lib = Library {
            timers: vec![model::Timer {
                id: "timer".into(), name: name.into(), countdown_seconds: Some(60.), allows_overrun: true,
            }], ..Default::default()
        };
        let mut show = Show::new(&lib, Arc::new(Presentation::default()), 1);
        let (idle, _) = stage_layout(&show, &layout, &screen, 0., &mut Cache::default());
        assert!(idle.elements.iter().any(|e| matches!(e, Element::Text { text, .. } if text == "01:00")));
        show.timer(name, TimerOp::Start, 0.);
        for (now, expected) in [(0.1, "01:00"), (59.2, "00:01"), (60., "00:00"), (60.1, "-00:01")] {
            let built_in = stage_slide(&show, &screen, now);
            let label = format!("{name} {expected}");
            let color = built_in.elements.iter().find_map(|e| match e {
                Element::Text { text, style, .. } if text == &label => Some(style.fill),
                _ => None,
            }).unwrap_or_else(|| panic!("missing {label}"));
            assert_eq!(color[1] < 0.5, now > 60., "a hyphen in the name is not an overrun");
            let (custom, _) = stage_layout(&show, &layout, &screen, now, &mut Cache::default());
            assert!(custom.elements.iter().any(|e| matches!(e, Element::Text { text, .. } if text == expected)));
        }
    }

    #[test]
    fn a_countdown_without_overrun_stops_at_zero_on_stage_and_at_the_booth() {
        let name = "Intro";
        let lib = Library {
            timers: vec![model::Timer {
                id: "timer".into(), name: name.into(), countdown_seconds: Some(30.), allows_overrun: false,
            }], ..Default::default()
        };
        let mut show = Show::new(&lib, Arc::new(Presentation::default()), 1);
        show.start_timer(name, 1.);
        assert_eq!(show.timers(30.5), [(name.into(), 0.5, true)]);
        assert_eq!(show.timers(31.), [(name.into(), 0., false)]);
        assert_eq!(show.timer_left(name, 32.), Some(0.));
        let screen = Screen { stage: true, width: 1280, height: 720, ..Default::default() };
        assert!(stage_slide(&show, &screen, 32.).elements.iter().any(|e| {
            matches!(e, Element::Text { text, .. } if text == "Intro 00:00")
        }));
        show.timer(name, TimerOp::Set(10.), 33.);
        assert_eq!(show.timers(34.), [(name.into(), 10., false)]);
        show.timer(name, TimerOp::Start, 35.);
        assert_eq!(show.timers(36.), [(name.into(), 9., true)]);
    }

    #[test]
    fn stage_timer_draws_with_no_slide_and_keeps_mirror_and_message_separate() {
        let stage_screen = Screen {
            id: "stage".into(), stage: true, output: "display:stage".into(), width: 1280, height: 720,
            ..Default::default()
        };
        let layout = StageLayout {
            name: "Mirror".into(), size: [1280., 720.],
            elements: vec![model::StageElement {
                rect: [0., 0., 1280., 720.], element: None,
                link: StageLink::OutputScreen { screen_id: "led".into() },
            }], ..Default::default()
        };
        let lib = Library {
            screens: vec![Screen { id: "led".into(), width: 1280, height: 720, ..Default::default() }, stage_screen.clone()],
            stage_layouts: vec![layout], ..Default::default()
        };
        let mut show = Show::new(&lib, Arc::new(Presentation::default()), 1);
        let mut cache = Cache::default();
        show.clear(Layer::All, 0.);
        show.stage_message = Some("Stand by".into());
        show.control_stage_timer(StageTimerOp::Start(5), 0, 0.).unwrap();
        let label_rect = |page: &renderer::Slide, expected: &str| page.elements.iter().find_map(|e| match e {
            Element::Text { text, rect, .. } if text == expected => Some(*rect),
            _ => None,
        }).expect("visible text");
        let (built_in, views) = stage(&show, &stage_screen, 0.5, &mut cache);
        assert!(views.is_empty());
        let ask = label_rect(&built_in, "Stand by");
        let timer = label_rect(&built_in, "00:05");
        assert!(timer[0] + timer[2] <= ask[0]);
        assert_eq!(built_in.id, stage(&show, &stage_screen, 0.8, &mut cache).0.id);
        assert_ne!(built_in.id, stage(&show, &stage_screen, 1.1, &mut cache).0.id);

        show.stage_cleared = false;
        show.set_screen_stage_layout("stage", "Mirror");
        let (_, views) = stage(&show, &stage_screen, 1.1, &mut cache);
        let view = &views[0];
        assert!(view.rect[1] >= 720. * STAGE_TIMER_STRIP);
        let overlay = view.overlay.as_ref().unwrap();
        let ask = label_rect(overlay, "Stand by");
        let timer = label_rect(overlay, "00:04");
        assert!(ask[0] + ask[2] <= timer[0]);
        let (_, next) = stage(&show, &stage_screen, 1.7, &mut cache);
        assert_eq!(overlay.id, next[0].overlay.as_ref().unwrap().id);
        assert!(show.cleared, "rendering the timer never starts the program");

        // A message alone also moves the layout below the strip instead of covering its top line.
        show.end_stage_timer();
        let (_, views) = stage(&show, &stage_screen, 2.5, &mut cache);
        assert!(views[0].rect[1] >= 720. * STAGE_TIMER_STRIP);
        let ask = label_rect(views[0].overlay.as_ref().unwrap(), "Stand by");
        assert!(ask[1] + ask[3] <= views[0].rect[1]);
        show.stage_message = None;
        assert_eq!(stage(&show, &stage_screen, 3., &mut cache).1[0].rect[1], 0.);
    }

    #[test]
    fn late_artwork_updates_stage_and_screen_and_a_recheck_waits_for_clear() {
        let path = std::env::temp_dir().join(format!("mp-stage-art-{}.png", std::process::id()));
        let write = |width| image::RgbaImage::from_pixel(width, 90, image::Rgba([40, 20, 160, 255])).save(&path).unwrap();
        write(160);
        let file = path.to_string_lossy().into_owned();
        let screen = Screen { id: "stage".into(), width: 320, height: 180, ..Default::default() };
        let rect = [0., 0., 320., 180.];
        let art = ModelElement::Image { group: String::new(), name: String::new(), rect, path: file.clone(), opacity: 0.75 };
        let slide = Slide { size: [320., 180.], elements: vec![art.clone()], ..Default::default() };
        let layout = StageLayout {
            size: slide.size,
            elements: vec![model::StageElement { rect, element: Some(art), link: StageLink::None }],
            ..Default::default()
        };
        let mut show = Show::new(&Library::default(), Arc::new(Presentation::default()), 1);
        let mut cache = Cache::default();
        let mut r = Renderer::for_slide_check(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let ids = |cache: &mut Cache, show: &Show| {
            (stage_layout(show, &layout, &screen, 0., cache).0.id, cache.slide(&slide, 1, &screen, None, false).0.id)
        };
        let pending = ids(&mut cache, &show);
        // Simulate a sequence of late frames, with no time for preloading.
        let limit = std::time::Instant::now() + std::time::Duration::from_secs(5);
        while !cache.poll_media(&mut r, std::time::Duration::ZERO) {
            assert!(std::time::Instant::now() < limit, "on-air artwork stalled without frame slack");
            std::thread::sleep(std::time::Duration::from_millis(1));
        }
        let first = ids(&mut cache, &show);
        assert_ne!(pending.0, first.0);
        assert_ne!(pending.1, first.1);

        let recheck = |cache: &Cache| cache.checked.publish(HashMap::from([(file.clone(), crate::check::stamp(&file))]));
        recheck(&cache);
        assert!(!cache.refresh_checked(&show, 0., &mut r));
        write(320);
        recheck(&cache);
        let before = show.layers();
        show.stage_message = Some("On air".into());
        // The message moves the layout below its strip. The artwork itself waits for clear.
        let shown = ids(&mut cache, &show);
        assert_eq!(shown.1, first.1);
        assert!(!cache.refresh_checked(&show, 1., &mut r));
        assert_eq!(ids(&mut cache, &show), shown);
        show.clear(Layer::All, 2.);
        assert!(cache.refresh_checked(&show, 3., &mut r));
        assert!(stage_layout(&show, &layout, &screen, 3., &mut cache).0.elements.is_empty());
        show.restore(&before, 4.);
        assert_eq!(ids(&mut cache, &show), pending);
        cache.finish_media(&mut r);
        let replacement = ids(&mut cache, &show);
        assert_ne!(first.0, replacement.0);
        assert_ne!(first.1, replacement.1);
        assert_eq!(cache.media.dimensions(&file), Some((320, 90)));
        std::fs::remove_file(path).unwrap();
    }

    #[test]
    fn copied_cues_and_local_verse_breaks_keep_separate_pixels_including_the_outgoing_frame() {
        let screen = Screen { id: "main".into(), width: 640, height: 360, ..Default::default() };
        let source = |id: &str, body: &str| Arc::new(Presentation {
            id: id.into(),
            groups: vec![model::Group { slides: vec![Slide {
                id: "same-cue".into(), enabled: true, size: [640., 360.],
                elements: vec![ModelElement::Text(TextBox { text: body.into(), ..Default::default() })],
                ..Default::default()
            }], ..Default::default() }],
            ..Default::default()
        });
        let mut cache = Cache::default();
        let mut read = |(slide, revision): (&Slide, u64)| {
            let layer = cache.slide(slide, revision, &screen, None, false).0;
            let Element::Text { text, .. } = &layer.elements[0] else { panic!("missing words") };
            text.clone()
        };
        let mut show = Show::new(&Library::default(), source("first", "Original"), 1);
        show.go(0, 1.);
        assert_eq!(read(show.audience_for(&screen).0.unwrap()), "Original");
        show.switch(source("copy", "New words"), 1, None, vec![], None, 0, 2.);
        let (current, previous) = show.audience_for(&screen);
        assert_eq!(read(current.unwrap()), "New words");
        assert_eq!(read(previous.unwrap()), "Original");
        let range = model::SlideRange {
            verses: vec![model::VerseBreaks {
                first_slide_id: "same-cue".into(), source_slides: 1, after_characters: vec![3],
            }], ..Default::default()
        };
        show.switch(source("copy", "New"), 1, None, vec![], Some(range), 0, 3.);
        let (current, previous) = show.audience_for(&screen);
        assert_eq!(read(current.unwrap()), "New");
        assert_eq!(read(previous.unwrap()), "New words");
    }

    #[test]
    fn only_matching_unstyled_outputs_reuse_the_same_layer() {
        let hall = Screen { id: "hall".into(), width: 1920, height: 1080, ..Default::default() };
        let copy = Screen { id: "overflow".into(), ..hall.clone() };
        let small = Screen { width: 1280, height: 720, ..copy.clone() };
        let source = Slide { id: "verse".into(), size: [1920., 1080.], ..Default::default() };
        let mut cache = Cache::default();
        let layer = cache.slide(&source, 1, &hall, None, false).0.id;
        assert_eq!(cache.slide(&source, 1, &copy, None, false).0.id, layer);
        assert_eq!(cache.slides.len(), 1);
        assert_ne!(cache.slide(&source, 1, &small, None, false).0.id, layer);
        assert_ne!(cache.slide(&source, 1, &copy, None, true).0.id, layer);
        let theme = Theme {
            slide: &source, look: "look", band: model::Band::None, revision: 1, design: None, card: Card::default(),
        };
        let themed = cache.slide(&source, 1, &hall, Some(theme), false).0.id;
        assert_ne!(cache.slide(&source, 1, &copy, Some(theme), false).0.id, themed);
    }

    #[test]
    fn converted_slide_cache_evicts_its_oldest_entry() {
        let screen = Screen {
            width: 1280,
            height: 720,
            ..Default::default()
        };
        let slide = Slide {
            size: [1280.0, 720.0],
            ..Default::default()
        };
        let mut cache = Cache::default();
        let (first, _) = cache.slide(&slide, 0, &screen, None, false);
        for revision in 1..=CONVERTED_SLIDES as u64 {
            cache.slide(&slide, revision, &screen, None, false);
        }
        assert_eq!(cache.slides.len(), CONVERTED_SLIDES);
        assert!(!cache.slides.contains_key(&first.id));
        cache.forget_slides();
        assert!(cache.slide_order.is_empty());
    }

    // The church's "Full" stage layout (announcements, owner's B) shows output 57f5975f, a screen
    // their configuration no longer has: it showed nothing, so the singers' monitor went empty for
    // every announcement. It shows the main audience screen ("Screen", which feeds vMix and the LED
    // wall) instead; a computer's setting can name another; with none it stays empty as before.
    #[test]
    fn canva_stage_labels_follow_clicks_and_end_at_this_deck() {
        let screen = Screen { id: "stage".into(), stage: true, width: 1920, height: 1080, ..Default::default() };
        let main = Screen { id: "main".into(), width:1920, height:1080, output:"display:test".into(), ..Default::default() };
        let mut lib = Library { screens: vec![main,screen.clone()], ..Default::default() };
        let screens = lib.screens.clone();
        crate::presets::complete(&mut lib, &screens);
        let mut layout = lib.stage_layouts.iter().find(|l| l.name=="Khotbah").unwrap().clone();
        assert!(crate::presets::default_sermon(&layout));
        layout.elements[0].rect[0] += 1.;
        assert!(!crate::presets::default_sermon(&layout));
        let slides = ["1","1.1","2"].into_iter().enumerate().map(|(i, label)| Slide {
            id:format!("canva-stage-s{}", i+1), label:label.into(), size:[1920.,1080.], enabled:true,
            ..Default::default()
        }).collect();
        let doc = Presentation {id:"canva-stage".into(), groups:vec![model::Group {slides, ..Default::default()}], ..Default::default()};
        let mut show = Show::new(&lib, Arc::new(doc), 1);
        let mut cache = Cache::default();
        cache.stage_indonesian = true;
        let mut render = |show: &Show| {
            let (layer, views) = stage(show, &screen, 0., &mut cache);
            assert_eq!(views[0].screen_id,"main");
            assert!(views[0].rect[2] > 1200.);
            layer.elements.into_iter().filter_map(|e| match e {
                Element::Text {text,..} => Some(text), _ => None,
            }).collect::<Vec<_>>()
        };
        show.set_screen_stage_layout("stage", "Khotbah");
        show.go(0, 0.);
        let first = render(&show);
        for text in ["TAYANG", "Slide 1 / 2", "Langkah 1/2", "Berikutnya", "Langkah 2/2"] {
            assert!(first.iter().any(|s| s == text), "{text}");
        }
        show.go(1, 0.5);
        let build = render(&show);
        for text in ["Slide 1 / 2", "Langkah 2/2", "Berikutnya  2"] {
            assert!(build.iter().any(|s| s == text), "{text}");
        }
        show.go(2, 1.);
        let end = render(&show);
        assert!(end.contains(&"Slide 2 / 2".into()) && end.contains(&"Slide terakhir".into()));

        show.speaker_video = Some(SpeakerVideo {
            root: "first".into(), item: "intro".into(), duration: Some(72), playing: false,
        });
        let before = render(&show);
        assert!(before.contains(&"Video  01:12".into()) && before.contains(&"Tunggu operator".into()));
        assert!(!before.contains(&"Slide terakhir".into()));
        show.speaker_video = None;

        // Opting in on a custom monitor preserves the operator's manual layout.
        let original = layout.elements[0].rect;
        layout.speaker_monitor = Some(true);
        let mut saved = api::convert::stage_layout_back(&api::convert::stage_layout(&layout, "Khotbah"));
        assert_eq!(saved.speaker_monitor, Some(true));
        assert_eq!(saved.elements[0].rect, original);
        assert!(show.edit_stage_layout(saved.clone()));
        let projector = Screen { width: 1024, height: 768, ..screen.clone() };
        show.go(0, 2.);
        let (_, views) = stage(&show, &projector, 2., &mut cache);
        let [x, y, w, h] = views[0].rect;
        assert!(w > 900. && x >= 0. && x+w <= 1024. && y > 90. && y+h < 630.);
        assert!((w/h - 16./9.).abs() < 0.001);
        saved.speaker_monitor = Some(false);
        assert!(show.edit_stage_layout(saved));
        let (manual, _) = stage(&show, &projector, 2., &mut cache);
        assert!(!manual.elements.iter().any(|e| matches!(e, Element::Text { text, .. } if text == "TAYANG")));
    }

    #[test]
    fn speaker_notes_remain_visible_and_separate_from_an_operator_request_and_timer() {
        let main = Screen { id: "main".into(), output: "display:led".into(), width: 1920, height: 1080, ..Default::default() };
        let speaker = Screen {
            id: "speaker".into(), stage: true, output: "display:stage".into(),
            width: 1024, height: 768, ..Default::default()
        };
        let mut lib = Library { screens: vec![main, speaker.clone()], ..Default::default() };
        let screens = lib.screens.clone();
        crate::presets::complete(&mut lib, &screens);
        let slides = ["2", "2.1", "3"].into_iter().map(|number| Slide {
            id: format!("canva-deck-{number}"), label: number.into(), notes: "Pause here".into(),
            size: [1920., 1080.], enabled: true, ..Default::default()
        }).collect();
        let deck = Presentation { groups: vec![model::Group { slides, ..Default::default() }], ..Default::default() };
        let mut show = Show::new(&lib, Arc::new(deck), 1);
        show.go(0, 0.);
        show.control_stage_timer(StageTimerOp::Start(65), 0, 0.).unwrap();
        show.set_screen_stage_layout(&speaker.id, "Khotbah");
        let mut cache = Cache::default();
        for (width, height) in [(1024, 768), (1920, 1080)] {
            let screen = Screen { width, height, ..speaker.clone() };
            show.stage_message = Some("One minute left".into());
            let (layer, views) = stage(&show, &screen, 0., &mut cache);
            let label = |s: &str| layer.elements.iter().find_map(|e| match e {
                Element::Text { text, rect, .. } if text == s => Some(*rect),
                _ => None,
            }).unwrap_or_else(|| panic!("missing {s} on {width}x{height}"));
            let picture = views[0].rect;
            assert_eq!(views[0].screen_id, "main");
            assert!((picture[2] / picture[3] - 16./9.).abs() < 0.001);
            let notes = label("Pause here");
            let request = label("One minute left");
            assert!(label("Slide 2 / 3")[1] < picture[1]);
            assert!(label("Step 1/2")[1] < picture[1]);
            let disjoint = |[x, y, w, h]: [f32; 4], [u, v, a, b]: [f32; 4]|
                x+w <= u || u+a <= x || y+h <= v || v+b <= y;
            assert!(disjoint(notes, request));
            for other in [picture, label("Step 2/2"), label("01:05")] {
                assert!(disjoint(notes, other) && disjoint(request, other));
            }
            show.stage_message = None;
            let clear = stage(&show, &screen, 0., &mut cache).0;
            assert_ne!(clear.id, layer.id);
            assert!(clear.elements.iter().any(|e| matches!(e, Element::Text { text, .. } if text == "Pause here")));
            let overdue = stage(&show, &screen, 68., &mut cache).0;
            assert!(overdue.elements.iter().any(|e| matches!(e, Element::Text { text, .. } if text == "-00:03")));
        }
    }

    #[test]
    fn a_stage_link_to_a_missing_output_shows_the_main_screen() {
        let lib: Library =
            serde_json::from_str(include_str!("../tests/data/church-autolook.json")).unwrap();
        let screen = |name: &str| lib.screens.iter().find(|s| s.name == name).unwrap();
        let (stage, main) = (screen("Stage Screen"), screen("Screen"));
        assert_eq!(lib.main_screen().map(|s| s.name.as_str()), Some("Screen"));
        let full = lib.stage_layouts.iter().find(|l| l.name == "Full").unwrap();
        assert!(
            matches!(&full.elements[0].link, StageLink::OutputScreen { screen_id } if screen_id.starts_with("57f5975f"))
        );
        let mut show = Show::new(&lib, Arc::new(lib.presentations[6].clone()), 1);
        show.set_screen_stage_layout(&stage.id, "Full");
        let mut cache = Cache::default();
        let (_, previews) = stage_layout(&show, full, stage, 0.0, &mut cache);
        assert_eq!(
            previews.iter().map(|p| p.screen_id.as_str()).collect::<Vec<_>>(),
            [main.id.as_str()]
        );
        let stream = screen("Broadcast");
        show.stage_fallback = Some(stream.id.clone());
        assert_eq!(
            stage_layout(&show, full, stage, 0.0, &mut cache).1[0].screen_id,
            stream.id
        );
        let mut revised = stage_part(&lib);
        revised.screens.iter_mut().find(|s| s.id == stream.id).unwrap().output = "none".into();
        show.rebase(Arc::new(revised));
        let mut linked = full.clone();
        for id in [&stream.id, &stage.id] {
            linked.elements[0].link = StageLink::OutputScreen { screen_id: id.clone() };
            assert_eq!(stage_layout(&show, &linked, stage, 0., &mut cache).1[0].screen_id, main.id);
        }
        let mut revised = stage_part(&lib);
        revised.screens.retain(|s| s.id != stream.id);
        show.rebase(Arc::new(revised));
        assert_eq!(stage_layout(&show, full, stage, 0., &mut cache).1[0].screen_id, main.id);
        show.stage_fallback = None;
        assert!(
            stage_layout(&show, full, stage, 0.0, &mut cache)
                .1
                .is_empty()
        );
    }

    // On air a speaker's name comes from the rundown; without one the whole ready-made element hides.
    #[test]
    fn ready_made_elements_show_the_rundown_values() {
        let part = |field, text: &str| ModelElement::Text(model::TextBox {
            name: model::FIXED_TEMPLATE_TEXT.into(), text: text.into(), group: "g".into(), field, ..Default::default()
        });
        let plate = ModelElement::Shape {
            name: String::new(), rect: [0.; 4], color: [0.; 4],
            style: Some(model::ShapeStyle { group: "g".into(), ..Default::default() }),
        };
        let theme = Slide {
            elements: vec![plate.clone(), part(model::TextField::Speaker, "Sample"), part(model::TextField::Typed, "Gembala")],
            ..Default::default()
        };
        assert!(binds_text(&theme));
        let card = |speaker, topic, segment| Card { speaker, topic, segment, ..Default::default() };
        let mut on_air = theme.clone();
        assert_eq!((initials("Pdt. Dr. Daniel Santoso"), initials("ani"), initials("Pdt.")), ("DS".into(), "A".into(), String::new()));
        bind_text(&mut on_air, card(" Pdt. Ani ", "Kasih", "Khotbah"));
        assert_eq!(on_air.elements.len(), 3);
        assert!(matches!(&on_air.elements[1], ModelElement::Text(t) if t.text == "Pdt. Ani"));
        assert!(matches!(&on_air.elements[2], ModelElement::Text(t) if t.text == "Gembala"));
        let mut nobody = theme.clone();
        bind_text(&mut nobody, card("", "Kasih", "Khotbah"));
        assert!(nobody.elements.is_empty());
        // a sermon title without a speaker keeps the title and its plate
        let mut title = theme.clone();
        title.elements.push(part(model::TextField::Topic, ""));
        bind_text(&mut title, card("", "Kasih", ""));
        assert_eq!(title.elements.len(), 3);
        assert!(matches!(&title.elements[2], ModelElement::Text(t) if t.text == "Kasih"));
        let mut other = theme.clone();
        other.elements.push(shape([0.; 4], [1.; 4]));
        bind_text(&mut other, card("", "", ""));
        assert_eq!(other.elements.len(), 1, "shapes outside the group stay");
        // the clock, the countdown with its finish text, and announcements one at a time
        let mut timed = Slide { elements: vec![
            part(model::TextField::Clock, "10.20"),
            part(model::TextField::Countdown, "05:00"),
            part(model::TextField::Lines, "Satu\n\n Dua \nTiga"),
            part(model::TextField::Title, "Lagu"),
        ], ..Default::default() };
        assert!(binds_text(&timed));
        let live = Card { clock: (9, 5), countdown: Some((299, "Mulai")), turn: 4, title: "Kudus", ..Default::default() };
        assert_ne!(live.used(&timed), live.used(&theme), "a theme with a clock is drawn again when it changes");
        assert!(live.used(&theme).turn == 0 && live.used(&theme).countdown.is_none());
        let mut on_air = timed.clone();
        bind_text(&mut on_air, live);
        let texts: Vec<_> = on_air.elements.iter().map(|e| match e { ModelElement::Text(t) => t.text.as_str(), _ => "" }).collect();
        assert_eq!(texts[1..], ["04:59", "Dua", "Kudus"]);
        assert_eq!(texts[0], crate::wall::short_time(9, 5, 0));
        bind_text(&mut timed, Card { countdown: Some((0, "Mulai")), sample: true, turn: 0, ..live });
        let texts: Vec<_> = timed.elements.iter().map(|e| match e { ModelElement::Text(t) => t.text.as_str(), _ => "" }).collect();
        assert_eq!(texts, ["10.20", "05:00", "Satu", "Lagu"], "the editor keeps the samples and shows the first line");
    }

    fn shape(rect: [f32; 4], color: [f32; 4]) -> ModelElement {
        ModelElement::Shape {
            name: String::new(),
            rect,
            color,
            style: None,
        }
    }

    // The church's two lyric designs lose their box and bars; a picture-sized shape, a light shape
    // and a shape drawn over the text stay.
    #[test]
    fn soften_drops_only_the_boxes_behind_text() {
        let text = |rect| {
            ModelElement::Text(TextBox {
                rect,
                text: "GITA SORGA BERGEMA".into(),
                ..Default::default()
            })
        };
        let black = [0.0, 0.0, 0.0, 0.85];
        let slide = |elements| Slide {
            size: [1920.0, 1080.0],
            elements,
            ..Default::default()
        };
        let kept = |s: &Slide| without_text_boxes(s).elements.len();
        let boxed = slide(vec![
            shape([122.0, 63.0, 1676.0, 425.0], black),
            text([188.0, 197.0, 1544.0, 157.0]),
        ]);
        assert_eq!(kept(&boxed), 1);
        let bars = slide(vec![
            shape([210.0, 67.0, 1499.0, 75.0], [0.0, 0.0, 0.0, 1.0]),
            shape([210.0, 157.0, 1499.0, 75.0], [0.0, 0.0, 0.0, 1.0]),
            text([350.0, 72.0, 1219.0, 810.0]),
        ]);
        assert_eq!(kept(&bars), 1);
        let others = slide(vec![
            shape([0.0, 0.0, 1920.0, 1080.0], black), // the whole frame: a background
            shape([122.0, 63.0, 1676.0, 425.0], [1.0; 4]), // a white panel is design
            text([188.0, 197.0, 1544.0, 157.0]),
            shape([122.0, 63.0, 1676.0, 425.0], black), // over the text, not behind it
        ]);
        assert_eq!(kept(&others), 4);
    }

    // Lirik as the church runs it: vMix keys Screen (text only) over BG Only (background and the
    // LED masks), and Broadcast is a themed lower third over a camera.
    #[test]
    fn soften_goes_where_the_background_is() {
        let screen = |id: &str, alpha| Screen {
            id: id.into(),
            alpha,
            ..Default::default()
        };
        let on = |id: &str, foreground, background, template: Option<Slide>| ScreenLook {
            screen_id: id.into(),
            foreground,
            background,
            template,
            ..Default::default()
        };
        let mut lirik = Look {
            name: "Lirik".into(),
            screens: vec![
                on("broadcast", true, false, Some(Slide::default())),
                on("screen", true, false, None),
                on("bg", false, true, None),
            ],
            text_backdrop: TextBackdrop::Soften,
            ..Default::default()
        };
        let (main, bg, broadcast) = (
            screen("screen", true),
            screen("bg", false),
            screen("broadcast", true),
        );
        assert_eq!(
            backdrop_for(Some(&lirik), &bg, true),
            Some(Backdrop::Soften)
        );
        assert_eq!(backdrop_for(Some(&lirik), &main, false), None);
        assert_eq!(
            backdrop_for(Some(&lirik), &broadcast, false),
            Some(Backdrop::Scrim)
        );
        // no background on air: BG Only is black, nothing to soften
        assert_eq!(backdrop_for(Some(&lirik), &bg, false), None);
        // Lirik 1: Screen carries the background itself
        lirik.screens[1].background = true;
        assert_eq!(
            backdrop_for(Some(&lirik), &main, true),
            Some(Backdrop::Soften)
        );
        lirik.text_backdrop = TextBackdrop::Slide;
        assert_eq!(backdrop_for(Some(&lirik), &bg, true), None);
    }
}
