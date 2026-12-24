//! Backgrounds made of layers and filters: what the maker sends, and its moving preview off air.
use api::{convert, library::error, pb, pb::ErrorCode};
use background::{Made, Recipe};
use crate::cameras;
use renderer::{AlphaMode, Element, Fill, MediaId, Output, Renderer, Scene, Slide, SlideState, Transition};
use std::{sync::Arc, time::{Duration, Instant}};

/// A library file stays small, and a list of this many is already long to look through.
const MOST: usize = 500;

fn bad(message: impl Into<String>) -> pb::Error { error(ErrorCode::BadRequest, message) }

fn recipe(json: &str) -> Result<Recipe, pb::Error> {
    if json.len() > 64 * 1024 { return Err(bad("The background is too large.")); }
    Recipe::parse(json).map_err(|e| bad(format!("Invalid background: {e}")))
}

/// The files of the church that a background uses. None: not a background.
pub fn files(json: &str) -> Option<Vec<String>> {
    let recipe = recipe(json).ok()?;
    Some(recipe.layers.iter().filter(|l| !l.file.is_empty()).map(|l| l.file.clone()).collect())
}

/// The church's list after this edit, and the id it is about.
pub fn edited(list: &[Made], edit: pb::EditBackground) -> Result<(Vec<Made>, String), pb::Error> {
    let mut list = list.to_vec();
    let at = list.iter().position(|b| b.id == edit.id);
    if edit.delete {
        list.remove(at.ok_or_else(|| error(ErrorCode::NotFound, "The background is already deleted."))?);
        return Ok((list, edit.id));
    }
    let name = edit.name.trim();
    if name.is_empty() || name.chars().count() > 80 || name.chars().any(char::is_control) {
        return Err(bad("Name the background with up to 80 characters."));
    }
    let id = if edit.id.is_empty() { api::new_id() } else { edit.id };
    if !convert::made(&format!("{}{id}", background::PATH)) || background::ready(&id).is_some() {
        return Err(bad("Save a ready background under a new name."));
    }
    let made = Made { id: id.clone(), name: name.to_owned(), recipe: recipe(&edit.recipe)? };
    match at {
        Some(i) => list[i] = made,
        None if list.len() >= MOST => return Err(error(ErrorCode::Rejected, "Delete a background you no longer use first.")),
        None => list.push(made),
    }
    Ok((list, id))
}

/// What the maker shows: one moving preview, and stills that wait here for their pattern.
#[derive(Default)]
pub struct Maker { preview: Option<Preview>, coming: Vec<Coming>, cameras: Vec<Camera> }

/// A view of a camera that the library or Settings shows now.
struct Camera { path: String, media: MediaId, out: Output, size: (u32, u32), asked: Instant }

struct Coming { recipe: Arc<Recipe>, media: MediaId, asked: Instant }

/// Stills made ready at once. The others wait their turn, so the screens keep the graphics card.
const COMING: usize = 6;
/// A still that nobody asks for any more gives up its place.
const FORGOTTEN: Duration = Duration::from_secs(3);
/// White words need this contrast. A spark may pass behind them: the brightest part of the area does not count.
const READABLE: f64 = 7.;
const STRAY: f64 = 0.02;
const TRY_WORDS: Duration = Duration::from_millis(700);

/// The preview of one open maker. Its clock runs on between frames, also while the recipe changes.
struct Preview {
    session: String,
    recipe: Arc<Recipe>,
    media: MediaId,
    out: Output,
    size: (u32, u32),
    clock: f64,
    drawn: Instant,
    parts: [f32; 2],
    /// When the words were last tried on it, and whether they are hard to read.
    tried: Option<(Instant, u32)>,
    hard: bool,
}

impl Maker {
    /// `lyric` is a slide of a screen this wide, in place of the words of `ask`.
    pub fn draw(&mut self, r: &mut Renderer, ask: &pb::RenderBackground, list: &[Made], lyric: Option<(&Slide, u32)>) -> Result<pb::BackgroundPicture, pb::Error> {
        if ask.words.len() > 1000 || ask.session.len() > 100 { return Err(bad("Invalid background preview.")); }
        let w = ask.width.clamp(160, 1920) / 16 * 16;
        let size = (w, w / 16 * 9);
        let words = words(lyric, &ask.words, w);
        self.close_cameras(r, Duration::from_secs(4));
        if ask.recipe.is_empty() && cameras::is_camera(&ask.path) {
            let at = match self.cameras.iter().position(|c| c.path == ask.path && c.size == size) {
                Some(at) => at,
                None => {
                    let view = cameras::view(&ask.path).map_err(|e| error(ErrorCode::NotFound, e))?;
                    self.cameras.push(Camera { path: ask.path.clone(), media: r.add_video(view).0, out: r.offscreen_output(size.0, size.1), size, asked: Instant::now() });
                    self.cameras.len() - 1
                }
            };
            r.update(self.preview.as_ref().map_or(0., |p| p.clock));
            let c = &mut self.cameras[at];
            c.asked = Instant::now();
            if !r.video_ready(c.media) { return Ok(pb::BackgroundPicture { pending: true, ..Default::default() }); }
            return Ok(pb::BackgroundPicture { jpeg: frame(r, &mut c.out, size, Fill::Media(c.media), words.as_ref())?, ..Default::default() });
        }
        let recipe = if ask.recipe.is_empty() {
            let path = convert::renew(&ask.path);
            let id = path.strip_prefix(background::PATH).unwrap_or_default();
            list.iter().find(|b| b.id == id).map(|b| b.recipe.clone()).or_else(|| background::ready(id).map(|b| b.recipe.clone()))
                .ok_or_else(|| error(ErrorCode::NotFound, "The background is unavailable."))?
        } else { recipe(&ask.recipe)? };
        let recipe = Arc::new(recipe);
        let to = match ask.part { 1 => [1., 0.], 2 => [0., 1.], _ => [0.; 2] };
        if ask.session.is_empty() {
            // A new pattern takes a moment. The moving preview goes on, and the client asks again.
            let later = Ok(pb::BackgroundPicture { pending: true, ..Default::default() });
            let (now, mut at) = (Instant::now(), self.coming.iter().position(|c| c.recipe == recipe));
            if at.is_none() {
                self.coming.retain(|c| {
                    let keep = now.duration_since(c.asked) < FORGOTTEN;
                    if !keep { r.unload(c.media); }
                    keep
                });
                if self.coming.len() >= COMING { return later; }
                self.coming.push(Coming { media: r.add_made(recipe.clone()), recipe, asked: now });
                at = Some(self.coming.len() - 1);
            }
            let i = at.unwrap();
            self.coming[i].asked = now;
            let media = self.coming[i].media;
            r.update(self.preview.as_ref().map_or(0., |p| p.clock));
            if r.made_pending(media) || !r.made_ready(media) { return later; }
            self.coming.remove(i);
            let mut out = r.offscreen_output(size.0, size.1);
            let jpeg = frame(r, &mut out, size, Fill::Living(media, to), words.as_ref());
            r.unload(media);
            return Ok(pb::BackgroundPicture { jpeg: jpeg?, ..Default::default() });
        }
        if self.preview.as_ref().is_some_and(|p| p.session != ask.session) { self.close(r); }
        let p = self.preview.get_or_insert_with(|| Preview {
            session: ask.session.clone(), recipe: recipe.clone(), media: r.add_made(recipe.clone()), out: r.offscreen_output(size.0, size.1), size,
            clock: 0., drawn: Instant::now(), parts: to, tried: None, hard: false,
        });
        if p.size != size { (p.size, p.out) = (size, r.offscreen_output(size.0, size.1)); }
        let since = p.drawn.elapsed().as_secs_f64().min(0.25);
        p.drawn = Instant::now();
        if !ask.paused { p.clock += since; }
        for (part, to) in p.parts.iter_mut().zip(to) { *part += (to - *part) * (1. - (-since as f32 * 4.).exp()); }
        if p.recipe != recipe { (p.recipe, p.tried) = (recipe.clone(), None); }
        r.set_made(p.media, recipe);
        r.update(p.clock);
        let jpeg = if r.made_ready(p.media) { frame(r, &mut p.out, size, Fill::Living(p.media, p.parts), words.as_ref())? } else { Vec::new() };
        let pending = r.made_pending(p.media);
        // Now and then the words are tried on it, at the light this part of the song ends up with.
        if words.is_none() { (p.tried, p.hard) = (None, false); }
        else if !pending && p.tried.is_none_or(|(at, part)| part != ask.part || at.elapsed() >= TRY_WORDS) {
            p.tried = Some((Instant::now(), ask.part));
            p.hard = words.as_ref().and_then(|slide| r.white_on_made(p.media, slide, size, to, STRAY)).is_some_and(|ratio| ratio < READABLE);
        }
        Ok(pb::BackgroundPicture { jpeg, pending, hard_to_read: p.hard, ..Default::default() })
    }

    /// A view that nobody asked for in this time closes.
    fn close_cameras(&mut self, r: &mut Renderer, unused: Duration) {
        self.cameras.retain(|c| {
            let keep = c.asked.elapsed() < unused;
            if !keep { r.unload(c.media); }
            keep
        });
    }

    pub fn close(&mut self, r: &mut Renderer) {
        self.close_cameras(r, Duration::ZERO);
        if let Some(p) = self.preview.take() { r.unload(p.media); }
        for c in self.coming.drain(..) { r.unload(c.media); }
    }
}

/// The lyric over a preview this wide: that of a card, or a plain sample.
fn words(lyric: Option<(&Slide, u32)>, sample: &str, width: u32) -> Option<Slide> {
    let (mut slide, from) = match lyric {
        Some((slide, from)) => (slide.clone(), from),
        None if sample.trim().is_empty() => return None,
        None => {
            let mut slide = renderer::demo_lyric(1, sample);
            if let Some(Element::Text { max_size, style, .. }) = slide.elements.first_mut() {
                *max_size = 84.;
                style.outline_width = 0.;
                style.shadow = [0., 0., 0., 0.35];
                style.shadow_offset = [0., 2.];
                style.shadow_blur = 8.;
            }
            (slide, 1920)
        }
    };
    let k = width as f32 / from.max(1) as f32;
    for element in &mut slide.elements {
        let Element::Text { rect, max_size, style, .. } = element else { continue };
        *rect = rect.map(|v| v * k);
        *max_size *= k;
        style.outline_width *= k;
        style.shadow_offset = style.shadow_offset.map(|v| v * k);
        style.shadow_blur *= k;
        style.band_shape = style.band_shape.map(|shape| shape.map(|v| v * k));
    }
    Some(slide)
}

fn frame(r: &mut Renderer, out: &mut Output, (w, h): (u32, u32), background: Fill, words: Option<&Slide>) -> Result<Vec<u8>, pb::Error> {
    r.render(out, &Scene { background: Some(background), slide_media: &[], props: None, message: None, backdrop: None, column: &[],
        slide: SlideState { current: words, previous: None, progress: 1., transition: Transition::Cut } });
    let px = r.read_rgba(out, AlphaMode::Opaque);
    r.discard_layers();
    if let Some(jpeg) = crate::remote::turbojpeg::rgba(&px, w, h, w as usize * 4, 85, 2 << 20) { return Ok(jpeg); }
    let mut jpeg = Vec::new();
    jpeg_encoder::Encoder::new(&mut jpeg, 85).encode(&px, w as u16, h as u16, jpeg_encoder::ColorType::Rgba)
        .map_err(|_| bad("The preview could not be encoded."))?;
    Ok(jpeg)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn json(id: &str) -> String { serde_json::to_string(&background::ready(id).unwrap().recipe).unwrap() }

    #[test]
    fn a_background_is_saved_renamed_deleted_and_put_back_with_its_id() {
        let save = |id: &str, name: &str| pb::EditBackground { id: id.into(), name: name.into(), recipe: json("laut-tenang"), delete: false };
        let (list, id) = edited(&[], save("", " Natal 2026 ")).unwrap();
        assert_eq!((list.len(), &*list[0].name), (1, "Natal 2026"));
        let (list, same) = edited(&list, save(&id, "Paskah")).unwrap();
        assert_eq!((list.len(), &*list[0].name, &same), (1, "Paskah", &id));
        let (none, _) = edited(&list, pb::EditBackground { id: id.clone(), delete: true, ..Default::default() }).unwrap();
        assert!(none.is_empty());
        assert!(edited(&none, pb::EditBackground { id: id.clone(), delete: true, ..Default::default() }).is_err());
        assert_eq!(edited(&none, save(&id, "Paskah")).unwrap().0, list);
        for (id, name) in [("laut-tenang", "Laut"), ("../x", "Laut"), ("", " ")] { assert!(edited(&[], save(id, name)).is_err()); }
        assert!(edited(&[], pb::EditBackground { name: "x".into(), recipe: "{\"layers\":[{\"kind\":\"none\"}]}".into(), ..Default::default() }).is_err());
    }

    #[test]
    fn the_preview_moves_holds_when_paused_and_follows_the_recipe() {
        let mut r = Renderer::for_slide_check(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let mut maker = Maker::default();
        let mut ask = pb::RenderBackground { session: "a".into(), recipe: json("laut-tenang"), width: 320, words: "KASIH".into(), ..Default::default() };
        let mut draw = |ask: &pb::RenderBackground| {
            loop {
                let p = maker.draw(&mut r, ask, &[], None).unwrap();
                if !p.pending { return p.jpeg; }
                std::thread::sleep(std::time::Duration::from_millis(20));
            }
        };
        let first = draw(&ask);
        assert_eq!(image::load_from_memory(&first).unwrap().width(), 320);
        std::thread::sleep(std::time::Duration::from_millis(200));
        let second = draw(&ask);
        assert_ne!(first, second);
        ask.paused = true;
        let held = draw(&ask);
        std::thread::sleep(std::time::Duration::from_millis(200));
        assert_eq!(draw(&ask), held);
        ask.recipe = json("jumat-agung-tiga-salib");
        assert_ne!(draw(&ask), held);
        // A still for a list needs no session, and an old name finds the background that replaced it.
        let still = |path: &str| pb::RenderBackground { path: path.into(), width: 320, ..Default::default() };
        assert_eq!(draw(&still("art:cross")), draw(&still("latar:jumat-agung-salib-di-tirai")));
        assert_eq!(draw(&still("latar:golgota-senja-merah")), draw(&still("latar:jumat-agung-hujan-di-golgota")));
    }

    #[test]
    fn the_maker_hears_when_white_words_are_hard_to_read() {
        let mut r = Renderer::for_slide_check(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let mut maker = Maker::default();
        let mut hard = |recipe: &Recipe| {
            let ask = pb::RenderBackground { session: "a".into(), recipe: serde_json::to_string(recipe).unwrap(), width: 480, words: "BESAR KARYA-NYA".into(), ..Default::default() };
            loop {
                let p = maker.draw(&mut r, &ask, &[], None).unwrap();
                if !p.pending { return p.hard_to_read; }
                std::thread::sleep(Duration::from_millis(20));
            }
        };
        for id in ["adven-empat-lilin", "natal-jendela-natal", "laut-tenang"] { assert!(!hard(&background::ready(id).unwrap().recipe), "{id}"); }
        let mut bright = background::ready("minggu-biasa-awan-siang").unwrap().recipe.clone();
        let art = bright.art.as_mut().unwrap();
        (art.light, art.calm) = (1., 0.);
        bright.protect = false;
        assert!(hard(&bright));
        bright.protect = true;
        bright.art.as_mut().unwrap().calm = 0.72;
        assert!(!hard(&bright));
    }

    #[test]
    fn every_still_of_a_long_list_arrives_when_all_are_asked_for_in_turn() {
        let mut r = Renderer::for_slide_check(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let mut maker = Maker::default();
        let mut left: Vec<_> = background::CATALOG.ready.iter().filter(|b| b.recipe.pictures().is_empty()).take(COMING * 3).map(|b| format!("latar:{}", b.id)).collect();
        assert_eq!(left.len(), COMING * 3);
        let start = Instant::now();
        while !left.is_empty() {
            assert!(start.elapsed() < Duration::from_secs(60), "still waiting: {left:?}");
            left.retain(|path| maker.draw(&mut r, &pb::RenderBackground { path: path.clone(), width: 160, ..Default::default() }, &[], None).unwrap().pending);
            assert!(maker.coming.len() <= COMING);
            std::thread::sleep(Duration::from_millis(10));
        }
    }
}
