//! Library slides (slide pixel space, ProPresenter-style font names) to renderer slides
//! (output pixel space, font families).

use crate::check::{Files, Source};
use engine::model::{self, Align, Element as ModelElement, TextScale, VAlign as ModelVAlign};
use renderer::{Element, HAlign, MediaId, Renderer, Slide, Style, VAlign};
use std::collections::{HashMap, HashSet};

/// Larger images are scaled down on the decoder thread: outputs are 1080p, and a 4K slide picture
/// took 33 MB of VRAM to be drawn at a quarter of its pixels (PC sweep: 2.6 GB for 96 images).
const MAX_IMAGE_SIZE: (u32, u32) = (2048, 1152);
/// Decoder threads: a 1080p JPEG takes 20-80 ms to decode, far over a frame.
const DECODERS: usize = 3;

/// Reserve half the image cache for active artwork, stage stills and backgrounds.
/// Keep the current and next pages even when pressure limits speculative decoding.
pub(crate) fn warm_image_pages(bytes: u64) -> usize {
    let page = u64::from(MAX_IMAGE_SIZE.0) * u64::from(MAX_IMAGE_SIZE.1) * 4;
    (bytes / (2 * page)).max(2) as usize
}

enum State {
    Decoding(u64),
    /// On the GPU, with its size in bytes.
    Ready(MediaId, (u32, u32), Option<u32>, Source),
    Missing(Source),
}

type Decoded = (String, u64, Source, Result<(image::RgbaImage, Option<u32>), String>);

struct Decode {
    ticket: u64,
    key: String,
    video: Option<(String, renderer::video::Clip)>,
    shape: Option<crate::shapes::Job>,
}

impl Decode {
    fn decode(&self) -> Result<(image::RgbaImage, Option<u32>), String> {
        if let Some(job) = &self.shape {
            return Ok((crate::shapes::draw(job).0, None));
        }
        if let Some((file, clip)) = &self.video {
            let poster = renderer::video::poster(file.as_ref(), false, *clip)?;
            let duration = clip.end_ms.map(|end| f64::from(end) / 1000.).or(poster.duration)
                .map(|end| (end - f64::from(clip.start_ms) / 1000.).ceil().max(0.) as u32);
            return image::load_from_memory(&poster.frames[0])
                .map(|frame| (frame.to_rgba8(), duration)).map_err(|e| e.to_string());
        }
        picture(self.key.as_ref()).map(|(img, _)| (fit(img), None)).map_err(|e| e.to_string())
    }
}

/// Use the file signature and the camera's orientation in previews, checks and output.
/// Keep the allocation limit that ImageReader::decode would otherwise enforce for us.
pub(crate) fn picture(path: &std::path::Path) -> image::ImageResult<(image::DynamicImage, &'static str)> {
    use image::ImageDecoder;
    let reader = image::ImageReader::open(path)?.with_guessed_format()?;
    let codec = reader.format().and_then(|f| f.extensions_str().first().copied()).unwrap_or("");
    let mut decoder = reader.into_decoder()?;
    image::Limits::default().reserve(decoder.total_bytes())?;
    let orientation = decoder.orientation().unwrap_or(image::metadata::Orientation::NoTransforms);
    let mut picture = image::DynamicImage::from_decoder(decoder)?;
    picture.apply_orientation(orientation);
    Ok((picture, codec))
}

/// Images by path, decoded on worker threads and uploaded in the frame loop's slack, shared by every
/// slide that uses them; drop cold images first as the driver budget changes.
pub struct Media {
    images: HashMap<String, (State, u64)>, // state, last use
    bytes: usize,
    /// The next background may still be decoding when its slide is preloaded.
    pub(crate) next_backgrounds: HashSet<String>,
    draft: Option<crate::draft_output::DraftFiles>,
    tick: u64,
    /// Changes whenever an image is unloaded: slides converted before then may hold its id.
    pub generation: u64,
    /// Set when a conversion asked for an image that is still decoding.
    pending_seen: bool,
    jobs: std::sync::mpsc::Sender<Decode>,
    done: std::sync::mpsc::Receiver<Decoded>,
    /// Lays out the text of ready-made elements, to size the shapes that follow it.
    measure: Option<renderer::Measure>,
}

/// The booth draws with the machine's installed fonts (`--system-fonts`); text measured here must use them too.
pub static SYSTEM_FONTS: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

impl Default for Media {
    fn default() -> Self {
        let (jobs, queue) = std::sync::mpsc::channel::<Decode>();
        // at most 4 decoded images wait for upload (8 MB each at 1080p); decoders block beyond that
        let (out, done) = std::sync::mpsc::sync_channel::<Decoded>(4);
        let queue = std::sync::Arc::new(std::sync::Mutex::new(queue));
        for i in 0..DECODERS {
            let (queue, out) = (queue.clone(), out.clone());
            std::thread::Builder::new()
                .name(format!("image decoder {i}"))
                .spawn(move || {
                    loop {
                        let Ok(job) = queue.lock().expect("decode queue").recv() else {
                            return;
                        }; // Media dropped
                        let source = Source::read(job.video.as_ref().map_or(&job.key, |v| &v.0));
                        let img = renderer::video::guarded(|| job.decode());
                        if out.send((job.key, job.ticket, source, img)).is_err() {
                            return;
                        }
                    }
                })
                .expect("decoder thread");
        }
        Self {
            images: HashMap::new(),
            bytes: 0,
            next_backgrounds: HashSet::new(),
            draft: None,
            tick: 0,
            generation: 0,
            pending_seen: false,
            jobs,
            done,
            measure: None,
        }
    }
}

impl Media {
    pub(crate) fn refresh(&mut self, files: &Files, r: &mut Renderer) -> bool {
        let before = self.images.len();
        self.images.retain(|key, (state, _)| match state {
            State::Ready(id, (w, h), _, source) if source.changed(files) => {
                self.bytes -= *w as usize * *h as usize * 4;
                r.unload(*id);
                false
            }
            State::Missing(source) => !source.changed(files),
            // A check may finish while a previous version is still decoding.
            State::Decoding(_) => !files.contains_key(key.strip_prefix('\0')
                .and_then(|k| k.splitn(3, ':').nth(2)).unwrap_or(key.as_str())),
            _ => true,
        });
        let changed = self.images.len() != before;
        if changed { self.generation += 1; }
        changed
    }

    pub(crate) fn begin_draft(&mut self) {
        self.draft.get_or_insert_default().begin(|key| self.images.contains_key(key));
    }

    pub(crate) fn draft_missing(&self) -> bool {
        self.draft.as_ref().is_some_and(|files| files.requested().any(|key| self.missing(key)))
    }

    pub(crate) fn missing(&self, path: &str) -> bool {
        matches!(self.images.get(path), Some((State::Missing(_), _)))
    }

    pub(crate) fn dimensions(&self, path: &str) -> Option<(u32, u32)> {
        match self.images.get(path) {
            Some((State::Ready(_, size, ..), _)) => Some(*size),
            _ => None,
        }
    }

    pub(crate) fn retry_missing(&mut self, path: &str) {
        if self.missing(path) {
            self.images.remove(path);
            self.generation += 1; // a converted slide may have omitted this picture
        }
    }

    /// Whether `path` is still decoding.
    pub fn decoding(&self, path: &str) -> bool {
        matches!(self.images.get(path), Some((State::Decoding(_), _)))
    }

    /// The image's id when it is on the GPU. The first request starts a decode.
    pub(crate) fn image(&mut self, path: &str) -> Option<MediaId> {
        self.request(path, None, None)
    }

    /// A styled shape's picture, drawn on a decoder thread like an image.
    pub(crate) fn shape(&mut self, job: crate::shapes::Job) -> Option<MediaId> {
        let key = job.key();
        self.request(&key, None, Some(job))
    }

    /// A stage still must not start the video's clock, decoder queue or audio.
    /// NUL cannot occur in a file path. Include trim so two cues of one file are distinct.
    pub(crate) fn video_still(&mut self, path: &str, clip: renderer::video::Clip) -> Option<(MediaId, (u32, u32), Option<u32>)> {
        let key = format!("\0{}:{:?}:{path}", clip.start_ms, clip.end_ms);
        self.request(&key, Some((path, clip)), None)?;
        match self.images.get(&key) {
            Some((State::Ready(id, size, duration, _), _)) => Some((*id, *size, *duration)),
            _ => None,
        }
    }

    fn request(&mut self, path: &str, video: Option<(&str, renderer::video::Clip)>, shape: Option<crate::shapes::Job>) -> Option<MediaId> {
        if let Some(draft) = &mut self.draft
            && shape.is_none()
            && draft.changed(path, video.map_or(path, |v| v.0), video.map(|v| v.1))
        {
            if let Some((State::Ready(id, (w, h), ..), _)) = self.images.remove(path) {
                self.bytes -= w as usize * h as usize * 4;
                draft.retire(id);
            }
            self.generation += 1;
        }
        self.tick += 1;
        let entry = self.images.entry(path.to_owned()).or_insert_with(|| {
            let _ = self.jobs.send(Decode { ticket: self.tick, key: path.to_owned(), video: video.map(|(file, clip)| (file.to_owned(), clip)), shape });
            (State::Decoding(self.tick), 0)
        });
        entry.1 = self.tick;
        match entry.0 {
            State::Ready(id, ..) => Some(id),
            State::Decoding(_) => {
                self.pending_seen = true;
                None
            }
            State::Missing(_) => None,
        }
    }

    /// Take one completed job without waiting, then spend spare time on more.
    /// Busy outputs can leave zero slack indefinitely. The picture on air
    /// and its automatic advance must still be able to start.
    pub fn poll(&mut self, r: &mut Renderer, budget: std::time::Duration) -> bool {
        let start = std::time::Instant::now();
        let mut arrived = false;
        // A budget can fall even when the screen is holding a static slide.
        // Release one extra cold image per tick instead of draining a deck at once.
        let limit = r.cache_budget().image_bytes;
        self.evict(r, limit);
        let mut first = true;
        while first || start.elapsed() < budget {
            first = false;
            let Ok((path, ticket, source, result)) = self.done.try_recv() else {
                break;
            };
            let Some(entry) = self.images.get_mut(&path)
                .filter(|(state, _)| matches!(state, State::Decoding(id) if *id == ticket)) else {
                continue;
            };
            entry.0 = match result {
                Ok((img, duration)) => {
                    arrived = true;
                    self.bytes += img.len();
                    State::Ready(r.upload_image(img.width(), img.height(), &img), img.dimensions(), duration, source)
                }
                Err(e) => {
                    eprintln!("image not shown: {path}: {e}"); // once per path
                    State::Missing(source)
                }
            };
            self.evict(r, limit);
        }
        arrived
    }

    /// Waits for every image still decoding (tools rendering stills, not the frame loop).
    pub fn finish(&mut self, r: &mut Renderer) {
        if let Some(draft) = &mut self.draft { draft.release(r); }
        while self.images.values().any(|e| matches!(e.0, State::Decoding(_))) {
            self.poll(r, std::time::Duration::from_secs(1));
            std::thread::sleep(std::time::Duration::from_millis(2));
        }
    }

    fn evict(&mut self, r: &mut Renderer, limit: u64) {
        if self.bytes as u64 <= limit { return; }
        let oldest = self.images.iter()
            .filter(|(path, (state, _))| matches!(state, State::Ready(id, ..) if !r.image_in_use(*id))
                && !self.next_backgrounds.contains(*path))
            .min_by_key(|(_, (_, tick))| *tick)
            .map(|(p, _)| p.clone());
        if let Some(path) = oldest
            && let Some((State::Ready(id, (w, h), ..), _)) = self.images.remove(&path)
        {
            self.bytes -= w as usize * h as usize * 4;
            r.unload(id);
            self.generation += 1;
        }
    }

    /// Images on the GPU now.
    pub fn loaded(&self) -> usize {
        self.images
            .values()
            .filter(|e| matches!(e.0, State::Ready(..)))
            .count()
    }

    /// GPU memory they take.
    pub fn bytes(&self) -> usize {
        self.bytes
    }
}

/// RGBA pixels, scaled down to fit MAX_IMAGE_SIZE (Catmull-Rom keeps PPT text crisp).
fn fit(img: image::DynamicImage) -> image::RgbaImage {
    let (w, h) = (img.width(), img.height());
    let (mw, mh) = MAX_IMAGE_SIZE;
    if w <= mw && h <= mh {
        return img.into_rgba8();
    }
    let k = (mw as f64 / w as f64).min(mh as f64 / h as f64);
    let (nw, nh) = (
        ((w as f64 * k).round() as u32).max(1),
        ((h as f64 * k).round() as u32).max(1),
    );
    // Keep the original depth and filter for other formats. Only 8-bit RGB(A) has
    // a fast path. Drop the resizer here so idle workers release their scratch space.
    use fast_image_resize::{FilterType, ResizeAlg, ResizeOptions, Resizer};
    use image::DynamicImage;
    let target = match &img {
        DynamicImage::ImageRgb8(_) => Some(DynamicImage::new_rgb8(nw, nh)),
        DynamicImage::ImageRgba8(_) => Some(DynamicImage::new_rgba8(nw, nh)),
        _ => None,
    };
    if let Some(mut dst) = target {
        let options = ResizeOptions::new()
            .resize_alg(ResizeAlg::Convolution(FilterType::CatmullRom))
            .use_alpha(false); // Match image's independent channel filtering.
        if Resizer::new().resize(&img, &mut dst, &options).is_ok() {
            return dst.into_rgba8();
        }
    }
    img.resize_exact(nw, nh, image::imageops::FilterType::CatmullRom)
        .into_rgba8()
}

/// A model colour (sRGB, as ProPresenter, PowerPoint and the operator UI store it) in the linear light
/// the renderer composites in. Every model colour crosses here once; alpha is linear already.
pub fn linear(c: [f32; 4]) -> [f32; 4] {
    let f = |v: f32| {
        if v <= 0.04045 {
            v / 12.92
        } else {
            ((v + 0.055) / 1.055).powf(2.4)
        }
    };
    [f(c[0]), f(c[1]), f(c[2]), c[3]]
}

/// Center the full picture, or crop at the output edges. Authored slide rectangles are unchanged.
pub fn media_rect((w, h): (u32, u32), width: f32, height: f32, fill: bool) -> [f32; 4] {
    let (w, h) = (w.max(1) as f32, h.max(1) as f32);
    let (sx, sy) = (width / w, height / h);
    let k = if fill { sx.max(sy) } else { sx.min(sy) };
    [(width - w * k) / 2.0, (height - h * k) / 2.0, w * k, h * k]
}

/// Lay out aligned lyrics inside the one frame chosen by the output template.
/// Use a common scale for each role so a short lower third keeps the same
/// hierarchy as the hall. Never wrap one language into the next pair's row.
fn lyric_rows(frame: &model::TextBox, pair: &model::LyricLanguages, design: Option<&model::ScreenDesign>, sx: f32, sy: f32) -> Vec<Element> {
    let rows = pair.rows(&frame.text);
    let [x, y, w, h] = frame.rect;
    // Keep in sync with the two initial swatches in the display preset editor.
    let main = design.and_then(|d| d.lyric_main.as_ref()).cloned().unwrap_or_else(|| model::LyricStyle {
        font: "Noto Sans".into(), size: 96., color: [1.; 4], bold: true, ..Default::default()
    });
    let other = design.and_then(|d| d.lyric_translation.as_ref()).cloned().unwrap_or_else(|| model::LyricStyle {
        font: "Noto Sans".into(), size: 70., color: [0.95, 0.84, 0.62, 1.], ..Default::default()
    });
    let gap = main.size * 0.22;
    let line = 1.35;
    let group = (main.size + other.size * pair.translations.len() as f32) * line;
    let total = (group + gap) * rows.len() as f32 - gap;
    if total <= 0. || w <= 0. || h <= 0. { return Vec::new(); }
    let scale = (h / total).min(1.);
    let inset = (h - total * scale).max(0.);
    let mut top = y + match frame.valign {
        ModelVAlign::Top => 0.,
        ModelVAlign::Middle => inset / 2.,
        ModelVAlign::Bottom => inset,
    };
    let above = design.is_some_and(|d| d.translation_above);
    let mut elements = Vec::new();
    for mut row in rows {
        let first = if above && !row.is_empty() { row.rotate_left(1); row.len() - 1 } else { 0 };
        for (index, words) in row.into_iter().enumerate() {
            let style = if index == first { &main } else { &other };
            let height = style.size * line * scale;
            let mut box_ = frame.clone();
            box_.rect = [x, top, w, height];
            box_.size = style.size * scale;
            box_.font.clone_from(&style.font);
            box_.bold = style.bold;
            box_.italic = style.italic;
            box_.all_caps = style.all_caps;
            box_.color = style.color;
            box_.valign = ModelVAlign::Middle;
            box_.scale = TextScale::ShrinkToFit;
            let mut e = text(&box_, &words, sx, sy);
            if let Element::Text { wrap, .. } = &mut e { *wrap = false; }
            elements.push(e);
            top += height;
        }
        top += gap * scale;
    }
    elements
}

/// Converts `slide` for an output of `out_w` x `out_h`. `id` must be unique per slide and output.
pub fn render_slide(
    slide: &model::Slide,
    id: u64,
    out_w: f32,
    out_h: f32,
    media: &mut Media,
) -> (Slide, bool) {
    render_for_screen(slide, id, out_w, out_h, media, None)
}

/// A floor applies only to resizable audience text. Fixed-size text and
/// the stage's independent typography keep their authored sizes.
pub(crate) fn minimum_text(s: &mut Slide, design: Option<&model::ScreenDesign>) -> Option<u32> {
    let percent = design?.minimum_text_percent?.clamp(1, 100);
    let mut changed = false;
    for e in &mut s.elements {
        if let Element::Text { shrink: true, style, .. } = e {
            style.min_scale = percent as f32 / 100.;
            changed = true;
        }
    }
    changed.then_some(percent)
}

/// Which elements of a slide to convert. A lyric carousel moves the words over the rest.
#[derive(Clone, Copy, Debug, Hash, PartialEq)]
pub(crate) enum Part { Whole, Words, Still }

impl Part {
    fn holds(self, e: &ModelElement) -> bool {
        let words = matches!(e, ModelElement::Text(t) if t.field == model::TextField::Typed
            && t.name != model::FIXED_TEMPLATE_TEXT && t.name != engine::bible::REFERENCE_BOX);
        match self {
            Self::Whole => true,
            Self::Words => words,
            Self::Still => !words,
        }
    }
}

pub(crate) fn render_for_screen(
    slide: &model::Slide, id: u64, out_w: f32, out_h: f32, media: &mut Media, design: Option<&model::ScreenDesign>,
) -> (Slide, bool) {
    render_part(slide, id, out_w, out_h, media, design, Part::Whole)
}

pub(crate) fn render_part(
    slide: &model::Slide, id: u64, out_w: f32, out_h: f32, media: &mut Media, design: Option<&model::ScreenDesign>, part: Part,
) -> (Slide, bool) {
    let (sx, sy) = (
        out_w / slide.size[0].max(1.0),
        out_h / slide.size[1].max(1.0),
    );
    media.pending_seen = false;
    let boxes = group_text(slide, sx, sy, media);
    let mut elements = Vec::new();
    if let Some(bg) = slide.background.filter(|_| part != Part::Words) {
        elements.push(Element::Rect {
            rect: [0.0, 0.0, out_w, out_h],
            color: linear(bg),
        });
    }
    for e in slide.elements.iter().filter(|e| part.holds(e)) {
        if let Some(pair) = &slide.lyric_languages && let ModelElement::Text(frame) = e
            && frame.name != model::FIXED_TEMPLATE_TEXT && !frame.text.trim().is_empty() {
            elements.extend(lyric_rows(frame, pair, design, sx, sy));
            continue;
        }
        let hugged;
        let e = match e {
            ModelElement::Shape { style: Some(style), .. } if let Some(hug) = style.hug => {
                // a group without its text (an empty rundown field) draws none of its shapes
                let Some(text) = boxes.get(&(style.group.as_str(), hug.target)) else { continue };
                hugged = hug_shape(e, hug, *text);
                &hugged
            }
            _ => e,
        };
        if let Some(mut converted) = element(e, sx, sy, media) {
            if let (Some(p), ModelElement::Image { path, .. }, Element::Image { rect, .. }) =
                (slide.playback, e, &mut converted)
                && let Some((State::Ready(_, size, ..), _)) = media.images.get(path)
            {
                *rect = media_rect(*size, out_w, out_h, p.fill);
            }
            elements.push(converted);
        }
    }
    // complete: no image it names is still decoding
    (Slide { id, elements }, !media.pending_seen)
}

/// The box each ready-made element's text takes as drawn, in slide pixels (x0, y0, x1, y1): of all
/// its text boxes (None) and of the boxes of each field. Empty when no shape follows text.
fn group_text<'a>(
    slide: &'a model::Slide, sx: f32, sy: f32, media: &mut Media,
) -> HashMap<(&'a str, Option<model::TextField>), [f32; 4]> {
    let mut out = HashMap::new();
    let hugs = slide.elements.iter().any(|e| matches!(e, ModelElement::Shape { style: Some(s), .. } if s.hug.is_some()));
    if !hugs {
        return out;
    }
    let measure = media.measure.get_or_insert_with(|| {
        let font = include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec();
        renderer::Measure::new(font, SYSTEM_FONTS.load(std::sync::atomic::Ordering::Relaxed))
    });
    for e in &slide.elements {
        let ModelElement::Text(t) = e else { continue };
        if t.group.is_empty() || t.text.trim().is_empty() {
            continue;
        }
        let Some([x0, y0, x1, y1]) = measure.text_box(&text(t, &t.text, sx, sy)) else { continue };
        let b = [x0 / sx, y0 / sy, x1 / sx, y1 / sy];
        for key in [(t.group.as_str(), None), (t.group.as_str(), Some(t.field))] {
            out.entry(key)
                .and_modify(|u: &mut [f32; 4]| *u = [u[0].min(b[0]), u[1].min(b[1]), u[2].max(b[2]), u[3].max(b[3])])
                .or_insert(b);
        }
    }
    // A plate around the whole group also takes in the group's fixed shapes, such as a monogram
    // circle, but not a shade that already lies under all the text.
    let text_only = out.clone();
    for e in &slide.elements {
        let ModelElement::Shape { rect: [x, y, w, h], style: Some(s), .. } = e else { continue };
        let Some(t) = text_only.get(&(s.group.as_str(), None)) else { continue };
        if s.hug.is_some() || (*x <= t[0] && *y <= t[1] && x + w >= t[2] && y + h >= t[3]) { continue }
        if let Some(u) = out.get_mut(&(s.group.as_str(), None)) {
            *u = [u[0].min(*x), u[1].min(*y), u[2].max(x + w), u[3].max(y + h)];
        }
    }
    out
}

/// Where each shape that follows its group's text is drawn, in slide pixels; None for every other
/// element. The editor keeps these rects so a plate is selected where it shows.
pub fn hugged_rects(slide: &model::Slide, media: &mut Media) -> Vec<Option<[f32; 4]>> {
    let boxes = group_text(slide, 1., 1., media);
    slide.elements.iter().map(|e| match e {
        ModelElement::Shape { style: Some(s), .. } => s.hug.and_then(|hug| {
            let text = boxes.get(&(s.group.as_str(), hug.target))?;
            match hug_shape(e, hug, *text) { ModelElement::Shape { rect, .. } => Some(rect), _ => None }
        }),
        _ => None,
    }).collect()
}

/// `shape` placed around `text` (x0, y0, x1, y1, slide pixels) as `hug` says.
fn hug_shape(shape: &ModelElement, hug: model::Hug, text: [f32; 4]) -> ModelElement {
    let mut out = shape.clone();
    if let ModelElement::Shape { rect, .. } = &mut out {
        let [l, t, r, b] = hug.padding;
        let (x, y, w, h) = (text[0] - l, text[1] - t, text[2] - text[0] + l + r, text[3] - text[1] + t + b);
        let [own_x, _, own_w, own_h] = *rect;
        *rect = match hug.side {
            model::HugSide::Fill => [x, y, w, h],
            model::HugSide::Left => [x, y, own_w, h],
            model::HugSide::Right => [x + w - own_w, y, own_w, h],
            model::HugSide::Top => [x, y, w, own_h],
            model::HugSide::Bottom => [x, y + h - own_h, w, own_h],
            model::HugSide::TopLeft => [x, y, own_w, own_h],
            model::HugSide::TopRight => [x + w - own_w, y, own_w, own_h],
            model::HugSide::Height => [own_x, y, own_w, h],
        };
    }
    out
}

/// One library element in output pixels, scaled by `sx`, `sy` from slide pixels. An image whose file
/// is missing draws nothing: a stand-in would cover a live output.
pub fn element(e: &ModelElement, sx: f32, sy: f32, media: &mut Media) -> Option<Element> {
    let rect = |r: [f32; 4]| [r[0] * sx, r[1] * sy, r[2] * sx, r[3] * sy];
    match e {
        ModelElement::Text(t) => Some(text(t, &t.text, sx, sy)),
        ModelElement::Image { rect: rc, path, opacity, .. } => media.image(path).map(|id| {
            if *opacity < 1.0 {
                Element::Watermark { media: id, rect: rect(*rc), opacity: opacity.clamp(0., 1.) }
            } else {
                Element::Image { media: id, rect: rect(*rc) }
            }
        }),
        // videos move, so they are drawn live under the cached layer (show.rs, Frame::media)
        ModelElement::Video { .. } => None,
        ModelElement::Shape { rect: rc, color, style: None, .. } => Some(Element::Rect {
            rect: rect(*rc),
            color: linear(*color),
        }),
        ModelElement::Shape { rect: rc, color, style: Some(style), .. } => {
            let [x, y, w, h] = rect(*rc);
            let job = crate::shapes::Job::new([w, h], *color, style, sy);
            // the picture's place is known before it is drawn: the same sums, without pixels
            let [dx, dy, pw, ph] = crate::shapes::place(&job);
            media.shape(job).map(|id| Element::Image { media: id, rect: [x.round() + dx, y.round() + dy, pw, ph] })
        }
    }
}

/// A text box's style and frame with `body` as its text (stage elements fill in live text).
pub fn text(t: &model::TextBox, body: &str, sx: f32, sy: f32) -> Element {
    let scale = sx.min(sy);
    let (family, style_bold, style_italic) = font_family(&t.font);
    let none = [0.0; 4];
    Element::Text {
        text: if t.all_caps {
            body.to_uppercase()
        } else {
            body.to_owned()
        },
        font: family,
        bold: t.bold || style_bold,
        italic: t.italic || style_italic,
        wrap: true,
        shrink: t.scale != TextScale::Fixed,
        align: match t.align {
            Align::Left => HAlign::Left,
            Align::Center => HAlign::Center,
            Align::Right => HAlign::Right,
            Align::Justified => HAlign::Justify,
        },
        valign: match t.valign {
            ModelVAlign::Top => VAlign::Top,
            ModelVAlign::Middle => VAlign::Middle,
            ModelVAlign::Bottom => VAlign::Bottom,
        },
        rect: [
            t.rect[0] * sx,
            t.rect[1] * sy,
            t.rect[2] * sx,
            t.rect[3] * sy,
        ],
        max_size: (if t.size > 0.0 { t.size } else { 50.0 }) * scale,
        style: Style {
            min_scale: 0.,
            fill: linear(t.color),
            outline: t.stroke.as_ref().map_or(none, |s| linear(s.color)),
            outline_width: t.stroke.as_ref().map_or(0.0, |s| s.width * scale),
            shadow: t.shadow.as_ref().map_or(none, |s| linear(s.color)),
            shadow_offset: t
                .shadow
                .as_ref()
                .map_or([0.0; 2], |s| [s.offset[0] * scale, s.offset[1] * scale]),
            shadow_blur: t.shadow.as_ref().map_or(1.0, |s| (s.blur * scale).max(1.0)),
            band: [0.0; 4],
            band_shape: None,
            band_mode: Default::default(),
            stage_entry: None,
            lyric: None,
        },
    }
}

/// ProPresenter stores either a family ("Gill Sans MT") or a PostScript name ("GillSansMT-Bold").
/// Returns candidate families (most specific first) and the bold/italic the name implies.
pub fn font_family(name: &str) -> (String, bool, bool) {
    if name.contains(' ') || name.is_empty() {
        return (name.to_owned(), false, false);
    }
    let (base, style) = name.split_once('-').unwrap_or((name, ""));
    let bold = ["Bold", "Black", "Heavy", "Semibold", "Demi"]
        .iter()
        .any(|w| style.contains(w));
    let italic = style.contains("Italic") || style.contains("Oblique");
    // Split CamelCase into words, keeping runs of capitals together ("GillSansMT" -> Gill Sans MT).
    let chars: Vec<char> = base.chars().collect();
    let mut words: Vec<String> = Vec::new();
    for (i, c) in chars.iter().enumerate() {
        let starts_word = i > 0
            && c.is_uppercase()
            && (chars[i - 1].is_lowercase()
                || chars.get(i + 1).is_some_and(|n| n.is_lowercase())
                    && chars[i - 1].is_uppercase());
        if i == 0 || starts_word {
            words.push(String::new());
        }
        words.last_mut().expect("word").push(*c);
    }
    let full = words.join(" ");
    let trimmed: Vec<&str> = words
        .iter()
        .map(String::as_str)
        .filter(|w| !matches!(*w, "MT" | "PS" | "Std" | "Pro"))
        .collect();
    let short = trimmed.join(" ");
    let candidates = if short != full {
        format!("{full}, {short}")
    } else {
        full
    };
    (candidates, bold, italic)
}

#[cfg(test)]
mod tests {
    #[test]
    fn pressure_shortens_the_decode_queue_without_skipping_next() {
        assert_eq!(super::warm_image_pages(0), 2);
        assert_eq!(super::warm_image_pages(128 << 20), 7);
        assert!(super::warm_image_pages(768 << 20) >= 40);
    }

    #[test]
    fn a_tighter_image_limit_spares_live_and_upcoming_pictures() {
        use super::*;
        use renderer::{Fill, Scene, SlideState, Transition};
        let mut r = Renderer::for_slide_check(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let mut media = Media::default();
        let mut add = |path: &str, tick| {
            let id = r.upload_image(1, 1, &[255; 4]);
            media.images.insert(path.to_owned(), (State::Ready(id, (1, 1), None, Source::read(path)), tick));
            media.bytes += 4;
            id
        };
        let live = add("live", 1);
        add("next", 2);
        add("cold", 3);
        add("recent", 4);
        media.next_backgrounds.insert("next".into());
        let out = r.output(16, 16);
        r.protect_scene(&out, &Scene {
            background: Some(Fill::Media(live)), slide_media: &[],
            slide: SlideState { current: None, previous: None, progress: 1., transition: Transition::Cut },
            props: None, message: None, backdrop: None,
            column: &[],
        });
        media.evict(&mut r, 4);
        assert_eq!(media.bytes(), 12);
        assert!(!media.images.contains_key("cold"));
        media.evict(&mut r, 4);
        media.evict(&mut r, 4);
        assert_eq!(media.bytes(), 8);
        assert_eq!(media.generation, 2);
        assert!(media.images.contains_key("live") && media.images.contains_key("next"));
        media.next_backgrounds.clear();
        media.evict(&mut r, 4);
        assert_eq!(media.bytes(), 4);
        assert!(media.images.contains_key("live"));
    }

    // A ready-made element's plate and bar follow the length of the name, like a text background.
    #[test]
    fn hugging_shapes_follow_the_text_of_their_group() {
        use engine::model::{self, Element as E, Hug, HugSide, ShapeStyle, TextBox, TextField};
        let hug = |side, w| E::Shape {
            name: String::new(), rect: [0., 0., w, 10.], color: [0., 0., 0., 1.],
            style: Some(ShapeStyle { group: "g".into(), hug: Some(Hug { target: None, padding: [30., 20., 30., 20.], side }), ..Default::default() }),
        };
        let slide = |name: &str| model::Slide {
            size: [1920., 1080.],
            elements: vec![hug(HugSide::Fill, 10.), E::Text(TextBox {
                name: model::FIXED_TEMPLATE_TEXT.into(), rect: [100., 800., 1500., 90.], text: name.into(), size: 60.,
                color: [1.; 4], align: model::Align::Left, valign: model::VAlign::Top, scale: model::TextScale::Fixed,
                group: "g".into(), field: TextField::Speaker, ..Default::default()
            })],
            ..Default::default()
        };
        let mut media = super::Media::default();
        let short = slide("Ani");
        let [x0, y0, x1, y1] = super::group_text(&short, 1., 1., &mut media)[&("g", None)];
        assert!((100.0..110.).contains(&x0) && (780.0..815.).contains(&y0), "{x0} {y0}");
        assert!(y1 - y0 > 60. && y1 - y0 < 100., "one line of 60 px text: {}", y1 - y0);
        let long = slide("Pdt. Dr. Maria Kristina Wulandari");
        let wide = super::group_text(&long, 1., 1., &mut media)[&("g", Some(TextField::Speaker))];
        assert!(wide[2] - wide[0] > 4. * (x1 - x0));
        assert_eq!(wide[3] - wide[1], y1 - y0, "the plate keeps one height whatever the letters");
        let rect = |e: E| match e { E::Shape { rect, .. } => rect, _ => unreachable!() };
        let fill = Hug { target: None, padding: [30., 20., 30., 20.], side: HugSide::Fill };
        assert_eq!(rect(super::hug_shape(&hug(HugSide::Fill, 10.), fill, [x0, y0, x1, y1])), [x0 - 30., y0 - 20., x1 - x0 + 60., y1 - y0 + 40.]);
        let left = Hug { side: HugSide::Left, ..fill };
        assert_eq!(rect(super::hug_shape(&hug(HugSide::Left, 8.), left, [x0, y0, x1, y1])), [x0 - 30., y0 - 20., 8., y1 - y0 + 40.]);
        let bottom = Hug { side: HugSide::Bottom, ..fill };
        assert_eq!(rect(super::hug_shape(&hug(HugSide::Bottom, 8.), bottom, [x0, y0, x1, y1]))[1], y1 + 20. - 10.);
        // without text in the group no shape is placed
        let mut empty = slide(" ");
        empty.elements.truncate(2);
        assert!(super::group_text(&empty, 1., 1., &mut media).is_empty());
    }

    #[test]
    fn fit_preserves_small_pixels_and_scales_rgb_and_alpha() {
        use image::{DynamicImage, ImageBuffer, Rgb, Rgba};
        let small = ImageBuffer::from_pixel(3, 2, Rgba([10, 20, 30, 0]));
        assert_eq!(super::fit(DynamicImage::ImageRgba8(small.clone())), small);
        let width = super::MAX_IMAGE_SIZE.0;
        let wide = ImageBuffer::from_pixel(width * 2, 8, Rgb([60, 100, 180]));
        let rgb = super::fit(DynamicImage::ImageRgb8(wide));
        assert_eq!(rgb.dimensions(), (width, 4));
        assert_eq!(rgb.get_pixel(0, 0).0, [60, 100, 180, 255]);
        let height = super::MAX_IMAGE_SIZE.1;
        let tall = ImageBuffer::from_fn(8, height * 2, |_, y| {
            Rgba([100, 200, 50, if y < height { 0 } else { 128 }])
        });
        let rgba = super::fit(DynamicImage::ImageRgba8(tall));
        assert_eq!(rgba.dimensions(), (4, height));
        assert_eq!(rgba.get_pixel(0, 0).0, [100, 200, 50, 0]);
        assert_eq!(rgba.get_pixel(3, height - 1).0, [100, 200, 50, 128]);
    }

    // Wrong family names silently fall back to another font on every slide of a song.
    #[test]
    fn media_keeps_its_aspect_ratio_on_each_output() {
        assert_eq!(super::media_rect((1080, 1920), 1920., 1080., false), [656.25, 0., 607.5, 1080.]);
        assert_eq!(super::media_rect((900, 1600), 900., 900., true), [0., -350., 900., 1600.]);
        assert_eq!(super::media_rect((1920, 1080), 1024., 768., false), [0., 96., 1024., 576.]);
    }

    #[test]
    fn translated_lines_share_a_frame_but_keep_role_styles_and_source() {
        use super::{Element, ModelElement, lyric_rows, model};
        let style = |size, font: &str| model::LyricStyle {
            size, font: font.into(), color: [1.; 4], ..Default::default()
        };
        let hall = model::ScreenDesign {
            lyric_main: Some(style(82., "Inter")), lyric_translation: Some(style(54., "Noto Sans")), ..Default::default()
        };
        let stream = model::ScreenDesign { lyric_translation: Some(style(38., "Georgia")), ..hall.clone() };
        let wire = api::convert::screen_design(&stream);
        api::convert::validate_screen_design(&wire).unwrap();
        assert_eq!(api::convert::screen_design_back(&wire).as_ref(), Some(&stream));
        let mut invalid = wire;
        invalid.lyric_main.as_mut().unwrap().size = f32::NAN;
        assert!(api::convert::validate_screen_design(&invalid).is_err());
        let mut pair = model::LyricLanguages {
            primary: "en".into(), source: "en".into(),
            translations: vec![model::LyricTranslation { language: "id".into(), text: "Pagi\nMalam".into() }],
            ..Default::default()
        };
        let mut frame = model::TextBox { rect: [20., 650., 1600., 240.], text: "Morning\nNight".into(), ..Default::default() };
        assert!(pair.validate(&frame.text).is_ok());
        assert!(pair.validate("Missing line").is_err());
        let source = model::Slide {
            elements: vec![ModelElement::Text(frame.clone())], lyric_languages: Some(Box::new(pair.clone())), ..Default::default()
        };
        assert_eq!(api::convert::slide_back(&api::convert::slide(&source)).lyric_languages, source.lyric_languages);
        for (lang, expected) in [("en", ["Morning", "(Pagi)", "Night", "(Malam)"]),
                                  ("id", ["Pagi", "(Morning)", "Malam", "(Night)"])] {
            pair.primary = lang.into();
            for height in [240., 860.] {
                frame.rect[3] = height;
                let result = lyric_rows(&frame, &pair, Some(&hall), 1., 1.);
                let broadcast = lyric_rows(&frame, &pair, Some(&stream), 1., 1.);
                for (i, e) in broadcast.iter().enumerate() {
                    let Element::Text { text, font, .. } = e else { panic!() };
                    assert_eq!(text, expected[i]);
                    assert_eq!(font, if i % 2 == 0 { "Inter" } else { "Georgia" });
                }
                assert_eq!(result.len(), 4);
                let mut bottom = frame.rect[1];
                let mut size = 0.;
                for (i, element) in result.iter().enumerate() {
                    let Element::Text { text, font, max_size, wrap, rect, .. } = element else { panic!() };
                    assert_eq!(text, expected[i]);
                    assert_eq!(font, if i % 2 == 0 { "Inter" } else { "Noto Sans" });
                    if i % 2 == 0 { size = *max_size; } else { assert!(*max_size < size); }
                    assert!(!wrap && rect[1] >= bottom - 0.01);
                    bottom = rect[1] + rect[3];
                    assert!(bottom <= frame.rect[1] + height + 0.01);
                }
            }
        }
        // the preset can put each translation above its main line, in the translation's own style
        let above = model::ScreenDesign { translation_above: true, ..stream.clone() };
        let order: Vec<_> = lyric_rows(&frame, &pair, Some(&above), 1., 1.).into_iter()
            .map(|e| { let Element::Text { text, font, .. } = e else { panic!() }; (text, font) }).collect();
        assert_eq!(order, [("(Morning)", "Georgia"), ("Pagi", "Inter"), ("(Night)", "Georgia"), ("Malam", "Inter")].map(|(t, f)| (t.to_owned(), f.to_owned())));
        assert_eq!(frame.text, "Morning\nNight");
        assert_eq!(pair.translations[0].text, "Pagi\nMalam");
    }

    #[test]
    fn postscript_names_to_families() {
        use super::font_family;
        assert_eq!(
            font_family("GillSansMT-Bold"),
            ("Gill Sans MT, Gill Sans".into(), true, false)
        );
        assert_eq!(
            font_family("ArialMT"),
            ("Arial MT, Arial".into(), false, false)
        );
        assert_eq!(
            font_family("OpenSans-Bold"),
            ("Open Sans".into(), true, false)
        );
        assert_eq!(
            font_family("TimesNewRomanPS-BoldMT"),
            ("Times New Roman PS, Times New Roman".into(), true, false)
        );
        assert_eq!(
            font_family("Gill Sans MT"),
            ("Gill Sans MT".into(), false, false)
        );
    }
}
