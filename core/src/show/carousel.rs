//! Lyrics in a vertical column. The verse on air keeps its own place and size. The verse before it
//! stays above and the next one waits below, small and dim, fading toward the edges. A cue rolls
//! the column by one verse: the same text travels from place to place and is never drawn twice.
//! What does not move (shapes, fixed text, a box behind the lyric) stays where it is.
use super::*;
use renderer::{TextBlock, Verse};

/// One roll, when the operator sets no duration. Most of the way takes under half of it.
const ROLL_SECS: f64 = 0.9;
/// Spring rate times duration. At the end the spring is within a thousandth of its goal.
const RATE: f64 = 9.2;
/// Size of a neighbour, and the space to it in text sizes of the verse on air. The space gives way
/// on a crowded screen, but never below the second number.
const SMALL: f32 = 0.65;
const GAP: [f32; 2] = [1.5, 1.];
/// The most a neighbour shows, in its text sizes: four lines.
const TALL: f32 = 5.2;
/// The part of the height a neighbour keeps free at the edge of the screen.
const MARGIN: f32 = 0.04;
/// How strong the first and the last line of a neighbour are, as parts of the opacity the operator
/// set. The next verse is a little stronger: it is the one people are about to sing.
const ABOVE: [f32; 2] = [0.45, 0.9];
const BELOW: [f32; 2] = [1., 0.52];
/// The opacity of the neighbours, in percent as the eye sees it, when nobody set another.
const AROUND: u32 = 35;

pub(super) fn secs(ms: u32) -> f64 {
    if ms == 0 { ROLL_SECS } else { ms.clamp(100, 10000) as f64 / 1000. }
}

/// How a carousel moves and looks on one screen.
#[derive(Clone, Copy)]
pub(super) struct Roll {
    secs: f64,
    /// The opacity of the neighbours, 0..1 as the eye sees it.
    around: f32,
}

/// How far a roll is after `t` seconds: a critically damped spring, quick at first, soft at the end.
fn eased(t: f64, secs: f64) -> f32 {
    if t >= secs { return 1.; }
    let x = RATE * (t / secs).max(0.);
    (1. - (1. + x) * (-x).exp()) as f32
}

/// The place of a layer: x and y of its corner, its scale, the opacity of its first and last line,
/// and how far the lines before and after its cut are gone.
type Place = [f32; 7];
const ON_AIR: Place = [0., 0., 1., 1., 1., 0., 0.];

/// `block` drawn at `scale`, its middle on the row `middle`.
fn place(block: &TextBlock, scale: f32, middle: f32, [top, bottom]: [f32; 2]) -> Place {
    [block.anchor * (1. - scale), middle - scale * (block.top + block.bottom) / 2., scale, top, bottom, 0., 0.]
}

fn middle(block: &TextBlock, at: &Place) -> f32 {
    at[1] + at[2] * (block.top + block.bottom) / 2.
}

/// The space around `lead`, the verse on air: the same on both sides, and as wide as fits.
fn gap(lead: &TextBlock, above: Option<&TextBlock>, below: Option<&TextBlock>, height: f32) -> f32 {
    let small = |b: Option<&TextBlock>| b.map(|b| SMALL * (b.bottom - b.top).min(TALL * b.size) + MARGIN * height);
    let room = small(above).map_or(f32::MAX, |b| lead.top - b)
        .min(small(below).map_or(f32::MAX, |b| height - lead.bottom - b));
    room.clamp(GAP[1] * lead.size, GAP[0] * lead.size)
}

/// The place of a neighbour of `lead`, and the row that cuts it. It shows the lines next to `lead`
/// that fit whole, at least one.
fn beside(block: &TextBlock, lead: &TextBlock, gap: f32, above: bool, height: f32, around: f32) -> (Place, f32) {
    // The renderer blends in linear light.
    let light = |part: [f32; 2]| part.map(|v| (v * around).powf(2.2));
    let tall = SMALL * (block.bottom - block.top);
    let room = if above { lead.top } else { height - lead.bottom } - gap - MARGIN * height;
    let room = room.min(SMALL * TALL * block.size) / SMALL;
    let mut at = if above {
        place(block, SMALL, lead.top - gap - tall / 2., light(ABOVE))
    } else {
        place(block, SMALL, lead.bottom + gap + tall / 2., light(BELOW))
    };
    let breaks = &block.breaks;
    let cut = if block.bottom - block.top <= room {
        None
    } else if above {
        breaks.iter().find(|row| block.bottom - **row <= room).or(breaks.last())
    } else {
        breaks.iter().rfind(|row| **row - block.top <= room).or(breaks.first())
    };
    if cut.is_some() { at[if above { 5 } else { 6 }] = 1.; }
    (at, cut.copied().unwrap_or_default())
}

/// A slide in the two layers of a carousel.
#[derive(Clone)]
struct Parts {
    /// Which verse of the song: the same slide sung again is another one.
    key: u64,
    words: renderer::Slide,
    still: renderer::Slide,
}

impl Parts {
    fn still(&self) -> Option<renderer::Slide> {
        (!self.still.elements.is_empty()).then(|| self.still.clone())
    }
}

struct Row {
    key: u64,
    words: renderer::Slide,
    block: TextBlock,
    /// The rows of the layer that cut it above and below, when its place hides lines there.
    cut: [f32; 2],
    goal: Place,
    from: Place,
    speed: [f32; 7],
    since: f64,
    leaving: bool,
}

impl Row {
    /// Place and speed at clock time `now`.
    fn at(&self, now: f64, secs: f64) -> (Place, [f32; 7]) {
        let t = now - self.since;
        if t >= secs { return (self.goal, [0.; 7]); }
        let t = t.max(0.);
        let (mut at, mut speed) = (self.goal, [0.; 7]);
        for i in 0..7 {
            // A verse on its way out is gone before another one takes its place.
            let rate = RATE / secs * if self.leaving && (i == 3 || i == 4) { 2. } else { 1. };
            let off = (self.from[i] - self.goal[i]) as f64;
            let push = self.speed[i] as f64 + rate * off;
            let fall = (-rate * t).exp();
            at[i] += ((off + push * t) * fall) as f32;
            speed[i] = ((push - rate * (off + push * t)) * fall) as f32;
        }
        (at, speed)
    }

    fn send(&mut self, goal: Place, now: f64, secs: f64, leaving: bool) {
        (self.from, self.speed) = self.at(now, secs);
        (self.goal, self.since, self.leaving) = (goal, now, leaving);
    }
}

/// The column of one output.
pub(super) struct Column {
    take: u64,
    secs: f64,
    since: f64,
    rows: Vec<Row>,
    on: Parts,
    /// The verse on air before this one, while its still layer and backdrop give way.
    was: Option<Parts>,
}

/// What a frame draws for a column.
#[derive(Default)]
pub(super) struct Shown {
    pub verses: Vec<Verse>,
    pub still: Option<renderer::Slide>,
    /// After another verse: its still layer, and how far the change is.
    pub still_before: Option<renderer::Slide>,
    pub after: Option<f32>,
    /// The words the backdrop sits behind, now and before.
    pub words: Option<renderer::Slide>,
    pub words_before: Option<renderer::Slide>,
}

impl Column {
    /// Sends every verse to its place for `on` and its neighbours.
    fn roll(&mut self, on: Parts, beside_on: [Option<Parts>; 2], alone: bool, height: f32, take: u64, since: f64, Roll { secs, around }: Roll, r: &mut Renderer) {
        let mut block = |words: &renderer::Slide| match self.rows.iter().find(|v| v.words.id == words.id) {
            Some(row) => Some(row.block.clone()),
            None => r.text_block(words),
        };
        let Some(lead) = block(&on.words) else {
            // A blank: the column fades where it stands.
            for row in self.rows.iter_mut().filter(|v| !v.leaving) {
                let mut goal = row.goal;
                (goal[3], goal[4]) = (0., 0.);
                row.send(goal, since, secs, true);
            }
            if on.key != self.on.key {
                self.was = Some(std::mem::replace(&mut self.on, on));
                self.since = since;
            }
            (self.take, self.secs) = (take, secs);
            return;
        };
        let mut goals = vec![(on.key, on.words.clone(), lead.clone(), ON_AIR, 0.)];
        let next = beside_on.map(|p| p.and_then(|p| Some((block(&p.words)?, p))));
        let gap = gap(&lead, next[0].as_ref().map(|n| &n.0), next[1].as_ref().map(|n| &n.0), height);
        for (n, above) in next.into_iter().zip([true, false]) {
            if let Some((b, p)) = n {
                let (at, cut) = beside(&b, &lead, gap, above, height, around);
                goals.push((p.key, p.words, b, at, cut));
            }
        }
        // How far this cue moves the column: as far as a verse that is there before and after it.
        let standing = |key: u64| self.rows.iter().find(|v| v.key == key && !v.leaving);
        let moved = |key: u64| Some((goals.iter().find(|g| g.0 == key)?, standing(key)?))
            .map(|(goal, row)| middle(&goal.2, &goal.3) - middle(&row.block, &row.goal));
        let first = self.rows.is_empty();
        let slot = if alone {
            let old = standing(self.on.key).map_or(0., |v| v.block.bottom - v.block.top);
            (lead.bottom - lead.top).max(old) + GAP[1] * lead.size
        } else {
            middle(&lead, &beside(&lead, &lead, gap, false, height, around).0) - middle(&lead, &ON_AIR)
        };
        let travel = moved(on.key).or_else(|| moved(self.on.key)).unwrap_or(if first { -0.3 * slot } else { -slot });
        let small = if alone { 1. } else { SMALL };
        for row in &mut self.rows {
            if row.leaving || goals.iter().any(|g| g.0 == row.key) { continue; }
            let scale = row.goal[2].min(small);
            let mut goal = place(&row.block, scale, middle(&row.block, &row.goal) + travel, [0.; 2]);
            goal[5..].copy_from_slice(&row.goal[5..]);
            row.send(goal, since, self.secs, true);
        }
        for (key, words, block, goal, cut) in goals {
            if let Some(row) = self.rows.iter_mut().find(|v| v.key == key) {
                if row.goal != goal || row.leaving { row.send(goal, since, self.secs, false); }
                (row.words, row.block) = (words, block);
                for i in 0..2 { if goal[5 + i] > 0. { row.cut[i] = cut; } }
                continue;
            }
            // A verse nobody saw coming starts behind the one it overtakes.
            let jump = !first && !alone && goal == ON_AIR;
            let scale = if jump { small } else { goal[2] };
            let start = middle(&block, &goal) - travel * if jump { 1.4 } else { 1. };
            let mut from = place(&block, scale, start, [0.; 2]);
            from[5..].copy_from_slice(&goal[5..]);
            self.rows.push(Row { key, words, block, cut: [cut; 2], goal, from, speed: [0.; 7], since, leaving: false });
        }
        if on.key != self.on.key {
            self.was = Some(std::mem::replace(&mut self.on, on));
            self.since = since;
        } else {
            self.on = on;
        }
        (self.take, self.secs) = (take, secs);
    }

    fn shown(&mut self, screen: &Screen, now: f64, alone: bool, opacity: f32) -> Shown {
        let (w, h) = (screen.width as f32, screen.height as f32);
        let progress = eased(now - self.since, self.secs);
        if progress >= 1. { self.was = None; }
        self.rows.retain(|v| !v.leaving || now - v.since < self.secs);
        // Without neighbours the lyric rolls behind a window as high as itself.
        let window = if alone {
            let text = |p: &Parts| self.rows.iter().find(|v| v.key == p.key).map(|v| [v.block.top, v.block.bottom, v.block.size]);
            let [mut top, mut bottom, size] = text(&self.on).unwrap_or([0., h, 0.]);
            if let Some([t, b, _]) = self.was.as_ref().and_then(text) { (top, bottom) = (top.min(t), bottom.max(b)); }
            [top - 0.75 * size, bottom + 0.75 * size, 0.5 * size]
        } else { [0., h, 0.] };
        let mut verses: Vec<_> = self.rows.iter().map(|row| {
            let ([x, y, scale, top, bottom, over, under], _) = row.at(now, self.secs);
            // The opacity runs over the lines that show.
            let rows = [row.block.top + over * (row.cut[0] - row.block.top), row.block.bottom + under * (row.cut[1] - row.block.bottom)]
                .map(|v| y + scale * v);
            let cut = [over, under].map(|v| v > 0.002);
            // At rest the cut is sharp. On the way the hidden lines fade over their whole height.
            let sharp = 0.25 * row.block.size * scale;
            let spread = |hidden: f32, tall: f32| if hidden > 0.002 { (1. - hidden).max(0.) * tall.max(0.) * scale } else { 0. };
            let spread = spread(over, row.cut[0] - row.block.top).max(spread(under, row.block.bottom - row.cut[1]));
            let feather = if alone { window[2] } else { sharp + spread };
            Verse {
                slide: row.words.clone(),
                rect: [x, y, w * scale, h * scale],
                rows,
                opacity: [top, bottom].map(|v| v.clamp(0., 1.) * opacity),
                window: if alone { [window[0], window[1]] } else {
                    [if cut[0] { y + scale * row.cut[0] - spread } else { -feather }, if cut[1] { y + scale * row.cut[1] + spread } else { h + feather }]
                },
                feather,
                beyond: if alone { [0.; 2] } else { [over, under].map(|v| (1. - v).clamp(0., 1.)) },
            }
        }).filter(|v| v.opacity.iter().any(|a| *a > 0.002)).collect();
        verses.sort_by(|a, b| a.opacity[1].total_cmp(&b.opacity[1]));
        Shown {
            verses,
            still: self.on.still(),
            still_before: self.was.as_ref().and_then(Parts::still),
            after: self.was.as_ref().map(|_| progress),
            words: Some(self.on.words.clone()),
            words_before: self.was.as_ref().map(|p| p.words.clone()),
        }
    }
}

impl Show {
    /// How the column rolls, when the slide on air is a carousel on `screen`.
    pub(super) fn carousel(&self, screen: &Screen) -> Option<Roll> {
        let slide = self.on_air()?;
        if screen.stage || self.stage_only || self.reading.0.is_some() || has_picture(slide) { return None; }
        let motion = |look: &Look| {
            let local = look.screens.iter().find(|s| s.screen_id == screen.id).and_then(|s| s.design.as_ref()?.motion.as_ref());
            let (entrance, ms, around) = local.map_or((look.entrance, look.entrance_duration_ms.unwrap_or(0), look.around_opacity),
                |m| (m.entrance, m.duration_ms, m.around_opacity));
            (entrance == Entrance::Carousel).then(|| Roll { secs: secs(ms), around: around.unwrap_or(AROUND).min(100) as f32 / 100. })
        };
        let taken = motion(self.animation.as_deref()?)?;
        let now = self.restyled.as_deref().and_then(motion).unwrap_or(taken);
        Some(Roll { around: now.around, ..taken })
    }

    /// An edited preset is on air at once, but its motion waits for the next cue. The opacity of the
    /// neighbours shows all the time, so the lyric on air takes it with the rest of the preset.
    pub(super) fn restyle_column(&mut self) {
        self.restyled = self.on_air().and_then(|slide| self.animation_for(&self.presentation, slide));
    }

    /// The verses around the one on air: the one sung before it, also after a jump, and the one
    /// that Next brings. A blank or a picture there leaves its place empty.
    fn beside(&self) -> [Option<usize>; 2] {
        let p = &self.presentation;
        let lyric = |i: &usize| self.slide_at(*i).is_some_and(|s| kind(p, s) == Some(Kind::Lyrics) && !has_picture(s)
            && s.elements.iter().any(|e| matches!(e, ModelElement::Text(t) if !t.text.trim().is_empty()))
            && !s.actions.iter().any(|a| matches!(a, Action::SlideDestination { stage_only: true })));
        if !matches!(p.library.as_str(), "Song" | "SING") || !lyric(&self.index) { return [None; 2]; }
        let next = self.enabled_from(self.index as isize + 1, 1);
        let before = self.came_from.filter(|i| Some(*i) != next && *i != self.index)
            .or_else(|| self.enabled_from(self.index as isize - 1, -1));
        [before.filter(lyric), next.filter(lyric)]
    }
}

/// A camera feed shows one lyric at a time, so no other verse covers the picture.
fn alone(screen: &Screen) -> bool {
    song::broadcast_feed(screen)
}

impl Cache {
    fn parts(&mut self, show: &Show, screen: &Screen, slide: &Slide, key: u64, now: f64) -> Parts {
        let look = show.look.as_deref();
        let template = Show::look_theme(look, screen, show.style_revision, show.card_text(Some(now)));
        let plain = Show::plain_for(look, screen);
        let mut part = |part| self.slide_part(slide, show.layer_revision(), screen, template, plain, part).0;
        let (mut words, mut still) = (part(slides::Part::Words), part(slides::Part::Still));
        if let Some(percent) = slides::minimum_text(&mut words, template.and_then(|t| t.design)) {
            words.id = super::key((words.id, percent));
        }
        // A box drawn behind the lyric stays in place and changes size with the verse on air.
        let boxed = |s: &renderer::Style| s.band[3] > 0. && s.band_mode != renderer::BandMode::Glass;
        let mut boxes = Vec::new();
        for e in &mut words.elements {
            if !matches!(e, Element::Text { style, .. } if boxed(style)) { continue; }
            let mut only = e.clone();
            if let Element::Text { style, .. } = &mut only {
                (style.fill[3], style.outline[3], style.shadow[3]) = (0., 0., 0.);
            }
            boxes.push(only);
            if let Element::Text { style, .. } = e { style.band[3] = 0.; }
        }
        if !boxes.is_empty() {
            still.elements.extend(boxes);
            still.id = super::key((still.id, words.id));
            words.id = super::key((words.id, "no box"));
        }
        Parts { key, words, still }
    }

    fn verse(&mut self, show: &Show, screen: &Screen, index: usize, now: f64) -> Option<Parts> {
        let slide = show.slide_at(index)?;
        let key = super::key((&show.presentation.id, &slide.id, occurrence_at(&show.order, index)));
        Some(self.parts(show, screen, slide, key, now))
    }

    /// The carousel of `screen` this frame. `roll`: how a cue moves it, or None when the slide on
    /// air is not a carousel there. Then the old column leaves with the transition, `leaving` of it left.
    pub(super) fn column(&mut self, show: &Show, screen: &Screen, roll: Option<Roll>, now: f64, leaving: f32, r: &mut Renderer) -> Option<Shown> {
        let id = super::key((&screen.id, screen.width, screen.height));
        let alone = alone(screen);
        let Some(roll) = roll else {
            let hold = show.stage_only && !show.cleared; // the audience keeps what it had
            let column = self.columns.get_mut(&id)?;
            if !hold && leaving <= 0. {
                self.columns.remove(&id);
                return None;
            }
            return Some(column.shown(screen, now, alone, if hold { 1. } else { leaving }));
        };
        let on = self.verse(show, screen, show.index, now)?;
        let [above, below] = if alone { [None; 2] } else { show.beside() };
        let next = [above, below].map(|i| i.and_then(|i| self.verse(show, screen, i, now)));
        // A picture of what comes later has no past and never moves the live column.
        let settled = !show.changed_at.is_finite();
        let kept = if settled { None } else { self.columns.remove(&id) };
        let mut column = kept.unwrap_or_else(|| Column {
            take: show.take, secs: roll.secs, since: show.changed_at, rows: Vec::new(), on: on.clone(), was: None,
        });
        // A cue counts from the press. A correction on air glides from now.
        let since = if column.take != show.take || column.rows.is_empty() { show.changed_at } else { now };
        column.roll(on, next, alone, screen.height as f32, show.take, since, roll, r);
        if column.rows.is_empty() { return None; }
        let shown = column.shown(screen, now, alone, 1.);
        if !settled { self.columns.insert(id, column); }
        Some(shown)
    }

    /// Draws ahead the verse on air after the next cue and the one it brings into view.
    pub(super) fn preload_verses(&mut self, show: &Show, screen: &Screen, out: &renderer::Output, now: f64, r: &mut Renderer) -> bool {
        if show.carousel(screen).is_none() { return false; }
        let mut from = show.index;
        for _ in 0..2 {
            let Some(i) = show.enabled_from(from as isize + 1, 1) else { break };
            from = i;
            if !show.slide_at(i).is_some_and(lyric_text) { continue; }
            let Some(parts) = self.verse(show, screen, i, now) else { break };
            r.preload(out, &parts.words);
            if !parts.still.elements.is_empty() { r.preload(out, &parts.still); }
        }
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn words(id: &str, text: &str) -> Slide {
        Slide {
            id: id.into(), enabled: true, size: [1920., 1080.],
            elements: vec![ModelElement::Text(model::TextBox {
                text: text.into(), rect: [96., 240., 1728., 600.], size: 90., color: [1.; 4], ..Default::default()
            })],
            ..Default::default()
        }
    }

    struct Booth { show: Show, screens: Vec<Screen>, cache: Cache, r: Renderer }

    fn booth(library: &str, slides: Vec<Slide>) -> Booth {
        let screens: Vec<_> = ["led", "Broadcast", "stage"].into_iter().map(|id| Screen {
            id: id.into(), name: id.into(), width: 1920, height: 1080, stage: id == "stage", ..Default::default()
        }).collect();
        let song = Presentation {
            id: "song".into(), library: library.into(),
            groups: vec![model::Group { id: "v".into(), slides, ..Default::default() }], ..Default::default()
        };
        let mut show = Show::new(&Library { screens: screens.clone(), ..Default::default() }, Arc::new(song), 1);
        // No moving background, so a frame at rest can be compared with the next.
        show.look = Some(Arc::new(Look {
            entrance: Entrance::Carousel,
            screens: vec![model::ScreenLook { screen_id: "led".into(), foreground: true, ..Default::default() }],
            ..Default::default()
        }));
        let r = Renderer::new(include_bytes!("../../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        Booth { show, screens, cache: Cache::default(), r }
    }

    fn song() -> Booth {
        booth("Song", ["one\nlight", "two\nlove", "three\ngrace", "four\npeace", "five\nhope"].iter().enumerate()
            .map(|(i, text)| words(&i.to_string(), text)).collect())
    }

    impl Booth {
        fn at(&mut self, screen: usize, now: f64) -> Frame {
            frame(&self.show, &self.screens[screen], now, 30., &mut self.cache, &mut self.r)
        }
        /// The first word, middle row and size of each verse, from top to bottom.
        fn column(&mut self, screen: usize, now: f64) -> Vec<(String, f32, f32)> {
            let mut rows: Vec<_> = self.at(screen, now).column.iter().map(|v| {
                let Element::Text { text, .. } = &v.slide.elements[0] else { panic!() };
                (text.split('\n').next().unwrap().to_lowercase(), (v.rows[0] + v.rows[1]) / 2., v.rect[2] / 1920.)
            }).collect();
            rows.sort_by(|a, b| a.1.total_cmp(&b.1));
            rows
        }
        fn names(&mut self, now: f64) -> Vec<String> {
            self.column(0, now).into_iter().map(|v| v.0).collect()
        }
    }

    #[test]
    fn the_operator_sets_how_strong_the_neighbours_are_and_an_edited_preset_glides_there_on_air() {
        let mut b = song();
        b.show.looks = Arc::new(b.show.look.iter().cloned().collect());
        b.show.go(1, 10.);
        // The strongest line of the previous, the current and the next verse.
        let strength = |b: &mut Booth, now: f64| {
            let mut rows = b.at(0, now).column;
            rows.sort_by(|a, b| a.rows[0].total_cmp(&b.rows[0]));
            rows.iter().map(|v| v.opacity[0].max(v.opacity[1])).collect::<Vec<_>>()
        };
        let set = |b: &mut Booth, v| {
            let look = Look { around_opacity: v, ..b.show.look.as_deref().unwrap().clone() };
            assert!(b.show.edit_look(look));
        };
        let usual = strength(&mut b, 20.);
        assert!((usual[2] - 0.35_f32.powf(2.2)).abs() < 1e-4 && usual[0] < usual[2] && usual[1] == 1.);
        set(&mut b, Some(80));
        let start = strength(&mut b, 21.);
        let later = strength(&mut b, 21.2);
        let end = strength(&mut b, 23.);
        assert!(start[2] < later[2] && later[2] < end[2] && end[1] == 1., "{start:?} {later:?} {end:?}");
        assert!((end[2] - 0.8_f32.powf(2.2)).abs() < 1e-4);
        set(&mut b, Some(0));
        strength(&mut b, 24.);
        assert_eq!(strength(&mut b, 26.), [1.]);
    }

    #[test]
    fn a_cue_rolls_one_column_without_a_jump_and_ends_where_a_fresh_output_starts() {
        let mut b = song();
        b.show.go(1, 10.);
        let before = b.column(0, 20.);
        assert_eq!(before.iter().map(|v| (v.0.as_str(), v.2)).collect::<Vec<_>>(), [("one", SMALL), ("two", 1.), ("three", SMALL)]);
        let still = b.at(0, 20.).drawn(&b.r);
        assert!(still.is_some() && still == b.at(0, 21.).drawn(&b.r), "a column at rest is not drawn again");
        b.show.go(2, 30.);
        assert_eq!(b.column(0, 30.), before);
        let mut last = before;
        for step in 1..=60 {
            let now = b.column(0, 30. + step as f64 / 60.);
            for (name, row, _) in &now {
                if let Some(old) = last.iter().find(|v| &v.0 == name) {
                    assert!(*row <= old.1 + 0.01 && old.1 - row < 60., "{name} moves up smoothly: {} to {row}", old.1);
                }
            }
            last = now;
        }
        assert_eq!(b.names(31.), ["two", "three", "four"]);
        let end = b.at(0, 32.).drawn(&b.r);
        b.cache = Cache::default();
        assert!(end == b.at(0, 33.).drawn(&b.r));
    }

    #[test]
    fn a_second_cue_during_the_roll_continues_from_where_the_column_is() {
        let mut b = song();
        b.show.go(0, 10.);
        b.at(0, 20.);
        b.show.go(1, 30.);
        for step in 1..=9 { b.at(0, 30. + step as f64 / 60.); }
        let before = b.column(0, 30.1666);
        b.show.go(2, 30.1667);
        let after = b.column(0, 30.1668);
        for (name, row, scale) in &before {
            let new = after.iter().find(|v| &v.0 == name).expect(name);
            assert!((new.1 - row).abs() < 1. && (new.2 - scale).abs() < 0.01, "{name} jumped from {row} to {}", new.1);
        }
        assert_eq!(b.names(32.), ["two", "three", "four"]);
    }

    #[test]
    fn the_neighbours_are_what_was_sung_and_what_next_brings() {
        let mut b = song();
        b.show.go(0, 1.);
        assert_eq!(b.names(5.), ["one", "two"]);
        b.show.go(3, 10.); // a jump: the verse just sung goes up, not the one that was skipped
        assert_eq!(b.names(15.), ["one", "four", "five"]);
        b.show.go(3, 16.);
        assert_eq!(b.names(20.), ["one", "four", "five"]);
        b.show.go(2, 21.); // back: the column rolls down again
        assert_eq!(b.names(25.), ["two", "three", "four"]);
        b.show.go(4, 26.);
        assert_eq!(b.names(30.), ["three", "five"]);

        let mut blank = song().show.presentation.as_ref().clone();
        blank.groups[0].slides[1].elements.clear();
        blank.groups[0].slides[3].enabled = false;
        let mut b = booth("Song", blank.groups[0].slides.clone());
        b.show.go(0, 1.);
        assert_eq!(b.names(5.), ["one"], "nothing is announced before a blank");
        b.show.go(1, 10.);
        assert!(b.names(10.1) == ["one"] && b.names(15.).is_empty());
        b.show.go(2, 20.);
        assert_eq!(b.names(25.), ["three", "five"], "a slide that is off is never shown");
    }

    #[test]
    fn a_camera_feed_and_other_texts_show_one_text_at_a_time_and_the_stage_only_fades() {
        let mut b = song();
        b.show.go(1, 10.);
        b.at(1, 20.);
        assert_eq!(b.column(1, 20.).len(), 1);
        b.show.go(2, 30.);
        assert_eq!(b.column(1, 30.1).len(), 2);
        let f = b.at(1, 40.);
        assert!(f.column.len() == 1 && f.column[0].rect == [0., 0., 1920., 1080.]);
        assert!(b.at(2, 40.).column.is_empty());
        let mut b = booth("Teks", vec![words("a", "one"), words("b", "two")]);
        b.show.go(0, 1.);
        assert_eq!(b.names(5.), ["one"]);
    }

    #[test]
    fn a_clear_takes_the_whole_column_away_with_the_slide() {
        let mut b = song();
        b.show.go(1, 10.);
        b.at(0, 20.);
        b.show.clear(Layer::Slide, 30.);
        let f = b.at(0, 30. + b.show.transition.1 / 2.);
        assert!(f.previous.is_none_or(|s| s.elements.is_empty()));
        for t in [31., 32.] {
            let f = b.at(0, t);
            assert!(f.column.is_empty() && f.current.is_none());
        }
        assert!(b.cache.columns.is_empty());
    }

    #[test]
    fn what_does_not_move_stays_on_screen_unchanged() {
        let mut b = song();
        let mut slides = b.show.presentation.groups[0].slides.clone();
        for s in &mut slides {
            s.elements.push(ModelElement::Text(model::TextBox {
                name: model::FIXED_TEMPLATE_TEXT.into(), text: "GKBJ".into(), rect: [0., 980., 1920., 80.], size: 40.,
                color: [1.; 4], ..Default::default()
            }));
        }
        b = booth("Song", slides);
        b.show.go(0, 1.);
        let before = b.at(0, 5.).current.unwrap();
        assert_eq!(before.elements.len(), 1);
        b.show.go(1, 10.);
        for t in [10.05, 10.3, 12.] {
            let f = b.at(0, t);
            assert_eq!(f.current.as_ref().map(|s| s.id), Some(before.id));
            assert!(f.previous.is_none() && (f.transition == Transition::Cut || f.progress >= 1.));
        }
    }

    #[test]
    fn a_tall_verse_moves_its_neighbours_closer_and_never_onto_itself() {
        let block = |top, bottom| TextBlock { top, bottom, size: 90., anchor: 960., ..Default::default() };
        let (small, tall) = (block(440., 640.), block(240., 840.));
        assert_eq!(gap(&small, Some(&small), Some(&small), 1080.), 135.);
        assert_eq!(gap(&tall, Some(&tall), Some(&tall), 1080.), 90.);
        let above = beside(&small, &tall, 90., true, 1080., 0.4).0;
        assert!(((above[1] + SMALL * small.bottom) - (tall.top - 90.)).abs() < 0.01);
    }

    #[test]
    fn long_lyrics_show_only_whole_lines_beside_the_verse_on_air() {
        let long = (0..6).map(|i| format!("line {i}")).collect::<Vec<_>>().join("\n");
        let mut b = booth("Song", (0..3).map(|i| words(&i.to_string(), &long)).collect());
        b.show.go(1, 10.);
        let mut verses = b.at(0, 20.).column;
        verses.sort_by(|a, b| a.rows[0].total_cmp(&b.rows[0]));
        let [above, lead, below] = &verses[..] else { panic!() };
        let block = b.r.text_block(&above.slide).unwrap();
        assert_eq!(block.breaks.len(), 5);
        // Each neighbour ends between two lines, inside the margin, and keeps the lines next to the lead.
        let row = |v: &Verse, y: f32| (y - v.rect[1]) / SMALL;
        assert!(block.breaks.iter().any(|b| (b - row(above, above.window[0])).abs() < 0.1));
        assert!(block.breaks.iter().any(|b| (b - row(below, below.window[1])).abs() < 0.1));
        assert_eq!((above.beyond[0], below.beyond[1]), (0., 0.));
        assert!(above.window[0] >= MARGIN * 1080. && below.window[1] <= (1. - MARGIN) * 1080.);
        assert!((row(above, above.rows[1]) - block.bottom).abs() < 0.1 && (row(below, below.rows[0]) - block.top).abs() < 0.1);
        assert!([lead.rows[0] - above.rows[1], below.rows[0] - lead.rows[1]].iter().all(|gap| *gap > block.size - 1.));
        // On air every line shows again.
        b.show.go(2, 30.);
        let on = b.at(0, 40.).column.into_iter().max_by(|a, b| a.rect[2].total_cmp(&b.rect[2])).unwrap();
        assert!(on.window[0] < 0. && on.window[1] > 1080.);
        assert_eq!(on.rows, [block.top, block.bottom]);
    }
}
