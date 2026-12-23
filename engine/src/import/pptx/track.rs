//! Match an authored shape to one moving layer. All coordinates are fractions
//! of the page, independent of the screen size or the output frame rate.
use super::*;

#[derive(Debug, Clone)]
pub struct Track {
    pub step: usize,
    pub layers: Vec<usize>,
    pub frames: Vec<[f32; 4]>,
}

fn label(e: &Element) -> &str {
    match e {
        Element::Text(t) => &t.name,
        Element::Image { name, .. } | Element::Shape { name, .. } | Element::Video { name, .. } => {
            name
        }
    }
}
fn same(a: &Element, b: &Element) -> bool {
    match (a, b) {
        (Element::Text(a), Element::Text(b)) => a.text == b.text,
        (Element::Image { path: a, .. }, Element::Image { path: b, .. }) => a == b,
        (Element::Shape { color: a, .. }, Element::Shape { color: b, .. }) => a == b,
        _ => false,
    }
}
fn point(path: &str) -> Option<Vec<[f32; 2]>> {
    let mut tokens = path.split_ascii_whitespace();
    let mut result: Vec<[f32; 2]> = vec![];
    while let Some(command) = tokens.next() {
        let mut xy = || -> Option<[f32; 2]> {
            let v = [
                tokens.next()?.parse::<f32>().ok()?,
                tokens.next()?.parse::<f32>().ok()?,
            ];
            v.iter()
                .all(|n| n.is_finite() && n.abs() <= 4.)
                .then_some(v)
        };
        match command {
            "M" if result.is_empty() => result.push(xy()?),
            "L" if !result.is_empty() => result.push(xy()?),
            "C" => {
                let a = *result.last()?;
                let (b, c, d) = (xy()?, xy()?, xy()?);
                for n in 1..=12 {
                    let t = n as f32 / 12.;
                    let u = 1. - t;
                    result.push(std::array::from_fn(|i| {
                        u * u * u * a[i]
                            + 3. * u * u * t * b[i]
                            + 3. * u * t * t * c[i]
                            + t * t * t * d[i]
                    }));
                }
            }
            "E" => break,
            _ => return None,
        }
        if result.len() > 65 {
            return None;
        }
    }
    (result.len() > 1 && result[0] == [0., 0.]).then_some(result)
}

impl DeckSlide {
    pub fn object_rect(&self, i: usize) -> Option<[f32; 4]> {
        let [x, y, w, h] = self.anchors.get(&i)?.mapped;
        let [sw, sh] = self.slide.size;
        let rc = [x / sw, y / sh, w / sw, h / sh];
        (w > 0.
            && h > 0.
            && rc.iter().all(|v| v.is_finite())
            && x >= 0.
            && y >= 0.
            && x + w <= sw + 0.01
            && y + h <= sh + 0.01)
            .then_some(rc)
    }
    fn linked_layers(&self, i: usize) -> Vec<usize> {
        let start = self.anchors[&i].start;
        let mut ids: Vec<_> = self
            .anchors
            .iter()
            .filter_map(|(&j, a)| (a.start == start).then_some(j))
            .collect();
        ids.sort_unstable();
        ids
    }

    pub(super) fn morph(&mut self, doc: &Document, previous: Option<&DeckSlide>) {
        if !doc.descendants().any(|n| n.tag_name().name() == "morph") {
            return;
        }
        let Some(old) = previous else { return };
        if !self.opening.is_empty() || !self.clips.is_empty() {
            self.simplified_motion = true;
            return;
        }
        let mut found = None;
        for (i, item) in self.slide.elements.iter().enumerate() {
            let Some(to) = self.object_rect(i) else {
                continue;
            };
            let Some(j) = old
                .slide
                .elements
                .iter()
                .enumerate()
                .position(|(j, before)| {
                    let identity = label(item).starts_with("!!")
                        || self.anchors[&i].id.is_some()
                            && old
                                .anchors
                                .get(&j)
                                .is_some_and(|a| a.id == self.anchors[&i].id);
                    identity && label(item) == label(before) && same(item, before)
                })
            else {
                continue;
            };
            let Some(from) = old.object_rect(j) else {
                continue;
            };
            if from == to {
                continue;
            }
            if found.is_some_and(|id| self.anchors[&id].start != self.anchors[&i].start) {
                self.tracks.retain(|t| t.step != 0);
                self.simplified_motion = true;
                return;
            }
            found = Some(i);
            if self.tracks.iter().any(|t| t.step == 0) {
                continue;
            }
            self.tracks.insert(
                0,
                Track {
                    step: 0,
                    layers: self.linked_layers(i),
                    frames: vec![from, to],
                },
            );
        }
        if found.is_some() {
            let dur = self
                .slide
                .transition
                .as_ref()
                .map_or(0.75, |t| t.duration.max(0.2));
            self.slide.transition = Some(Transition {
                name: "dissolve".into(),
                duration: dur,
                direction: None,
            });
        } else {
            self.simplified_motion = true;
        }
    }

    pub(super) fn object_track(&mut self, node: Node, step: usize) -> Option<Track> {
        if step == 0 || step > 64 || !self.clips.is_empty() {
            return None;
        }
        let id = by_target(node)?;
        let i = self
            .anchors
            .iter()
            .find_map(|(&i, a)| (a.id == Some(id)).then_some(i))?;
        let layers = self.linked_layers(i);
        let from = self
            .tracks
            .iter()
            .rev()
            .find(|t| t.layers.contains(&i))
            .and_then(|t| t.frames.last())
            .copied()
            .or_else(|| self.object_rect(i))?;
        let [x, y, w, h] = from;
        let frames = if let Some(m) = node
            .descendants()
            .find(|n| n.has_tag_name((P, "animMotion")))
        {
            let points = point(m.attribute("path")?)?;
            points
                .into_iter()
                .map(|[a, b]| [x + a, y + b, w, h])
                .collect()
        } else if let Some(s) = node
            .descendants()
            .find(|n| n.has_tag_name((P, "animScale")))
        {
            let by = child(s, P, "by").or_else(|| child(s, P, "to"))?;
            let (a, b) = (num(by, "x")? / 100000., num(by, "y")? / 100000.);
            if !(0.05..=5.).contains(&a) || !(0.05..=5.).contains(&b) {
                return None;
            }
            let to = [x + (1. - a) * w / 2., y + (1. - b) * h / 2., a * w, b * h];
            if node
                .descendants()
                .any(|n| matches!(n.attribute("autoRev"), Some("1" | "true")))
            {
                vec![from, to, from]
            } else {
                vec![from, to]
            }
        } else if node.attribute("presetID") == Some("26") {
            vec![from, [x - w * 0.05, y - h * 0.05, w * 1.1, h * 1.1], from]
        } else {
            return None;
        };
        Some(Track {
            step,
            layers,
            frames,
        })
    }
    pub fn position(&self, idx: usize, step: usize) -> Option<([f32; 4], [f32; 4])> {
        let track = self
            .tracks
            .iter()
            .rev()
            .find(|t| t.step <= step && t.layers.contains(&idx))?;
        Some((self.object_rect(idx)?, *track.frames.last()?))
    }
}
fn by_target(node: Node) -> Option<u32> {
    node.descendants()
        .find(|n| n.has_tag_name((P, "spTgt")))?
        .attribute("spid")?
        .parse()
        .ok()
}
