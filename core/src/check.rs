//! The pre-service check (Plan, "Check playlist"). The playlist plays through a copy of the show
//! the way Next steps through it on Sunday (each item in its arrangement, disabled slides skipped,
//! looks, backgrounds and props as they would be on air), and every slide is measured by a renderer
//! of the check's own on a thread of its own, so the live outputs are never touched:
//! - lines that wrap on a themed screen (the Broadcast lower third), laid out as rendering does;
//! - text outside the 5 % graphics-safe area (EBU R 95), from the glyphs' ink;
//! - text under a prop on air that masks the LED wall (the church's VIGNETE props), from the text's
//!   coverage and the prop picture's alpha;
//! - contrast of the text's edge against what is drawn around it (the background video sampled
//!   across the clip, pictures, boxes, strokes and shadows), APCA Lc on the rendered frame;
//! - pictures and videos not on this computer, and fonts it does not have. Text in a missing font is
//!   not measured: another font breaks and places it differently;
//! - an imported deck's record (core::import): fonts its font check found missing, with the slides
//!   that use them, as FontMissing, and its pictures drawn by our renderer as DeckMayDiffer.

use crate::cue::{Command, Cue};
use crate::show::{self, Show};
use crate::slides::{self, Media};
use api::pb::{self, CheckKind};
use engine::model::{
    Action, DeckPictures, Element as ModelElement, Library, PlaylistItem, PlaylistNode,
    Presentation, Screen, Slide,
};
use renderer::{
    AlphaMode, Element, Fill, MediaId, Output, Renderer, Scene, SlideState, Transition,
};
use std::collections::{HashMap, HashSet};
use std::path::Path;
use std::sync::{Arc, Mutex, atomic::{AtomicBool, Ordering}};

/// APCA's floor for large or heavy text such as headlines, which lyric and scripture text on the
/// outputs is (APCA-W3 "Lc 45"; the UI's own targets are in docs/ui/design-system.md).
pub const MIN_LC: f32 = 45.0;
/// EBU R 95 graphics-safe area, on each side.
pub const SAFE: f32 = 0.05;
/// Frames measured per background video, spread over the clip.
const VIDEO_SAMPLES: usize = 4;
/// Around the glyphs, this far out (at half the screen's size) is what the text is read against.
const RING: usize = 2;
/// Share of a text's pixels under a mask that is reported (below it: an antialiased edge touching).
const MASKED: f32 = 1.0;

/// File information from readiness and decoder workers. No file I/O on the
/// frame thread. A missing file also has a version, distinct from an empty file.
pub(crate) type Stamp = Option<(Option<std::time::SystemTime>, u64)>;
pub(crate) type Files = HashMap<String, Stamp>;

pub(crate) fn stamp(path: &str) -> Stamp {
    let m = std::fs::metadata(path).ok().filter(|m| m.is_file())?;
    Some((m.modified().ok(), m.len()))
}

pub(crate) struct Source {
    path: String,
    version: Stamp,
}

impl Source {
    pub fn read(path: &str) -> Self {
        Self { path: path.to_owned(), version: stamp(path) }
    }

    pub fn changed(&self, files: &Files) -> bool {
        files.get(&self.path).is_some_and(|current| self.version != *current)
    }
}

/// Merge checks completed while on air. The compositor consumes them only
/// between cues, after clearing all layers. It never waits for a worker.
#[derive(Clone, Default)]
pub struct CheckedFiles(Arc<Mutex<Files>>);

impl CheckedFiles {
    pub(crate) fn publish(&self, files: Files) {
        if let Ok(mut checked) = self.0.lock() {
            if checked.is_empty() { *checked = files; } else { checked.extend(files); }
        }
    }

    pub(crate) fn take(&self) -> Option<Files> {
        let mut checked = self.0.try_lock().ok()?;
        (!checked.is_empty()).then(|| std::mem::take(&mut *checked))
    }
}

pub struct VisualTask {
    cancel: Arc<AtomicBool>,
    worker: std::thread::JoinHandle<()>,
    background: bool,
}

impl VisualTask {
    pub fn running(&self) -> bool {
        !self.worker.is_finished()
    }

    pub fn yield_to_show(&self) {
        if self.background {
            self.cancel.store(true, Ordering::Relaxed);
        }
    }

    pub fn stop(self) {
        self.cancel.store(true, Ordering::Relaxed);
        let _ = self.worker.join();
    }
}

pub fn deferred() -> pb::Error {
    api::library::error(pb::ErrorCode::CheckDeferred, "the slide check will run when the show is idle")
}

/// One offscreen renderer, owned by a worker. The show thread never waits for it.
pub fn spawn(
    lib: Library,
    docs: api::Library,
    request: pb::CheckPlaylist,
    show: &Show,
    system_fonts: bool,
    checked: CheckedFiles,
    reply: api::Reply,
) -> Option<VisualTask> {
    let cancel = Arc::new(AtomicBool::new(false));
    let stop = cancel.clone();
    let background = request.background;
    let auto = (*show.auto).clone();
    let fallback = show.stage_fallback.clone();
    let worker = std::thread::Builder::new()
        .name("check".into())
        .spawn(move || {
            crate::system::awaited_thread();
            let answer = {
                let cancelled = || stop.load(Ordering::Relaxed) || reply.is_closed();
                let result = (!cancelled()).then(|| {
                    let font = include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec();
                    let mut r = Renderer::for_slide_check(font, system_fonts);
                    run_with(&lib, &docs, &request.playlist_id, &mut r, auto, fallback, &cancelled)
                });
                match result {
                    Some(result) if !cancelled() => result.map(|(report, files)| {
                        checked.publish(files);
                        pb::response::Result::PlaylistCheck(report)
                    })
                        .map_err(|e| api::library::error(pb::ErrorCode::Rejected, e)),
                    _ => Err(deferred()),
                }
            };
            let _ = reply.send(answer);
        });
    match worker {
        Ok(worker) => Some(VisualTask { cancel, worker, background }),
        Err(e) => {
            eprintln!("check: {e}");
            None
        }
    }
}

pub fn run(
    lib: &Library,
    docs: &api::Library,
    playlist_id: &str,
    r: &mut Renderer,
) -> Result<pb::PlaylistCheck, String> {
    run_with(lib, docs, playlist_id, r, show::AutoRules::learn(lib), Some(String::new()), &|| false).map(|(report, _)| report)
}

fn run_with(
    lib: &Library,
    docs: &api::Library,
    playlist_id: &str,
    r: &mut Renderer,
    auto: show::AutoRules,
    fallback: Option<String>,
    cancelled: &dyn Fn() -> bool,
) -> Result<(pb::PlaylistCheck, Files), String> {
    inspect(docs, playlist_id, true, cancelled, |node, findings| {
        let mut c = Checker {
            r,
            media: Media::default(),
            findings,
            background: None,
            contrast: HashMap::new(),
            masks: HashMap::new(),
            outputs: HashMap::new(),
            next_id: 1,
            cancelled,
        };
        let slides = c.play(lib, docs, node, auto, fallback)?;
        Ok((slides, c.findings))
    })
}

/// One sleeping thread and at most one queued snapshot, even when a path is on a slow share.
pub fn queue_file_check(docs: api::Library, playlist_id: String, checked: CheckedFiles, reply: api::Reply) {
    type Job = (api::Library, String, CheckedFiles, api::Reply);
    use std::sync::{OnceLock, mpsc};
    static FILES: OnceLock<mpsc::SyncSender<Job>> = OnceLock::new();
    let worker = FILES.get_or_init(|| {
        let (tx, rx) = mpsc::sync_channel::<Job>(1);
        let spawned = std::thread::Builder::new()
            .name("check-files".into())
            .spawn(move || {
                crate::system::awaited_thread();
                while let Ok((docs, id, checked, reply)) = rx.recv() {
                    if reply.is_closed() {
                        continue;
                    }
                    let result = inspect(&docs, &id, false, &|| reply.is_closed(), |_, findings| Ok((0, findings)));
                    let _ = reply.send(
                        result.map(|(report, files)| {
                            checked.publish(files);
                            pb::response::Result::PlaylistCheck(report)
                        })
                            .map_err(|e| api::library::error(pb::ErrorCode::Rejected, e)),
                    );
                }
            });
        if let Err(e) = spawned {
            eprintln!("check-files: {e}");
        }
        tx
    });
    if let Err(mpsc::TrySendError::Full((_, _, _, reply)) | mpsc::TrySendError::Disconnected((_, _, _, reply))) =
        worker.try_send((docs, playlist_id, checked, reply))
    {
        let _ = reply.send(Err(api::library::error(
            pb::ErrorCode::CoreUnavailable, "the file check is busy",
        )));
    }
}

fn inspect(
    docs: &api::Library,
    playlist_id: &str,
    include_deck: bool,
    cancelled: &dyn Fn() -> bool,
    measure: impl FnOnce(&PlaylistNode, Findings) -> Result<(u32, Findings), String>,
) -> Result<(pb::PlaylistCheck, Files), String> {
    let started = std::time::Instant::now();
    // a rundown plays as the list of its items across segments, as the cue engine walks it
    let rundown = docs.rundown_items(playlist_id).map(|items| PlaylistNode {
        id: playlist_id.into(),
        items: items.into_iter().map(|i| i.kind).collect(),
        ..Default::default()
    });
    let node = rundown
        .as_ref()
        .or_else(|| find(docs.playlists(), playlist_id))
        .ok_or_else(|| format!("no rundown {playlist_id}"))?;
    let mut issues = Findings::default();
    issues.missing_media(docs, node, include_deck, cancelled);
    if cancelled() {
        return Err("slide check stopped".into());
    }
    let (slides, issues) = measure(node, issues)?;
    let mut findings = issues.items;
    findings.sort_by_key(|f| (f.item, f.slide, f.kind));
    Ok((pb::PlaylistCheck {
        playlist_id: playlist_id.into(),
        revision: docs
            .rundown(playlist_id)
            .map_or_else(|| docs.playlist_revision(playlist_id), |e| e.revision),
        findings,
        slides,
        milliseconds: started.elapsed().as_millis() as u32,
    }, issues.files))
}

fn find<'a>(nodes: &'a [PlaylistNode], id: &str) -> Option<&'a PlaylistNode> {
    nodes.iter().find_map(|n| {
        if n.id == id {
            Some(n)
        } else {
            find(&n.children, id)
        }
    })
}

/// A slide as the first audience screen without a theme shows it, at half its size: the slide, its
/// text elements in a font this computer has, and each one's coverage.
struct Audience {
    w: u32,
    h: u32,
    slide: renderer::Slide,
    coverage: Vec<Vec<f32>>,
}

struct Checker<'r> {
    r: &'r mut Renderer,
    media: Media,
    findings: Findings,
    /// The last sampled background. Release its pictures when the next background is sampled.
    background: Option<(String, Vec<(f64, MediaId)>)>,
    contrast: HashMap<(u32, String, String, Option<String>), Option<(f32, f64)>>,
    masks: HashMap<String, Option<image::RgbaImage>>,
    outputs: HashMap<(u32, u32), Output>,
    next_id: u64,
    cancelled: &'r dyn Fn() -> bool,
}

#[derive(Default)]
struct Findings {
    items: Vec<pb::CheckFinding>,
    seen: HashSet<String>,
    files: Files,
    media: HashMap<(String, u32, Option<u32>, Probe), Option<CheckKind>>,
}

#[derive(Clone, Copy, Eq, Hash, PartialEq)]
enum Probe {
    File,
    // The slide renderer decodes the pictures and tells us which ones failed.
    Slide,
    Audio,
    Full,
}

impl Findings {
    /// Adds a finding once per `key`.
    fn add(&mut self, key: String, mut f: pb::CheckFinding) {
        if f.kind == CheckKind::CameraSilent as i32 { f.text = crate::cameras::name(&f.text).unwrap_or_default(); }
        if self.seen.insert(key) {
            self.items.push(f);
        }
    }

    /// An imported deck's record: its pictures drawn by our renderer (they may differ from the
    /// speaker's slides) and the fonts its font check found missing, with the slides that use them.
    fn deck(&mut self, item: u32, id: &str, p: &Presentation, order: &[(usize, usize)]) {
        let Some(d) = &p.deck else { return };
        // A card may contain just a few pages, reordered or starting mid-build.
        // PPTX reports physical page numbers, Canva reports captured steps.
        let mut start = 1;
        let starts: Vec<_> = p.groups.iter().map(|g| {
            let first = start;
            start += g.slides.len() as u32;
            first
        }).collect();
        let mut on_card = HashMap::new();
        for (index, &(g, s)) in order.iter().enumerate() {
            let slide = &p.groups[g].slides[s];
            if !slide.enabled { continue; }
            let page = crate::import::pptx_page(slide).unwrap_or(starts[g] + s as u32);
            on_card.entry(page).or_insert((index as u32, slide.id.as_str()));
        }
        if on_card.is_empty() { return; }
        let locate = |pages: &mut Vec<u32>| {
            pages.retain(|n| on_card.contains_key(n));
            pages.iter().filter_map(|n| on_card.get(n)).min_by_key(|(i, _)| *i).copied().unwrap_or_default()
        };
        if matches!(d.pictures, DeckPictures::Renderer | DeckPictures::Canva) {
            let mut pages = d.review_pages.clone();
            pages.extend(&d.overflow_pages);
            pages.sort_unstable();
            pages.dedup();
            let (slide, slide_id) = locate(&mut pages);
            // All locally rendered PowerPoint pictures can differ from the original.
            if d.pictures == DeckPictures::Renderer || !pages.is_empty() {
                self.add(format!("deck {item}"), pb::CheckFinding {
                    kind: CheckKind::DeckMayDiffer as i32,
                    slide_id: slide_id.to_owned(),
                    slide,
                    slides: pages,
                    item,
                    presentation_id: id.to_owned(),
                    text: d.file.clone(),
                    ..Default::default()
                });
            }
        }
        for f in &d.missing_fonts {
            let mut pages = f.slides.clone();
            let (slide, slide_id) = locate(&mut pages);
            if pages.is_empty() && !f.slides.is_empty() { continue; }
            self.add(
                format!("font {item} {}", f.family),
                pb::CheckFinding {
                    kind: CheckKind::FontMissing as i32,
                    item,
                    presentation_id: id.to_owned(),
                    slide_id: slide_id.to_owned(),
                    slide,
                    text: f.family.clone(),
                    slides: pages,
                    ..Default::default()
                },
            );
        }
    }

    /// Per check, probe a clip once across cards, layouts and screens. Do not
    /// cache between checks: an operator can replace a damaged file in place.
    fn media_problem(
        &mut self, path: &str, playback: Option<engine::model::MediaPlayback>, probe: Probe,
    ) -> Option<CheckKind> {
        if path.starts_with(background::PATH) { return None; }
        if crate::cameras::is_camera(path) {
            let key = (path.to_owned(), 0, None, probe);
            return *self.media.entry(key).or_insert_with(|| {
                let wait = std::time::Duration::from_secs(5);
                let there = if probe == Probe::File { crate::cameras::name(path).is_some() } else { crate::cameras::answers(path, wait, &|| false) };
                (!there).then_some(CheckKind::CameraSilent)
            });
        }
        let p = playback.unwrap_or_default();
        let key = (path.to_owned(), p.start_ms, p.end_ms, probe);
        *self.media.entry(key).or_insert_with(|| {
            let file = Path::new(path);
            if self.files.entry(path.to_owned()).or_insert_with(|| stamp(path)).is_none() {
                return Some(CheckKind::MediaMissing);
            }
            if probe == Probe::File { return None; }
            if probe == Probe::Audio || engine::model::is_soundtrack(path) {
                return crate::sound::probe(file).is_err().then_some(CheckKind::MediaDecode);
            }
            if crate::videos::is_video(path) {
                let clip = renderer::video::Clip { start_ms: p.start_ms, end_ms: p.end_ms, looping: false };
                return match renderer::video::poster(file, false, clip) {
                    Ok(poster) if poster.has_audio_track && probe == Probe::Full
                        && crate::sound::probe(file).is_err() => Some(CheckKind::MediaDecode),
                    Ok(_) => None,
                    Err(message) if message == renderer::video::RANGE_ERROR => Some(CheckKind::MediaRange),
                    Err(_) => Some(CheckKind::MediaDecode),
                };
            }
            (probe == Probe::Full && slides::picture(file).is_err()).then_some(CheckKind::MediaDecode)
        })
    }

    fn missing_media(
        &mut self, docs: &api::Library, node: &PlaylistNode, include_deck: bool, cancelled: &dyn Fn() -> bool,
    ) {
        let probe = if include_deck { Probe::Full } else { Probe::File };
        let slide_probe = if include_deck { Probe::Slide } else { Probe::File };
        if let Some(entry) = docs.rundown(&node.id) {
            let mut item = 0;
            for segment in docs.rundown_pb(entry).segments {
                if cancelled() { return; }
                if let Some(media) = segment.media.as_ref().filter(|_| !segment.items.is_empty()) {
                    if media.countdown.as_ref().is_some_and(|c| c.follow_service_start && c.target_minute.is_none()) {
                        self.add(format!("schedule {}", segment.id), pb::CheckFinding {
                            kind: CheckKind::CountdownStart as i32, item, segment_id: segment.id.clone(),
                            ..Default::default()
                        });
                    }
                    let (mut here, mut failed, mut links, mut coming) = (0, 0, 0, None);
                    for url in media.music_tracks.iter().filter(|u| engine::model::is_music_link(u)) {
                        links += 1;
                        match crate::music::ask(url, crate::music::Priority::Later) {
                            crate::music::Song::Ready(_) => here += 1,
                            crate::music::Song::Coming => { coming.get_or_insert(url); }
                            crate::music::Song::Failed(_) => {
                                failed += 1;
                                self.add(format!("music {} {url}", segment.id), pb::CheckFinding {
                                    kind: CheckKind::MusicFailed as i32, item, segment_id: segment.id.clone(),
                                    text: media.music_titles.get(url).cloned().unwrap_or_else(|| url.clone()),
                                    ..Default::default()
                                });
                            }
                        }
                    }
                    if here + failed < links {
                        self.add(format!("music {}", segment.id), pb::CheckFinding {
                            kind: CheckKind::MusicDownloading as i32, item, segment_id: segment.id.clone(),
                            text: coming.cloned().unwrap_or_default(), value: here as f32, limit: links as f32, ..Default::default()
                        });
                    }
                    for path in media.music_tracks.iter().chain([&media.background_path]).chain(media.logo.as_ref().map(|l| &l.path)) {
                        if cancelled() { return; }
                        if !path.is_empty() && !engine::model::is_music_link(path) && let Some(kind) = self.media_problem(path, None, probe) {
                            self.add(format!("segment {} {path}", segment.id), pb::CheckFinding {
                                kind: kind as i32, item, segment_id: segment.id.clone(), text: path.clone(),
                                ..Default::default()
                            });
                        }
                    }
                }
                item += segment.items.len() as u32;
            }
        }
        for (i, it) in node.items.iter().enumerate() {
            if cancelled() {
                return;
            }
            let item = i as u32;
            let display = match it {
                PlaylistItem::Presentation { display_override, .. } | PlaylistItem::Media { display_override, .. } => display_override.as_deref(),
                _ => None,
            };
            if let Some(d) = display {
                for (screen, path) in display_files(d, &docs.screens) {
                    if cancelled() { return; }
                    if let Some(kind) = self.media_problem(path, None, probe) {
                        self.add(format!("media {item} {path}"), pb::CheckFinding {
                            kind: kind as i32, item, text: path.to_owned(), screen: screen.to_owned(), ..Default::default()
                        });
                    }
                }
            }
            match it {
                PlaylistItem::Media { path, playback, .. } => {
                    if let Some(kind) = self.media_problem(path, *playback, probe) {
                        self.add(format!("media {item} {path}"), pb::CheckFinding {
                            kind: kind as i32, item, text: path.clone(), ..Default::default()
                        });
                    }
                }
                PlaylistItem::Presentation {
                    presentation_id: Some(id),
                    arrangement,
                    group_order,
                    slide_range,
                    background_path,
                    ..
                } => {
                    let Some(e) = docs.presentation(id) else {
                        continue;
                    };
                    let p = &e.doc;
                    if p.lyrics_unchecked {
                        self.add(format!("lyrics {item}"), pb::CheckFinding {
                            kind: CheckKind::LyricsUnchecked as i32,
                            item, presentation_id: id.clone(), text: p.name.clone(), ..Default::default()
                        });
                    }
                    if let Some(path) = background_path
                        && let Some(kind) = self.media_problem(path, None, probe)
                    {
                        self.add(format!("media {item} {path}"), pb::CheckFinding {
                            kind: kind as i32,
                            item, presentation_id: id.clone(), text: path.clone(), ..Default::default()
                        });
                    }
                    let order = show::playing_range(p, arrangement.as_deref(), group_order, slide_range.as_ref());
                    if include_deck { self.deck(item, id, p, &order); }
                    let slide_probe = if include_deck && crate::cue::Cue::speaker_deck(p) {
                        Probe::Full
                    } else { slide_probe };
                    for (k, (g, s)) in order.into_iter().enumerate() {
                        let slide = &p.groups[g].slides[s];
                        if !slide.enabled {
                            continue;
                        }
                        // A PowerPoint sound can be in a video container.
                        // Google saves sounds as .mka. Use the role the
                        // player uses instead of guessing from the suffix.
                        let audio = if include_deck { Probe::Audio } else { Probe::File };
                        let layers = deck_images(slide);
                        let files = paths(slide).map(|path| (path, slide_probe))
                            .chain(slide.pptx_audio.iter().filter(|p| !p.is_empty()).map(|p| (p.as_str(), audio)))
                            .chain(layers.iter().filter_map(|p| p.to_str()).map(|p| (p, probe)));
                        for (path, check) in files {
                            if cancelled() { return; }
                            let Some(kind) = self.media_problem(path, None, check) else { continue };
                            self.add(
                                format!("media {item} {path}"),
                                pb::CheckFinding {
                                    kind: kind as i32,
                                    item,
                                    presentation_id: id.clone(),
                                    slide_id: slide.id.clone(),
                                    slide: k as u32,
                                    text: path.to_owned(),
                                    ..Default::default()
                                },
                            );
                        }
                    }
                }
                _ => {}
            }
        }
    }
}

impl Checker<'_> {
    fn add(&mut self, key: String, finding: pb::CheckFinding) {
        self.findings.add(key, finding);
    }

    /// Measure every enabled slide in rundown order, preserving the inherited
    /// look and background while crossing looping segments exactly once.
    fn play(
        &mut self,
        lib: &Library,
        docs: &api::Library,
        node: &PlaylistNode,
        auto: show::AutoRules,
        fallback: Option<String>,
    ) -> Result<u32, String> {
        let mut cue = Cue::new_with_auto(Arc::new(show::stage_part(lib)), docs.clone(), None, auto)
            .ok_or("no show")?;
        cue.show.stage_fallback = fallback;
        cue.apply(
            Command::SelectPlaylist {
                id: node.id.clone(),
            },
            0.0,
        )?;
        let mut measured = 0;
        let mut now = 1.;
        for index in 0..node.items.len() {
            if (self.cancelled)() { break; }
            // An unavailable card has a finding of its own. A background-only
            // cue updates the next card, without adding a slide to the count.
            let Ok(events) = cue.apply(Command::GoItem { index }, now) else { continue; };
            if !events.iter().any(|e| matches!(e, crate::cue::Event::SlideChanged { .. })) {
                continue;
            }
            loop {
                if (self.cancelled)() { return Ok(measured); }
                if measured == 20_000 { return Err("the rundown exceeds 20,000 slides".into()); }
                cue.show.settle();
                let slide = cue.show.index as u32;
                self.measure(lib, &cue.show, index as u32, slide);
                self.stage_links(lib, &cue.show, index as u32, slide);
                measured += 1;
                now += 1.;
                // Next at the last slide may wrap to an earlier card. Advance
                // to the next item by index instead of following a live loop.
                if cue.show.enabled_from(cue.show.index as isize + 1, 1).is_none() { break; }
                cue.apply(Command::Next, now)?;
            }
        }
        Ok(measured)
    }

    /// A stage layout on air that shows an output this computer does not have (the church's Full
    /// layout names a deleted one): it shows the main audience screen instead, or nothing. Once per
    /// layout, at the first slide that puts it on a stage screen.
    fn stage_links(&mut self, lib: &Library, show: &Show, item: u32, index: u32) {
        for (id, name) in show.stage_layouts() {
            let Some(layout) = show.find_stage_layout(name) else {
                continue;
            };
            let (parts, _, flags) = layout.for_screen(id);
            let mut missing = None;
            for (i, e) in parts.iter().enumerate() {
                if flags.hidden.contains(&(i as u32)) { continue; }
                if let engine::model::StageLink::OutputScreen { screen_id } = &e.link {
                    let source = show.stage_source(id, screen_id);
                    if source.is_none_or(|s| s.id != *screen_id) {
                        missing = Some(source.map_or(String::new(), |s| s.name.clone()));
                    }
                }
                if (self.cancelled)() { return; }
                if let Some(ModelElement::Image { path, .. }) = &e.element
                    && let Some(kind) = self.findings.media_problem(path, None, Probe::Full)
                {
                    self.add(format!("media {item} {path}"), pb::CheckFinding {
                        kind: kind as i32, item, slide: index, text: path.clone(),
                        screen: lib.screens.iter().find(|s| s.id == *id).map(|s| s.name.clone()).unwrap_or_default(),
                        ..Default::default()
                    });
                }
            }
            let Some(instead) = missing else { continue };
            let finding = pb::CheckFinding {
                kind: CheckKind::StageScreenMissing as i32,
                item,
                presentation_id: show.presentation.id.clone(),
                slide_id: show.current().map(|s| s.id.clone()).unwrap_or_default(),
                slide: index,
                screen: instead,
                text: name.clone(),
                ..Default::default()
            };
            self.add(format!("stage {name}"), finding);
        }
    }

    fn convert(&mut self, slide: &Slide, design: Option<&engine::model::ScreenDesign>, w: f32, h: f32) -> renderer::Slide {
        let id = self.next_id;
        self.next_id += 1;
        let (mut s, complete) = slides::render_for_screen(slide, id, w, h, &mut self.media, design);
        if !complete {
            self.media.finish(self.r); // pictures decode on worker threads; a measure waits for them
            s = slides::render_for_screen(slide, id, w, h, &mut self.media, design).0;
        }
        slides::minimum_text(&mut s, design);
        s
    }

    fn measure(&mut self, lib: &Library, show: &Show, item: u32, index: u32) {
        let Some((slide, _)) = show.audience_view().0 else {
            return;
        };
        let pid = show.presentation.id.clone();
        let finding = |kind: CheckKind, screen: &Screen, text: String, value: f32, limit: f32| {
            pb::CheckFinding {
                kind: kind as i32,
                item,
                presentation_id: pid.clone(),
                segment_id: String::new(),
                slide_id: slide.id.clone(),
                slide: index,
                screen: screen.name.clone(),
                text,
                value,
                limit,
                at: 0.0,
                slides: Vec::new(),
            }
        };
        let picture = show::picture_slide(slide);
        for screen in lib
            .screens
            .iter()
            .filter(|s| !s.stage && s.output != "none" && s.width >= 16 && s.height >= 16)
        {
            let look = show
                .look
                .as_deref()
                .and_then(|l| l.screens.iter().find(|x| x.screen_id == screen.id));
            let (path, color) = show.screen_background(screen);
            if (self.cancelled)() { return; }
            if let Some(path) = path
                && let Some(kind) = self.findings.media_problem(path, None, Probe::Full)
            {
                self.add(format!("media {item} {path}"), finding(kind, screen, path.to_owned(), 0.0, 0.0));
            }
            if look.is_some_and(|l| !l.foreground) { continue; }
            let Some((slide, _)) = show.audience_for(screen).0 else { continue; };
            let design = look.and_then(|l| l.design.as_ref());
            let template = look.filter(|_| !picture).and_then(|l| l.template.as_ref());
            let themed = if picture {
                let Some((art, hidden)) = design.and_then(|d| d.picture_overlay.as_deref().map(|a| (a, &d.picture_layers.hidden))) else { continue; };
                let mut art = art.clone();
                let mut n = 0;
                art.elements.retain(|_| { n += 1; !hidden.contains(&n) });
                Some(art)
            } else {
                template.map(|t| show::themed_visible(slide, t, design.map_or(&[][..], |d| d.layers.hidden.as_slice())))
            };
            let visible = themed.as_ref().unwrap_or(slide);
            let converted = self.convert(visible, design, screen.width as f32, screen.height as f32);
            for path in paths(visible) {
                if (self.cancelled)() { return; }
                let problem = self.findings.media_problem(path, None, Probe::Slide)
                    .or_else(|| self.media.missing(path).then_some(CheckKind::MediaDecode));
                if let Some(kind) = problem {
                    let mut f = finding(kind, screen, path.to_owned(), 0.0, 0.0);
                    if themed.is_some() { f.slide_id.clear(); }
                    self.add(format!("media {item} {path}"), f);
                }
            }
            for e in &converted.elements {
                let (Element::Text { text, font, max_size, style, .. }, Some(m)) = (e, self.r.measure_text(e))
                else {
                    continue;
                };
                if !m.font_found {
                    let family = font.split(',').next().unwrap_or_default().trim().to_owned();
                    self.add(
                        format!("font {item} {family}"),
                        finding(CheckKind::FontMissing, screen, family, 0.0, 0.0),
                    );
                    continue;
                }
                let key = format!("{item} {index} {}", screen.id);
                let minimum = if style.min_scale > 0. { style.min_scale } else { 0.85 };
                if !m.fits_box && style.min_scale > 0. {
                    let line = text.lines().next().unwrap_or_default().to_owned();
                    self.add(format!("floor {key}"), finding(
                        CheckKind::TextFloor, screen, line, (minimum * 100.).round(), 0.,
                    ));
                } else if template.is_some() && let Some(line) = unexpected_wrap(slide, text, *max_size * minimum, &m) {
                    let authored = text.lines().filter(|l| !l.trim().is_empty()).count() as f32;
                    let f = finding(
                        CheckKind::LowerThirdWrap,
                        screen,
                        line.to_owned(),
                        m.lines as f32,
                        authored,
                    );
                    self.add(format!("wrap {key}"), f);
                }
                if let Some(out) = m
                    .ink
                    .map(|ink| outside_safe(ink, screen.width as f32, screen.height as f32, design))
                    .filter(|o| *o >= 1.0)
                {
                    let line = text
                        .lines()
                        .find(|l| !l.trim().is_empty())
                        .unwrap_or_default()
                        .to_owned();
                    self.add(
                        format!("safe {key}"),
                        finding(CheckKind::OutsideSafeArea, screen, line, out.round(), 0.0),
                    );
                }
            }
            // No contrast claim about a transparent key over an unknown camera
            // feed, or a caption on moving footage. Geometry is checked above.
            if picture || screen.alpha && path.is_none() && color.is_none() { continue; }
            // the theme's box or glass is drawn as on the screen, at the half size the check measures
            let band = look.filter(|_| template.is_some())
                .map(|l| (l.band, (screen.height / 2) as f32 / slide.size[1].max(1.0), slide.lyric_languages.is_some()));
            let Some(a) = self.audience(visible, screen, design, band) else { continue; };
            let key = (item, slide.id.clone(), screen.id.clone(), path.map(str::to_owned));
            let lc = match self.contrast.get(&key) {
                Some(lc) => *lc,
                None => {
                    let backdrop = show::backdrop_for(show.look.as_deref(), screen, path.is_some())
                        .map(|kind| (kind, show::scrim_color(show.look.as_deref(), screen)));
                    let lc = self.contrast(&a, path, path.and_then(|p| show.recipe(p)), color, backdrop);
                    self.contrast.insert(key, lc);
                    lc
                }
            };
            if let Some((lc, at)) = lc.filter(|(lc, _)| *lc < MIN_LC) {
                let f = pb::CheckFinding {
                    at,
                    ..finding(
                        CheckKind::LowContrast,
                        screen,
                        path.unwrap_or_default().to_owned(),
                        lc.round(),
                        MIN_LC,
                    )
                };
                self.add(format!("contrast {item} {index} {}", screen.id), f);
            }
            if look.is_some_and(|l| l.props) {
                for prop in show.props.clone() {
                    if let Some(hidden) = self.masked(&a, &prop, item, index).filter(|h| *h >= MASKED) {
                        let f = finding(
                            CheckKind::UnderLedMask,
                            screen,
                            prop.name.clone(),
                            hidden.round(),
                            0.0,
                        );
                        self.add(format!("mask {item} {index} {}", prop.name), f);
                    }
                }
            }
        }
    }

    fn audience(&mut self, slide: &Slide, screen: &Screen, design: Option<&engine::model::ScreenDesign>,
                band: Option<(engine::model::Band, f32, bool)>) -> Option<Audience> {
        let (w, h) = (screen.width / 2, screen.height / 2);
        let mut converted = self.convert(slide, design, w as f32, h as f32);
        let texts: Vec<Element> = converted
            .elements
            .iter()
            .filter(|e| {
                self.r
                    .measure_text(e)
                    .is_some_and(|m| m.font_found && m.ink.is_some())
            })
            .cloned()
            .collect();
        let coverage: Vec<Vec<f32>> = texts
            .iter()
            .take_while(|_| !(self.cancelled)())
            .map(|e| {
                self.r.text_reference(
                    &renderer::Slide {
                        id: 0,
                        elements: vec![e.clone()],
                    },
                    w,
                    h,
                )
            })
            .collect();
        // the edges are measured from the text alone, then over its box or glass
        if let Some((band, scale, lyric)) = band {
            show::style_band(&mut converted, band, scale, lyric);
        }
        (!coverage.is_empty()).then_some(Audience { w, h, slide: converted, coverage })
    }

    /// The lowest contrast of any text element's edge over the frames of `background` (black when
    /// none is shown), with the time into the video where it is lowest. None when the background
    /// cannot be read (reported as missing) or nothing was measurable.
    fn contrast(&mut self, a: &Audience, background: Option<&str>, recipe: Option<&background::Recipe>, color: Option<[f32; 4]>,
                backdrop: Option<(renderer::Backdrop, [f32; 4])>) -> Option<(f32, f64)> {
        let frames: Vec<(f64, Option<MediaId>)> = match background {
            None => vec![(0.0, None)],
            Some(path) => self
                .background(path, recipe, a.w, a.h)
                .into_iter()
                .map(|(t, m)| (t, Some(m)))
                .collect(),
        };
        let mut out = self
            .outputs
            .remove(&(a.w, a.h))
            .unwrap_or_else(|| self.r.output(a.w, a.h));
        let mut worst: Option<(f32, f64)> = None;
        for (t, media) in frames {
            if (self.cancelled)() {
                break;
            }
            let scene = Scene {
                background: Some(media.map_or(Fill::Color(color.map(slides::linear).unwrap_or([0.0, 0.0, 0.0, 1.0])), Fill::Media)),
                slide_media: &[],
                slide: SlideState {
                    current: Some(&a.slide),
                    previous: None,
                    progress: 1.0,
                    transition: Transition::Cut,
                },
                props: None,
                message: None,
                backdrop: backdrop.map(|(kind, color)| renderer::TextBackdrop {
                    kind, current: Some(&a.slide), previous: None, progress: 1.0, color,
                }),
                column: &[],
            };
            self.r.render(&mut out, &scene);
            let px = self.r.read_rgba(&out, AlphaMode::Opaque);
            for cov in &a.coverage {
                if let Some(lc) = edge_lc(&px, cov, a.w as usize, a.h as usize)
                    && worst.is_none_or(|(w, _)| lc < w)
                {
                    worst = Some((lc, t));
                }
            }
        }
        self.outputs.insert((a.w, a.h), out);
        worst
    }

    fn background(&mut self, path: &str, recipe: Option<&background::Recipe>, w: u32, h: u32) -> Vec<(f64, MediaId)> {
        if let Some((key, frames)) = &self.background
            && key == path
        {
            return frames.clone();
        }
        if let Some((_, frames)) = self.background.take() {
            for (_, image) in frames {
                self.r.unload(image);
            }
        }
        let file = Path::new(path);
        let frames = if path.starts_with(background::PATH) {
            recipe.map(|recipe| {
                let id = self.r.add_made(Arc::new(recipe.clone()));
                self.r.finish_made(id);
                vec![(0., id)]
            }).unwrap_or_default()
        } else if !file.exists() {
            Vec::new() // listed as missing; what shows instead is not this check's to guess
        } else if crate::videos::is_video(path) {
            match video_frames(file, VIDEO_SAMPLES, w, h, self.cancelled) {
                Ok(f) => f
                    .into_iter()
                    .map(|(t, rgba)| (t, self.r.upload_image(w, h, &rgba)))
                    .collect(),
                Err(e) => {
                    eprintln!("check: {path}: {e}");
                    Vec::new()
                }
            }
        } else {
            self.r
                .load_image(file)
                .map(|m| vec![(0.0, m)])
                .unwrap_or_default()
        };
        self.background = Some((path.into(), frames.clone()));
        frames
    }

    /// Percent of the text's pixels under the prop's opaque pixels; None when it has no picture
    /// this computer can read (then it is listed as missing).
    fn masked(&mut self, a: &Audience, prop: &Presentation, item: u32, index: u32) -> Option<f32> {
        let (w, h) = (a.w as usize, a.h as usize);
        let mut hidden = vec![false; w * h];
        for s in prop.slides_in_order() {
            let (sx, sy) = (w as f32 / s.size[0].max(1.0), h as f32 / s.size[1].max(1.0));
            for e in &s.elements {
                let ModelElement::Image { rect, path, .. } = e else {
                    continue;
                };
                if !self.masks.contains_key(path) {
                    let file = Path::new(path);
                    let img = slides::picture(file).ok().map(|(i, _)| i.into_rgba8());
                    if img.is_none() {
                        let kind = if file.is_file() { CheckKind::MediaDecode } else { CheckKind::MediaMissing };
                        let f = pb::CheckFinding {
                            kind: kind as i32,
                            item,
                            slide: index,
                            text: path.clone(),
                            ..Default::default()
                        };
                        self.add(format!("media {item} {path}"), f);
                    }
                    self.masks.insert(path.clone(), img);
                }
                let Some(img) = &self.masks[path] else {
                    continue;
                };
                let [x0, y0, rw, rh] = [rect[0] * sx, rect[1] * sy, rect[2] * sx, rect[3] * sy];
                for y in 0..h {
                    for x in 0..w {
                        let (u, v) = ((x as f32 + 0.5 - x0) / rw, (y as f32 + 0.5 - y0) / rh);
                        if (0.0..1.0).contains(&u) && (0.0..1.0).contains(&v) {
                            let p = img.get_pixel(
                                (u * img.width() as f32) as u32,
                                (v * img.height() as f32) as u32,
                            );
                            hidden[y * w + x] |= p[3] >= 128;
                        }
                    }
                }
            }
        }
        let (mut text, mut under) = (0usize, 0usize);
        for cov in &a.coverage {
            for (i, c) in cov.iter().enumerate() {
                if *c >= 0.5 {
                    text += 1;
                    under += usize::from(hidden[i]);
                }
            }
        }
        (text > 0).then(|| 100.0 * under as f32 / text as f32)
    }
}

/// Files added in the output editor also belong to the quick file check.
/// Skip disabled layers and screens for which no output is configured.
fn display_files<'a>(preset: &'a engine::model::CardDisplay, screens: &'a [pb::ScreenInfo]) -> Vec<(&'a str, &'a str)> {
    let mut files = Vec::new();
    for screen in screens {
        let name = screen.name.as_str();
        if screen.stage {
            if let Some(layout) = &preset.stage {
                let (parts, _, flags) = layout.for_screen(&screen.id);
                for (i,e) in parts.iter().enumerate() {
                    if !flags.hidden.contains(&(i as u32))
                        && let Some(ModelElement::Image {path, ..}) = &e.element {
                        files.push((name, path.as_str()));
                    }
                }
            }
            continue;
        }
        let Some(row) = preset.look.screens.iter().find(|r| r.screen_id == screen.id) else { continue; };
        let design = row.design.as_ref();
        if row.background && let Some(path) = design.and_then(|d| d.background_path.as_deref()) {
            files.push((name, path));
        }
        if !row.foreground { continue; }
        for (source, flags, start) in [
            (row.template.as_ref(), design.map(|d| &d.layers), 0),
            (design.and_then(|d| d.picture_overlay.as_deref()), design.map(|d| &d.picture_layers), 1)
        ] {
            if let Some(source) = source {
                for (i, e) in source.elements.iter().enumerate() {
                    if flags.is_some_and(|f| f.hidden.contains(&(i as u32 + start))) { continue; }
                    if let ModelElement::Image {path,..} = e { files.push((name, path.as_str())); }
                }
            }
        }
    }
    files
}

/// Additional images the player uses for builds, moving objects, embedded
/// video and transparent output. The settled thumbnail can still be intact.
fn deck_images(slide: &Slide) -> Vec<std::path::PathBuf> {
    use crate::import::{artwork, phase_path, pptx_page};
    let mut images = Vec::new();
    let Some(ModelElement::Image { path, .. }) = slide.elements.first() else { return images };
    if path.is_empty() || pptx_page(slide).is_none() { return images; }
    let base = Path::new(path);
    if slide.pptx_track.len() >= 2 {
        images.push(base.with_extension("body.png"));
        images.push(base.with_extension("object.png"));
        if slide.pptx_alpha { images.push(base.with_extension("key.body.png")); }
    }
    let video = slide.elements.iter().any(|e| matches!(e, ModelElement::Video { .. }));
    let layers = |images: &mut Vec<_>, file: &Path| {
        if video { images.push(artwork(file, false, true)); }
        if slide.pptx_alpha {
            images.push(artwork(file, true, false));
            if video { images.push(artwork(file, true, true)); }
        }
    };
    layers(&mut images, base);
    if (2..=13).contains(&slide.pptx_phases.len()) {
        for i in 0..slide.pptx_phases.len() - 1 {
            let file = phase_path(base, i);
            layers(&mut images, &file);
            images.push(file);
        }
    }
    images
}

/// Files a slide draws or plays: pictures, videos and media actions.
fn paths(s: &Slide) -> impl Iterator<Item = &str> {
    let elements = s.elements.iter().filter_map(|e| match e {
        ModelElement::Image { path, .. } | ModelElement::Video { path, .. } => Some(path.as_str()),
        _ => None,
    });
    let actions = s.actions.iter().filter_map(|a| match a {
        Action::Media { path, .. } => Some(path.as_str()),
        _ => None,
    });
    elements.chain(actions).filter(|p| !p.is_empty())
}

/// Lyrics have authored line breaks. Scripture flows within the box, provided
/// it still passes the editor's fit check. A one-slot template can append the
/// reference to the paragraph, and the reference should still stay together.
fn unexpected_wrap<'a>(
    slide: &Slide,
    text: &str,
    minimum: f32,
    measure: &'a renderer::TextMeasure,
) -> Option<&'a str> {
    let first = measure.wrapped.first()?.as_str();
    if !measure.fits_box || measure.size < minimum {
        return Some(first);
    }
    let Some(verse) = slide.elements.iter().find_map(|e| match e {
        ModelElement::Text(t) if t.name == engine::bible::VERSE_BOX => Some(t.text.as_str()),
        _ => None,
    }) else { return Some(first); };
    let is_body = |body: &str| text == body || text.strip_prefix(body).is_some_and(|s| s.starts_with('\n'));
    let caps;
    let body = if is_body(verse) {
        verse
    } else {
        caps = verse.to_uppercase();
        if !is_body(&caps) { return Some(first); }
        &caps
    };
    measure.wrapped.iter().map(String::as_str)
        .find(|line| !body.split('\n').any(|part| part == *line))
}

/// How far ink at `ink` (x, y, w, h) reaches past the graphics-safe area of a `w` x `h` screen.
pub(crate) fn outside_safe(
    [x, y, iw, ih]: [f32; 4], w: f32, h: f32, design: Option<&engine::model::ScreenDesign>,
) -> f32 {
    let [left, top, right, bottom] = design.and_then(|d| d.safe_margins).unwrap_or([SAFE; 4]);
    (w * left - x)
        .max(h * top - y)
        .max(x + iw - w * (1. - right))
        .max(y + ih - h * (1. - bottom))
        .max(0.)
}

/// APCA Lc of the tenth of a text's edge with the least contrast: the text's colour as drawn (inside
/// its glyphs) against each pixel within RING of its outline (background, box, stroke or shadow).
fn edge_lc(px: &[u8], cov: &[f32], w: usize, h: usize) -> Option<f32> {
    let (mut sum, mut n) = ([0.0f64; 3], 0usize);
    for (i, _) in cov.iter().enumerate().filter(|(_, c)| **c >= 0.98) {
        for k in 0..3 {
            sum[k] += px[i * 4 + k] as f64;
        }
        n += 1;
    }
    if n < 16 {
        return None; // too thin to say
    }
    let fill = sum.map(|s| s / n as f64);
    let inside: Vec<bool> = cov.iter().map(|c| *c >= 0.5).collect();
    let near = dilate(&inside, w, h, RING);
    let mut lc: Vec<f32> = (0..w * h)
        .filter(|&i| near[i] && cov[i] < 0.05)
        .map(|i| apca(fill, [px[i * 4], px[i * 4 + 1], px[i * 4 + 2]]).abs() as f32)
        .collect();
    if lc.len() < 16 {
        return None;
    }
    let k = lc.len() / 10;
    Some(*lc.select_nth_unstable_by(k, f32::total_cmp).1)
}

/// `m` grown by `r` pixels in every direction (a square).
fn dilate(m: &[bool], w: usize, h: usize, r: usize) -> Vec<bool> {
    let mut rows = vec![false; m.len()];
    for y in 0..h {
        for x in (0..w).filter(|x| m[y * w + x]) {
            rows[y * w + x.saturating_sub(r)..=y * w + (x + r).min(w - 1)].fill(true);
        }
    }
    let mut out = vec![false; m.len()];
    for y in 0..h {
        for x in (0..w).filter(|x| rows[y * w + x]) {
            for yy in y.saturating_sub(r)..=(y + r).min(h - 1) {
                out[yy * w + x] = true;
            }
        }
    }
    out
}

/// APCA-W3 0.0.98G-4g Lc of `text` on `bg` (sRGB), as docs/ui/tools/colormath.mjs computes it.
pub fn apca(text: [f64; 3], bg: [u8; 3]) -> f64 {
    let y = |c: [f64; 3]| {
        0.2126729 * (c[0] / 255.0).powf(2.4)
            + 0.7151522 * (c[1] / 255.0).powf(2.4)
            + 0.072175 * (c[2] / 255.0).powf(2.4)
    };
    let clamp = |y: f64| {
        if y > 0.022 {
            y
        } else {
            y + (0.022 - y).powf(1.414)
        }
    };
    let (yt, yb) = (clamp(y(text)), clamp(y(bg.map(f64::from))));
    if (yb - yt).abs() < 0.0005 {
        return 0.0;
    }
    let out = if yb > yt {
        let s = (yb.powf(0.56) - yt.powf(0.57)) * 1.14;
        if s < 0.1 { 0.0 } else { s - 0.027 }
    } else {
        let s = (yb.powf(0.65) - yt.powf(0.62)) * 1.14;
        if s > -0.1 { 0.0 } else { s + 0.027 }
    };
    out * 100.0
}

/// `samples` frames spread over the clip (at the middle of equal parts), scaled to `w` x `h` RGBA,
/// with their time in seconds.
fn video_frames(
    path: &Path,
    samples: usize,
    w: u32,
    h: u32,
    cancelled: &dyn Fn() -> bool,
) -> Result<Vec<(f64, Vec<u8>)>, String> {
    use ffmpeg_next as ff;
    let e = |what: &'static str| move |err: ff::Error| format!("{what}: {err}");
    ff::init().map_err(e("init"))?;
    let mut input = ff::format::input(path).map_err(e("open"))?;
    let stream = input
        .streams()
        .best(ff::media::Type::Video)
        .ok_or("no video stream")?;
    let index = stream.index();
    let tb = f64::from(stream.time_base());
    let duration = if stream.duration() > 0 {
        stream.duration() as f64 * tb
    } else {
        input.duration().max(0) as f64 / 1e6 // AV_TIME_BASE
    };
    let mut decoder = ff::codec::context::Context::from_parameters(stream.parameters())
        .map_err(e("codec"))?
        .decoder()
        .video()
        .map_err(e("decoder"))?;
    let mut scaler = ff::software::scaling::Context::get(
        decoder.format(),
        decoder.width(),
        decoder.height(),
        ff::format::Pixel::RGBA,
        w,
        h,
        ff::software::scaling::Flags::BILINEAR,
    )
    .map_err(e("scaler"))?;
    let mut out = Vec::new();
    for k in 0..samples {
        if cancelled() {
            return Ok(out);
        }
        let t = duration * (k as f64 + 0.5) / samples as f64;
        let ts = (t * 1e6) as i64; // AV_TIME_BASE
        input.seek(ts, ..ts).map_err(e("seek"))?; // the key frame at or before t
        decoder.flush();
        let mut frame = ff::frame::Video::empty();
        let mut got = None;
        'read: for (s, packet) in input.packets() {
            if cancelled() {
                return Ok(out);
            }
            if s.index() != index || decoder.send_packet(&packet).is_err() {
                continue;
            }
            while decoder.receive_frame(&mut frame).is_ok() {
                let at = frame.timestamp().unwrap_or(0) as f64 * tb;
                if at + 0.001 >= t {
                    got = Some(at);
                    break 'read;
                }
            }
        }
        let Some(at) = got else { continue };
        let mut rgba = ff::frame::Video::empty();
        scaler.run(&frame, &mut rgba).map_err(e("scale"))?;
        let (stride, row) = (rgba.stride(0), w as usize * 4);
        let data = rgba.data(0);
        out.push((
            at,
            (0..h as usize)
                .flat_map(|y| &data[y * stride..y * stride + row])
                .copied()
                .collect(),
        ));
    }
    if out.is_empty() {
        Err("no frame decoded".into())
    } else {
        Ok(out)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use engine::model::{Group, Look, ScreenLook, Stroke, TextBox};

    #[test]
    fn a_segment_counts_its_youtube_songs_still_downloading() {
        use engine::model::{Item, Rundown, RundownSegment, SegmentMedia};
        crate::music::without_downloads();
        let songs = ["https://www.youtube.com/watch?v=checkSong01", "https://youtu.be/checkSong02", "C:/music/intro.mp3"];
        let lib = Library {
            rundowns: vec![Rundown {
                id: "r".into(),
                segments: vec![RundownSegment {
                    id: "pujian".into(),
                    media: Some(SegmentMedia { music_tracks: songs.map(String::from).to_vec(), ..Default::default() }),
                    after: vec![Item { id: "c".into(), kind: PlaylistItem::Cue { name: "Doa".into() }, operator_note: String::new(), plan: Default::default() }],
                    ..Default::default()
                }],
                ..Default::default()
            }],
            ..Default::default()
        };
        let (check, _) = inspect(&api::Library::from_model(&lib), "r", false, &|| false, |_, f| Ok((0, f))).unwrap();
        let music = check.findings.iter().find(|f| f.kind == CheckKind::MusicDownloading as i32).expect("songs downloading");
        assert_eq!((music.segment_id.as_str(), music.text.as_str(), music.value, music.limit), ("pujian", songs[0], 0., 2.));
    }

    const WHITE: [f32; 4] = [1.0, 1.0, 1.0, 1.0];

    fn text(rect: [f32; 4], text: &str, font: &str) -> ModelElement {
        ModelElement::Text(TextBox {
            rect,
            text: text.into(),
            font: font.into(),
            size: 60.0,
            color: WHITE,
            ..Default::default()
        })
    }

    fn slide(id: &str, elements: Vec<ModelElement>, actions: Vec<Action>) -> Slide {
        Slide {
            id: id.into(),
            enabled: true,
            size: [1920.0, 1080.0],
            elements,
            actions,
            ..Default::default()
        }
    }

    #[test]
    fn safe_area_can_reserve_more_space_for_the_lower_third() {
        let custom = engine::model::ScreenDesign {
            safe_margins: Some([0., 0.1, 0.05, 0.25]), ..Default::default()
        };
        let ink = [0., 100., 950., 685.];
        assert_eq!(outside_safe(ink, 1000., 1000., None), 50.);
        assert_eq!(outside_safe(ink, 1000., 1000., Some(&custom)), 35.);
        assert_eq!(outside_safe([0., 100., 950., 650.], 1000., 1000., Some(&custom)), 0.);
    }

    #[test]
    fn scripture_reflows_but_the_reference_and_the_minimum_size_still_matter() {
        let body = "Karena begitu besar kasih Allah";
        let reference = "Yohanes 3:16";
        let scripture = slide("verse", vec![
            ModelElement::Text(TextBox {
                name: engine::bible::VERSE_BOX.into(), text: body.into(), ..Default::default()
            }),
            ModelElement::Text(TextBox {
                name: engine::bible::REFERENCE_BOX.into(), text: reference.into(), ..Default::default()
            }),
        ], vec![]);
        let mut m = renderer::TextMeasure {
            size: 85., lines: 2, fits_box: true, ink: None, wrapped: vec![body.into()], font_found: true,
        };
        assert_eq!(unexpected_wrap(&scripture, body, 85., &m), None);
        m.size = 84.;
        assert_eq!(unexpected_wrap(&scripture, body, 85., &m), Some(body));
        m.size = 100.;
        m.fits_box = false;
        assert_eq!(unexpected_wrap(&scripture, body, 85., &m), Some(body));
        m.fits_box = true;
        m.wrapped = vec![body.to_uppercase()];
        assert_eq!(unexpected_wrap(&scripture, &body.to_uppercase(), 85., &m), None);
        m.wrapped = vec![body.into(), reference.into()];
        assert_eq!(unexpected_wrap(&scripture, &format!("{body}\n{reference}"), 85., &m), Some(reference));
        m.wrapped.remove(0);
        assert_eq!(unexpected_wrap(&scripture, reference, 85., &m), Some(reference));
    }

    fn png(path: &Path, f: impl Fn(u32) -> [u8; 4]) {
        image::RgbaImage::from_fn(1920, 1080, |x, _| image::Rgba(f(x)))
            .save(path)
            .expect("write png");
    }

    // A slide the congregation cannot read is found on Saturday, not on Sunday: each kind on a slide made
    // to have it, nothing on the slides made right, nothing on a disabled slide.
    #[test]
    fn the_check_measures_what_sunday_would_show() {
        let dir = std::env::temp_dir().join(format!("mp-check-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let (white, mask) = (dir.join("white.png"), dir.join("mask.png"));
        png(&white, |_| [255, 255, 255, 255]);
        png(&mask, |x| {
            if x < 300 {
                [0, 0, 0, 255]
            } else {
                [0, 0, 0, 0]
            }
        }); // the left 300 px are off the LED wall
        let s = |p: &Path| p.to_string_lossy().into_owned();
        let body = [200.0, 400.0, 1520.0, 300.0];
        let mut stroked = text(body, "STROKED\nTEXT", "Noto Sans");
        if let ModelElement::Text(t) = &mut stroked {
            t.stroke = Some(Stroke {
                width: 8.0,
                color: [0.0, 0.0, 0.0, 1.0],
            });
        }
        let long = "A VERY LONG LINE THAT CANNOT FIT ON ONE LINE OF THE LOWER THIRD AT ALL";
        let slides = vec![
            slide(
                "white",
                vec![text(body, "WHITE ON\nWHITE", "Noto Sans")],
                vec![
                    Action::AudienceLook {
                        name: "Lirik".into(),
                    },
                    Action::Media {
                        path: s(&white),
                        foreground: false,
                        looping: false,
                    },
                ],
            ),
            slide("stroked", vec![stroked], vec![]),
            slide(
                "edge",
                vec![text([0.0, 0.0, 700.0, 120.0], "EDGE", "Noto Sans")],
                vec![Action::Prop {
                    name: "VIGNETE 1".into(),
                }],
            ),
            Slide {
                enabled: false,
                ..slide(
                    "off",
                    vec![ModelElement::Image { group: String::new(),
                        name: String::new(),
                        rect: [0.0; 4],
                        path: "/missing/off.png".into(),
                        opacity: 1.0,
                    }],
                    vec![],
                )
            },
            slide(
                "gill",
                vec![text(body, "GILL SANS", "Gill Sans MT")],
                vec![],
            ),
            slide("long", vec![text(body, long, "Noto Sans")], vec![]),
            slide(
                "pic",
                vec![ModelElement::Image { group: String::new(),
                    name: String::new(),
                    rect: [0.0, 0.0, 10.0, 10.0],
                    path: "/missing/pic.png".into(),
                    opacity: 1.0,
                }],
                vec![],
            ),
        ];
        let screen = |id: &str, name: &str| Screen {
            id: id.into(),
            name: name.into(),
            output: "ndi:x".into(),
            width: 1920,
            height: 1080,
            fps: 30.0,
            ..Default::default()
        };
        let template = slide(
            "lt",
            vec![ModelElement::Text(TextBox {
                rect: [240.0, 833.0, 1440.0, 174.0],
                font: "Noto Sans".into(),
                size: 45.0,
                color: WHITE,
                ..Default::default()
            })],
            vec![],
        );
        let lib = Library {
            presentations: vec![Presentation {
                id: "song".into(),
                name: "Song".into(),
                groups: vec![Group {
                    id: "v".into(),
                    name: "Verse 1".into(),
                    slides,
                    ..Default::default()
                }],
                ..Default::default()
            }],
            playlists: vec![PlaylistNode {
                id: "service".into(),
                name: "Service".into(),
                children: vec![],
                items: vec![
                    PlaylistItem::Header {
                        name: "Pujian".into(),
                    },
                    PlaylistItem::Presentation {
                        name: "Song".into(),
                        presentation_id: Some("song".into()),
                        path: String::new(),
                        arrangement: None,
                        group_order: Vec::new(),
                        background_path: None,
                        display_preset_id: None,
                        display_override: None,
                        timing: None,
                        slide_range: None,
                    },
                    PlaylistItem::Media {
                        name: "Clip".into(),
                        path: "/missing/clip.mp4".into(),
                        standalone: false, display_preset_id: None, display_override: None, playback: None,
                    },
                    PlaylistItem::Media {
                        name: "Directory".into(),
                        path: dir.to_string_lossy().into_owned(),
                        standalone: false, display_preset_id: None, display_override: None, playback: None,
                    },
                ],
            }],
            screens: vec![
                screen("screen", "Screen"),
                screen("broadcast", "Broadcast"),
                Screen {
                    stage: true,
                    ..screen("stage", "Stage")
                },
            ],
            looks: vec![Look {
                id: "lirik".into(),
                name: "Lirik".into(),
                screens: vec![
                    ScreenLook {
                        screen_id: "screen".into(),
                        foreground: true,
                        background: true,
                        props: true,
                        ..Default::default()
                    },
                    ScreenLook {
                        screen_id: "broadcast".into(),
                        foreground: true,
                        template: Some(template),
                        ..Default::default()
                    },
                ],
                ..Default::default()
            }],
            props: vec![Presentation {
                id: "vignete".into(),
                name: "VIGNETE 1".into(),
                groups: vec![Group {
                    id: "p".into(),
                    slides: vec![slide(
                        "m",
                        vec![ModelElement::Image { group: String::new(),
                            name: String::new(),
                            rect: [0.0, 0.0, 1920.0, 1080.0],
                            path: s(&mask),
                            opacity: 1.0,
                        }],
                        vec![],
                    )],
                    ..Default::default()
                }],
                ..Default::default()
            }],
            ..Default::default()
        };
        let mut r = Renderer::new(
            include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(),
            false,
        );
        let check = run(&lib, &api::Library::from_model(&lib), "service", &mut r).unwrap();
        // the theme's box, boxes per line or glass make white on white readable
        let mut themed = lib.clone();
        themed.looks[0].screens[0].template = lib.looks[0].screens[1].template.clone();
        // each run numbers its slides from 1, as a new check worker with its own renderer does
        let mut white = |lib: &Library| {
            r.discard_layers();
            run(lib, &api::Library::from_model(lib), "service", &mut r).unwrap().findings
                .iter().any(|f| f.kind == CheckKind::LowContrast as i32 && f.item == 1 && f.slide == 0 && f.screen == "Screen")
        };
        assert!(white(&themed), "white on white in the theme's lower third");
        for band in [
            engine::model::Band::Solid { color: [0., 0., 0., 0.85], radius: 0., padding: None },
            engine::model::Band::Ribbon { color: [0., 0., 0., 0.85], radius: 8., padding: None },
            engine::model::Band::Glass { color: [0.063, 0.075, 0.11, 0.5], radius: 20., padding: None },
        ] {
            themed.looks[0].screens[0].band = band;
            assert!(!white(&themed), "{band:?}");
        }
        // A damaged file exists on disk. Check the actual card, the shared
        // look and its broadcast overlay, even if there is no text to measure.
        let mut damaged = lib;
        let background = dir.join("backdrop.png");
        let logo = dir.join("broadcast.png");
        let card = dir.join("card.png");
        for path in [&background, &logo, &card] {
            std::fs::write(path, b"truncated").unwrap();
        }
        let image = |path: &Path| ModelElement::Image { group: String::new(),
            name: String::new(), rect: body, path: s(path), opacity: 1.0,
        };
        let rows = &mut damaged.looks[0].screens;
        rows[0].design = Some(engine::model::ScreenDesign {
            background_path: Some(s(&background)), ..Default::default()
        });
        rows[1].template.as_mut().unwrap().elements.push(image(&logo));
        damaged.presentations[0].groups[0].slides[1].elements.push(image(&card));
        let docs = api::Library::from_model(&damaged);
        let (quick, _) = inspect(&docs, "service", false, &|| false, |_, f| Ok((0, f))).unwrap();
        assert!(quick.findings.iter().all(|f| f.kind != CheckKind::MediaDecode as i32));
        let mut offline = damaged.clone();
        offline.presentations[0].lyrics_unchecked = true;
        let (quick, _) = inspect(&api::Library::from_model(&offline), "service", false, &|| false, |_, f| Ok((0, f))).unwrap();
        assert!(quick.findings.iter().any(|f| f.kind == CheckKind::LyricsUnchecked as i32
            && f.presentation_id == offline.presentations[0].id));
        let result = run(&damaged, &docs, "service", &mut r).unwrap();
        std::fs::remove_dir_all(&dir).ok();
        for (path, screen) in [(&background, "Screen"), (&logo, "Broadcast"), (&card, "Screen")] {
            let failures: Vec<_> = result.findings.iter().filter(|f| f.text == s(path)).collect();
            assert_eq!(failures.len(), 1, "{screen} {path:?} {failures:?}");
            assert_eq!(failures[0].kind, CheckKind::MediaDecode as i32);
            assert_eq!(failures[0].screen, screen);
        }
        let got: Vec<(CheckKind, u32, u32, &str, &str)> = check
            .findings
            .iter()
            .map(|f| {
                (
                    CheckKind::try_from(f.kind).unwrap(),
                    f.item,
                    f.slide,
                    f.screen.as_str(),
                    f.text.as_str(),
                )
            })
            .collect();
        println!(
            "{} slides in {} ms: {got:#?}",
            check.slides, check.milliseconds
        );
        let has =
            |k: CheckKind, slide: u32| got.iter().any(|g| g.0 == k && g.1 == 1 && g.2 == slide);
        assert_eq!(check.slides, 6, "the disabled slide is skipped");
        assert!(has(CheckKind::LowContrast, 0), "white on white");
        assert!(
            !has(CheckKind::LowContrast, 1),
            "a wide dark stroke carries the edge"
        );
        assert!(has(CheckKind::OutsideSafeArea, 2));
        assert!(has(CheckKind::UnderLedMask, 2));
        assert!(has(CheckKind::FontMissing, 4) && got.iter().any(|g| g.4 == "Gill Sans MT"));
        assert!(
            has(CheckKind::LowerThirdWrap, 5)
                && got
                    .iter()
                    .any(|g| g.0 == CheckKind::LowerThirdWrap && g.3 == "Broadcast" && g.4 == long)
        );
        assert!(
            !has(CheckKind::LowerThirdWrap, 0),
            "two short lines stay two lines"
        );
        assert!(has(CheckKind::MediaMissing, 6));
        assert!(
            got.iter()
                .any(|g| g.0 == CheckKind::MediaMissing && g.1 == 2 && g.4 == "/missing/clip.mp4")
        );
        assert!(got.iter().any(|g| g.0 == CheckKind::MediaMissing && g.1 == 3));
        assert!(
            !got.iter().any(|g| g.2 == 3 && g.1 == 1),
            "nothing on the disabled slide"
        );
        let lc = check
            .findings
            .iter()
            .find(|f| f.kind == CheckKind::LowContrast as i32)
            .unwrap();
        assert!(
            lc.value < 10.0 && lc.limit == MIN_LC,
            "white on white measures near Lc 0: {}",
            lc.value
        );
    }

    #[test]
    fn the_file_check_includes_sounds_and_the_layers_played_beside_the_saved_picture() {
        let dir = std::env::temp_dir().join(format!("mp-check-layers-{}", api::new_id()));
        std::fs::create_dir(&dir).unwrap();
        let file = |name: &str| dir.join(name).to_string_lossy().into_owned();
        let page = dir.join("001.png");
        png(&page, |_| [12, 12, 12, 255]);
        let sound = file("1-1.mka");
        let cue = Slide {
            id: "deck-test-s1".into(), label: "1".into(), enabled: true, pptx_alpha: true,
            pptx_audio: vec![sound.clone()],
            elements: vec![ModelElement::Image {
                name: "PowerPoint".into(), path: file("001.png"), group: String::new(), rect: [0.; 4], opacity: 1.,
            }],
            pptx_phases: [0, 200].map(|delay_ms| engine::model::PptxPhase {
                delay_ms, bounds: None,
                transition: engine::model::Transition { name: "Fade".into(), duration: 0.25, direction: None },
            }).into(),
            ..Default::default()
        };
        let hidden = Slide { id: "deck-test-s2".into(), enabled: false, pptx_audio: vec![file("hidden.wav")], ..cue.clone() };
        let lib = Library {
            presentations: vec![Presentation {
                id: "deck-test".into(), library: "PPT".into(),
                groups: vec![Group { slides: vec![cue, hidden], ..Default::default() }],
                ..Default::default()
            }],
            playlists: vec![PlaylistNode {
                id: "r".into(),
                items: vec![PlaylistItem::Presentation {
                    name: "Talk".into(), presentation_id: Some("deck-test".into()), path: String::new(),
                    arrangement: None, group_order: vec![], background_path: None, display_preset_id: None,
                    display_override: None, timing: None, slide_range: None,
                }],
                ..Default::default()
            }],
            ..Default::default()
        };
        let docs = api::Library::from_model(&lib);
        let check = |full| inspect(&docs, "r", full, &|| false, |_, f| Ok((0, f))).unwrap().0.findings;
        let missing = check(false);
        assert!(missing.iter().all(|f| f.slide_id == "deck-test-s1" && f.kind == CheckKind::MediaMissing as i32));
        assert!(missing.iter().any(|f| f.text == sound), "missing narration");
        for name in ["001.key.png", "001.phase0.png", "001.phase0.key.png"] {
            assert!(missing.iter().any(|f| f.text == file(name)), "missing {name}");
            std::fs::copy(&page, dir.join(name)).unwrap();
        }
        std::fs::write(&sound, b"broken audio").unwrap();
        assert!(check(false).is_empty());
        let full = check(true);
        assert_eq!(full.len(), 1);
        assert_eq!((&full[0].text, full[0].kind), (&sound, CheckKind::MediaDecode as i32));
        std::fs::remove_dir_all(dir).unwrap();
    }

    // An imported deck's pictures carry no text to measure: the check reports what the import found,
    // the fonts missing on which slides and pictures drawn by our renderer.
    #[test]
    fn deck_findings_follow_the_enabled_excerpt_in_playback_order() {
        let slides = ["1", "2", "2.1", "3", "4"].map(|label| Slide {
            id: format!("deck-test-{label}"),
            label: label.into(),
            enabled: label != "3",
            elements: vec![ModelElement::Image { group: String::new(),
                name: "PowerPoint".into(), rect: [0.; 4], path: String::new(), opacity: 1.,
            }],
            ..Default::default()
        });
        let deck = Presentation {
            groups: vec![Group { slides: slides.into(), ..Default::default() }],
            deck: Some(engine::model::DeckImport {
                file: "talk.pptx".into(), original_id: String::new(), editable_source: false,
                pictures: DeckPictures::Renderer, review_pages: vec![1, 2, 3], overflow_pages: vec![4], google_slides: false,
                missing_fonts: vec![engine::model::MissingFont {
                    family: "Oswald".into(), slides: vec![1, 2, 3], substitutes: vec![],
                }],
            }),
            ..Default::default()
        };
        // Page 1 and the opening of page 2 are outside the card. Page 3 is hidden.
        let mut issues = Findings::default();
        issues.deck(0, "talk", &deck, &[(0, 4), (0, 3), (0, 2)]);
        let [review, font] = issues.items.as_slice() else { panic!("expected two findings") };
        assert_eq!((&review.slides[..], review.slide, review.slide_id.as_str()), (&[2, 4][..], 0, "deck-test-4"));
        assert_eq!((&font.slides[..], font.slide, font.slide_id.as_str()), (&[2][..], 2, "deck-test-2.1"));
        issues.deck(1, "talk", &deck, &[(0, 4)]);
        assert!(!issues.items.iter().any(|f| f.item == 1 && f.kind == CheckKind::FontMissing as i32));

        // A captured Canva click has its own review number even on the same page.
        let mut canva = deck;
        for slide in &mut canva.groups[0].slides {
            slide.id = format!("canva-{}", slide.label);
        }
        let info = canva.deck.as_mut().unwrap();
        info.pictures = DeckPictures::Canva;
        info.missing_fonts.clear();
        info.review_pages = vec![3];
        info.overflow_pages.clear();
        let mut issues = Findings::default();
        issues.deck(0, "talk", &canva, &[(0, 1)]);
        assert!(issues.items.is_empty());
        issues.deck(1, "talk", &canva, &[(0, 2)]);
        assert_eq!(issues.items[0].slides, [3]);
        assert_eq!(issues.items[0].slide_id, "canva-2.1");
    }

    #[test]
    fn an_imported_decks_record_is_reported() {
        let dir = std::env::temp_dir().join(format!("mp-check-deck-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let picture = dir.join("001.png");
        png(&picture, |_| [16, 24, 32, 255]);
        let slide = |n: u32| Slide {
            id: format!("d-s{n}"),
            enabled: true,
            size: [1920.0, 1080.0],
            elements: vec![ModelElement::Image { group: String::new(),
                name: "Slide".into(),
                rect: [0.0, 0.0, 1920.0, 1080.0],
                path: picture.to_string_lossy().into_owned(),
                opacity: 1.0,
            }],
            ..Default::default()
        };
        let deck = Presentation {
            id: "deck".into(),
            name: "Khotbah".into(),
            library: "PPT".into(),
            groups: vec![engine::model::Group {
                id: "g".into(),
                slides: (1..=3).map(slide).collect(),
                ..Default::default()
            }],
            deck: Some(engine::model::DeckImport {
                file: "khotbah.pptx".into(),
                original_id: String::new(), editable_source: false, review_pages: vec![], overflow_pages: vec![], google_slides: false,
                pictures: DeckPictures::Renderer,
                missing_fonts: vec![engine::model::MissingFont {
                    family: "Oswald".into(),
                    substitutes: vec![],
                    slides: vec![2, 3],
                }],
            }),
            ..Default::default()
        };
        let lib = Library {
            presentations: vec![deck],
            playlists: vec![PlaylistNode {
                id: "service".into(),
                name: "Service".into(),
                children: vec![],
                items: vec![PlaylistItem::Presentation {
                    name: "Khotbah".into(),
                    presentation_id: Some("deck".into()),
                    path: String::new(),
                    arrangement: None,
                    group_order: Vec::new(),
                    background_path: None,
                    display_preset_id: None,
                    display_override: None,
                    timing: None,
                    slide_range: None,
                }],
            }],
            ..Default::default()
        };
        let mut r = Renderer::new(
            include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(),
            false,
        );
        let check = run(&lib, &api::Library::from_model(&lib), "service", &mut r).unwrap();
        std::fs::remove_dir_all(&dir).ok();
        let font = check
            .findings
            .iter()
            .find(|f| f.kind == CheckKind::FontMissing as i32)
            .expect("the missing font is reported");
        assert_eq!(
            (
                font.text.as_str(),
                font.slides.as_slice(),
                font.slide,
                font.slide_id.as_str()
            ),
            ("Oswald", [2, 3].as_slice(), 1, "d-s2"),
            "the font, its slides, and the first of them to jump to"
        );
        assert!(
            check
                .findings
                .iter()
                .any(|f| f.kind == CheckKind::DeckMayDiffer as i32
                    && f.item == 0
                    && f.text == "khotbah.pptx")
        );
    }

    #[test]
    fn apca_matches_the_design_tools() {
        // docs/ui/design-system.md: text-1 #ededed on bg-panel #181818 is Lc 95.0 (|Lc|)
        assert!((apca([237.0; 3], [24, 24, 24]).abs() - 95.0).abs() < 0.1);
        assert!((apca([0.0; 3], [255, 255, 255]) - 106.0).abs() < 0.5);
        assert_eq!(apca([255.0; 3], [255, 255, 255]), 0.0);
    }

    // The church's playlists: findings and time. Run with MYPRESENTER_LIBRARY=<library.json>
    // cargo test --release --lib check::tests::church -- --ignored --nocapture. A second pass sets every
    // text box in the bundled font, so the time includes measuring every slide where the church's fonts
    // are missing (this server).
    // The church's "Full" stage layout shows an output their configuration no longer has: the check
    // says so at the first slide that puts it on a stage screen, and what the stage shows instead.
    #[test]
    fn a_stage_layout_showing_a_missing_output_is_found() {
        let mut lib: Library =
            serde_json::from_str(include_str!("../tests/data/church-autolook.json")).unwrap();
        let items = &mut lib.playlists[0].items;
        *items = vec![items[2].clone(), items[5].clone()]; // a song, then Pengumuman SMA33 (picks Full)
        let broken = std::env::temp_dir().join(format!("mp-stage-{}.png", std::process::id()));
        std::fs::write(&broken, b"truncated").unwrap();
        let stage = lib.stage_layouts.iter_mut().find(|l| l.name == "Full").unwrap();
        for (visible, path) in [(true, broken.to_string_lossy().into_owned()), (false, "hidden-logo.png".into())] {
            if !visible { stage.layers.hidden.push(stage.elements.len() as u32); }
            let rect = [0., 0., 100., 100.];
            stage.elements.push(engine::model::StageElement {
                rect, link: engine::model::StageLink::None,
                element: Some(ModelElement::Image { group: String::new(),
                    name: String::new(), rect, path, opacity: 1.,
                }),
            });
        }
        let mut r = Renderer::new(
            include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(),
            false,
        );
        let check = run(&lib, &api::Library::from_model(&lib), "test-ibadah", &mut r).unwrap();
        std::fs::remove_file(&broken).unwrap();
        assert!(check.findings.iter().all(|f| f.text != "hidden-logo.png"));
        assert!(check.findings.iter().any(|f| f.kind == CheckKind::MediaDecode as i32
            && f.text == broken.to_string_lossy() && f.item == 1 && !f.screen.is_empty()));
        let got: Vec<(u32, u32, &str, &str)> = check
            .findings
            .iter()
            .filter(|f| f.kind == CheckKind::StageScreenMissing as i32)
            .map(|f| (f.item, f.slide, f.text.as_str(), f.screen.as_str()))
            .collect();
        assert_eq!(got, [(1, 0, "Full", "Screen")]);
        let full = lib.stage_layouts.iter().find(|l| l.name == "Full").unwrap();
        let engine::model::StageLink::OutputScreen { screen_id } = &full.elements[0].link else { panic!() };
        lib.screens.push(Screen {
            id: screen_id.clone(), name: "Spare".into(), output: "none".into(),
            width: 1920, height: 1080, ..Default::default()
        });
        let stream = lib.screens.iter().find(|s| s.name == "Broadcast").unwrap();
        let (check, _) = run_with(
            &lib, &api::Library::from_model(&lib), "test-ibadah", &mut r,
            show::AutoRules::learn(&lib), Some(stream.id.clone()), &|| false,
        ).unwrap();
        assert!(check.findings.iter().any(|f| f.kind == CheckKind::StageScreenMissing as i32
            && f.text == "Full" && f.screen == "Broadcast"));
    }

    #[test]
    #[ignore]
    fn church() {
        let path = std::env::var("MYPRESENTER_LIBRARY").expect("MYPRESENTER_LIBRARY");
        let mut lib: Library = serde_json::from_slice(&std::fs::read(path).unwrap()).unwrap();
        let mut r = Renderer::new(
            include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(),
            true,
        );
        for pass in ["as imported", "every box in the bundled font"] {
            let docs = api::Library::from_model(&lib);
            for node in docs
                .playlists()
                .iter()
                .flat_map(|n| std::iter::once(n).chain(&n.children))
                .filter(|n| !n.items.is_empty())
            {
                let c = run(&lib, &docs, &node.id, &mut r).unwrap();
                let mut kinds: HashMap<i32, usize> = HashMap::new();
                for f in &c.findings {
                    *kinds.entry(f.kind).or_default() += 1;
                }
                let mut kinds: Vec<_> = kinds
                    .into_iter()
                    .map(|(k, n)| (CheckKind::try_from(k).unwrap(), n))
                    .collect();
                kinds.sort();
                println!(
                    "{pass}: {} ({} items): {} slides in {} ms, {kinds:?}",
                    node.name,
                    node.items.len(),
                    c.slides,
                    c.milliseconds
                );
            }
            for p in lib.presentations.iter_mut().chain(lib.props.iter_mut()) {
                for e in p
                    .groups
                    .iter_mut()
                    .flat_map(|g| g.slides.iter_mut())
                    .flat_map(|s| s.elements.iter_mut())
                {
                    if let ModelElement::Text(t) = e {
                        t.font = "Noto Sans".into();
                    }
                }
            }
            for l in &mut lib.looks {
                for e in l
                    .screens
                    .iter_mut()
                    .filter_map(|s| s.template.as_mut())
                    .flat_map(|t| t.elements.iter_mut())
                {
                    if let ModelElement::Text(t) = e {
                        t.font = "Noto Sans".into();
                    }
                }
            }
        }
    }

    // Four frames spread over a real clip, when MYPRESENTER_TEST_MEDIA names a folder with one.
    #[test]
    fn background_videos_are_sampled_across_the_clip() {
        let Some(clip) = std::env::var_os("MYPRESENTER_TEST_MEDIA").map(|d| Path::new(&d).join("gradient-h264.mp4")) else {
            return eprintln!("skipped: MYPRESENTER_TEST_MEDIA names no folder");
        };
        let frames = video_frames(&clip, 4, 64, 36, &|| false).unwrap();
        assert_eq!(frames.len(), 4);
        assert!(
            frames.windows(2).all(|w| w[1].0 > w[0].0),
            "{:?}",
            frames.iter().map(|f| f.0).collect::<Vec<_>>()
        );
        assert!(frames.iter().all(|f| f.1.len() == 64 * 36 * 4));
    }
}
