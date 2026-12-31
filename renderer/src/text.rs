//! Text layout (parley), glyph outlines (swash) and their Slug curve data, so text, outline and
//! shadow are drawn from the outlines themselves: sharp at any size, no atlas.

use crate::slug;
use parley::fontique::{Blob, Collection, CollectionOptions, SourceCache};
use parley::{
    Alignment, AlignmentOptions, FontContext, FontData, FontFamily, FontFamilyName, FontStyle,
    FontWeight, Layout, LayoutContext, LineHeight, PositionedLayoutItem, StyleProperty,
};
use std::borrow::Cow;
use std::collections::{HashMap, VecDeque};
use std::path::{Path, PathBuf};
use std::sync::{Arc, OnceLock};
use swash::scale::ScaleContext;

/// Use the same half-pixel rounding allowance for rendering and preflight.
pub(super) fn fits_box(layout: &Layout<()>, width: f32, height: f32) -> bool {
    layout.width() <= width + 0.5 && layout.height() <= height + 0.5
}

/// Font choice for one text box. Missing families fall back to the bundled font.
pub struct FontSpec<'a> {
    pub family: &'a str,
    pub bold: bool,
    pub italic: bool,
    pub align: Alignment,
}

// A slide is often laid out for preloading, the backdrop and the glyphs
// themselves. Reuse the exact shaped text even when a library reload
// replaces the slide IDs. Keep both the entry count and input sizes bounded.
struct Fitted {
    text: String,
    family: String,
    face: (bool, bool, Alignment),
    bounds: (f32, f32, f32, bool, Option<f32>),
    layout: Layout<()>,
    source: Option<String>,
}

pub struct Text {
    fitted: VecDeque<Fitted>,
    font_cx: FontContext,
    layout_cx: LayoutContext<()>,
    scale_cx: ScaleContext,
    /// Family of the bundled font, used when a requested family is missing.
    fallback: String,
    pub slug: slug::Store,
    /// (font, glyph, stroke width in 1/512 em) -> Slug glyph
    slug_cache: HashMap<(u64, u32, u16, u32), Option<slug::Glyph>>,
}

/// One glyph placed by the layout: font, pixel size and baseline origin.
pub struct Placed {
    pub font: FontData,
    pub size: f32,
    pub id: u16,
    pub x: f32,
    pub y: f32,
    /// Index of the entrance group shared by fill, outline and shadow.
    pub reveal: u32,
}

/// Whether a character of `layout` has no glyph in any font and would show as a box.
#[cfg(any(target_os = "linux", test))]
fn missing(layout: &Layout<()>) -> bool {
    layout.lines().any(|line| line.runs().any(|run| run.clusters().any(|c| c.glyphs().any(|g| g.id == 0))))
}

/// The folder of myPresenter's own fonts (ui/assets/fonts/curated, with fonts.json): Flutter's assets
/// beside the core on Windows, in App.framework on a Mac, the source tree when built here.
pub fn curated_dir() -> Option<PathBuf> {
    const FOLDER: &str = "flutter_assets/assets/fonts/curated";
    let exe = std::env::current_exe().ok().and_then(|e| Some(e.parent()?.to_path_buf()));
    exe.iter()
        .flat_map(|d| [d.join("data").join(FOLDER), d.join("../Frameworks/App.framework/Resources").join(FOLDER)])
        .chain([Path::new(env!("CARGO_MANIFEST_DIR")).join("../ui/assets/fonts/curated")])
        .find(|d| d.join("fonts.json").is_file())
}

/// Every font file of [curated_dir], read once for all renderers of this process.
fn curated() -> &'static [Blob<u8>] {
    static FONTS: OnceLock<Vec<Blob<u8>>> = OnceLock::new();
    FONTS.get_or_init(|| {
        let Some(dir) = curated_dir() else {
            eprintln!("myPresenter's fonts are missing: text in them shows in Noto Sans");
            return Vec::new();
        };
        let mut files: Vec<PathBuf> = std::fs::read_dir(&dir).into_iter().flatten().flatten()
            .map(|e| e.path()).filter(|p| p.extension().is_some_and(|x| x == "ttf")).collect();
        files.sort();
        files.iter().filter_map(|p| std::fs::read(p).ok()).map(|d| Blob::new(Arc::new(d))).collect()
    })
}

/// The Chinese font of the operator window, for a Linux computer that has none. Windows and macOS always have one.
#[cfg(target_os = "linux")]
fn chinese() -> Option<Blob<u8>> {
    static FONT: OnceLock<Option<Blob<u8>>> = OnceLock::new();
    FONT.get_or_init(|| {
        let file = std::fs::read(curated_dir()?.with_file_name("NotoSansSC-Han.woff2")).ok()?;
        Some(Blob::new(Arc::new(crate::woff2::open(&file)?)))
    }).clone()
}

impl Text {
    /// `system_fonts` also makes the machine's installed fonts available by family name (the
    /// church's slides use Gill Sans MT, Open Sans, Arial...); checks run without them so the
    /// output is the same on every machine.
    /// Without fonts: a browser draws what the booth laid out.
    #[cfg(target_arch = "wasm32")]
    pub fn empty() -> Self {
        let font_cx = FontContext { collection: Collection::new(CollectionOptions { shared: false, system_fonts: false }), source_cache: SourceCache::default() };
        Text { fitted: VecDeque::new(), font_cx, layout_cx: LayoutContext::new(), scale_cx: ScaleContext::new(), fallback: String::new(), slug: slug::Store::default(), slug_cache: HashMap::new() }
    }

    pub fn new(font: Vec<u8>, system_fonts: bool) -> Self {
        let mut font_cx = FontContext {
            collection: Collection::new(CollectionOptions {
                shared: false,
                system_fonts,
            }),
            source_cache: SourceCache::default(),
        };
        let families = font_cx
            .collection
            .register_fonts(Blob::new(Arc::new(font)), None);
        // Font selection and measurement share the same four real faces on
        // machines with no other fonts, including a newly installed booth.
        for data in [
            include_bytes!("../../assets/fonts/NotoSans-Regular.ttf").as_slice(),
            include_bytes!("../../assets/fonts/NotoSans-Bold.ttf").as_slice(),
            include_bytes!("../../assets/fonts/NotoSans-Italic.ttf").as_slice(),
            include_bytes!("../../assets/fonts/NotoSans-BoldItalic.ttf").as_slice(),
        ] {
            font_cx.collection.register_fonts(Blob::new(Arc::new(data)), None);
        }
        // Registered before the machine's fonts, so a booth with its own Montserrat still draws ours.
        for blob in curated() {
            font_cx.collection.register_fonts(blob.clone(), None);
        }
        let family_id = families.first().expect("font file holds no font").0;
        let fallback = font_cx
            .collection
            .family_name(family_id)
            .expect("font has no family name")
            .to_owned();
        #[allow(unused_mut)]
        let mut text = Self {
            fitted: VecDeque::new(),
            font_cx,
            layout_cx: LayoutContext::new(),
            scale_cx: ScaleContext::new(),
            fallback,
            slug: slug::Store::default(),
            slug_cache: HashMap::new(),
        };
        #[cfg(target_os = "linux")]
        text.add_chinese();
        text
    }

    /// Chinese would show as boxes when no font of this computer has it (#3).
    #[cfg(target_os = "linux")]
    fn add_chinese(&mut self) {
        let any = FontSpec { family: "", bold: false, italic: false, align: Alignment::Start };
        if !missing(&self.layout("神", 16., None, &any)) {
            return;
        }
        let Some(font) = chinese() else { return };
        let han = parley::fontique::Script::from_bytes(*b"Hani");
        let fonts = &mut self.font_cx.collection;
        let ours: Vec<_> = fonts.register_fonts(font, None).into_iter().map(|f| f.0).collect();
        fonts.set_fallbacks(han, ours.into_iter());
    }

    /// Makes a font file usable by family name, for this renderer only (a deck's embedded fonts:
    /// nothing is installed on the machine).
    pub fn add_font(&mut self, data: Vec<u8>) {
        self.fitted.clear(); // A requested family may no longer need a fallback.
        self.font_cx
            .collection
            .register_fonts(Blob::new(Arc::new(data)), None);
    }

    fn layout(
        &mut self,
        text: &str,
        size: f32,
        max_width: Option<f32>,
        font: &FontSpec,
    ) -> Layout<()> {
        // `family` may list candidates ("Gill Sans MT, Gill Sans"); the bundled font comes last.
        let mut families: Vec<FontFamilyName<'static>> = font
            .family
            .split(',')
            .map(str::trim)
            .filter(|f| !f.is_empty())
            .map(|f| FontFamilyName::named(f).into_owned())
            .collect();
        families.push(FontFamilyName::named(&self.fallback).into_owned());
        let mut b = self
            .layout_cx
            .ranged_builder(&mut self.font_cx, text, 1.0, false);
        b.push_default(StyleProperty::FontSize(size));
        b.push_default(StyleProperty::FontFamily(FontFamily::List(families.into())));
        b.push_default(StyleProperty::FontWeight(if font.bold {
            FontWeight::BOLD
        } else {
            FontWeight::NORMAL
        }));
        if font.italic {
            b.push_default(StyleProperty::FontStyle(FontStyle::Italic));
        }
        b.push_default(StyleProperty::LineHeight(LineHeight::FontSizeRelative(
            1.15,
        )));
        let mut layout = b.build(text);
        layout.set_alignment(font.align, AlignmentOptions::default());
        layout.break_all_lines(max_width);
        layout
    }

    /// Whether one of `families` ("Gill Sans MT, Gill Sans") is installed or bundled, so its text
    /// is not drawn in the fallback font.
    pub fn has_family(&mut self, families: &str) -> bool {
        families
            .split(',')
            .map(str::trim)
            .filter(|f| !f.is_empty())
            .any(|f| self.font_cx.collection.family_id(f).is_some())
    }

    // Fontique's name index includes every localized alias for each face.
    // Offer the primary name once. Saved aliases still resolve in has_family.
    pub fn family_names(&mut self) -> impl Iterator<Item = String> + '_ {
        let fonts = &mut self.font_cx.collection;
        let ids: Vec<_> = fonts.family_ids().collect();
        ids.into_iter().filter_map(|id| fonts.family_name(id).map(str::to_owned))
    }

    /// The lines `text` takes at `size` in `width`, broken as rendering breaks them (no shrinking).
    pub fn line_count(&mut self, text: &str, size: f32, width: f32, font: &FontSpec) -> usize {
        self.layout(&join_hyphens(text), size, Some(width), font)
            .len()
    }

    /// `text` on one line at `size` as outlines in pixels, y down, the line box's top left at 0, 0,
    /// and the line box's width and height (font samples).
    pub fn line_path(&mut self, text: &str, size: f32, font: &FontSpec) -> (kurbo::BezPath, [f32; 2]) {
        let layout = self.layout(text, size, None, font);
        let mut path = kurbo::BezPath::new();
        for p in self.placed(&layout, [0.0, 0.0]) {
            if let Some(glyph) = self.outline(&p.font, p.id) {
                let at = kurbo::Affine::translate((p.x as f64, p.y as f64))
                    * kurbo::Affine::scale_non_uniform(p.size as f64, -p.size as f64);
                path.extend((at * glyph).elements().iter().copied());
            }
        }
        (path, [layout.width(), layout.height()])
    }

    /// With a minimum scale, use the largest size that fits. When the
    /// minimum still overflows, keep that size so the editor and preflight
    /// can point out the exact problem instead of hiding it in tiny type.
    /// With `wrap` off (lyrics kept as authored) lines break only where the author broke them.
    pub fn fit(
        &mut self,
        text: &str,
        max_size: f32,
        w: f32,
        h: f32,
        wrap: bool,
        min_scale: Option<f32>,
        font: &FontSpec,
    ) -> Layout<()> {
        self.fit_source(text, max_size, w, h, wrap, min_scale, font).0
    }

    // Parley reports byte ranges in the shaped source, including word joiners
    // and balanced line breaks. Keep that exact string for lyric matching.
    pub fn fit_source<'a>(
        &mut self,
        text: &'a str,
        max_size: f32,
        w: f32,
        h: f32,
        wrap: bool,
        min_scale: Option<f32>,
        font: &FontSpec,
    ) -> (Layout<()>, Cow<'a, str>) {
        let face = (font.bold, font.italic, font.align);
        let bounds = (max_size, w, h, wrap, min_scale);
        if let Some(hit) = self.fitted.iter().rev().find(|f| {
            f.bounds == bounds && f.face == face && f.family == font.family && f.text == text
        }) {
            let source = hit.source.clone().map_or(Cow::Borrowed(text), Cow::Owned);
            return (hit.layout.clone(), source);
        }

        let (layout, source) = self.fit_uncached(text, max_size, w, h, wrap, min_scale, font);
        if text.len() + font.family.len() <= 1024 {
            if self.fitted.len() == 64 {
                self.fitted.pop_front();
            }
            self.fitted.push_back(Fitted {
                text: text.to_owned(),
                family: font.family.to_owned(),
                face,
                bounds,
                layout: layout.clone(),
                source: match &source {
                    Cow::Owned(s) => Some(s.clone()),
                    Cow::Borrowed(_) => None,
                },
            });
        }
        (layout, source)
    }

    fn fit_uncached<'a>(
        &mut self,
        text: &'a str,
        max_size: f32,
        w: f32,
        h: f32,
        wrap: bool,
        min_scale: Option<f32>,
        font: &FontSpec,
    ) -> (Layout<()>, Cow<'a, str>) {
        let joined = join_hyphens(text);
        let text = joined.as_ref();
        let fits = |l: &Layout<()>| fits_box(l, w, h);
        let max_width = wrap.then_some(w);
        let layout = self.layout(text, max_size, max_width, font);
        if min_scale.is_none() || fits(&layout) {
            return if wrap {
                self.balance(joined, max_size, w, font, layout)
            } else {
                (layout, joined)
            };
        }
        let floor = max_size * min_scale.unwrap_or_default().clamp(0., 1.);
        let (mut lo, mut hi) = (floor.max(4.0).min(max_size), max_size);
        if lo >= hi { return (layout, joined); }
        for _ in 0..12 {
            let mid = (lo + hi) / 2.0;
            if fits(&self.layout(text, mid, max_width, font)) {
                lo = mid
            } else {
                hi = mid
            }
        }
        let layout = self.layout(text, lo, max_width, font);
        if wrap {
            self.balance(joined, lo, w, font, layout)
        } else {
            (layout, joined)
        }
    }

    /// Wrapped lines balanced, as CSS `text-wrap: balance`: the narrowest width that keeps the same
    /// number of lines, so "BESAR SETIA KASIH-MU YA" / "TUHAN" becomes "BESAR SETIA" / "KASIH-MU YA
    /// TUHAN". Those breaks become explicit and the text is laid out in the full width again, so the
    /// alignment within the box and the callers stay as they were.
    fn balance<'a>(
        &mut self,
        text: Cow<'a, str>,
        size: f32,
        w: f32,
        font: &FontSpec,
        layout: Layout<()>,
    ) -> (Layout<()>, Cow<'a, str>) {
        let lines = layout.len();
        if lines <= text.split('\n').count() {
            return (layout, text); // nothing wrapped
        }
        let (mut lo, mut hi) = (0.0f32, w);
        for _ in 0..10 {
            let mid = (lo + hi) / 2.0;
            if self.layout(&text, size, Some(mid), font).len() <= lines {
                hi = mid
            } else {
                lo = mid
            }
        }
        let narrow = self.layout(&text, size, Some(hi), font);
        let broken = narrow
            .lines()
            .map(|l| text[l.text_range()].trim_end())
            .collect::<Vec<_>>()
            .join("\n");
        let balanced = self.layout(&broken, size, Some(w), font);
        if balanced.len() == lines {
            (balanced, Cow::Owned(broken))
        } else {
            (layout, text)
        }
    }

    /// One quad per visible glyph, positioned with `origin` as the top-left of the layout box.
    /// Every glyph of `layout` with its font, size and baseline position, `origin` at the top left.
    pub fn placed(&self, layout: &Layout<()>, origin: [f32; 2]) -> Vec<Placed> {
        let mut out = Vec::new();
        for line in layout.lines() {
            for item in line.items() {
                let PositionedLayoutItem::GlyphRun(run) = item else {
                    continue;
                };
                let font = run.run().font();
                let size = run.run().font_size();
                for g in run.positioned_glyphs() {
                    out.push(Placed {
                        font: font.clone(),
                        size,
                        id: g.id as u16,
                        x: origin[0] + g.x,
                        y: origin[1] + g.y,
                        reveal: 0,
                    });
                }
            }
        }
        out
    }

    /// Ink box of each line of `layout` with `origin` at its top left (x0, y0, x1, y1), and its
    /// text size; lines without ink (empty, spaces) are left out.
    pub fn line_boxes(&mut self, layout: &Layout<()>, origin: [f32; 2]) -> Vec<[f32; 5]> {
        self.line_ink(layout, origin).into_iter().map(|(b, _)| b).collect()
    }

    /// [`Self::line_boxes`] with the baseline of each line.
    pub fn line_ink(&mut self, layout: &Layout<()>, origin: [f32; 2]) -> Vec<([f32; 5], f32)> {
        let mut out = Vec::new();
        for line in layout.lines() {
            let mut b = [f32::MAX, f32::MAX, f32::MIN, f32::MIN, 0.0];
            for item in line.items() {
                let PositionedLayoutItem::GlyphRun(run) = item else {
                    continue;
                };
                let (font, size) = (run.run().font().clone(), run.run().font_size());
                for g in run.positioned_glyphs() {
                    let Some(glyph) = self.slug_glyph(&font, g.id as u16, 0.0) else {
                        continue;
                    };
                    let [gx0, gy0, gx1, gy1] = glyph.bbox; // em, y up
                    let (x, y) = (origin[0] + g.x, origin[1] + g.y);
                    b = [
                        b[0].min(x + gx0 * size),
                        b[1].min(y - gy1 * size),
                        b[2].max(x + gx1 * size),
                        b[3].max(y - gy0 * size),
                        b[4].max(size),
                    ];
                }
            }
            if b[0] < b[2] {
                out.push((b, origin[1] + line.metrics().baseline));
            }
        }
        out
    }

    /// The glyph's outline in em units, y up.
    pub fn outline(&mut self, font: &FontData, id: u16) -> Option<kurbo::BezPath> {
        let font_ref = swash::FontRef::from_index(font.data.data(), font.index as usize)?;
        let mut scaler = self
            .scale_cx
            .builder(font_ref)
            .size(1.0)
            .hint(false)
            .build();
        let outline = scaler.scale_outline(id)?;
        use swash::zeno::{Command, PathData};
        let mut path = kurbo::BezPath::new();
        let p = |v: swash::zeno::Point| (v.x as f64, v.y as f64);
        for c in outline.path().commands() {
            match c {
                Command::MoveTo(a) => path.move_to(p(a)),
                Command::LineTo(a) => path.line_to(p(a)),
                Command::QuadTo(c, a) => path.quad_to(p(c), p(a)),
                Command::CurveTo(c1, c2, a) => path.curve_to(p(c1), p(c2), p(a)),
                Command::Close => path.close_path(),
            }
        }
        Some(path)
    }

    /// The Slug glyph for `id`, or for its outline stroked `stroke` em wide on each side.
    pub fn slug_glyph(&mut self, font: &FontData, id: u16, stroke: f32) -> Option<slug::Glyph> {
        let steps = (stroke * 512.0).round() as u32; // 1/512 em: under 0.1 px at 50 px text
        let key = (font.data.id(), font.index, id, steps);
        if let Some(g) = self.slug_cache.get(&key) {
            return *g;
        }
        let glyph = self.outline(font, id).and_then(|path| {
            if steps == 0 {
                return self.slug.add(&path);
            }
            let width = 2.0 * steps as f64 / 512.0; // centred on the edge: half shows outside the fill
            let style = kurbo::Stroke::new(width).with_join(kurbo::Join::Round);
            let stroked =
                kurbo::stroke(path, &style, &kurbo::StrokeOpts::default(), slug::ACCURACY);
            self.slug.add(&stroked)
        });
        self.slug_cache.insert(key, glyph);
        glyph
    }
}

/// "kasih-Mu", "firman-Nya", "hari-hari": UAX #14 allows a line break after a hyphen, so a wrapped
/// lyric line ended in "KASIH-" with "MU" alone below (1,741 of the church's lyric slides have such
/// a word). A word joiner (U+2060, no glyph) after a hyphen between two letters forbids that break;
/// stored and searched text keeps the plain hyphen.
pub(super) fn join_hyphens(text: &str) -> Cow<'_, str> {
    if !text.contains('-') {
        return Cow::Borrowed(text);
    }
    let mut out = String::with_capacity(text.len() + 12);
    let mut chars = text.chars().peekable();
    let mut prev = None;
    while let Some(c) = chars.next() {
        out.push(c);
        if c == '-'
            && prev.is_some_and(char::is_alphanumeric)
            && chars.peek().is_some_and(|n| n.is_alphanumeric())
        {
            out.push('\u{2060}');
        }
        prev = Some(c);
    }
    Cow::Owned(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    // Without a font of the computer, as on a new Linux: both scripts of the Union Version, with their punctuation.
    #[cfg(target_os = "linux")]
    #[test]
    fn chinese_shows_without_a_system_font() {
        let mut t = Text::new(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let any = FontSpec { family: "Montserrat", bold: true, italic: false, align: Alignment::Center };
        for text in ["「神爱世人，甚至将他的独生子赐给他们，叫一切信他的，不至灭亡，反得永生。」", "「　神愛世人，甚至將他的獨生子賜給他們，叫一切信他的，不至滅亡，反得永生。」 John 3:16"] {
            assert!(!missing(&t.layout(text, 60., Some(900.), &any)), "{text}");
        }
        assert!(missing(&t.layout("ᚠ", 60., None, &any)), "a character that no font has is still found");
    }

    #[test]
    fn repeated_fits_keep_source_ranges_and_respect_style_changes() {
        let font = include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec();
        let mut t = Text::new(font.clone(), false);
        let mut spec = FontSpec { family: "", bold: false, italic: false, align: Alignment::Center };
        let text = "A well-lit room";
        let (wide, source) = t.fit_source(text, 48., 900., 240., true, None, &spec);
        let (again, repeated) = t.fit_source(text, 48., 900., 240., true, None, &spec);
        assert!(source.contains('\u{2060}'));
        assert_eq!(source, repeated);
        assert_eq!(wide.width(), again.width());
        assert_eq!(t.fitted.len(), 1);

        let narrow = t.fit(text, 48., 160., 240., true, None, &spec);
        assert!(narrow.len() > wide.len());
        let smaller = t.fit(text, 48., 160., 240., false, Some(0.), &spec);
        assert!(smaller.width() < wide.width());
        spec.align = Alignment::Start;
        t.fit(text, 48., 160., 240., false, Some(0.), &spec);
        spec.family = "Noto Sans";
        t.fit(text, 48., 160., 240., false, Some(0.), &spec);
        t.fit("Another line", 48., 160., 240., false, Some(0.), &spec);
        assert_eq!(t.fitted.len(), 6);
        t.add_font(font);
        assert!(t.fitted.is_empty());
    }

    // The width that used to give "BESAR SETIA KASIH-" / "MU" must now keep KASIH-MU whole.
    #[test]
    fn hyphenated_words_stay_whole() {
        let font = include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec();
        let mut t = Text::new(font, false);
        let spec = FontSpec {
            family: "",
            bold: true,
            italic: false,
            align: Alignment::Center,
        };
        let text = "BESAR SETIA KASIH-MU";
        let lines = |l: &Layout<()>, s: &str| -> Vec<String> {
            l.lines()
                .map(|line| s[line.text_range()].trim().to_owned())
                .collect()
        };
        let at_limit = t.fit(text, 60., 88., 80., false, Some(0.8), &spec);
        assert!(!fits_box(&at_limit, 88., 80.));
        assert_eq!(at_limit.lines().next().unwrap().runs().next().unwrap().font_size(), 48.);
        let unrestricted = t.fit(text, 60., 88., 80., false, Some(0.), &spec);
        assert!(fits_box(&unrestricted, 88., 80.));
        let mut broke = false;
        for w in (300..900).step_by(10) {
            let plain = t.layout(text, 60.0, Some(w as f32), &spec);
            broke |= lines(&plain, text).iter().any(|l| l.ends_with('-'));
            let joined = join_hyphens(text);
            let fixed = t.fit(text, 60.0, w as f32, 1000.0, true, None, &spec);
            assert!(
                !lines(&fixed, &joined).iter().any(|l| l.ends_with('-')),
                "width {w}: {:?}",
                lines(&fixed, &joined)
            );
        }
        assert!(
            broke,
            "no width broke after the hyphen without the joiner; the test proves nothing"
        );
        assert_eq!(join_hyphens("hari-hari - Mu"), "hari-\u{2060}hari - Mu");

        // A wrapped line never leaves one word alone below the rest: the lines stay near each
        // other's length ("TUHAN" alone under "BESAR SETIA KASIH-MU YA" is about 0.2 of it).
        let mut wrapped = 0;
        for w in (400..1200).step_by(20) {
            let l = t.fit(
                "BESAR SETIA KASIH-MU YA TUHAN",
                60.0,
                w as f32,
                1000.0,
                true,
                None,
                &spec,
            );
            if l.len() == 2 {
                wrapped += 1;
                let a: Vec<f32> = l.lines().map(|x| x.metrics().advance).collect();
                assert!(
                    a[0].min(a[1]) / a[0].max(a[1]) > 0.4,
                    "width {w}: line advances {a:?}"
                );
            }
        }
        assert!(
            wrapped > 0,
            "no width wrapped into two lines; the test proves nothing"
        );
    }
}
