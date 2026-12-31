//! GPU compositor. A frame is a Scene of layers, bottom to top: background (colour, image or video),
//! slide (with a transition from the previous slide), props, message. Slides, props and messages are
//! rendered once into cached layer textures and composited every frame, so a held slide costs a
//! few textured quads. Looks and per-screen themes are the engine's job: it hands each output the
//! slides that output should show. Runs on Vulkan (hardware H.264 through gpu-video) or DX12.
// The browser has no part for videos and for the checks.
#![cfg_attr(target_arch = "wasm32", allow(dead_code, unreachable_code))]

mod budget;
#[cfg(any(windows, all(test, target_os = "linux")))]
mod vulkan_copy;
mod background;
#[cfg(windows)]
mod shared;
#[cfg(windows)]
pub use shared::{SharedFrame, SharedPreview};
pub use budget::CacheBudget;
#[cfg(not(target_arch = "wasm32"))]
pub mod ndi;
mod present;
pub use present::Display;
pub use kurbo;
pub use text::curated_dir;
mod reference;
mod reveal;
pub use reveal::{TextGroup, TextOrder};
mod slug;
mod text;
#[cfg(target_os = "linux")]
mod woff2;
pub mod wire;
pub mod player;
#[cfg(not(target_arch = "wasm32"))]
pub mod video;
#[cfg(target_arch = "wasm32")]
#[path = "video_web.rs"]
pub mod video;

use bytemuck::{Pod, Zeroable};
use std::collections::HashMap;
use text::Text;
use video::{HwVideo, VideoSource};
use wgpu::util::DeviceExt;

/// Give a decoder the priority of the thread that starts it. Windows and macOS both start
/// new threads at their default level, even when Live started the worker. Call the result on the worker.
#[cfg(not(target_arch = "wasm32"))]
pub fn same_priority() -> impl FnOnce() + Send + 'static {
    #[cfg(windows)]
    {
        use windows::Win32::System::Threading::{
            GetCurrentThread, GetThreadPriority, SetThreadPriority, THREAD_PRIORITY, THREAD_PRIORITY_NORMAL,
        };
        // SAFETY: each pseudo-handle denotes its own calling thread, including on the worker.
        let level = THREAD_PRIORITY(unsafe { GetThreadPriority(GetCurrentThread()) });
        move || {
            // GetThreadPriority returns MAXLONG on failure. Leave the new thread at its default then.
            if level != THREAD_PRIORITY_NORMAL && level.0 != i32::MAX {
                let _ = unsafe { SetThreadPriority(GetCurrentThread(), level) };
            }
        }
    }
    #[cfg(target_os = "macos")]
    {
        unsafe extern "C" {
            fn qos_class_self() -> u32;
            fn pthread_set_qos_class_self_np(class: u32, relative: i32) -> i32;
        }
        // SAFETY: the first call asks for the class of this thread, the second sets that of its caller
        let class = unsafe { qos_class_self() };
        move || {
            // 0 is a thread without a class
            if class != 0 { unsafe { pthread_set_qos_class_self_np(class, 0) }; }
        }
    }
    #[cfg(not(any(windows, target_os = "macos")))]
    || ()
}

#[cfg(all(test, windows))]
#[test]
fn video_and_slide_workers_keep_the_priority_of_live_or_preview() {
    use windows::Win32::System::Threading::{
        GetCurrentThread, GetThreadPriority, SetThreadPriority, THREAD_PRIORITY_ABOVE_NORMAL, THREAD_PRIORITY_LOWEST,
    };
    // Change only a disposable thread so no other test inherits this level.
    std::thread::spawn(|| {
        for level in [THREAD_PRIORITY_ABOVE_NORMAL, THREAD_PRIORITY_LOWEST] {
            // SAFETY: the pseudo-handle belongs to the calling thread.
            unsafe { SetThreadPriority(GetCurrentThread(), level) }.unwrap();
            let inherit = same_priority();
            let actual = std::thread::spawn(move || {
                inherit();
                // SAFETY: asks for this worker's own priority.
                unsafe { GetThreadPriority(GetCurrentThread()) }
            }).join().unwrap();
            assert_eq!(actual, level.0);
        }
    }).join().unwrap();
}

const FORMAT: wgpu::TextureFormat = wgpu::TextureFormat::Rgba8UnormSrgb;
/// Bound the number of small layers and geometry entries as well as texture bytes.
const LAYER_CACHE: usize = 48;

#[derive(Clone, Debug, Default, PartialEq)]
pub struct LyricMotion {
    pub phrase: String,
    pub accent: u8,
    pub continuity: u8,
}

#[derive(Clone, Debug, PartialEq)]
pub struct Style {
    pub lyric: Option<LyricMotion>,
    /// Only Stage's current lyric moves. The clock, next line and other fields stay at rest.
    pub stage_entry: Option<(TextGroup, TextOrder, f32)>,
    /// Lower bound on shrinking, as a fraction of the requested font size.
    pub min_scale: f32,
    pub fill: [f32; 4],
    pub outline: [f32; 4],
    pub outline_width: f32,
    pub shadow: [f32; 4],
    pub shadow_offset: [f32; 2],
    pub shadow_blur: f32,
    /// A box around the laid-out lines, under the text (a look's solid band); alpha 0: none.
    pub band: [f32; 4],
    /// The band's padding at the sides and at top and bottom, and its corner radius, in pixels.
    /// A negative padding, or None, pads by the laid-out text size ([`BandMode::padding`]).
    pub band_shape: Option<[f32; 3]>,
    pub band_mode: BandMode,
}

/// How a text's band is drawn.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash)]
pub enum BandMode {
    /// One box around all the lines.
    #[default]
    Box,
    /// A box around each line, as video captions; every line's box has the same height.
    Lines,
    /// Frosted glass round all the lines: the backdrop blurs the background there and lays the
    /// band's colour over it ([`Backdrop::Glass`]); the text's own layer draws no box.
    Glass,
}

impl BandMode {
    /// Padding at the sides and at top and bottom, in text sizes, when the band sets none.
    pub fn padding(self) -> [f32; 2] {
        match self {
            BandMode::Box => [0.6, 0.35],
            BandMode::Lines => [0.4, 0.14],
            BandMode::Glass => [1.0, 0.6],
        }
    }
}

/// The box round all `lines` (ink boxes), `pad` wider at the sides and taller at top and bottom.
fn padded_union(lines: impl Iterator<Item = [f32; 5]>, pad: [f32; 2]) -> [f32; 4] {
    let [x0, y0, x1, y1] = lines.fold([f32::MAX, f32::MAX, f32::MIN, f32::MIN], |a, l| {
        [a[0].min(l[0]), a[1].min(l[1]), a[2].max(l[2]), a[3].max(l[3])]
    });
    [x0 - pad[0], y0 - pad[1], x1 + pad[0], y1 + pad[1]]
}

/// Caption boxes, one per line, from each line's ink box and baseline: as wide as the ink plus
/// `pad[0]`, and from `up` above to `down` below the baseline plus `pad[1]`, where up and down are
/// the most any line reaches (at least a cap and a descender of `size`), so the boxes match. Boxes
/// of neighbouring lines that would overlap meet halfway instead, so no seam is drawn twice.
fn ribbons(lines: &[([f32; 5], f32)], size: f32, pad: [f32; 2]) -> Vec<[f32; 4]> {
    let up = lines.iter().map(|(b, base)| base - b[1]).fold(0.74 * size, f32::max);
    let down = lines.iter().map(|(b, base)| b[3] - base).fold(0.24 * size, f32::max);
    let mut out: Vec<[f32; 4]> = lines
        .iter()
        .map(|(b, base)| [b[0] - pad[0], base - up - pad[1], b[2] + pad[0], base + down + pad[1]])
        .collect();
    for i in 1..out.len() {
        if out[i][1] < out[i - 1][3] {
            let mid = (out[i][1] + out[i - 1][3]) * 0.5;
            (out[i - 1][3], out[i][1]) = (mid, mid);
        }
    }
    out
}

pub type MediaId = usize;

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum HAlign {
    Left,
    Center,
    Right,
    Justify,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum VAlign {
    Top,
    Middle,
    Bottom,
}

#[derive(Clone, Debug)]
pub enum Element {
    /// Text in `rect` (x, y, w, h). `wrap` breaks lines at the box width (ProPresenter does);
    /// without it only the author's line breaks count. `shrink` lowers the size from `max_size`
    /// until the text fits. A missing `font` family falls back to the bundled font.
    Text {
        text: String,
        font: String,
        bold: bool,
        italic: bool,
        wrap: bool,
        shrink: bool,
        align: HAlign,
        valign: VAlign,
        rect: [f32; 4],
        max_size: f32,
        style: Style,
    },
    Image {
        media: MediaId,
        rect: [f32; 4],
    },
    Watermark {
        media: MediaId,
        rect: [f32; 4],
        opacity: f32,
    },
    RoundedRect {
        rect: [f32; 4],
        color: [f32; 4],
        radius: f32,
    },
    Rect {
        rect: [f32; 4],
        color: [f32; 4],
    },
    /// Another slide as it renders at `size` (its cached layer), scaled into `rect`: the current or
    /// next slide on a stage display.
    Layer {
        slide: Box<Slide>,
        size: [u32; 2],
        rect: [f32; 4],
    },
}

/// Lays out a text element: the layout and its top-left origin in the slide.
fn lay_out(text_cx: &mut Text, element: &Element) -> Option<(parley::Layout<()>, [f32; 2])> {
    let (layout, origin, _) = layout_source(text_cx, element)?;
    Some((layout, origin))
}

fn layout_source<'a>(text_cx: &mut Text, element: &'a Element)
    -> Option<(parley::Layout<()>, [f32; 2], std::borrow::Cow<'a, str>)> {
    let Element::Text {
        text,
        font,
        bold,
        italic,
        wrap,
        shrink,
        align,
        valign,
        rect,
        max_size,
        style,
        ..
    } = element
    else {
        return None;
    };
    let [x, y, w, h] = *rect;
    let spec = font_spec(font, *bold, *italic, *align);
    let (layout, source) = text_cx.fit_source(text, *max_size, w, h, *wrap, shrink.then_some(style.min_scale), &spec);
    // wrapped lines are aligned within w by the layout; unwrapped ones within the widest line
    let (lw, lh) = (if *wrap { w } else { layout.width() }, layout.height());
    let left = match align {
        HAlign::Left | HAlign::Justify => x,
        HAlign::Center => x + (w - lw) / 2.0,
        HAlign::Right => x + w - lw,
    };
    let top = match valign {
        VAlign::Top => y,
        VAlign::Middle => y + (h - lh) / 2.0,
        VAlign::Bottom => y + h - lh,
    };
    Some((layout, [left, top], source))
}

/// Text measured as rendering lays it out, without a GPU: for threads of their own (the editors'
/// line fit, the font check).
pub struct Measure(Text);

impl Measure {
    /// `font` is the bundled fallback; `system_fonts` adds the machine's installed fonts.
    pub fn new(font: Vec<u8>, system_fonts: bool) -> Self {
        Measure(Text::new(font, system_fonts))
    }

    /// Whether one of `families` ("Gill Sans MT, Gill Sans") is installed or bundled.
    pub fn has_family(&mut self, families: &str) -> bool {
        self.0.has_family(families)
    }

    pub fn family_names(&mut self) -> impl Iterator<Item = String> + '_ {
        self.0.family_names()
    }

    /// One line of `text` at `size` px as outlines, y down, and the line box's width and height.
    pub fn line_path(&mut self, text: &str, family: &str, bold: bool, italic: bool, size: f32) -> (kurbo::BezPath, [f32; 2]) {
        let spec = text::FontSpec { family, bold, italic, align: parley::Alignment::Start };
        self.0.line_path(text, size, &spec)
    }

    /// The lines `text` takes at `size` in a box `width` wide, broken as rendering breaks them.
    pub fn lines(&mut self, text: &str, family: &str, bold: bool, italic: bool, size: f32, width: f32) -> usize {
        let spec = text::FontSpec { family, bold, italic, align: parley::Alignment::Center };
        self.0.line_count(text, size, width, &spec)
    }

    /// The box a text element's words take as rendering draws them (x0, y0, x1, y1): across from
    /// the first to the last ink of its lines, down from the top of its first line to the bottom of
    /// its last (ascent and descent), so a plate around it keeps one height whatever the letters.
    /// None without a visible glyph.
    pub fn text_box(&mut self, element: &Element) -> Option<[f32; 4]> {
        let (layout, origin) = lay_out(&mut self.0, element)?;
        let ink = self.0.line_boxes(&layout, origin);
        let x0 = ink.iter().map(|l| l[0]).reduce(f32::min)?;
        let x1 = ink.iter().map(|l| l[2]).reduce(f32::max)?;
        let (first, last) = (layout.lines().next()?, layout.lines().last()?);
        Some([x0, origin[1] + first.metrics().content_block_min_coord, x1, origin[1] + last.metrics().content_block_max_coord])
    }

    /// Checks the rendered size against the smallest size permitted for this edit.
    pub fn readable(&mut self, element: &Element, minimum_scale: f32) -> bool {
        self.readable_lines(element, minimum_scale, usize::MAX)
    }

    /// Checks both the physical text box and the number of lines at a readable size.
    pub fn readable_lines(&mut self, element: &Element, minimum_scale: f32, max_lines: usize) -> bool {
        let Element::Text { text, font, bold, italic, max_size, wrap, shrink, rect, align, style, .. } = element else {
            return false;
        };
        let spec = font_spec(font, *bold, *italic, *align);
        // A tall stage box can fit three full-size lines even when the same
        // words take two at the minimum size. Only count the lines actually drawn.
        let layout = self.0.fit(text, *max_size, rect[2], rect[3], *wrap, shrink.then_some(style.min_scale), &spec);
        layout.len() <= max_lines && text::fits_box(&layout, rect[2], rect[3])
            && layout.lines().flat_map(|line| line.runs()).next()
                .is_none_or(|run| run.font_size() >= max_size * minimum_scale)
    }
}

/// What a layer shows. `id` must change whenever the content changes: layers are cached by it.
#[derive(Clone, Debug)]
pub struct Slide {
    pub id: u64,
    pub elements: Vec<Element>,
}

impl Slide {
    /// How the words of a stage screen come in, and how far they are.
    fn stage_entry(&self) -> Option<(TextGroup, TextOrder, f32)> {
        self.elements.iter().find_map(|e| match e { Element::Text { style, .. } => style.stage_entry, _ => None })
    }
}

/// A live source and the static or dynamic stage content above it, up to
/// the next live source. The overlay remains visible if the source is offline.
pub struct StageView<'a> {
    pub source: Option<&'a Output>,
    pub rect: [f32; 4],
    pub overlay: Option<&'a Slide>,
}

#[derive(Clone, Copy, Debug, PartialEq, serde::Serialize, serde::Deserialize)]
pub enum Fill {
    Color([f32; 4]),
    Media(MediaId),
    /// A background made of layers in a song: how much of a chorus and of a bridge is on (0..1).
    Living(MediaId, [f32; 2]),
    /// Dissolve between backgrounds, from the first (0) to the second (1), with the parts of the song as above.
    Blend(MediaId, MediaId, f32, [f32; 2]),
}

/// The values select a distance function in mask_fs. These are static
/// patterns, sampled from the same two cached layers as an ordinary wipe.
#[derive(Clone, Copy, Debug, PartialEq, serde::Serialize, serde::Deserialize)]
#[repr(u8)]
pub enum Mask {
    Box = 1, Diamond = 2, Plus = 3, Circle = 4,
    SplitHorizontal = 5, SplitVertical = 6,
    BlindsHorizontal = 7, BlindsVertical = 8,
    CheckerAcross = 9, CheckerDown = 10,
    Wedge = 11, Wheel = 12,
}

#[derive(Clone, Copy, Debug, PartialEq, serde::Serialize, serde::Deserialize)]
pub enum Transition {
    Cut,
    /// True cross-dissolve: never darker than either slide in the middle.
    Dissolve,
    /// Out, then in, through nothing (the background stays).
    Fade,
    /// Out to a colour, then in from it, covering the whole frame (Fade Gray, Fade Black).
    FadeThrough([f32; 4]),
    /// The new slide is uncovered from this side.
    Wipe(Direction),
    /// The new slide slides in from this side over the old one.
    FlyIn(Direction),
    /// Both pages travel together across the screen.
    Push(Direction),
    /// The departing page slides off the incoming page.
    Pull(Direction),
    /// A circle grows from the centre, showing the new slide.
    Iris,
    /// Reveal a page or a changed object within a normalised rectangle.
    Pattern { mask: Mask, inward: bool, spokes: u8, rect: [f32; 4] },
    /// The slides are two faces of a cube turning so the new face comes from this side.
    Cube(Direction),
    /// The old slide opens like a pair of doors, away from the viewer, over the new one.
    Door,
    /// A quiet text entrance: the old slide fades out quickly, then the new one fades in while
    /// rising this many pixels into place (0: a plain fade), slowing as it lands.
    Enter(f32),
    /// Stagger text already shaped at its final size, with no change to line breaks.
    Reveal(TextGroup, TextOrder),
    /// After the entrance, move a cached layer by a fraction of output height or zoom about its ink.
    Drift { scale: f32, dy: f32 },
}

impl Transition {
    /// Opacity of an outgoing layer fading to the background. A video can be
    /// drawn separately from its slide. Both must leave before the words land.
    pub fn outgoing_opacity(self, progress: f32) -> f32 {
        match self {
            Self::Reveal(..) => reveal::outgoing(progress),
            Self::Enter(_) => 1.0 - reveal::smooth(progress / 0.35),
            _ => 1.0 - progress.clamp(0.0, 1.0),
        }
    }
}

/// What sits between the background and a slide's text, in place of a box drawn in the slide.
#[derive(Clone, Copy, Debug, PartialEq, serde::Serialize, serde::Deserialize)]
pub enum Backdrop {
    /// The background blurred and darkened behind the text lines, with a soft edge, computed every
    /// frame so it follows a video. Bright backgrounds are darkened more, so white text over it
    /// keeps at least 7:1 contrast (WCAG AAA) wherever the backdrop is full.
    Soften,
    /// A soft dark shadow behind the text lines, for an output with no background of its own (a
    /// lower third keyed over a camera).
    Scrim,
    /// Frosted glass: one rounded box round the lines of the text marked [`BandMode::Glass`],
    /// the background blurred, darkened as Soften (to a higher ceiling) and tinted by the colour.
    /// Over a keyed output with no background it is the tinted box. The box changes shape from
    /// the previous slide's to the current's as the transition runs.
    Glass,
}

/// The backdrop of the text of `current` (and of `previous` while a transition runs). Those slides
/// need not be drawn on this output: a background-only feed is softened under the text of the
/// lyric feed keyed over it, laid out at this output's size.
#[derive(Clone, Copy)]
pub struct TextBackdrop<'a> {
    pub kind: Backdrop,
    pub current: Option<&'a Slide>,
    pub previous: Option<&'a Slide>,
    /// 0: behind `previous`'s text, 1: behind `current`'s.
    pub progress: f32,
    /// The scrim's or the glass's colour, linear RGB with its opacity in alpha; unused by Soften.
    pub color: [f32; 4],
}

/// The side a transition brings the new slide from.
#[derive(Clone, Copy, Debug, PartialEq, serde::Serialize, serde::Deserialize)]
pub enum Direction {
    Left,
    Right,
    Top,
    Bottom,
}

#[derive(Clone, Copy)]
pub struct SlideState<'a> {
    pub current: Option<&'a Slide>,
    pub previous: Option<&'a Slide>,
    /// 0 at the start of the transition, 1 when only `current` is left.
    pub progress: f32,
    pub transition: Transition,
}

#[derive(Clone, Copy)]
pub struct Scene<'a> {
    pub background: Option<Fill>,
    /// Live media of the slides on screen (their videos): media, rect, opacity. Drawn over the
    /// background and under the slide layers, which cannot hold anything that moves.
    pub slide_media: &'a [(MediaId, [f32; 4], f32)],
    pub slide: SlideState<'a>,
    pub props: Option<&'a Slide>,
    pub message: Option<&'a Slide>,
    /// Drawn over the background and the slide media, under the slides.
    pub backdrop: Option<TextBackdrop<'a>>,
    /// The verses of a lyric carousel, over the slides.
    pub column: &'a [Verse],
}

/// One verse of a lyric carousel: a slide's cached layer, moved and scaled as a whole, so no text
/// is laid out or drawn again while the column rolls.
#[derive(Clone, Debug)]
pub struct Verse {
    pub slide: Slide,
    /// Where the full layer goes, in output pixels.
    pub rect: [f32; 4],
    /// The rows of its first and last line, and the opacity at each. Rows between blend.
    pub rows: [f32; 2],
    pub opacity: [f32; 2],
    /// It shows between these rows and fades out over `feather` rows at both ends, to the part of
    /// its opacity in `beyond`.
    pub window: [f32; 2],
    pub feather: f32,
    pub beyond: [f32; 2],
}

/// Where the text of a slide stands ([`Renderer::text_block`]), in output pixels.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct TextBlock {
    /// The cap line of the first line, and a little under the baseline of the last. The same for
    /// all words, with or without tall letters, so a column of verses keeps an even rhythm.
    pub top: f32,
    pub bottom: f32,
    /// The largest text size.
    pub size: f32,
    /// The x that stays in place when the text shrinks: its left, middle or right.
    pub anchor: f32,
    /// The rows between its lines, from the top. A cut there leaves every line whole.
    pub breaks: std::sync::Arc<[f32]>,
}

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum AlphaMode {
    Premultiplied,
    Straight,
    /// Composited over black, alpha 255.
    Opaque,
}

/// An immutable output snapshot while a network encoder owns an Arc to it.
pub struct NetworkTexture {
    pub texture: wgpu::Texture,
    pub device: wgpu::Device,
    pub queue: wgpu::Queue,
}

/// A render target of its own size: an audience screen, an NDI feed, a stage display.
pub struct Output {
    pub width: u32,
    pub height: u32,
    target: wgpu::Texture,
    mix: std::sync::OnceLock<(wgpu::TextureView, wgpu::BindGroup)>,
    /// The finished output as a texture, for live previews on other outputs (stage multiview).
    target_bind: wgpu::BindGroup,
    // Only the small operator monitors need this. Their target and size stay
    // fixed for the life of an Output, even when the source screen changes.
    preview_quad: std::sync::OnceLock<(wgpu::TextureView, wgpu::Buffer)>,
    readback: std::sync::OnceLock<wgpu::Buffer>,
    kept: std::sync::OnceLock<std::sync::Arc<KeepBuffer>>,
    ndi: Option<NdiConversion>,
    backdrop: Option<BackdropTargets>,
    // The last timer/overlay layer is never needed for a slide transition.
    last_message: Option<u64>,
    // Only retained during a text entrance. Its frames use the idle dissolve target.
    reveal: Option<reveal::Prepared>,
    drift: Option<(u64, [f32; 4])>,
    /// Backgrounds made of layers, as this output shows them.
    made: Vec<background::Stage>,
}

impl Output {
    fn mix(&self, renderer: &Renderer) -> &(wgpu::TextureView, wgpu::BindGroup) {
        self.mix.get_or_init(|| {
            let texture = renderer.texture("slide mix", self.width, self.height, FORMAT, true);
            let view = texture.create_view(&Default::default());
            let bind = Renderer::tex_bind(&renderer.device, &renderer.tex_layout, &view, &view);
            (view, bind)
        })
    }

    fn readback(&self, device: &wgpu::Device) -> &wgpu::Buffer {
        self.readback.get_or_init(|| device.create_buffer(&wgpu::BufferDescriptor {
            label: Some("output readback"),
            size: u64::from(padded_row(self.width)) * u64::from(self.height),
            usage: wgpu::BufferUsages::COPY_DST | wgpu::BufferUsages::MAP_READ,
            mapped_at_creation: false,
        }))
    }
}

struct KeepBuffer {
    buffer: wgpu::Buffer,
    busy: std::sync::atomic::AtomicBool,
}

/// One pending delivery of a picture. Closing the route can discard it unread.
pub struct Kept {
    slot: std::sync::Arc<KeepBuffer>,
    mapped: bool,
    pub width: u32,
    pub height: u32,
}

impl Kept {
    /// The rows (RGBA, [`padded_row`] bytes each). Afterwards the next copy can use the buffer.
    pub fn read<T>(self, use_rows: impl FnOnce(&[u8]) -> T) -> Option<T> {
        if !self.mapped { return None; }
        let rows = self.slot.buffer.slice(..).get_mapped_range().ok()?;
        Some(use_rows(&rows))
    }
}

impl Drop for Kept {
    fn drop(&mut self) {
        // map_async claims the range even if its callback reports an error.
        self.slot.buffer.unmap();
        self.slot.busy.store(false, std::sync::atomic::Ordering::Release);
    }
}

/// An eighth-size copy of an output's background, blurred, and the text lines it is drawn behind;
/// made on the first frame that needs them. An eighth: the blur is wide (22 px at 1080p), so the
/// small copy upscales smoothly; on the T4 the blur costs 0.12 ms there and 0.21 ms at a quarter.
struct BackdropTargets {
    small: [wgpu::Texture; 2],
    /// Draws the background into small[0], then blurs it across into small[1] and down into small[0].
    globals: wgpu::BindGroup,
    blur: [wgpu::BindGroup; 2],
    blurred: wgpu::BindGroup,
    lines: wgpu::Buffer,
    lines_bind: wgpu::BindGroup,
}

/// Text lines a backdrop covers: (x0, y0, x1, y1) ink boxes, and text size, which slide, 0, 0.
const BACKDROP_LINES: usize = 32;
/// The backdrop's blurred copy is this many times smaller than the output each way.
const BACKDROP_SCALE: u32 = 8;
/// Soften: dark backgrounds lose a quarter of their light, bright ones are brought under luminance
/// 0.1, so white text has at least 7:1 (WCAG AAA) where the backdrop is full; scrim: 55 % black.
const BACKDROP_PARAMS: [f32; 4] = [0.75, 0.1, 0.55, 0.0];
/// Glass's luminance ceiling: lighter than Soften's; under its default tint (50 %) white text
/// keeps about 7:1, and 4.5:1 with no tint.
const GLASS_CEILING: f32 = 0.18;

#[repr(C)]
#[derive(Clone, Copy, Pod, Zeroable)]
struct BackdropUniform {
    lines: [[f32; 4]; BACKDROP_LINES],
    info: [[f32; 4]; BACKDROP_LINES],
    /// line count, mode (0 soften, 1 scrim, 2 glass), progress, glass: border width in pixels
    head: [f32; 4],
    /// soften: darkening of dark backgrounds, luminance ceiling; scrim: opacity in z
    params: [f32; 4],
    /// scrim: linear RGB; glass: linear RGB and opacity
    tint: [f32; 4],
}

/// A textured quad with free corners in clip space (x, y, z, w), for perspective transitions.
#[repr(C)]
#[derive(Clone, Copy, Pod, Zeroable)]
struct WarpInstance {
    corners: [[f32; 4]; 4], // top left, top right, bottom left, bottom right
    uv: [f32; 4],
    color: [f32; 4],
}

/// One slide draw of a transition frame.
enum SlideDraw<'a> {
    Quad(&'a wgpu::BindGroup, u32),
    /// Clipped to x, y, w, h (a wipe).
    Clip(&'a wgpu::BindGroup, u32, [f32; 4]),
    Mask(&'a wgpu::BindGroup, u32),
    Verse(&'a wgpu::BindGroup, u32),
    Warp(&'a wgpu::BindGroup, u32),
}

/// Where a layer quad takes its colour from.
#[derive(Clone, Copy, serde::Serialize, serde::Deserialize)]
enum Source {
    White,
    Media(MediaId),
    Layer((u64, u32, u32)),
    Shadow,
}

/// GPU buffers that turn an output into an NDI UYVA/UYVY frame, made on first use.
struct NdiConversion {
    key: (bool, bool), // premultiplied, alpha
    uyvy: wgpu::Buffer,
    alpha: wgpu::Buffer,
    staging: wgpu::Buffer,
    bind: wgpu::BindGroup,
    /// Not zero when the last frame had a pixel that is not fully opaque (alpha outputs only).
    translucent: wgpu::Buffer,
}

#[repr(C)]
#[derive(Clone, Copy, Pod, Zeroable)]
struct Globals {
    screen: [f32; 2],
    _pad: [f32; 2],
}

#[repr(C)]
#[derive(Clone, Copy, Pod, Zeroable, serde::Serialize, serde::Deserialize)]
struct QuadInstance {
    rect: [f32; 4],
    uv: [f32; 4],
    color: [f32; 4],
    params: [f32; 4],
}

/// One Slug glyph quad (see slug.wgsl). It travels to a browser as plain numbers: raise `wire::SCENE_FORMAT` with a change.
#[repr(C)]
#[derive(Clone, Copy, Pod, Zeroable)]
struct SlugInstance {
    pos: [f32; 2],
    size: [f32; 2],
    em: [f32; 4],
    band: [f32; 4],
    glyph: [u32; 4],
    color: [f32; 4],
    motion: [f32; 2], // focus radius in pixels, rotation in radians
}

/// Curve and band buffers of every Slug glyph, and their bind group.
struct SlugGpu {
    curves: wgpu::Buffer,
    bands: wgpu::Buffer,
    bind: wgpu::BindGroup,
}

/// Steps that draw a layer, in the slide's drawing order (back to front, as the model stores it).
#[derive(Clone, serde::Serialize, serde::Deserialize)]
enum Draw {
    Quad(usize),
    Slug(std::ops::Range<usize>),
    Shadow(usize),
}

#[derive(Default, Clone, serde::Serialize, serde::Deserialize)]
struct Drawing {
    groups: Vec<reveal::Group>,
    #[serde(with = "wire::packed")]
    slugs: Vec<SlugInstance>,
    #[serde(with = "wire::packed")]
    shadows: Vec<SlugInstance>,
    blur: f32,
    quads: Vec<(Source, QuadInstance)>,
    draws: Vec<Draw>,
}

/// Text shadows are blurred in a float layer, so a wide glow keeps smooth gradients.
const SHADOW_FORMAT: wgpu::TextureFormat = wgpu::TextureFormat::Rgba16Float;

enum Media {
    Image {
        bind: wgpu::BindGroup,
    },
    Video(VideoLayer),
    /// Layers and filters, drawn every frame.
    Made(Box<background::Made>),
}

impl Media {
    /// Stops it. The thread still at work, if any, ends before the device goes away.
    fn retire(self) -> Option<std::thread::JoinHandle<()>> {
        match self {
            Media::Video(video) => video.source.retire(),
            Media::Made(made) => made.worker,
            Media::Image { .. } => None,
        }
    }
}

struct VideoLayer {
    source: VideoSource,
    /// NV12: Y and UV planes; video with alpha: one RGBA texture; hardware: none (frames bring textures).
    planes: Vec<wgpu::Texture>,
    bind: Option<wgpu::BindGroup>,
    /// x: BT.601, y: full range of the frame on screen.
    params: [f32; 4],
    /// Hardware frame on screen, kept alive while bound.
    gpu_frame: Option<video::VideoTexture>,
    /// Latest draw on any output. Preloaded videos wait at frame zero until then.
    shown: Option<f64>,
}

struct Layer {
    stage: Option<(TextGroup, TextOrder, Drawing)>,
    bind: wgpu::BindGroup,
    _texture: wgpu::Texture,
    used: u64,
}

pub struct Renderer {
    instance: wgpu::Instance,
    adapter: wgpu::Adapter,
    device: wgpu::Device,
    queue: wgpu::Queue,
    info: wgpu::AdapterInfo,
    hw: Option<HwVideo>,
    text: Text,
    /// Slides that were laid out elsewhere (wire.rs).
    ready: wire::Ready,
    sampler: wgpu::Sampler,
    globals_layout: wgpu::BindGroupLayout,
    tex_layout: wgpu::BindGroupLayout,
    /// One globals bind group per target size: a pass draws in that target's pixel space.
    globals: HashMap<(u32, u32), wgpu::BindGroup>,
    white: wgpu::BindGroup,
    quad_over: wgpu::RenderPipeline,
    quad_fade: wgpu::RenderPipeline,
    quad_add: wgpu::RenderPipeline,
    nv12_over: wgpu::RenderPipeline,
    mask_over: wgpu::RenderPipeline,
    verse_over: wgpu::RenderPipeline,
    warp_over: wgpu::RenderPipeline,
    ndi_layout: wgpu::BindGroupLayout,
    ndi_pipeline: wgpu::ComputePipeline,
    slug_layout: wgpu::BindGroupLayout,
    slug_over: wgpu::RenderPipeline,
    slug_shadow: wgpu::RenderPipeline,
    slug_gpu: Option<SlugGpu>,
    blur_layout: wgpu::BindGroupLayout,
    blur: wgpu::RenderPipeline,
    /// Draws an output into a float texture (the backdrop's small copy).
    quad_float: wgpu::RenderPipeline,
    backdrop_layout: wgpu::BindGroupLayout,
    backdrop_over: wgpu::RenderPipeline,
    background: background::Shared,
    media: HashMap<MediaId, Media>,
    next_media: MediaId,
    retired_decoders: Vec<std::thread::JoinHandle<()>>,
    layers: HashMap<(u64, u32, u32), Layer>,
    layer_tick: u64,
    cache: budget::Cache,
    #[cfg(windows)]
    preview_device: shared::Device,
    /// Ink boxes of the text lines of a slide at an output size, for backdrops.
    lines: HashMap<(u64, u32, u32), Vec<[f32; 5]>>,
    /// Each slide's glass box at an output size (x0, y0, x1, y1, corner radius).
    glass: HashMap<(u64, u32, u32), Option<[f32; 5]>>,
    /// Clock time of the frame (update()).
    time: f64,
    timing: Option<Timing>,
    /// A frame of an alpha output whose pixels are all opaque comes back from the NDI readback as
    /// UYVY (no alpha plane): NDI compresses and sends it without the plane.
    pub ndi_opaque_uyvy: bool,
}

/// Timestamps at the start and end of render(), for benches (MYPRESENTER_GPU_TIMING).
struct Timing {
    set: wgpu::QuerySet,
    resolve: wgpu::Buffer,
    read: wgpu::Buffer,
}

#[cfg(target_arch = "wasm32")]
static LOST: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);
/// What the graphics card of a browser refused. It then leaves out the whole picture and shows the one before.
#[cfg(target_arch = "wasm32")]
static REFUSED: std::sync::Mutex<Option<String>> = std::sync::Mutex::new(None);

impl Drop for Renderer {
    fn drop(&mut self) {
        // A driver query and its adapter must finish before the device and
        // Vulkan library are released, including during supervised shutdown.
        self.stop_cache_monitor();
        // Stop decoder threads before device and driver teardown. A decoder may still be waiting
        // on its full frame queue while the render path is no longer consuming it.
        for (_, media) in self.media.drain() {
            self.retired_decoders.extend(media.retire());
        }
        for thread in self.retired_decoders.drain(..) {
            let _ = thread.join();
        }
    }
}

impl Renderer {
    /// Discard one-off slide layers after an editor still. Live renderers keep theirs.
    pub fn discard_layers(&mut self) {
        self.layers.clear();
    }

    /// Release idle editor resources after dropping its slide cache. The
    /// device and pipelines stay ready for the next
    /// preview. This must never run on a renderer with active outputs.
    pub fn release_draft_media(&mut self) {
        self.discard_layers();
        self.lines.clear();
        self.glass.clear();
        self.globals.clear();
        for id in self.media.keys().copied().collect::<Vec<_>>() {
            self.unload(id);
        }
        self.background.release();
    }

    /// Keep only the device and pipelines between independent PPTX jobs.
    /// Embedded fonts, glyphs, layers and decoded media belong to one job.
    /// Only use this on the import worker's private renderer.
    pub fn reset_import(&mut self, font: Vec<u8>, system_fonts: bool) {
        self.release_draft_media();
        self.slug_gpu = None;
        self.text = Text::new(font, system_fonts);
    }

    /// Adds a font file for text layout by family name (a deck's embedded fonts), in this process only.
    pub fn add_font(&mut self, data: Vec<u8>) {
        self.text.add_font(data);
    }

    /// Reserve the final font size and wrapped lines for every paragraph.
    /// Earlier clicks must not enlarge or recenter the text on screen.
    pub fn deck_paragraphs(&mut self, element: &mut Element, visible: &[bool]) -> bool {
        if visible.iter().all(|v| *v) { return true; }
        let Some((layout, _)) = self.lay_out(element) else { return false; };
        let Element::Text { text, font, bold, italic, align, rect, max_size, shrink, .. } = element else { return false; };
        let Some(size) = layout.lines().flat_map(|line| line.runs()).next().map(|r| r.font_size()) else { return false };
        if text.split('\n').count() != visible.len() { return false; }
        let spec = font_spec(font, *bold, *italic, *align);
        let mut lines = Vec::new();
        for (line, &show) in text.split('\n').zip(visible) {
            if show {
                lines.push(line);
            } else {
                let n = self.text.line_count(line, size, rect[2], &spec).max(1);
                lines.extend(std::iter::repeat_n("\u{200b}", n));
            }
        }
        *text = lines.join("\n");
        *max_size = size;
        *shrink = false;
        true
    }

    /// Include trailing whitespace at a PowerPoint run boundary.
    pub fn deck_run_width(&mut self, element: &Element) -> f32 {
        self.lay_out(element)
            .map_or(0., |(layout, _)| layout.full_width())
    }

    /// Glyphs without coverage, overflow, extra lines and shrink in tenths of a pixel.
    pub fn deck_font_score(&mut self, element: &Element) -> Option<(usize, bool, usize, u32)> {
        let (layout, origin) = self.lay_out(element)?;
        let Element::Text { text, rect, max_size, .. } = element else { return None; };
        let glyphs = self.text.placed(&layout, origin);
        let missing = glyphs.iter().filter(|g| g.id == 0).count();
        let overflow = !text::fits_box(&layout, rect[2], rect[3]);
        let extra = layout.len().saturating_sub(text.lines().count());
        let size = glyphs.first().map_or(*max_size, |g| g.size);
        Some((missing, overflow, extra, ((*max_size - size).max(0.) * 10.) as u32))
    }

    /// Whether the requested family is available on this renderer.
    pub fn has_font(&mut self, family: &str) -> bool {
        self.text.has_family(family)
    }

    /// `font` is the bundled fallback; `system_fonts` adds the machine's installed fonts by family
    /// name (on the church PC), off for checks so output is identical everywhere.
    #[cfg(not(target_arch = "wasm32"))]
    pub fn new(font: Vec<u8>, system_fonts: bool) -> Self {
        Self::open(font, system_fonts, true)
    }

    /// Slide measurements sample video through a software decoder. They need a render device only.
    #[cfg(not(target_arch = "wasm32"))]
    pub fn for_slide_check(font: Vec<u8>, system_fonts: bool) -> Self {
        Self::open(font, system_fonts, false)
    }

    /// A browser took the graphics card away: a computer that slept, or a driver that started again.
    #[cfg(target_arch = "wasm32")]
    pub fn lost(&self) -> bool { LOST.load(std::sync::atomic::Ordering::Relaxed) }

    /// The first thing that the graphics card refused, if any: the pictures here are not those of the booth any more.
    #[cfg(target_arch = "wasm32")]
    pub fn refused(&self) -> Option<String> { REFUSED.lock().unwrap().clone() }

    /// In a browser the graphics card answers later, so the caller waits.
    #[cfg(target_arch = "wasm32")]
    pub async fn new_web() -> Result<Self, String> {
        let instance = wgpu::Instance::new(wgpu::InstanceDescriptor::new_without_display_handle());
        let adapter = instance.request_adapter(&Default::default()).await.map_err(|e| e.to_string())?;
        let (device, queue) = adapter.request_device(&Default::default()).await.map_err(|e| e.to_string())?;
        LOST.store(false, std::sync::atomic::Ordering::Relaxed);
        device.set_device_lost_callback(|_, _| LOST.store(true, std::sync::atomic::Ordering::Relaxed));
        REFUSED.lock().unwrap().take();
        device.on_uncaptured_error(std::sync::Arc::new(|e: wgpu::Error| { REFUSED.lock().unwrap().get_or_insert_with(|| e.to_string()); }));
        Ok(Self::build(instance, adapter, device, queue, None, Text::empty()))
    }

    #[cfg(not(target_arch = "wasm32"))]
    fn open(font: Vec<u8>, system_fonts: bool, hardware_video: bool) -> Self {
        let instance =
            wgpu::Instance::new(wgpu::InstanceDescriptor::new_without_display_handle_from_env());
        // Prefer an adapter that decodes H.264 in hardware; otherwise any GPU.
        // MYPRESENTER_NO_HW_VIDEO=1 forces software decode, for A/B checks.
        use gpu_video::VideoAdapterExt;
        let video_device = (hardware_video && std::env::var_os("MYPRESENTER_NO_HW_VIDEO").is_none())
            .then(|| {
                pollster::block_on(instance.enumerate_adapters(wgpu::Backends::all()))
                    .into_iter()
                    .filter(|a| {
                        a.video_adapter_info()
                            .is_some_and(|i| i.decode_capabilities.h264.is_some())
                    })
                    .find_map(|a| {
                        let options = gpu_video::parameters::VideoDeviceDescriptor {
                            wgpu_features: a.features() & wgpu::Features::TEXTURE_COMPRESSION_BC,
                            ..Default::default()
                        };
                        a.request_device_with_video_support(&options)
                            .ok()
                            .map(|(d, q)| (a, d, q))
                    })
            });
        let (adapter, device, queue, hw) = match video_device.flatten() {
            Some((a, d, q)) => {
                let hw = HwVideo {
                    device: d.clone(),
                    queue: q.clone(),
                };
                (a, d, q, Some(hw))
            }
            None => {
                let a =
                    pollster::block_on(instance.request_adapter(&wgpu::RequestAdapterOptions {
                        power_preference: wgpu::PowerPreference::HighPerformance,
                        ..Default::default()
                    }))
                    .expect("no GPU adapter");
                // MYPRESENTER_GPU_TIMING=1 (benches): GPU timestamps around each render()
                let timing = wgpu::Features::TIMESTAMP_QUERY
                    | wgpu::Features::TIMESTAMP_QUERY_INSIDE_ENCODERS;
                let required_features = if std::env::var_os("MYPRESENTER_GPU_TIMING").is_some() {
                    a.features() & timing
                } else {
                    wgpu::Features::empty()
                };
                let (d, q) = pollster::block_on(a.request_device(&wgpu::DeviceDescriptor {
                    required_features,
                    ..Default::default()
                }))
                .expect("GPU device");
                (a, d, q, None)
            }
        };
        Self::build(instance, adapter, device, queue, hw, Text::new(font, system_fonts))
    }

    fn build(instance: wgpu::Instance, adapter: wgpu::Adapter, device: wgpu::Device, queue: wgpu::Queue, hw: Option<HwVideo>, text: Text) -> Self {
        let info = adapter.get_info();

        let sampler = device.create_sampler(&wgpu::SamplerDescriptor {
            mag_filter: wgpu::FilterMode::Linear,
            min_filter: wgpu::FilterMode::Linear,
            ..Default::default()
        });
        let texture_entry = |binding, sample_type| wgpu::BindGroupLayoutEntry {
            binding,
            visibility: wgpu::ShaderStages::FRAGMENT,
            ty: wgpu::BindingType::Texture {
                sample_type,
                view_dimension: wgpu::TextureViewDimension::D2,
                multisampled: false,
            },
            count: None,
        };
        let filterable = wgpu::TextureSampleType::Float { filterable: true };
        let globals_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("globals"),
            entries: &[
                wgpu::BindGroupLayoutEntry {
                    binding: 0,
                    visibility: wgpu::ShaderStages::VERTEX_FRAGMENT,
                    ty: wgpu::BindingType::Buffer {
                        ty: wgpu::BufferBindingType::Uniform,
                        has_dynamic_offset: false,
                        min_binding_size: None,
                    },
                    count: None,
                },
                wgpu::BindGroupLayoutEntry {
                    binding: 2,
                    visibility: wgpu::ShaderStages::FRAGMENT,
                    ty: wgpu::BindingType::Sampler(wgpu::SamplerBindingType::Filtering),
                    count: None,
                },
            ],
        });
        let tex_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("textures"),
            entries: &[texture_entry(0, filterable), texture_entry(1, filterable)],
        });

        let shader = device.create_shader_module(wgpu::ShaderModuleDescriptor {
            label: Some("compositor"),
            source: wgpu::ShaderSource::Wgsl(
                concat!(include_str!("shader.wgsl"), include_str!("backdrop.wgsl"))
                .into(),
            ),
        });
        let layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: None,
            bind_group_layouts: &[Some(&globals_layout), Some(&tex_layout)],
            immediate_size: 0,
        });
        let quad_buffers = [Some(wgpu::VertexBufferLayout {
            array_stride: size_of::<QuadInstance>() as u64,
            step_mode: wgpu::VertexStepMode::Instance,
            attributes: &wgpu::vertex_attr_array![0 => Float32x4, 1 => Float32x4, 2 => Float32x4, 3 => Float32x4],
        })];
        let additive = wgpu::BlendState {
            color: wgpu::BlendComponent {
                src_factor: wgpu::BlendFactor::One,
                dst_factor: wgpu::BlendFactor::One,
                operation: wgpu::BlendOperation::Add,
            },
            alpha: wgpu::BlendComponent {
                src_factor: wgpu::BlendFactor::One,
                dst_factor: wgpu::BlendFactor::One,
                operation: wgpu::BlendOperation::Add,
            },
        };
        let pipeline = |vs: &str,
                        fs: &str,
                        buffers: &[Option<wgpu::VertexBufferLayout>],
                        blend: wgpu::BlendState| {
            device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
                label: Some(fs),
                layout: Some(&layout),
                vertex: wgpu::VertexState {
                    module: &shader,
                    entry_point: Some(vs),
                    compilation_options: Default::default(),
                    buffers,
                },
                primitive: wgpu::PrimitiveState {
                    topology: wgpu::PrimitiveTopology::TriangleStrip,
                    ..Default::default()
                },
                depth_stencil: None,
                multisample: Default::default(),
                fragment: Some(wgpu::FragmentState {
                    module: &shader,
                    entry_point: Some(fs),
                    compilation_options: Default::default(),
                    targets: &[Some(wgpu::ColorTargetState {
                        format: FORMAT,
                        blend: Some(blend),
                        write_mask: wgpu::ColorWrites::ALL,
                    })],
                }),
                multiview_mask: None,
                cache: None,
            })
        };
        let over = wgpu::BlendState::PREMULTIPLIED_ALPHA_BLENDING;
        let quad_over = pipeline("quad_vs", "quad_fs", &quad_buffers, over);
        let fade = wgpu::BlendComponent {
            src_factor: wgpu::BlendFactor::Zero, dst_factor: wgpu::BlendFactor::OneMinusSrcAlpha,
            operation: wgpu::BlendOperation::Add,
        };
        let quad_fade = pipeline("quad_vs", "quad_fs", &quad_buffers, wgpu::BlendState { color: fade, alpha: fade });
        let quad_add = pipeline("quad_vs", "quad_fs", &quad_buffers, additive);
        let nv12_over = pipeline("quad_vs", "nv12_fs", &quad_buffers, over);
        let mask_over = pipeline("quad_vs", "mask_fs", &quad_buffers, over);
        let verse_over = pipeline("verse_vs", "verse_fs", &quad_buffers, over);
        let warp_buffers = [Some(wgpu::VertexBufferLayout {
            array_stride: size_of::<WarpInstance>() as u64,
            step_mode: wgpu::VertexStepMode::Instance,
            attributes: &wgpu::vertex_attr_array![0 => Float32x4, 1 => Float32x4, 2 => Float32x4, 3 => Float32x4, 4 => Float32x4, 5 => Float32x4],
        })];
        let warp_over = pipeline("warp_vs", "quad_fs", &warp_buffers, over);
        let backdrop_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("backdrop"),
            entries: &[wgpu::BindGroupLayoutEntry {
                binding: 0,
                visibility: wgpu::ShaderStages::FRAGMENT,
                ty: wgpu::BindingType::Buffer {
                    ty: wgpu::BufferBindingType::Uniform,
                    has_dynamic_offset: false,
                    min_binding_size: None,
                },
                count: None,
            }],
        });
        let quad_pipeline = |layout: &wgpu::PipelineLayout,
                             fs: &str,
                             format: wgpu::TextureFormat,
                             blend: Option<wgpu::BlendState>| {
            device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
                label: Some(fs),
                layout: Some(layout),
                vertex: wgpu::VertexState {
                    module: &shader,
                    entry_point: Some("quad_vs"),
                    compilation_options: Default::default(),
                    buffers: &quad_buffers,
                },
                primitive: wgpu::PrimitiveState {
                    topology: wgpu::PrimitiveTopology::TriangleStrip,
                    ..Default::default()
                },
                depth_stencil: None,
                multisample: Default::default(),
                fragment: Some(wgpu::FragmentState {
                    module: &shader,
                    entry_point: Some(fs),
                    compilation_options: Default::default(),
                    targets: &[Some(wgpu::ColorTargetState {
                        format,
                        blend,
                        write_mask: wgpu::ColorWrites::ALL,
                    })],
                }),
                multiview_mask: None,
                cache: None,
            })
        };
        let quad_float = quad_pipeline(&layout, "quad_fs", SHADOW_FORMAT, None);
        let backdrop_over = quad_pipeline(
            &device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
                label: Some("backdrop"),
                bind_group_layouts: &[
                    Some(&globals_layout),
                    Some(&tex_layout),
                    Some(&backdrop_layout),
                ],
                immediate_size: 0,
            }),
            "backdrop_fs",
            FORMAT,
            Some(over),
        );

        let read_storage = |binding| wgpu::BindGroupLayoutEntry {
            binding,
            visibility: wgpu::ShaderStages::FRAGMENT,
            ty: wgpu::BindingType::Buffer {
                ty: wgpu::BufferBindingType::Storage { read_only: true },
                has_dynamic_offset: false,
                min_binding_size: None,
            },
            count: None,
        };
        let slug_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("slug"),
            entries: &[read_storage(0), read_storage(1)],
        });
        let slug_module = device.create_shader_module(wgpu::include_wgsl!("slug.wgsl"));
        let slug_pipeline_layout = device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
            label: Some("slug"),
            bind_group_layouts: &[Some(&globals_layout), Some(&slug_layout)],
            immediate_size: 0,
        });
        let slug_buffers = [Some(wgpu::VertexBufferLayout {
            array_stride: size_of::<SlugInstance>() as u64,
            step_mode: wgpu::VertexStepMode::Instance,
            attributes: &wgpu::vertex_attr_array![0 => Float32x2, 1 => Float32x2, 2 => Float32x4, 3 => Float32x4, 4 => Uint32x4, 5 => Float32x4, 6 => Float32x2],
        })];
        let slug_pipeline = |format| {
            device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
                label: Some("slug"),
                layout: Some(&slug_pipeline_layout),
                vertex: wgpu::VertexState {
                    module: &slug_module,
                    entry_point: Some("slug_vs"),
                    compilation_options: Default::default(),
                    buffers: &slug_buffers,
                },
                primitive: wgpu::PrimitiveState {
                    topology: wgpu::PrimitiveTopology::TriangleStrip,
                    ..Default::default()
                },
                depth_stencil: None,
                multisample: Default::default(),
                fragment: Some(wgpu::FragmentState {
                    module: &slug_module,
                    entry_point: Some("slug_fs"),
                    compilation_options: Default::default(),
                    targets: &[Some(wgpu::ColorTargetState {
                        format,
                        blend: Some(over),
                        write_mask: wgpu::ColorWrites::ALL,
                    })],
                }),
                multiview_mask: None,
                cache: None,
            })
        };
        let slug_over = slug_pipeline(FORMAT);
        let slug_shadow = slug_pipeline(SHADOW_FORMAT);
        let blur_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("blur"),
            entries: &[
                wgpu::BindGroupLayoutEntry {
                    binding: 0,
                    visibility: wgpu::ShaderStages::FRAGMENT,
                    ty: wgpu::BindingType::Texture {
                        sample_type: wgpu::TextureSampleType::Float { filterable: false },
                        view_dimension: wgpu::TextureViewDimension::D2,
                        multisampled: false,
                    },
                    count: None,
                },
                wgpu::BindGroupLayoutEntry {
                    binding: 1,
                    visibility: wgpu::ShaderStages::FRAGMENT,
                    ty: wgpu::BindingType::Buffer {
                        ty: wgpu::BufferBindingType::Uniform,
                        has_dynamic_offset: false,
                        min_binding_size: None,
                    },
                    count: None,
                },
            ],
        });
        let blur_module = device.create_shader_module(wgpu::include_wgsl!("blur.wgsl"));
        let blur = device.create_render_pipeline(&wgpu::RenderPipelineDescriptor {
            label: Some("blur"),
            layout: Some(
                &device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
                    label: Some("blur"),
                    bind_group_layouts: &[Some(&blur_layout)],
                    immediate_size: 0,
                }),
            ),
            vertex: wgpu::VertexState {
                module: &blur_module,
                entry_point: Some("vs"),
                compilation_options: Default::default(),
                buffers: &[],
            },
            primitive: Default::default(),
            depth_stencil: None,
            multisample: Default::default(),
            fragment: Some(wgpu::FragmentState {
                module: &blur_module,
                entry_point: Some("fs"),
                compilation_options: Default::default(),
                targets: &[Some(wgpu::ColorTargetState {
                    format: SHADOW_FORMAT,
                    blend: None,
                    write_mask: wgpu::ColorWrites::ALL,
                })],
            }),
            multiview_mask: None,
            cache: None,
        });

        let storage = |binding| wgpu::BindGroupLayoutEntry {
            binding,
            visibility: wgpu::ShaderStages::COMPUTE,
            ty: wgpu::BindingType::Buffer {
                ty: wgpu::BufferBindingType::Storage { read_only: false },
                has_dynamic_offset: false,
                min_binding_size: None,
            },
            count: None,
        };
        let ndi_layout = device.create_bind_group_layout(&wgpu::BindGroupLayoutDescriptor {
            label: Some("ndi"),
            entries: &[
                wgpu::BindGroupLayoutEntry {
                    binding: 0,
                    visibility: wgpu::ShaderStages::COMPUTE,
                    ty: wgpu::BindingType::Texture {
                        sample_type: filterable,
                        view_dimension: wgpu::TextureViewDimension::D2,
                        multisampled: false,
                    },
                    count: None,
                },
                storage(1),
                storage(2),
                storage(4),
                wgpu::BindGroupLayoutEntry {
                    binding: 3,
                    visibility: wgpu::ShaderStages::COMPUTE,
                    ty: wgpu::BindingType::Buffer {
                        ty: wgpu::BufferBindingType::Uniform,
                        has_dynamic_offset: false,
                        min_binding_size: None,
                    },
                    count: None,
                },
            ],
        });
        let ndi_module = device.create_shader_module(wgpu::include_wgsl!("ndi.wgsl"));
        let ndi_pipeline = device.create_compute_pipeline(&wgpu::ComputePipelineDescriptor {
            label: Some("to_uyva"),
            layout: Some(
                &device.create_pipeline_layout(&wgpu::PipelineLayoutDescriptor {
                    label: None,
                    bind_group_layouts: &[Some(&ndi_layout)],
                    immediate_size: 0,
                }),
            ),
            module: &ndi_module,
            entry_point: Some("to_uyva"),
            compilation_options: Default::default(),
            cache: None,
        });

        let white = device.create_texture_with_data(
            &queue,
            &wgpu::TextureDescriptor {
                label: Some("white"),
                size: wgpu::Extent3d {
                    width: 1,
                    height: 1,
                    depth_or_array_layers: 1,
                },
                mip_level_count: 1,
                sample_count: 1,
                dimension: wgpu::TextureDimension::D2,
                format: FORMAT,
                usage: wgpu::TextureUsages::TEXTURE_BINDING,
                texture_binding_view_dimension: None, view_formats: &[],
            },
            Default::default(),
            &[255, 255, 255, 255],
        );
        let white_view = white.create_view(&Default::default());
        let white = Self::tex_bind(&device, &tex_layout, &white_view, &white_view);
        let timing = device
            .features()
            .contains(wgpu::Features::TIMESTAMP_QUERY_INSIDE_ENCODERS)
            .then(|| {
                let buffer = |label, usage| {
                    device.create_buffer(&wgpu::BufferDescriptor {
                        label: Some(label),
                        size: 16,
                        usage,
                        mapped_at_creation: false,
                    })
                };
                Timing {
                    set: device.create_query_set(&wgpu::QuerySetDescriptor {
                        label: Some("render timing"),
                        ty: wgpu::QueryType::Timestamp,
                        count: 2,
                    }),
                    resolve: buffer(
                        "timing resolve",
                        wgpu::BufferUsages::QUERY_RESOLVE | wgpu::BufferUsages::COPY_SRC,
                    ),
                    read: buffer(
                        "timing read",
                        wgpu::BufferUsages::MAP_READ | wgpu::BufferUsages::COPY_DST,
                    ),
                }
            });

        Self {
            device,
            queue,
            info,
            hw,
            text,
            sampler,
            instance,
            adapter,
            globals_layout,
            tex_layout,
            globals: HashMap::new(),
            white,
            quad_over,
            quad_fade,
            quad_add,
            nv12_over,
            mask_over,
            verse_over,
            warp_over,
            slug_layout,
            slug_over,
            slug_shadow,
            slug_gpu: None,
            blur_layout,
            blur,
            quad_float,
            backdrop_layout,
            backdrop_over,
            background: Default::default(),
            ndi_layout,
            ndi_pipeline,
            media: HashMap::new(),
            next_media: 0,
            retired_decoders: Vec::new(),
            layers: HashMap::new(),
            layer_tick: 0,
            ready: Default::default(),
            cache: budget::Cache::default(),
            #[cfg(windows)]
            preview_device: Default::default(),
            lines: HashMap::new(),
            glass: HashMap::new(),
            time: 0.0,
            timing,
            // NDI 6.4 on Apple silicon decodes identical YUV samples to
            // different RGB values when the alpha plane disappears. Keep
            // that plane on keyed outputs. Opaque-only outputs stay UYVY.
            ndi_opaque_uyvy: !cfg!(target_os = "macos"),
        }
    }

    /// GPU milliseconds of the last render(), with MYPRESENTER_GPU_TIMING=1 on a GPU that has
    /// timestamps inside command encoders; waits for the GPU.
    pub fn render_gpu_ms(&self) -> Option<f64> {
        let t = self.timing.as_ref()?;
        let slice = t.read.slice(..);
        slice.map_async(wgpu::MapMode::Read, drop);
        self.wait();
        let ticks: [u64; 2] = read_mapped(slice, |data| bytemuck::pod_read_unaligned(&data[..16]))?;
        Some(
            ticks[1].saturating_sub(ticks[0]) as f64 * self.queue.get_timestamp_period() as f64
                / 1e6,
        )
    }

    pub fn adapter(&self) -> String {
        format!(
            "{} ({:?}, driver {})",
            self.info.name, self.info.backend, self.info.driver_info
        )
    }

    pub fn hardware_video(&self) -> bool {
        self.hw.is_some()
    }

    /// No driver strings, system paths or hardware identifiers leave the booth.
    pub fn adapter_name(&self) -> &str {
        &self.info.name
    }

    pub fn software_renderer(&self) -> bool {
        self.info.device_type == wgpu::DeviceType::Cpu
    }

    pub fn layer_cache_bytes(&self) -> u64 {
        self.layers.keys().map(|&(_, w, h)| u64::from(w) * u64::from(h) * 4).sum()
    }

    fn tex_bind(
        device: &wgpu::Device,
        layout: &wgpu::BindGroupLayout,
        a: &wgpu::TextureView,
        b: &wgpu::TextureView,
    ) -> wgpu::BindGroup {
        device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: None,
            layout,
            entries: &[
                wgpu::BindGroupEntry {
                    binding: 0,
                    resource: wgpu::BindingResource::TextureView(a),
                },
                wgpu::BindGroupEntry {
                    binding: 1,
                    resource: wgpu::BindingResource::TextureView(b),
                },
            ],
        })
    }

    fn texture(
        &self,
        label: &str,
        width: u32,
        height: u32,
        format: wgpu::TextureFormat,
        target: bool,
    ) -> wgpu::Texture {
        let mut usage = wgpu::TextureUsages::TEXTURE_BINDING | wgpu::TextureUsages::COPY_DST;
        if target {
            usage |= wgpu::TextureUsages::RENDER_ATTACHMENT | wgpu::TextureUsages::COPY_SRC;
        }
        self.device.create_texture(&wgpu::TextureDescriptor {
            label: Some(label),
            size: wgpu::Extent3d {
                width,
                height,
                depth_or_array_layers: 1,
            },
            mip_level_count: 1,
            sample_count: 1,
            dimension: wgpu::TextureDimension::D2,
            format,
            usage,
            texture_binding_view_dimension: None, view_formats: &[],
        })
    }

    fn globals_for(&mut self, width: u32, height: u32) -> wgpu::BindGroup {
        if let Some(b) = self.globals.get(&(width, height)) {
            return b.clone();
        }
        let buffer = self
            .device
            .create_buffer_init(&wgpu::util::BufferInitDescriptor {
                label: Some("globals"),
                contents: bytemuck::bytes_of(&Globals {
                    screen: [width as f32, height as f32],
                    _pad: [0.0; 2],
                }),
                usage: wgpu::BufferUsages::UNIFORM,
            });
        let bind = self.device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: None,
            layout: &self.globals_layout,
            entries: &[
                wgpu::BindGroupEntry {
                    binding: 0,
                    resource: buffer.as_entire_binding(),
                },
                wgpu::BindGroupEntry {
                    binding: 2,
                    resource: wgpu::BindingResource::Sampler(&self.sampler),
                },
            ],
        });
        self.globals.insert((width, height), bind.clone());
        bind
    }

    pub fn output(&self, width: u32, height: u32) -> Output {
        // Allocate before the first live transition, outside the frame deadline.
        let out = self.offscreen_output(width, height);
        out.mix(self);
        out
    }

    /// A scaled monitor or a still draft needs no second full-size texture.
    /// Composing a transition here will still allocate it on first use.
    pub fn offscreen_output(&self, width: u32, height: u32) -> Output {
        let target = self.texture("output", width, height, FORMAT, true);
        let target_view = target.create_view(&Default::default());
        let target_bind =
            Self::tex_bind(&self.device, &self.tex_layout, &target_view, &target_view);
        Output {
            width,
            height,
            target,
            mix: std::sync::OnceLock::new(),
            target_bind,
            preview_quad: std::sync::OnceLock::new(),
            readback: std::sync::OnceLock::new(),
            kept: std::sync::OnceLock::new(),
            ndi: None,
            backdrop: None,
            last_message: None,
            reveal: None,
            drift: None,
            made: Vec::new(),
        }
    }

    /// Composite the stage in authoring order. Consecutive text, clocks and
    /// graphics share one cached transparent layer between live textures.
    pub fn draw_previews(&mut self, out: &mut Output, previews: &[StageView<'_>]) {
        let (w, h) = (out.width, out.height);
        let mut list = Vec::with_capacity(previews.len());
        let mut binds = Vec::with_capacity(previews.len());
        for view in previews {
            if let Some(src) = view.source {
                list.push(quad(view.rect, [1.; 4], false));
                binds.push(src.target_bind.clone());
            }
            if let Some(slide) = view.overlay {
                self.ensure_layer(slide, w, h);
                if let Some(layer) = self.layers.get(&(slide.id, w, h)) {
                    list.push(quad([0., 0., w as f32, h as f32], [1.; 4], false));
                    binds.push(layer.bind.clone());
                }
            }
        }
        if list.is_empty() {
            return;
        }
        let globals = self.globals_for(w, h);
        let buffer = self.instances(&list);
        let view = out.target.create_view(&Default::default());
        let mut encoder = self.device.create_command_encoder(&Default::default());
        {
            let mut pass = begin(&mut encoder, &view, false);
            pass.set_bind_group(0, &globals, &[]);
            pass.set_pipeline(&self.quad_over);
            pass.set_vertex_buffer(0, buffer.slice(..));
            for (i, bind) in binds.iter().enumerate() {
                pass.set_bind_group(1, bind, &[]);
                pass.draw(0..4, i as u32..i as u32 + 1);
            }
        }
        self.queue.submit([encoder.finish()]);
    }

    /// Draws `src`'s finished frame scaled into the whole of `dst` over opaque black: an operator
    /// preview, read back with [`Renderer::read_ndi_batch`].
    pub fn downscale(&mut self, dst: &mut Output, src: &Output) {
        let draw = self.compose_downscale(dst, src);
        self.queue.submit([draw]);
    }

    /// Record a monitor without a separate GPU submission per preview.
    pub fn compose_downscale(&mut self, dst: &Output, src: &Output) -> wgpu::CommandBuffer {
        let globals = self.globals_for(dst.width, dst.height);
        let (view, buffer) = dst.preview_quad.get_or_init(|| {
            let full = [0.0, 0.0, dst.width as f32, dst.height as f32];
            let quad = self.instances(&[quad(full, [1.0; 4], false)]);
            (dst.target.create_view(&Default::default()), quad)
        });
        let mut encoder = self.device.create_command_encoder(&Default::default());
        {
            // Display even keyed outputs over opaque black. Discard the old
            // preview instead of loading it and drawing a black quad over it.
            let mut pass = begin_load(&mut encoder, view, wgpu::LoadOp::Clear(wgpu::Color::BLACK));
            pass.set_bind_group(0, &globals, &[]);
            pass.set_pipeline(&self.quad_over);
            pass.set_vertex_buffer(0, buffer.slice(..));
            pass.set_bind_group(1, &src.target_bind, &[]);
            pass.draw(0..4, 0..1);
        }
        encoder.finish()
    }

    /// Loads a still image (PNG or JPEG) for Fill::Media or Element::Image, decoding it here.
    pub fn load_image(&mut self, path: &std::path::Path) -> Result<MediaId, String> {
        let img = image::open(path)
            .map_err(|e| format!("{}: {e}", path.display()))?
            .into_rgba8();
        let (w, h) = img.dimensions();
        Ok(self.upload_image(w, h, &img))
    }

    /// An image already decoded to RGBA8 (straight alpha, sRGB), e.g. on a worker thread.
    pub fn upload_image(&mut self, width: u32, height: u32, rgba: &[u8]) -> MediaId {
        let texture = self.device.create_texture_with_data(
            &self.queue,
            &wgpu::TextureDescriptor {
                label: Some("image"),
                size: wgpu::Extent3d {
                    width,
                    height,
                    depth_or_array_layers: 1,
                },
                mip_level_count: 1,
                sample_count: 1,
                dimension: wgpu::TextureDimension::D2,
                format: FORMAT,
                usage: wgpu::TextureUsages::TEXTURE_BINDING,
                texture_binding_view_dimension: None, view_formats: &[],
            },
            Default::default(),
            rgba,
        );
        let view = texture.create_view(&Default::default());
        let id = self.insert_media(Media::Image {
            bind: Self::tex_bind(&self.device, &self.tex_layout, &view, &view),
        });
        self.protect_upload(id);
        id
    }

    fn insert_media(&mut self, media: Media) -> MediaId {
        let id = self.next_media;
        self.next_media += 1;
        self.media.insert(id, media);
        id
    }

    /// Opens a looping video. `output_fps` lets integer-rate media be retimed to an NTSC output rate.
    /// Returns its id and a one-line description (codec, decode path).
    pub fn load_video(
        &mut self,
        path: &std::path::Path,
        output_fps: f64,
    ) -> Result<(MediaId, String), String> {
        let source = VideoSource::open(path, output_fps, self.hw.clone())?;
        Ok(self.add_video(source))
    }

    /// The hardware decode device, for opening videos (VideoSource::open_with) on another thread.
    pub fn video_device(&self) -> Option<video::HwVideo> {
        self.hw.clone()
    }

    /// Adds a video opened elsewhere. It waits on its first frame until a scene draws it, then plays
    /// from its beginning. Returns its id and a one-line description.
    pub fn add_video(&mut self, source: VideoSource) -> (MediaId, String) {
        let (w, h) = source.size;
        use video::Storage;
        let planes = match source.storage {
            Storage::Gpu => Vec::new(),
            Storage::Bc3 => vec![self.texture(
                "Hap Alpha",
                w,
                h,
                wgpu::TextureFormat::Bc3RgbaUnormSrgb,
                false,
            )],
            Storage::Rgba => vec![self.texture("video rgba", w, h, FORMAT, false)],
            Storage::Nv12 => vec![
                self.texture("video y", w, h, wgpu::TextureFormat::R8Unorm, false),
                self.texture(
                    "video uv",
                    w / 2,
                    h / 2,
                    wgpu::TextureFormat::Rg8Unorm,
                    false,
                ),
            ],
        };
        let bind = (!planes.is_empty()).then(|| {
            let view = |i: usize| planes[i.min(planes.len() - 1)].create_view(&Default::default());
            Self::tex_bind(&self.device, &self.tex_layout, &view(0), &view(1))
        });
        let info = source.info.clone();
        let id = self.insert_media(Media::Video(VideoLayer {
            source,
            planes,
            bind,
            params: [0.0; 4],
            gpu_frame: None,
            shown: None,
        }));
        (id, info)
    }

    /// Whether `id` moves (a video, a background made of layers): a screen showing it changes every frame.
    pub fn is_moving(&self, id: MediaId) -> bool {
        matches!(
            self.media.get(&id),
            Some(Media::Video(_) | Media::Made(_))
        )
    }

    /// Whether a video has been drawn since it was added (a slide video that played once is opened
    /// again to restart).
    pub fn video_shown(&self, id: MediaId) -> bool {
        self.video_last_shown(id).is_some()
    }

    /// Time of the last render that actually used this video on any output.
    pub fn video_last_shown(&self, id: MediaId) -> Option<f64> {
        match self.media.get(&id) {
            Some(Media::Video(v)) => v.shown,
            _ => None,
        }
    }

    /// The clock time a video showed its first frame (media time zero), once it has been drawn. Its
    /// sound starts there, so sound and picture stay together.
    pub fn video_epoch(&self, id: MediaId) -> Option<f64> {
        match self.media.get(&id) {
            Some(Media::Video(v)) => v.source.epoch(),
            _ => None,
        }
    }

    /// When a video that plays once ends, in clock seconds (see VideoSource::end).
    pub fn video_end(&self, id: MediaId) -> Option<f64> {
        match self.media.get(&id) {
            Some(Media::Video(v)) => v.source.end(),
            _ => None,
        }
    }

    pub fn video_failed(&self, id: MediaId) -> bool {
        matches!(self.media.get(&id), Some(Media::Video(v)) if v.source.failed())
    }

    /// A live picture (see VideoSource::is_live). Drawing it ahead starts nothing.
    pub fn video_live(&self, id: MediaId) -> bool {
        matches!(self.media.get(&id), Some(Media::Video(v)) if v.source.is_live())
    }

    pub fn accelerated_video(&self, id: MediaId) -> bool {
        matches!(self.media.get(&id), Some(Media::Video(v)) if v.source.accelerated)
    }

    /// A video's first frame is decoded, so drawing it shows a picture.
    pub fn video_ready(&self, id: MediaId) -> bool {
        matches!(self.media.get(&id), Some(Media::Video(v)) if v.source.has_frame())
    }

    pub fn video_size(&self, id: MediaId) -> Option<(u32, u32)> {
        match self.media.get(&id)? {
            Media::Video(v) => {
                let (w, h) = v.source.size;
                Some(if v.source.rotation % 2 == 1 { (h, w) } else { (w, h) })
            }
            _ => None,
        }
    }

    /// Frees an image's texture or stops a video's decoder. Drawing the id afterwards draws nothing.
    pub fn unload(&mut self, id: MediaId) {
        let Some(media) = self.media.remove(&id) else { return };
        self.retired_decoders.retain(|thread| !thread.is_finished());
        self.retired_decoders.extend(media.retire());
    }

    /// Times a video needed a frame its decoder had not delivered yet.
    pub fn late_frames(&self, id: MediaId) -> u64 {
        match self.media.get(&id) {
            Some(Media::Video(v)) => v.source.late,
            _ => 0,
        }
    }

    /// Advances every video to `time` seconds. Call once per output frame, before rendering outputs,
    /// so all outputs show the same video frame.
    pub fn update(&mut self, time: f64) {
        self.time = time;
        self.update_made(time);
        for media in self.media.values_mut() {
            let Media::Video(v) = media else { continue };
            let next = if v.shown.is_some() || v.source.is_live() {
                v.source.frame_at(time)
            } else {
                v.source.prime()
            };
            let Some(f) = next else {
                continue;
            };
            let upload = |texture: &wgpu::Texture, data: &[u8], row: u32| {
                self.queue.write_texture(
                    texture.as_image_copy(),
                    data,
                    wgpu::TexelCopyBufferLayout {
                        offset: 0,
                        bytes_per_row: Some(row),
                        rows_per_image: None,
                    },
                    wgpu::Extent3d {
                        width: texture.width(),
                        height: texture.height(),
                        depth_or_array_layers: 1,
                    },
                );
            };
            match &f.pixels {
                video::Pixels::Nv12 { y, uv } => {
                    upload(&v.planes[0], y, f.width);
                    upload(&v.planes[1], uv, f.width);
                }
                // BC3 has 16 bytes per 4x4 block, RGBA has four per pixel.
                video::Pixels::Bc3(data) | video::Pixels::Rgba(data) => {
                    upload(&v.planes[0], data, f.width * 4)
                }
                video::Pixels::Gpu(texture) => {
                    v.bind = Some(Self::tex_bind(
                        &self.device,
                        &self.tex_layout,
                        &texture.y_plane().create_view(None),
                        &texture.uv_plane().create_view(None),
                    ));
                    v.gpu_frame = Some(texture.clone());
                }
            }
            v.params = [f.bt601 as u8 as f32, f.full_range as u8 as f32, 0.0, 0.0];
        }
    }

    /// Renders `slide` for `out` ahead of time, so its first appearance costs no layout or glyph
    /// rasterising inside a frame. The engine calls this for the next slide of the playlist.
    pub fn preload(&mut self, out: &Output, slide: &Slide) {
        self.protect_preload(out, slide);
        self.ensure_layer(slide, out.width, out.height);
    }

    /// Lays out the text of `slide` and builds the Slug data of every glyph (and outline) it needs.
    /// Call for a whole presentation when it loads, so no slide builds glyph data inside a frame.
    pub fn warm_glyphs(&mut self, slide: &Slide) {
        for element in &slide.elements {
            if let Element::Text { style, .. } = element
                && let Some((layout, _)) = self.lay_out(element)
            {
                let placed = self.text.placed(&layout, [0.0, 0.0]);
                let mut sink = Vec::new();
                slug_instances(&mut self.text, &placed, 0.0, [0.0; 4], [0.0; 2], &mut sink);
                if style.outline_width > 0.0 {
                    slug_instances(
                        &mut self.text,
                        &placed,
                        style.outline_width,
                        [0.0; 4],
                        [0.0; 2],
                        &mut sink,
                    );
                }
            }
        }
        self.upload_slug();
    }

    fn prepare_layer(&mut self, slide: &Slide, width: u32, height: u32, mut group: Option<(TextGroup, TextOrder, &mut reveal::Track)>) -> Drawing {
        if let Some(ready) = self.ready.slides.get(&slide.id) {
            let drawing = ready.at(width);
            for (source, _) in &drawing.quads {
                if let Source::Layer((id, w, h)) = *source { self.ensure_layer(&Slide { id, elements: Vec::new() }, w, h); }
            }
            self.upload_slug();
            return drawing;
        }
        // Always false on a booth. In a browser this leaves layout and its data out of the program.
        if cfg!(target_arch = "wasm32") { return Drawing::default(); }
        // Lay out text first: it may add glyph data, which must be uploaded before drawing.
        let mut slugs: Vec<SlugInstance> = Vec::new();
        let mut groups = Vec::new();
        let mut shadows: Vec<SlugInstance> = Vec::new();
        let mut blur = 0.0f32;
        let mut quads: Vec<(Source, QuadInstance)> = Vec::new();
        let mut draws: Vec<Draw> = Vec::new();
        for element in &slide.elements {
            match element {
                Element::Text { style, .. } => {
                    let (layout, origin, source) = layout_source(&mut self.text, element).expect("text element");
                    let [left, top] = origin;
                    if style.band[3] > 0.0 && style.band_mode != BandMode::Glass {
                        // the lines' ink box, padded; or one box per line
                        let lines = self.text.line_ink(&layout, origin);
                        if let Some(size) = lines.iter().map(|l| l.0[4]).reduce(f32::max) {
                            let [px, py, radius] = style.band_shape.unwrap_or([-1.0, -1.0, 0.0]);
                            let [dx, dy] = style.band_mode.padding();
                            let pad = [if px < 0.0 { dx * size } else { px }, if py < 0.0 { dy * size } else { py }];
                            let boxes = if style.band_mode == BandMode::Lines {
                                ribbons(&lines, size, pad)
                            } else {
                                vec![padded_union(lines.iter().map(|l| l.0), pad)]
                            };
                            for [x0, y0, x1, y1] in boxes {
                                let (w, h) = (x1 - x0, y1 - y0);
                                let mut shape = quad([x0, y0, w, h], premultiply(style.band), false);
                                shape.params = [w * 0.5, h * 0.5, radius.clamp(0.0, w.min(h) * 0.5), 0.0];
                                quads.push((Source::White, shape));
                                draws.push(Draw::Quad(quads.len() - 1));
                            }
                        }
                    }
                    let mut placed = self.text.placed(&layout, [left, top]);
                    if let Some((by, order, track)) = group.as_mut() {
                        by.assign(&layout, &mut placed, *order, &mut groups, &source, style.lyric.as_ref(), Some(track));
                    } else if let Some((by, order, _)) = style.stage_entry {
                        by.assign(&layout, &mut placed, order, &mut groups, &source, None, None);
                    }
                    // The outline is the glyph stroked outline_width px on each side, under the fill.
                    let outline = (style.outline_width > 0.0 && style.outline[3] > 0.0)
                        .then_some(style.outline_width);
                    if style.shadow[3] > 0.0 {
                        if shadows.is_empty() {
                            // shortcut: all shadows of a layer share one blurred pass, drawn under the first shadowed text; split per element if a slide ever puts other elements between shadowed texts
                            quads.push((
                                Source::Shadow,
                                quad([0.0, 0.0, width as f32, height as f32], [1.0; 4], false),
                            ));
                            draws.push(Draw::Shadow(quads.len() - 1));
                        }
                        let color = premultiply(style.shadow);
                        if let Some(w) = outline {
                            slug_instances(
                                &mut self.text,
                                &placed,
                                w,
                                color,
                                style.shadow_offset,
                                &mut shadows,
                            );
                        }
                        slug_instances(
                            &mut self.text,
                            &placed,
                            0.0,
                            color,
                            style.shadow_offset,
                            &mut shadows,
                        );
                        blur = blur.max(style.shadow_blur);
                    }
                    let first = slugs.len();
                    if let Some(w) = outline {
                        slug_instances(
                            &mut self.text,
                            &placed,
                            w,
                            premultiply(style.outline),
                            [0.0; 2],
                            &mut slugs,
                        );
                    }
                    slug_instances(
                        &mut self.text,
                        &placed,
                        0.0,
                        premultiply(style.fill),
                        [0.0; 2],
                        &mut slugs,
                    );
                    draws.push(Draw::Slug(first..slugs.len()));
                }
                Element::Image { media, rect } => {
                    quads.push((Source::Media(*media), quad(*rect, [1.0; 4], true)));
                    draws.push(Draw::Quad(quads.len() - 1));
                }
                Element::Watermark { media, rect, opacity } => {
                    quads.push((Source::Media(*media), quad(*rect, [*opacity; 4], true)));
                    draws.push(Draw::Quad(quads.len() - 1));
                }
                Element::RoundedRect { rect, color, radius } => {
                    let mut shape = quad(*rect, premultiply(*color), false);
                    shape.params = [rect[2] * 0.5, rect[3] * 0.5, *radius, 0.0];
                    quads.push((Source::White, shape));
                    draws.push(Draw::Quad(quads.len() - 1));
                }
                Element::Rect { rect, color } => {
                    quads.push((Source::White, quad(*rect, premultiply(*color), false)));
                    draws.push(Draw::Quad(quads.len() - 1));
                }
                Element::Layer {
                    slide: inner,
                    size,
                    rect,
                } => {
                    self.ensure_layer(inner, size[0], size[1]);
                    quads.push((
                        Source::Layer((inner.id, size[0], size[1])),
                        quad(*rect, [1.0; 4], false),
                    ));
                    draws.push(Draw::Quad(quads.len() - 1));
                }
            }
        }
        self.upload_slug();
        Drawing { groups, slugs, shadows, blur, quads, draws }
    }

    fn paint_layer(&mut self, encoder: &mut wgpu::CommandEncoder, view: &wgpu::TextureView,
        width: u32, height: u32, drawing: &Drawing, clear: bool) {
        let Drawing { slugs, shadows, blur, quads, draws, .. } = drawing;
        let globals = self.globals_for(width, height);
        let slug_buffer = (!slugs.is_empty()).then(|| self.instances(slugs));
        let quad_buffer = (!quads.is_empty())
            .then(|| self.instances(&quads.iter().map(|q| q.1).collect::<Vec<_>>()));
        let shadow = (!shadows.is_empty())
            .then(|| self.shadow_layer(encoder, &globals, shadows, *blur, width, height));
        {
            let mut pass = begin(encoder, view, clear);
            pass.set_bind_group(0, &globals, &[]);
            for draw in draws {
                match draw {
                    Draw::Quad(i) | Draw::Shadow(i) => {
                        let bind = match quads[*i].0 {
                            Source::Shadow => shadow.as_ref().expect("shadow layer"),
                            Source::Media(m) => match self.media.get(&m) {
                                Some(Media::Image { bind }) => bind,
                                _ => continue, // missing or unloaded: draw nothing, never a white box
                            },
                            Source::Layer(key) => match self.layers.get(&key) {
                                Some(layer) => &layer.bind,
                                None => continue, // evicted by a full cache meanwhile: leave the space empty
                            },
                            Source::White => &self.white,
                        };
                        pass.set_pipeline(&self.quad_over);
                        pass.set_bind_group(1, bind, &[]);
                        pass.set_vertex_buffer(0, quad_buffer.as_ref().expect("quads").slice(..));
                        pass.draw(0..4, *i as u32..*i as u32 + 1);
                    }
                    Draw::Slug(range) if !range.is_empty() => {
                        pass.set_pipeline(&self.slug_over);
                        pass.set_bind_group(
                            1,
                            &self.slug_gpu.as_ref().expect("slug buffers").bind,
                            &[],
                        );
                        pass.set_vertex_buffer(
                            0,
                            slug_buffer.as_ref().expect("slug glyphs").slice(..),
                        );
                        pass.draw(0..4, range.start as u32..range.end as u32);
                    }
                    Draw::Slug(_) => {}
                }
            }
        }
    }

    /// Renders `slide` into a cached layer of the given size (once per slide id and size).
    fn ensure_layer(&mut self, slide: &Slide, width: u32, height: u32) {
        let key = (slide.id, width, height);
        self.layer_tick += 1;
        let entry = slide.stage_entry();
        if let Some(layer) = self.layers.get_mut(&key) {
            layer.used = self.layer_tick;
            match (&layer.stage, entry) {
                (None, None) => return,
                (Some((g, o, drawing)), Some((group, order, progress))) if (*g, *o) == (group, order) => {
                    let frame = group.frame(drawing, progress, height, 0);
                    let view = layer._texture.create_view(&Default::default());
                    let mut encoder = self.device.create_command_encoder(&Default::default());
                    self.paint_layer(&mut encoder, &view, width, height, &frame, true);
                    self.queue.submit([encoder.finish()]);
                    return;
                }
                _ => { self.layers.remove(&key); }
            }
        }
        let drawing = self.prepare_layer(slide, width, height, None);
        let frame = entry.map(|(group, _, p)| group.frame(&drawing, p, height, 0));
        let texture = self.texture("layer", width, height, FORMAT, true);
        let view = texture.create_view(&Default::default());
        let mut encoder = self.device.create_command_encoder(&Default::default());
        self.paint_layer(&mut encoder, &view, width, height, frame.as_ref().unwrap_or(&drawing), true);
        self.queue.submit([encoder.finish()]);
        let bind = Self::tex_bind(&self.device, &self.tex_layout, &view, &view);
        self.make_layer_room(width, height);
        self.layers.insert(
            key,
            Layer {
                stage: entry.map(|(g, o, _)| (g, o, drawing)),
                bind,
                _texture: texture,
                used: self.layer_tick,
            },
        );
    }

    /// Ink boxes of the text lines of `slide` at an output size (x0, y0, x1, y1, text size).
    fn text_lines(&mut self, slide: &Slide, width: u32, height: u32) -> Vec<[f32; 5]> {
        let key = (slide.id, width, height);
        if let Some(lines) = self.lines.get(&key) {
            return lines.clone();
        }
        if self.lines.len() >= 4 * LAYER_CACHE {
            self.lines.clear();
        }
        if let Some(ready) = self.ready.slides.get(&slide.id) {
            let lines = ready.lines_at(width);
            self.lines.insert(key, lines.clone());
            return lines;
        }
        if cfg!(target_arch = "wasm32") { return Vec::new(); }
        let mut lines = Vec::new();
        for element in &slide.elements {
            if let Some((layout, origin)) = self.lay_out(element) {
                lines.extend(self.text.line_boxes(&layout, origin));
            }
        }
        self.lines.insert(key, lines.clone());
        lines
    }

    /// The block the text of `slide` fills as drawn, or None without text.
    pub fn text_block(&mut self, slide: &Slide) -> Option<TextBlock> {
        let mut found: Option<TextBlock> = None;
        let mut widest = 0.0;
        let mut spans: Vec<[f32; 2]> = Vec::new();
        for element in &slide.elements {
            let Element::Text { rect, align, .. } = element else { continue };
            let Some((layout, origin)) = self.lay_out(element) else { continue };
            let lines = self.text.line_ink(&layout, origin);
            let first = spans.len();
            spans.extend(lines.iter().map(|(line, base)| [base - 0.72 * line[4], base + 0.06 * line[4]]));
            let (Some([top, _]), Some([_, bottom])) = (spans.get(first).copied(), spans.last().copied()) else { continue };
            let size = lines.iter().map(|l| l.0[4]).fold(0.0, f32::max);
            let block = found.get_or_insert(TextBlock { top, bottom, ..Default::default() });
            (block.top, block.bottom, block.size) = (block.top.min(top), block.bottom.max(bottom), block.size.max(size));
            if rect[2] > widest {
                widest = rect[2];
                block.anchor = rect[0] + rect[2] * match align {
                    HAlign::Left | HAlign::Justify => 0.0,
                    HAlign::Center => 0.5,
                    HAlign::Right => 1.0,
                };
            }
        }
        spans.sort_by(|a, b| a[0].total_cmp(&b[0]));
        let (mut breaks, mut end) = (Vec::new(), f32::MAX);
        for [top, bottom] in spans {
            if top > end { breaks.push((end + top) / 2.0); }
            end = if end == f32::MAX { bottom } else { end.max(bottom) };
        }
        found.map(|block| TextBlock { breaks: breaks.into(), ..block })
    }

    /// The glass box of `slide` at an output size: round the lines of its text marked
    /// [`BandMode::Glass`], padded, and the corner radius (x0, y0, x1, y1, radius).
    fn glass_box(&mut self, slide: &Slide, width: u32, height: u32) -> Option<[f32; 5]> {
        let key = (slide.id, width, height);
        if let Some(b) = self.glass.get(&key) {
            return *b;
        }
        if self.glass.len() >= 4 * LAYER_CACHE {
            self.glass.clear();
        }
        if let Some(ready) = self.ready.slides.get(&slide.id) {
            let found = ready.glass_at(width);
            self.glass.insert(key, found);
            return found;
        }
        if cfg!(target_arch = "wasm32") { return None; }
        let mut found: Option<[f32; 5]> = None;
        for element in &slide.elements {
            let Element::Text { style, .. } = element else { continue };
            if style.band_mode != BandMode::Glass {
                continue;
            }
            let Some((layout, origin)) = self.lay_out(element) else { continue };
            let lines = self.text.line_boxes(&layout, origin);
            let Some(size) = lines.iter().map(|l| l[4]).reduce(f32::max) else { continue };
            let [px, py, radius] = style.band_shape.unwrap_or([-1.0, -1.0, 0.0]);
            let [dx, dy] = BandMode::Glass.padding();
            let [x0, y0, x1, y1] = padded_union(lines.into_iter(), [
                if px < 0.0 { dx * size } else { px },
                if py < 0.0 { dy * size } else { py },
            ]);
            found = Some(match found {
                Some(f) => [f[0].min(x0), f[1].min(y0), f[2].max(x1), f[3].max(y1), f[4].max(radius)],
                None => [x0, y0, x1, y1, radius],
            });
        }
        self.glass.insert(key, found);
        found
    }

    /// Fills `out`'s backdrop uniform for `b`; returns its kind and the rect it can touch, or None
    /// when neither slide has text.
    fn prepare_backdrop(
        &mut self,
        out: &mut Output,
        b: &TextBackdrop,
        rects: [[f32; 4]; 2],
    ) -> Option<(Backdrop, [f32; 4])> {
        if b.kind == Backdrop::Glass {
            return self.prepare_glass(out, b, rects);
        }
        let (w, h) = (out.width, out.height);
        let mut lines: Vec<([f32; 5], f32)> = Vec::new();
        for (slide, which) in [(b.current, 0.0), (b.previous, 1.0)] {
            if let Some(slide) = slide {
                let [x, y, width, _] = rects[which as usize];
                let k = width / w as f32;
                lines.extend(self.text_lines(slide, w, h).into_iter().map(|[a, b, c, d, size]| {
                    ([x + a * k, y + b * k, x + c * k, y + d * k, size * k], which)
                }));
            }
        }
        if b.progress >= 1.0 {
            lines.retain(|l| l.1 == 0.0); // the old text is gone: cheaper, and its lines cannot fill the uniform
        }
        lines.truncate(BACKDROP_LINES);
        if lines.is_empty() {
            return None;
        }
        if out.backdrop.is_none() {
            out.backdrop = Some(self.backdrop_targets(w, h));
        }
        let mut u = BackdropUniform::zeroed();
        // reach of the backdrop past a line's ink, as in backdrop.wgsl: padding (0.6 and 0.35 text
        // sizes) plus the fall-off down to the discarded 0.2 % (1.36 fall-offs of 1.5 or 2.2 sizes)
        let scrim = b.kind == Backdrop::Scrim;
        let (mut x0, mut y0, mut x1, mut y1) = (f32::MAX, f32::MAX, f32::MIN, f32::MIN);
        for (i, (l, which)) in lines.iter().enumerate() {
            // the scrim is a band across the frame at the lines' height; under a lower third it
            // runs on to the bottom edge, a broadcast gradient rather than a stripe
            let (lx0, lx1) = if scrim { (-1e5, 1e5) } else { (l[0], l[2]) };
            let ly1 = if scrim && l[1] > h as f32 / 2.0 {
                1e5
            } else {
                l[3]
            };
            u.lines[i] = [lx0, l[1], lx1, ly1];
            u.info[i] = [l[4], *which, 0.0, 0.0];
            let (rx, ry) = if scrim {
                (0.0, 3.4 * l[4])
            } else {
                (2.65 * l[4], 2.4 * l[4])
            };
            (x0, y0, x1, y1) = (
                x0.min(lx0 - rx),
                y0.min(l[1] - ry),
                x1.max(lx1 + rx),
                y1.max(ly1 + ry),
            );
        }
        let mode = if scrim { 1.0 } else { 0.0 };
        u.head = [lines.len() as f32, mode, b.progress.clamp(0.0, 1.0), 0.0];
        u.params = BACKDROP_PARAMS;
        if scrim {
            u.params[2] = b.color[3].clamp(0.0, 1.0);
            u.tint = [b.color[0], b.color[1], b.color[2], 0.0];
        }
        let t = out.backdrop.as_ref().expect("backdrop targets");
        self.queue.write_buffer(&t.lines, 0, bytemuck::bytes_of(&u));
        let (x0, y0) = (x0.max(0.0), y0.max(0.0));
        let (x1, y1) = (x1.min(w as f32), y1.min(h as f32));
        (x1 > x0 && y1 > y0).then_some((b.kind, [x0, y0, x1 - x0, y1 - y0]))
    }

    /// [`Self::prepare_backdrop`] for glass: the current and the previous slide's box.
    fn prepare_glass(
        &mut self,
        out: &mut Output,
        b: &TextBackdrop,
        rects: [[f32; 4]; 2],
    ) -> Option<(Backdrop, [f32; 4])> {
        let (w, h) = (out.width, out.height);
        let mut boxes = [None; 2];
        for (i, slide) in [b.current, b.previous].into_iter().enumerate() {
            if i == 1 && b.progress >= 1.0 {
                break;
            }
            let [x, y, width, _] = rects[i];
            let k = width / w as f32;
            boxes[i] = slide
                .and_then(|s| self.glass_box(s, w, h))
                .map(|[x0, y0, x1, y1, r]| [x + x0 * k, y + y0 * k, x + x1 * k, y + y1 * k, r * k]);
        }
        if boxes.iter().all(Option::is_none) {
            return None;
        }
        if out.backdrop.is_none() {
            out.backdrop = Some(self.backdrop_targets(w, h));
        }
        let mut u = BackdropUniform::zeroed();
        let (mut x0, mut y0, mut x1, mut y1) = (f32::MAX, f32::MAX, f32::MIN, f32::MIN);
        for (i, b) in boxes.iter().enumerate() {
            if let Some([a, c, d, e, r]) = *b {
                u.lines[i] = [a, c, d, e];
                u.info[i] = [r.clamp(0.0, (d - a).min(e - c) * 0.5), 1.0, 0.0, 0.0];
                (x0, y0, x1, y1) = (x0.min(a), y0.min(c), x1.max(d), y1.max(e));
            }
        }
        // the border: 0.07 % of the width, as the approved design, and never under a pixel
        u.head = [2.0, 2.0, b.progress.clamp(0.0, 1.0), (w as f32 * 0.0007).max(1.0)];
        u.params = [BACKDROP_PARAMS[0], GLASS_CEILING, 0.0, 0.0];
        u.tint = b.color.map(|c| c.clamp(0.0, 1.0));
        let t = out.backdrop.as_ref().expect("backdrop targets");
        self.queue.write_buffer(&t.lines, 0, bytemuck::bytes_of(&u));
        // a pixel more on each side for the edge's anti-aliasing
        let (x0, y0) = ((x0 - 1.0).max(0.0), (y0 - 1.0).max(0.0));
        let (x1, y1) = ((x1 + 1.0).min(w as f32), (y1 + 1.0).min(h as f32));
        (x1 > x0 && y1 > y0).then_some((Backdrop::Glass, [x0, y0, x1 - x0, y1 - y0]))
    }

    fn backdrop_targets(&mut self, width: u32, height: u32) -> BackdropTargets {
        let (w, h) = (
            (width / BACKDROP_SCALE).max(1),
            (height / BACKDROP_SCALE).max(1),
        );
        let small = [
            self.texture("backdrop", w, h, SHADOW_FORMAT, true),
            self.texture("backdrop blur", w, h, SHADOW_FORMAT, true),
        ];
        let views = small.each_ref().map(|t| t.create_view(&Default::default()));
        // about 22 px at 1080p, in small pixels; edges clamp so a frame border stays bright
        let sigma = height as f32 / 48.0 / BACKDROP_SCALE as f32;
        let blur = [(0, [1.0f32, 0.0]), (1, [0.0, 1.0])].map(|(src, dir)| {
            let params = self
                .device
                .create_buffer_init(&wgpu::util::BufferInitDescriptor {
                    label: Some("backdrop blur"),
                    contents: bytemuck::cast_slice(&[dir[0], dir[1], sigma, 1.0]),
                    usage: wgpu::BufferUsages::UNIFORM,
                });
            self.device.create_bind_group(&wgpu::BindGroupDescriptor {
                label: Some("backdrop blur"),
                layout: &self.blur_layout,
                entries: &[
                    wgpu::BindGroupEntry {
                        binding: 0,
                        resource: wgpu::BindingResource::TextureView(&views[src]),
                    },
                    wgpu::BindGroupEntry {
                        binding: 1,
                        resource: params.as_entire_binding(),
                    },
                ],
            })
        });
        let lines = self.device.create_buffer(&wgpu::BufferDescriptor {
            label: Some("backdrop lines"),
            size: size_of::<BackdropUniform>() as u64,
            usage: wgpu::BufferUsages::UNIFORM | wgpu::BufferUsages::COPY_DST,
            mapped_at_creation: false,
        });
        let lines_bind = self.device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: Some("backdrop lines"),
            layout: &self.backdrop_layout,
            entries: &[wgpu::BindGroupEntry {
                binding: 0,
                resource: lines.as_entire_binding(),
            }],
        });
        BackdropTargets {
            globals: self.globals_for(w, h),
            blurred: Self::tex_bind(&self.device, &self.tex_layout, &views[0], &views[0]),
            small,
            blur,
            lines,
            lines_bind,
        }
    }

    /// Lays out a text element: the layout and its top-left origin in the slide.
    fn lay_out(&mut self, element: &Element) -> Option<(parley::Layout<()>, [f32; 2])> {
        lay_out(&mut self.text, element)
    }

    /// A text element as rendering lays it out, for the pre-service check: the size it is drawn at,
    /// its lines, the ink bounds of its glyphs (from their outlines) and the element's own lines
    /// that the box width breaks in two or more.
    pub fn measure_text(&mut self, element: &Element) -> Option<TextMeasure> {
        let (layout, origin) = self.lay_out(element)?;
        let Element::Text {
            text,
            font,
            bold,
            italic,
            wrap,
            align,
            rect,
            max_size,
            ..
        } = element
        else {
            return None;
        };
        let placed = self.text.placed(&layout, origin);
        let size = placed.first().map_or(*max_size, |p| p.size);
        let mut ink: Option<kurbo::Rect> = None;
        for p in &placed {
            let Some(b) = self
                .text
                .outline(&p.font, p.id)
                .map(|o| kurbo::Shape::bounding_box(&o))
            else {
                continue;
            };
            if b.area() <= 0.0 {
                continue; // a space
            }
            let (s, x, y) = (p.size as f64, p.x as f64, p.y as f64);
            let r = kurbo::Rect::new(x + b.x0 * s, y - b.y1 * s, x + b.x1 * s, y - b.y0 * s);
            ink = Some(ink.map_or(r, |i| i.union(r)));
        }
        let spec = font_spec(font, *bold, *italic, *align);
        let wrapped = if *wrap {
            text.split('\n')
                .filter(|l| !l.trim().is_empty())
                .filter(|l| self.text.line_count(l, size, rect[2], &spec) > 1)
                .map(str::to_owned)
                .collect()
        } else {
            Vec::new()
        };
        Some(TextMeasure {
            size,
            lines: layout.len(),
            fits_box: text::fits_box(&layout, rect[2], rect[3]),
            ink: ink.map(|r| {
                [
                    r.x0 as f32,
                    r.y0 as f32,
                    r.width() as f32,
                    r.height() as f32,
                ]
            }),
            wrapped,
            font_found: self.text.has_family(font),
        })
    }

    /// Exact coverage (0..1 per pixel, row-major) of the fill of every text element of `slide`,
    /// from the same layout as rendering: the A/B reference for text quality.
    pub fn text_reference(&mut self, slide: &Slide, width: u32, height: u32) -> Vec<f32> {
        let mut image = vec![0.0f32; (width * height) as usize];
        for element in &slide.elements {
            let Some((layout, origin)) = self.lay_out(element) else {
                continue;
            };
            for p in self.text.placed(&layout, origin) {
                if let Some(path) = self.text.outline(&p.font, p.id) {
                    let px = kurbo::Affine::new([
                        p.size as f64,
                        0.0,
                        0.0,
                        -p.size as f64,
                        p.x as f64,
                        p.y as f64,
                    ]) * path;
                    reference::composite(&px, &mut image, width as usize, height as usize);
                }
            }
        }
        image
    }

    /// Bytes of Slug glyph data (curves and bands) on the GPU.
    pub fn text_data_bytes(&self) -> usize {
        self.text.slug.curves.len() * 16 + self.text.slug.bands.len() * 4
    }

    /// Text shadows: the shadowing glyphs in their shadow colour, offset, in a float layer blurred
    /// both ways (sigma = blur / 2, as CSS blur radii), returned ready to composite like an image.
    fn shadow_layer(
        &mut self,
        encoder: &mut wgpu::CommandEncoder,
        globals: &wgpu::BindGroup,
        shadows: &[SlugInstance],
        blur: f32,
        width: u32,
        height: u32,
    ) -> wgpu::BindGroup {
        let a = self.texture("shadow", width, height, SHADOW_FORMAT, true);
        let b = self.texture("shadow blur", width, height, SHADOW_FORMAT, true);
        let (va, vb) = (
            a.create_view(&Default::default()),
            b.create_view(&Default::default()),
        );
        let buffer = self.instances(shadows);
        {
            let mut pass = begin(encoder, &va, true);
            pass.set_pipeline(&self.slug_shadow);
            pass.set_bind_group(0, globals, &[]);
            pass.set_bind_group(1, &self.slug_gpu.as_ref().expect("slug buffers").bind, &[]);
            pass.set_vertex_buffer(0, buffer.slice(..));
            pass.draw(0..4, 0..shadows.len() as u32);
        }
        let sigma = (blur / 2.0).max(0.5);
        for (src, dst, dir) in [(&va, &vb, [1.0f32, 0.0]), (&vb, &va, [0.0, 1.0])] {
            let params = self
                .device
                .create_buffer_init(&wgpu::util::BufferInitDescriptor {
                    label: Some("blur"),
                    contents: bytemuck::cast_slice(&[dir[0], dir[1], sigma, 0.0]),
                    usage: wgpu::BufferUsages::UNIFORM,
                });
            let bind = self.device.create_bind_group(&wgpu::BindGroupDescriptor {
                label: Some("blur"),
                layout: &self.blur_layout,
                entries: &[
                    wgpu::BindGroupEntry {
                        binding: 0,
                        resource: wgpu::BindingResource::TextureView(src),
                    },
                    wgpu::BindGroupEntry {
                        binding: 1,
                        resource: params.as_entire_binding(),
                    },
                ],
            });
            let mut pass = begin(encoder, dst, true);
            pass.set_pipeline(&self.blur);
            pass.set_bind_group(0, &bind, &[]);
            pass.draw(0..3, 0..1);
        }
        Self::tex_bind(&self.device, &self.tex_layout, &va, &va)
    }

    /// Uploads the Slug curve and band data after glyphs were added, growing the buffers as needed.
    fn upload_slug(&mut self) {
        let store = &mut self.text.slug;
        if !store.dirty && self.slug_gpu.is_some() {
            return;
        }
        let curves: &[u8] = bytemuck::cast_slice(&store.curves);
        let bands: &[u8] = bytemuck::cast_slice(&store.bands);
        let fits = self.slug_gpu.as_ref().is_some_and(|g| {
            g.curves.size() >= curves.len() as u64 && g.bands.size() >= bands.len() as u64
        });
        if !fits {
            let buffer = |label, len: usize| {
                self.device.create_buffer(&wgpu::BufferDescriptor {
                    label: Some(label),
                    size: len.next_power_of_two().max(1 << 16) as u64,
                    usage: wgpu::BufferUsages::STORAGE | wgpu::BufferUsages::COPY_DST,
                    mapped_at_creation: false,
                })
            };
            let (c, b) = (
                buffer("slug curves", curves.len()),
                buffer("slug bands", bands.len()),
            );
            let bind = self.device.create_bind_group(&wgpu::BindGroupDescriptor {
                label: Some("slug"),
                layout: &self.slug_layout,
                entries: &[
                    wgpu::BindGroupEntry {
                        binding: 0,
                        resource: c.as_entire_binding(),
                    },
                    wgpu::BindGroupEntry {
                        binding: 1,
                        resource: b.as_entire_binding(),
                    },
                ],
            });
            self.slug_gpu = Some(SlugGpu {
                curves: c,
                bands: b,
                bind,
            });
        }
        let gpu = self.slug_gpu.as_ref().expect("slug buffers");
        self.queue.write_buffer(&gpu.curves, 0, curves);
        self.queue.write_buffer(&gpu.bands, 0, bands);
        store.dirty = false;
    }

    fn instances<T: Pod>(&self, data: &[T]) -> wgpu::Buffer {
        self.device
            .create_buffer_init(&wgpu::util::BufferInitDescriptor {
                label: Some("instances"),
                contents: bytemuck::cast_slice(data),
                usage: wgpu::BufferUsages::VERTEX,
            })
    }

    /// Fades both premultiplied color and alpha on one output, after its layers are drawn.
    pub fn fade_output(&mut self, out: &Output, opacity: f32) {
        if opacity >= 1.0 { return; }
        let view = out.target.create_view(&Default::default());
        let mut encoder = self.device.create_command_encoder(&Default::default());
        if opacity <= 0.0 {
            drop(begin(&mut encoder, &view, true));
        } else {
            let quad = quad([0.0, 0.0, out.width as f32, out.height as f32], [0.0, 0.0, 0.0, 1.0 - opacity], false);
            let buffer = self.instances(&[quad]);
            let globals = self.globals_for(out.width, out.height);
            let mut pass = begin(&mut encoder, &view, false);
            pass.set_bind_group(0, &globals, &[]);
            pass.set_bind_group(1, &self.white, &[]);
            pass.set_pipeline(&self.quad_fade);
            pass.set_vertex_buffer(0, buffer.slice(..));
            pass.draw(0..4, 0..1);
        }
        self.queue.submit([encoder.finish()]);
    }

    /// Composites `scene` into `out` and submits it.
    pub fn render(&mut self, out: &mut Output, scene: &Scene) {
        let draw = self.compose(out, scene);
        self.queue.submit([draw]);
    }

    /// Submit the screens for one tick together, before reading any of them
    /// for stage previews, presentation or network delivery.
    pub fn submit_outputs(&self, screens: Vec<wgpu::CommandBuffer>) {
        if !screens.is_empty() {
            self.queue.submit(screens);
        }
    }

    /// Record the final composite. Layer uploads still happen before the
    /// dependent draw. Each screen owns its target and backdrop textures.
    pub fn compose(&mut self, out: &mut Output, scene: &Scene) -> wgpu::CommandBuffer {
        let (w, h) = (out.width, out.height);
        let s = scene.slide;
        let full = [0.0, 0.0, w as f32, h as f32];
        // The incoming loop goes over the opaque outgoing one, under slide
        // media and the backdrop. Hold the available picture while priming.
        let (background_media, incoming) = match scene.background {
            Some(Fill::Media(id) | Fill::Living(id, _)) => (Some(id), None),
            Some(Fill::Blend(from, to, t, _)) => {
                let ready = |id| matches!(self.media.get(&id), Some(Media::Image { .. })) || self.video_ready(id) || self.made_ready(id);
                if from == to || !ready(to) {
                    (Some(from), None)
                } else if t >= 1.0 || !ready(from) {
                    (Some(to), None)
                } else if t > 0.0 {
                    (Some(from), Some((to, full, t)))
                } else {
                    (Some(from), None)
                }
            }
            _ => (None, None),
        };
        // videos drawn now start playing from their first frame on the next update()
        for id in scene
            .slide_media
            .iter()
            .chain(incoming.iter())
            .map(|m| m.0)
            .chain(background_media)
        {
            if let Some(Media::Video(v)) = self.media.get_mut(&id) {
                v.shown = Some(self.time);
            }
        }
        let message = scene.message.map(|m| m.id);
        if let Some(previous) = out.last_message && Some(previous) != message {
            // A countdown changes every second. Retire the obsolete layer now
            // instead of evicting useful preloaded slides from the GPU cache.
            self.layers.remove(&(previous, w, h));
        }
        out.last_message = message;
        for slide in [s.current, s.previous, scene.props, scene.message]
            .into_iter()
            .flatten()
            .chain(scene.column.iter().map(|v| &v.slide))
        {
            self.ensure_layer(slide, w, h);
        }
        // Keep the outgoing lyric exactly where it was at the take, even mid-motion.
        let mut current_rect = full;
        let mut previous_rect = full;
        if let (Transition::Drift { scale, dy }, Some(slide)) = (s.transition, s.current) {
            current_rect = reveal::motion_rect(&self.text_lines(slide, w, h), w, h, scale, dy);
            out.drift = Some((slide.id, current_rect));
        } else if let Some((id, rect)) = out.drift && s.progress < 1. && s.previous.is_some_and(|sl| sl.id == id) {
            previous_rect = rect;
        } else {
            out.drift = None;
        }
        let backdrop = scene.backdrop.and_then(|b| self.prepare_backdrop(out, &b, [current_rect, previous_rect]));
        let small_globals = out.backdrop.as_ref().map(|t| t.globals.clone());
        let globals = self.globals_for(w, h);
        let mut encoder = self.device.create_command_encoder(&Default::default());
        if let Some(t) = &self.timing {
            encoder.write_timestamp(&t.set, 0);
        }
        // Backgrounds made of layers become a picture of this output first.
        let made: Vec<_> = background_media.into_iter().chain(incoming.iter().map(|m| m.0))
            .filter(|id| matches!(self.media.get(id), Some(Media::Made(_)))).collect();
        background::Stage::keep(&mut out.made, &made);
        let made: HashMap<MediaId, wgpu::BindGroup> = if made.is_empty() { HashMap::new() } else {
            let parts = if let Some(Fill::Living(_, parts) | Fill::Blend(.., parts)) = scene.background { parts } else { [0.; 2] };
            let mut lyrics: Vec<_> = s.current.map(|slide| (slide, current_rect)).into_iter().collect();
            lyrics.extend(scene.column.iter().filter(|v| v.opacity[0].max(v.opacity[1]) > 0.5).map(|v| (&v.slide, v.rect)));
            let words = self.words_box(&lyrics, w, h);
            made.into_iter().filter_map(|id| Some((id, self.draw_made(&mut encoder, out, id, parts, words)?))).collect()
        };
        let p = s.progress.clamp(0.0, 1.0);
        let mut old_alpha = reveal::outgoing(p);
        let mut new_alpha = reveal::incoming(p);
        if let (Transition::Reveal(group, order), Some(slide)) = (s.transition, s.current) && p < 1.0 {
            let key = (slide.id, s.previous.map(|s| s.id), group, order);
            if out.reveal.as_ref().is_none_or(|r| r.key != key) {
                out.reveal = Some(reveal::Prepared::new(self, slide, s.previous, group, order, w, h));
            }
            let take = out.reveal.as_ref().unwrap();
            let (view, _) = out.mix(self);
            let mut frame = group.frame(&take.current, p, h, take.continuity);
            let mut clear = true;
            if take.previous.is_some() && p > 0. {
                old_alpha = 0.;
                if let Some(old) = take.outgoing(p) {
                    self.paint_layer(&mut encoder, view, w, h, &old, true);
                    clear = false;
                }
                reveal::fade_quads(&mut frame, new_alpha);
                new_alpha = 1.;
            } else if take.continuity == 4 {
                let shift = 1. - old_alpha;
                for axis in 0..2 {
                    previous_rect[axis] += previous_rect[axis + 2] * 0.045 * shift;
                    previous_rect[axis + 2] *= 1. - 0.09 * shift;
                }
            } else if take.continuity == 6 {
                let shift = 1. - old_alpha;
                previous_rect[1] -= h as f32 * 0.045 * shift;
            }
            self.paint_layer(&mut encoder, view, w, h, &frame, clear);
        } else {
            out.reveal = None;
        }
        let layer = |slide: Option<&Slide>| {
            slide
                .and_then(|sl| self.layers.get(&(sl.id, w, h)))
                .map(|l| &l.bind)
        };
        let current = if out.reveal.is_some() { Some(&out.mix(self).1) } else { layer(s.current) };
        let previous = layer(s.previous);
        // also from or to nothing: a slide after a clear comes in, a cleared slide goes out
        let in_transition = p < 1.0 && (previous.is_some() || current.is_some());

        // Instances, one per quad drawn this frame, in draw order.
        let mut list: Vec<QuadInstance> = Vec::new();
        let mut push = |q: QuadInstance| {
            list.push(q);
            list.len() as u32 - 1
        };
        let video_pipeline = |rgba: bool| {
            if rgba {
                &self.quad_over
            } else {
                &self.nv12_over
            }
        };
        let background = if let Some(Fill::Color(c)) = scene.background {
            Some((
                Some(&self.white),
                &self.quad_over,
                push(quad(full, premultiply(c), false)),
            ))
        } else {
            background_media.map(|id| match self.media.get(&id) {
                Some(Media::Image { bind }) => {
                    (Some(bind), &self.quad_over, push(quad(full, [1.0; 4], true)))
                }
                Some(Media::Video(v)) => {
                    let rgba = v.source.has_alpha;
                    let mut q = quad(full, [1.0; 4], rgba);
                    if !rgba {
                        q.params = v.params;
                    }
                    q.params[3] = f32::from(v.source.rotation);
                    (v.bind.as_ref(), video_pipeline(rgba), push(q))
                }
                Some(Media::Made(_)) => (made.get(&id), &self.quad_over, push(quad(full, [1.0; 4], false))),
                None => {
                    (None, &self.quad_over, push(quad(full, [0.0; 4], false)))
                }
            })
        };
        let media_draws: Vec<(&wgpu::BindGroup, &wgpu::RenderPipeline, u32)> = incoming
            .iter()
            .chain(scene.slide_media)
            .filter_map(|&(id, rect, opacity)| match self.media.get(&id) {
                Some(Media::Video(v)) => {
                    let rgba = v.source.has_alpha;
                    let mut q = quad(rect, [opacity; 4], rgba);
                    if !rgba {
                        q.params = v.params;
                    }
                    q.params[3] = f32::from(v.source.rotation);
                    Some((v.bind.as_ref()?, video_pipeline(rgba), push(q)))
                }
                Some(Media::Image { bind }) => {
                    Some((bind, &self.quad_over, push(quad(rect, [opacity; 4], true))))
                }
                Some(Media::Made(_)) => Some((made.get(&id)?, &self.quad_over, push(quad(rect, [opacity; 4], false)))),
                _ => None,
            })
            .collect();
        // the backdrop's quad, and for Soften the small copy of the background under it
        let backdrop_draws = backdrop.map(|(kind, rect)| {
            let mut q = quad(rect, [1.0; 4], false);
            q.uv = [
                rect[0] / w as f32,
                rect[1] / h as f32,
                (rect[0] + rect[2]) / w as f32,
                (rect[1] + rect[3]) / h as f32,
            ];
            let (sw, sh) = ((w / BACKDROP_SCALE).max(1), (h / BACKDROP_SCALE).max(1));
            let small = matches!(kind, Backdrop::Soften | Backdrop::Glass)
                .then(|| push(quad([0.0, 0.0, sw as f32, sh as f32], [1.0; 4], false)));
            (small, push(q))
        });
        let dissolve = in_transition && s.transition == Transition::Dissolve;
        let mix_draws = dissolve.then(|| {
            (
                push(quad(previous_rect, [1.0 - p; 4], false)),
                push(quad(full, [p; 4], false)),
                push(quad(full, [1.0; 4], false)),
            )
        });
        let (fw, fh) = (w as f32, h as f32);
        let ease = p * p * (3.0 - 2.0 * p); // movements start and end gently
        let mut warps: Vec<WarpInstance> = Vec::new();
        let mut slide_draws: Vec<SlideDraw> = if dissolve {
            Vec::new()
        } else if in_transition {
            // no annotation on b: one inferred lifetime, the layers', instead of a higher-ranked one
            let mut whole = |b, alpha: f32| {
                Option::map(b, |b| {
                    SlideDraw::Quad(b, push(quad(full, [alpha; 4], false)))
                })
            };
            match s.transition {
                Transition::Fade if p < 0.5 => whole(previous, 1.0 - 2.0 * p).into_iter().collect(),
                Transition::Fade => whole(current, 2.0 * p - 1.0).into_iter().collect(),
                Transition::FadeThrough(c) => {
                    let (slide, k) = if p < 0.5 {
                        (previous, 2.0 * p)
                    } else {
                        (current, 2.0 * (1.0 - p))
                    };
                    let mut d: Vec<SlideDraw> = whole(slide, 1.0).into_iter().collect();
                    d.push(SlideDraw::Quad(
                        &self.white,
                        push(quad(full, premultiply([c[0], c[1], c[2], c[3] * k]), false)),
                    ));
                    d
                }
                Transition::Wipe(dir) => {
                    let clip = match dir {
                        Direction::Left => [0.0, 0.0, p * fw, fh],
                        Direction::Right => [fw - p * fw, 0.0, p * fw, fh],
                        Direction::Top => [0.0, 0.0, fw, p * fh],
                        Direction::Bottom => [0.0, fh - p * fh, fw, p * fh],
                    };
                    let mut d: Vec<SlideDraw> = whole(previous, 1.0).into_iter().collect();
                    d.extend(
                        current
                            .map(|b| SlideDraw::Clip(b, push(quad(full, [1.0; 4], false)), clip)),
                    );
                    d
                }
                Transition::Push(dir) | Transition::Pull(dir) | Transition::FlyIn(dir) => {
                    let (sx, sy) = match dir {
                        Direction::Left => (-fw, 0.0),
                        Direction::Right => (fw, 0.0),
                        Direction::Top => (0.0, -fh),
                        Direction::Bottom => (0.0, fh),
                    };
                    let rect = [(sx * (1.0 - ease)).round(), (sy * (1.0 - ease)).round(), fw, fh];
                    let departing = [rect[0] - sx, rect[1] - sy, fw, fh];
                    let (back, front) = match s.transition {
                        Transition::Push(_) => ((previous, departing), (current, rect)),
                        Transition::Pull(_) => ((current, full), (previous, departing)),
                        _ => ((previous, full), (current, rect)),
                    };
                    let mut d = Vec::with_capacity(2);
                    for (page, area) in [back, front] {
                        if let Some(b) = page {
                            d.push(SlideDraw::Quad(b, push(quad(area, [1.0; 4], false))));
                        }
                    }
                    d
                }
                Transition::Iris | Transition::Pattern { .. } => {
                    let mut q = quad(full, [1.0; 4], false);
                    if let Transition::Pattern { mask, inward, spokes, rect } = s.transition {
                        q.color = rect;
                        q.params = [mask as u8 as f32, p, if inward { -1. } else { spokes as f32 }, 0.];
                    } else {
                        q.params[1] = ease * (fw * fw + fh * fh).sqrt() / 2.0 + 1.0;
                    }
                    let mut d: Vec<SlideDraw> = whole(previous, 1.0).into_iter().collect();
                    d.extend(current.map(|b| SlideDraw::Mask(b, push(q))));
                    d
                }
                Transition::Cube(dir) => cube(dir, ease, fw, fh, previous, current, &mut warps),
                Transition::Door => {
                    let mut d: Vec<SlideDraw> = whole(current, 1.0).into_iter().collect();
                    d.extend(door(ease, fw, fh, previous, &mut warps));
                    d
                }
                Transition::Reveal(..) => {
                    let mut d: Vec<_> = previous.map(|b| SlideDraw::Quad(b, push(quad(
                        previous_rect, [old_alpha; 4], false,
                    )))).into_iter().collect();
                    d.extend(current.map(|b| SlideDraw::Quad(b, push(quad(full, [new_alpha; 4], false)))));
                    d
                }
                Transition::Enter(rise) => {
                    // the old text leaves in the first 35 %, the new one arrives from 30 % on: one
                    // text at a time, so two blocks of lyrics never show through each other
                    let t = ((p - 0.3) / 0.7).clamp(0.0, 1.0);
                    let land = 1.0 - (1.0 - t).powi(3); // cubic ease-out: fast start, gentle landing
                    let mut d: Vec<SlideDraw> = previous.map(|b| SlideDraw::Quad(b, push(quad(
                        previous_rect, [s.transition.outgoing_opacity(p); 4], false,
                    )))).into_iter().collect();
                    d.extend(current.map(|b| {
                        let rect = [0.0, rise * (1.0 - land), fw, fh];
                        SlideDraw::Quad(b, push(quad(rect, [reveal::smooth(t); 4], false)))
                    }));
                    d
                }
                Transition::Cut | Transition::Dissolve | Transition::Drift { .. } => whole(current, 1.0).into_iter().collect(),
            }
        } else {
            current
                .map(|b| SlideDraw::Quad(b, push(quad(current_rect, [1.0; 4], false))))
                .into_iter()
                .collect()
        };
        slide_draws.extend(scene.column.iter().filter_map(|v| {
            let q = QuadInstance {
                rect: v.rect,
                uv: [v.beyond[0], v.beyond[1], 0.0, 0.0],
                color: [v.rows[0], v.rows[1], v.opacity[0], v.opacity[1]],
                params: [v.window[0], v.window[1], v.feather, 0.0],
            };
            layer(Some(&v.slide)).map(|b| SlideDraw::Verse(b, push(q)))
        }));
        let warp_buffer = (!warps.is_empty()).then(|| self.instances(&warps));
        let overlays: Vec<(&wgpu::BindGroup, u32)> = [layer(scene.props), layer(scene.message)]
            .into_iter()
            .flatten()
            .map(|b| (b, push(quad(full, [1.0; 4], false))))
            .collect();
        let buffer = (!list.is_empty()).then(|| self.instances(&list));

        if let (Some((prev_i, cur_i, _)), Some(buffer)) = (mix_draws, &buffer) {
            // Cross-dissolve: add the two slides, weighted, into the mix target first.
            let mut pass = begin(&mut encoder, &out.mix(self).0, true);
            pass.set_bind_group(0, &globals, &[]);
            pass.set_pipeline(&self.quad_add);
            pass.set_vertex_buffer(0, buffer.slice(..));
            for (bind, i) in [(previous, prev_i), (current, cur_i)] {
                if let Some(bind) = bind {
                    pass.set_bind_group(1, bind, &[]);
                    pass.draw(0..4, i..i + 1);
                }
            }
        }
        {
            let view = out.target.create_view(&Default::default());
            let mut pass = begin(&mut encoder, &view, true);
            pass.set_bind_group(0, &globals, &[]);
            if let Some(buffer) = &buffer {
                pass.set_vertex_buffer(0, buffer.slice(..));
            }
            if let Some((Some(bind), pipeline, i)) = background {
                pass.set_pipeline(pipeline);
                pass.set_bind_group(1, bind, &[]);
                pass.draw(0..4, i..i + 1);
            }
            for &(bind, pipeline, i) in &media_draws {
                pass.set_pipeline(pipeline);
                pass.set_bind_group(1, bind, &[]);
                pass.draw(0..4, i..i + 1);
            }
            if let (Some((small, i)), Some(t), Some(buffer)) =
                (backdrop_draws, out.backdrop.as_ref(), &buffer)
            {
                if let (Some(small), Some(small_globals)) = (small, &small_globals) {
                    // Soften and glass: the background so far, at an eighth of the size, blurred across and down
                    drop(pass);
                    let views = t
                        .small
                        .each_ref()
                        .map(|x| x.create_view(&Default::default()));
                    {
                        let mut p = begin(&mut encoder, &views[0], true);
                        p.set_pipeline(&self.quad_float);
                        p.set_bind_group(0, small_globals, &[]);
                        p.set_bind_group(1, &out.target_bind, &[]);
                        p.set_vertex_buffer(0, buffer.slice(..));
                        p.draw(0..4, small..small + 1);
                    }
                    for (bind, dst) in t.blur.iter().zip([&views[1], &views[0]]) {
                        let mut p = begin(&mut encoder, dst, true);
                        p.set_pipeline(&self.blur);
                        p.set_bind_group(0, bind, &[]);
                        p.draw(0..3, 0..1);
                    }
                    pass = begin(&mut encoder, &view, false);
                    pass.set_bind_group(0, &globals, &[]);
                    pass.set_vertex_buffer(0, buffer.slice(..));
                }
                pass.set_pipeline(&self.backdrop_over);
                pass.set_bind_group(1, &t.blurred, &[]);
                pass.set_bind_group(2, &t.lines_bind, &[]);
                pass.draw(0..4, i..i + 1);
            }
            pass.set_pipeline(&self.quad_over);
            if let Some((_, _, i)) = mix_draws {
                pass.set_bind_group(1, &out.mix(self).1, &[]);
                pass.draw(0..4, i..i + 1);
            }
            for draw in slide_draws {
                let (bind, i) = match draw {
                    SlideDraw::Quad(b, i) => {
                        pass.set_pipeline(&self.quad_over);
                        (b, i)
                    }
                    SlideDraw::Clip(b, i, [x, y, cw, ch]) => {
                        let (x0, y0) = (x.round().max(0.0) as u32, y.round().max(0.0) as u32);
                        let (x1, y1) = (
                            ((x + cw).round() as u32).min(w),
                            ((y + ch).round() as u32).min(h),
                        );
                        if x1 <= x0 || y1 <= y0 {
                            continue;
                        }
                        pass.set_scissor_rect(x0, y0, x1 - x0, y1 - y0);
                        pass.set_pipeline(&self.quad_over);
                        (b, i)
                    }
                    SlideDraw::Mask(b, i) => {
                        pass.set_pipeline(&self.mask_over);
                        (b, i)
                    }
                    SlideDraw::Verse(b, i) => {
                        pass.set_pipeline(&self.verse_over);
                        (b, i)
                    }
                    SlideDraw::Warp(b, i) => {
                        pass.set_pipeline(&self.warp_over);
                        pass.set_vertex_buffer(0, warp_buffer.as_ref().expect("warps").slice(..));
                        pass.set_bind_group(1, b, &[]);
                        pass.draw(0..4, i..i + 1);
                        if let Some(buffer) = &buffer {
                            pass.set_vertex_buffer(0, buffer.slice(..));
                        }
                        continue;
                    }
                };
                pass.set_bind_group(1, bind, &[]);
                pass.draw(0..4, i..i + 1);
                pass.set_scissor_rect(0, 0, w, h);
            }
            pass.set_pipeline(&self.quad_over);
            for (bind, i) in overlays {
                pass.set_bind_group(1, bind, &[]);
                pass.draw(0..4, i..i + 1);
            }
        }
        if let Some(t) = &self.timing {
            encoder.write_timestamp(&t.set, 1);
            encoder.resolve_query_set(&t.set, 0..2, &t.resolve, 0);
            encoder.copy_buffer_to_buffer(&t.resolve, 0, &t.read, 0, 16);
        }
        encoder.finish()
    }

    /// The last frame of `out` as an NDI frame: UYVY (BT.709 limited range) followed, with `alpha`,
    /// by a full-resolution alpha plane (FourCC UYVA). Converted on the GPU, so only 2-3 bytes per
    /// pixel cross the bus. `premultiplied` multiplies colour by alpha in gamma space, ProPresenter's
    /// "premultiplied" NDI mode; otherwise colour is straight. Width must be a multiple of 4.
    /// An empty frame means the GPU could not return this picture.
    pub fn read_ndi(&mut self, out: &mut Output, premultiplied: bool, alpha: bool) -> Vec<u8> {
        self.read_ndi_batch(&mut [(out, premultiplied, alpha)], &[], |_, _| {})
            .pop()
            .expect("one frame")
    }

    /// Copy into one of three reusable GPU textures. A busy encoder cannot
    /// hold up rendering, or read a texture being overwritten by the next cue.
    pub fn network_texture(&self, out: &Output, pool: &mut Vec<std::sync::Arc<NetworkTexture>>)
        -> Option<std::sync::Arc<NetworkTexture>> {
        let size = out.target.size();
        pool.retain(|frame| frame.texture.size() == size);
        let slot = if let Some(frame) = pool.iter().find(|frame| std::sync::Arc::strong_count(frame) == 1) {
            std::sync::Arc::clone(frame)
        } else if pool.len() < 3 {
            let frame = std::sync::Arc::new(NetworkTexture {
                texture: self.device.create_texture(&wgpu::TextureDescriptor {
                    label: Some("OMT snapshot"),
                    size, mip_level_count: 1, sample_count: 1, dimension: wgpu::TextureDimension::D2,
                    format: wgpu::TextureFormat::Rgba8Unorm,
                    usage: wgpu::TextureUsages::TEXTURE_BINDING | wgpu::TextureUsages::COPY_DST,
                    texture_binding_view_dimension: None, view_formats: &[],
                }),
                device: self.device.clone(), queue: self.queue.clone(),
            });
            pool.push(std::sync::Arc::clone(&frame));
            frame
        } else {
            return None;
        };
        let mut encoder = self.device.create_command_encoder(&Default::default());
        encoder.copy_texture_to_texture(out.target.as_image_copy(), slot.texture.as_image_copy(), size);
        self.queue.submit([encoder.finish()]);
        Some(slot)
    }

    /// read_ndi for several outputs with one submit and one wait, so the GPU round trips of the
    /// screens overlap instead of adding up. The RGBA frames of `previews` come back in the same
    /// wait: `preview(i, rows)` gets each one's mapped rows, `padded_row(width)` bytes apart.
    /// An empty frame or empty preview rows indicate a failed copy for that output.
    pub fn read_ndi_batch(
        &mut self,
        outs: &mut [(&mut Output, bool, bool)],
        previews: &[&Output],
        preview: impl FnMut(usize, &[u8]),
    ) -> Vec<Vec<u8>> {
        let mut frames = vec![Vec::new(); outs.len()];
        self.read_ndi_into(outs, &mut frames, previews, preview);
        frames
    }

    /// Reuse the storage of completed frames. The sender may still be using
    /// a previous frame, so ownership of each buffer stays with the caller.
    /// A failed copy gives an empty frame or empty preview rows. Retry only that output.
    pub fn read_ndi_into(
        &mut self,
        outs: &mut [(&mut Output, bool, bool)],
        frames: &mut [Vec<u8>],
        previews: &[&Output],
        mut preview: impl FnMut(usize, &[u8]),
    ) {
        assert_eq!(outs.len(), frames.len());
        if outs.is_empty() && previews.is_empty() {
            return;
        }
        for (out, premultiplied, alpha) in outs.iter_mut() {
            self.ndi_prepare(out, *premultiplied, *alpha);
        }
        let mut encoder = self.device.create_command_encoder(&Default::default());
        for (out, _, alpha) in outs.iter() {
            let conv = out.ndi.as_ref().expect("ndi conversion");
            let (uyvy_len, alpha_len) = ndi_sizes(out);
            encoder.clear_buffer(&conv.translucent, 0, None);
            {
                let mut pass = encoder.begin_compute_pass(&Default::default());
                pass.set_pipeline(&self.ndi_pipeline);
                pass.set_bind_group(0, &conv.bind, &[]);
                pass.dispatch_workgroups((out.width / 4 * out.height).div_ceil(64), 1, 1);
            }
            encoder.copy_buffer_to_buffer(&conv.uyvy, 0, &conv.staging, 0, uyvy_len);
            if *alpha {
                encoder.copy_buffer_to_buffer(&conv.alpha, 0, &conv.staging, uyvy_len, alpha_len);
                let flag_at = uyvy_len + alpha_len;
                encoder.copy_buffer_to_buffer(&conv.translucent, 0, &conv.staging, flag_at, 4);
            }
        }
        for p in previews {
            copy_to_readback(&mut encoder, p, p.readback(&self.device));
        }
        self.queue.submit([encoder.finish()]);
        // After the wait, get_mapped_range reports the result for each copy.
        // A driver can refuse one mapping while the others are still usable.
        for p in previews {
            p.readback(&self.device)
                .slice(..)
                .map_async(wgpu::MapMode::Read, drop);
        }
        for (out, _, alpha) in outs.iter() {
            out.ndi
                .as_ref()
                .expect("ndi conversion")
                .staging
                .slice(..ndi_mapped(out, *alpha))
                .map_async(wgpu::MapMode::Read, drop);
        }
        self.wait();
        for (i, p) in previews.iter().enumerate() {
            let slice = p.readback(&self.device).slice(..);
            if read_mapped(slice, |rows| preview(i, rows)).is_none() {
                preview(i, &[]);
            }
        }
        for ((out, _, alpha), frame) in outs.iter().zip(frames) {
            let (uyvy_len, alpha_len) = ndi_sizes(out);
            let staging = &out.ndi.as_ref().expect("ndi conversion").staging;
            frame.clear();
            read_mapped(staging.slice(..ndi_mapped(out, *alpha)), |mapped| {
                let len = (uyvy_len + if *alpha { alpha_len } else { 0 }) as usize;
                let opaque = *alpha && mapped[len..len + 4] == [0; 4];
                let size = if opaque && self.ndi_opaque_uyvy { uyvy_len as usize } else { len };
                frame.extend_from_slice(&mapped[..size]);
            });
        }
    }

    fn ndi_prepare(&self, out: &mut Output, premultiplied: bool, alpha: bool) {
        if out.ndi.as_ref().map(|c| c.key) == Some((premultiplied, alpha)) {
            return;
        }
        let (w, h) = (out.width, out.height);
        let (uyvy_len, alpha_len) = ndi_sizes(out);
        let buffer = |label, size, usage| {
            self.device.create_buffer(&wgpu::BufferDescriptor {
                label: Some(label),
                size,
                usage,
                mapped_at_creation: false,
            })
        };
        let gpu = wgpu::BufferUsages::STORAGE | wgpu::BufferUsages::COPY_SRC;
        let uyvy = buffer("ndi uyvy", uyvy_len, gpu);
        let alpha_buf = buffer("ndi alpha", alpha_len, gpu);
        let staging = buffer(
            "ndi staging",
            uyvy_len + alpha_len + 4, // and the translucent flag
            wgpu::BufferUsages::MAP_READ | wgpu::BufferUsages::COPY_DST,
        );
        let translucent = buffer(
            "ndi translucent",
            4,
            wgpu::BufferUsages::STORAGE
                | wgpu::BufferUsages::COPY_SRC
                | wgpu::BufferUsages::COPY_DST,
        );
        let params = self
            .device
            .create_buffer_init(&wgpu::util::BufferInitDescriptor {
                label: Some("ndi params"),
                contents: bytemuck::cast_slice(&[w, h, premultiplied as u32, alpha as u32]),
                usage: wgpu::BufferUsages::UNIFORM,
            });
        let view = out.target.create_view(&Default::default());
        let bind = self.device.create_bind_group(&wgpu::BindGroupDescriptor {
            label: Some("ndi"),
            layout: &self.ndi_layout,
            entries: &[
                wgpu::BindGroupEntry {
                    binding: 0,
                    resource: wgpu::BindingResource::TextureView(&view),
                },
                wgpu::BindGroupEntry {
                    binding: 1,
                    resource: uyvy.as_entire_binding(),
                },
                wgpu::BindGroupEntry {
                    binding: 2,
                    resource: alpha_buf.as_entire_binding(),
                },
                wgpu::BindGroupEntry {
                    binding: 3,
                    resource: params.as_entire_binding(),
                },
                wgpu::BindGroupEntry {
                    binding: 4,
                    resource: translucent.as_entire_binding(),
                },
            ],
        });
        out.ndi = Some(NdiConversion {
            key: (premultiplied, alpha),
            uyvy,
            alpha: alpha_buf,
            staging,
            bind,
            translucent,
        });
    }

    /// Copies an output as it is now and hands the copy to `done`, from [`Renderer::poll`] or a later
    /// submission. False while the copy before it is still in use.
    pub fn keep(&self, out: &Output, done: impl FnOnce(Kept) + Send + 'static) -> bool {
        use std::sync::atomic::Ordering;
        let kept = out.kept.get_or_init(|| std::sync::Arc::new(KeepBuffer {
            buffer: self.device.create_buffer(&wgpu::BufferDescriptor {
                label: Some("last picture"),
                size: u64::from(padded_row(out.width)) * u64::from(out.height),
                usage: wgpu::BufferUsages::COPY_DST | wgpu::BufferUsages::MAP_READ,
                mapped_at_creation: false,
            }),
            busy: Default::default(),
        }));
        if kept.busy.swap(true, Ordering::Acquire) { return false; }
        let mut encoder = self.device.create_command_encoder(&Default::default());
        copy_to_readback(&mut encoder, out, &kept.buffer);
        self.queue.submit([encoder.finish()]);
        let (slot, width, height) = (kept.clone(), out.width, out.height);
        kept.buffer.slice(..).map_async(wgpu::MapMode::Read, move |mapped| {
            done(Kept { slot, width, height, mapped: mapped.is_ok() });
        });
        true
    }

    /// Lets finished copies reach their readers, without waiting.
    pub fn poll(&self) {
        let _ = self.device.poll(wgpu::PollType::Poll);
    }

    /// Calls `f` once the GPU has finished everything submitted so far.
    #[cfg(target_arch = "wasm32")]
    pub fn when_done(&self, f: impl FnOnce() + Send + 'static) {
        self.queue.on_submitted_work_done(f);
    }

    /// Blocks until the GPU has finished everything submitted so far.
    pub fn wait(&self) {
        self.device
            .poll(wgpu::PollType::wait_indefinitely())
            .expect("GPU poll");
    }

    /// For checks that require a picture. The booth uses [`Self::try_read_rgba`].
    pub fn read_rgba(&self, out: &Output, mode: AlphaMode) -> Vec<u8> {
        self.try_read_rgba(out, mode).expect("GPU readback")
    }

    /// Copies the last frame of `out` back as RGBA8 in the requested alpha mode, row by row.
    pub fn try_read_rgba(&self, out: &Output, mode: AlphaMode) -> Result<Vec<u8>, &'static str> {
        let (w, h) = (out.width, out.height);
        let buffer = out.readback(&self.device);
        let mut encoder = self.device.create_command_encoder(&Default::default());
        copy_to_readback(&mut encoder, out, buffer);
        self.queue.submit([encoder.finish()]);
        let slice = buffer.slice(..);
        slice.map_async(wgpu::MapMode::Read, drop);
        self.wait();
        let mut px = read_mapped(slice, |data| {
            let mut px = Vec::with_capacity((w * h * 4) as usize);
            for row in data.chunks(padded_row(w) as usize) {
                px.extend_from_slice(&row[..(w * 4) as usize]);
            }
            px
        }).ok_or("The output frame is unavailable.")?;
        for p in px.chunks_mut(4) {
            match mode {
                AlphaMode::Premultiplied => {}
                AlphaMode::Opaque => p[3] = 255,
                AlphaMode::Straight => {
                    // shortcut: unpremultiplies sRGB-encoded values on the CPU; exact enough at 8 bits, move to the GPU with the UYVA path
                    let a = p[3] as f32 / 255.0;
                    if a > 0.0 && a < 1.0 {
                        for c in &mut p[..3] {
                            *c = (*c as f32 / a).round().min(255.0) as u8;
                        }
                    }
                }
            }
        }
        Ok(px)
    }
}

fn font_spec(family: &str, bold: bool, italic: bool, align: HAlign) -> text::FontSpec<'_> {
    text::FontSpec {
        family,
        bold,
        italic,
        align: match align {
            HAlign::Left => parley::Alignment::Left,
            HAlign::Center => parley::Alignment::Center,
            HAlign::Right => parley::Alignment::Right,
            HAlign::Justify => parley::Alignment::Justify,
        },
    }
}

/// See [`Renderer::measure_text`].
#[derive(Clone, Debug, PartialEq)]
pub struct TextMeasure {
    /// Below the element's `max_size` when it shrank to fit its box.
    pub size: f32,
    pub lines: usize,
    /// Logical line widths and height fit the text box. Glyphs may overhang it.
    pub fits_box: bool,
    /// x, y, w, h in output pixels; None without a visible glyph.
    pub ink: Option<[f32; 4]>,
    pub wrapped: Vec<String>,
    /// Its font is installed or bundled, not replaced by the fallback.
    pub font_found: bool,
}

fn begin<'e>(
    encoder: &'e mut wgpu::CommandEncoder,
    view: &wgpu::TextureView,
    clear: bool,
) -> wgpu::RenderPass<'e> {
    let load = if clear { wgpu::LoadOp::Clear(wgpu::Color::TRANSPARENT) } else { wgpu::LoadOp::Load };
    begin_load(encoder, view, load)
}

fn begin_load<'e>(
    encoder: &'e mut wgpu::CommandEncoder,
    view: &wgpu::TextureView,
    load: wgpu::LoadOp<wgpu::Color>,
) -> wgpu::RenderPass<'e> {
    encoder.begin_render_pass(&wgpu::RenderPassDescriptor {
        label: None,
        color_attachments: &[Some(wgpu::RenderPassColorAttachment {
            view,
            depth_slice: None,
            resolve_target: None,
            ops: wgpu::Operations {
                load,
                store: wgpu::StoreOp::Store,
            },
        })],
        ..Default::default()
    })
}

/// Slug quads for `placed` glyphs, each dilated by one pixel so edge coverage is not clipped.
/// `stroke` > 0 gives the glyph outline stroked that many pixels on each side.
fn slug_instances(
    text: &mut Text,
    placed: &[text::Placed],
    stroke: f32,
    color: [f32; 4],
    offset: [f32; 2],
    out: &mut Vec<SlugInstance>,
) {
    for p in placed {
        let Some(g) = text.slug_glyph(&p.font, p.id, stroke / p.size) else {
            continue;
        };
        let (s, d) = (p.size, 1.0 / p.size);
        let [x0, y0, x1, y1] = g.bbox;
        out.push(SlugInstance {
            pos: [
                p.x + offset[0] + x0 * s - 1.0,
                p.y + offset[1] - y1 * s - 1.0,
            ],
            size: [(x1 - x0) * s + 2.0, (y1 - y0) * s + 2.0],
            em: [x0 - d, y1 + d, x1 + d, y0 - d],
            band: g.transform,
            glyph: [g.start, g.bands[0] - 1, g.bands[1] - 1, p.reveal],
            motion: [0.; 2],
            color,
        });
    }
}

/// Camera distance for perspective transitions: a 45 degree vertical field of view.
fn camera(h: f32) -> f32 {
    h / (2.0 * (22.5f32).to_radians().tan())
}

/// A point (pixels from the frame centre, y down, z into the screen; the frame lies at z = 0) seen
/// from `camera` pixels in front, in clip space: w grows with depth, so the GPU divides and
/// interpolates correctly.
fn project(p: [f32; 3], w: f32, h: f32, camera: f32) -> [f32; 4] {
    let depth = (camera + p[2]) / camera;
    [p[0] / (w / 2.0), -p[1] / (h / 2.0), 0.5 * depth, depth]
}

/// Projected quad corners, or None when the face turns its back to the viewer.
fn face(corners: [[f32; 3]; 4], w: f32, h: f32, camera: f32) -> Option<([[f32; 4]; 4], f32)> {
    let c = corners.map(|p| project(p, w, h, camera));
    let n = |i: usize| [c[i][0] / c[i][3], c[i][1] / c[i][3]];
    let (tl, tr, bl) = (n(0), n(1), n(2));
    let facing = (tr[0] - tl[0]) * (bl[1] - tl[1]) - (tr[1] - tl[1]) * (bl[0] - tl[0]);
    let depth = corners.iter().map(|p| p[2]).sum::<f32>() / 4.0;
    (facing < 0.0).then_some((c, depth))
}

/// The old and new slide as two faces of a cube turning a quarter turn (`e` 0..1) so the new face
/// arrives from `dir`. Faces are returned back to front.
fn cube<'a>(
    dir: Direction,
    e: f32,
    w: f32,
    h: f32,
    previous: Option<&'a wgpu::BindGroup>,
    current: Option<&'a wgpu::BindGroup>,
    warps: &mut Vec<WarpInstance>,
) -> Vec<SlideDraw<'a>> {
    let horizontal = matches!(dir, Direction::Left | Direction::Right);
    let d = if horizontal { w } else { h }; // cube depth: a square cross-section
    let (x, y, z) = (w / 2.0, h / 2.0, d / 2.0);
    // corners relative to the cube centre: top left, top right, bottom left, bottom right
    let old = [[-x, -y, -z], [x, -y, -z], [-x, y, -z], [x, y, -z]];
    let (new, angle) = match dir {
        Direction::Right => ([[x, -y, -z], [x, -y, z], [x, y, -z], [x, y, z]], e),
        Direction::Left => ([[-x, -y, z], [-x, -y, -z], [-x, y, z], [-x, y, -z]], -e),
        Direction::Top => ([[-x, -y, z], [x, -y, z], [-x, -y, -z], [x, -y, -z]], -e),
        Direction::Bottom => ([[-x, y, -z], [x, y, -z], [-x, y, z], [x, y, z]], e),
    };
    let (sin, cos) = (angle * std::f32::consts::FRAC_PI_2).sin_cos();
    let back = (e * std::f32::consts::PI).sin() * d * 0.3; // step back mid-turn so the edge stays on screen
    let turn = |p: [f32; 3]| {
        let q = if horizontal {
            [p[0] * cos + p[2] * sin, p[1], -p[0] * sin + p[2] * cos]
        } else {
            [p[0], p[1] * cos + p[2] * sin, -p[1] * sin + p[2] * cos]
        };
        [q[0], q[1], q[2] + z + back]
    };
    let mut faces: Vec<(&wgpu::BindGroup, [[f32; 4]; 4], f32)> = [(previous, old), (current, new)]
        .into_iter()
        // a distant camera: with the 45 degree one the new face stays behind the line of sight for
        // the first third of the turn and the frame shows a gap; a cube reads better nearly flat
        .filter_map(|(b, c)| Some((b?, face(c.map(turn), w, h, 2.0 * d)?)))
        .map(|(b, (c, depth))| (b, c, depth))
        .collect();
    faces.sort_by(|a, b| b.2.total_cmp(&a.2));
    faces
        .into_iter()
        .map(|(b, corners, _)| {
            warps.push(WarpInstance {
                corners,
                uv: [0.0, 0.0, 1.0, 1.0],
                color: [1.0; 4],
            });
            SlideDraw::Warp(b, warps.len() as u32 - 1)
        })
        .collect()
}

/// The old slide split down the middle, each half swinging away from the viewer on its outer edge.
fn door<'a>(
    e: f32,
    w: f32,
    h: f32,
    previous: Option<&'a wgpu::BindGroup>,
    warps: &mut Vec<WarpInstance>,
) -> Vec<SlideDraw<'a>> {
    let Some(b) = previous else { return Vec::new() };
    let (sin, cos) = (e * std::f32::consts::FRAC_PI_2).sin_cos();
    let (x, y) = (w / 2.0, h / 2.0);
    let left = |px: f32, py: f32| [-x + (px + x) * cos, py, (px + x) * sin];
    let right = |px: f32, py: f32| [x + (px - x) * cos, py, (x - px) * sin];
    [
        (
            [left(-x, -y), left(0.0, -y), left(-x, y), left(0.0, y)],
            [0.0, 0.0, 0.5, 1.0],
        ),
        (
            [right(0.0, -y), right(x, -y), right(0.0, y), right(x, y)],
            [0.5, 0.0, 1.0, 1.0],
        ),
    ]
    .into_iter()
    .filter_map(|(c, uv)| face(c, w, h, camera(h)).map(|(corners, _)| (corners, uv)))
    .map(|(corners, uv)| {
        warps.push(WarpInstance {
            corners,
            uv,
            color: [1.0; 4],
        });
        SlideDraw::Warp(b, warps.len() as u32 - 1)
    })
    .collect()
}

fn quad(rect: [f32; 4], color: [f32; 4], straight: bool) -> QuadInstance {
    QuadInstance {
        rect,
        uv: [0.0, 0.0, 1.0, 1.0],
        color,
        params: [straight as u8 as f32, 0.0, 0.0, 0.0],
    }
}

/// Colours are given straight (like CSS); layers are premultiplied.
fn premultiply(c: [f32; 4]) -> [f32; 4] {
    [c[0] * c[3], c[1] * c[3], c[2] * c[3], c[3]]
}

/// Bytes of the UYVY plane and of the alpha plane of an NDI frame for `out`.
fn ndi_sizes(out: &Output) -> (u64, u64) {
    let px = out.width as u64 * out.height as u64;
    (px * 2, px)
}

/// Bytes of the staging buffer read back for `out`: UYVY, and with `alpha` the alpha plane and the
/// translucent flag.
fn ndi_mapped(out: &Output, alpha: bool) -> u64 {
    let (uyvy_len, alpha_len) = ndi_sizes(out);
    uyvy_len + if alpha { alpha_len + 4 } else { 0 }
}

/// After the GPU wait, release even a failed mapping so this buffer can be used again.
fn read_mapped<T>(slice: wgpu::BufferSlice<'_>, read: impl FnOnce(&[u8]) -> T) -> Option<T> {
    let result = slice.get_mapped_range().ok().map(|data| read(&data));
    slice.buffer().unmap();
    result
}

#[cfg(all(test, not(target_arch = "wasm32")))]
#[test]
fn a_lost_mapping_skips_only_its_frame_and_the_next_copy_still_works() {
    let font = include_bytes!("../../assets/fonts/NotoSans-Black.ttf");
    let mut r = Renderer::for_slide_check(font.to_vec(), false);
    let (mut a, mut b) = (r.output(64, 32), r.output(64, 32));
    let (left, right) = (r.offscreen_output(64, 32), r.offscreen_output(64, 32));
    r.ndi_prepare(&mut a, true, true);
    let first = a.ndi.as_ref().unwrap().staging.clone();
    let mut frames = [vec![1], vec![2]];
    for interrupt in [true, false] {
        let mut sizes = [None; 2];
        r.read_ndi_into(&mut [(&mut a, true, true), (&mut b, false, false)],
            &mut frames, &[&left, &right], |i, rows| {
                sizes[i] = Some(rows.len());
                if i == 0 && interrupt {
                    // Take the other monitor and the first sender's mappings
                    // away just before the renderer would read their bytes.
                    right.readback.get().unwrap().unmap();
                    first.unmap();
                }
            });
        assert_eq!(sizes, [Some(8192), Some(if interrupt { 0 } else { 8192 })]);
        assert_eq!(frames[0].is_empty(), interrupt);
        assert_eq!(frames[1].len(), 4096);
    }
}

/// Queues a copy of `out`'s last frame into its readback buffer.
fn copy_to_readback(encoder: &mut wgpu::CommandEncoder, out: &Output, buffer: &wgpu::Buffer) {
    encoder.copy_texture_to_buffer(
        out.target.as_image_copy(),
        wgpu::TexelCopyBufferInfo {
            buffer,
            layout: wgpu::TexelCopyBufferLayout {
                offset: 0,
                bytes_per_row: Some(padded_row(out.width)),
                rows_per_image: None,
            },
        },
        wgpu::Extent3d {
            width: out.width,
            height: out.height,
            depth_or_array_layers: 1,
        },
    );
}

/// Bytes per row of an output's RGBA readback (wgpu aligns copy rows to 256 bytes).
pub fn padded_row(width: u32) -> u32 {
    (width * 4).div_ceil(wgpu::COPY_BYTES_PER_ROW_ALIGNMENT) * wgpu::COPY_BYTES_PER_ROW_ALIGNMENT
}

/// Test content shared by the check binaries: a two-line lyric with outline and shadow.
pub fn demo_lyric(id: u64, text: &str) -> Slide {
    Slide {
        id,
        elements: vec![Element::Text {
            text: text.to_owned(),
            font: "Noto Sans".into(),
            bold: false,
            italic: false,
            wrap: false,
            shrink: true,
            align: HAlign::Center,
            valign: VAlign::Middle,
            rect: [120.0, 140.0, 1680.0, 800.0],
            max_size: 110.0,
            style: Style {
                min_scale: 0.,
                fill: [1.0, 1.0, 1.0, 1.0],
                outline: [0.0, 0.0, 0.0, 0.85],
                outline_width: 3.0,
                shadow: [0.0, 0.0, 0.0, 0.6],
                shadow_offset: [5.0, 6.0],
                shadow_blur: 6.0,
                band: [0.0; 4],
                band_shape: None,
                band_mode: Default::default(),
                stage_entry: None,
                lyric: None,
            },
        }],
    }
}
