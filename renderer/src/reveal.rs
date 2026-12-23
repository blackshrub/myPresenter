//! Timing for audience text. Shape once at the final size, then animate the glyph quads.
//! The entire cue has a fixed clock. Extra words narrow the stagger instead of delaying the song.
use crate::{Draw, Drawing, LyricMotion, Slide, SlugInstance, Source, text::{Placed, join_hyphens}};
use parley::Layout;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum TextGroup {
    Fade,
    Rise,
    Line,
    Word,
    Character,
    FocusCharacters,
    FocusWords,
    PopWords,
    WaveCharacters,
    SlideLines,
    ZoomLines,
    LightSweep,
    UnveilLines,
    CurtainLines,
    GatherLines,
    CascadeLetters,
    SwingWords,
    BounceWords,
    FoldWords,
    ScatterLetters,
    ElasticLines,
}

/// All glyphs in a word or line scale about the same point, even across font runs.
#[derive(Clone, Copy, Default)]
pub(super) struct Group {
    step: usize,
    accent: u8,
    anchor: [f32; 2],
    from: Option<[f32; 3]>,
    delay: f32,
    left: f32,
    right: f32,
    middle: f32,
    em: f32,
    alternate: bool,
}

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum TextOrder {
    #[default]
    Start,
    Center,
    End,
}

impl TextOrder {
    // For even counts, both middle groups start together. A single group never waits.
    fn delay(self, index: usize, count: usize) -> f32 {
        if count <= 1 { return 0.; }
        let last = count - 1;
        match self {
            Self::Start => index as f32 / last as f32,
            Self::End => (last - index) as f32 / last as f32,
            Self::Center => ((2 * index).abs_diff(last) / 2) as f32 / (last / 2).max(1) as f32,
        }
    }
}

// The previous text leaves by 18%, groups start at 12–52%, all land by the deadline.
// The very short overlap covers a cut without displaying two readable sets of lyrics.
const OUT: f32 = 0.18;
const IN: f32 = 0.12;
const SPREAD: f32 = 0.40;
const RISE: f32 = 0.012;

pub(super) fn smooth(t: f32) -> f32 {
    let t = t.clamp(0., 1.);
    t * t * (3. - 2. * t)
}

pub(super) fn outgoing(progress: f32) -> f32 {
    1. - smooth(progress / OUT)
}

pub(super) fn incoming(progress: f32) -> f32 {
    // Bring in the fixed band behind the text, too.
    smooth((progress - IN) / (OUT - IN))
}

// Clip both the quad and its sample coordinates. The glyph keeps its exact
// final shape at a moving edge (including outline, accents and shadow).
fn crop(glyph: &mut crate::SlugInstance, axis: usize, min: f32, max: f32) {
    let start = glyph.pos[axis];
    let size = glyph.size[axis];
    let a = ((min - start) / size).clamp(0., 1.);
    let b = ((max - start) / size).clamp(0., 1.);
    let delta = glyph.em[axis + 2] - glyph.em[axis];
    glyph.em[axis + 2] = glyph.em[axis] + b * delta;
    glyph.em[axis] += a * delta;
    glyph.pos[axis] += a * size;
    glyph.size[axis] *= b - a;
}

/// A held unit can span several stagger groups, or be only part of one.
struct Unit {
    text: String,
    groups: std::ops::Range<usize>,
    origin: [f32; 3],
}

#[derive(Default)]
pub(super) struct Track {
    pub continuity: u8,
    units: Vec<Unit>,
}

pub(super) struct Prepared {
    pub key: (u64, Option<u64>, TextGroup, TextOrder),
    pub current: Drawing,
    pub previous: Option<Drawing>,
    pub continuity: u8,
}

impl Prepared {
    /// Only holds and lingering exits need the old slide as individual glyphs.
    /// Reuse the static layer for every other exit.
    pub fn new(renderer: &mut crate::Renderer, slide: &Slide, previous: Option<&Slide>,
        group: TextGroup, order: TextOrder, w: u32, h: u32) -> Self {
        let continuity = slide.elements.iter().find_map(|e| match e {
            crate::Element::Text { style, .. } => style.lyric.as_ref().map(|m| m.continuity),
            _ => None,
        }).unwrap_or_default();
        let mut track = Track { continuity, ..Default::default() };
        let mut current = renderer.prepare_layer(slide, w, h, Some((group, order, &mut track)));
        let key = (slide.id, previous.map(|s| s.id), group, order);
        let previous = previous.filter(|_| matches!(continuity, 1 | 2 | 5)).and_then(|old| {
            let mut prior = Track { continuity, ..Default::default() };
            let mut drawing = renderer.prepare_layer(old, w, h, Some((TextGroup::Line, TextOrder::Start, &mut prior)));
            if continuity == 5 { return Some(drawing); }
            let mut held = false;
            for unit in track.units {
                // A chorus can repeat the same line twice. Prefer its current row,
                // and consume each old occurrence at most once.
                let closest = prior.units.iter().enumerate().filter(|(_, u)| u.text == unit.text)
                    .min_by_key(|(_, u)| ((u.origin[1] - unit.origin[1]).abs() * w as f32
                        + (u.origin[0] - unit.origin[0]).abs()) as u64);
                let Some((index, _)) = closest else { continue; };
                let old = prior.units.swap_remove(index);
                for g in &mut drawing.groups[old.groups] { g.from = Some(old.origin); }
                let [x, y, size] = unit.origin;
                let scale = old.origin[2] / size.max(1.);
                let transform = [old.origin[0] - x * scale, old.origin[1] - y * scale, scale];
                for g in &mut current.groups[unit.groups] { g.from = Some(transform); }
                held = true;
            }
            held.then_some(drawing)
        });
        Self { key, current, previous, continuity }
    }

    pub fn outgoing(&self, progress: f32) -> Option<Drawing> {
        let old = self.previous.as_ref()?;
        let linger = self.continuity == 5;
        if progress >= if linger { 0.4 } else { OUT } { return None; }
        let mut frame = old.clone();
        for glyph in frame.slugs.iter_mut().chain(&mut frame.shadows) {
            let g = old.groups.get(glyph.glyph[3].wrapping_sub(1) as usize);
            let fade = if g.is_some_and(|g| g.from.is_some()) {
                0. // The incoming frame already draws the held glyph.
            } else if linger && g.is_some_and(|g| g.delay == 1. || g.accent > 0 || old.groups.len() == 1) {
                1. - smooth((progress - 0.1) / 0.3)
            } else { outgoing(progress) };
            for c in &mut glyph.color { *c *= fade; }
        }
        fade_quads(&mut frame, outgoing(progress));
        Some(frame)
    }
}

pub(super) fn fade_quads(frame: &mut Drawing, alpha: f32) {
    for (source, q) in &mut frame.quads {
        if !matches!(source, Source::Shadow) {
            for c in &mut q.color { *c *= alpha; }
        }
    }
}

fn scale_about(glyph: &mut SlugInstance, pivot: [f32; 2], scale: f32) {
    for (i, center) in pivot.into_iter().enumerate() {
        glyph.pos[i] += (center - glyph.pos[i]) * (1. - scale);
        glyph.size[i] *= scale;
    }
}

/// Match against the actual shaped text. Balanced wrapping can introduce
/// breaks even inside an unspaced script. Keep byte offsets in that source.
fn accent_range(text: &str, phrase: &str) -> Option<std::ops::Range<usize>> {
    let phrase = join_hyphens(phrase.trim());
    if phrase.is_empty() { return None; }
    if let Some(start) = text.find(phrase.as_ref()) { return Some(start..start + phrase.len()); }
    let fold = |c: char| !c.is_whitespace() && c != '\u{2060}';
    let needle: String = phrase.chars().filter(|&c| fold(c)).flat_map(char::to_lowercase).collect();
    if needle.is_empty() { return None; }
    let mut source = String::new();
    let mut offsets = Vec::new();
    for (offset, c) in text.char_indices().filter(|&(_, c)| fold(c)) {
        source.extend(c.to_lowercase());
        offsets.resize(source.len(), offset..offset + c.len_utf8());
    }
    let i = source.find(&needle)?;
    Some(offsets[i].start..offsets[i + needle.len() - 1].end)
}

impl TextGroup {
    /// Use the renderer's actual wrapped lines and grapheme clusters. The visual glyph order
    /// can differ from reading order, for example in Arabic. A ligature and the diacritics
    /// of one cluster get the same start, including on a font fallback run.
    pub(super) fn assign(self, layout: &Layout<()>, placed: &mut [Placed], order: TextOrder,
        groups: &mut Vec<Group>, text: &str, lyric: Option<&LyricMotion>, mut track: Option<&mut Track>) {
        let hold = track.as_ref().map_or(0, |t| t.continuity);
        let accent = lyric.filter(|m| m.accent != 0)
            .and_then(|m| accent_range(text, &m.phrase).map(|r| (m.accent, r)));
        let mut step = 0;
        let by_character = matches!(self, Self::Character | Self::FocusCharacters | Self::WaveCharacters
            | Self::LightSweep | Self::CascadeLetters | Self::ScatterLetters);
        let by_word = matches!(self, Self::Word | Self::FocusWords | Self::PopWords
            | Self::BounceWords | Self::SwingWords | Self::FoldWords);
        let start_group = groups.len();
        let mut offset = 0;
        let mut clusters = Vec::new();
        for line in layout.lines() {
            clusters.clear();
            for run in line.runs() {
                for cluster in run.visual_clusters() {
                    let start = offset;
                    offset += cluster.glyphs().count();
                    let space = cluster.is_space_or_nbsp() || cluster.is_hard_line_break();
                    clusters.push((cluster.text_range(), start..offset, space, cluster.advance()));
                }
            }
            clusters.sort_unstable_by_key(|c| c.0.start);
            let mut first = true;
            let mut word = true;
            let line_start = groups.len();
            let mut word_start = 0;
            for (chars, glyph_range, space, advance) in &clusters {
                if *space {
                    word = true;
                    continue;
                }
                let Some(glyphs) = placed.get_mut(glyph_range.clone()) else { continue; };
                let Some(g) = glyphs.first() else { continue; };
                let accent = accent.as_ref().filter(|(_, r)| r.start < chars.end && chars.start < r.end)
                    .map_or(0, |(accent, _)| *accent);
                let next = first || by_character || (by_word && word);
                let split = first || (hold == 1 && word);
                if next { step += 1; }
                if next || split || groups.last().is_some_and(|g| g.accent != accent) {
                    groups.push(Group {
                        step: step - 1, accent,
                        delay: 0., left: g.x, right: g.x + advance, middle: g.y - 0.35 * g.size,
                        em: g.size, alternate: step % 2 == 0, ..Default::default()
                    });
                }
                let index = groups.len() - 1;
                if matches!(hold, 1 | 2) && let Some(track) = track.as_mut() {
                    if split {
                        word_start = chars.start;
                        track.units.push(Unit { text: String::new(), groups: index..index+1,
                            origin: [g.x, g.y, g.size] });
                    }
                    let unit = track.units.last_mut().unwrap();
                    unit.groups.end = index + 1;
                    if let Some(part) = text.get(word_start..chars.end) {
                        unit.text.push_str(part);
                        word_start = chars.end;
                    }
                }
                word = false;
                first = false;
                groups[index].left = groups[index].left.min(g.x);
                groups[index].right = groups[index].right.max(g.x + advance);
                for g in glyphs {
                    g.reveal = index as u32 + 1; // Zero is stationary text on the same layer.
                }
            }
            let marked = groups[line_start..].iter().filter(|g| g.accent != 0);
            let left = marked.clone().map(|g| g.left).reduce(f32::min);
            let right = marked.map(|g| g.right).reduce(f32::max);
            if let (Some(l), Some(r)) = (left, right) {
                for g in &mut groups[line_start..] { g.anchor = [l, r]; }
            }
        }
        // Splitting out an accent or a held word must not change the entrance
        // timing, pivot or clipping window of its parent word or line.
        let count = step;
        for run in groups[start_group..].chunk_by_mut(|a,b| a.step == b.step) {
            let i = run[0].step;
            let left = run.iter().map(|g| g.left).reduce(f32::min).unwrap();
            let right = run.iter().map(|g| g.right).reduce(f32::max).unwrap();
            let mut delay = order.delay(i, count);
            if self == Self::ScatterLetters && count > 1 {
                delay = 0.35 * delay + 0.65 * ((i * 37 + 19) % 97) as f32 / 96.;
            }
            for g in run { g.delay = delay; g.left = left; g.right = right; }
        }
    }

    pub(super) fn frame(self, base: &Drawing, progress: f32, height: u32, continuity: u8) -> Drawing {
        let mut frame = base.clone();
        let focus = matches!(self, Self::FocusCharacters | Self::FocusWords);
        let spread = if focus { 0.56 } else { SPREAD };
        let mut glow = Vec::new();
        let ink = frame.slugs.len();
        for (i, glyph) in frame.slugs.iter_mut().chain(&mut frame.shadows).enumerate() {
            let index = glyph.glyph[3].wrapping_sub(1);
            let Some(group) = base.groups.get(index as usize) else { continue; };
            if let Some([dx, dy, scale]) = group.from {
                let u = 1. - smooth((progress - 0.1) / 0.65);
                for (axis, shift) in [dx, dy].into_iter().enumerate() {
                    glyph.pos[axis] += (shift + (scale - 1.) * glyph.pos[axis]) * u;
                    glyph.size[axis] *= 1. + (scale - 1.) * u;
                }
                continue;
            }
            let t = if continuity == 3 {
                // Dissolve the words as one phrase. Keep the short outgoing
                // window even when the background continues its long blend.
                (progress - IN) / 0.45
            } else if matches!(self, Self::Fade | Self::Rise) {
                (progress - 0.30) / 0.70
            } else {
                (progress - IN - spread * group.delay) / (1. - IN - spread)
            }.clamp(0., 1.);
            // Let the selected phrase come into focus just ahead of the beat.
            let t = match group.accent {
                2 => 1. - (1. - t).powi(2),
                5 => (t / 0.52).min(1.),
                _ => t,
            };
            if t == 0. && self != Self::LightSweep {
                glyph.size = [0.; 2];
                continue;
            }
            if t == 1. && group.accent == 0 { continue; }
            let u = 1. - t;
            let em = group.em;
            let mut opacity = smooth(t);
            let cx = (group.left + group.right) * 0.5;
            match self {
                Self::LightSweep => {
                    // Start with the whole lyric readable, then bring the ink up to full light.
                    glyph.motion[0] = 0.045 * em * 4. * opacity * (1. - opacity);
                    opacity = smooth((progress - IN) / 0.12) * (0.38 + 0.62 * smooth(t / 0.6));
                }
                Self::UnveilLines => {
                    let half = ((group.right - group.left) * 0.5 + em) * opacity;
                    crop(glyph, 0, cx - half, cx + half);
                    opacity = smooth(t / 0.22);
                }
                Self::CurtainLines => {
                    let edge = group.middle + 0.85 * em;
                    glyph.pos[1] += 1.6 * em * u.powi(3);
                    crop(glyph, 1, f32::NEG_INFINITY, edge);
                    opacity = smooth(t / 0.38);
                }
                Self::GatherLines => {
                    glyph.pos[0] += (glyph.pos[0] + glyph.size[0] * 0.5 - cx) * 0.18 * u * u;
                }
                Self::CascadeLetters => {
                    glyph.pos[1] -= em * 0.72 * u * u;
                    opacity = smooth(t / 0.78);
                }
                Self::SwingWords => {
                    let angle = if group.alternate { 0.24 } else { -0.24 } * u * u * (1. - 2. * t);
                    let (sn, cs) = angle.sin_cos();
                    let x = glyph.pos[0] - cx;
                    let y = glyph.pos[1] - group.middle;
                    glyph.pos = [cx + x * cs - y * sn, group.middle + x * sn + y * cs + em * 0.28 * u * u];
                    glyph.motion[1] = angle;
                    opacity = smooth(t / 0.5);
                }
                Self::BounceWords => {
                    glyph.pos[1] -= em * 0.52 * (t * std::f32::consts::TAU).sin().abs() * u * u;
                    opacity = smooth(t / 0.28);
                }
                Self::FoldWords => {
                    let scale = 1. - u * u * (1. - 1.8 * t);
                    glyph.pos[1] += (group.middle + 0.36 * em - glyph.pos[1]) * (1. - scale);
                    glyph.size[1] *= scale;
                    opacity = smooth(t / 0.4);
                }
                Self::ScatterLetters => {
                    glyph.pos[1] += if group.alternate { 0.35 } else { -0.35 } * em * u * u;
                    opacity = smooth(t / 0.72);
                }
                Self::ElasticLines => {
                    let scale = 1. - 0.45 * u * u * (1. - 3. * t);
                    glyph.pos[0] += (cx - glyph.pos[0]) * (1. - scale);
                    glyph.size[0] *= scale;
                    opacity = smooth(t / 0.45);
                }
                Self::Line => glyph.pos[1] += RISE * height as f32 * u.powi(3),
                Self::Word => glyph.pos[1] += RISE * 0.5 * height as f32 * u.powi(3),
                Self::Character | Self::Fade => {}
                Self::Rise => glyph.pos[1] += 0.015 * height as f32 * u.powi(3),
                Self::FocusCharacters | Self::FocusWords => {
                    glyph.motion[0] = 0.16 * em * (1. - opacity);
                    opacity = smooth(t / 0.68);
                }
                Self::WaveCharacters => {
                    glyph.pos[1] += em * u * u * (0.42 - 1.6 * t);
                    opacity = smooth(t / 0.56);
                }
                Self::SlideLines => {
                    glyph.pos[0] += if group.alternate { 0.9 } else { -0.9 } * em * u * u;
                }
                Self::PopWords | Self::ZoomLines => {
                    let scale = if self == Self::PopWords {
                        opacity = smooth(t / 0.48);
                        1. - 0.32 * u * u * (1. - 2.4 * t).powi(2)
                    } else {
                        1. - 0.12 * u * u
                    };
                    scale_about(glyph, [cx, group.middle], scale);
                }
            }
            if continuity == 3 {
                // Share one opacity curve while retaining the selected entrance geometry.
                opacity = smooth(t);
            } else if continuity == 4 {
                scale_about(glyph, [cx, group.middle], 1. - 0.12 * u * u);
            } else if continuity == 6 {
                glyph.pos[1] += 0.42 * em * u * u;
            }
            // A bounded pulse reaches zero with zero velocity by the deadline,
            // even for the last delayed word. Keep shadow and outline registered.
            let pulse = smooth(t / 0.62) * smooth((1. - progress) / 0.28);
            let [l, r] = group.anchor;
            let pivot = [(l + r) * 0.5, group.middle];
            match group.accent {
                1 if i < ink && pulse > 0. => {
                    let mut halo = *glyph;
                    halo.color = halo.color.map(|c| c * 0.78 * opacity * pulse);
                    halo.motion[0] = 0.105 * em;
                    glow.push(halo);
                }
                2 => {
                    glyph.motion[0] = glyph.motion[0].max(0.065 * em * u * u);
                    opacity = smooth(t / 0.74);
                }
                3 => scale_about(glyph, pivot, 1. + 0.045 * pulse),
                4 if i < ink => {
                    let x = (glyph.pos[0] + glyph.size[0] * 0.5 - l) / (r - l).max(1.);
                    let beam = smooth(1. - ((1.6 * t - 0.3 - x) / 0.42).abs()) * smooth((1. - t) / 0.18);
                    let alpha = glyph.color[3];
                    for (channel, tint) in glyph.color[..3].iter_mut().zip([1., 0.79, 0.38]) {
                        *channel += (alpha * tint - *channel) * beam * 0.8;
                    }
                }
                6 => {
                    glyph.pos[1] -= 0.065 * em * pulse;
                    scale_about(glyph, pivot, 1. + 0.018 * pulse);
                }
                _ => {}
            }
            for channel in &mut glyph.color { *channel *= opacity; }
        }
        if !glow.is_empty() {
            let index = frame.draws.iter().position(|d| matches!(d, Draw::Slug(_))).unwrap_or(0);
            frame.draws.insert(index, Draw::Slug(ink..ink + glow.len()));
            frame.slugs.extend(glow);
        }
        frame
    }
}

/// Transform the cached layer around the actual lines, including lower thirds. Keep
/// the text inside the output and stop short of the edges for glyph overhang.
pub(super) fn motion_rect(lines: &[[f32; 5]], width: u32, height: u32, scale: f32, dy: f32) -> [f32; 4] {
    let (w, h) = (width as f32, height as f32);
    if lines.is_empty() { return [0., 0., w, h]; }
    let (mut x0, mut y0, mut x1, mut y1) = (w, h, 0f32, 0f32);
    for &[left, top, right, bottom, size] in lines {
        let pad = 0.12 * size;
        x0 = x0.min(left - pad);
        y0 = y0.min(top - pad);
        x1 = x1.max(right + pad);
        y1 = y1.max(bottom + pad);
    }
    let (cx, cy) = ((x0 + x1) / 2., (y0 + y1) / 2.);
    let safe = (cx.min(w - cx) / (cx - x0).max(1.)).min(cy.min(h - cy) / (cy - y0).max(1.));
    let scale = scale.min(safe.max(1.));
    let shift = (dy * h).clamp(-y0.max(0.), (h - y1).max(0.));
    [cx * (1. - scale), cy * (1. - scale) + shift, w * scale, h * scale]
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::text::{FontSpec, Text};

    fn starts(s: &str, width: f32, group: TextGroup) -> Vec<f32> {
        let mut text = Text::new(
            include_bytes!("../../assets/fonts/NotoSans-Regular.ttf").to_vec(),
            false,
        );
        let spec = FontSpec {
            family: "Noto Sans",
            bold: false,
            italic: false,
            align: parley::Alignment::Center,
        };
        let layout = text.fit(s, 32., width, 800., true, None, &spec);
        let mut placed = text.placed(&layout, [0., 0.]);
        let mut groups = Vec::new();
        group.assign(&layout, &mut placed, TextOrder::Start, &mut groups, s, None, None);
        placed
            .into_iter()
            .filter_map(|g| text.slug_glyph(&g.font, g.id, 0.).map(|_| groups[g.reveal as usize - 1].delay))
            .collect()
    }

    #[test]
    fn accents_preserve_shaped_byte_ranges() {
        for (source, phrase, actual) in [
            ("Besar kasih-\u{2060}Mu", "Kasih-Mu", "kasih-\u{2060}Mu"),
            ("Di sisimu\nselalu", "sisimu selalu", "sisimu\nselalu"),
            ("主啊祢\n是我神", "祢是我", "祢\n是我"),
            ("Слава БОГУ", "Богу", "БОГУ"),
            ("يا رب المجد", "رب", "رب"),
        ] {
            assert_eq!(&source[accent_range(source, phrase).unwrap()], actual);
        }
        assert_eq!(accent_range("Amin", ""), None);
        assert_eq!(accent_range("Amin", "Alfa"), None);
    }

    #[test]
    fn order_and_motion_respect_pairs_and_screen_edges() {
        let order = |n, o: TextOrder| (0..n).map(|i| o.delay(i, n)).collect::<Vec<_>>();
        assert_eq!(order(1, TextOrder::End), [0.]);
        assert_eq!(order(3, TextOrder::End), [1., 0.5, 0.]);
        assert_eq!(order(2, TextOrder::Center), [0., 0.]);
        assert_eq!(order(4, TextOrder::Center), [1., 0., 0., 1.]);
        assert_eq!(order(5, TextOrder::Center), [1., 0.5, 0., 0.5, 1.]);
        let edge = [[0., 60., 100., 100., 5.]];
        assert_eq!(motion_rect(&edge, 100, 100, 1.07, 0.), [0., 0., 100., 100.]);
        assert_eq!(motion_rect(&edge, 100, 100, 1., 0.05), [0., 0., 100., 100.]);
        let [_, top, _, height] = motion_rect(&edge, 100, 100, 0.95, 0.);
        assert!((top + height * 0.8 - 80.).abs() < 0.001);
    }

    #[test]
    fn entrances_follow_shaping_spaces_and_wrapped_lines() {
        use TextGroup::*;
        let words = "Ab  CD\nEF";
        assert_eq!(starts(words, 600., Line), [0., 0., 0., 0., 1., 1.]);
        assert_eq!(starts(words, 600., Word), [0., 0., 0.5, 0.5, 1., 1.]);
        assert_eq!(starts(words, 600., Character), [0., 0.2, 0.4, 0.6, 0.8, 1.]);
        for (effect, unit) in [(FocusCharacters, Character), (WaveCharacters, Character),
            (FocusWords, Word), (PopWords, Word), (SlideLines, Line), (ZoomLines, Line)] {
            assert_eq!(starts(words, 600., effect), starts(words, 600., unit));
        }
        assert_eq!(starts("Ab CD", 60., Line), [0., 0., 1., 1.]);
        let accent = starts("x\u{301}Z", 600., Character);
        assert_eq!(accent.last(), Some(&1.));
        assert!(accent[..accent.len() - 1].iter().all(|&t| t == 0.));
        assert_eq!(starts("A", 600., Character), [0.]);
        assert!(starts("  ", 600., Word).is_empty());
    }
}
