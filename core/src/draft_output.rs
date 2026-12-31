//! A private still of an editor draft. Use the actual screen compositor, including
//! shaping, alpha and Stage. Never send its cue, media or clock to the live show.
use crate::{segment::LiveSegment, show};
use api::{convert, library::error, pb};
use engine::model::{self as m, Screen};
use image::{
    ImageEncoder,
    codecs::png::{CompressionType, FilterType, PngEncoder},
};
use renderer::{AlphaMode, Renderer};
use std::{
    collections::HashMap,
    sync::{Arc, mpsc},
    time::{Duration, Instant},
};

/// A picture an editor asks for, drawn off air on a thread of its own.
pub enum Ask {
    Output { request: Box<pb::RenderOutput>, stage_fallback: Option<String> },
    Background { ask: pb::RenderBackground, on_air: bool },
}
pub struct Job {
    pub ask: Ask,
    pub screens: Vec<Screen>,
    /// The backgrounds the church made.
    pub backgrounds: Vec<background::Made>,
    pub reply: api::Reply,
}
// Remote previews must not keep the worker alive after the booth closes.
pub type PreviewWorker = std::sync::Weak<mpsc::SyncSender<Job>>;

#[derive(PartialEq)]
struct FileVersion {
    version: crate::check::Stamp,
    trim: Option<(u32, Option<u32>, bool)>,
}

/// Only the off-screen worker enables this. Track the files actually requested
/// by the compositor, including Stage stills, overlays and linked outputs.
/// A render may poll the compositor many times while waiting for one decoder.
#[derive(Default)]
pub(crate) struct DraftFiles {
    versions: HashMap<String, (u64, FileVersion)>,
    request: u64,
    retired: Vec<renderer::MediaId>,
}

impl DraftFiles {
    pub fn begin(&mut self, keep: impl Fn(&str) -> bool) {
        self.versions.retain(|key, _| keep(key));
        self.request += 1;
    }

    pub fn changed(&mut self, key: &str, file: &str, clip: Option<renderer::video::Clip>) -> bool {
        if self.versions.get(key).is_some_and(|v| v.0 == self.request) {
            return false;
        }
        let version = FileVersion {
            version: crate::check::stamp(file),
            trim: clip.map(|c| (c.start_ms, c.end_ms, c.looping)),
        };
        let changed = self.versions.get(key).is_some_and(|v| v.1 != version);
        self.versions.insert(key.to_owned(), (self.request, version));
        changed
    }

    pub fn requested(&self) -> impl Iterator<Item = &str> {
        self.versions.iter().filter_map(|(key, v)| (v.0 == self.request).then_some(key.as_str()))
    }

    pub fn retire(&mut self, id: renderer::MediaId) {
        self.retired.push(id);
    }

    pub fn release(&mut self, renderer: &mut Renderer) {
        for id in self.retired.drain(..) {
            renderer.unload(id);
        }
    }
}

pub fn spawn(system_fonts: bool) -> (mpsc::SyncSender<Job>, mpsc::Receiver<()>, std::thread::JoinHandle<()>) {
    let (sender, receiver) = mpsc::sync_channel::<Job>(4);
    let (started, ready) = mpsc::sync_channel(1);
    let thread = std::thread::Builder::new()
        .name("draft output".into())
        .spawn(move || {
            // Opening a device during Live can block driver work on the
            // presentation device too. Prepare it during booth startup.
            let mut state = Still::new(system_fonts);
            let _ = started.send(());
            crate::system::awaited_thread();
            loop {
                let Job { ask, screens, backgrounds, reply } = match receiver.recv_timeout(Duration::from_secs(45))
                {
                    Ok(job) => job,
                    Err(mpsc::RecvTimeoutError::Disconnected) => return,
                    Err(mpsc::RecvTimeoutError::Timeout) => {
                        state.release();
                        continue;
                    }
                };
                if reply.is_closed() {
                    continue;
                }
                let (request, stage_fallback) = match ask {
                    Ask::Output { request, stage_fallback } => (*request, stage_fallback),
                    Ask::Background { mut ask, on_air } => {
                        let card = ask.card.take();
                        if card.is_none() { state.lyric = None; }
                        if let Some(card) = card.filter(|card| state.lyric.as_ref().is_none_or(|(of, ..)| of != card)) {
                            match state.card_lyric(card, screens, &backgrounds) {
                                Ok(lyric) => state.lyric = Some(lyric),
                                Err(e) => { let _ = reply.send(Err(e)); continue; }
                            }
                        }
                        let lyric = state.lyric.as_ref().map(|(_, slide, width)| (slide, *width));
                        let picture = state.maker.draw(&mut state.renderer, &ask, &backgrounds, lyric)
                            .map(|picture| pb::BackgroundPicture { on_air, ..picture });
                        let _ = reply.send(picture.map(pb::response::Result::BackgroundPicture));
                        continue;
                    }
                };
                if let Some(plan) = request.plan.as_ref().filter(|plan| plan.page.is_none()) {
                    let _ = reply.send(song_plan(&request.title, plan).map(pb::response::Result::OutputPicture));
                    continue;
                }
                let result = prepare_with(&request, screens, backgrounds).and_then(|(mut show, screen)| {
                    // This draft can have different looks and a different default screen from Live.
                    show.stage_fallback = stage_fallback;
                    state.render(&show, &screen, &request, &reply)
                });
                let _ = reply.send(result.map(pb::response::Result::OutputPicture));
            }
        })
        .expect("draft output worker");
    (sender, ready, thread)
}

fn song_pages<'a>(title: &str, draft: &'a pb::SongPlanRequest) -> Result<Vec<engine::song_motion::Page<'a>>, pb::Error> {
    use engine::song_motion::Page;
    if draft.pages.len() > 4096 || draft.profile > 10 || title.len() > 4096
        || draft.pages.iter().map(|p| p.text.len() + p.section.len()).sum::<usize>() > 1024 * 1024
    {
        return Err(invalid("Invalid song preview."));
    }
    Ok(draft.pages.iter().map(|p| Page { section: &p.section, text: &p.text }).collect())
}

fn song_plan(title: &str, draft: &pb::SongPlanRequest) -> Result<pb::OutputPicture, pb::Error> {
    use engine::song_motion::plan;
    let pages = song_pages(title, draft)?;
    let cues = plan(title, &pages, draft.profile).into_iter().map(|cue| pb::SongCue {
        scene: crate::song_scenes::prepared(title, &cue).map_or_else(|| cue.background(), |p| p.0),
        profile: cue.profile, energy: cue.energy, phrase: cue.phrase,
        accent: cue.accent, continuity: cue.continuity, motion: Some(convert::text_motion(&cue.motion)),
        broadcast: Some(convert::text_motion(&cue.broadcast)),
    }).collect();
    Ok(pb::OutputPicture { cues, ..Default::default() })
}

fn invalid(message: &str) -> pb::Error {
    error(pb::ErrorCode::BadRequest, message)
}

pub(crate) fn visual(slide: &pb::Slide) -> Result<m::Slide, pb::Error> {
    visual_and_actions(slide).map(|(slide, _)| slide)
}

fn visual_and_actions(slide: &pb::Slide) -> Result<(m::Slide, Vec<m::Action>), pb::Error> {
    if slide.elements.len() > 256
        || slide.size.len() != 2
        || slide
            .size
            .iter()
            .any(|n| !n.is_finite() || !(1.0..=32768.0).contains(n))
    {
        return Err(invalid("Invalid slide dimensions."));
    }
    for e in &slide.elements {
        use pb::element::Kind;
        let rect = match &e.kind {
            Some(Kind::Image(i)) => &i.rect,
            Some(Kind::Video(v)) => &v.rect,
            Some(Kind::Shape(s)) => &s.rect,
            Some(Kind::Text(t)) if t.text.len() <= 65536 && (0.0..=4096.0).contains(&t.size) => {
                &t.rect
            }
            _ => return Err(invalid("Invalid slide element.")),
        };
        if rect.len() != 4 || rect.iter().any(|n| !n.is_finite() || n.abs() > 131072.) {
            return Err(invalid("Invalid slide element position."));
        }
    }
    let mut slide = convert::slide_back(slide);
    slide.validate_languages().map_err(invalid)?;
    slide.enabled = true;
    let actions = std::mem::take(&mut slide.actions);
    slide.transition = None;
    slide.completion = None;
    Ok((slide, actions))
}

pub(crate) fn draft_look(preset: Option<&pb::DisplayPreset>) -> Result<Vec<m::Look>, pb::Error> {
    let mut looks = Vec::new();
    if let Some(look) = preset.and_then(|p| p.look.as_ref()) {
        convert::validate_slide_motions(look)?;
        for d in look.screens.iter().filter_map(|s| s.design.as_ref()) {
            convert::validate_screen_design(d)?;
        }
        for t in look.screens.iter().filter_map(|s| s.template.as_ref()) {
            visual(t)?;
        }
        looks.push(convert::card_look_back(look));
    }
    Ok(looks)
}

#[cfg(test)]
fn prepare(request: &pb::RenderOutput, screens: Vec<Screen>) -> Result<(show::Show, Screen), pb::Error> {
    prepare_with(request, screens, Vec::new())
}

fn prepare_with(
    request: &pb::RenderOutput,
    mut screens: Vec<Screen>,
    backgrounds: Vec<background::Made>,
) -> Result<(show::Show, Screen), pb::Error> {
    let (slide, actions) = visual_and_actions(
        request
            .slide
            .as_ref()
            .ok_or_else(|| invalid("Choose a slide."))?,
    )?;
    let mut slides = vec![slide];
    let previous = request.previous.as_ref().map(visual).transpose()?;
    if let Some(s) = &request.next {
        slides.push(visual(s)?);
    }
    for (slide, playback) in slides.iter_mut().zip([&request.playback, &request.next_playback]) {
        if let Some(playback) = playback {
            let [m::Element::Video { path, .. } | m::Element::Image { path, .. }] = slide.elements.as_slice()
                else { return Err(invalid("Choose one image or video.")); };
            convert::validate_playback(playback, path, true)?;
            slide.playback = Some(convert::playback_back(playback));
        }
    }
    if let Some(layout) = request.preset.as_ref().and_then(|p| p.stage.as_ref()) { convert::validate_stage(layout)?; }
    let preset = request.preset.as_ref();
    let looks = draft_look(preset)?;
    // A stage preview can cross a card boundary. The next slide must use
    // its own look and cache revision just as it would after pressing Space.
    let upcoming = if let Some(next) = request.next_preset.as_ref().filter(|_| slides.len() == 2) {
        let library = m::Library { looks: draft_look(Some(next))?, ..Default::default() };
        let doc = m::Presentation {
            id: "upcoming".into(),
            groups: vec![m::Group {
                id: "next".into(),
                name: request.next_section.clone(),
                slides: vec![slides.remove(1)],
                ..Default::default()
            }],
            ..Default::default()
        };
        let mut before = show::Show::new(&library, Arc::new(doc), 2);
        before.sample_text = true;
        Some(before)
    } else {
        None
    };
    let stage = preset
        .and_then(|p| p.stage.as_ref())
        .map(convert::stage_layout_back);
    if let Some(stage) = &stage {
        if stage.elements.len() > 256 || stage.size.iter().any(|n| !n.is_finite() || *n < 1.) {
            return Err(invalid("Invalid stage layout."));
        }
        for screen in screens.iter_mut().filter(|s| s.stage) {
            screen.stage_layout = Some(stage.name.clone());
        }
    }
    let screen = screens
        .iter()
        .find(|s| s.id == request.screen_id)
        .cloned()
        .ok_or_else(|| invalid("Choose a connected output."))?;
    let library = m::Library {
        screens,
        looks,
        stage_layouts: stage.into_iter().collect(),
        backgrounds,
        ..Default::default()
    };
    let mut doc = m::Presentation {
        id: "draft".into(),
        name: request.title.clone(),
        library: if request.plan.is_some() { "Song".into() } else { String::new() },
        groups: slides.into_iter().zip([&request.section, &request.next_section]).enumerate().map(|(i, (slide, name))|
            m::Group { id: i.to_string(), name: name.clone(), slides: vec![slide], ..Default::default() }
        ).collect(),
        ..Default::default()
    };
    // What was sung before stands above the slide in a lyric carousel. It is never the next slide.
    let before = previous.map(|slide| {
        doc.groups.push(m::Group { id: "previous".into(), slides: vec![m::Slide { enabled: false, ..slide }], ..Default::default() });
        doc.groups.len() - 1
    });
    let mut show = show::Show::new(&library, Arc::new(doc), 1);
    show.came_from = before;
    show.sample_text = true;
    show.next_title.clone_from(&request.next_title);
    show.set_stage_next_item(upcoming.as_ref());
    if let Some(segment) = &request.segment {
        let group = m::RundownSegment {
            media: Some(api::rundown::segment_media_back(segment)?),
            ..Default::default()
        };
        let mut playback = LiveSegment::new("", &group, 0.);
        if request.countdown_finished {
            playback.preview_finished();
        }
        show.segment = Some(playback);
        // This is an isolated show rendered at t=0. Preview the same Stage
        // timer as the first take, without starting anything in Live.
        if screen.stage {
            show.change_stage_segment(None, 0.);
        }
    }
    show.set_background(library.looks.first().and_then(|look| look.background.clone()));
    if !request.background_path.is_empty() {
        // The editor forwards the last background action when no card or segment
        // background is selected. Preserve its origin without executing any action.
        let inherited = actions.iter().rev().find_map(|action| match action {
            m::Action::Media { path, foreground: false, .. } => Some(path),
            _ => None,
        });
        if request.plan.is_some() && inherited == Some(&request.background_path)
            && request.segment.as_ref().is_none_or(|s| s.background_path.is_empty())
        {
            show.set_slide_background(request.background_path.clone(), true);
        } else {
            show.set_item_background(Some(request.background_path.clone()));
        }
    }
    if let Some(plan) = &request.plan {
        let pages = song_pages(&request.title, plan)?;
        let index = plan.page.unwrap_or_default() as usize;
        if index >= pages.len() { return Err(invalid("Choose a slide.")); }
        let preset = pb::LookInfo { directions: plan.defaults.clone(), ..Default::default() };
        convert::validate_slide_motions(&preset)?;
        show.preview_song(&pages, index, plan.occurrence, &convert::card_look_back(&preset), actions);
    }
    show.settle();
    Ok((show, screen))
}

struct Still {
    cache: Option<show::Cache>,
    output: Option<(u32, u32, renderer::Output)>,
    maker: crate::backgrounds::Maker,
    /// The lyric of the card that a background is chosen for, and the width of its screen.
    lyric: Option<(pb::RenderOutput, renderer::Slide, u32)>,
    renderer: Renderer,
}

fn background_time(show: &show::Show, screen: &Screen, request: &pb::RenderOutput) -> Option<u32> {
    let sample = request.background_sample.as_ref()?;
    let path = show.screen_background(screen).0?;
    // The finding identifies a moment, never a new media source. A different
    // output or a replacement file must use its own normal preview.
    (!screen.stage && path == sample.path && crate::videos::is_video(path)).then_some(sample.at_ms)
}

impl Still {
    fn release(&mut self) {
        self.maker.close(&mut self.renderer);
        self.lyric = None;
        if self.cache.take().is_some() {
            self.output = None;
            self.renderer.release_draft_media();
        }
    }

    fn new(system_fonts: bool) -> Self {
        Self {
            cache: None,
            output: None,
            maker: Default::default(),
            lyric: None,
            renderer: Renderer::for_slide_check(
                include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(),
                system_fonts,
            ),
        }
    }

    /// The words of a card as its screen writes them, at rest and without what lies behind them.
    fn card_lyric(&mut self, card: pb::RenderOutput, screens: Vec<Screen>, backgrounds: &[background::Made])
        -> Result<(pb::RenderOutput, renderer::Slide, u32), pb::Error> {
        let (show, screen) = prepare_with(&card, screens, backgrounds.to_vec())?;
        let cache = self.cache.get_or_insert_default();
        cache.begin_draft(None);
        let frame = show::frame(&show, &screen, 0., 30., cache, &mut self.renderer);
        cache.finish_media(&mut self.renderer);
        // In a carousel the verse that is sung is the brightest. The slide then keeps only what does not move.
        let sung = frame.column.into_iter().max_by(|a, b| (a.opacity[0] + a.opacity[1]).total_cmp(&(b.opacity[0] + b.opacity[1])));
        let (mut slide, [x, y, ..]) = sung.map(|verse| (verse.slide, verse.rect)).or(frame.current.map(|slide| (slide, [0.; 4])))
            .ok_or_else(|| invalid("Choose a slide."))?;
        slide.elements.retain(|e| matches!(e, renderer::Element::Text { .. }));
        for element in &mut slide.elements {
            let renderer::Element::Text { rect, style, .. } = element else { continue };
            (rect[0], rect[1]) = (rect[0] + x, rect[1] + y);
            (style.lyric, style.stage_entry) = (None, None);
        }
        Ok((card, slide, screen.width))
    }

    fn render(
        &mut self,
        show: &show::Show,
        screen: &Screen,
        request: &pb::RenderOutput,
        reply: &api::Reply,
    ) -> Result<pb::OutputPicture, pb::Error> {
        let (w, h) = (screen.width, screen.height);
        let r = &mut self.renderer;
        if !self
            .output
            .as_ref()
            .is_some_and(|(x, y, _)| (*x, *y) == (w, h))
        {
            self.output = Some((w, h, r.offscreen_output(w, h)));
        }
        let out = &mut self.output.as_mut().unwrap().2;
        let mut result = pb::OutputPicture {
            width: w,
            height: h,
            ..Default::default()
        };
        let sample = background_time(show, screen, request);
        let cache = self.cache.get_or_insert_default();
        cache.begin_draft(sample);
        cache.draft_speaker = request.speaker_position.filter(|p|
            p.page > 0 && p.page <= p.pages && p.step > 0 && p.step <= p.steps);
        let start = Instant::now();
        if screen.stage { cache.draft_stage_time(show, screen); }
        let _ = show::frame(show, screen, 0., 30., cache, r);
        cache.finish_media(r);
        if screen.stage { cache.draft_stage_time(show, screen); }
        let frame = loop {
            if reply.is_closed() {
                return Err(invalid("Preview cancelled."));
            }
            cache.poll_videos(r);
            r.update(0.);
            let frame = show::frame(show, screen, 0., 30., cache, r);
            let (pending, missing) = cache.draft_media(show, screen, r);
            if !pending || start.elapsed() > Duration::from_secs(2) {
                result.media_missing = pending || missing;
                break frame;
            }
            std::thread::sleep(Duration::from_millis(4));
        };
        let design = show.look.as_ref()
            .and_then(|l| l.screens.iter().find(|s| s.screen_id == screen.id))
            .and_then(|s| s.design.as_ref());
        for slide in frame.current.iter().chain(frame.previews.iter().filter_map(|p| p.overlay.as_ref()))
            .chain(frame.message.iter())
            .chain(frame.column.iter().filter(|v| v.rect == [0., 0., w as f32, h as f32]).map(|v| &v.slide)) {
            for element in &slide.elements {
                let renderer::Element::Text {
                    text,
                    font,
                    max_size,
                    style,
                    ..
                } = element
                else {
                    continue;
                };
                if text.trim().is_empty() {
                    continue;
                }
                if let Some(measure) = r.measure_text(element) {
                    if !measure.font_found
                        && !font.is_empty()
                        && !result.missing_fonts.contains(font)
                    {
                        result.missing_fonts.push(font.clone());
                    }
                    // A letter such as J can extend left of the first line's
                    // origin. Only the output edge actually clips the glyph.
                    if !screen.stage && let Some(ink) = measure.ink {
                        let out = crate::check::outside_safe(ink, w as f32, h as f32, design);
                        if out >= 1. {
                            result.outside_safe_px = result.outside_safe_px.max(out.round() as u32);
                        }
                    }
                    let minimum = if style.min_scale > 0. { style.min_scale } else { 0.85 };
                    result.text_too_large |= !measure.fits_box || measure.size < max_size * minimum
                        || measure.ink.is_some_and(|[x, y, iw, ih]| {
                            x < -0.5 || y < -0.5 || x + iw > w as f32 + 0.5 || y + ih > h as f32 + 0.5
                        });
                }
            }
        }
        r.render(out, &frame.scene());
        // A Stage layer can show another screen. Render the linked output
        // from this draft, never a live texture (even while Live is blank).
        for preview in &frame.previews {
            if reply.is_closed() { return Err(invalid("Preview cancelled.")); }
            let Some(screen) = show.stage_source(&screen.id, &preview.screen_id) else {
                r.draw_previews(out, &[preview.view(None)]);
                continue;
            };
            let mut linked = r.offscreen_output(screen.width, screen.height);
            let _ = show::frame(show, screen, 0., 30., cache, r);
            cache.finish_media(r);
            let source = loop {
                cache.poll_videos(r);
                r.update(0.);
                let layer = show::frame(show, screen, 0., 30., cache, r);
                let (pending, missing) = cache.draft_media(show, screen, r);
                if !pending || start.elapsed() > Duration::from_secs(2) {
                    result.media_missing |= pending || missing;
                    break layer;
                }
                std::thread::sleep(Duration::from_millis(4));
            };
            r.render(&mut linked, &source.scene());
            r.draw_previews(out, &[preview.view(Some(&linked))]);
        }
        let bytes = r.try_read_rgba(
            out,
            if screen.alpha {
                AlphaMode::Straight
            } else {
                AlphaMode::Opaque
            },
        );
        r.discard_layers();
        let image = image::RgbaImage::from_raw(w, h, bytes.map_err(invalid)?)
            .ok_or_else(|| invalid("The output frame is unavailable."))?;
        let target = request.width
            .clamp(160, 1920)
            .min(w)
            .min((w as u64 * 1440 / h.max(1) as u64).max(1) as u32);
        let image = if target == w {
            image
        } else {
            image::imageops::thumbnail(&image, target, (h * target).div_ceil(w))
        };
        PngEncoder::new_with_quality(&mut result.png, CompressionType::Fast, FilterType::Sub)
            .write_image(
                &image,
                image.width(),
                image.height(),
                image::ExtendedColorType::Rgba8,
            )
            .map_err(|_| invalid("The output could not be encoded."))?;
        if !result.media_missing {
            result.background_at_ms = sample;
        }
        Ok(result)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_song_preview_never_paints_over_a_clear_and_keeps_the_picture_on_a_blank() {
        let screens = vec![Screen { id: "led".into(), ..Default::default() }];
        let mut request = pb::RenderOutput {
            title: "Ajaib Tuhan".into(), screen_id: "led".into(),
            slide: Some(pb::Slide { id: "empty".into(), enabled: true, size: vec![1920., 1080.],
                actions: vec![pb::Action { kind: Some(pb::action::Kind::Clear("background".into())) }],
                ..Default::default() }),
            plan: Some(pb::SongPlanRequest {
                page: Some(0), occurrence: 1,
                pages: [("Group", ""), ("Bait", "Ajaib"), ("Group", ""), ("Reff", "Haleluya")]
                    .map(|(section, text)| pb::SongPage { section: section.into(), text: text.into() }).into(),
                ..Default::default()
            }), ..Default::default()
        };
        let paints = |request: &pb::RenderOutput| {
            let (draft, screen) = prepare(request, screens.clone()).unwrap();
            draft.screen_background(&screen).0.map(str::to_owned)
        };
        assert!(paints(&request).is_none());
        request.slide.as_mut().unwrap().actions.clear();
        assert!(paints(&request).is_some());
        request.plan.as_mut().unwrap().page = Some(1);
        let sung = paints(&request);
        request.plan.as_mut().unwrap().page = Some(2);
        assert_eq!(paints(&request), sung, "a blank keeps the background of the words before it");
    }

    #[test]
    fn automatic_song_preview_and_live_match_pixel_for_pixel_at_the_same_clock() {
        let screens: Vec<_> = ["led", "Broadcast", "stage"].into_iter().map(|id|
            Screen { id: id.into(), width: 640, height: 360, stage: id == "stage",
                alpha: id == "Broadcast", ..Default::default() }).collect();
        let pages = [("Group",""), ("Bait","Dalam langkahku"), ("Reff","Ku bernyanyi")];
        let slides = pages.map(|(name,text)| pb::Slide {
            id: name.into(), size: vec![640.,360.], enabled: true,
            elements: vec![pb::Element { kind: Some(pb::element::Kind::Text(pb::TextBox {
                text: text.into(), rect: vec![20.,120.,600.,124.], size: 48.,
                color: vec![1.;4], ..Default::default()
            })) }], ..Default::default()
        });
        let doc = m::Presentation { id:"song".into(), library:"Song".into(), name:"Oceans".into(),
            groups: slides.iter().map(|s| m::Group { id:s.id.clone(), name:s.id.clone(),
                slides:vec![visual(s).unwrap()], ..Default::default() }).collect(), ..Default::default() };
        let mut live = show::Show::new(&m::Library { screens:screens.clone(), ..Default::default() },
            Arc::new(doc), 1);
        let mut worker = Still::new(false);
        let r = &mut worker.renderer;
        let mut out = r.output(640,360);
        // A background starts its clock when it is first seen.
        let mut capture = |view:&show::Show, screen:&Screen, to:f64| {
            let mut cache = show::Cache::default();
            let mut at = 0.;
            loop {
                r.update(at);
                show::frame(view, screen, at, 30., &mut cache, r);
                cache.finish_media(r);
                let frame = show::frame(view, screen, at, 30., &mut cache, r);
                r.render(&mut out, &frame.scene());
                if at >= to { return r.read_rgba(&out, AlphaMode::Opaque); }
                at += 0.25;
            }
        };
        for (i, slide) in slides.iter().enumerate() {
            live.go(i, 0.);
            live.settle();
            for screen in &screens[..2] {
                let request = pb::RenderOutput { title:"Oceans".into(), screen_id:screen.id.clone(),
                    section:slide.id.clone(), slide:Some(slide.clone()), plan:Some(pb::SongPlanRequest {
                        page:Some(i as u32), occurrence:1, pages:pages.map(|(section,text)|
                            pb::SongPage { section:section.into(), text:text.into() }).into(),
                        ..Default::default()
                    }), ..Default::default() };
                let (draft, _) = prepare(&request,screens.clone()).unwrap();
                let actual = capture(&live,screen,0.);
                assert!(actual == capture(&draft,screen,0.), "draft, {} / {i}", screen.id);
                assert_eq!(actual != capture(&live,screen,1.5), !screen.alpha);
                assert_eq!(draft.screen_background(screen).0,
                    (!screen.alpha).then_some("latar:laut-tenang"));
                assert_eq!(draft.screen_background(&screens[2]).0,None);
            }
        }
    }

    #[test]
    fn missing_song_slide_media_keeps_the_warning_and_uses_the_song_scene() {
        let screen = Screen { id: "led".into(), width: 320, height: 180, ..Default::default() };
        let file = std::env::temp_dir().join(format!("mp-song-slide-{}.png", std::process::id()));
        let path = file.to_string_lossy().into_owned();
        let slide = pb::Slide {
            id: "verse".into(), size: vec![320., 180.], enabled: true,
            elements: vec![pb::Element { kind: Some(pb::element::Kind::Text(pb::TextBox {
                text: "Dalam langkahku".into(), rect: vec![0., 60., 320., 60.], size: 24.,
                color: vec![1.; 4], ..Default::default()
            })) }],
            actions: vec![pb::Action { kind: Some(pb::action::Kind::Media(pb::MediaAction {
                path: path.clone(), looping: true, foreground: false,
            })) }],
            ..Default::default()
        };
        let request = pb::RenderOutput {
            screen_id: screen.id.clone(), title: "Oceans".into(), width: 320,
            section: "Bait".into(), slide: Some(slide.clone()), background_path: path.clone(),
            plan: Some(pb::SongPlanRequest {
                page: Some(0), occurrence: 1,
                pages: vec![pb::SongPage { section: "Bait".into(), text: "Dalam langkahku".into() }],
                ..Default::default()
            }), ..Default::default()
        };
        let doc = m::Presentation {
            id: "song".into(), library: "SING".into(), name: request.title.clone(),
            groups: vec![m::Group { name: request.section.clone(), slides: vec![convert::slide_back(&slide)],
                ..Default::default() }], ..Default::default()
        };
        let mut live = show::Show::new(&m::Library { screens: vec![screen.clone()], ..Default::default() },
            Arc::new(doc), 1);
        live.settle();
        let (draft, _) = prepare(&request, vec![screen.clone()]).unwrap();
        let mut automatic = request.clone();
        automatic.background_path.clear();
        automatic.slide.as_mut().unwrap().actions.clear();
        let (automatic, _) = prepare(&automatic, vec![screen.clone()]).unwrap();
        let (reply, _receiver) = api::reply_channel();
        let mut worker = Still::new(false);
        let mut render = |view: &show::Show| worker.render(view, &screen, &request, &reply).unwrap();
        let expected = render(&automatic);
        assert!(!expected.media_missing);
        for view in [&live, &draft] {
            let frame = render(view);
            assert!(frame.media_missing && frame.png == expected.png);
            assert_eq!(view.screen_background(&screen).0, Some(path.as_str()));
            assert!(view.shows_background(&path) && !view.shows_background("latar:lain"));
        }
        let layers = live.layers();
        live.clear(show::Layer::Background, 0.);
        let blank = render(&live);
        assert!(!blank.media_missing && blank.png != expected.png);
        live.restore(&layers, 0.);
        assert!(render(&live).png == expected.png);
        live.set_item_background(Some(path.clone()));
        assert!(render(&live).png == blank.png);
        image::RgbaImage::from_pixel(32, 18, image::Rgba([255, 0, 0, 255])).save(&file).unwrap();
        let restored = render(&draft);
        std::fs::remove_file(file).unwrap();
        assert!(!restored.media_missing && restored.png != expected.png && restored.png != blank.png);
    }

    #[test]
    fn a_left_bearing_warns_only_when_the_output_clips_it() {
        let mut worker = Still::new(false);
        let mut needs_space = |left, width, scale: pb::TextScale| {
            let request = pb::RenderOutput {
                screen_id: "led".into(),
                width: 320,
                slide: Some(pb::Slide {
                    id: "line".into(), size: vec![640., 360.],
                    elements: vec![pb::Element {
                        kind: Some(pb::element::Kind::Text(pb::TextBox {
                            text: "Jemaat".into(), rect: vec![left, 30., width, 94.],
                            color: vec![1.; 4], size: 64., align: pb::Align::Left as i32,
                            scale: scale as i32, ..Default::default()
                        })),
                    }],
                    ..Default::default()
                }),
                ..Default::default()
            };
            let screen = Screen { id: "led".into(), width: 640, height: 360, ..Default::default() };
            let (show, output) = prepare(&request, vec![screen]).unwrap();
            let (reply, _receiver) = api::reply_channel();
            worker.render(&show, &output, &request, &reply).unwrap().text_too_large
        };
        assert!(!needs_space(34., 540., pb::TextScale::Fixed));
        assert!(needs_space(0., 540., pb::TextScale::Fixed));
        assert!(needs_space(34., 80., pb::TextScale::Fixed));
        assert!(needs_space(34., 80., pb::TextScale::ShrinkToFit));
    }

    #[test]
    fn replacing_a_file_in_place_refreshes_the_picture_and_its_warning() {
        let path = std::env::temp_dir().join(format!("mp-preview-{}.png", std::process::id()));
        let write = |color| image::RgbaImage::from_pixel(32, 18, image::Rgba(color)).save(&path).unwrap();
        let request = pb::RenderOutput {
            screen_id: "led".into(),
            width: 320,
            slide: Some(pb::Slide {
                id: "poster".into(), size: vec![320., 180.],
                elements: vec![pb::Element {
                    kind: Some(pb::element::Kind::Image(pb::Image {
                        path: path.to_string_lossy().into_owned(),
                        rect: vec![0., 0., 320., 180.], opacity: 1., ..Default::default()
                    })),
                }],
                ..Default::default()
            }),
            ..Default::default()
        };
        let screen = Screen { id: "led".into(), width: 320, height: 180, ..Default::default() };
        let (show, output) = prepare(&request, vec![screen]).unwrap();
        let (reply, _receiver) = api::reply_channel();
        let mut worker = Still::new(false);
        let mut render = || worker.render(&show, &output, &request, &reply).unwrap();
        let pixel = |picture: pb::OutputPicture| {
            assert!(!picture.media_missing);
            image::load_from_memory(&picture.png).unwrap().to_rgb8().get_pixel(160, 90).0
        };
        write([255, 0, 0, 255]);
        assert_eq!(pixel(render()), [255, 0, 0]);
        std::fs::write(&path, b"truncated").unwrap();
        assert!(render().media_missing);
        std::fs::remove_file(&path).unwrap();
        assert!(render().media_missing);
        write([0, 0, 255, 255]);
        assert_eq!(pixel(render()), [0, 0, 255]);
        worker.release();
        assert!(worker.cache.is_none() && worker.output.is_none());
        assert_eq!(pixel(worker.render(&show, &output, &request, &reply).unwrap()), [0, 0, 255]);
        std::fs::remove_file(&path).unwrap();
    }

    #[test]
    fn a_carousel_draft_shows_the_verses_around_the_slide_as_live_does() {
        let screens = vec![Screen { id: "led".into(), width: 640, height: 360, ..Default::default() }];
        let texts = ["Dalam langkahku", "Ku bernyanyi", "Setiap waktu"];
        let slides = texts.map(|text| pb::Slide {
            id: text.into(), size: vec![640., 360.], enabled: true,
            elements: vec![pb::Element { kind: Some(pb::element::Kind::Text(pb::TextBox {
                text: text.into(), rect: vec![20., 120., 600., 120.], size: 40., color: vec![1.; 4], ..Default::default()
            })) }], ..Default::default()
        });
        let look = m::Look { id: "look".into(), entrance: m::Entrance::Carousel, ..Default::default() };
        let doc = m::Presentation { id: "song".into(), library: "Song".into(), name: "Oceans".into(),
            groups: vec![m::Group { id: "v".into(), slides: slides.iter().map(|s| visual(s).unwrap()).collect(), ..Default::default() }],
            ..Default::default() };
        let mut live = show::Show::new(&m::Library { screens: screens.clone(), looks: vec![look.clone()], ..Default::default() },
            Arc::new(doc), 1);
        live.go(1, 0.);
        live.settle();
        let request = pb::RenderOutput { title: "Oceans".into(), screen_id: "led".into(), slide: Some(slides[1].clone()),
            previous: Some(slides[0].clone()), next: Some(slides[2].clone()),
            preset: Some(pb::DisplayPreset { look: Some(convert::card_look(&look)), ..Default::default() }),
            plan: Some(pb::SongPlanRequest { page: Some(1), occurrence: 1,
                pages: texts.map(|text| pb::SongPage { section: "v".into(), text: text.into() }).into(), ..Default::default() }),
            ..Default::default() };
        let (draft, _) = prepare(&request, screens.clone()).unwrap();
        let mut r = Renderer::new(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let mut column = |view: &show::Show| show::frame(view, &screens[0], 0., 30., &mut show::Cache::default(), &mut r)
            .column.iter().map(|v| (v.rect, v.rows, v.opacity)).collect::<Vec<_>>();
        let shown = column(&draft);
        assert_eq!(shown.len(), 3);
        assert_eq!(shown, column(&live));
    }

    #[test]
    fn a_background_is_tried_with_the_words_as_the_card_writes_them() {
        let sung = |words: &str| pb::Slide { enabled: true, elements: vec![pb::Element { kind: Some(pb::element::Kind::Text(pb::TextBox { text: words.into(),
            size: 90., all_caps: true, bold: true, color: vec![1.; 4], rect: vec![200., 300., 1520., 400.], ..Default::default() })) }], size: vec![1920., 1080.], ..Default::default() };
        let screen = m::Screen { id: "audience".into(), width: 1920, height: 1080, ..Default::default() };
        let card = pb::RenderOutput { screen_id: "audience".into(), slide: Some(sung("Dunia gemar")), ..Default::default() };
        let mut state = Still::new(false);
        let (_, slide, width) = state.card_lyric(card, vec![screen], &[]).unwrap();
        let [renderer::Element::Text { text, bold, max_size, .. }] = slide.elements.as_slice() else { panic!("one text") };
        assert_eq!((text.as_str(), *bold, *max_size, width), ("DUNIA GEMAR", true, 90., 1920));

        // As a song, in a plan with its other parts.
        let screen = m::Screen { id: "audience".into(), width: 1920, height: 1080, ..Default::default() };
        let song = pb::RenderOutput { screen_id: "audience".into(), slide: Some(sung("Dunia gemar")), section: "Bait".into(),
            plan: Some(pb::SongPlanRequest { page: Some(0), occurrence: 1, pages: vec![pb::SongPage { section: "Bait".into(), text: "Dunia gemar".into() },
                pb::SongPage { section: "Reff".into(), text: "Bersukalah".into() }], ..Default::default() }), ..Default::default() };
        let (_, slide, _) = state.card_lyric(song.clone(), vec![screen.clone()], &[]).unwrap();
        let mut drawn = |lyric: Option<(&renderer::Slide, u32)>| {
            let ask = pb::RenderBackground { session: "a".into(), path: "latar:laut-tenang".into(), width: 640, paused: true, ..Default::default() };
            for _ in 0..400 {
                let picture = state.maker.draw(&mut state.renderer, &ask, &[], lyric).unwrap();
                if !picture.pending && !picture.jpeg.is_empty() { return picture.jpeg; }
                std::thread::sleep(Duration::from_millis(10));
            }
            panic!("the background was not drawn")
        };
        assert!(drawn(Some((&slide, 1920))) != drawn(None), "{slide:?}");
        // In a carousel the slide itself is empty: the words are in its column.
        let look = convert::card_look(&m::Look { id: "look".into(), entrance: m::Entrance::Carousel, ..Default::default() });
        let mut card = pb::RenderOutput { preset: Some(pb::DisplayPreset { look: Some(look), ..Default::default() }), ..song };
        card.title = "Hai Dunia".into();
        let (_, slide, _) = state.card_lyric(card, vec![screen], &[]).unwrap();
        assert!(slide.elements.iter().any(|e| matches!(e, renderer::Element::Text { text, .. } if text == "DUNIA GEMAR")), "{slide:?}");
    }

    #[test]
    fn a_background_chosen_for_a_preset_or_a_card_is_in_the_first_preview() {
        let screen = Screen { id: "led".into(), width: 640, height: 360, ..Default::default() };
        let slide = pb::Slide { id: "s".into(), size: vec![640., 360.], enabled: true, ..Default::default() };
        let row = |path: &str| pb::ScreenLookInfo { screen_id: "led".into(), foreground: true, background: true,
            design: Some(pb::ScreenDesign { background_path: path.into(), ..Default::default() }), ..Default::default() };
        let of_preset = pb::RenderOutput { screen_id: "led".into(), slide: Some(slide.clone()), width: 640,
            preset: Some(pb::DisplayPreset { look: Some(pb::LookInfo { screens: vec![row("latar:laut-tenang")], ..Default::default() }), ..Default::default() }),
            ..Default::default() };
        let of_card = pb::RenderOutput { background_path: "latar:laut-tenang".into(), preset: None, ..of_preset.clone() };
        for request in [of_preset, of_card] {
            let (show, output) = prepare(&request, vec![screen.clone()]).unwrap();
            let (reply, _receiver) = api::reply_channel();
            // A new worker has nothing ready yet, like the first preview after the app starts.
            let picture = Still::new(false).render(&show, &output, &request, &reply).unwrap();
            assert!(!picture.media_missing);
            let picture = image::load_from_memory(&picture.png).unwrap().into_rgb8();
            assert!(picture.pixels().any(|p| p.0.iter().any(|&v| v > 40)), "the preview is black");
        }
    }

    #[test]
    fn a_new_trim_or_loop_setting_invalidates_only_the_affected_decoder() {
        let mut files = DraftFiles::default();
        let mut clip = renderer::video::Clip::default();
        let mut changed = |c| {
            files.begin(|_| true);
            assert!(!files.changed("background", "sample.png", None));
            files.changed("card", "sample.mp4", Some(c))
        };
        assert!(!changed(clip));
        assert!(!changed(clip));
        clip.start_ms = 2400;
        assert!(changed(clip));
        clip.end_ms = Some(3500);
        assert!(changed(clip));
        clip.looping = true;
        assert!(changed(clip));
        assert!(!changed(clip));
    }

    #[test]
    fn contrast_sample_follows_only_the_resolved_background() {
        let screens = || vec![Screen { id: "led".into(), width: 320, height: 180, ..Default::default() }];
        let mut request = pb::RenderOutput {
            screen_id: "led".into(),
            slide: Some(pb::Slide { size: vec![320., 180.], ..Default::default() }),
            segment: Some(pb::SegmentMedia { background_path: "loop.mp4".into(), ..Default::default() }),
            background_sample: Some(pb::BackgroundSample { path: "loop.mp4".into(), at_ms: 7500 }),
            ..Default::default()
        };
        let at = |request: &pb::RenderOutput| {
            let (show, screen) = prepare(request, screens()).unwrap();
            background_time(&show, &screen, request)
        };
        assert_eq!(at(&request), Some(7500));
        request.background_path = "other.mp4".into();
        assert_eq!(at(&request), None);
        request.background_path = "image.png".into();
        request.background_sample.as_mut().unwrap().path = "image.png".into();
        assert_eq!(at(&request), None);
        request.background_path.clear();
        request.background_sample = None;
        assert_eq!(at(&request), None);
    }

    #[test]
    fn stage_timer_preview_is_independent_of_the_audience_countdown() {
        let screens = || vec![
            Screen { id: "led".into(), width: 1920, height: 1080, ..Default::default() },
            Screen { id: "stage".into(), stage: true, width: 1024, height: 768,
                output: "display:test".into(), ..Default::default() },
        ];
        let mut request = pb::RenderOutput {
            screen_id: "stage".into(),
            slide: Some(pb::Slide { size: vec![1920., 1080.], ..Default::default() }),
            segment: Some(pb::SegmentMedia { stage_timer_seconds: Some(2400), ..Default::default() }),
            ..Default::default()
        };
        let (stage, _) = prepare(&request, screens()).unwrap();
        assert_eq!(stage.stage_timer(0.).unwrap().0, 2400.);
        request.screen_id = "led".into();
        assert!(prepare(&request, screens()).unwrap().0.stage_timer(0.).is_none());
    }

    #[test]
    fn preview_is_a_still_and_never_runs_the_slides_actions() {
        let screens = || vec![Screen {
            id: "led".into(), width: 1920, height: 1080, ..Default::default()
        }];
        let mut request = pb::RenderOutput {
            screen_id: "led".into(),
            slide: Some(pb::Slide {
                size: vec![1920., 1080.],
                actions: vec![pb::Action::default()],
                ..Default::default()
            }),
            background_path: "card.jpg".into(),
            segment: Some(pb::SegmentMedia {
                background_path: "segment.jpg".into(),
                countdown: Some(pb::SegmentCountdown {
                    seconds: 900,
                    frame: Some(pb::OverlayFrame { x: 7200, y: 8000, width: 2600, height: 1600 }),
                    finish_text: "Welcome".into(),
                    ..Default::default()
                }),
                ..Default::default()
            }),
            preset: Some(pb::DisplayPreset {
                look: Some(pb::LookInfo { background: "preset.jpg".into(), ..Default::default() }),
                ..Default::default()
            }),
            ..Default::default()
        };
        let (active, screen) = prepare(&request, screens()).unwrap();
        assert_eq!(active.background(), Some("card.jpg"));
        assert!(active.current().unwrap().actions.is_empty());
        assert_eq!(request.slide.as_ref().unwrap().actions.len(), 1);
        request.countdown_finished = true;
        request.background_path.clear();
        let (ended, _) = prepare(&request, screens()).unwrap();
        assert_eq!(ended.screen_background(&screen).0, Some("segment.jpg"));
        assert_eq!(ended.segment.as_ref().unwrap().left(0.), 0);
        assert_eq!(active.segment.as_ref().unwrap().left(0.), 900);
        request.segment = None;
        let (no_segment, _) = prepare(&request, screens()).unwrap();
        assert_eq!(no_segment.background(), Some("preset.jpg"));
        request.screen_id = "disconnected".into();
        assert!(prepare(&request, screens()).is_err());
    }

    /// Glass, a box per line and translations above, drawn by the booth over a picture; with
    /// MP_LOOK_PNG=<folder> the pictures are saved there to look at.
    #[test]
    fn lyric_styles_draw_glass_line_boxes_and_translations_above() {
        let dir = std::env::temp_dir().join(format!("mp-lyric-styles-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        // a bright picture: sky over a warm floor, so a blur and a darkening show
        let picture = dir.join("sky.png");
        image::RgbaImage::from_fn(640, 360, |x, y| {
            let warm = y > 200 && (x / 80) % 2 == 0;
            image::Rgba(if warm { [250, 190, 90, 255] } else { [170, 215, 250, 255] })
        })
        .save(&picture)
        .unwrap();
        let theme = pb::Slide {
            size: vec![1920., 1080.],
            elements: vec![pb::Element {
                kind: Some(pb::element::Kind::Text(pb::TextBox {
                    rect: vec![160., 560., 1600., 420.], color: vec![1.; 4], size: 72.,
                    align: pb::Align::Center as i32, valign: pb::VAlign::Bottom as i32, ..Default::default()
                })),
            }],
            ..Default::default()
        };
        let lyric = |translation: bool| pb::Slide {
            id: "lyric".into(), size: vec![1920., 1080.],
            elements: vec![pb::Element {
                kind: Some(pb::element::Kind::Text(pb::TextBox {
                    text: "We sing with one voice\nOur hearts are full of praise".into(),
                    rect: vec![0., 0., 1920., 1080.], color: vec![1.; 4], size: 72., ..Default::default()
                })),
            }],
            lyric_languages: translation.then(|| pb::LyricLanguages {
                source: "en".into(), primary: "en".into(), pairs_per_slide: 2,
                translations: vec![pb::LyricTranslation { language: "id".into(),
                    text: "Kami bernyanyi sehati\nHati kami penuh pujian".into() }],
                ..Default::default()
            }),
            ..Default::default()
        };
        let mut worker = Still::new(false);
        let mut draw = |name: &str, kind: pb::BandKind, translation: bool, above: bool| {
            let request = pb::RenderOutput {
                screen_id: "led".into(),
                width: 960,
                slide: Some(lyric(translation)),
                background_path: picture.to_string_lossy().into_owned(),
                preset: Some(pb::DisplayPreset {
                    look: Some(pb::LookInfo {
                        screens: vec![pb::ScreenLookInfo {
                            screen_id: "led".into(), foreground: true, background: true,
                            template: Some(theme.clone()),
                            band: Some(pb::Band { kind: kind as i32, radius: 24., ..Default::default() }),
                            design: above.then(|| pb::ScreenDesign { translation_above: true, ..Default::default() }),
                            ..Default::default()
                        }],
                        ..Default::default()
                    }),
                    ..Default::default()
                }),
                ..Default::default()
            };
            let screen = Screen { id: "led".into(), width: 1920, height: 1080, ..Default::default() };
            let (show, output) = prepare(&request, vec![screen]).unwrap();
            let (reply, _receiver) = api::reply_channel();
            let png = worker.render(&show, &output, &request, &reply).unwrap().png;
            if let Some(out) = std::env::var_os("MP_LOOK_PNG") {
                std::fs::write(std::path::Path::new(&out).join(format!("{name}.png")), &png).unwrap();
            }
            image::load_from_memory(&png).unwrap().to_rgb8()
        };
        let luma = |p: &image::Rgb<u8>| 0.2126 * p.0[0] as f32 + 0.7152 * p.0[1] as f32 + 0.0722 * p.0[2] as f32;
        // left of the text in the glass's padding: darker than the sky; far above it: the sky
        let glass = draw("glass", pb::BandKind::Glass, false, false);
        let (w, h) = glass.dimensions();
        let inside = (0..w).map(|x| glass.get_pixel(x, h * 86 / 100)).map(luma).fold(f32::MAX, f32::min);
        assert!(inside < 80., "the glass darkens the bright picture under the text: {inside}");
        assert!(luma(glass.get_pixel(w / 2, h / 10)) > 180., "the picture stays bright away from the glass");
        // each line has its own box: the rows of boxed pixels come in two runs, the first narrower
        let lines = draw("lines", pb::BandKind::Ribbon, false, false);
        let boxed = |y: u32| (0..w).filter(|&x| luma(lines.get_pixel(x, y)) < 100.).count();
        let widths: Vec<usize> = (h / 2..h).map(boxed).filter(|&n| n > 0).collect();
        let (first, last) = (widths[2], widths[widths.len() - 3]);
        assert!(first + 20 < last, "one box per line, as wide as its line: {first} and {last}");
        draw("glass-two-languages", pb::BandKind::Glass, true, false);
        draw("translation-above", pb::BandKind::Ribbon, true, true);
        std::fs::remove_dir_all(&dir).ok();
    }

    #[test]
    fn validate_the_next_cards_layout_and_trim_before_showing_a_stage_sample() {
        let screens = || vec![Screen { id: "stage".into(), stage: true, ..Default::default() }];
        let slide = pb::Slide {
            size: vec![1920., 1080.],
            elements: vec![pb::Element {
                kind: Some(pb::element::Kind::Video(pb::Video {
                    path: "welcome.mp4".into(), rect: vec![0., 0., 1920., 1080.], ..Default::default()
                })),
            }],
            ..Default::default()
        };
        let mut request = pb::RenderOutput {
            screen_id: "stage".into(),
            slide: Some(slide.clone()),
            next: Some(slide),
            next_preset: Some(pb::DisplayPreset::default()),
            next_playback: Some(pb::MediaPlayback { start_ms: 1200, end_ms: Some(2000), ..Default::default() }),
            ..Default::default()
        };
        assert!(prepare(&request, screens()).is_ok());
        request.next_playback.as_mut().unwrap().end_ms = Some(1100);
        assert!(prepare(&request, screens()).is_err());
        request.next_playback = None;
        request.next_preset.as_mut().unwrap().look = Some(pb::LookInfo {
            screens: vec![pb::ScreenLookInfo {
                template: Some(pb::Slide { size: vec![0., f32::NAN], ..Default::default() }),
                ..Default::default()
            }],
            ..Default::default()
        });
        assert!(prepare(&request, screens()).is_err());
    }
}
