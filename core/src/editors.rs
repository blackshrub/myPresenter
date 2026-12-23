//! What the look and stage layout editors ask the library (docs/ui/editors.md, "What the core must
//! provide"): where each look applies (GetUsage), the fonts the library names and whether this
//! computer has them, and how a look's slides fit a text box with the real fonts (FitText). Answered
//! on a thread of its own, so counting 16,000 slides never takes the frame thread's time; the fonts
//! are read once, the first time they are needed.

use crate::show::Kind;
use api::pb;
use engine::model::{Action, Element, Library, Presentation, Slide, StageLink, TextBox};
use std::collections::{BTreeMap, BTreeSet, HashMap};
use std::ops::Range;
use std::sync::{Arc, mpsc::Sender};

pub enum Job {
    Usage {
        docs: api::Library,
        /// The library's looks by their names now (archived ones included).
        looks: Vec<String>,
        /// The look each kind gets automatically (core::show::AutoRules), by name.
        auto: Vec<(Kind, String)>,
        /// Fonts the looks' themes and the stage layouts name.
        fonts: Vec<String>,
        /// Props with one picture: (name, picture path, its rect in slide pixels).
        props: Vec<(String, String, [f32; 4])>,
        reply: api::Reply,
    },
    Fit {
        screens: Vec<engine::model::Screen>,
        docs: api::Library,
        looks: Vec<String>,
        auto: Vec<(Kind, String)>,
        fit: pb::FitText,
        reply: api::Reply,
    },
    Reflow {
        song: pb::SongProposal,
        stage: Library,
        auto: Vec<(Kind, String)>,
        reply: api::Reply,
    },
    Scripture {
        presentation: pb::Presentation,
        stage: Library,
        auto: Vec<(Kind, String)>,
        reply: api::Reply,
    },
    FitSaved {
        request: pb::FitSavedLyrics,
        doc: Arc<Presentation>,
        revision: u64,
        stage: Library,
        auto: Vec<(Kind, String)>,
        queue: Sender<(api::Command, api::Reply)>,
        reply: api::Reply,
    },
}

/// Starts the editors' thread; `system_fonts` as the renderer's.
pub fn spawn(system_fonts: bool) -> std::sync::mpsc::Sender<Job> {
    let (tx, rx) = std::sync::mpsc::channel::<Job>();
    std::thread::Builder::new()
        .name("editors".into())
        .spawn(move || {
            crate::prep::lower_priority();
            let mut measure: Option<renderer::Measure> = None;
            for job in rx {
                // Skip abandoned read-only queries. A save already accepted
                // by the core must still complete after a disconnect.
                if matches!(&job,
                    Job::Usage { reply, .. } | Job::Fit { reply, .. }
                    | Job::Reflow { reply, .. } | Job::Scripture { reply, .. }
                    if reply.is_closed()) { continue; }
                let m = measure.get_or_insert_with(|| {
                    let font = include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec();
                    renderer::Measure::new(font, system_fonts)
                });
                match job {
                    Job::Usage { docs, looks, auto, fonts, props, reply } => {
                        let mut u = usage(&docs, &looks, &auto, fonts, m);
                        u.masks = props.iter().filter_map(|(name, path, rect)| mask(name, path, *rect)).collect();
                        let _ = reply.send(Ok(pb::response::Result::Usage(u)));
                    }
                    Job::Fit { screens, docs, looks, auto, fit, reply } => {
                        let result = if let Some(verse) = &fit.verse {
                            verse_fit(verse, fit.preset.as_ref(), screens, m)
                        } else {
                            Ok(text_fit(&docs, &looks, &auto, &fit, m))
                        };
                        let _ = reply.send(result.map(pb::response::Result::TextFit));
                    }
                    Job::Reflow { song, stage, auto, reply } => {
                        let _ = reply.send(Ok(pb::response::Result::SongProposal(reflow_song(song, &stage, &auto, m))));
                    }
                    Job::Scripture { presentation, stage, auto, reply } => {
                        let mut doc = api::convert::presentation_back(&presentation);
                        fit_scripture(&mut doc, &stage, &auto, m);
                        let _ = reply.send(Ok(api::Answer::Presentation(pb::PresentationDoc {
                            presentation: Some(api::convert::presentation(&doc)), revision: 0,
                        })));
                    }
                    Job::FitSaved { request, doc, revision, stage, auto, queue, reply } => {
                        let mut fitted = (*doc).clone();
                        let (splits, fit_issues) = split_saved_lyrics(&mut fitted, &stage, &auto, m,
                            (request.base_revision != 0).then_some(request.splits.as_slice()));
                        if request.base_revision == 0 {
                            let _ = reply.send(Ok(pb::response::Result::SongProposal(pb::SongProposal {
                                presentation: Some(api::convert::presentation(&fitted)),
                                base_revision: revision,
                                splits,
                                fit_issues,
                                ..Default::default()
                            })));
                        } else if request.splits != splits || splits.is_empty() {
                            let _ = reply.send(Err(api::library::error(pb::ErrorCode::Rejected, "The slide breaks changed. Preview them again.")));
                        } else {
                            let command = api::Command::ApplyLyricFit(api::Prepared {
                                id: doc.id.clone(),
                                base_revision: revision,
                                doc: Arc::new(fitted),
                                corrections: Vec::new(),
                            });
                            let _ = queue.send((command, reply));
                        }
                    }
                }
            }
        })
        .expect("editors thread");
    tx
}

pub(crate) fn picture_poster(path: &std::path::Path, alpha: bool) -> Result<renderer::video::Poster, String> {
    if !path.is_file() { return Err("The local file is unavailable.".into()); }
    let (img, codec) = crate::slides::picture(path).map_err(|e| e.to_string())?;
    let (width, height) = (img.width(), img.height());
    let mut preview = if width.max(height) > 640 { img.thumbnail(640, 640) } else { img };
    if alpha {
        let mut png = std::io::Cursor::new(Vec::new());
        preview.write_to(&mut png, image::ImageFormat::Png).map_err(|e| e.to_string())?;
        return Ok(renderer::video::Poster {
            frames: vec![png.into_inner()], duration: None, width, height, codec: codec.to_owned(), has_audio_track: false,
        });
    }
    if preview.color().has_alpha() {
        // JPEG has no alpha. Composite transparent pixels onto the monitor's black matte.
        let mut matte = image::RgbaImage::from_pixel(preview.width(), preview.height(), image::Rgba([0, 0, 0, 255]));
        image::imageops::overlay(&mut matte, &preview, 0, 0);
        preview = image::DynamicImage::ImageRgba8(matte);
    }
    let mut jpeg = Vec::new();
    image::codecs::jpeg::JpegEncoder::new_with_quality(&mut jpeg, 85)
        .encode_image(&preview.into_rgb8()).map_err(|e| e.to_string())?;
    Ok(renderer::video::Poster {
        frames: vec![jpeg], duration: None, width, height, codec: codec.to_owned(), has_audio_track: false,
    })
}

/// One bounded worker off the frame thread. A segment can request the card,
/// background and logo at once, from the booth and one web operator.
pub fn spawn_media_posters() -> std::sync::mpsc::SyncSender<(pb::MediaPosterRequest, api::Reply)> {
    let (tx, rx) = std::sync::mpsc::sync_channel::<(pb::MediaPosterRequest, api::Reply)>(6);
    std::thread::Builder::new()
        .name("media posters".into())
        .spawn(move || {
            #[cfg(not(windows))]
            crate::prep::lower_priority();
            // The trim preview asks for one second at a time. Keep its decoder
            // for the next second, and close the file soon after playback stops.
            let mut motion = None;
            loop {
                let (request, reply) = match rx.recv_timeout(std::time::Duration::from_secs(2)) {
                    Ok(job) => job,
                    Err(std::sync::mpsc::RecvTimeoutError::Timeout) => { motion = None; continue; }
                    Err(std::sync::mpsc::RecvTimeoutError::Disconnected) => break,
                };
                if reply.is_closed() { continue; }
                let path = std::path::Path::new(&request.path);
                let clip = renderer::video::Clip { start_ms: request.start_ms, end_ms: request.end_ms, looping: false };
                let result = crate::system::background_io(|| {
                    if crate::videos::is_video(&request.path) {
                        renderer::video::poster_with(&mut motion, path, request.motion, clip)
                    } else {
                        picture_poster(path, request.preserve_alpha)
                    }
                })
                    .map(|mut poster| {
                        let jpeg = if request.motion { poster.frames[0].clone() } else { poster.frames.remove(0) };
                        let (jpeg, png) = if request.preserve_alpha && !crate::videos::is_video(&request.path) {
                            (Vec::new(), jpeg)
                        } else { (jpeg, Vec::new()) };
                        pb::response::Result::MediaPoster(pb::MediaPoster {
                            jpeg, png, duration: poster.duration, motion_frames: poster.frames, codec: poster.codec,
                            width: poster.width, height: poster.height, has_audio_track: poster.has_audio_track,
                            file_bytes: path.metadata().map_or(0, |m| m.len()),
                        })
                    })
                    .map_err(|e| api::library::error(pb::ErrorCode::Rejected, e));
                let _ = reply.send(result);
            }
        })
        .expect("media poster thread");
    tx
}

#[derive(Clone, Copy, PartialEq)]
enum VerseSlot { Body, WithReference, Reference }

struct LyricBox<'a> {
    slot: VerseSlot,
    minimum: f32,
    screen: &'a str,
    style: TextBox,
    x: f32,
    y: f32,
}

impl LyricBox<'_> {
    fn readable(&self, lyrics: &str, measure: &mut renderer::Measure) -> bool {
        measure.readable(&crate::slides::text(&self.style, lyrics, self.x, self.y), self.minimum)
    }

    fn fits_cue(&self, lyrics: &str, measure: &mut renderer::Measure) -> bool {
        measure.readable_lines(&crate::slides::text(&self.style, lyrics, self.x, self.y), self.minimum, 2)
    }
}

fn lyric_boxes<'a>(slide: &Slide, kind: Kind, stage: &'a Library, auto: &[(Kind, String)]) -> Vec<LyricBox<'a>> {
    let mut boxes = Vec::new();
    let Some(style) = main_text(slide, kind) else { return boxes; };
    let own = slide.actions.iter().rev().find_map(|a| match a {
        Action::AudienceLook { name } => stage.looks.iter().find(|l| l.name == *name),
        _ => None,
    });
    let look = own.or_else(|| {
        let (_, name) = auto.iter().find(|(k, _)| *k == kind)?;
        stage.looks.iter().find(|l| l.name == *name)
    });
    let style_text = style.text.as_str();
    for screen in &stage.screens {
        let rules = look.and_then(|l| l.screens.iter().find(|s| s.screen_id == screen.id));
        let minimum = rules.filter(|_| !screen.stage).and_then(|r| r.design.as_ref())
            .and_then(|d| d.minimum_text_percent).unwrap_or(85) as f32 / 100.;
        let make = |style: TextBox, size: [f32; 2]| LyricBox {
            minimum,
            slot: if screen.stage || (kind == Kind::Scripture &&
                style.text.strip_prefix(style_text).is_some_and(|rest| rest.starts_with('\n'))) {
                VerseSlot::WithReference
            } else if style.name == engine::bible::REFERENCE_BOX {
                VerseSlot::Reference
            } else { VerseSlot::Body },
            screen: &screen.name,
            style,
            x: screen.width as f32 / size[0].max(1.0),
            y: screen.height as f32 / size[1].max(1.0),
        };
        if screen.stage {
            let name = slide.actions.iter().rev().find_map(|a| match a {
                Action::StageLayout { screen_id, name } if screen_id == &screen.id => Some(name.as_str()),
                _ => None,
            }).or(screen.stage_layout.as_deref());
            if let Some(layout) = name.and_then(|name| stage.stage_layouts.iter().find(|l| l.name == name)) {
                let (elements, _, layers) = layout.for_screen(&screen.id);
                for (i, e) in elements.iter().enumerate() {
                    if layers.hidden.contains(&(i as u32)) { continue; }
                    if let StageLink::SlideText { notes: false, .. } = e.link {
                        let style = match &e.element {
                            Some(Element::Text(t)) => t.clone(),
                            _ => TextBox { rect: e.rect, size: 50.0, font: "Noto Sans".into(), ..Default::default() },
                        };
                        boxes.push(make(style, layout.size));
                    }
                }
            } else {
                for (height, font_size) in [(0.55, 0.12), (0.28, 0.07)] {
                    boxes.push(make(TextBox {
                        rect: [0.03, 0.0, 0.94, height],
                        size: screen.height as f32 * font_size / screen.width.min(screen.height).max(1) as f32,
                        font: "Noto Sans".into(),
                        bold: true,
                        ..Default::default()
                    }, [1.0, 1.0]));
                }
            }
        } else {
            if rules.is_some_and(|s| !s.foreground) {
                continue;
            }
            let themed = rules.and_then(|s| s.template.as_ref()).map(|template| {
                let hidden = rules.and_then(|s| s.design.as_ref()).map_or(&[][..], |d| d.layers.hidden.as_slice());
                crate::show::themed_visible(slide, template, hidden)
            });
            let visible = themed.as_ref().unwrap_or(slide);
            if let Some(t) = main_text(visible, kind) {
                boxes.push(make(t.clone(), visible.size));
            }
            if kind == Kind::Scripture {
                for e in &visible.elements {
                    if let Element::Text(t) = e && t.name == engine::bible::REFERENCE_BOX {
                        boxes.push(make(t.clone(), visible.size));
                    }
                }
            }
        }
    }
    if boxes.is_empty() {
        boxes.push(LyricBox { minimum: 0.85, slot: VerseSlot::Body, screen: "", style: style.clone(), x: 1.0, y: 1.0 });
    }
    boxes
}

/// The stage and a one-box template also need room for the reference.
fn verse_parts(
    body: &str, reference: &str, boxes: &[LyricBox<'_>], measure: &mut renderer::Measure,
) -> (Vec<String>, Vec<String>) {
    let mut tight = BTreeSet::new();
    let mut fixed = false;
    for b in boxes.iter().filter(|b| b.slot == VerseSlot::Reference) {
        if !b.readable(reference, measure) {
            tight.insert(b.screen.to_owned());
            fixed = true;
        }
    }
    if !fixed {
        for n in 1..=12 {
            let parts = engine::bible::split_into_slides(body, n);
            if parts.len() < n { break; }
            let mut fits = true;
            for b in boxes.iter().filter(|b| b.slot != VerseSlot::Reference) {
                if !parts.iter().all(|part| match b.slot {
                    VerseSlot::WithReference => b.readable(&format!("{part}\n{reference}"), measure),
                    _ => b.readable(part, measure),
                }) {
                    fits = false;
                    tight.insert(b.screen.to_owned());
                }
            }
            if fits { return (parts, tight.into_iter().collect()); }
        }
    }
    (Vec::new(), tight.into_iter().collect())
}

fn verse_fit(
    verse: &pb::Slide, preset: Option<&pb::DisplayPreset>, mut screens: Vec<engine::model::Screen>,
    measure: &mut renderer::Measure,
) -> Result<pb::TextFit, pb::Error> {
    let invalid = || api::library::error(pb::ErrorCode::BadRequest, "Choose a scripture slide.");
    let slide = crate::draft_output::visual(verse)?;
    let [Element::Text(body), Element::Text(reference)] = slide.elements.as_slice() else { return Err(invalid()); };
    if body.name != engine::bible::VERSE_BOX || reference.name != engine::bible::REFERENCE_BOX
        || body.text.trim().is_empty() || body.text.len() > 16384 || reference.text.len() > 1024 {
        return Err(invalid());
    }
    let mut looks = crate::draft_output::draft_look(preset)?;
    let name = "Sample";
    if let Some(look) = looks.first_mut() { look.name = name.into(); }
    let mut stage_layouts = Vec::new();
    if let Some(layout) = preset.and_then(|p| p.stage.as_ref()) {
        api::convert::validate_stage(layout)?;
        let mut stage = api::convert::stage_layout_back(layout);
        stage.name = name.into();
        for screen in screens.iter_mut().filter(|s| s.stage) { screen.stage_layout = Some(name.into()); }
        stage_layouts.push(stage);
    }
    let library = Library { looks, stage_layouts, screens, ..Default::default() };
    let boxes = lyric_boxes(&slide, Kind::Scripture, &library, &[(Kind::Scripture, name.into())]);
    let (parts, constrained_screens) = verse_parts(&body.text, &reference.text, &boxes, measure);
    Ok(pb::TextFit { verse_parts: parts.len() as u32, constrained_screens, ..Default::default() })
}

fn fit_scripture(doc: &mut Presentation, stage: &Library, auto: &[(Kind, String)], measure: &mut renderer::Measure) {
    for group in &mut doc.groups {
        group.slides = std::mem::take(&mut group.slides).into_iter().flat_map(|slide| {
            let [Element::Text(verse), Element::Text(reference)] = slide.elements.as_slice() else { return vec![slide] };
            let boxes = lyric_boxes(&slide, Kind::Scripture, stage, auto);
            let (parts, _) = verse_parts(&verse.text, &reference.text, &boxes, measure);
            if parts.len() <= 1 { return vec![slide]; }
            let count = parts.len();
            parts.into_iter().enumerate().map(|(i, body)| {
                let mut page = slide.clone();
                if i > 0 { page.id = format!("{}-part-{}", slide.id, i + 1); page.actions.clear(); }
                page.label = format!("{} · {}/{}", reference.text, i + 1, count);
                if let Element::Text(t) = &mut page.elements[0] {
                    t.text = body;
                }
                page
            }).collect()
        }).collect();
    }
}

/// Spaces left unchanged by a correction can become slide breaks. Keep the
/// changed words together and keep the record reversible on the new slide.
fn shared_spaces(before: &str, after: &str) -> (usize, usize) {
    if before.trim().is_empty() || after.trim().is_empty() { return (0, 0); }
    let left = &after[..after.len() - after.trim_start().len()];
    let right = &after[after.trim_end().len()..];
    (if before.starts_with(left) { left.len() } else { 0 },
     if before.ends_with(right) { right.len() } else { 0 })
}

fn trim_record(before: &mut String, after: &mut String, (left, right): (usize, usize)) {
    for text in [before, after] {
        text.truncate(text.len() - right);
        text.drain(..left);
    }
}

/// A pause at punctuation is preferable to an even cut. A word that
/// introduces the next phrase should travel with it whenever space permits.
fn break_penalty(left: &str, right: &str) -> i32 {
    let longest = left.len().max(right.len()).max(1);
    let balance = (left.len().abs_diff(right.len()) * 100 / longest) as i32;
    let last = left.split_whitespace().next_back().unwrap_or_default();
    let pause = last.trim_end_matches(['"', '”', '’', ')']).ends_with([',', ';', ':', '—', '.', '!', '?', '…', '，', '。', '！', '？']);
    let lead = !pause && matches!(last.to_ascii_lowercase().as_str(),
        "yang" | "dan" | "atau" | "dari" | "ke" | "di" | "dengan" | "bagi" | "untuk" | "pada" |
        "kepada" | "dalam" | "karena" | "agar" | "sebab" | "serta" | "’tuk" | "'tuk" | "tuk" |
        "the" | "a" | "an" | "and" | "or" | "of" | "to" | "from" | "in" | "for" | "by" |
        "at" | "on" | "with" | "my" | "your" | "our");
    let orphan = !left.contains(char::is_whitespace) || !right.contains(char::is_whitespace);
    balance + 120 * i32::from(lead) + 75 * i32::from(orphan) - 65 * i32::from(pause)
}

/// First pack the fewest readable cues, then move boundaries within each
/// adjacent pair. Only split when an authored line cannot fit as a whole.
fn cue_parts(text: &str, boxes: &[LyricBox<'_>], corrections: &[Range<usize>], measure: &mut renderer::Measure) -> Option<Vec<Range<usize>>> {
    let mut fits = |s: &str| boxes.iter().all(|b| b.fits_cue(s, measure));
    if fits(text) { return Some(vec![0..text.len()]); }
    let mut cuts = vec![0..0];
    let mut space = None;
    for (at, ch) in text.char_indices() {
        if ch.is_whitespace() && !matches!(ch, '\u{a0}' | '\u{202f}') {
            space.get_or_insert(at);
        } else if let Some(end) = space.take()
            && end > 0 && !corrections.iter().any(|r| r.start < at && end < r.end)
        {
            cuts.push(end..at);
        }
    }
    cuts.push(text.len()..text.len());
    let last = cuts.len() - 1;
    let mut boundaries = vec![0];
    let mut start = 0;
    while start < last {
        // Bound the search by the next cue, even for a whole song
        // pasted on one line. The initial full-line measurement already failed.
        let mut lo = start;
        let mut hi = start + 1;
        let mut fits_until = |at: usize| {
            !(start == 0 && at == last) && fits(&text[cuts[start].end..cuts[at].start])
        };
        while hi <= last && fits_until(hi) {
            lo = hi;
            if hi == last { break; }
            hi = (hi + hi - start).min(last);
        }
        while hi > lo + 1 {
            let mid = (lo + hi) / 2;
            if fits_until(mid) { lo = mid; } else { hi = mid; }
        }
        if lo == start { return None; } // one word or a protected change cannot fit
        boundaries.push(lo);
        start = lo;
    }
    for i in 1..boundaries.len() - 1 {
        let begin = boundaries[i - 1];
        let end = boundaries[i + 1];
        let pair = |at: usize| (&text[cuts[begin].end..cuts[at].start], &text[cuts[at].end..cuts[end].start]);
        let mut choices: Vec<_> = (begin + 1..=boundaries[i]).map(|at| {
            let (left, right) = pair(at);
            (break_penalty(left, right), at)
        }).collect();
        choices.sort_unstable();
        for (_, at) in choices.into_iter().take(4) {
            if at == boundaries[i] { break; }
            let (left, right) = pair(at);
            if fits(right) && fits(left) {
                boundaries[i] = at;
                break;
            }
        }
    }
    Some(boundaries.windows(2).map(|p| cuts[p[0]].end..cuts[p[1]].start).collect())
}

/// Packs a shared set of 1–2 line cues. The same words can wrap differently in each output.
/// Keep the first cue's slide id and carry spelling corrections to their new offsets.
pub fn reflow_song(mut song: pb::SongProposal, stage: &Library, auto: &[(Kind, String)], measure: &mut renderer::Measure) -> pb::SongProposal {
    if song.authored_breaks { return song; }
    let Some(draft) = &song.presentation else { return song; };
    // The words and their translations share an authored row boundary. The
    // plain-text reflow below can neither split nor combine a single column.
    if !draft.liturgy_screen_id.is_empty() || draft.groups.iter().flat_map(|g| &g.slides).any(|s| s.lyric_languages.is_some()) {
        return song;
    }
    let mut doc = api::convert::presentation_back(draft);
    let kind = if doc.library == "Ayat" { Kind::Scripture } else { Kind::Lyrics };
    let mut relocated = HashMap::new();
    let mut anchors = HashMap::<&str, Vec<Range<usize>>>::new();
    for c in song.corrections.iter_mut().chain(song.review.iter_mut().flat_map(|r| &mut r.suggestions)) {
        if c.element != 0 { continue; }
        let spaces = shared_spaces(&c.before, &c.after);
        trim_record(&mut c.before, &mut c.after, spaces);
        c.at += spaces.0 as u32;
    }
    for (records, applied) in [(song.corrections.as_slice(), true), (song.review.as_ref().map_or(&[][..], |r| r.suggestions.as_slice()), false)] {
        for c in records {
            let body = if applied { &c.after } else { &c.before };
            if c.element != 0 || body.is_empty() { continue; }
            let start = c.at as usize;
            anchors.entry(&c.slide_id).or_default().push(start..start + body.len());
        }
    }
    for group in &mut doc.groups {
        let Some(first) = group.slides.first() else { continue; };
        let boxes = lyric_boxes(first, kind, stage, auto);
        let mut issues = BTreeSet::new();
        let mut slides: Vec<Slide> = Vec::new();
        let mut previous_whole = false;
        for slide in std::mem::take(&mut group.slides) {
            let [Element::Text(line)] = slide.elements.as_slice() else {
                previous_whole = false;
                slides.push(slide);
                continue;
            };
            let parts = cue_parts(&line.text, &boxes, anchors.get(slide.id.as_str()).map_or(&[], Vec::as_slice), measure)
                .unwrap_or_else(|| {
                    issues.extend(boxes.iter().filter(|b| !b.fits_cue(&line.text, measure)).map(|b| b.screen));
                    vec![0..line.text.len()]
                });
            // Never take a fragment from a long line into a different phrase.
            let combine = previous_whole && parts.len() == 1;
            previous_whole = parts.len() == 1;
            for (n, part) in parts.into_iter().enumerate() {
                let body = &line.text[part.clone()];
                let positions = relocated.entry(slide.id.clone()).or_insert_with(Vec::new);
                if combine && let Some(previous) = slides.last_mut()
                    && let [Element::Text(text)] = previous.elements.as_mut_slice()
                    && !text.text.contains('\n')
                {
                    let joined = format!("{}\n{body}", text.text);
                    if boxes.iter().all(|b| b.fits_cue(&joined, measure)) {
                        positions.push((part, previous.id.clone(), text.text.len() as u32 + 1));
                        text.text = joined;
                        continue;
                    }
                }
                let mut output = slide.clone();
                if n > 0 { output.id = api::new_id(); }
                if let Element::Text(t) = &mut output.elements[0] { t.text = body.to_owned(); }
                positions.push((part, output.id.clone(), 0));
                slides.push(output);
            }
        }
        group.slides = slides;
        song.fit_issues.extend(issues.into_iter().map(|screen| pb::LyricFitIssue {
            group_id: group.id.clone(),
            screen: screen.to_owned(),
        }));
    }
    drop(anchors);
    for c in &mut song.corrections {
        if let Some(positions) = relocated.get(&c.slide_id)
            && let Some((range, id, prefix)) = positions.iter().find(|(r, _, _)| r.contains(&(c.at as usize)))
        {
            c.slide_id.clone_from(id);
            c.at = c.at - range.start as u32 + prefix;
        }
    }
    if let Some(review) = &mut song.review {
        review.suggestions.retain_mut(|c| {
            let Some((range, id, prefix)) = relocated.get(&c.slide_id).and_then(|positions| positions
                .iter().find(|(range, _, _)| range.contains(&(c.at as usize))
                    && c.at as usize + c.before.len() <= range.end))
            else { return false; };
            c.slide_id.clone_from(id);
            c.at = c.at - range.start as u32 + prefix;
            true
        });
    }
    song.presentation = Some(api::convert::presentation(&doc));
    song
}

/// Measure an existing song without merging any of its authored cues or rewriting its words.
fn split_saved_lyrics(doc: &mut Presentation, stage: &Library, auto: &[(Kind, String)], measure: &mut renderer::Measure, selected: Option<&[pb::LyricSplit]>) -> (Vec<pb::LyricSplit>, Vec<pb::LyricFitIssue>) {
    let mut splits = Vec::new();
    let mut issues = Vec::new();
    for group in &mut doc.groups {
        let mut screens = BTreeSet::new();
        let mut fitted = Vec::new();
        for slide in std::mem::take(&mut group.slides) {
            if !slide.enabled || selected.is_some_and(|s| !s.iter().any(|pick| pick.slide_id == slide.id)) {
                fitted.push(slide);
                continue;
            }
            let boxes = lyric_boxes(&slide, Kind::Lyrics, stage, auto);
            let [Element::Text(t)] = slide.elements.as_slice() else {
                if let Some(text) = main_text(&slide, Kind::Lyrics) {
                    screens.extend(boxes.iter().filter(|b| !b.readable(&text.text, measure)).map(|b| b.screen));
                }
                fitted.push(slide);
                continue;
            };
            let text = t.text.as_str();
            let can_split = slide.completion.is_none() && slide.source_text.is_none()
                && doc.reference.as_ref().is_none_or(|r| r.places.iter().all(|place| place.slide_id != slide.id));
            let mut parts = Vec::new();
            let mut start = 0;
            let mut previous = None;
            if can_split {
                for end in text.match_indices('\n').map(|(at, _)| at).chain(std::iter::once(text.len())) {
                    if let Some(last) = previous
                        && !text[start..last].trim().is_empty()
                        && !text[last + 1..end].trim().is_empty()
                        && boxes.iter().any(|b| !b.fits_cue(&text[start..end], measure))
                    {
                        parts.push(start..last);
                        start = last + 1;
                    }
                    previous = Some(end);
                }
            }
            parts.push(start..text.len());
            let protected: Option<Vec<_>> = doc.spelling.corrections.iter().enumerate()
                .filter(|(_, c)| c.slide_id == slide.id && c.element == 0 && !c.undone)
                .map(|(index, c)| {
                    let at = c.at as usize;
                    let found = if text.get(at..).is_some_and(|s| s.starts_with(&c.after)) { at }
                        else { text.match_indices(&c.after).map(|(i, _)| i).min_by_key(|i| i.abs_diff(at))? };
                    let spaces = shared_spaces(&c.before, &c.after);
                    Some((index, found + spaces.0..found + c.after.len() - spaces.1, spaces))
                }).collect();
            if can_split && let Some(protected) = &protected {
                parts = parts.into_iter().flat_map(|range| {
                    let within: Vec<_> = protected.iter().filter(|(_, r, _)| range.start <= r.start && r.end <= range.end)
                        .map(|(_, r, _)| r.start - range.start..r.end - range.start).collect();
                    let part = &text[range.clone()];
                    cue_parts(part, &boxes, &within, measure).unwrap_or_else(|| vec![0..part.len()]).into_iter()
                        .map(move |r| range.start + r.start..range.start + r.end)
                }).collect();
            }
            let anchors: Option<Vec<_>> = protected.and_then(|spans| spans.into_iter().map(|(index, r, spaces)| {
                let part = parts.iter().position(|p| p.start <= r.start && r.end <= p.end)?;
                Some((index, part, r.start - parts[part].start, spaces))
            }).collect());
            let Some(anchors) = anchors.filter(|_| parts.len() > 1) else {
                screens.extend(boxes.iter().filter(|b| !b.fits_cue(text, measure)).map(|b| b.screen));
                fitted.push(slide);
                continue;
            };
            splits.push(pb::LyricSplit {
                slide_id: slide.id.clone(),
                offsets: parts.iter().take(parts.len() - 1).map(|r| r.end as u32).collect(),
            });
            let ids: Vec<_> = std::iter::once(slide.id.clone())
                .chain((1..parts.len()).map(|_| api::new_id())).collect();
            for (index, part, at, spaces) in anchors {
                let c = &mut doc.spelling.corrections[index];
                trim_record(&mut c.before, &mut c.after, spaces);
                c.slide_id.clone_from(&ids[part]);
                c.at = at as u32;
            }
            let decisions: Vec<_> = doc.spelling.rejected.iter().filter(|r| r.slide_id == slide.id && r.element == 0).cloned().collect();
            for (i, (id, range)) in ids.into_iter().zip(parts).enumerate() {
                let lines = &text[range];
                screens.extend(boxes.iter().filter(|b| !b.fits_cue(lines, measure)).map(|b| b.screen));
                let mut part = slide.clone();
                part.id = id;
                if i > 0 {
                    part.label.clear();
                    part.notes.clear();
                    part.actions.retain(|a| matches!(a, Action::AudienceLook { .. } | Action::StageLayout { .. } | Action::SlideDestination { .. }));
                    doc.spelling.rejected.extend(decisions.iter().cloned().map(|mut d| {
                        d.slide_id.clone_from(&part.id);
                        d
                    }));
                }
                let Element::Text(t) = &mut part.elements[0] else { unreachable!("one lyric text box") };
                t.text = lines.to_owned();
                fitted.push(part);
            }
        }
        group.slides = fitted;
        issues.extend(screens.into_iter().map(|screen| pb::LyricFitIssue { group_id: group.id.clone(), screen: screen.into() }));
    }
    (splits, issues)
}

fn kind_pb(k: Kind) -> pb::ContentKind {
    match k {
        Kind::FullPicture => pb::ContentKind::FullPicture,
        Kind::Lyrics => pb::ContentKind::Lyrics,
        Kind::Scripture => pb::ContentKind::Scripture,
        Kind::Presentation => pb::ContentKind::Presentation,
    }
}

/// Every slide that shows something, with its kind and the look it shows in: its own choice when it
/// names a look of the library, else the one its kind gets.
fn each_slide<'a>(
    docs: &'a api::Library,
    looks: &'a [String],
    auto: &'a [(Kind, String)],
) -> impl Iterator<Item = (&'a Presentation, &'a Slide, Kind, Option<&'a str>, bool)> + 'a {
    docs.presentations().flat_map(move |e| {
        let p: &'a Presentation = &e.doc;
        p.groups.iter().flat_map(|g| &g.slides).filter_map(move |s| {
            let k = engine::kind::kind(p, s)?;
            let own = s.actions.iter().find_map(|a| match a {
                Action::AudienceLook { name } if looks.contains(name) => Some(name.as_str()),
                _ => None,
            });
            let look = own.or_else(|| auto.iter().find(|(x, _)| *x == k).map(|(_, n)| n.as_str()));
            Some((p, s, k, look, own.is_some()))
        })
    })
}

/// The text box a look styles: the verse of a scripture slide (its last box), else the first.
fn main_text(s: &Slide, k: Kind) -> Option<&TextBox> {
    let mut boxes = s.elements.iter().filter_map(|e| match e {
        Element::Text(t) if !t.text.trim().is_empty() => Some(t),
        _ => None,
    });
    if k == Kind::Scripture {
        let mut fallback = None;
        for t in boxes {
            if t.name == engine::bible::VERSE_BOX { return Some(t); }
            if t.name != engine::bible::REFERENCE_BOX { fallback = Some(t); }
        }
        fallback
    } else { boxes.next() }
}

#[derive(Default)]
struct Count {
    own: u32,
    auto: u32,
    presentations: BTreeSet<String>,
    per_presentation: BTreeMap<(String, String), u32>, // (name, id) -> slides
    styles: BTreeSet<(String, i32)>,
    places: BTreeSet<[i32; 4]>,
    longest: Option<pb::SampleText>,
    most: Option<pb::SampleText>,
}

pub fn usage(docs: &api::Library, looks: &[String], auto: &[(Kind, String)], fonts: Vec<String>, m: &mut renderer::Measure) -> pb::Usage {
    let mut counts: HashMap<&str, Count> = HashMap::new();
    let mut kinds: BTreeMap<Kind, u32> = BTreeMap::new();
    let mut used: BTreeSet<String> = fonts.into_iter().collect();
    let mut names: BTreeSet<String> = m.family_names().collect();
    names.insert(engine::cutover::STAGE_FONT.to_owned());
    names.extend(curated().iter().map(|(name, _)| name.clone()));
    for (p, s, k, look, own) in each_slide(docs, looks, auto) {
        *kinds.entry(k).or_default() += 1;
        for e in &s.elements {
            if let Element::Text(t) = e
                && !t.font.is_empty()
            {
                used.insert(t.font.clone());
            }
        }
        let Some(look) = look else { continue };
        let c = counts.entry(look).or_default();
        if own { c.own += 1 } else { c.auto += 1 }
        c.presentations.insert(p.id.clone());
        *c.per_presentation.entry((p.name.clone(), p.id.clone())).or_default() += 1;
        if !matches!(k, Kind::Lyrics | Kind::Scripture) {
            continue;
        }
        let Some(t) = main_text(s, k) else { continue };
        c.styles.insert((t.font.clone(), t.size.round() as i32));
        c.places.insert(t.rect.map(|v| v.round() as i32));
        if k == Kind::Lyrics && p.library.eq_ignore_ascii_case("song") {
            let lines: Vec<&str> = t.text.lines().map(str::trim).filter(|l| !l.is_empty()).collect();
            let longest = lines.iter().map(|l| l.chars().count()).max().unwrap_or(0) as u32;
            let sample = |count: u32| Some(pb::SampleText { presentation: p.name.clone(), text: t.text.clone(), count });
            if c.longest.as_ref().is_none_or(|x| longest > x.count) {
                c.longest = sample(longest);
            }
            // a song slide, not a paragraph of announcements
            if longest < 60 && c.most.as_ref().is_none_or(|x| lines.len() as u32 > x.count) {
                c.most = sample(lines.len() as u32);
            }
        }
    }
    let looks = looks
        .iter()
        .map(|name| {
            let c = counts.remove(name.as_str()).unwrap_or_default();
            // a presentation to step through: about ten of its slides use the look
            let typical = c.per_presentation.iter().min_by_key(|(_, n)| (**n as i64 - 10).abs()).map(|((_, id), _)| id.clone()).unwrap_or_default();
            pb::LookUsage {
                name: name.clone(),
                own: c.own,
                auto: c.auto,
                presentations: c.presentations.len() as u32,
                auto_kind: auto.iter().find(|(_, n)| n == name).map_or(pb::ContentKind::Unspecified, |(k, _)| kind_pb(*k)) as i32,
                styles: c.styles.len() as u32,
                places: c.places.len() as u32,
                longest: c.longest,
                most_lines: c.most,
                typical,
            }
        })
        .collect();
    pb::Usage {
        looks,
        kinds: kinds.into_iter().map(|(k, n)| pb::KindCount { kind: kind_pb(k) as i32, slides: n }).collect(),
        fonts: names
            .into_iter()
            .chain(used.iter().cloned())
            .collect::<BTreeSet<_>>()
            .into_iter()
            .map(|name| {
                let installed = m.has_family(&crate::slides::font_family(&name).0);
                let group = curated().iter().find(|(n, _)| *n == name).map_or(pb::FontGroup::Unspecified, |(_, g)| *g);
                pb::FontInfo { used: used.contains(&name), group: group as i32, name, installed }
            })
            .collect(),
        masks: Vec::new(),
    }
}

/// myPresenter's own fonts and what each suits: ui/assets/fonts/curated/fonts.json, and the bundled Noto Sans.
fn curated() -> &'static [(String, pb::FontGroup)] {
    static FONTS: std::sync::OnceLock<Vec<(String, pb::FontGroup)>> = std::sync::OnceLock::new();
    FONTS.get_or_init(|| {
        #[derive(serde::Deserialize)]
        struct Manifest { families: Vec<Family> }
        #[derive(serde::Deserialize)]
        struct Family { family: String, group: String }
        let manifest: Manifest = serde_json::from_str(include_str!("../../ui/assets/fonts/curated/fonts.json"))
            .expect("fonts.json");
        let group = |g: &str| match g {
            "titles" => pb::FontGroup::Titles,
            "verses" => pb::FontGroup::Verses,
            _ => pb::FontGroup::Lyrics,
        };
        std::iter::once(("Noto Sans".to_owned(), pb::FontGroup::Lyrics))
            .chain(manifest.families.into_iter().map(|f| (f.family, group(&f.group))))
            .collect()
    })
}

/// Font samples have a thread of their own: the picker asks for its visible rows while the editors'
/// thread may be counting the library. `system_fonts` as the renderer's.
pub fn spawn_font_samples(system_fonts: bool) -> std::sync::mpsc::SyncSender<(pb::FontSamples, api::Reply)> {
    let (tx, rx) = std::sync::mpsc::sync_channel::<(pb::FontSamples, api::Reply)>(8);
    std::thread::Builder::new()
        .name("font samples".into())
        .spawn(move || {
            let mut measure: Option<renderer::Measure> = None;
            for (request, reply) in rx {
                if reply.is_closed() { continue; }
                let m = measure.get_or_insert_with(|| {
                    renderer::Measure::new(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), system_fonts)
                });
                let samples = request.fonts.iter()
                    .map(|font| pb::FontSamplePicture { font: font.clone(), png: font_sample(m, font, &request) })
                    .collect();
                let _ = reply.send(Ok(pb::response::Result::FontSamples(pb::FontSamplePictures { samples })));
            }
        })
        .expect("font samples thread");
    tx
}

/// The first line of the request's text (or the font's name) in `font`, white on transparent, as a PNG.
/// A font the booth does not have shows in the fallback font, as the screens would show it.
pub fn font_sample(m: &mut renderer::Measure, font: &str, r: &pb::FontSamples) -> Vec<u8> {
    use tiny_skia::{FillRule, Paint, PathBuilder, Pixmap, Transform};
    let height = r.height.clamp(8, 160);
    let line = r.text.lines().map(str::trim).find(|l| !l.is_empty()).unwrap_or(font);
    let line: String = line.chars().take(48).collect();
    let (family, bold, italic) = crate::slides::font_family(font);
    let (path, [w, h]) = m.line_path(&line, &family, bold || r.bold, italic || r.italic, height as f32 / 1.4);
    let width = (w.ceil() as u32).clamp(1, r.max_width.clamp(16, 2048));
    let Some(mut pixmap) = Pixmap::new(width, height) else { return Vec::new() };
    let mut b = PathBuilder::new();
    for el in path.elements() {
        use renderer::kurbo::PathEl;
        let f = |p: renderer::kurbo::Point| (p.x as f32, p.y as f32);
        match *el {
            PathEl::MoveTo(a) => { let (x, y) = f(a); b.move_to(x, y) }
            PathEl::LineTo(a) => { let (x, y) = f(a); b.line_to(x, y) }
            PathEl::QuadTo(c, a) => { let ((cx, cy), (x, y)) = (f(c), f(a)); b.quad_to(cx, cy, x, y) }
            PathEl::CurveTo(c1, c2, a) => {
                let ((ax, ay), (bx, by), (x, y)) = (f(c1), f(c2), f(a));
                b.cubic_to(ax, ay, bx, by, x, y)
            }
            PathEl::ClosePath => b.close(),
        }
    }
    if let Some(path) = b.finish() {
        let mut paint = Paint::default();
        paint.set_color_rgba8(255, 255, 255, 255);
        let down = Transform::from_translate(0.0, ((height as f32 - h) / 2.0).round());
        pixmap.fill_path(&path, &paint, FillRule::Winding, down, None);
    }
    let pixels: Vec<u8> = pixmap.data().chunks_exact(4).flat_map(|p| [255, p[3]]).collect();
    let mut png = Vec::new();
    use image::ImageEncoder;
    match image::codecs::png::PngEncoder::new(&mut png).write_image(&pixels, width, height, image::ExtendedColorType::La8) {
        Ok(()) => png,
        Err(_) => Vec::new(),
    }
}

/// A prop picture that darkens the frame's edges (the church's LED slicing vignettes): the box of its
/// pixels that are less than half dark, in slide pixels. None for a picture without such a hole.
fn mask(name: &str, path: &str, rect: [f32; 4]) -> Option<pb::MaskInfo> {
    let img = image::open(path).ok()?.to_rgba8();
    let (w, h) = img.dimensions();
    let (mut x0, mut y0, mut x1, mut y1) = (u32::MAX, u32::MAX, 0, 0);
    for (x, y, p) in img.enumerate_pixels() {
        if p[3] < 128 {
            (x0, y0, x1, y1) = (x0.min(x), y0.min(y), x1.max(x), y1.max(y));
        }
    }
    // a picture that is clear nowhere, or everywhere, masks nothing
    if x0 > x1 || (x0 == 0 && y0 == 0 && x1 + 1 == w && y1 + 1 == h) {
        return None;
    }
    let (sx, sy) = (rect[2] / w as f32, rect[3] / h as f32);
    Some(pb::MaskInfo {
        name: name.to_owned(),
        path: path.to_owned(),
        half: vec![rect[0] + x0 as f32 * sx, rect[1] + y0 as f32 * sy, rect[0] + (x1 + 1) as f32 * sx, rect[1] + (y1 + 1) as f32 * sy],
    })
}

/// How the text of the look's lyric and scripture slides fits `fit.box` at its size (no shrinking):
/// the lines each takes as rendering breaks them at the box's width, against the lines the box holds.
pub fn text_fit(docs: &api::Library, looks: &[String], auto: &[(Kind, String)], fit: &pb::FitText, m: &mut renderer::Measure) -> pb::TextFit {
    let b = fit.r#box.clone().unwrap_or_default();
    let (rect, size) = (b.rect.get(2..4).map_or([1440.0, 174.0], |r| [r[0], r[1]]), if b.size > 0.0 { b.size } else { 50.0 });
    let (family, bold, italic) = crate::slides::font_family(&b.font);
    let line_height = size * 1.15; // renderer text layout: LineHeight 1.15 of the size
    let holds = ((rect[1] / line_height).floor() as u32).max(1);
    let mut out = pb::TextFit { lines: holds, ..Default::default() };
    let mut seen: HashMap<String, u32> = HashMap::new(); // the same text on many slides is measured once
    for (_, s, k, look, _) in each_slide(docs, looks, auto) {
        if look != Some(fit.look.as_str()) || !matches!(k, Kind::Lyrics | Kind::Scripture) {
            continue;
        }
        let Some(t) = main_text(s, k) else { continue };
        let text = if b.all_caps { t.text.to_uppercase() } else { t.text.clone() };
        let authored = text.lines().filter(|l| !l.trim().is_empty()).count() as u32;
        let lines = *seen.entry(text.clone()).or_insert_with(|| m.lines(text.trim(), &family, b.bold || bold, b.italic || italic, size, rect[0]) as u32);
        out.slides += 1;
        if lines > holds {
            out.cut += 1;
        } else if lines > authored {
            out.wrap += 1;
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use engine::model::{Group, Look, Screen, ScreenLook, TextScale};

    #[test]
    fn own_fonts_are_grouped_and_drawn_by_the_booth() {
        let mut m = renderer::Measure::new(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let u = usage(&api::Library::default(), &[], &[], vec!["Gill Sans MT".into()], &mut m);
        let info = |name: &str| u.fonts.iter().find(|f| f.name == name).unwrap_or_else(|| panic!("{name} missing"));
        for (name, group) in [("Montserrat", pb::FontGroup::Lyrics), ("Noto Sans", pb::FontGroup::Lyrics),
            ("Bebas Neue", pb::FontGroup::Titles), ("Newsreader 72pt", pb::FontGroup::Verses), ("Plus Jakarta Sans", pb::FontGroup::Lyrics)] {
            assert!(info(name).installed && !info(name).used, "{name} is on every booth");
            assert_eq!(info(name).group(), group, "{name}");
        }
        let gill = info("Gill Sans MT");
        assert!(gill.used && !gill.installed && gill.group() == pb::FontGroup::Unspecified);
        let request = pb::FontSamples { text: "Kasih karunia\nkedua".into(), height: 40, max_width: 300, ..Default::default() };
        let mut picture = |font: &str| image::load_from_memory(&font_sample(&mut m, font, &request)).unwrap().to_luma_alpha8();
        let (montserrat, anton, missing) = (picture("Montserrat"), picture("Anton"), picture("Gill Sans MT"));
        assert_eq!(montserrat.height(), 40);
        assert!(montserrat.width() <= 300 && montserrat.width() > 100, "{}", montserrat.width());
        let ink = |p: &image::GrayAlphaImage| p.pixels().filter(|p| p[1] > 128).count();
        assert!(ink(&montserrat) > 200);
        assert_ne!(montserrat.as_raw(), anton.as_raw());
        assert_ne!(montserrat.as_raw(), missing.as_raw(), "a missing font shows in the fallback font");
        let bold = font_sample(&mut m, "Montserrat", &pb::FontSamples { bold: true, ..request.clone() });
        assert!(ink(&image::load_from_memory(&bold).unwrap().to_luma_alpha8()) > ink(&montserrat));
    }

    #[test]
    fn draft_verse_uses_limiting_visible_output_and_preserves_reference() {
        let mut measure = renderer::Measure::new(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let field = |name: &str, text: &str, width, height| Element::Text(TextBox {
            name: name.into(), text: text.into(), size: 42., rect: [0., 0., width, height], ..Default::default()
        });
        let text = "16 Allah mencintai dunia ini sedemikian rupa, sampai Ia sendiri memberikan Anak-Nya yang tunggal kepada kita.";
        let verse = Slide { size: [1920., 1080.], elements: vec![
            field(engine::bible::VERSE_BOX, text, 1800., 840.),
            field(engine::bible::REFERENCE_BOX, "Yohanes 3:16", 1800., 100.),
        ], ..Default::default() };
        let screen = |id: &str| Screen { id: id.into(), name: id.into(), width: 1920, height: 1080, ..Default::default() };
        let mut row = ScreenLook { screen_id: "Stream".into(), foreground: true, template: Some(Slide {
            size: verse.size, elements: vec![field("", "", 710., 190.)], ..Default::default()
        }), design: Some(engine::model::ScreenDesign { minimum_text_percent: Some(100), ..Default::default() }),
            ..Default::default()
        };
        let mut fit = |row: ScreenLook| {
            let look = Look { screens: vec![row], ..Default::default() };
            let preset = pb::DisplayPreset { look: Some(api::convert::card_look(&look)), ..Default::default() };
            verse_fit(&api::convert::slide(&verse), Some(&preset), vec![screen("LED"), screen("Stream")], &mut measure).unwrap()
        };
        let result = fit(row.clone());
        assert!((2..=6).contains(&result.verse_parts), "{result:?}");
        assert_eq!(result.constrained_screens, ["Stream"]);
        row.foreground = false;
        assert_eq!(fit(row.clone()).verse_parts, 1);
        row.foreground = true;
        row.template.as_mut().unwrap().elements = vec![field("", "", 710., 75.)];
        assert_eq!(fit(row).verse_parts, 0, "no room for the reference and a line of text");
        assert!(verse_fit(&pb::Slide::default(), None, vec![], &mut measure).is_err());
    }

    #[test]
    fn a_tall_stage_box_keeps_the_two_line_limit_at_the_rendered_size() {
        let mut measure = renderer::Measure::new(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let text = "From the valley to the hills we sing together";
        let size = 54.;
        let width = (300..1000).step_by(10).map(|w| w as f32).find(|&w| {
            measure.lines(text, "", false, false, size, w) == 3 &&
                measure.lines(text, "", false, false, size * 0.85, w) == 2
        }).expect("a width where the minimum size hides a third line");
        let stage = LyricBox {
            minimum: 0.85, slot: VerseSlot::Body, screen: "Stage", x: 1., y: 1.,
            style: TextBox { rect: [0., 0., width, 420.], size, ..Default::default() },
        };
        assert!(!stage.fits_cue(text, &mut measure));
        let parts = cue_parts(text, &[stage], &[], &mut measure).unwrap();
        assert_eq!(parts.len(), 2);
        assert_eq!(parts.iter().map(|r| &text[r.clone()]).collect::<Vec<_>>().join(" "), text);
    }

    #[test]
    fn reflow_uses_the_narrowest_visible_screen_and_keeps_corrections_on_the_combined_slide() {
        let line = |id: &str, text: &str| Slide {
            id: id.into(),
            size: [1280.0, 720.0],
            elements: vec![Element::Text(TextBox {
                rect: [0.0, 0.0, 1100.0, 150.0],
                size: 50.0,
                scale: TextScale::Fixed,
                text: text.into(),
                ..Default::default()
            })],
            ..Default::default()
        };
        let mut narrow = line("template", "");
        if let Element::Text(t) = &mut narrow.elements[0] { t.rect[3] = 70.0; }
        let mut stage = Library {
            screens: vec![Screen { id: "bc".into(), name: "Broadcast".into(), width: 1280, height: 720, ..Default::default() }],
            looks: vec![Look { name: "Lirik".into(), screens: vec![ScreenLook {
                screen_id: "bc".into(), foreground: true, template: Some(narrow), ..Default::default()
            }], ..Default::default() }],
            ..Default::default()
        };
        let song = pb::SongProposal {
            presentation: Some(api::convert::presentation(&Presentation {
                library: "Song".into(),
                groups: vec![Group { id: "v1".into(), slides: vec![line("s1", "Satu"), line("s2", "Dua")], ..Default::default() }],
                ..Default::default()
            })),
            corrections: vec![pb::Correction { slide_id: "s2".into(), ..Default::default() }],
            ..Default::default()
        };
        let auto = [(Kind::Lyrics, "Lirik".into())];
        let mut measure = renderer::Measure::new(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let split = reflow_song(song.clone(), &stage, &auto, &mut measure);
        assert_eq!(split.presentation.unwrap().groups[0].slides.len(), 2);
        assert!(split.fit_issues.is_empty());
        stage.looks[0].screens[0].foreground = false;
        let combined = reflow_song(song, &stage, &auto, &mut measure);
        assert_eq!(combined.presentation.unwrap().groups[0].slides.len(), 1);
        assert_eq!((&*combined.corrections[0].slide_id, combined.corrections[0].at), ("s1", 5));
    }

    #[test]
    fn saved_fit_keeps_authored_breaks_and_moves_the_spelling_record() {
        let slide = |id: &str, text: &str| Slide {
            id: id.into(),
            enabled: true,
            size: [1280.0, 720.0],
            elements: vec![Element::Text(TextBox {
                rect: [0.0, 0.0, 1100.0, 70.0],
                size: 50.0,
                scale: TextScale::Fixed,
                text: text.into(),
                ..Default::default()
            })],
            ..Default::default()
        };
        let mut first = slide("first", "Damai-Mu\nKau baiki");
        first.notes = "Stage direction".into();
        first.actions.push(Action::Timer { name: "Waktu".into() });
        let mut later = slide("later", "Tetap di sini");
        later.label = "Manual break".into();
        let mut doc = Presentation {
            verified: true,
            groups: vec![Group { id: "v1".into(), slides: vec![first, later], ..Default::default() }],
            ..Default::default()
        };
        doc.spelling.corrections.push(engine::model::Correction {
            id: 1, slide_id: "first".into(), at: 9, before: "Engkau".into(), after: "Kau".into(), ..Default::default()
        });
        let stage = Library { screens: vec![Screen { name: "Broadcast".into(), width: 1280, height: 720, ..Default::default() }], ..Default::default() };
        let mut measure = renderer::Measure::new(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let (splits, issues) = split_saved_lyrics(&mut doc, &stage, &[], &mut measure, None);
        assert_eq!(splits, [pb::LyricSplit { slide_id: "first".into(), offsets: vec![8] }]);
        assert!(issues.is_empty());
        let slides = &doc.groups[0].slides;
        assert_eq!(slides.len(), 3);
        assert_eq!((&*slides[0].id, &*slides[0].notes, slides[0].actions.len()), ("first", "Stage direction", 1));
        assert!(slides[1].notes.is_empty() && slides[1].actions.is_empty());
        assert_eq!((&*slides[2].id, &*slides[2].label), ("later", "Manual break"));
        assert_eq!((doc.spelling.corrections[0].slide_id.as_str(), doc.spelling.corrections[0].at), (slides[1].id.as_str(), 0));
        assert!(doc.verified);
        assert!(split_saved_lyrics(&mut doc, &stage, &[], &mut measure, None).0.is_empty());
        engine::spelling::net::undo(&mut doc, &[1]).unwrap();
        assert_eq!(main_text(&doc.groups[0].slides[1], Kind::Lyrics).unwrap().text, "Engkau baiki");
    }

    #[test]
    fn a_pause_is_a_valid_break_even_when_the_comma_was_added_during_review() {
        let mut measure = renderer::Measure::new(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let words = "Yang paling berharga, yang paling mulia";
        let field = |width| LyricBox {
            minimum: 0.85, slot: VerseSlot::Body, screen: "Stage", x: 1., y: 1.,
            style: TextBox { rect: [0., 0., width, 200.], size: 44., scale: TextScale::Fixed, ..Default::default() },
        };
        let width = (240..850).step_by(10).map(|w| w as f32).find(|&w| {
            field(w).fits_cue("Yang paling berharga, yang", &mut measure)
                && field(w).fits_cue("yang paling mulia\nHari ini", &mut measure)
                && !field(w).fits_cue(words, &mut measure)
        }).unwrap();
        let line = |id: &str, text: &str| Slide {
            id: id.into(), enabled: true, size: [1280., 720.],
            elements: vec![Element::Text(TextBox { text: text.into(), ..field(width).style })],
            ..Default::default()
        };
        let mut doc = Presentation {
            library: "Song".into(),
            groups: vec![Group { id: "bridge".into(), slides: vec![line("first", words), line("next", "Hari ini")], ..Default::default() }],
            ..Default::default()
        };
        let correction = pb::Correction {
            id: 1, slide_id: "first".into(), at: 12, before: "berharga ".into(), after: "berharga, ".into(), ..Default::default()
        };
        let draft = pb::SongProposal {
            presentation: Some(api::convert::presentation(&doc)), corrections: vec![correction.clone()],
            review: Some(pb::LyricReview { suggestions: vec![pb::Correction {
                slide_id: "first".into(), before: " yang".into(), after: " dan".into(),
                at: words.find(" yang").unwrap() as u32, ..Default::default()
            }], ..Default::default() }),
            ..Default::default()
        };
        let stage = Library::default();
        let result = reflow_song(draft.clone(), &stage, &[], &mut measure);
        let fitted = api::convert::presentation_back(result.presentation.as_ref().unwrap());
        let lines = |song: &Presentation| song.groups[0].slides.iter()
            .map(|s| main_text(s, Kind::Lyrics).unwrap().text.clone()).collect::<Vec<_>>();
        assert!(result.fit_issues.is_empty());
        assert_eq!(lines(&fitted), ["Yang paling berharga,", "yang paling mulia", "Hari ini"]);
        let c = &result.corrections[0];
        assert_eq!((c.at, c.after.as_str(), c.before.as_str()), (12, "berharga,", "berharga"));
        let suggestion = &result.review.unwrap().suggestions[0];
        assert_eq!(suggestion.slide_id, fitted.groups[0].slides[1].id);
        assert_eq!((suggestion.at, suggestion.before.as_str(), suggestion.after.as_str()), (0, "yang", "dan"));
        let authored = pb::SongProposal { authored_breaks: true, ..draft };
        assert_eq!(reflow_song(authored.clone(), &stage, &[], &mut measure), authored);
        doc.spelling.corrections.push(api::convert::correction_back(&correction));
        let (splits, issues) = split_saved_lyrics(&mut doc, &stage, &[], &mut measure, None);
        assert_eq!(splits[0].offsets, [words.find(" yang").unwrap() as u32]);
        assert!(issues.is_empty());
        assert_eq!(lines(&doc), lines(&fitted));
        engine::spelling::net::undo(&mut doc, &[1]).unwrap();
        assert_eq!(lines(&doc), ["Yang paling berharga", "yang paling mulia", "Hari ini"]);
    }

    #[test]
    fn unpunctuated_cues_keep_introductions_together_without_a_third_slide() {
        let mut measure = renderer::Measure::new(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let line = "We sing in the morning";
        let field = |w| LyricBox { minimum: 0.85, slot: VerseSlot::Body, screen: "LED", x: 1., y: 1.,
            style: TextBox { rect: [0., 0., w, 70.], size: 44., scale: TextScale::Fixed, ..Default::default() } };
        let w = (300..700).step_by(10).map(|w| w as f32).find(|&w| {
            field(w).fits_cue("We sing in the", &mut measure) && field(w).fits_cue("in the morning", &mut measure)
                && !field(w).fits_cue(line, &mut measure)
        }).unwrap();
        let parts = cue_parts(line, &[field(w)], &[], &mut measure).unwrap();
        assert_eq!(parts.iter().map(|p| &line[p.clone()]).collect::<Vec<_>>(), ["We sing", "in the morning"]);
        assert!(cue_parts(line, &[field(w)], &[0..line.len()], &mut measure).is_none());
    }

    #[test]
    fn a_long_lyric_splits_at_readable_word_boundaries_and_retains_its_spelling_anchor() {
        let words = "Indah kasih-Mu bagi kami, kami memuji nama-Mu setiap hari";
        let text = TextBox {
            rect: [0.0, 0.0, 275.0, 65.0], size: 44.0, scale: TextScale::Fixed,
            text: words.into(), ..Default::default()
        };
        let song = pb::SongProposal {
            presentation: Some(api::convert::presentation(&Presentation {
                library: "Song".into(), groups: vec![Group { id: "v1".into(), slides: vec![Slide {
                    id: "line".into(), size: [1280.0, 720.0], elements: vec![Element::Text(text)], ..Default::default()
                }], ..Default::default() }], ..Default::default()
            })),
            corrections: vec![pb::Correction {
                slide_id: "line".into(), at: words.find("nama-Mu").unwrap() as u32, after: "nama-Mu".into(), ..Default::default()
            }],
            ..Default::default()
        };
        let mut measure = renderer::Measure::new(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let result = reflow_song(song, &Library::default(), &[], &mut measure);
        assert!(result.fit_issues.is_empty());
        let p = api::convert::presentation_back(&result.presentation.unwrap());
        let slides = &p.groups[0].slides;
        assert!(slides.len() > 2);
        assert_eq!(slides[0].id, "line");
        assert_eq!(slides.iter().map(|slide| main_text(slide, Kind::Lyrics).unwrap().text.as_str())
            .collect::<Vec<_>>().join(" "), words);
        let c = &result.corrections[0];
        let selected = slides.iter().find(|slide| slide.id == c.slide_id).unwrap();
        assert!(main_text(selected, Kind::Lyrics).unwrap().text[c.at as usize..].starts_with("nama-Mu"));
    }
}
