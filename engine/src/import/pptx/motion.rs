//! Compile the main sequence into reversible speaker steps. Never execute
//! hyperlinks, triggers, macros or timed slide advances from an imported file.
use super::*;

#[derive(Default)]
pub struct Build {
    phases: Vec<Phase>,
}

struct Phase {
    timing: PptxPhase,
    targets: Vec<Target>,
}

impl Build {
    pub fn len(&self) -> usize {
        self.phases.len()
    }
    pub fn is_empty(&self) -> bool {
        self.phases.is_empty()
    }
    pub fn timing_mut(&mut self, n: usize) -> Option<&mut PptxPhase> {
        self.phases.get_mut(n).map(|p| &mut p.timing)
    }
    pub fn phases(&self) -> impl Iterator<Item = &PptxPhase> {
        self.phases.iter().map(|p| &p.timing)
    }
    pub fn timings(self) -> Vec<PptxPhase> {
        self.phases.into_iter().map(|phase| phase.timing).collect()
    }
}

fn delay(node: Node) -> Option<u32> {
    child(child(node, P, "stCondLst")?, P, "cond")?
        .attribute("delay")?
        .parse()
        .ok()
}

#[derive(Clone, PartialEq)]
struct Target {
    id: u32,
    paragraphs: Option<(usize, usize)>,
    enter: bool,
}

fn effect(name: &str, duration: f32, direction: Option<&str>) -> Transition {
    Transition {
        name: name.to_owned(),
        duration,
        direction: direction.map(str::to_owned),
    }
}

fn side(direction: &str) -> Option<&'static str> {
    // OOXML names the direction of travel. The compositor names the entry edge.
    match direction {
        "l" => Some("right"),
        "r" => Some("left"),
        "u" => Some("bottom"),
        "d" => Some("top"),
        _ => None,
    }
}

fn transition(doc: &Document, simplified: &mut bool) -> Option<Transition> {
    // Newer effects are often stored in mc:Choice next to a legacy fallback.
    let mut duration = None;
    let mut fallback = None;
    for node in doc
        .descendants()
        .filter(|n| n.has_tag_name((P, "transition")))
    {
        let seconds = node
            .attributes()
            .find(|a| a.name() == "dur")
            .and_then(|a| a.value().parse::<u32>().ok())
            .map(|v| v as f32 / 1000.);
        let d = *duration.get_or_insert_with(|| {
            seconds
                .unwrap_or(match node.attribute("spd") {
                    Some("slow") => 1.,
                    Some("med") => 0.75,
                    _ => 0.5,
                })
                .min(10.)
        });
        if node.attribute("advTm").is_some() || child(node, P, "sndAc").is_some() {
            *simplified = true;
        }
        let Some(tag) = node
            .children()
            .find(|n| n.is_element() && !matches!(n.tag_name().name(), "extLst" | "sndAc"))
        else {
            continue;
        };
        let black = matches!(tag.attribute("thruBlk"), Some("1" | "true"));
        let travel = tag.attribute("dir").unwrap_or("l");
        let name = tag.tag_name().name();
        let fx = match name {
            "cut" if !black => effect("cut", 0., None),
            "fade" | "cut" if black => effect("fade black", d, None),
            "fade" | "dissolve" => effect("dissolve", d, None),
            "circle" => effect("iris", d, None),
            "diamond" | "plus" | "wedge" => effect(name, d, None),
            "wheel" => effect("wheel", d, Some(tag.attribute("spokes").unwrap_or("4"))),
            "split" => effect(
                if tag.attribute("orient") == Some("vert") {
                    "split vertical"
                } else {
                    "split horizontal"
                },
                d,
                Some(tag.attribute("dir").unwrap_or("out")),
            ),
            "blinds" => effect(
                if tag.attribute("dir") == Some("vert") {
                    "blinds vertical"
                } else {
                    "blinds horizontal"
                },
                d,
                None,
            ),
            "checker" => effect(
                if tag.attribute("dir") == Some("vert") {
                    "checker down"
                } else {
                    "checker across"
                },
                d,
                None,
            ),
            "wipe" | "push" | "cover" | "pull" if side(travel).is_some() => effect(
                if name == "cover" { "fly in" } else { name },
                d,
                side(travel),
            ),
            _ => {
                *simplified = true;
                fallback = Some(effect("dissolve", d, None));
                continue;
            }
        };
        return Some(fx);
    }
    fallback
}

fn animation(node: Node, simplified: &mut bool) -> Transition {
    let filter = node
        .descendants()
        .find(|n| n.has_tag_name((P, "animEffect")))
        .and_then(|n| n.attribute("filter"));
    let duration = node
        .descendants()
        .filter(|n| n.has_tag_name((P, "cTn")))
        .filter_map(|n| n.attribute("dur")?.parse::<u32>().ok())
        .max()
        .unwrap_or(400)
        .min(10000) as f32
        / 1000.;
    match filter {
        Some("fade") => effect("dissolve", duration, None),
        Some("wipe(up)") => effect("wipe", duration, Some("bottom")),
        Some("wipe(down)") => effect("wipe", duration, Some("top")),
        Some("wipe(left)") => effect("wipe", duration, Some("right")),
        Some("wipe(right)") => effect("wipe", duration, Some("left")),
        Some("blinds(horizontal)") => effect("blinds horizontal", duration, None),
        Some("blinds(vertical)") => effect("blinds vertical", duration, None),
        Some("checkerboard(across)") => effect("checker across", duration, None),
        Some("checkerboard(down)") => effect("checker down", duration, None),
        Some("barn(inHorizontal)") => effect("split horizontal", duration, Some("in")),
        Some("barn(outHorizontal)") => effect("split horizontal", duration, Some("out")),
        Some("barn(inVertical)") => effect("split vertical", duration, Some("in")),
        Some("barn(outVertical)") => effect("split vertical", duration, Some("out")),
        Some("wedge") => effect("wedge", duration, None),
        Some(filter)
            if let Some((kind, arg)) = filter.strip_suffix(')').and_then(|s| s.split_once('('))
                && (matches!(kind, "box" | "diamond" | "plus" | "circle")
                    && matches!(arg, "in" | "out")
                    || kind == "wheel" && matches!(arg, "1" | "2" | "3" | "4" | "8")) =>
        {
            effect(kind, duration, Some(arg))
        }
        None if node.attribute("presetID") == Some("1") => effect("cut", 0., None),
        _ => {
            *simplified = true;
            effect("dissolve", duration.clamp(0.15, 1.), None)
        }
    }
}

impl DeckSlide {
    pub(super) fn read_motion(&mut self, doc: &Document) {
        self.slide.transition = transition(doc, &mut self.simplified_motion);
        self.effect_count = doc
            .descendants()
            .filter(|n| {
                n.has_tag_name((P, "animEffect"))
                    && n.attribute("filter").is_some()
                    && n.ancestors()
                        .any(|a| matches!(a.attribute("presetClass"), Some("entr" | "exit")))
            })
            .count();
        let Some(timing) = child(doc.root_element(), P, "timing") else {
            return;
        };
        let Some(main) = timing
            .descendants()
            .find(|n| n.has_tag_name((P, "cTn")) && n.attribute("nodeType") == Some("mainSeq"))
        else {
            self.simplified_motion = true;
            return;
        };
        let mut total = 0;
        let mut next = false;
        for node in main.descendants().filter(|n| n.has_tag_name((P, "cTn"))) {
            let with = match node.attribute("nodeType") {
                Some("clickEffect") => {
                    next = true;
                    false
                }
                Some("withEffect") => true,
                Some("afterEffect") => false,
                _ => continue,
            };
            if matches!(node.attribute("presetClass"), Some("path" | "emph"))
                && next
                && let Some(track) = self.object_track(node, self.builds.len() + 1)
            {
                let duration = node
                    .descendants()
                    .filter_map(|n| n.attribute("dur")?.parse::<u32>().ok())
                    .max()
                    .unwrap_or(600);
                let timing = PptxPhase {
                    delay_ms: 0,
                    transition: effect("dissolve", duration.clamp(1, 10000) as f32 / 1000., None),
                    bounds: None,
                };
                self.builds.push(Build {
                    phases: vec![Phase {
                        timing,
                        targets: vec![],
                    }],
                });
                self.tracks.push(track);
                next = false;
                continue;
            }
            if node.attribute("presetClass") == Some("mediacall") {
                let start = self.builds.len() + usize::from(next);
                let play = node.descendants().any(|n| {
                    n.has_tag_name((P, "cmd"))
                        && n.attribute("cmd").is_some_and(|c| c.starts_with("play"))
                });
                let mut found = false;
                for id in node
                    .descendants()
                    .filter(|n| n.has_tag_name((P, "spTgt")))
                    .filter_map(|n| n.attribute("spid")?.parse::<u32>().ok())
                {
                    if let Some(clip) = self.clips.iter_mut().find(|c| c.id == id)
                        && play
                        && start <= 64
                    {
                        clip.start = Some(start);
                        found = true;
                    }
                }
                if found && next {
                    self.media_step();
                    next = false;
                }
                self.simplified_motion |= !found;
                continue;
            }
            let enter = match node.attribute("presetClass") {
                Some("entr") => true,
                Some("exit") => false,
                _ => {
                    self.simplified_motion = true;
                    continue;
                }
            };
            let mut targets = Vec::new();
            for target in node.descendants().filter(|n| n.has_tag_name((P, "spTgt"))) {
                total += 1;
                if total > 1024 || self.builds.len() >= 64 && next {
                    self.opening = Build::default();
                    self.builds.clear();
                    self.simplified_motion = true;
                    return;
                }
                let Some(id) = target.attribute("spid").and_then(|s| s.parse::<u32>().ok()) else {
                    continue;
                };
                if !self.anchors.values().any(|a| a.id == Some(id)) {
                    self.simplified_motion = true;
                    continue;
                }
                let range = target.descendants().find(|n| n.has_tag_name((P, "pRg")));
                let paragraphs = if let Some(range) = range {
                    let parse = |attr| range.attribute(attr).and_then(|s| s.parse::<usize>().ok());
                    let (Some(first), Some(last)) = (parse("st"), parse("end")) else {
                        continue;
                    };
                    if !self
                        .para_of
                        .keys()
                        .any(|(shape, n)| *shape == id && (first..=last).contains(n))
                    {
                        self.simplified_motion = true;
                        continue;
                    }
                    Some((first, last))
                } else if target.descendants().any(|n| n.has_tag_name((P, "charRg"))) {
                    self.simplified_motion = true;
                    continue;
                } else {
                    None
                };
                let t = Target {
                    id,
                    paragraphs,
                    enter,
                };
                if !targets.contains(&t) {
                    targets.push(t);
                }
            }
            if targets.is_empty() {
                self.simplified_motion = true;
                continue;
            }
            let transition = animation(node, &mut self.simplified_motion);
            if next {
                self.builds.push(Build::default());
                next = false;
            }
            let build = self.builds.last_mut().unwrap_or(&mut self.opening);
            let wait = delay(node).unwrap_or_default();
            if with && let Some(phase) = build.phases.last_mut() {
                // Concurrent objects can share a single bitmap transition.
                self.simplified_motion |= phase.timing.transition != transition
                    || (wait != 0 && phase.timing.delay_ms != wait);
                phase.targets.extend(targets);
                continue;
            }
            // PowerPoint can put the start offset on the containing parallel
            // group, measured from the click. Do not count the last effect twice.
            let group_ms = node
                .ancestors()
                .skip(1)
                .take_while(|n| *n != main)
                .filter(|n| n.has_tag_name((P, "cTn")))
                .find_map(delay)
                .unwrap_or_default();
            let elapsed = build
                .phases
                .iter()
                .map(|p| p.timing.delay_ms + (p.timing.transition.duration * 1000.).round() as u32)
                .sum::<u32>();
            let delay_ms = group_ms.saturating_sub(elapsed).saturating_add(wait);
            if build.len() >= 12 || elapsed.saturating_add(delay_ms) > 30_000 {
                self.simplified_motion = true;
                if let Some(last) = build.phases.last_mut() {
                    last.targets.extend(targets);
                    continue;
                }
            }
            let timing = PptxPhase {
                delay_ms: delay_ms.min(30_000),
                transition,
                bounds: None,
            };
            build.phases.push(Phase { timing, targets });
        }
    }

    fn media_step(&mut self) {
        self.builds.push(Build {
            phases: vec![Phase {
                timing: PptxPhase {
                    delay_ms: 0,
                    transition: effect("cut", 0., None),
                    bounds: None,
                },
                targets: vec![],
            }],
        });
    }

    // A click on a media shape isn't available on a booth clicker. Give
    // unsequenced clips their own explicit GO, never play them on import.
    pub(super) fn complete_media(&mut self) {
        for i in 0..self.clips.len() {
            if self.clips[i].start.is_none() {
                if self.builds.len() >= 64 {
                    self.missing_media = true;
                    break;
                }
                self.media_step();
                self.clips[i].start = Some(self.builds.len());
            }
        }
    }

    /// A snapshot for the initial page, plus one per group of simultaneous effects.
    pub fn snapshots(&self) -> usize {
        1 + self.opening.len() + self.builds.iter().map(Build::len).sum::<usize>()
    }

    /// Before its first entrance a target is hidden. An exit-only target
    /// starts visible. Re-evaluate from the beginning, including on rewind.
    pub fn visible(&self, index: usize, paragraph: Option<usize>, step: usize) -> bool {
        self.visible_at(index, paragraph, step, usize::MAX)
    }

    pub fn visible_at(
        &self,
        index: usize,
        paragraph: Option<usize>,
        step: usize,
        frame: usize,
    ) -> bool {
        let Some(id) = self.anchors.get(&index).and_then(|a| a.id) else {
            return true;
        };
        let mut visible = None;
        for (n, build) in std::iter::once(&self.opening)
            .chain(&self.builds)
            .enumerate()
        {
            for (i, phase) in build.phases.iter().enumerate() {
                // Frame zero of the page is the initial image. Frame zero of a
                // click already includes the first group of concurrent objects.
                let at = i + usize::from(n == 0);
                for target in &phase.targets {
                    if id != target.id
                        || target.paragraphs.is_some_and(|(first, last)| {
                            !paragraph.is_some_and(|p| (first..=last).contains(&p))
                        })
                    {
                        continue;
                    }
                    if (n, at) > (step, frame) {
                        return visible.unwrap_or(!target.enter);
                    }
                    visible = Some(target.enter);
                }
            }
        }
        visible.unwrap_or(true)
    }

    /// Return one raw paragraph index per rendered line (including soft breaks).
    pub fn paragraph_lines(&self, index: usize) -> Option<Vec<usize>> {
        let id = self.anchors.get(&index)?.id?;
        let mut paragraphs: Vec<_> = self
            .para_of
            .iter()
            .filter(|((shape, _), _)| *shape == id)
            .map(|(&(_, n), &p)| (n, p))
            .collect();
        paragraphs.sort_unstable();
        let mut lines = Vec::new();
        let mut last = paragraphs.first()?.0;
        for (raw, p) in paragraphs {
            lines.extend(last + 1..raw);
            lines.extend(std::iter::repeat_n(
                raw,
                self.paragraphs[p].split('\n').count(),
            ));
            last = raw;
        }
        Some(lines)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn official_fallback_uses_the_authored_duration_without_double_transitions() {
        let src = format!(
            r#"<p:sld xmlns:p="{P}" xmlns:mc="urn:mc" xmlns:p14="urn:14"><mc:AlternateContent>
          <mc:Choice><p:transition spd="slow" p14:dur="1500"><p14:ripple/></p:transition></mc:Choice>
          <mc:Fallback><p:transition spd="slow"><p:fade/></p:transition></mc:Fallback>
        </mc:AlternateContent></p:sld>"#
        );
        let mut simplified = false;
        let parsed = transition(&Document::parse(&src).unwrap(), &mut simplified).unwrap();
        assert_eq!(parsed, effect("dissolve", 1.5, None));
        assert!(simplified);
    }

    #[test]
    fn one_click_can_reveal_two_shapes_then_wipe_one_away() {
        let bytes = include_bytes!("../../../../tools/pptx-bench/decks/speaker-missing.pptx");
        let mut deck = read(bytes).unwrap();
        let page = &mut deck.slides[1];
        let mut shapes = page
            .anchors
            .iter()
            .filter_map(|(&index, a)| Some((index, a.id?)));
        let (first, a) = shapes.next().unwrap();
        let (second, b) = shapes.find(|(_, id)| *id != a).unwrap();
        page.builds.clear();
        let xml = format!(
            r#"<p:sld xmlns:p="{P}"><p:transition><p:push dir="l"/></p:transition>
          <p:timing><p:cTn nodeType="mainSeq">
            <p:cTn nodeType="clickEffect" presetClass="entr"><p:animEffect filter="fade"><p:cTn dur="650"/><p:spTgt spid="{a}"/></p:animEffect></p:cTn>
            <p:cTn nodeType="withEffect" presetClass="entr"><p:animEffect filter="fade"><p:cTn dur="650"/><p:spTgt spid="{b}"/></p:animEffect></p:cTn>
            <p:cTn nodeType="clickEffect" presetClass="exit"><p:animEffect filter="wipe(up)"><p:spTgt spid="{b}"/></p:animEffect></p:cTn>
          </p:cTn></p:timing></p:sld>"#
        );
        page.read_motion(&Document::parse(&xml).unwrap());
        assert_eq!(
            page.slide.transition,
            Some(effect("push", 0.5, Some("right")))
        );
        assert_eq!(page.builds.len(), 2);
        assert_eq!(
            page.builds[0].phases[0].timing.transition,
            effect("dissolve", 0.65, None)
        );
        assert_eq!(
            page.builds[1].phases[0].timing.transition,
            effect("wipe", 0.4, Some("bottom"))
        );
        for (n, expected) in [
            (0, [false, false]),
            (1, [true, true]),
            (2, [true, false]),
            (1, [true, true]),
        ] {
            assert_eq!(
                [first, second].map(|index| page.visible(index, None, n)),
                expected
            );
        }
    }

    #[test]
    fn a_slide_can_open_then_run_concurrent_and_sequential_effects_on_one_click() {
        let bytes = include_bytes!("../../../../tools/pptx-bench/decks/speaker-missing.pptx");
        let mut deck = read(bytes).unwrap();
        let page = &mut deck.slides[1];
        let index = page
            .anchors
            .iter()
            .find(|(_, a)| a.id == Some(3))
            .unwrap()
            .0
            .to_owned();
        page.builds.clear();
        page.simplified_motion = false;
        let xml = format!(
            r#"<p:sld xmlns:p="{P}"><p:transition><p:split orient="vert" dir="in"/></p:transition>
          <p:timing><p:cTn nodeType="mainSeq">
            <p:cTn nodeType="withEffect" presetClass="entr"><p:animEffect filter="fade"><p:spTgt spid="3"><p:pRg st="0" end="0"/></p:spTgt></p:animEffect></p:cTn>
            <p:cTn nodeType="clickEffect" presetClass="entr"><p:animEffect filter="fade"><p:spTgt spid="3"><p:pRg st="1" end="1"/></p:spTgt></p:animEffect></p:cTn>
            <p:cTn nodeType="withEffect" presetClass="entr"><p:animEffect filter="fade"><p:spTgt spid="3"><p:pRg st="2" end="2"/></p:spTgt></p:animEffect></p:cTn>
            <p:cTn><p:stCondLst><p:cond delay="600"/></p:stCondLst><p:par>
              <p:cTn nodeType="afterEffect" presetClass="exit"><p:stCondLst><p:cond delay="50"/></p:stCondLst>
                <p:animEffect filter="blinds(vertical)"><p:spTgt spid="3"><p:pRg st="1" end="1"/></p:spTgt></p:animEffect>
              </p:cTn>
            </p:par></p:cTn>
          </p:cTn></p:timing></p:sld>"#
        );
        page.read_motion(&Document::parse(&xml).unwrap());
        assert_eq!(
            page.slide.transition,
            Some(effect("split vertical", 0.5, Some("in")))
        );
        assert_eq!(page.builds.len(), 1);
        assert_eq!(page.snapshots(), 4);
        assert!(!page.simplified_motion);
        let timing = &page.builds[0].phases[1].timing;
        assert_eq!(timing.delay_ms, 250);
        assert_eq!(timing.transition, effect("blinds vertical", 0.4, None));
        for (click, frame, expected) in [
            (0, 0, [false, false, false]),
            (0, 1, [true, false, false]),
            (1, 0, [true, true, true]),
            (1, 1, [true, false, true]),
            (0, 1, [true, false, false]),
        ] {
            assert_eq!(
                [0, 1, 2].map(|p| page.visible_at(index, Some(p), click, frame)),
                expected
            );
        }
    }

    #[test]
    fn appear_by_paragraph_counts_clicks_without_revealing_later_answers() {
        let bytes = include_bytes!("../../../../tools/pptx-bench/decks/speaker-missing.pptx");
        let mut deck = read(bytes).unwrap();
        let page = &deck.slides[1];
        assert_eq!(page.builds.len(), 5);
        let body = page
            .slide
            .elements
            .iter()
            .position(|e| matches!(e, Element::Text(t) if t.text.contains('\n')))
            .unwrap();
        let lines = page.paragraph_lines(body).unwrap();
        assert_eq!(lines.len(), 5);
        for n in [0, 1, 2, 3, 4, 5, 4, 3, 0] {
            let visible = lines
                .iter()
                .filter(|&&raw| page.visible(body, Some(raw), n))
                .count();
            assert_eq!(visible, n);
        }
        deck.slides[1]
            .add_text("Extra", [100., 100., 700., 100.], 48., false)
            .unwrap();
        let changed = rewrite(bytes, &deck).unwrap();
        assert_eq!(read(&changed).unwrap().slides[1].builds.len(), 5);
    }
}
