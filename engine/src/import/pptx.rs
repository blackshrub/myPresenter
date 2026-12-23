//! PowerPoint (.pptx) reader. It keeps what a picture of a slide loses: each slide's text (for
//! search, the stage's next point and notes), the fonts it uses and embeds, and its click builds.
//! `DeckSlide::slide` is the slide as today's model elements, used to measure how close our own
//! renderer gets to PowerPoint (docs/import/pptx.md). Decks come from speakers' USB sticks, so
//! the package is untrusted: sizes are capped and nothing in it is executed or installed.

#[cfg(test)]
mod fidelity;
mod graphics;
mod motion;
mod objects;
mod track;
mod writeback;
pub use graphics::Gradient;
pub use motion::Build;
pub use objects::Clip;
pub use track::Track;
pub use writeback::rewrite;

use crate::model::*;
use roxmltree::{Document, Node};
use std::collections::{BTreeSet, HashMap};
use std::io::Read;

const A: &str = "http://schemas.openxmlformats.org/drawingml/2006/main";
const P: &str = "http://schemas.openxmlformats.org/presentationml/2006/main";
const R: &str = "http://schemas.openxmlformats.org/officeDocument/2006/relationships";
const MAX_PART: u64 = 256 << 20;
const MAX_TOTAL: u64 = 1 << 30;

pub struct Deck {
    /// Slide size in EMU (914400 per inch).
    pub size_emu: [i64; 2],
    pub slides: Vec<DeckSlide>,
    pub embedded: Vec<EmbeddedFont>,
    /// Picture parts the slides use, by package path (Image elements name them as "pptx:<path>").
    pub media: HashMap<String, Vec<u8>>,
}

#[derive(Default)]
pub struct DeckSlide {
    part: String,
    anchors: HashMap<usize, writeback::Anchor>,
    additions: Vec<writeback::Insert>,
    removed: BTreeSet<usize>,
    run_styles: HashMap<usize, (String, f32)>,
    pub title: String,
    /// Every paragraph with text on the slide itself (not its layout's or master's decoration), in
    /// drawing order, without bullets.
    pub paragraphs: Vec<String>,
    /// For each paragraph, the build click that shows it: 0 with the slide, 1 on the first click...
    pub appear: Vec<u32>,
    /// (shape id, paragraph index in the shape) -> index in `paragraphs`, for the build timeline.
    para_of: HashMap<(u32, usize), usize>,
    pub notes: String,
    /// Typefaces the slide's text asks for, theme fonts resolved.
    pub fonts: BTreeSet<String>,
    /// Clicks its build animations take before the slide is complete.
    pub clicks: usize,
    /// Automatic effects after the slide transition, before the first click.
    pub opening: Build,
    /// Each element is one advance in the main PowerPoint sequence.
    pub builds: Vec<Build>,
    pub simplified_motion: bool,
    pub hidden: bool,
    /// Tables, charts, SmartArt and other frames the editable slide leaves out.
    pub skipped: usize,
    /// The first object painted by the slide itself, after master/layout decoration.
    pub foreground: usize,
    pub gradients: HashMap<usize, Gradient>,
    pub background_gradient: Option<Gradient>,
    pub rich: HashMap<usize, Vec<Vec<TextBox>>>,
    pub clips: Vec<Clip>,
    pub tracks: Vec<Track>,
    pub missing_media: bool,
    pub approximate: bool,
    pub effect_count: usize,
    pub effect_edit: String,
    pub transition_edit: String,
    /// A single editable box cannot retain all original run styles.
    pub mixed_fonts: bool,
    pub slide: Slide,
}

pub struct EmbeddedFont {
    pub typeface: String,
    /// regular, bold, italic or boldItalic
    pub style: String,
    /// OS/2 fsType: 2 forbids embedding, 4 allows preview and print, 8 editing, 0 installing.
    pub fs_type: u16,
    /// The TrueType file; None when fsType forbids embedding or the part does not decode.
    pub data: Option<Vec<u8>>,
}

pub fn read(bytes: &[u8]) -> Result<Deck, String> {
    let pkg = Package::open(bytes)?;
    let pres_xml = pkg
        .text("ppt/presentation.xml")
        .ok_or("no ppt/presentation.xml: not a PowerPoint file")?;
    let pres = Document::parse(pres_xml).map_err(|e| e.to_string())?;
    let root = pres.root_element();
    let sz = child(root, P, "sldSz").ok_or("no slide size")?;
    let size_emu = [
        num(sz, "cx").unwrap_or(12192000.0) as i64,
        num(sz, "cy").unwrap_or(6858000.0) as i64,
    ];
    let rels = pkg.rels("ppt/presentation.xml");

    let mut embedded = Vec::new();
    if let Some(list) = child(root, P, "embeddedFontLst") {
        for f in list
            .children()
            .filter(|n| n.has_tag_name((P, "embeddedFont")))
        {
            let typeface = child(f, P, "font")
                .and_then(|n| n.attribute("typeface"))
                .unwrap_or("")
                .to_owned();
            for style in ["regular", "bold", "italic", "boldItalic"] {
                let Some(part) = child(f, P, style)
                    .and_then(|n| n.attribute((R, "id")))
                    .and_then(|id| rels.get(id))
                else {
                    continue;
                };
                let Some(eot) = pkg.files.get(part.as_str()) else {
                    continue;
                };
                let fs_type = eot
                    .get(32..34)
                    .map_or(0, |b| u16::from_le_bytes([b[0], b[1]]));
                // fsType bit 1 alone (restricted licence) forbids any use outside the author's machine
                let data = if fs_type & 0x000E == 0x0002 {
                    None
                } else {
                    eotrs::decode(eot).map(|f| f.data)
                };
                embedded.push(EmbeddedFont {
                    typeface: typeface.clone(),
                    style: style.to_owned(),
                    fs_type,
                    data,
                });
            }
        }
    }

    let width_px = 1920.0;
    let px = width_px / size_emu[0] as f32;
    let mut slides = Vec::new();
    let mut media = HashMap::new();
    let ids = child(root, P, "sldIdLst")
        .map(|l| {
            l.children()
                .filter(|n| n.is_element())
                .filter_map(|n| n.attribute((R, "id")))
                .collect::<Vec<_>>()
        })
        .unwrap_or_default();
    for (i, rid) in ids.into_iter().enumerate() {
        let Some(path) = rels.get(rid) else { continue };
        let ctx = context(&pkg, path, pres_xml)?;
        let mut out = DeckSlide {
            part: path.clone(),
            hidden: ctx.slide().root_element().attribute("show") == Some("0"),
            ..Default::default()
        };
        out.slide = Slide {
            id: format!("slide{}", i + 1),
            label: format!("{}", i + 1),
            enabled: true,
            size: [width_px, size_emu[1] as f32 * px],
            ..Default::default()
        };
        ctx.fill_slide(&mut out, px, &mut media, &pkg);
        out.slide.pptx_alpha = ctx.slide().descendants().any(|n| {
            n.has_tag_name((objects::MP, "output")) && n.attribute("transparent") == Some("1")
        });
        out.protect_references(ctx.slide());
        out.read_motion(ctx.slide());
        out.complete_media();
        out.morph(ctx.slide(), slides.last());
        out.notes = pkg
            .rels(path)
            .values()
            .find(|t| t.contains("notesSlides/"))
            .and_then(|n| pkg.text(n))
            .and_then(|x| Document::parse(x).ok())
            .map(|d| notes_text(&d))
            .unwrap_or_default();
        out.slide.notes = out.notes.clone();
        out.clicks = ctx
            .slide()
            .descendants()
            .filter(|n| {
                n.has_tag_name((P, "cTn")) && n.attribute("nodeType") == Some("clickEffect")
            })
            .count();
        out.appear = appear(
            &ctx.slide().root_element(),
            &out.para_of,
            out.paragraphs.len(),
        );
        slides.push(out);
    }
    Ok(Deck {
        size_emu,
        slides,
        embedded,
        media,
    })
}

struct Package {
    files: HashMap<String, Vec<u8>>,
}

impl Package {
    fn open(bytes: &[u8]) -> Result<Self, String> {
        let mut zip = zip::ZipArchive::new(std::io::Cursor::new(bytes))
            .map_err(|e| format!("not a zip package: {e}"))?;
        let mut files = HashMap::new();
        let mut total = 0;
        for i in 0..zip.len() {
            let mut f = zip.by_index(i).map_err(|e| e.to_string())?;
            if !f.is_file() {
                continue;
            }
            total += f.size();
            if f.size() > MAX_PART || total > MAX_TOTAL {
                return Err("package too large".into());
            }
            let mut b = Vec::with_capacity(f.size() as usize);
            f.by_ref()
                .take(MAX_PART)
                .read_to_end(&mut b)
                .map_err(|e| e.to_string())?;
            files.insert(f.name().map_err(|e| e.to_string())?.into_owned(), b);
        }
        Ok(Self { files })
    }

    fn text(&self, path: &str) -> Option<&str> {
        self.files
            .get(path)
            .and_then(|b| std::str::from_utf8(b.strip_prefix(b"\xEF\xBB\xBF").unwrap_or(b)).ok())
    }

    /// Relationship id -> package path of the target, for `part`.
    fn rels(&self, part: &str) -> HashMap<String, String> {
        let (dir, name) = part.rsplit_once('/').unwrap_or(("", part));
        let Some(x) = self.text(&format!("{dir}/_rels/{name}.rels")) else {
            return HashMap::new();
        };
        let Ok(doc) = Document::parse(x) else {
            return HashMap::new();
        };
        doc.root_element()
            .children()
            .filter(|n| n.is_element() && n.attribute("TargetMode") != Some("External"))
            .filter_map(|n| {
                Some((
                    n.attribute("Id")?.to_owned(),
                    resolve(dir, n.attribute("Target")?),
                ))
            })
            .collect()
    }
}

fn resolve(dir: &str, target: &str) -> String {
    let mut parts: Vec<&str> = if target.starts_with('/') {
        Vec::new()
    } else {
        dir.split('/').filter(|s| !s.is_empty()).collect()
    };
    for seg in target.split('/') {
        match seg {
            "" | "." => {}
            ".." => {
                parts.pop();
            }
            s => parts.push(s),
        }
    }
    parts.join("/")
}

struct Ctx<'a> {
    slide: Document<'a>,
    slide_path: String,
    layout: Option<(Document<'a>, String)>,
    master: Option<(Document<'a>, String)>,
    theme: Theme,
    default_style: Option<Document<'a>>,
}

// shortcut: layouts, masters and themes are parsed again for every slide (about 1 ms each); cache
// them by path if decks with hundreds of slides import slowly
fn context<'a>(pkg: &'a Package, slide: &str, pres_xml: &'a str) -> Result<Ctx<'a>, String> {
    let doc = |p: &str| pkg.text(p).and_then(|x| Document::parse(x).ok());
    let slide_doc = doc(slide).ok_or(format!("{slide} does not parse"))?;
    let layout_path = pkg
        .rels(slide)
        .into_values()
        .find(|t| t.contains("slideLayouts/"));
    let master_path = layout_path.as_ref().and_then(|l| {
        pkg.rels(l)
            .into_values()
            .find(|t| t.contains("slideMasters/"))
    });
    let theme_path = master_path
        .as_ref()
        .and_then(|m| pkg.rels(m).into_values().find(|t| t.contains("theme/")));
    let master = master_path
        .as_ref()
        .and_then(|p| doc(p).map(|d| (d, p.clone())));
    let theme = Theme::read(
        theme_path.as_deref().and_then(|p| pkg.text(p)),
        master.as_ref().map(|m| &m.0),
    );
    // presentation.xml's defaultTextStyle styles plain text boxes
    let default_style = Document::parse(pres_xml).ok();
    Ok(Ctx {
        slide: slide_doc,
        slide_path: slide.to_owned(),
        layout: layout_path
            .as_ref()
            .and_then(|p| doc(p).map(|d| (d, p.clone()))),
        master,
        theme,
        default_style,
    })
}

#[derive(Default)]
struct Theme {
    major: String,
    minor: String,
    /// Scheme colour name (dk1, accent1, ... and the master's mapped bg1, tx1, ...) -> colour.
    colors: HashMap<String, [f32; 4]>,
    fill_styles: Vec<[f32; 4]>,
}

impl Theme {
    fn read(xml: Option<&str>, master: Option<&Document>) -> Self {
        let mut t = Theme {
            major: "Calibri Light".into(),
            minor: "Calibri".into(),
            ..Default::default()
        };
        let Some(doc) = xml.and_then(|x| Document::parse(x).ok()) else {
            return t;
        };
        let r = doc.root_element();
        if let Some(f) = r
            .descendants()
            .find(|n| n.has_tag_name((A, "majorFont")))
            .and_then(|n| child(n, A, "latin"))
            .and_then(|n| n.attribute("typeface"))
        {
            t.major = f.to_owned();
        }
        if let Some(f) = r
            .descendants()
            .find(|n| n.has_tag_name((A, "minorFont")))
            .and_then(|n| child(n, A, "latin"))
            .and_then(|n| n.attribute("typeface"))
        {
            t.minor = f.to_owned();
        }
        if let Some(scheme) = r.descendants().find(|n| n.has_tag_name((A, "clrScheme"))) {
            for c in scheme.children().filter(|n| n.is_element()) {
                if let Some(v) = c
                    .children()
                    .find(|n| n.is_element())
                    .and_then(|n| {
                        n.attribute("val")
                            .filter(|_| n.tag_name().name() == "srgbClr")
                            .or(n.attribute("lastClr"))
                    })
                    .and_then(hex)
                {
                    t.colors.insert(c.tag_name().name().to_owned(), v);
                }
            }
        }
        if let Some(map) = master.and_then(|m| child(m.root_element(), P, "clrMap")) {
            for a in map.attributes() {
                if let Some(c) = t.colors.get(a.value()).copied() {
                    t.colors.insert(a.name().to_owned(), c);
                }
            }
        }
        if let Some(fills) = r
            .descendants()
            .find(|n| n.has_tag_name((A, "fillStyleLst")))
        {
            let fills: Vec<_> = fills
                .children()
                .filter(|n| n.is_element())
                .map(|f| t.fill(f).unwrap_or([0.0; 4]))
                .collect();
            t.fill_styles = fills;
        }
        t
    }

    fn typeface(&self, face: &str) -> String {
        match face {
            "+mj-lt" | "+mj-ea" | "+mj-cs" => self.major.clone(),
            "+mn-lt" | "+mn-ea" | "+mn-cs" => self.minor.clone(),
            f => f.to_owned(),
        }
    }

    /// A colour element (srgbClr, schemeClr, sysClr, prstClr) with its modifiers.
    fn color(&self, c: Node, ph_color: Option<[f32; 4]>) -> Option<[f32; 4]> {
        let base = match c.tag_name().name() {
            "srgbClr" => hex(c.attribute("val")?),
            "sysClr" => hex(c.attribute("lastClr")?),
            "schemeClr" => match c.attribute("val")? {
                "phClr" => ph_color,
                v => self.colors.get(v).copied(),
            },
            "prstClr" => match c.attribute("val")? {
                "white" => Some([1.0; 4]),
                _ => Some([0.0, 0.0, 0.0, 1.0]),
            },
            _ => None,
        }?;
        let mut rgba = base;
        let (mut lum_mod, mut lum_off) = (1.0, 0.0);
        for m in c.children().filter(|n| n.is_element()) {
            let v = num(m, "val").unwrap_or(100000.0) / 100000.0;
            match m.tag_name().name() {
                "alpha" => rgba[3] = v,
                "lumMod" => lum_mod = v,
                "lumOff" => lum_off = v,
                "shade" => (0..3).for_each(|i| rgba[i] *= v),
                "tint" => (0..3).for_each(|i| rgba[i] = rgba[i] * v + (1.0 - v)),
                _ => {}
            }
        }
        if lum_mod != 1.0 || lum_off != 0.0 {
            let (h, s, l) = hsl(rgba);
            let rgb = from_hsl(h, s, (l * lum_mod + lum_off).clamp(0.0, 1.0));
            rgba = [rgb[0], rgb[1], rgb[2], rgba[3]];
        }
        Some(rgba)
    }

    /// The colour of a fill (solidFill, or a gradFill's first stop: gradients are not in the model).
    fn fill(&self, f: Node) -> Option<[f32; 4]> {
        match f.tag_name().name() {
            "solidFill" => f
                .children()
                .find(|n| n.is_element())
                .and_then(|c| self.color(c, None)),
            "gradFill" => f
                .descendants()
                .find(|n| n.has_tag_name((A, "gs")))
                .and_then(|gs| gs.children().find(|n| n.is_element()))
                .and_then(|c| self.color(c, None)),
            _ => None,
        }
    }
}

impl<'a> Ctx<'a> {
    fn slide(&self) -> &Document<'a> {
        &self.slide
    }

    fn fill_slide(
        &self,
        out: &mut DeckSlide,
        px: f32,
        media: &mut HashMap<String, Vec<u8>>,
        pkg: &Package,
    ) {
        // background: the slide's, else its layout's, else its master's
        let mut chain: Vec<(&Document, String)> = vec![(&self.slide, self.slide_path.clone())];
        if let Some((d, p)) = &self.layout {
            chain.push((d, p.clone()));
        }
        if let Some((d, p)) = &self.master {
            chain.push((d, p.clone()));
        }
        for (doc, path) in &chain {
            let Some(bg) = child(doc.root_element(), P, "cSld").and_then(|c| child(c, P, "bg"))
            else {
                continue;
            };
            if let Some(bg_pr) = child(bg, P, "bgPr") {
                if let Some(blip) = bg_pr.descendants().find(|n| n.has_tag_name((A, "blip"))) {
                    if let Some(img) = self.picture(pkg, path, blip, media) {
                        out.slide.elements.push(Element::Image { group: String::new(),
                            name: "Background".into(),
                            rect: [0.0, 0.0, out.slide.size[0], out.slide.size[1]],
                            path: img,
                            opacity: 1.0,
                        });
                    }
                } else {
                    out.background_gradient =
                        child(bg_pr, A, "gradFill").and_then(|g| self.theme.gradient(g));
                    out.slide.background = bg_pr
                        .children()
                        .find(|n| n.is_element())
                        .and_then(|f| self.theme.fill(f));
                }
            } else if let Some(r) = child(bg, P, "bgRef") {
                let ph = r
                    .children()
                    .find(|n| n.is_element())
                    .and_then(|c| self.theme.color(c, None));
                out.slide.background = ph.or_else(|| self.theme.fill_styles.first().copied());
            }
            break;
        }
        let show = |d: &Document| d.root_element().attribute("showMasterSp") != Some("0");
        if show(&self.slide) {
            if let Some((m, mp)) = &self.master
                && self.layout.as_ref().is_none_or(|(l, _)| show(l))
            {
                self.shapes(m, mp, out, px, media, pkg, true);
            }
            if let Some((l, lp)) = &self.layout {
                self.shapes(l, lp, out, px, media, pkg, true);
            }
        }
        out.foreground = out.slide.elements.len();
        self.shapes(&self.slide, &self.slide_path, out, px, media, pkg, false);
    }

    fn picture(
        &self,
        pkg: &Package,
        part: &str,
        blip: Node,
        media: &mut HashMap<String, Vec<u8>>,
    ) -> Option<String> {
        let target = pkg.rels(part).get(blip.attribute((R, "embed"))?)?.clone();
        let bytes = pkg.files.get(&target)?;
        media.entry(target.clone()).or_insert_with(|| bytes.clone());
        Some(format!("pptx:{target}"))
    }

    /// Shapes of one spTree, back to front. On layouts and masters only the decoration is drawn.
    #[allow(clippy::too_many_arguments)]
    fn shapes<'s>(
        &'s self,
        doc: &'s Document<'a>,
        part: &str,
        out: &mut DeckSlide,
        px: f32,
        media: &mut HashMap<String, Vec<u8>>,
        pkg: &Package,
        decoration_only: bool,
    ) {
        let Some(tree) = child(doc.root_element(), P, "cSld").and_then(|c| child(c, P, "spTree"))
        else {
            return;
        };
        self.group(tree, part, out, px, media, pkg, decoration_only, &|r| r);
    }

    #[allow(clippy::too_many_arguments)]
    fn group<'s>(
        &'s self,
        tree: Node<'s, 'a>,
        part: &str,
        out: &mut DeckSlide,
        px: f32,
        media: &mut HashMap<String, Vec<u8>>,
        pkg: &Package,
        decoration_only: bool,
        map: &dyn Fn([f32; 4]) -> [f32; 4],
    ) {
        for sp in tree.children().filter(|n| n.is_element()) {
            let is_ph = placeholder(sp).is_some();
            if decoration_only && is_ph {
                continue;
            }
            let first = out.slide.elements.len();
            match sp.tag_name().name() {
                "sp" => self.shape(sp, out, px, map, !decoration_only),
                "pic" => {
                    let rect = self.xfrm(sp).map(|r| map(scale(r, px)));
                    let clip_index = out.clips.len();
                    if !decoration_only && let Some(rect) = rect {
                        out.clip(sp, part, rect, pkg, media);
                    }
                    let blip = sp.descendants().find(|n| n.has_tag_name((A, "blip")));
                    if let (Some(rect), Some(blip)) = (rect, blip)
                        && let Some(img) = self.picture(pkg, part, blip, media)
                    {
                        out.slide.elements.push(Element::Image { group: String::new(),
                            name: name(sp),
                            rect,
                            path: img,
                            opacity: 1.0,
                        });
                        if let Some(clip) = out.clips.get_mut(clip_index) {
                            clip.overlay_start += 1;
                        }
                    } else if out.clips.len() == clip_index {
                        out.missing_media = true;
                    }
                }
                "grpSp" => {
                    let Some(x) = child(sp, P, "grpSpPr").and_then(|g| child(g, A, "xfrm")) else {
                        continue;
                    };
                    let get = |tag: &str, a: &str| {
                        child(x, A, tag).and_then(|n| num(n, a)).unwrap_or(0.0)
                    };
                    let (ox, oy, cx, cy) = (
                        get("off", "x"),
                        get("off", "y"),
                        get("ext", "cx"),
                        get("ext", "cy"),
                    );
                    let (chx, chy, chcx, chcy) = (
                        get("chOff", "x"),
                        get("chOff", "y"),
                        get("chExt", "cx"),
                        get("chExt", "cy"),
                    );
                    let (fx, fy) = (
                        if chcx > 0.0 { cx / chcx } else { 1.0 },
                        if chcy > 0.0 { cy / chcy } else { 1.0 },
                    );
                    let inner = |r: [f32; 4]| {
                        // r is in slide pixels of child space: back to EMU, through the group, out again
                        let e = [r[0] / px, r[1] / px, r[2] / px, r[3] / px];
                        map(scale(
                            [
                                ox + (e[0] - chx) * fx,
                                oy + (e[1] - chy) * fy,
                                e[2] * fx,
                                e[3] * fy,
                            ],
                            px,
                        ))
                    };
                    self.group(sp, part, out, px, media, pkg, decoration_only, &inner);
                }
                "graphicFrame" => {
                    let rect = child(sp, P, "xfrm").and_then(|x| {
                        let off = child(x, A, "off")?;
                        let ext = child(x, A, "ext")?;
                        Some(map(scale(
                            [
                                num(off, "x")?,
                                num(off, "y")?,
                                num(ext, "cx")?,
                                num(ext, "cy")?,
                            ],
                            px,
                        )))
                    });
                    if !rect.is_some_and(|rc| self.graphic(sp, part, rc, out, pkg, px)) {
                        out.skipped += 1;
                    }
                }
                _ => {}
            }
            if !decoration_only && first < out.slide.elements.len() && matches!(sp.tag_name().name(), "sp" | "pic")
                && let Some(rect) = self.xfrm(sp) {
                let mapped = map(scale(rect, px));
                for i in first..out.slide.elements.len() {
                    // A single filled shape can produce multiple drawing layers.
                    // Do not remove the entire shape via just one of its layers.
                    let id = sp.descendants().find(|n| n.has_tag_name((P, "cNvPr")))
                        .and_then(|n| n.attribute("id")).and_then(|v| v.parse().ok());
                    let removable = id.is_some() && first + 1 == out.slide.elements.len()
                        && !sp.descendants().any(|n| n.attribute("noSelect") == Some("1")
                            || matches!(n.tag_name().name(), "audioFile" | "videoFile" | "media"));
                    out.anchors.insert(i, writeback::Anchor { start: sp.range().start, rect, mapped, id, removable });
                }
            }
        }
    }

    /// The layout and master shapes a slide placeholder inherits from, nearest first.
    fn inherited<'s>(&'s self, sp: Node<'s, 'a>) -> Vec<Node<'s, 'a>> {
        let Some((ty, idx)) = placeholder(sp) else {
            return Vec::new();
        };
        let mut out = Vec::new();
        let find = |doc: &'s Document<'a>, by_idx: bool| -> Option<Node<'s, 'a>> {
            let tree = child(doc.root_element(), P, "cSld").and_then(|c| child(c, P, "spTree"))?;
            let shapes: Vec<_> = tree
                .children()
                .filter(|n| placeholder(*n).is_some())
                .collect();
            let master_type = |t: &str| {
                match t {
                    "ctrTitle" | "title" => "title",
                    "subTitle" | "obj" | "body" => "body",
                    t => t,
                }
                .to_owned()
            };
            if by_idx
                && idx > 0
                && let Some(n) = shapes
                    .iter()
                    .find(|n| placeholder(**n).is_some_and(|(_, i)| i == idx))
            {
                return Some(*n);
            }
            shapes.into_iter().find(|n| {
                placeholder(*n).is_some_and(|(t, _)| {
                    if by_idx {
                        t == ty
                    } else {
                        master_type(&t) == master_type(&ty)
                    }
                })
            })
        };
        if let Some((l, _)) = &self.layout
            && let Some(n) = find(l, true)
        {
            out.push(n);
        }
        if let Some((m, _)) = &self.master
            && let Some(n) = find(m, false)
        {
            out.push(n);
        }
        out
    }

    fn xfrm<'s>(&'s self, sp: Node<'s, 'a>) -> Option<[f32; 4]> {
        let own = child(sp, P, "spPr").and_then(|s| child(s, A, "xfrm"));
        let x = own.or_else(|| {
            self.inherited(sp)
                .into_iter()
                .find_map(|n| child(n, P, "spPr").and_then(|s| child(s, A, "xfrm")))
        })?;
        let off = child(x, A, "off")?;
        let ext = child(x, A, "ext")?;
        Some([
            num(off, "x")?,
            num(off, "y")?,
            num(ext, "cx")?,
            num(ext, "cy")?,
        ])
    }

    /// Text styles that apply to `sp`, nearest first: its own list style, its layout's and master's
    /// placeholder, the master's title/body/other style, then the presentation's default.
    fn styles<'s>(&'s self, sp: Node<'s, 'a>) -> Vec<Node<'s, 'a>> {
        let mut out: Vec<Node> = Vec::new();
        let lst = |n: Node<'s, 'a>| child(n, P, "txBody").and_then(|t| child(t, A, "lstStyle"));
        if let Some(l) = lst(sp) {
            out.push(l);
        }
        for n in self.inherited(sp) {
            if let Some(l) = lst(n) {
                out.push(l);
            }
        }
        let master_styles = self
            .master
            .as_ref()
            .and_then(|(m, _)| child(m.root_element(), P, "txStyles"));
        match placeholder(sp).map(|p| p.0) {
            Some(t) if t == "title" || t == "ctrTitle" => {
                out.extend(master_styles.and_then(|s| child(s, P, "titleStyle")))
            }
            Some(t) if ["body", "subTitle", "obj"].contains(&t.as_str()) => {
                out.extend(master_styles.and_then(|s| child(s, P, "bodyStyle")))
            }
            _ => {
                out.extend(
                    self.default_style
                        .as_ref()
                        .and_then(|d| child(d.root_element(), P, "defaultTextStyle")),
                );
                out.extend(master_styles.and_then(|s| child(s, P, "otherStyle")));
            }
        }
        out
    }

    fn body_pr<'s>(&'s self, sp: Node<'s, 'a>) -> Vec<Node<'s, 'a>> {
        let mut nodes = vec![sp];
        nodes.extend(self.inherited(sp));
        nodes
            .into_iter()
            .filter_map(|n| child(n, P, "txBody").and_then(|t| child(t, A, "bodyPr")))
            .collect()
    }

    /// `own` is false for a layout's or master's decoration: drawn, but its text is not the slide's.
    fn shape<'s>(
        &'s self,
        sp: Node<'s, 'a>,
        out: &mut DeckSlide,
        px: f32,
        map: &dyn Fn([f32; 4]) -> [f32; 4],
        own: bool,
    ) {
        let Some(rect) = self.xfrm(sp).map(|r| map(scale(r, px))) else {
            return;
        };
        let sp_pr = child(sp, P, "spPr");
        let fill = sp_pr
            .and_then(|s| {
                s.children()
                    .find(|n| ["solidFill", "gradFill", "noFill"].contains(&n.tag_name().name()))
            })
            .and_then(|f| self.theme.fill(f))
            .or_else(|| {
                // shapes drawn with the theme's style take its fill when their own sets none
                let explicit_none = sp_pr.is_some_and(|s| child(s, A, "noFill").is_some());
                let style = child(sp, P, "style").and_then(|s| child(s, A, "fillRef"));
                if explicit_none || style.is_none_or(|r| r.attribute("idx") == Some("0")) {
                    return None;
                }
                style
                    .and_then(|r| r.children().find(|n| n.is_element()))
                    .and_then(|c| self.theme.color(c, None))
            });
        let gradient = sp_pr
            .and_then(|s| child(s, A, "gradFill"))
            .and_then(|g| self.theme.gradient(g));
        // The first stop can be transparent. A visible gradient still owns
        // a shape layer, never the text or picture that follows it.
        let color = if let Some(gradient) = gradient
            && gradient.stops.iter().any(|(_, c)| c[3] > 0.)
        {
            let color = gradient.stops[0].1;
            out.gradients.insert(out.slide.elements.len(), gradient);
            Some(color)
        } else {
            fill.filter(|c| c[3] > 0.)
        };
        if let Some(color) = color {
            out.slide.elements.push(Element::Shape {
                name: name(sp),
                rect,
                color,
                style: None,
            });
        }
        let Some(body) = child(sp, P, "txBody") else {
            return;
        };
        let styles = self.styles(sp);
        let bodies = self.body_pr(sp);
        let attr = |a: &str| bodies.iter().find_map(|b| b.attribute(a));
        let autofit = bodies.iter().find_map(|b| {
            b.children()
                .find(|n| ["normAutofit", "spAutoFit", "noAutofit"].contains(&n.tag_name().name()))
        });
        let font_scale = autofit
            .filter(|n| n.tag_name().name() == "normAutofit")
            .map(|n| num(n, "fontScale").unwrap_or(100000.0) / 100000.0);
        let ins = |a: &str, d: f32| attr(a).and_then(|v| v.parse::<f32>().ok()).unwrap_or(d) * px;
        let rect = [
            rect[0] + ins("lIns", 91440.0),
            rect[1] + ins("tIns", 45720.0),
            rect[2] - ins("lIns", 91440.0) - ins("rIns", 91440.0),
            rect[3] - ins("tIns", 45720.0) - ins("bIns", 45720.0),
        ];
        let is_title = placeholder(sp).is_some_and(|(t, _)| t == "title" || t == "ctrTitle");

        let mut lines = Vec::new();
        let mut styled_lines = Vec::new();
        let mut rich = false;
        let mut first: Option<(String, f32, bool, bool, [f32; 4], bool, Node)> = None;
        let mut align = None;
        let spid = sp
            .descendants()
            .find(|n| n.has_tag_name((P, "cNvPr")))
            .and_then(|n| n.attribute("id"))
            .and_then(|v| v.parse::<u32>().ok())
            .unwrap_or(0);
        for (raw, p) in body
            .children()
            .filter(|n| n.has_tag_name((A, "p")))
            .enumerate()
        {
            let ppr = child(p, A, "pPr");
            let lvl = ppr.and_then(|n| num(n, "lvl")).unwrap_or(0.0) as usize + 1;
            let lvl_nodes: Vec<Node> = ppr
                .into_iter()
                .chain(
                    styles
                        .iter()
                        .filter_map(|s| child(*s, A, &format!("lvl{lvl}pPr"))),
                )
                .collect();
            let def_rprs: Vec<Node> = lvl_nodes
                .iter()
                .filter_map(|n| child(*n, A, "defRPr"))
                .collect();
            let mut text = String::new();
            let mut styled = Vec::<TextBox>::new();
            for r in p.children().filter(|n| n.is_element()) {
                match r.tag_name().name() {
                    "r" | "fld" => {
                        let t: String = child(r, A, "t")
                            .and_then(|t| t.text())
                            .unwrap_or("")
                            .to_owned();
                        if t.is_empty() {
                            continue;
                        }
                        let rpr: Vec<Node> = child(r, A, "rPr")
                            .into_iter()
                            .chain(def_rprs.iter().copied())
                            .collect();
                        let face = rpr
                            .iter()
                            .find_map(|n| {
                                child(*n, A, "latin").and_then(|l| l.attribute("typeface"))
                            })
                            .map_or_else(|| self.theme.minor.clone(), |f| self.theme.typeface(f));
                        out.fonts.insert(face.clone());
                        if own {
                            let size = rpr.iter().find_map(|n| num(*n, "sz")).unwrap_or(1800.);
                            out.run_styles.insert(r.range().start, (face.clone(), size));
                        }
                        // The editable model uses the first run's style for the
                        // whole box. Flag mixed typefaces for visual review.
                        if first.as_ref().is_some_and(|v| v.0 != face) { out.mixed_fonts = true; }
                        if !rpr.is_empty() {
                            let size =
                                rpr.iter().find_map(|n| num(*n, "sz")).unwrap_or(1800.0) / 100.0;
                            let flag = |a: &str| {
                                rpr.iter()
                                    .find_map(|n| n.attribute(a))
                                    .is_some_and(|v| v == "1" || v == "true")
                            };
                            let color = rpr
                                .iter()
                                .find_map(|n| {
                                    n.children().find(|c| c.has_tag_name((A, "solidFill")))
                                })
                                .and_then(|f| self.theme.fill(f))
                                .or_else(|| self.theme.colors.get("tx1").copied())
                                .unwrap_or([0.0, 0.0, 0.0, 1.0]);
                            let caps = rpr.iter().find_map(|n| n.attribute("cap")) == Some("all");
                            let (bold, italic) = (flag("b"), flag("i"));
                            let initial = first.get_or_insert_with(|| {
                                (face.clone(), size, bold, italic, color, caps, rpr[0])
                            });
                            rich |= initial.0 != face
                                || initial.1 != size
                                || initial.2 != bold
                                || initial.3 != italic
                                || initial.4 != color
                                || initial.5 != caps;
                            styled.push(TextBox {
                                text: t.clone(),
                                font: face,
                                size: size * 12700. * px * font_scale.unwrap_or(1.),
                                bold,
                                italic,
                                color,
                                all_caps: caps,
                                align: Align::Left,
                                valign: VAlign::Middle,
                                scale: TextScale::Fixed,
                                ..Default::default()
                            });
                        }
                        text.push_str(&t);
                    }
                    "br" => {
                        text.push('\n');
                        if let Some(t) = styled.last_mut() {
                            t.text.push('\n');
                        }
                    }
                    _ => {}
                }
            }
            if align.is_none() {
                align = lvl_nodes.iter().find_map(|n| n.attribute("algn"));
            }
            if text.trim().is_empty() {
                lines.push(String::new());
                styled_lines.push(Vec::new());
                continue;
            }
            if own {
                out.para_of.insert((spid, raw), out.paragraphs.len());
                out.paragraphs.push(text.clone());
            }
            if is_title && own {
                out.title = if out.title.is_empty() {
                    text.clone()
                } else {
                    format!("{} {}", out.title, text)
                };
            }
            let bullet = lvl_nodes.iter().find_map(|n| {
                n.children().find(|c| {
                    ["buNone", "buChar", "buAutoNum", "buBlip"].contains(&c.tag_name().name())
                })
            });
            let prefix = match bullet.map(|b| (b.tag_name().name(), b.attribute("char"))) {
                Some(("buChar", Some(c))) => format!("{c} "),
                Some(("buAutoNum", _)) => format!(
                    "{}. ",
                    lines.iter().filter(|l: &&String| !l.is_empty()).count() + 1
                ),
                _ => String::new(),
            };
            let padding = format!("{}{prefix}", "    ".repeat(lvl.min(9) - 1));
            if let Some(t) = styled.first_mut() {
                t.text.insert_str(0, &padding);
            }
            styled_lines.push(styled);
            lines.push(format!("{padding}{text}"));
        }
        let Some((font, size, bold, italic, color, all_caps, rpr)) = first else {
            return;
        };
        if rich {
            let start = styled_lines.iter().position(|l| !l.is_empty()).unwrap_or(0);
            let end = styled_lines
                .iter()
                .rposition(|l| !l.is_empty())
                .map_or(0, |i| i + 1);
            if start < end
                && styled_lines[start..end]
                    .iter()
                    .flatten()
                    .all(|t| !t.text.contains('\n'))
            {
                out.rich.insert(
                    out.slide.elements.len(),
                    styled_lines.drain(start..end).collect(),
                );
            } else {
                out.mixed_fonts = true;
            }
        }
        let effect = std::iter::once(rpr)
            .chain(sp_pr)
            .find_map(|n| n.descendants().find(|c| c.has_tag_name((A, "outerShdw"))));
        let shadow = effect.map(|s| {
            let dist = num(s, "dist").unwrap_or(0.0) * px;
            let dir = (num(s, "dir").unwrap_or(0.0) / 60000.0).to_radians();
            Shadow {
                color: s
                    .children()
                    .find(|n| n.is_element())
                    .and_then(|c| self.theme.color(c, None))
                    .unwrap_or([0.0, 0.0, 0.0, 0.5]),
                offset: [dist * dir.cos(), dist * dir.sin()],
                blur: num(s, "blurRad").unwrap_or(0.0) * px,
            }
        });
        let anchor = attr("anchor").unwrap_or(if is_title { "ctr" } else { "t" });
        out.slide.elements.push(Element::Text(TextBox {
            name: name(sp),
            rect,
            text: lines.join("\n").trim_matches('\n').to_owned(),
            font,
            // points to slide pixels (12700 EMU per point), with the shrink PowerPoint saved
            size: size * 12700.0 * px * font_scale.unwrap_or(1.0),
            bold,
            italic,
            color,
            all_caps,
            align: match align {
                Some("ctr") => Align::Center,
                Some("r") => Align::Right,
                Some("just") | Some("dist") => Align::Justified,
                _ => Align::Left,
            },
            valign: match anchor {
                "ctr" => VAlign::Middle,
                "b" => VAlign::Bottom,
                _ => VAlign::Top,
            },
            // shortcut: an autofit box without a saved scale shrinks by our own measure; PowerPoint's
            // own result is only known once PowerPoint saved the file
            scale: if autofit.is_some_and(|n| {
                n.tag_name().name() == "normAutofit" && n.attribute("fontScale").is_none()
            }) {
                TextScale::ShrinkToFit
            } else {
                TextScale::Fixed
            },
            stroke: None,
            shadow,
            ..Default::default()
        }));
    }
}

/// The build click that shows each paragraph: the main sequence counts a click at every click
/// effect; an entrance effect on a shape, or on a range of its paragraphs, shows them at that click.
/// Paragraphs no entrance effect names are there with the slide (0).
fn appear(slide: &Node, para_of: &HashMap<(u32, usize), usize>, n: usize) -> Vec<u32> {
    let mut at = vec![0u32; n];
    let mut click = 0u32;
    let Some(timing) = child(*slide, P, "timing") else {
        return at;
    };
    for ctn in timing.descendants().filter(|d| d.has_tag_name((P, "cTn"))) {
        match ctn.attribute("nodeType") {
            Some("clickEffect") => click += 1,
            Some("withEffect") | Some("afterEffect") => {}
            _ => continue,
        }
        if ctn.attribute("presetClass") != Some("entr") {
            continue;
        }
        for tgt in ctn.descendants().filter(|d| d.has_tag_name((P, "spTgt"))) {
            let Some(spid) = tgt.attribute("spid").and_then(|v| v.parse::<u32>().ok()) else {
                continue;
            };
            let range = tgt
                .descendants()
                .find(|d| d.has_tag_name((P, "pRg")))
                .map(|r| {
                    (
                        num(r, "st").unwrap_or(0.0) as usize,
                        num(r, "end").unwrap_or(0.0) as usize,
                    )
                });
            for (&(id, raw), &i) in para_of {
                if id == spid && range.is_none_or(|(st, end)| (st..=end).contains(&raw)) {
                    at[i] = at[i].max(click);
                }
            }
        }
    }
    at
}

fn notes_text(doc: &Document) -> String {
    doc.descendants()
        .filter(|n| n.has_tag_name((P, "sp")) && placeholder(*n).is_some_and(|(t, _)| t == "body"))
        .flat_map(|sp| sp.descendants().filter(|n| n.has_tag_name((A, "p"))))
        .map(|p| {
            p.descendants()
                .filter(|n| n.has_tag_name((A, "t")))
                .filter_map(|t| t.text())
                .collect::<String>()
        })
        .collect::<Vec<_>>()
        .join("\n")
        .trim()
        .to_owned()
}

fn placeholder(sp: Node) -> Option<(String, u32)> {
    let nv = sp
        .children()
        .find(|n| n.tag_name().name().starts_with("nv"))?;
    let ph = child(nv, P, "nvPr").and_then(|n| child(n, P, "ph"))?;
    Some((
        ph.attribute("type").unwrap_or("obj").to_owned(),
        ph.attribute("idx")
            .and_then(|v| v.parse().ok())
            .unwrap_or(0),
    ))
}

fn name(sp: Node) -> String {
    sp.descendants()
        .find(|n| n.has_tag_name((P, "cNvPr")))
        .and_then(|n| n.attribute("name"))
        .unwrap_or("")
        .to_owned()
}

fn child<'a, 'i>(n: Node<'a, 'i>, ns: &str, tag: &str) -> Option<Node<'a, 'i>> {
    n.children().find(|c| c.has_tag_name((ns, tag)))
}

fn num(n: Node, a: &str) -> Option<f32> {
    n.attribute(a)?.parse().ok()
}

fn scale(r: [f32; 4], px: f32) -> [f32; 4] {
    [r[0] * px, r[1] * px, r[2] * px, r[3] * px]
}

fn hex(v: &str) -> Option<[f32; 4]> {
    let n = u32::from_str_radix(v, 16).ok().filter(|_| v.len() == 6)?;
    Some([
        ((n >> 16) & 255) as f32 / 255.0,
        ((n >> 8) & 255) as f32 / 255.0,
        (n & 255) as f32 / 255.0,
        1.0,
    ])
}

fn hsl(c: [f32; 4]) -> (f32, f32, f32) {
    let (max, min) = (c[0].max(c[1]).max(c[2]), c[0].min(c[1]).min(c[2]));
    let l = (max + min) / 2.0;
    if max == min {
        return (0.0, 0.0, l);
    }
    let d = max - min;
    let s = if l > 0.5 {
        d / (2.0 - max - min)
    } else {
        d / (max + min)
    };
    let h = if max == c[0] {
        (c[1] - c[2]) / d + if c[1] < c[2] { 6.0 } else { 0.0 }
    } else if max == c[1] {
        (c[2] - c[0]) / d + 2.0
    } else {
        (c[0] - c[1]) / d + 4.0
    };
    (h / 6.0, s, l)
}

fn from_hsl(h: f32, s: f32, l: f32) -> [f32; 3] {
    if s == 0.0 {
        return [l; 3];
    }
    let q = if l < 0.5 {
        l * (1.0 + s)
    } else {
        l + s - l * s
    };
    let p = 2.0 * l - q;
    let f = |mut t: f32| {
        t = t.rem_euclid(1.0);
        if t < 1.0 / 6.0 {
            p + (q - p) * 6.0 * t
        } else if t < 0.5 {
            q
        } else if t < 2.0 / 3.0 {
            p + (q - p) * (2.0 / 3.0 - t) * 6.0
        } else {
            p
        }
    };
    [f(h + 1.0 / 3.0), f(h), f(h - 1.0 / 3.0)]
}

#[cfg(test)]
mod tests {
    #[test]
    fn relative_targets_resolve() {
        assert_eq!(
            super::resolve("ppt/slides", "../slideLayouts/slideLayout1.xml"),
            "ppt/slideLayouts/slideLayout1.xml"
        );
        assert_eq!(
            super::resolve("ppt", "/ppt/media/image1.png"),
            "ppt/media/image1.png"
        );
    }

    #[test]
    fn lum_mod_darkens() {
        let (h, s, l) = super::hsl([1.0, 0.5, 0.0, 1.0]);
        let c = super::from_hsl(h, s, l * 0.5);
        assert!((c[0] - 0.5).abs() < 0.01 && (c[1] - 0.25).abs() < 0.01 && c[2].abs() < 0.01);
    }

    #[test]
    fn not_a_package_is_an_error() {
        assert!(super::read(b"not a zip").is_err());
    }
}
