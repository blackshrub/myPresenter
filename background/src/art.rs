//! A work of the church year: one shader draws the whole picture. The styles, symbols and palettes
//! are the part "art" of the catalogue.
use super::{CATALOG, Moment, color};
use serde::{Deserialize, Serialize};

/// Floats of the uniform block in renderer/src/background/art/head.glsl.
pub const ART: usize = 48;

#[derive(Serialize, Deserialize, Clone, Debug, PartialEq)]
#[serde(default, rename_all = "camelCase")]
pub struct Art {
    pub style: String,
    /// Empty only in a style that shows no symbol.
    pub symbol: String,
    /// Up to three more symbols, in the styles that show several.
    #[serde(skip_serializing_if = "Vec::is_empty")]
    pub others: Vec<String>,
    #[serde(skip_serializing_if = "String::is_empty")]
    pub palette: String,
    /// Three own colours "#rrggbb" in place of the palette: ground, main and light.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub colors: Option<Vec<String>>,
    pub size: f64,
    pub light: f64,
    /// Where the light comes from, left to right.
    pub from: f64,
    /// Shade behind the words.
    pub calm: f64,
    pub place: f64,
    pub grain: f64,
    pub kind: f64,
    pub rise: f64,
    pub seed: f64,
}
impl Default for Art {
    fn default() -> Self {
        Self { style: String::new(), symbol: String::new(), others: Vec::new(), palette: String::new(), colors: None, size: 0.5, light: 0.6,
            from: 0., calm: 0.72, place: 0., grain: 0.45, kind: 0., rise: 0., seed: 3. }
    }
}

#[derive(Deserialize)]
pub struct Symbol { pub key: String }
#[derive(Deserialize)]
pub struct Style { pub key: String, pub symbol: bool }
#[derive(Deserialize)]
pub struct Inks { pub key: String, pub colors: [String; 3] }
/// The symbols are cells of one sheet (assets/backgrounds/art), row by row in this order.
#[derive(Deserialize)]
pub struct Arts { pub cols: usize, pub rows: usize, pub symbols: Vec<Symbol>, pub styles: Vec<Style>, pub palettes: Vec<Inks> }

fn style(key: &str) -> Option<&'static Style> { CATALOG.art.styles.iter().find(|s| s.key == key) }
fn symbol(key: &str) -> Option<usize> { CATALOG.art.symbols.iter().position(|s| s.key == key) }
pub(super) fn palette(key: &str) -> Option<&'static Inks> { CATALOG.art.palettes.iter().find(|p| p.key == key) }

impl Art {
    /// The style as the catalogue names it: what one pipeline is made of.
    pub fn style(&self) -> Option<&'static str> { style(&self.style).map(|s| s.key.as_str()) }

    pub(super) fn check(&mut self) -> Result<(), String> {
        let bad = |what: &str, key: &str| Err(format!("Unknown {what} in the background: {key}."));
        let Some(style) = style(&self.style) else { return bad("style", &self.style) };
        if (style.symbol || !self.symbol.is_empty()) && symbol(&self.symbol).is_none() { return bad("symbol", &self.symbol); }
        if self.others.len() > 3 { return Err("A background has up to 3 more symbols.".into()); }
        if let Some(o) = self.others.iter().find(|o| symbol(o).is_none()) { return bad("symbol", o); }
        match &self.colors {
            Some(own) if own.len() != 3 || own.iter().any(|c| color(c).is_none()) => return Err("The background has a wrong colour.".into()),
            Some(_) if self.palette.is_empty() => {}
            _ if palette(&self.palette).is_none() => return bad("palette", &self.palette),
            _ => {}
        }
        let or = Self::default();
        for (v, low, high, or) in [(&mut self.size, 0., 1., or.size), (&mut self.light, 0., 1., or.light), (&mut self.from, -1., 1., or.from),
            (&mut self.calm, 0., 1., or.calm), (&mut self.place, -1., 2., or.place), (&mut self.grain, 0., 1., or.grain),
            (&mut self.kind, 0., 2., or.kind), (&mut self.rise, -1., 1., or.rise), (&mut self.seed, 0., 1000., or.seed)] {
            *v = if v.is_finite() { v.clamp(low, high) } else { or };
        }
        Ok(())
    }

    /// The colours it has by itself: ground, main and light.
    pub(super) fn inks(&self) -> [[f64; 3]; 3] {
        let all = palette(&self.palette).unwrap_or(&CATALOG.art.palettes[0]).colors.iter().map(String::as_str);
        let own = self.colors.as_ref().map(|c| c.iter().map(String::as_str).collect::<Vec<_>>()).unwrap_or_else(|| all.collect());
        std::array::from_fn(|i| own.get(i).and_then(|c| color(c)).unwrap_or_default())
    }

    /// Fills the uniform block. The shaders count from the bottom left, 0 to 1. growth: how much more
    /// light a chorus or a bridge has.
    pub(super) fn pack(&self, s: &Moment, inks: [[f64; 3]; 3], protect: bool, growth: f64) -> [f32; ART] {
        let mut out = [0f32; ART];
        let mut set = |at: usize, values: &[f64]| for (o, v) in out[at..].iter_mut().zip(values) { *o = *v as f32; };
        let (w, h) = (f64::from(s.size[0]), f64::from(s.size[1]));
        set(0, &[w, h, s.phases[super::WORK], s.words_shown]);
        for (n, ink) in inks.iter().enumerate() { set(4 + n * 4, ink); }
        set(7, &[self.seed]);
        let [x, y, wide, high] = s.words;
        set(16, &[0.5 + x * h / w, 0.5 - y, wide * h / w, high]);
        // One more symbol goes on both sides of the main one.
        let mut shown = vec![&self.symbol];
        match &self.others[..] { [one] => shown.extend([one, one]), more => shown.extend(more) }
        for n in 0..4 {
            let (i, all) = (symbol(shown[n % shown.len()]).unwrap_or(0), &CATALOG.art);
            set(20 + n * 4, &[(i % all.cols) as f64, (i / all.cols) as f64, all.cols as f64, all.rows as f64]);
        }
        set(36, &[self.size, (self.light * (1. + 0.4 * growth)).min(1.), self.from, 1., if protect { self.calm } else { 0. },
            self.place, self.grain, self.kind.round(), self.rise, 0.]);
        out
    }
}
