//! myPresenter's own library model. Plain data with serde, stored in SQLite and sent over the API.
//! Sizes and positions are in slide pixels (1920x1080 for audience slides).

use serde::{Deserialize, Serialize};

#[derive(Serialize, Deserialize, Debug, Clone, Default)]
pub struct Library {
    pub presentations: Vec<Presentation>,
    /// Service playlists (ProPresenter's Library playlists), as folders of playlists.
    pub playlists: Vec<PlaylistNode>,
    pub media_playlists: Vec<PlaylistNode>,
    pub audio_playlists: Vec<PlaylistNode>,
    pub screens: Vec<Screen>,
    pub looks: Vec<Look>,
    pub timers: Vec<Timer>,
    pub props: Vec<Presentation>,
    pub stage_layouts: Vec<StageLayout>,
    pub messages: Vec<String>,
    /// Event patterns ("Ibadah Minggu"): segments and the content that never changes.
    #[serde(default)]
    pub templates: Vec<Template>,
    /// Dated events made from a template; past ones and the imported ProPresenter playlists archived.
    #[serde(default)]
    pub rundowns: Vec<Rundown>,
    /// Backgrounds the church made, named "latar:<id>" wherever a background is chosen.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub backgrounds: Vec<background::Made>,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default)]
pub struct Presentation {
    pub id: String,
    pub name: String,
    /// The library folder it came from (Song, Ayat, PPT, ...).
    pub library: String,
    pub groups: Vec<Group>,
    pub arrangements: Vec<Arrangement>,
    pub selected_arrangement: Option<String>,
    pub ccli_song_number: Option<u32>,
    pub bible_reference: Option<String>,
    pub transition: Option<Transition>,
    /// The church checked this song against a hymnal, a lead sheet or the publisher's lyrics: an edit that swaps a
    /// pronoun (kasih-Mu to kasihku) or a capital for God must be confirmed first.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub verified: bool,
    /// Added while the online lyric check could not answer, and not checked since.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub lyrics_unchecked: bool,
    /// Spelling corrections made to this presentation and the operator's undo decisions (engine::spelling).
    #[serde(default, skip_serializing_if = "SpellingLog::is_empty")]
    pub spelling: SpellingLog,
    /// What an outside source for this song (a hymnal, the publisher's lyrics) says (the lyric-reference stage). It comes before
    /// the house rules: the internet reference first, then KBBI and EYD, then a person.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub reference: Option<LyricReference>,
    /// How an imported deck (a speaker's PDF or PowerPoint file) became this presentation; None for
    /// everything else. The pre-service check reports its missing fonts and pictures that may differ.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub deck: Option<DeckImport>,
    /// In a split reading each group is one audience page. Each slide holds
    /// only its own lines. The page is derived from the group, never edited twice.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub liturgy_screen_id: String,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq, Eq, Hash)]
#[serde(default)]
pub struct SegmentMedia {
    /// Only Some(true) enables timed slides and pictures in a rundown segment.
    pub advance: Option<bool>,
    pub repeat: bool,
    pub seconds: u32,
    pub music_tracks: Vec<String>,
    pub play_music_once: bool,
    pub background_path: String,
    pub music_volume_percent: Option<u32>,
    /// Independent of the countdown overlay and of automatic playback.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub stage_timer_seconds: Option<u32>,
    pub countdown: Option<SegmentCountdown>,
    pub logo: Option<SegmentLogo>,
    /// Plays the tracks in a new random order each round.
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    pub music_shuffle: bool,
    /// Overlap of two tracks: None is 3 seconds, 0 cuts.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub music_crossfade_ms: Option<u32>,
    /// YouTube tracks have no file name: the title they had when added.
    #[serde(skip_serializing_if = "std::collections::BTreeMap::is_empty")]
    pub music_titles: std::collections::BTreeMap<String, String>,
}

impl SegmentMedia {
    pub fn crossfade_seconds(&self) -> f64 {
        f64::from(self.music_crossfade_ms.unwrap_or(3000)) / 1000.0
    }
}

/// Each axis is in ten-thousandths of the output. Images keep their aspect ratio.
#[derive(Serialize, Deserialize, Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub struct OverlayFrame {
    pub x: u32,
    pub y: u32,
    pub width: u32,
    pub height: u32,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq, Eq, Hash)]
pub struct OverlayPlacement {
    pub screen_id: String,
    pub frame: OverlayFrame,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq, Eq, Hash)]
pub struct SegmentCountdown {
    pub seconds: u32,
    pub positions: Vec<OverlayPlacement>,
    pub frame: OverlayFrame,
    pub label: String,
    pub font: String,
    pub bold: bool,
    pub color_rgb: u32,
    pub backing: bool,
    #[serde(default)]
    pub target_minute: Option<u32>,
    /// The service supplies the effective wall-clock time on every save.
    #[serde(default)]
    pub follow_service_start: bool,
    #[serde(default)]
    pub finish_text: String,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq, Eq, Hash)]
pub struct SegmentLogo {
    pub path: String,
    pub positions: Vec<OverlayPlacement>,
    pub frame: OverlayFrame,
    pub opacity_percent: u32,
}

#[derive(Serialize, Deserialize, Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub struct CardTiming {
    pub on_end: MediaEnd,
    pub seconds: u32,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
pub struct DeckImport {
    /// The file it came from, name only.
    pub file: String,
    /// The first import in a chain of corrections to the same PowerPoint.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub original_id: String,
    pub pictures: DeckPictures,
    /// Fonts the deck's text uses that were neither on this computer nor in the file at import.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub missing_fonts: Vec<MissingFont>,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub editable_source: bool,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub review_pages: Vec<u32>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub overflow_pages: Vec<u32>,
}

/// What drew the slide pictures.
#[derive(Serialize, Deserialize, Debug, Clone, Copy, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum DeckPictures {
    /// Local copy of each page and click from a public Canva viewer.
    Canva,
    /// The PDF's own pages: exactly as the speaker exported them.
    Pdf,
    /// PowerPoint on this computer, as the speaker's PowerPoint draws them when it has their fonts.
    PowerPoint,
    /// Our renderer from the PPTX: it may differ from the speaker's slides.
    Renderer,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
pub struct MissingFont {
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub substitutes: Vec<String>,
    pub family: String,
    /// Slide numbers in the deck, from 1.
    pub slides: Vec<u32>,
}

/// A reference verdict for one presentation, delivered by the lyric-reference stage.
#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct LyricReference {
    /// Where the wording comes from: a URL, or a hymnal and its number.
    pub source: String,
    /// Words as the reference writes them, kept even where a house rule would change them ("sorga").
    pub keep: Vec<String>,
    /// A typed word and the reference's form of it ("kau" to "Kau"), applied before the house rules.
    pub prefer: Vec<(String, String)>,
    /// Differences the reference settles at one place only ("hari" to "hati" in one line, a phrase).
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub places: Vec<ReferencePlace>,
}

/// In one text box, the `occurrence`-th `before` (one or more words as typed, 0 = the first) becomes
/// `after`, before the house rules run; the house rules then leave `after` as it stands.
#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct ReferencePlace {
    pub slide_id: String,
    pub element: u32,
    pub before: String,
    pub after: String,
    #[serde(default)]
    pub occurrence: u32,
}

/// What engine::spelling changed in a presentation, kept with it in the store.
#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct SpellingLog {
    pub next_id: u64,
    /// Newest last; the oldest are dropped past [`SpellingLog::KEEP`].
    pub corrections: Vec<Correction>,
    /// Corrections the operator undid: never made again in that text box.
    pub rejected: Vec<Rejection>,
}

impl SpellingLog {
    pub const KEEP: usize = 500;
    pub fn is_empty(&self) -> bool {
        self.next_id == 0 && self.corrections.is_empty() && self.rejected.is_empty()
    }
}

/// One correction to one text box.
#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct Correction {
    pub id: u64,
    pub slide_id: String,
    pub element: u32,
    pub rule: String,
    /// Byte offset of `after` in the box's text right after the change.
    pub at: u32,
    pub before: String,
    pub after: String,
    /// Made by a rule by itself; false: a suggestion the operator accepted.
    pub auto: bool,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub undone: bool,
    /// For a held item someone accepted: "operator", or the adjudicator's source and reason.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub decided_by: String,
    /// The box holds announcements, prayer lists, names or phone numbers: rules only, never a cloud model.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub private: bool,
}

/// `rule` changing `before` in this text box was undone or decided against: not made or suggested again.
#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct Rejection {
    pub slide_id: String,
    pub element: u32,
    pub rule: String,
    pub before: String,
    /// Who decided against it, when it was not an undo: "operator", or the adjudicator's reason.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub decided_by: String,
}

/// A slide action the cutover took out, with where it was, so it can be put back from the record.
#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
pub struct RemovedAction {
    pub presentation_id: String,
    pub slide_id: String,
    /// Its place in the slide's actions.
    pub index: usize,
    pub action: Action,
}

/// A stage element's link to an output that was not there, pointed at another one (the cutover).
#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
pub struct Relinked {
    pub layout: String,
    /// Its place in the layout's elements.
    pub element: usize,
    pub from: String,
    pub to: String,
}

/// Today's name of the background a version before the maker saved here.
fn renew(path: &mut String) {
    if let Some(now) = background::current(path) { *path = now; }
}

impl Look {
    pub fn renew_backgrounds(&mut self) {
        self.background.iter_mut().for_each(renew);
        self.directions.iter_mut().for_each(|d| renew(&mut d.scene));
        for design in self.screens.iter_mut().filter_map(|s| s.design.as_mut()) {
            design.background_path.iter_mut().for_each(renew);
        }
    }
}

impl Library {
    /// The backgrounds of versions before the maker are gone: whatever names one gets the ready
    /// background that took its place. Files of the church keep their path.
    pub fn renew_backgrounds(&mut self) {
        fn item(item: &mut PlaylistItem) {
            if let PlaylistItem::Presentation { background_path, display_override, .. } = item {
                background_path.iter_mut().for_each(renew);
                display_override.iter_mut().for_each(|d| d.look.renew_backgrounds());
            }
        }
        fn node(n: &mut PlaylistNode) {
            n.items.iter_mut().for_each(item);
            n.children.iter_mut().for_each(node);
        }
        self.looks.iter_mut().for_each(Look::renew_backgrounds);
        self.playlists.iter_mut().for_each(node);
        for action in self.presentations.iter_mut().flat_map(|p| &mut p.groups).flat_map(|g| &mut g.slides).flat_map(|s| &mut s.actions) {
            if let Action::Media { path, foreground: false, .. } = action { renew(path); }
        }
        let templates = self.templates.iter_mut().flat_map(|t| &mut t.segments).map(|s| (&mut s.media, &mut s.items, None));
        let rundowns = self.rundowns.iter_mut().flat_map(|r| &mut r.segments).map(|s| (&mut s.media, &mut s.before, Some(&mut s.after)));
        for (media, items, after) in templates.chain(rundowns) {
            media.iter_mut().for_each(|m| renew(&mut m.background_path));
            items.iter_mut().chain(after.into_iter().flatten()).for_each(|i| item(&mut i.kind));
        }
    }

    /// The audience screen the room sees, for stage elements that show an output this computer does
    /// not have. Prefer the church's named "Screen" (the same output as the UI). Imported libraries
    /// without that name fall back to their looks and screen order.
    pub fn main_screen(&self) -> Option<&Screen> {
        let drawn = || self.screens.iter().filter(|s| !s.stage && s.output != "none");
        // a theme that keeps the text where slides have it (one lyric style, decision E1) still counts
        let lower_third = |t: &Slide| t.elements.iter().any(|e| matches!(e, Element::Text(b) if b.rect[1] > t.size[1].max(1080.0) / 2.0));
        let plain = |s: &Screen| {
            let mine = || self.looks.iter().flat_map(|l| &l.screens).filter(|x| x.screen_id == s.id);
            mine().all(|x| x.template.as_ref().is_none_or(|t| !lower_third(t))) && mine().any(|x| x.foreground && x.background)
        };
        drawn().find(|s| s.name == "Screen").or_else(|| drawn().find(|s| plain(s))).or_else(|| drawn().next())
    }

    /// Points stage elements that show a screen this library does not have at `to`; returns what it
    /// changed, to put back with [`Library::restore_links`].
    pub fn relink_missing_screens(&mut self, to: &str) -> Vec<Relinked> {
        let ids: Vec<String> = self.screens.iter().map(|s| s.id.clone()).collect();
        let mut changed = Vec::new();
        for l in &mut self.stage_layouts {
            for (element, e) in l.elements.iter_mut().enumerate() {
                if let StageLink::OutputScreen { screen_id } = &mut e.link
                    && !ids.contains(screen_id)
                    && screen_id != to
                {
                    changed.push(Relinked { layout: l.name.clone(), element, from: screen_id.clone(), to: to.to_owned() });
                    *screen_id = to.to_owned();
                }
            }
        }
        changed
    }

    /// Puts links back where a record says they were.
    pub fn restore_links(&mut self, record: &[Relinked]) {
        for r in record {
            let link = self.stage_layouts.iter_mut().find(|l| l.name == r.layout).and_then(|l| l.elements.get_mut(r.element)).map(|e| &mut e.link);
            if let Some(StageLink::OutputScreen { screen_id }) = link
                && *screen_id == r.to
            {
                *screen_id = r.from.clone();
            }
        }
    }

    /// Renames stage layout `from` to `to` with every reference to it (slide actions, the layout a
    /// screen starts on), all or nothing; returns the presentations it changed.
    pub fn rename_stage_layout(&mut self, from: &str, to: &str) -> Result<Vec<String>, String> {
        let to = to.trim();
        if to.is_empty() {
            return Err("a stage layout needs a name".into());
        }
        if self.stage_layouts.iter().any(|l| l.name == to) {
            return Err(format!("there is already a stage layout {to}"));
        }
        let layout = self.stage_layouts.iter_mut().find(|l| l.name == from).ok_or_else(|| format!("no stage layout {from}"))?;
        layout.name = to.to_owned();
        for s in self.screens.iter_mut().filter(|s| s.stage_layout.as_deref() == Some(from)) {
            s.stage_layout = Some(to.to_owned());
        }
        let mut changed = Vec::new();
        for p in &mut self.presentations {
            let mut hit = false;
            for a in p.groups.iter_mut().flat_map(|g| g.slides.iter_mut()).flat_map(|s| s.actions.iter_mut()) {
                if let Action::StageLayout { name, .. } = a
                    && name == from
                {
                    *name = to.to_owned();
                    hit = true;
                }
            }
            if hit {
                changed.push(p.id.clone());
            }
        }
        Ok(changed)
    }

    /// Takes every stage layout action out of the presentations' slides: the automatic stage rule
    /// decides instead, the same way everywhere (owner, 2026-12-11). Returns what it took.
    pub fn strip_stage_layouts(&mut self) -> Vec<RemovedAction> {
        let mut removed = Vec::new();
        for p in &mut self.presentations {
            for s in p.groups.iter_mut().flat_map(|g| g.slides.iter_mut()) {
                for (index, action) in s.actions.iter().enumerate() {
                    if matches!(action, Action::StageLayout { .. }) {
                        removed.push(RemovedAction { presentation_id: p.id.clone(), slide_id: s.id.clone(), index, action: action.clone() });
                    }
                }
                s.actions.retain(|a| !matches!(a, Action::StageLayout { .. }));
            }
        }
        removed
    }

    /// Puts actions back where a record says they were (a slide that has the action already keeps
    /// it once); returns the presentations it changed.
    pub fn restore_actions(&mut self, record: &[RemovedAction]) -> Vec<String> {
        let mut changed: Vec<String> = Vec::new();
        for r in record {
            let Some(p) = self.presentations.iter_mut().find(|p| p.id == r.presentation_id) else { continue };
            let Some(s) = p.groups.iter_mut().flat_map(|g| g.slides.iter_mut()).find(|s| s.id == r.slide_id) else { continue };
            if !s.actions.contains(&r.action) {
                s.actions.insert(r.index.min(s.actions.len()), r.action.clone()); // records list each slide's in order
                if !changed.contains(&p.id) {
                    changed.push(p.id.clone());
                }
            }
        }
        changed
    }

    /// Renames look `from` to `to` with every slide action that switches to it (presentations and
    /// props), all or nothing; returns the presentations it changed. Playlists name no looks.
    pub fn rename_look(&mut self, from: &str, to: &str) -> Result<Vec<String>, String> {
        let to = to.trim();
        if to.is_empty() {
            return Err("a look needs a name".into());
        }
        if self.looks.iter().any(|l| l.name == to) {
            return Err(format!("there is already a look {to}"));
        }
        let look = self.looks.iter_mut().find(|l| l.name == from).ok_or_else(|| format!("no look {from}"))?;
        look.name = to.to_owned();
        let mut changed = Vec::new();
        for p in self.presentations.iter_mut().chain(self.props.iter_mut()) {
            let mut hit = false;
            for a in p.groups.iter_mut().flat_map(|g| g.slides.iter_mut()).flat_map(|s| s.actions.iter_mut()) {
                if let Action::AudienceLook { name } = a
                    && name == from
                {
                    *name = to.to_owned();
                    hit = true;
                }
            }
            if hit {
                changed.push(p.id.clone());
            }
        }
        Ok(changed)
    }
}

impl Presentation {
    /// One source of text for both outputs. A cue cannot reference a line in a
    /// different page. Empty or disabled parts would silently drop words on air.
    pub fn liturgy_pages(&self) -> Result<Vec<Slide>, &'static str> {
        if self.liturgy_screen_id.is_empty() {
            return Ok(Vec::new());
        }
        if self.library != "Liturgi" || self.liturgy_screen_id.trim().is_empty()
            || self.groups.is_empty() || !self.arrangements.is_empty() || self.selected_arrangement.is_some()
            || self.bible_reference.is_some() || self.deck.is_some() {
            return Err("A split liturgy needs an output and at least one audience slide.");
        }
        let mut ids = std::collections::HashSet::new();
        let mut pages = Vec::with_capacity(self.groups.len());
        for group in &self.groups {
            if group.id.is_empty() || !ids.insert(&group.id) || group.slides.is_empty() {
                return Err("Each audience slide needs a unique ID and at least one part.");
            }
            let mut lines = Vec::new();
            for part in &group.slides {
                let [Element::Text(text)] = part.elements.as_slice() else {
                    return Err("Each broadcast part needs one text box.");
                };
                if part.id.is_empty() || !ids.insert(&part.id) || !part.enabled || part.completion.is_some()
                    || !part.actions.is_empty() || part.source_text.is_some() || text.text.trim().is_empty()
                    || text.text.lines().any(|line| line.trim().is_empty()) {
                    return Err("Use consecutive, enabled text parts within each audience slide.");
                }
                lines.push(text.text.as_str());
            }
            let mut page = group.slides[0].clone();
            page.id = format!("liturgy:{}:{}", self.id, group.id);
            if let Element::Text(text) = &mut page.elements[0] {
                text.text = lines.join("\n");
                // Full-page frame in the reading editor's 1920 × 1080 design.
                text.rect = [140., 110., 1640., 860.];
                text.size = 64.;
                text.shadow = None;
            }
            pages.push(page);
        }
        Ok(pages)
    }

    /// Slides in playing order: the selected arrangement's group order, or every group once.
    pub fn slides_in_order(&self) -> Vec<&Slide> {
        let order: Vec<&Group> = match self.selected_arrangement.as_ref().and_then(|id| self.arrangements.iter().find(|a| &a.id == id)) {
            Some(a) => a.groups.iter().filter_map(|g| self.groups.iter().find(|x| &x.id == g)).collect(),
            None => self.groups.iter().collect(),
        };
        order.into_iter().flat_map(|g| g.slides.iter()).collect()
    }
}

#[derive(Serialize, Deserialize, Debug, Clone, Default)]
pub struct Group {
    pub id: String,
    pub name: String,
    pub color: Option<[f32; 4]>,
    pub slides: Vec<Slide>,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default)]
pub struct Arrangement {
    pub id: String,
    pub name: String,
    pub groups: Vec<String>,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct Slide {
    pub id: String,
    pub label: String,
    pub enabled: bool,
    pub size: [f32; 2],
    pub background: Option<[f32; 4]>,
    /// Drawing order: back to front.
    pub elements: Vec<Element>,
    pub actions: Vec<Action>,
    pub notes: String,
    pub transition: Option<Transition>,
    /// Timed states within a single PowerPoint click. The slide image is always the settled state.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub pptx_phases: Vec<PptxPhase>,
    /// A separately composited foreground for alpha outputs. The audience keeps its full page.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub pptx_alpha: bool,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub pptx_audio: Vec<String>,
    /// Normalized slide coordinates, interpolated on the output frame clock.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub pptx_track: Vec<[f32;4]>,
    /// ProPresenter's cue completion: the slide goes on by itself (announcement loops).
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub completion: Option<Completion>,
    /// The text of a slide shown as a picture (an imported PowerPoint slide or PDF page), for search,
    /// and the stage's current and next text. Never drawn and never checked: looks, the renderer and
    /// the spelling rules use `elements` only. None for slides whose text is in their text boxes.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub source_text: Option<SourceText>,
    /// The original words stay in the editable text box, even if another language is sung.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub lyric_languages: Option<Box<LyricLanguages>>,
    /// Derived for a standalone media cue. Only the rundown stores the settings.
    #[serde(skip)]
    pub playback: Option<MediaPlayback>,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
pub struct PptxPhase {
    /// Wait after the preceding effect ends. Never advances the slide.
    pub delay_ms: u32,
    pub transition: Transition,
    /// Changed pixels, as x, y, width, height in fractions of the slide.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub bounds: Option<[f32; 4]>,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct LyricLanguages {
    pub source: String,
    pub primary: String,
    pub translations: Vec<LyricTranslation>,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub continuation_of: String,
    #[serde(default)]
    pub pairs_per_slide: u32,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct LyricTranslation {
    pub language: String,
    pub text: String,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct LyricStyle {
    pub font: String,
    pub size: f32,
    pub color: [f32; 4],
    pub bold: bool,
    pub italic: bool,
    pub all_caps: bool,
}

/// The languages a song can have, as contracts/myplan/languages.json lists them for every client.
pub const SONG_LANGUAGES: [&str; 37] = [
    "id", "en", "zh", "af", "bbc", "ceb", "cs", "da", "de", "es", "fi", "fil", "fr", "hi", "hu", "it", "ja",
    "jv", "ko", "la", "ms", "nia", "nl", "no", "pl", "pt", "ro", "ru", "su", "sv", "sw", "ta", "th", "uk",
    "vi", "yo", "zu",
];

impl LyricLanguages {
    pub fn validate(&self, source: &str) -> Result<(), &'static str> {
        let known = |id: &str| SONG_LANGUAGES.contains(&id);
        let mut ids = std::collections::HashSet::from([self.source.as_str()]);
        if !known(&self.source) || self.translations.is_empty()
            || self.translations.iter().any(|t| !known(&t.language) || !ids.insert(&t.language))
            || !ids.contains(self.primary.as_str()) {
            return Err("Choose different lyric languages and one main language.");
        }
        let count = source.lines().count();
        if count == 0 || self.pairs_per_slide > 2 || self.pairs_per_slide != 0 && count > self.pairs_per_slide as usize
            || std::iter::once(source).chain(self.translations.iter().map(|t| t.text.as_str()))
            .any(|text| text.len() > 65536 || text.lines().count() != count || text.lines().any(|s| s.trim().is_empty())) {
            return Err("Each lyric line needs a translation on the same slide.");
        }
        Ok(())
    }

    /// Only the display copy receives punctuation. Reordering never changes library text.
    pub fn rows(&self, source: &str) -> Vec<Vec<String>> {
        let mut columns: Vec<_> = std::iter::once((self.source.as_str(), source))
            .chain(self.translations.iter().map(|t| (t.language.as_str(), t.text.as_str()))).collect();
        let primary = columns.iter().position(|(id, _)| *id == self.primary).unwrap_or(0);
        columns.swap(0, primary);
        let mut rows = vec![Vec::new(); source.lines().count()];
        for (index, (_, text)) in columns.into_iter().enumerate() {
            for (row, line) in rows.iter_mut().zip(text.lines()) {
                let v = line.trim();
                let wrapped = v.starts_with('(') && v.ends_with(')') || v.starts_with('（') && v.ends_with('）');
                row.push(if index == 0 || wrapped { v.to_owned() } else { format!("({v})") });
            }
        }
        rows
    }
}

impl Slide {
    pub fn validate_languages(&self) -> Result<(), &'static str> {
        let Some(pair) = &self.lyric_languages else { return Ok(()); };
        let mut words = self.elements.iter().filter_map(|e| match e {
            Element::Text(t) if t.name != FIXED_TEMPLATE_TEXT && !t.text.trim().is_empty() => Some(t.text.as_str()),
            _ => None,
        });
        let Some(text) = words.next().filter(|_| words.next().is_none()) else {
            return Err("Choose a single lyric text box.");
        };
        pair.validate(text)
    }
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct SourceText {
    /// Paragraphs in reading order.
    pub paragraphs: Vec<String>,
    /// For each paragraph, the click of the slide's builds that shows it: 0 with the slide, 1 on the
    /// first click, and so on. Empty when the slide has no builds.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub clicks: Vec<u32>,
}

/// Where and when a slide goes on by itself.
#[derive(Serialize, Deserialize, Debug, Clone, Copy, PartialEq)]
pub struct Completion {
    pub target: CompletionTarget,
    /// Seconds after the slide goes live. A video in the slide that plays once holds it until the
    /// video ends instead (owner, 2026-12-11).
    pub seconds: f64,
}

#[derive(Serialize, Deserialize, Debug, Clone, Copy, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum CompletionTarget {
    /// The next slide; past the last one, the next playlist item (as the Next key).
    Next,
    /// The first slide again: a loop.
    First,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum Element {
    Text(TextBox),
    Image {
        name: String, rect: [f32; 4], path: String, opacity: f32,
        /// The ready-made element it is a part of (1.77, TextBox::group).
        #[serde(default, skip_serializing_if = "String::is_empty")]
        group: String,
    },
    /// A video inside the slide; `looping` false plays it once and holds the last frame.
    Video { name: String, rect: [f32; 4], path: String, opacity: f32, looping: bool },
    /// A filled box. `style` adds myPresenter's own shape settings (1.76); None is ProPresenter's
    /// plain rectangle in `color`.
    Shape {
        name: String,
        rect: [f32; 4],
        color: [f32; 4],
        #[serde(default, skip_serializing_if = "Option::is_none")]
        style: Option<ShapeStyle>,
    },
}

/// How a shape is drawn beyond its fill colour (myPresenter's own, 1.76). Lengths are slide pixels.
#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
#[serde(default)]
pub struct ShapeStyle {
    #[serde(skip_serializing_if = "is_default")]
    pub form: ShapeForm,
    /// Sides of a polygon or points of a star (3 to 12; 0 uses 6 and 5).
    #[serde(skip_serializing_if = "is_default")]
    pub points: u32,
    /// A star's inner radius as a fraction of its outer one (0 uses 0.45).
    #[serde(skip_serializing_if = "is_default")]
    pub inner: f32,
    /// Corner radius of a rectangle or a speech bubble.
    #[serde(skip_serializing_if = "is_default")]
    pub radius: f32,
    /// A line along the edge, centred on it; a line shape's own stroke.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub outline: Option<Stroke>,
    #[serde(skip_serializing_if = "is_default")]
    pub dash: Dash,
    /// The fill runs from the shape's colour to this one.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub gradient: Option<Gradient>,
    /// Only the outline shows.
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    pub no_fill: bool,
    /// Degrees clockwise about the centre.
    #[serde(skip_serializing_if = "is_default")]
    pub rotation: f32,
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    pub flip_x: bool,
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    pub flip_y: bool,
    /// Of the whole shape, fill, outline and shadow together; None is opaque.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub opacity: Option<f32>,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub shadow: Option<Shadow>,
    /// Softens the whole shape's edges (Gaussian blur radius).
    #[serde(skip_serializing_if = "is_default")]
    pub blur: f32,
    /// The ready-made element this shape is a part of (1.77): see `TextBox::group`.
    #[serde(skip_serializing_if = "String::is_empty")]
    pub group: String,
    /// Sized around its group's text each time it is drawn (1.77); None keeps `rect`.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub hug: Option<Hug>,
}

/// A shape that follows the text of its group, like a text background: a plate behind it, or a
/// bar or line along one side of that plate (myPresenter's own, 1.77).
#[derive(Serialize, Deserialize, Debug, Clone, Copy, Default, PartialEq)]
#[serde(default)]
pub struct Hug {
    /// Only the group's text boxes that show this field; None: all of them.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub target: Option<TextField>,
    /// Space added around the text, slide pixels: left, top, right, bottom. Negative moves an
    /// edge into the text, such as a frame whose top runs through the middle of a name.
    pub padding: [f32; 4],
    #[serde(skip_serializing_if = "is_default")]
    pub side: HugSide,
}

/// Which part of the padded text box a hugging shape covers. A side keeps the shape's own width
/// (left, right) or height (top, bottom) from `rect`, inside the padded box; a corner keeps both;
/// `Height` keeps the shape's own x and width and takes the padded box's top and height.
#[derive(Serialize, Deserialize, Debug, Clone, Copy, Default, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum HugSide {
    #[default]
    Fill,
    Left,
    Right,
    Top,
    Bottom,
    TopLeft,
    TopRight,
    Height,
}

#[derive(Serialize, Deserialize, Debug, Clone, Copy, Default, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum ShapeForm {
    #[default]
    Rectangle,
    Ellipse,
    Triangle,
    RightTriangle,
    Diamond,
    Polygon,
    Star,
    Arrow,
    DoubleArrow,
    Chevron,
    Cross,
    Heart,
    Bubble,
    /// A stroke across the middle of the box, left to right: its outline's width and colour.
    Line,
}

#[derive(Serialize, Deserialize, Debug, Clone, Copy, Default, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum Dash {
    #[default]
    Solid,
    Dashed,
    Dotted,
}

/// A fill from the shape's colour to `color`: along `angle` (degrees clockwise from left to
/// right, 90 is top to bottom), or from the centre outwards when `radial`.
#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct Gradient {
    pub color: [f32; 4],
    #[serde(default)]
    pub angle: f32,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub radial: bool,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct TextBox {
    pub name: String,
    pub rect: [f32; 4],
    pub text: String,
    pub font: String,
    pub size: f32,
    pub bold: bool,
    pub italic: bool,
    pub color: [f32; 4],
    pub all_caps: bool,
    pub align: Align,
    pub valign: VAlign,
    pub scale: TextScale,
    pub stroke: Option<Stroke>,
    pub shadow: Option<Shadow>,
    /// The ready-made element this box is a part of (1.77). Its parts move together, and its
    /// hugging shapes follow its text.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub group: String,
    /// On air, a fixed text box shows this value of the live card in place of `text` (1.77). An
    /// empty value hides the whole group.
    #[serde(default, skip_serializing_if = "is_default")]
    pub field: TextField,
}

pub const FIXED_TEMPLATE_TEXT: &str = "@fixed-text";

/// Where a fixed text box takes its words on air (1.77).
#[derive(Serialize, Deserialize, Debug, Clone, Copy, Default, PartialEq, Eq, Hash)]
#[serde(rename_all = "snake_case")]
pub enum TextField {
    /// Its own `text`.
    #[default]
    Typed,
    /// The card's speaker (the rundown's speaker field).
    Speaker,
    /// The card's topic, such as the sermon title.
    Topic,
    /// The name of the live segment.
    Segment,
    /// The speaker's initials for a monogram: "Pdt. Daniel Santoso" shows "DS".
    Initials,
    /// The live card's title, such as a song's name.
    Title,
    /// The rundown's name, such as "Ibadah Raya 2".
    Service,
    /// The booth's time of day, "09.42".
    Clock,
    /// The time left on the live segment's countdown, "04:59".
    Countdown,
    /// Its own lines, one at a time, each for a few seconds.
    Lines,
}

#[derive(Serialize, Deserialize, Debug, Clone, Copy, Default, PartialEq)]
#[serde(rename_all = "snake_case")]
pub enum Align {
    Left,
    #[default]
    Center,
    Right,
    Justified,
}

#[derive(Serialize, Deserialize, Debug, Clone, Copy, Default, PartialEq)]
#[serde(rename_all = "snake_case")]
pub enum VAlign {
    Top,
    #[default]
    Middle,
    Bottom,
}

#[derive(Serialize, Deserialize, Debug, Clone, Copy, Default, PartialEq)]
#[serde(rename_all = "snake_case")]
pub enum TextScale {
    /// Keep the size even if it overflows.
    Fixed,
    /// Shrink to fit the box (ProPresenter's "scale font down"), the usual for lyrics.
    #[default]
    ShrinkToFit,
    GrowAndShrink,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct Stroke {
    pub width: f32,
    pub color: [f32; 4],
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct Shadow {
    pub color: [f32; 4],
    pub offset: [f32; 2],
    pub blur: f32,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum Action {
    /// A video or image on the background (media) layer, or a foreground clip.
    Media { path: String, foreground: bool, looping: bool },
    AudienceLook { name: String },
    /// Stage screen `screen_id` switches to layout `name`.
    StageLayout { screen_id: String, name: String },
    Timer { name: String },
    Clear { target: String },
    Prop { name: String },
    Message { name: String },
    /// A named clear group (several layers cleared at once, defined in ProPresenter's settings).
    ClearGroup { name: String },
    /// Where this slide shows: stage screens only (the audience keeps the slide before), or
    /// everywhere again.
    SlideDestination { stage_only: bool },
    Other { kind: String },
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
pub struct Transition {
    pub name: String,
    pub duration: f32,
    /// Side the new slide comes from, for transitions that have one: "left", "top", "right", "bottom".
    #[serde(default)]
    pub direction: Option<String>,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default)]
pub struct PlaylistNode {
    pub id: String,
    pub name: String,
    pub children: Vec<PlaylistNode>,
    pub items: Vec<PlaylistItem>,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
#[serde(tag = "type", rename_all = "snake_case")]
pub enum PlaylistItem {
    Presentation {
        name: String,
        presentation_id: Option<String>,
        path: String,
        arrangement: Option<String>,
        #[serde(default, skip_serializing_if = "Vec::is_empty")]
        group_order: Vec<String>,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        background_path: Option<String>,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        display_preset_id: Option<String>,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        display_override: Option<Box<CardDisplay>>,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        slide_range: Option<SlideRange>,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        timing: Option<CardTiming>,
    },
    Media {
        name: String,
        path: String,
        #[serde(default, skip_serializing_if = "std::ops::Not::not")]
        standalone: bool,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        playback: Option<MediaPlayback>,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        display_preset_id: Option<String>,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        display_override: Option<Box<CardDisplay>>,
    },
    Header { name: String },
    Placeholder { name: String },
    Cue { name: String },
    /// A reminder for the stage team at this point of the service (myPresenter's own: ProPresenter
    /// has none). The operator sees it when the service reaches it; nothing reaches the stage unless
    /// the operator sends it as a stage message.
    StageNote { text: String },
    /// The speaker's own laptop (myPresenter's own). Live, the outputs show what the laptop shares
    /// over the LAN; nothing is stored.
    Laptop { name: String },
}

#[derive(Serialize, Deserialize, Debug, Clone, Copy, Default, PartialEq, Eq, Hash)]
#[serde(default)]
pub struct MediaPlayback {
    pub fill: bool,
    pub start_ms: u32,
    pub end_ms: Option<u32>,
    pub on_end: MediaEnd,
    pub volume_percent: Option<u32>,
    pub audio_fade_ms: Option<u32>,
    pub image_seconds: Option<u32>,
    pub pause_music: Option<bool>,
}

pub fn is_picture(path: &str) -> bool {
    std::path::Path::new(path).extension().and_then(|s| s.to_str()).is_some_and(|ext| {
        matches!(ext.to_ascii_lowercase().as_str(), "jpg" | "jpeg" | "png" | "webp" | "gif" | "bmp")
    })
}

/// A YouTube video, YouTube Music song or playlist link: streamed when it plays, never stored.
pub fn is_music_link(s: &str) -> bool {
    let host = s.strip_prefix("https://").map(|rest| rest.split(['/', '?', '#']).next().unwrap_or(""));
    matches!(host, Some("youtube.com" | "www.youtube.com" | "m.youtube.com" | "music.youtube.com" | "youtu.be"))
        && s.len() <= 2048 && !s.chars().any(|c| c.is_whitespace() || c.is_control())
}

pub fn is_soundtrack(path: &str) -> bool {
    std::path::Path::new(path).extension().and_then(|s| s.to_str()).is_some_and(|ext| {
        matches!(ext.to_ascii_lowercase().as_str(), "mp3" | "wav" | "m4a" | "aac" | "flac" | "ogg" | "wma" | "opus" | "aif" | "aiff")
    })
}

/// A background that is a live camera: "camera:<id>", with the id of a camera in the settings of this computer.
pub const CAMERA: &str = "camera:";

pub fn is_camera(path: &str) -> bool {
    path.starts_with(CAMERA)
}

/// Whether a media path is a video (ProPresenter media actions carry pictures too).
pub fn is_video(path: &str) -> bool {
    let p = path.to_lowercase();
    [
        ".mp4", ".mov", ".m4v", ".mkv", ".avi", ".wmv", ".webm", ".mpg", ".mpeg",
    ]
    .iter()
    .any(|e| p.ends_with(e))
}

#[derive(Serialize, Deserialize, Debug, Clone, Copy, Default, PartialEq, Eq, Hash)]
#[serde(rename_all = "snake_case")]
pub enum MediaEnd {
    #[default]
    Hold,
    Loop,
    Next,
    Inherit,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq, Eq)]
pub struct SlideRange {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub first_slide_id: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub last_slide_id: Option<String>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub verses: Vec<VerseBreaks>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub slide_order: Vec<String>,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq, Eq, Hash)]
pub struct VerseBreaks {
    pub first_slide_id: String,
    pub source_slides: u32,
    pub after_characters: Vec<u32>,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct CardDisplay {
    pub look: Look,
    pub stage: Option<StageLayout>,
    /// The card follows its preset. `look` holds only its own movement, and the background of these
    /// screens. None: a whole layout of its own.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub own_backgrounds: Option<Vec<String>>,
}

/// docs/philosophy.md: Library > Template > Rundown > Segment > Item > Slide.
#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct Template {
    pub id: String,
    pub name: String,
    pub segments: Vec<Segment>,
}

/// A template's segment; `items` are the template-level items every rundown made from it shows, locked.
#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct Segment {
    pub id: String,
    pub name: String,
    #[serde(default)]
    pub receives: Receives,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub media: Option<SegmentMedia>,
    #[serde(default)]
    pub items: Vec<Item>,
}

/// What a segment takes in when content is added without a segment chosen (smart placement).
#[derive(Serialize, Deserialize, Debug, Clone, Copy, Default, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum Receives {
    #[default]
    Nothing,
    /// PDF and PPTX decks (Firman).
    Decks,
    /// Pictures and videos (Pengumuman).
    Announcements,
}

/// One dated event. Its segments hold only its own (rundown-level) items: the template-level items of
/// a segment whose id is a segment of its template show between `before` and `after`, from the template.
#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct Rundown {
    pub id: String,
    pub name: String,
    /// "2026-12-14"; empty for an imported ProPresenter playlist.
    #[serde(default)]
    pub date: String,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub start_minute: Option<u32>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub target_end_minute: Option<u32>,
    #[serde(default)]
    pub template_id: Option<String>,
    pub segments: Vec<RundownSegment>,
    #[serde(default)]
    pub archived: bool,
    /// Changed by the live show and StartOver, never by an edit.
    #[serde(default)]
    pub progress: Progress,
    /// The PIC who asks in myPlan to delete this rundown. Empty: nobody.
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub delete_requested_by: String,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct RundownSegment {
    pub id: String,
    pub name: String,
    #[serde(default)]
    pub receives: Receives,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub media: Option<SegmentMedia>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub before: Vec<Item>,
    #[serde(default)]
    pub after: Vec<Item>,
}

/// A rundown or template entry: an id the live position and the done marks refer to, and what it plays.
#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
pub struct Item {
    pub id: String,
    pub kind: PlaylistItem,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub operator_note: String,
    #[serde(flatten)]
    pub plan: PlanItemDetails,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq, Eq)]
pub struct PlanItemDetails {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub duration_seconds: Option<u32>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub placement: Option<PlanPlacement>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub clarification: Option<PlanClarification>,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub library_category: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub planning_title: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub liturgy_text: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub sung_language: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub sequence_id: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub speaker: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub topic: String,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq, Eq)]
pub struct PlanPlacement {
    pub anchor_item_id: String,
    pub position: PlanPosition,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub slide_index: Option<u32>,
}

#[derive(Serialize, Deserialize, Debug, Clone, Copy, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum PlanPosition {
    Before,
    After,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq, Eq)]
pub struct PlanClarification {
    pub question: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    pub answer: String,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
pub struct ResumePoint {
    /// Local evidence for rebinding a volatile document revision after a restart.
    #[serde(default)]
    pub content: u64,
    pub segment_id: String,
    pub presentation_id: String,
    pub revision: u64,
    pub slide_id: String,
    pub index: u32,
    pub occurrence: u32,
    pub confirmed_ms: i64,
    pub preset: String,
    pub hidden: Vec<String>,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct Progress {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub resume: Option<ResumePoint>,
    /// The item at the live position; None: before the first.
    #[serde(default)]
    pub item: Option<String>,
    /// Items that went live in this run.
    #[serde(default)]
    pub done: Vec<String>,
    /// Skipped by the operator for this run only, including after a reconnect.
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub skipped: Vec<String>,
    /// The service in progress, from 1 ("Service 2 today"); 0 in an old document counts as 1.
    #[serde(default)]
    pub run: u32,
}

impl Rundown {
    /// Every item in playing order (segment by segment: its own items before, the template's, its own
    /// after), with whether it comes from the template. `template` is this rundown's.
    pub fn items<'a>(&'a self, template: Option<&'a Template>) -> Vec<(&'a Item, bool)> {
        let mut out = Vec::new();
        for s in &self.segments {
            out.extend(s.before.iter().map(|i| (i, false)));
            out.extend(template_segment(template, &s.id).into_iter().flat_map(|t| &t.items).map(|i| (i, true)));
            out.extend(s.after.iter().map(|i| (i, false)));
        }
        out
    }
}

/// Segment `id` of `template`.
pub fn template_segment<'a>(template: Option<&'a Template>, id: &str) -> Option<&'a Segment> {
    template?.segments.iter().find(|s| s.id == id)
}

/// The colour that a video switcher takes away behind the lyrics.
#[derive(Serialize, Deserialize, Debug, Clone, Copy, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum KeyColor {
    Black,
    Green,
}

impl KeyColor {
    /// sRGB. The green has no red or blue in it: a switcher keys that with its first setting.
    pub fn rgb(self) -> [u8; 3] {
        match self {
            KeyColor::Black => [0, 0, 0],
            KeyColor::Green => [0, 255, 0],
        }
    }
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct Screen {
    pub id: String,
    pub name: String,
    pub stage: bool,
    /// "ndi:<name>", "omt:<name>", "display:<id>", "sdi:<card id>" or "none".
    pub output: String,
    pub width: u32,
    pub height: u32,
    pub fps: f64,
    pub premultiplied_alpha: bool,
    pub alpha: bool,
    /// A monitor or SDI output that a video switcher keys: the lyrics stand on one colour, without a background.
    /// `alpha` is on with it, so an older version shows the lyrics on black.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub key: Option<KeyColor>,
    /// For a stage screen: the layout it shows until a slide action changes it.
    #[serde(default)]
    pub stage_layout: Option<String>,
}

impl Screen {
    /// An SDI output with the lyrics on one connector and their key on the other.
    pub fn key_and_fill(&self) -> bool {
        self.alpha && self.key.is_none() && self.output.starts_with("sdi:")
    }

    /// A video switcher puts the camera behind the lyrics.
    pub fn for_switcher(&self) -> bool { self.key.is_some() || self.key_and_fill() }
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct Look {
    pub id: String,
    pub name: String,
    pub screens: Vec<ScreenLook>,
    /// Kept for slides that name it, left out of the operator's pickers (the cutover archives looks
    /// no slide uses).
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub archived: bool,
    /// What sits behind slide text on this look's screens (myPresenter's own; ProPresenter has none).
    #[serde(default)]
    pub text_backdrop: TextBackdrop,
    /// How the text of a new slide comes in on this look's screens.
    #[serde(default)]
    pub entrance: Entrance,
    /// Total time to reveal all words. Absent uses the effect's original timing.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub entrance_duration_ms: Option<u32>,
    #[serde(default, skip_serializing_if = "is_default")]
    pub reveal_direction: RevealDirection,
    #[serde(default, skip_serializing_if = "is_default")]
    pub after_motion: AfterMotion,
    #[serde(default, skip_serializing_if = "is_default")]
    pub motion_amount: MotionAmount,
    /// Percent, for `Entrance::Carousel`: the lyrics above and below. Absent uses the default.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub around_opacity: Option<u32>,
    /// Only the automatic song preset supplies the shared default.
    #[serde(default, skip_serializing_if = "is_default")]
    pub lyric_default: bool,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub slide_motions: Vec<SlideMotion>,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub directions: Vec<SongDirection>,
    /// Crossfade consecutive standalone stills on take. Older looks cut.
    #[serde(default, skip_serializing_if = "is_default")]
    pub poster_dissolve: bool,
    /// A background made of layers ("latar:laut-tenang") this look puts on air when it comes on while
    /// nothing is on the background layer; myPresenter's own. F3 clears it like any background.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub background: Option<String>,
}

#[derive(Serialize, Deserialize, Debug, Clone, Copy, Default, PartialEq)]
#[serde(rename_all = "snake_case")]
pub enum TextBackdrop {
    /// The boxes or bars the slides draw behind their text, as designed.
    #[default]
    Slide,
    /// No boxes: the background is blurred and darkened behind the text lines, following a video;
    /// a screen without background (a lower third keyed over a camera) gets a soft dark shadow.
    Soften,
}

#[derive(Serialize, Deserialize, Debug, Clone, Copy, Default, PartialEq)]
#[serde(rename_all = "snake_case")]
pub enum Entrance {
    /// The slide's own transition.
    #[default]
    None,
    /// About a quarter of a second: the old text fades out, the new fades in. Slides with a moving
    /// transition (wipe, cube, fly in...) keep theirs, and pictures keep their dissolve.
    Fade,
    /// The same, the new text rising a little into place.
    Rise,
    /// Reveal the fully laid-out text in reading order. Each box moves in parallel.
    Lines,
    Words,
    Characters,
    /// Use the original slide transition even if lyrics inherit an animation.
    Off,
    FocusCharacters,
    FocusWords,
    PopWords,
    WaveCharacters,
    SlideLines,
    ZoomLines,
    LightSweep,
    UnveilLines,
    CurtainLines,
    GatherLines,
    CascadeLetters,
    SwingWords,
    BounceWords,
    FoldWords,
    ScatterLetters,
    ElasticLines,
    /// A vertical column: the verse on air in its own place, the one before it above and the next
    /// one below, small and dim. Every cue rolls the column by one verse.
    Carousel,
}

fn is_default<T: Default + PartialEq>(value: &T) -> bool {
    *value == T::default()
}

#[derive(Serialize, Deserialize, Debug, Clone, Copy, Default, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum RevealDirection {
    #[default]
    Start,
    Center,
    End,
}

#[derive(Serialize, Deserialize, Debug, Clone, Copy, Default, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum AfterMotion {
    #[default]
    None,
    Grow,
    Shrink,
    Up,
    Down,
}

#[derive(Serialize, Deserialize, Debug, Clone, Copy, Default, PartialEq, Eq)]
#[serde(rename_all = "snake_case")]
pub enum MotionAmount {
    #[default]
    Subtle,
    Standard,
    Dramatic,
}

/// What one screen shows under a look: which layers, and an optional theme that restyles slides.
#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct ScreenLook {
    pub screen_id: String,
    pub foreground: bool,
    pub background: bool,
    pub props: bool,
    pub messages: bool,
    pub announcements: bool,
    pub live_video: bool,
    pub theme: Option<String>,
    /// The theme slide this screen restyles slides with: its text boxes take the slide's text, its
    /// other elements are drawn as they are (the Broadcast feed's lower third, for instance).
    #[serde(default)]
    pub template: Option<Slide>,
    /// What sits behind a restyled screen's text (the theme's largest text box): myPresenter's own,
    /// per screen. Separate from Look.text_backdrop, which softens the LED wall's background.
    #[serde(default, skip_serializing_if = "Band::is_none")]
    pub band: Band,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub design: Option<ScreenDesign>,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
#[serde(default)]
pub struct SongDirection {
    pub screen_id: String,
    pub slide_id: String,
    pub occurrence: u32,
    pub profile: u32,
    pub scene: String,
    pub phrase: String,
    pub accent: Option<u32>,
    pub continuity: Option<u32>,
    pub motion: Option<TextMotion>,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct SlideMotion {
    pub slide_id: String,
    pub screen_id: String,
    pub motion: TextMotion,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct TextMotion {
    pub entrance: Entrance,
    pub duration_ms: u32,
    pub direction: RevealDirection,
    pub after: AfterMotion,
    pub amount: MotionAmount,
    pub adaptive: bool,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub around_opacity: Option<u32>,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
#[serde(default)]
pub struct ScreenDesign {
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub motion: Option<TextMotion>,
    /// Left, top, right and bottom as fractions of the actual output dimensions.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub safe_margins: Option<[f32; 4]>,
    /// Lower limit for automatic shrinking, relative to the chosen type size.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub minimum_text_percent: Option<u32>,
    /// Only a multilingual song uses these roles. A single-language song
    /// continues to use the screen template's original text box.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub lyric_main: Option<LyricStyle>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub lyric_translation: Option<LyricStyle>,
    /// A multilingual song shows its translations above the main line (1.77); off: below.
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub translation_above: bool,
    /// Normalized to the screen, with overscan allowed for cropping.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub picture_rect: Option<[f32; 4]>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub picture_fill: Option<bool>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub background_color: Option<[f32; 4]>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub background_path: Option<String>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub text_backdrop: Option<TextBackdrop>,
    #[serde(default, skip_serializing_if = "LayerSettings::is_empty")]
    pub layers: LayerSettings,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub picture_overlay: Option<Box<Slide>>,
    #[serde(default, skip_serializing_if = "LayerSettings::is_empty")]
    pub picture_layers: LayerSettings,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub hide_segment_logo: bool,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub hide_segment_countdown: bool,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
#[serde(default)]
pub struct LayerSettings {
    pub hidden: Vec<u32>,
    pub locked: Vec<u32>,
}

impl LayerSettings {
    pub fn is_empty(&self) -> bool {
        self.hidden.is_empty() && self.locked.is_empty()
    }
}

/// A band behind the lines of a restyled screen (decision E3, docs/ui/editors.md).
#[derive(Serialize, Deserialize, Debug, Clone, Copy, Default, PartialEq)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum Band {
    /// The text's outline only.
    #[default]
    None,
    /// A dark band that fades in above the lines and runs to the bottom of the picture (the
    /// renderer's scrim), for a lower third keyed over a camera. `color` (1.76) replaces the
    /// default black at 55 %.
    Soft {
        #[serde(default, skip_serializing_if = "Option::is_none")]
        color: Option<[f32; 4]>,
    },
    /// A box around the lines; `color` is RGBA, its alpha the box's opacity. `radius` rounds its
    /// corners and `padding` (sides, top and bottom) replaces 0.6 and 0.35 text sizes, both in
    /// slide pixels (1.76).
    Solid {
        color: [f32; 4],
        #[serde(default, skip_serializing_if = "is_default")]
        radius: f32,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        padding: Option<[f32; 2]>,
    },
    /// Frosted glass (1.77): a box around the lines that blurs the picture behind it and lays
    /// `color` over the blur. Over a keyed screen with no picture it is a tinted box. `radius` and
    /// `padding` as Solid.
    Glass {
        color: [f32; 4],
        #[serde(default, skip_serializing_if = "is_default")]
        radius: f32,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        padding: Option<[f32; 2]>,
    },
    /// A box around each line, as video captions (1.77). Fields as Solid.
    Ribbon {
        color: [f32; 4],
        #[serde(default, skip_serializing_if = "is_default")]
        radius: f32,
        #[serde(default, skip_serializing_if = "Option::is_none")]
        padding: Option<[f32; 2]>,
    },
}

impl Band {
    pub const SOFT: Band = Band::Soft { color: None };

    pub fn solid(color: [f32; 4]) -> Band {
        Band::Solid { color, radius: 0.0, padding: None }
    }
}

impl Band {
    pub fn is_none(&self) -> bool {
        *self == Band::None
    }
}

#[derive(Serialize, Deserialize, Debug, Clone, Default)]
pub struct Timer {
    pub id: String,
    pub name: String,
    pub countdown_seconds: Option<f64>,
    pub allows_overrun: bool,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct StageLayout {
    pub id: String,
    pub name: String,
    /// Layout coordinates; elements scale from this size to the stage screen.
    pub size: [f32; 2],
    /// Background colour, when the layout draws one.
    pub background: Option<[f32; 4]>,
    /// Drawing order, back to front.
    pub elements: Vec<StageElement>,
    #[serde(default, skip_serializing_if = "LayerSettings::is_empty")]
    pub layers: LayerSettings,
    #[serde(default, skip_serializing_if = "Vec::is_empty")]
    pub screens: Vec<StageVariant>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub speaker_monitor: Option<bool>,
}

#[derive(Serialize, Deserialize, Debug, Clone, Default, PartialEq)]
pub struct StageVariant {
    pub screen_id: String,
    #[serde(default, skip_serializing_if = "std::ops::Not::not")]
    pub speaker_monitor: bool,
    pub background: Option<[f32; 4]>,
    pub elements: Vec<StageElement>,
    #[serde(default, skip_serializing_if = "LayerSettings::is_empty")]
    pub layers: LayerSettings,
}

impl StageLayout {
    /// Reading, fitting and drawing must agree on the actual stage display.
    pub fn for_screen(&self, id: &str) -> (&[StageElement], Option<[f32; 4]>, &LayerSettings) {
        match self.screens.iter().find(|v| v.screen_id == id) {
            Some(v) => (&v.elements, v.background, &v.layers),
            None => (&self.elements, self.background, &self.layers),
        }
    }
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
pub struct StageElement {
    pub rect: [f32; 4],
    /// What is drawn: static text or a shape, and for linked text the font, size and colour to use.
    pub element: Option<Element>,
    pub link: StageLink,
}

/// Live content a stage element shows.
#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
#[serde(rename_all = "snake_case", tag = "kind")]
pub enum StageLink {
    None,
    /// Text of the current or next slide, or its notes.
    SlideText { next: bool, notes: bool },
    /// The current or next slide as the audience sees it.
    SlideImage { next: bool },
    Timer { name: String },
    Clock,
    Message,
    /// A live picture of another screen's output.
    OutputScreen { screen_id: String },
    Section { next: bool },
    Title,
    NextTitle,
    Countdown,
    VideoRemaining,
    /// A link this app does not show yet (chord chart, CCLI, ...), by its ProPresenter name.
    Other { name: String },
}

#[cfg(test)]
mod tests {
    #[test]
    fn song_languages_are_those_of_the_contract() {
        let shared: serde_json::Value = serde_json::from_str(include_str!("../../contracts/myplan/languages.json")).unwrap();
        let codes: Vec<_> = shared["languages"].as_array().unwrap().iter().map(|l| l["code"].as_str().unwrap()).collect();
        assert_eq!(codes, super::SONG_LANGUAGES);
    }
}
