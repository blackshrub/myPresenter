//! Backgrounds made of layers and filters, or a work of the church year in one piece ([`Art`]). A recipe
//! is plain data under a few KB; the renderer draws it live. The catalogue (patterns, objects, palettes,
//! ready backgrounds, in both languages) is one file that the app reads as well: ui/assets/backgrounds/catalog.json.
use serde::{Deserialize, Serialize};
use std::{collections::{BTreeMap, HashMap}, f64::consts::PI, sync::LazyLock};

mod art;
mod moved;
mod old;
pub use art::{ART, Art, Arts};

/// A background path naming a recipe: "latar:<id>", ready in the catalogue or made by the church.
pub const PATH: &str = "latar:"; // Indonesian for background; saved songs contain it, and ids such as `patri` (stained glass)
pub const MAX_LAYERS: usize = 8;
pub const MAX_FILTERS: usize = 6;
/// Floats of the uniform block in renderer/src/background/common.wgsl.
pub const SIZE: usize = 356;
/// The shader pattern that lights a rendered object, and the one that shows an own picture.
/// The shader draws an object in style n as pattern OBJECT + n, so only the styles in use are compiled.
const OBJECT: u32 = 130;
const PICTURE: u32 = 127;

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(default, rename_all = "camelCase")]
pub struct Recipe {
    pub palette: String,
    /// Five own colours "#rrggbb": ground, dark, light, hottest and the second colour.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub colors: Option<Vec<String>>,
    pub hue: f64,
    pub light: f64,
    pub contrast: f64,
    pub saturation: f64,
    pub warmth: f64,
    pub glow: f64,
    pub glow_size: f64,
    pub grain: f64,
    pub edge: f64,
    pub speed: f64,
    /// Keep white words over it readable (7:1).
    pub protect: bool,
    /// How much it grows in a chorus and a bridge.
    pub chorus: f64,
    pub bridge: f64,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub chorus_palette: Option<String>,
    #[serde(skip_serializing_if = "BTreeMap::is_empty")]
    pub moves: BTreeMap<String, Move>,
    pub layers: Vec<Layer>,
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub filters: Vec<Filter>,
    /// The layer the maker opens first.
    pub main: usize,
    /// A work of the church year under the layers. Its colours are its own: `palette` and `colors` are
    /// not used, `hue` turns them, and `chorus_palette` names a palette of the works.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub art: Option<Art>,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(default, rename_all = "camelCase")]
pub struct Layer {
    pub kind: String,
    pub look: [f64; 3],
    pub blend: u32,
    pub opacity: f64,
    pub warp: f64,
    pub warp_size: f64,
    pub area: u32,
    #[serde(skip_serializing_if = "Option::is_none")]
    pub colors: Option<Vec<String>>,
    pub scale: f64,
    pub turn: f64,
    pub x: f64,
    pub y: f64,
    pub light: f64,
    pub contrast: f64,
    pub seed: f64,
    pub second: f64,
    pub speed: f64,
    pub on: bool,
    pub lean: f64,
    pub tilt: f64,
    pub repeat: f64,
    /// 0 always, 1 verses only, 2 choruses, 3 bridges.
    pub part: u32,
    pub flip: bool,
    /// Placed by a mood, so another mood replaces it.
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    pub scenery: bool,
    #[serde(skip_serializing_if = "BTreeMap::is_empty")]
    pub moves: BTreeMap<String, Move>,
    /// How an object is drawn (Catalog::styles). Empty: the style that suits the object.
    #[serde(skip_serializing_if = "String::is_empty")]
    pub style: String,
    /// A picture of the media library, for the kind "gambar".
    #[serde(skip_serializing_if = "String::is_empty")]
    pub file: String,
}

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(default, rename_all = "camelCase")]
pub struct Filter {
    pub kind: String,
    pub amount: f64,
    pub size: f64,
    pub speed: f64,
    pub on: bool,
    #[serde(skip_serializing_if = "BTreeMap::is_empty")]
    pub moves: BTreeMap<String, Move>,
}

/// A setting that swings to `to` and back in `every` seconds, or goes round for a rotation.
#[derive(Serialize, Deserialize, Clone, Debug, PartialEq, Default)]
#[serde(default)]
pub struct Move {
    pub to: f64,
    pub every: f64,
    #[serde(skip_serializing_if = "std::ops::Not::not")]
    pub round: bool,
}

impl Default for Recipe {
    fn default() -> Self {
        Self { palette: "biru-terang".into(), colors: None, hue: 0., light: 1., contrast: 0.5, saturation: 1., warmth: 0., glow: 0.3,
            glow_size: 0.5, grain: 0.25, edge: 0.45, speed: 1., protect: true, chorus: 0.6, bridge: 0.35, chorus_palette: None,
            moves: BTreeMap::new(), layers: Vec::new(), filters: Vec::new(), main: 0, art: None }
    }
}
impl Default for Layer {
    fn default() -> Self {
        Self { kind: String::new(), look: [0.5; 3], blend: 0, opacity: 1., warp: 0., warp_size: 0.5, area: 0, colors: None, scale: 1.,
            turn: 0., x: 0., y: 0., light: 1., contrast: 0.5, seed: 0., second: 0.45, speed: 1., on: true, lean: 0., tilt: 0.,
            repeat: 1., part: 0, flip: false, scenery: false, moves: BTreeMap::new(), style: String::new(), file: String::new() }
    }
}
impl Default for Filter {
    fn default() -> Self {
        Self { kind: String::new(), amount: 0.5, size: 0.5, speed: 1., on: true, moves: BTreeMap::new() }
    }
}

/// A background the church made, in its library.
#[derive(Serialize, Deserialize, Clone, Debug, PartialEq, Default)]
pub struct Made {
    pub id: String,
    pub name: String,
    pub recipe: Recipe,
}

#[derive(Deserialize)]
pub struct Pattern { pub key: String, pub shader: u32 }
#[derive(Deserialize)]
pub struct Object {
    pub key: String,
    pub ratio: f64,
    pub high: f64,
    pub y: f64,
    #[serde(rename = "move")]
    pub sway: f64,
    #[serde(default)]
    pub ground: bool,
    #[serde(default)]
    pub full: bool,
    /// Its strong colours have a meaning (the candles of Advent), so they stay in every style.
    #[serde(default)]
    pub tint: bool,
    /// The style it has until someone picks another.
    pub style: String,
}
#[derive(Deserialize)]
pub struct Palette { pub key: String, pub colors: [String; 5] }
#[derive(Deserialize)]
pub struct Ready { pub id: String, pub name: [String; 2], pub recipe: Recipe }
#[derive(Deserialize)]
pub struct Catalog {
    pub patterns: Vec<Pattern>,
    pub objects: Vec<Object>,
    pub styles: Vec<Pattern>,
    pub filters: Vec<Pattern>,
    pub palettes: Vec<Palette>,
    pub ready: Vec<Ready>,
    pub art: Arts,
}

pub static CATALOG: LazyLock<Catalog> = LazyLock::new(||
    serde_json::from_str(include_str!("../../ui/assets/backgrounds/catalog.json")).expect("the background catalogue"));

fn pattern(key: &str) -> Option<u32> { CATALOG.patterns.iter().find(|p| p.key == key).map(|p| p.shader) }
fn object(key: &str) -> Option<&'static Object> { CATALOG.objects.iter().find(|o| o.key == key) }
fn style(key: &str) -> Option<u32> { CATALOG.styles.iter().find(|p| p.key == key).map(|p| p.shader) }
fn shader(l: &Layer) -> Option<u32> {
    match object(&l.kind) {
        Some(a) => style(if l.style.is_empty() { &a.style } else { &l.style }).map(|n| OBJECT + n),
        None => pattern(&l.kind),
    }
}
fn filter(key: &str) -> Option<u32> { CATALOG.filters.iter().find(|p| p.key == key).map(|p| p.shader) }
fn palette(key: &str) -> Option<&'static Palette> { CATALOG.palettes.iter().find(|p| p.key == key) }
/// Today's id of a ready background: an object of the church year became a work.
fn renewed(id: &str) -> &str {
    static IDS: LazyLock<HashMap<&'static str, &'static str>> = LazyLock::new(|| moved::MOVED.iter().copied().collect());
    IDS.get(id).copied().unwrap_or(id)
}
/// A ready background by its id, also by one that a work took the place of.
pub fn ready(id: &str) -> Option<&'static Ready> {
    static IDS: LazyLock<HashMap<&'static str, &'static Ready>> = LazyLock::new(|| CATALOG.ready.iter().map(|r| (r.id.as_str(), r)).collect());
    IDS.get(renewed(id)).copied()
}

/// Today's name of a saved background: an old key ("art:cross", "generated:silk", "silk") or an old
/// ready background gives the one that took its place. None: not one of ours, so a file of the church.
pub fn current(key: &str) -> Option<String> {
    if let Some(id) = key.strip_prefix(PATH) { return Some(format!("{PATH}{}", renewed(id))); }
    let old = ["art:", "generated:"].iter().find_map(|p| key.strip_prefix(p)).or_else(|| {
        let name = key.strip_prefix("motion:")?;
        name.strip_suffix("-verse").or(name.strip_suffix("-chorus"))
    }).unwrap_or(key);
    old::REPLACED.iter().find(|(k, _)| *k == old).map(|(_, id)| format!("{PATH}{}", renewed(id)))
}

fn color(hex: &str) -> Option<[f64; 3]> {
    let h = hex.strip_prefix('#').filter(|h| h.len() == 6 && h.is_ascii())?;
    let v = |i: usize| u8::from_str_radix(&h[i..i + 2], 16).ok().map(|v| {
        let v = v as f64 / 255.;
        if v <= 0.04045 { v / 12.92 } else { ((v + 0.055) / 1.055).powf(2.4) }
    });
    Some([v(0)?, v(2)?, v(4)?])
}

/// Turns a linear colour around the OKLab hue circle at equal lightness.
fn turned(c: [f64; 3], degrees: f64) -> [f64; 3] {
    if degrees == 0. { return c; }
    let (sin, cos) = (degrees * PI / 180.).sin_cos();
    let mix = |m: [[f64; 3]; 3], v: [f64; 3]| m.map(|r| r[0] * v[0] + r[1] * v[1] + r[2] * v[2]);
    let lms = mix([[0.4122214708, 0.5363325363, 0.0514459929], [0.2119034982, 0.6806995451, 0.1073969566], [0.0883024619, 0.2817188376, 0.6299787005]], c).map(f64::cbrt);
    let [l, a, b] = mix([[0.2104542553, 0.793617785, -0.0040720468], [1.9779984951, -2.428592205, 0.4505937099], [0.0259040371, 0.7827717662, -0.808675766]], lms);
    let (a, b) = (a * cos - b * sin, a * sin + b * cos);
    let lms = [l + 0.3963377774 * a + 0.2158037573 * b, l - 0.1055613458 * a - 0.0638541728 * b, l - 0.0894841775 * a - 1.291485548 * b].map(|v| v * v * v);
    mix([[4.0767416621, -3.3077115913, 0.2309699292], [-1.2684380046, 2.6097574011, -0.3413193965], [-0.0041960863, -0.7034186147, 1.707614701]], lms)
        .map(|v| v.clamp(0., 1.))
}

fn swing(base: f64, m: &Move, t: f64) -> f64 {
    if m.every <= 0. { return base; }
    if m.round { base + 360. * t / m.every } else { base + (m.to - base) * (0.5 - 0.5 * (2. * PI * t / m.every).cos()) }
}

macro_rules! settings {
    ($($name:literal => $field:ident $low:literal $high:literal),* $(,)?) => {
        fn setting(&mut self, name: &str) -> Option<&mut f64> { match name { $($name => Some(&mut self.$field),)* _ => self.look_of(name) } }
        fn limit(&mut self) { $(self.$field = if self.$field.is_finite() { self.$field.clamp($low, $high) } else { Self::default().$field };)* }
    };
}
impl Recipe {
    settings! { "hue" => hue -360. 360., "light" => light 0. 3., "contrast" => contrast 0. 1., "saturation" => saturation 0. 2.,
        "warmth" => warmth -1. 1., "glow" => glow 0. 1., "glowSize" => glow_size 0. 1., "grain" => grain 0. 1., "edge" => edge 0. 1.,
        "speed" => speed 0. 4., "chorus" => chorus 0. 1., "bridge" => bridge 0. 1. }
    fn look_of(&mut self, _: &str) -> Option<&mut f64> { None }

    /// Reads and checks a recipe a client sent. Values out of range come back inside it.
    pub fn parse(text: &str) -> Result<Self, String> {
        if text.len() > 64 * 1024 { return Err("The background is too large.".into()); }
        let mut r: Self = serde_json::from_str(text).map_err(|e| format!("The background cannot be read: {e}."))?;
        r.check()?;
        Ok(r)
    }

    pub fn check(&mut self) -> Result<(), String> {
        let bad = |what: &str, key: &str| Err(format!("Unknown {what} in the background: {key}."));
        let own = |c: &Option<Vec<String>>, n: usize| c.as_ref().is_none_or(|c| c.len() == n && c.iter().all(|c| color(c).is_some()));
        let moves = |m: &mut BTreeMap<String, Move>| {
            m.retain(|_, m| m.to.is_finite() && m.every.is_finite());
            for m in m.values_mut() { m.every = m.every.clamp(0.5, 600.); }
        };
        if self.art.is_none() && self.layers.is_empty() || self.layers.len() > MAX_LAYERS || self.filters.len() > MAX_FILTERS {
            return Err(format!("A background has 1 to {MAX_LAYERS} layers and up to {MAX_FILTERS} filters."));
        }
        if palette(&self.palette).is_none() { return bad("palette", &self.palette); }
        if let Some(p) = &self.chorus_palette && if self.art.is_some() { art::palette(p).is_none() } else { palette(p).is_none() } { return bad("palette", p); }
        if !own(&self.colors, 5) { return Err("The background has a wrong colour.".into()); }
        self.limit();
        moves(&mut self.moves);
        for l in &mut self.layers {
            if pattern(&l.kind).is_none() && object(&l.kind).is_none() { return bad("pattern", &l.kind); }
            if !own(&l.colors, 4) { return Err("The background has a wrong colour.".into()); }
            if !l.style.is_empty() && style(&l.style).is_none() { return bad("style", &l.style); }
            if l.file.len() > 4096 { return Err("The background is too large.".into()); }
            (l.blend, l.area, l.part) = (l.blend.min(5), l.area.min(4), l.part.min(3));
            l.look = l.look.map(|v| if v.is_finite() { v.clamp(0., 1.) } else { 0.5 });
            l.limit();
            moves(&mut l.moves);
        }
        for f in &mut self.filters {
            if filter(&f.kind).is_none() { return bad("filter", &f.kind); }
            f.limit();
            moves(&mut f.moves);
        }
        self.main = self.main.min(self.layers.len().saturating_sub(1));
        self.art.as_mut().map_or(Ok(()), Art::check)
    }

    /// The shader patterns and bending filters in use: what one pipeline is made of.
    pub fn shaders(&self) -> (Vec<u32>, Vec<u32>) {
        let set = |mut v: Vec<u32>| { v.sort_unstable(); v.dedup(); v };
        (set(self.layers.iter().filter(|l| l.on).filter_map(shader).collect()),
         set(self.filters.iter().filter(|f| f.on).filter_map(|f| filter(&f.kind)).filter(|k| *k < 29).collect()))
    }

    /// The pictures its layers need, for texture slot 0, 1 and 2: an object of the catalogue or a file.
    pub fn pictures(&self) -> Vec<Picture<'_>> {
        let mut list = Vec::new();
        for l in self.layers.iter().filter(|l| l.on) {
            let Some(p) = l.picture() else { continue };
            if !list.contains(&p) && list.len() < 3 { list.push(p); }
        }
        list
    }

    /// The recipe at this moment. parts: how much of a chorus and of a bridge is on.
    fn at(&self, t: f64, parts: [f64; 2]) -> Self {
        let mut r = self.clone();
        fn moved(moves: &BTreeMap<String, Move>, t: f64, mut set: impl FnMut(&str, &Move, f64)) { for (k, m) in moves { set(k, m, t); } }
        moved(&self.moves, t, |k, m, t| if let Some(v) = r.setting(k) { *v = swing(*v, m, t); });
        let verse = (1. - parts[0] - parts[1]).max(0.);
        for (l, own) in r.layers.iter_mut().zip(&self.layers) {
            moved(&own.moves, t, |k, m, t| if let Some(v) = l.setting(k) { *v = swing(*v, m, t); });
            if l.part > 0 { l.opacity *= [verse, parts[0], parts[1]][l.part as usize - 1]; }
        }
        for (f, own) in r.filters.iter_mut().zip(&self.filters) {
            moved(&own.moves, t, |k, m, t| if let Some(v) = f.setting(k) { *v = swing(*v, m, t); });
        }
        let e = self.growth(parts);
        if self.art.is_some() {
            // The work gets its own light. What lies over it grows along.
            for l in &mut r.layers { l.light *= 1. + 0.4 * e; }
            return r;
        }
        r.light *= 1. + 0.4 * e;
        r.glow = (r.glow + 0.35 * e).min(1.);
        r.saturation *= 1. + 0.2 * e;
        r
    }

    fn growth(&self, parts: [f64; 2]) -> f64 { parts[0] * self.chorus + parts[1] * self.bridge }

    /// Seconds each layer, then each filter, moves on in `dt`. The renderer adds them up, so a
    /// change of speed never makes the picture jump.
    pub fn advance(&self, phases: &mut Phases, dt: f64, parts: [f64; 2]) {
        let speed = self.speed * (1. + 0.8 * self.growth(parts)) * dt;
        if self.art.is_some() { phases[WORK] += speed; }
        for (p, l) in phases.iter_mut().zip(&self.layers) { *p += speed * l.speed; }
        for (p, f) in phases[MAX_LAYERS..].iter_mut().zip(&self.filters) { *p += speed * f.speed; }
    }

    /// A work with nothing around it: its shader draws the whole picture.
    pub fn alone(&self) -> bool {
        // One from before 1.86 did not use the last three, and has the values of a background with layers.
        let look = (self.light, self.contrast, self.saturation, self.warmth) == (1., 0.5, 1., 0.);
        self.art.is_some() && self.layers.is_empty() && self.filters.is_empty() && look && self.moves.is_empty()
            && [(0., 0., 0.), (0.3, 0.45, 0.25)].contains(&(self.glow, self.edge, self.grain))
    }

    /// The colours of a work: ground, main and light.
    fn inks(&self, art: &Art, parts: [f64; 2]) -> [[f64; 3]; 3] {
        let mut inks = art.inks().map(|c| turned(c, self.hue));
        if let Some(to) = self.chorus_palette.as_ref().and_then(|p| art::palette(p)) && parts[0] > 0. {
            for (c, to) in inks.iter_mut().zip(&to.colors) { *c = between(*c, color(to).unwrap_or_default(), parts[0]); }
        }
        inks
    }

    /// The uniform block of the shader that draws the work. None: made of layers only.
    pub fn pack_art(&self, s: &Moment) -> Option<[f32; ART]> {
        self.art.as_ref().map(|a| a.pack(s, self.inks(a, s.parts), self.protect, self.growth(s.parts)))
    }

    /// Fills the uniform block of the shaders.
    pub fn pack(&self, out: &mut [f32; SIZE], s: &Moment) {
        out.fill(0.);
        let r = self.at(s.time, s.parts);
        let mut colors: Vec<[f64; 3]> = match &self.colors {
            Some(own) => own.iter().filter_map(|c| color(c)).collect(),
            None => palette(&self.palette).unwrap_or(&CATALOG.palettes[0]).colors.iter().filter_map(|c| color(c)).collect(),
        };
        colors.resize(5, [0.; 3]);
        for c in &mut colors { *c = turned(*c, r.hue); }
        if let Some(to) = self.chorus_palette.as_ref().and_then(|p| palette(p)) && s.parts[0] > 0. {
            for (c, to) in colors.iter_mut().zip(&to.colors) { *c = between(*c, color(to).unwrap_or_default(), s.parts[0]); }
        }
        if let Some(art) = &self.art {
            // What lies over a work takes the colours of the work.
            let [ground, main, light] = self.inks(art, s.parts);
            colors = vec![ground, between(ground, main, 0.45), main, light, between(main, light, 0.5)];
        }
        let mut set = |at: usize, values: &[f64]| for (o, v) in out[at..].iter_mut().zip(values) { *o = *v as f32; };
        let (w, h) = (s.size[0] as f64, s.size[1] as f64);
        let bends: Vec<_> = r.filters.iter().enumerate().filter(|(_, f)| f.on).filter_map(|(i, f)| filter(&f.kind).map(|k| (i, k, f))).collect();
        let layers: Vec<_> = r.layers.iter().enumerate().filter(|(_, l)| l.on).take(MAX_LAYERS).collect();
        let bending = bends.iter().filter(|(_, k, _)| *k < 29).count();
        set(0, &[w, h, s.time, s.dt, layers.len() as f64, bending as f64, if self.protect { s.words_shown } else { 0. },
            f64::from(u8::from(self.art.is_some())), r.light, r.grain, r.edge, 0.]);
        set(12, &s.words);
        set(16, &colors[0]);
        for (n, (i, l)) in layers.into_iter().enumerate() {
            let own: Vec<[f64; 3]> = l.colors.iter().flatten().filter_map(|c| color(c)).collect();
            let c = if own.len() == 4 { &own[..] } else { &colors[1..] };
            let art = object(&l.kind);
            let slot = l.picture().and_then(|p| self.pictures().iter().position(|q| *q == p));
            let ratio = slot.map_or(0., |i| s.ratios[i]);
            let y = match art { Some(a) if a.ground => l.y + 0.5 - a.high * l.scale / 2., Some(a) => l.y + a.y, None => l.y };
            let wide = match art { Some(a) if a.full && ratio > 0. => a.ratio * (w / h) / (16. / 9.), Some(a) if ratio > 0. => a.ratio, _ => ratio };
            let stand = art.map_or(0., |a| a.sway + if a.ground { 16. } else { 0. } + if l.flip { 32. } else { 0. } + if a.tint { 64. } else { 0. } + a.high / 2.);
            set(20 + n * 36, &[shader(l).unwrap_or(0) as f64, l.blend as f64, l.opacity, s.phases[i], l.look[0], l.look[1], l.look[2], l.warp,
                l.scale, l.turn * PI / 180., l.x, y, l.light, l.contrast, l.seed, l.second,
                c[0][0], c[0][1], c[0][2], l.area as f64, c[1][0], c[1][1], c[1][2], l.warp_size,
                c[2][0], c[2][1], c[2][2], slot.unwrap_or(0) as f64, c[3][0], c[3][1], c[3][2], wide,
                l.lean * PI / 180., l.tilt * PI / 180., l.repeat, stand]);
        }
        for (n, (i, k, f)) in bends.iter().filter(|(_, k, _)| *k < 29).enumerate() {
            set(308 + n * 4, &[*k as f64, f.amount, f.size, s.phases[MAX_LAYERS + i]]);
        }
        set(332, &[r.contrast, r.saturation, r.warmth, r.glow, r.glow_size]);
        for (_, k, f) in &bends {
            let (a, b) = (f.amount, f.size);
            match k {
                29 => set(337, &[a, b]),
                30 => set(340, &[a, b]),
                31 => set(342, &[a, b]),
                32 => {
                    if a > 0. { set(339, &[(-(if s.dt > 0. { s.dt } else { 1. / 60. }) / (0.08 + (2.4 - 0.08) * a * a)).exp()]); }
                    set(354, &[b]);
                }
                33 => set(348, &[a, b * PI]),
                34 => set(346, &[a, b]),
                35 => set(344, &[a, b]),
                36 => set(350, &[a, b]),
                37 => set(352, &[a, b]),
                _ => {}
            }
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Hash)]
pub enum Picture<'a> { Object(&'static str), File(&'a str) }

impl Layer {
    settings! { "opacity" => opacity 0. 1., "warp" => warp 0. 1., "warpSize" => warp_size 0. 1., "scale" => scale 0.05 6.,
        "turn" => turn -360. 360., "x" => x -2. 2., "y" => y -2. 2., "light" => light 0. 3., "contrast" => contrast 0. 1.,
        "seed" => seed 0. 1., "second" => second 0. 1., "speed" => speed 0. 4., "lean" => lean -80. 80., "tilt" => tilt -80. 80.,
        "repeat" => repeat 1. 8. }
    fn look_of(&mut self, name: &str) -> Option<&mut f64> { self.look.get_mut(name.strip_prefix("look")?.parse::<usize>().ok()?) }
    fn picture(&self) -> Option<Picture<'_>> {
        if let Some(o) = object(&self.kind) { return Some(Picture::Object(&o.key)); }
        (pattern(&self.kind) == Some(PICTURE) && !self.file.is_empty()).then_some(Picture::File(&self.file))
    }
}
impl Filter {
    settings! { "amount" => amount 0. 1., "size" => size 0. 1., "speed" => speed 0. 4. }
    fn look_of(&mut self, _: &str) -> Option<&mut f64> { None }
}

/// Seconds each layer and filter has moved, and then the work under them.
pub type Phases = [f64; WORK + 1];
const WORK: usize = MAX_LAYERS + MAX_FILTERS;
/// A still starts here: every pattern has something to show.
pub const START: Phases = [17.; WORK + 1];

fn between(a: [f64; 3], b: [f64; 3], part: f64) -> [f64; 3] { std::array::from_fn(|i| a[i] + (b[i] - a[i]) * part) }

pub struct Moment {
    pub size: [u32; 2],
    pub time: f64,
    /// Seconds since the picture before, 0 for a still.
    pub dt: f64,
    /// How much of a chorus and of a bridge is on, 0..1.
    pub parts: [f64; 2],
    pub phases: Phases,
    /// Where the words are: centre x, y (0 is the middle), half width and half height, in screen heights.
    pub words: [f64; 4],
    /// 0 without words .. 1 with words on.
    pub words_shown: f64,
    /// Width / height of the picture in each slot, 0 while it is not there.
    pub ratios: [f64; 3],
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn every_ready_background_and_every_old_key_resolves() {
        assert_eq!(CATALOG.ready.len(), 204);
        for r in &CATALOG.ready {
            let mut checked = r.recipe.clone();
            checked.check().unwrap_or_else(|e| panic!("{}: {e}", r.id));
            assert_eq!(checked, r.recipe, "{} is outside the limits", r.id);
            let text = serde_json::to_string(&r.recipe).unwrap();
            assert_eq!(Recipe::parse(&text).unwrap(), r.recipe);
        }
        for o in &CATALOG.objects { assert!(style(&o.style).is_some(), "{}", o.key); }
        assert_eq!(moved::MOVED.len(), 243);
        for old in old::REPLACED.iter().map(|(k, _)| k.to_string()).chain(moved::MOVED.iter().map(|(k, _)| format!("{PATH}{k}"))) {
            let now = current(&old).unwrap();
            assert!(CATALOG.ready.iter().any(|r| now[PATH.len()..] == r.id), "{old} -> {now}");
            assert_eq!(current(&now).as_ref(), Some(&now));
        }
        assert_eq!(current("latar:golgota-sinar-emas"), ready("golgota-sinar-emas").map(|r| format!("{PATH}{}", r.id)));
        assert_eq!(current("art:cross"), current("motion:cross-chorus"));
        assert_eq!(current("generated:silk"), current("silk"));
        assert_eq!(current("latar:mine").as_deref(), Some("latar:mine"));
        assert_eq!(current("C:/church/cross.jpg"), None);
        assert_eq!(current("art:../cross"), None);
    }

    #[test]
    fn a_recipe_from_a_client_is_checked() {
        assert!(Recipe::parse(r#"{"layers":[{"kind":"nope"}]}"#).is_err());
        assert!(Recipe::parse(r#"{"layers":[]}"#).is_err());
        assert!(Recipe::parse(r#"{"layers":[{"kind":"salibkayu","style":"foto"}]}"#).is_err());
        assert!(Recipe::parse(r##"{"layers":[{"kind":"asap"}],"colors":["#fff"]}"##).is_err());
        let r = Recipe::parse(r#"{"layers":[{"kind":"asap","scale":99,"look":[2,0.5,-1]}],"main":7}"#).unwrap();
        assert_eq!((r.layers[0].scale, r.layers[0].look, r.main), (6., [1., 0.5, 0.], 0));
    }

    #[test]
    fn a_work_from_a_client_is_checked() {
        let work = |more: &str| Recipe::parse(&format!(r##"{{"art":{{"style":"emas","symbol":"salib","palette":"unguemas"{more}}}}}"##));
        let art = work(r##","size":7,"place":-3,"kind":9,"others":["bintang"]"##).unwrap().art.unwrap();
        assert_eq!((art.size, art.place, art.kind), (1., -1., 2.));
        for bad in [r#","style":"nope""#, r#","symbol":"nope""#, r#","symbol":"""#, r#","palette":"nope""#, r#","others":["nope"]"#,
            r#","others":["salib","salib","salib","salib"]"#, r##","colors":["#ffffff","#000000"]"##, r##","colors":["#fff","#000","#111"]"##] {
            // The last of a name twice wins only in JavaScript, so take the first out.
            let name = bad[1..].split(':').next().unwrap();
            let text = r#"{"art":{"style":"emas","symbol":"salib","palette":"unguemas""#.replace(&format!("{name}:"), r#""was":"#) + bad + "}}";
            assert!(Recipe::parse(&text).is_err(), "{text}");
        }
        let with = |part: &str| Recipe::parse(&format!(r#"{{"art":{{"style":"gerhana","palette":"unguemas"}}{part}}}"#));
        assert!(with("").is_ok(), "a style without a symbol");
        // Layers, filters and the look of the whole go over a work. Without them its own shader draws all of it.
        assert!(with("").unwrap().alone() && with(r#","glow":0.3,"edge":0.45,"grain":0.25"#).unwrap().alone());
        for part in [r#","layers":[{"kind":"asap"}]"#, r#","filters":[{"kind":"buram"}]"#, r#","warmth":0.4"#, r#","glow":0.2"#] {
            let around = with(part).unwrap();
            assert!(!around.alone(), "{part}");
            assert_eq!(Recipe::parse(&serde_json::to_string(&around).unwrap()).unwrap(), around);
        }
        assert!(with(r#","chorusPalette":"pagi""#).is_ok() && with(r#","chorusPalette":"biru-terang""#).is_err());
        assert!(!serde_json::to_string(&Recipe::default()).unwrap().contains("art"));
        // Every choice that the maker offers from the catalogue comes through unchanged.
        let raw: serde_json::Value = serde_json::from_str(include_str!("../../ui/assets/backgrounds/catalog.json")).unwrap();
        let list = |v: &serde_json::Value| v.as_array().cloned().unwrap_or_default();
        for style in list(&raw["art"]["styles"]) {
            let mut sets: Vec<_> = list(&style["kinds"]["options"]).into_iter().map(|o| o["set"].clone()).collect();
            for knob in list(&style["knobs"]).iter().chain(&list(&raw["art"]["settings"])) {
                sets.extend(["from", "to"].map(|end| serde_json::json!({ knob["set"].as_str().unwrap(): knob[end] })));
            }
            for set in sets {
                let mut art = serde_json::json!({ "style": style["key"], "symbol": "salib", "palette": "unguemas" });
                art.as_object_mut().unwrap().extend(set.as_object().unwrap().clone());
                let got = serde_json::to_value(Recipe::parse(&serde_json::json!({ "art": art }).to_string()).unwrap()).unwrap();
                for (key, v) in set.as_object().unwrap() { assert_eq!(got["art"][key].as_f64(), v.as_f64(), "{} {key}", style["key"]); }
            }
        }
    }

    #[test]
    fn a_moving_setting_swings_and_a_change_of_speed_does_not_jump() {
        let mut r = Recipe::parse(r#"{"layers":[{"kind":"asap","opacity":0.2,"moves":{"opacity":{"to":0.8,"every":10}}}]}"#).unwrap();
        let at = |t| r.at(t, [0.; 2]).layers[0].opacity;
        assert!((at(0.) - 0.2).abs() < 1e-9 && (at(5.) - 0.8).abs() < 1e-9 && (at(10.) - 0.2).abs() < 1e-9);
        let mut p = START;
        r.advance(&mut p, 10., [0.; 2]);
        let before = p[0];
        r.speed = 3.;
        r.advance(&mut p, 0.01, [0.; 2]);
        assert!((before - 27.).abs() < 1e-9 && p[0] - before < 0.05);
        let mut work = ready("jumat-agung-langit-menjadi-gelap").unwrap().recipe.clone();
        let mut time = |speed, dt| { work.speed = speed; work.advance(&mut p, dt, [0.; 2]); p[WORK] };
        let (from, to) = (time(1., 10.), time(3., 0.01));
        assert!(to > from && to - from < 0.05);
    }
}
