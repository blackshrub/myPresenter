//! The cutover's own changes to a library (owner, 2026-12-11), as steps that are recorded and can be
//! put back in reverse order. One word per content kind, the same for the kind, the look on the
//! audience screens and the stage layout: Lirik, Ayat, Pengumuman (pictures, video, announcements),
//! Khotbah (sermon and presentation decks).
//!
//! - Looks: "Khotbah" (the full-picture look) becomes "Pengumuman"; a new "Khotbah", a copy of it,
//!   is what the slides of the PPT library switch to; "Not Show Broadcast" becomes "Tanpa Siaran";
//!   "Lirik 1" and "Kinetic", which no slide uses, are archived (kept, left out of the pickers);
//!   look actions naming a look that does not exist ("Default 1", "broadcast only") go.
//! - Stage layouts: "Full" becomes "Pengumuman", "Slide" becomes "Khotbah", "Ayat" is a new copy of
//!   "Lirik". Every slide's stage action goes (the automatic stage rule decides), and a stage
//!   element showing an output the library does not have shows the main audience screen.
//!
//! - The editors' decisions (owner, 2026-12-11, docs/ui/decisions-for-owner.md E1 to E6): look
//!   choices on slides that repeat the automatic look for their kind go, the deliberate ones stay
//!   (E2); the Broadcast lower third of Lirik gets the soft band (E3); lyrics on the audience screen
//!   take one style from the Lirik look (E1); the stage layouts the projector shows are converted
//!   once to its size (E4); Helvetica Neue, which the church PC lacks, becomes Segoe UI Variable in
//!   the stage layouts (E6).
//!
//! - Layout v2 (owner, 2026-12-11, docs/philosophy.md): the ProPresenter playlists become archived
//!   rundowns, their sections (headers) segments; the template "Ibadah Minggu" with six empty segments.
//!
//! Each step is made only where it applies, so a library from elsewhere passes through untouched.

use crate::kind::{LOOK_DEFAULTS, kind};
use crate::model::{
    Action, Align, Band, Element, Item, Library, PlaylistItem, PlaylistNode, Receives, Relinked, RemovedAction, Rundown, RundownSegment, Segment, Slide, StageLayout, Template, TextBox, TextScale,
    VAlign,
};
use serde::{Deserialize, Serialize};

#[derive(Serialize, Deserialize, Debug, Clone)]
#[serde(tag = "step", rename_all = "snake_case")]
pub enum Step {
    RenameLook { from: String, to: String },
    /// `to` was made as a copy of `from`.
    CopyLook { from: String, to: String },
    /// These slides (presentation id, slide id) switched from look `from` to `to`.
    RepointLook { from: String, to: String, slides: Vec<(String, String)> },
    ArchiveLook { name: String },
    RemoveActions { actions: Vec<RemovedAction> },
    RenameStageLayout { from: String, to: String },
    CopyStageLayout { from: String, to: String },
    Relink { links: Vec<Relinked> },
    /// Look choices on slides that repeat the look their kind gets anyway (E2).
    RemoveRepeatedLooks { actions: Vec<RemovedAction> },
    /// A look's screen got a theme slide that restyles every slide on it, or lost it (E1).
    SetTemplate { look: String, screen_id: String, before: Option<Slide>, after: Option<Slide> },
    /// The band behind a restyled screen's text (E1, E3).
    SetBand { look: String, screen_id: String, before: Band, after: Band },
    /// A stage layout drawn at the stage screen's size: each element where the screen showed it (E4).
    ResizeStageLayout { before: StageLayout, to: [f32; 2] },
    /// Text elements of a stage layout (their places in it) in font `from` now use `to` (E6).
    ReplaceFont { layout: String, elements: Vec<usize>, from: String, to: String },
    /// The service playlists (kept whole) became the archived rundowns `rundowns`; `template` was made.
    Rundowns { playlists: Vec<PlaylistNode>, rundowns: Vec<String>, template: Option<String> },
}

/// The template every Sunday's rundown is made from (owner, 2026-12-11).
pub const SUNDAY: &str = "Ibadah Minggu";
pub const SUNDAY_SEGMENTS: [(&str, Receives); 6] = [
    ("Pre-service", Receives::Nothing),
    ("Opening", Receives::Nothing),
    ("Praise & Worship", Receives::Nothing),
    ("Firman", Receives::Decks),
    ("Penutup", Receives::Nothing),
    ("Pengumuman", Receives::Announcements),
];

/// Layout v2: every service playlist (folders opened) as an archived rundown, each header starting
/// a segment (items before the first header go in a segment without a name); then the playlists
/// leave the library. Ids follow the playlist's, so the record is enough to put them back.
pub fn rundowns(lib: &mut Library) -> Option<Step> {
    fn walk(nodes: &[PlaylistNode], out: &mut Vec<Rundown>) {
        for n in nodes {
            walk(&n.children, out);
            if n.items.is_empty() && !n.children.is_empty() {
                continue; // a folder
            }
            let mut segments: Vec<RundownSegment> = Vec::new();
            for (i, item) in n.items.iter().enumerate() {
                let new_segment = |name: &str| RundownSegment { id: format!("{}-s{i}", n.id), name: name.to_owned(), ..Default::default() };
                match item {
                    PlaylistItem::Header { name } => segments.push(new_segment(name)),
                    kind => {
                        if segments.is_empty() {
                            segments.push(new_segment(""));
                        }
                        segments.last_mut().expect("a segment").after.push(Item { id: format!("{}-i{i}", n.id), kind: kind.clone(), operator_note: String::new(), plan: Default::default() });
                    }
                }
            }
            out.push(Rundown { id: n.id.clone(), name: n.name.clone(), segments, archived: true, progress: crate::model::Progress { run: 1, ..Default::default() }, ..Default::default() });
        }
    }
    let mut made = Vec::new();
    walk(&lib.playlists, &mut made);
    made.retain(|r| !lib.rundowns.iter().any(|x| x.id == r.id));
    let template = (!lib.templates.iter().any(|t| t.name == SUNDAY)).then(|| Template {
        id: "ibadah-minggu".into(),
        name: SUNDAY.into(),
        segments: SUNDAY_SEGMENTS.iter().enumerate().map(|(i, (name, receives))| Segment { id: format!("ibadah-minggu-{i}"), name: (*name).into(), receives: *receives, media: None, items: Vec::new() }).collect(),
    });
    if lib.playlists.is_empty() && template.is_none() {
        return None;
    }
    let step = Step::Rundowns { playlists: std::mem::take(&mut lib.playlists), rundowns: made.iter().map(|r| r.id.clone()).collect(), template: template.as_ref().map(|t| t.id.clone()) };
    lib.rundowns.extend(made);
    lib.templates.extend(template);
    Some(step)
}

/// E1: lyrics on the audience screen take one style from the look. The most common font and size of
/// the Lirik slides, in capitals, white, centred in the area the songs use, with an 85 % black box
/// around the lines.
pub const ONE_STYLE_RECT: [f32; 4] = [188.0, 207.0, 1544.0, 810.0];
pub const ONE_STYLE_BAND: Band = Band::Solid { color: [0.0, 0.0, 0.0, 0.85], radius: 0.0, padding: None };
/// E6: on every Windows 11 computer.
pub const STAGE_FONT: &str = "Segoe UI Variable Display";

/// The owner's names (see the module's header).
pub fn names(lib: &mut Library) -> Result<Vec<Step>, String> {
    let mut steps = Vec::new();
    let has_look = |l: &Library, n: &str| l.looks.iter().any(|x| x.name == n);
    let has_stage = |l: &Library, n: &str| l.stage_layouts.iter().any(|x| x.name == n);
    if has_look(lib, "Khotbah") && !has_look(lib, "Pengumuman") {
        lib.rename_look("Khotbah", "Pengumuman")?;
        steps.push(Step::RenameLook { from: "Khotbah".into(), to: "Pengumuman".into() });
        copy_look(lib, "Pengumuman", "Khotbah")?;
        steps.push(Step::CopyLook { from: "Pengumuman".into(), to: "Khotbah".into() });
        let decks = |p: &crate::model::Presentation| p.library.eq_ignore_ascii_case("ppt");
        let slides = repoint(lib, "Pengumuman", "Khotbah", &decks);
        steps.push(Step::RepointLook { from: "Pengumuman".into(), to: "Khotbah".into(), slides });
    }
    if has_look(lib, "Not Show Broadcast") && !has_look(lib, "Tanpa Siaran") {
        lib.rename_look("Not Show Broadcast", "Tanpa Siaran")?;
        steps.push(Step::RenameLook { from: "Not Show Broadcast".into(), to: "Tanpa Siaran".into() });
    }
    for name in ["Lirik 1", "Kinetic"] {
        let used = slide_actions(lib).any(|a| matches!(a, Action::AudienceLook { name: n } if n == name));
        if let Some(l) = lib.looks.iter_mut().find(|l| l.name == name && !l.archived && !used) {
            l.archived = true;
            steps.push(Step::ArchiveLook { name: name.into() });
        }
    }
    let actions = remove_unknown_looks(lib);
    if !actions.is_empty() {
        steps.push(Step::RemoveActions { actions });
    }
    for (from, to) in [("Full", "Pengumuman"), ("Slide", "Khotbah")] {
        if has_stage(lib, from) && !has_stage(lib, to) {
            lib.rename_stage_layout(from, to)?;
            steps.push(Step::RenameStageLayout { from: from.into(), to: to.into() });
        }
    }
    if has_stage(lib, "Lirik") && !has_stage(lib, "Ayat") {
        let mut copy = lib.stage_layouts.iter().find(|l| l.name == "Lirik").cloned().expect("checked");
        copy.id = format!("{}-ayat", copy.id);
        copy.name = "Ayat".into();
        lib.stage_layouts.push(copy);
        steps.push(Step::CopyStageLayout { from: "Lirik".into(), to: "Ayat".into() });
    }
    Ok(steps)
}

/// Every slide's stage layout action out (Library::strip_stage_layouts), as a step.
pub fn strip_stage_actions(lib: &mut Library) -> Option<Step> {
    let actions = lib.strip_stage_layouts();
    (!actions.is_empty()).then_some(Step::RemoveActions { actions })
}

/// Stage elements showing an output the library does not have point at the main audience screen.
pub fn relink(lib: &mut Library) -> Option<Step> {
    let to = lib.main_screen()?.id.clone();
    let links = lib.relink_missing_screens(&to);
    (!links.is_empty()).then_some(Step::Relink { links })
}

/// E2: every look action on a slide that names the look its kind gets automatically goes, with a
/// record; a slide that chooses another look keeps it.
pub fn repeated_looks(lib: &mut Library) -> Option<Step> {
    let auto: Vec<(crate::kind::Kind, String)> =
        LOOK_DEFAULTS.iter().filter(|(_, n)| lib.looks.iter().any(|l| l.name == *n)).map(|(k, n)| (*k, (*n).to_owned())).collect();
    let mut removed = Vec::new();
    for p in &mut lib.presentations {
        for gi in 0..p.groups.len() {
            for si in 0..p.groups[gi].slides.len() {
                let s = &p.groups[gi].slides[si];
                let Some(k) = kind(p, s) else { continue };
                let Some((_, name)) = auto.iter().find(|(x, _)| *x == k) else { continue };
                let looks: Vec<(usize, &Action)> = s.actions.iter().enumerate().filter(|(_, a)| matches!(a, Action::AudienceLook { .. })).collect();
                if looks.is_empty() || !looks.iter().all(|(_, a)| matches!(a, Action::AudienceLook { name: n } if n == name)) {
                    continue;
                }
                let (pid, sid) = (p.id.clone(), s.id.clone());
                removed.extend(looks.iter().map(|(index, a)| RemovedAction { presentation_id: pid.clone(), slide_id: sid.clone(), index: *index, action: (*a).clone() }));
                p.groups[gi].slides[si].actions.retain(|a| !matches!(a, Action::AudienceLook { .. }));
            }
        }
    }
    (!removed.is_empty()).then_some(Step::RemoveRepeatedLooks { actions: removed })
}

/// E3: the Lirik look's restyled screens (the Broadcast lower third) get the soft band.
pub fn soft_band(lib: &mut Library) -> Vec<Step> {
    let mut steps = Vec::new();
    for l in lib.looks.iter_mut().filter(|l| l.name == "Lirik") {
        for s in l.screens.iter_mut().filter(|s| s.template.is_some() && s.band == Band::None) {
            s.band = Band::SOFT;
            steps.push(Step::SetBand { look: l.name.clone(), screen_id: s.screen_id.clone(), before: Band::None, after: Band::SOFT });
        }
    }
    steps
}

/// E1: the Lirik look restyles the slides on the main audience screen (Library::main_screen) with one
/// text style, when it shows them there and does not restyle them already.
pub fn one_style(lib: &mut Library) -> Vec<Step> {
    let Some(screen) = lib.main_screen().map(|s| s.id.clone()) else { return Vec::new() };
    let Some(li) = lib.looks.iter().position(|l| l.name == "Lirik") else { return Vec::new() };
    let Some(row) = lib.looks[li].screens.iter().position(|s| s.screen_id == screen && s.foreground && s.template.is_none()) else { return Vec::new() };
    // the most common font and size of the slides that show in Lirik (their own choice or automatic)
    let mut styles: std::collections::HashMap<(String, i32), (usize, bool)> = Default::default();
    for p in &lib.presentations {
        for s in p.groups.iter().flat_map(|g| &g.slides) {
            let own = s.actions.iter().find_map(|a| match a {
                Action::AudienceLook { name } => Some(name.as_str()),
                _ => None,
            });
            let lirik = match own {
                Some(n) => n == "Lirik",
                None => kind(p, s) == Some(crate::kind::Kind::Lyrics),
            };
            let first = s.elements.iter().find_map(|e| match e {
                Element::Text(t) if !t.text.trim().is_empty() => Some(t),
                _ => None,
            });
            if let (true, Some(t)) = (lirik, first) {
                let e = styles.entry((t.font.clone(), t.size.round() as i32)).or_default();
                e.0 += 1;
                e.1 |= t.bold;
            }
        }
    }
    let Some(((font, size), (_, bold))) = styles.into_iter().max_by(|a, b| a.1.0.cmp(&b.1.0).then(b.0.cmp(&a.0))) else { return Vec::new() };
    let template = Slide {
        id: format!("{}-one-style", lib.looks[li].id),
        label: "One style".into(),
        enabled: true,
        size: [1920.0, 1080.0],
        elements: vec![Element::Text(TextBox {
            rect: ONE_STYLE_RECT,
            font,
            size: size as f32,
            bold,
            color: [1.0; 4],
            all_caps: true,
            align: Align::Center,
            valign: VAlign::Middle,
            scale: TextScale::ShrinkToFit,
            ..Default::default()
        })],
        ..Default::default()
    };
    let look = &mut lib.looks[li];
    let s = &mut look.screens[row];
    s.template = Some(template.clone());
    let before_band = std::mem::replace(&mut s.band, ONE_STYLE_BAND);
    vec![
        Step::SetTemplate { look: look.name.clone(), screen_id: screen.clone(), before: None, after: Some(template) },
        Step::SetBand { look: look.name.clone(), screen_id: screen, before: before_band, after: ONE_STYLE_BAND },
    ]
}

/// E4: the stage layouts the drawn stage screen shows, converted to its size: each element keeps the
/// place and size it had on that screen (boxes stretch, text scales by the smaller factor, as
/// core::show::stage_layout draws them), so what the editor places is what the screen shows. A layout
/// a screen that is not drawn starts on (Multiview) keeps its size.
pub fn projector_layouts(lib: &mut Library) -> Vec<Step> {
    let Some(target) = lib.screens.iter().find(|s| s.stage && s.output != "none" && s.width > 0 && s.height > 0) else { return Vec::new() };
    let to = [target.width as f32, target.height as f32];
    let undrawn: Vec<String> = lib.screens.iter().filter(|s| s.stage && s.output == "none").filter_map(|s| s.stage_layout.clone()).collect();
    let mut steps = Vec::new();
    for l in lib.stage_layouts.iter_mut().filter(|l| !undrawn.contains(&l.name) && l.size != to && l.size[0] > 0.0 && l.size[1] > 0.0) {
        let before = l.clone();
        resize_layout(l, to);
        steps.push(Step::ResizeStageLayout { before, to });
    }
    steps
}

/// `l` drawn at `to`: rects stretch by the two factors, text sizes, outlines and shadows scale by the
/// smaller one.
pub fn resize_layout(l: &mut StageLayout, to: [f32; 2]) {
    let (sx, sy) = (to[0] / l.size[0], to[1] / l.size[1]);
    let ts = sx.min(sy);
    let r = |r: &mut [f32; 4]| *r = [r[0] * sx, r[1] * sy, r[2] * sx, r[3] * sy];
    for e in &mut l.elements {
        r(&mut e.rect);
        match &mut e.element {
            Some(Element::Text(t)) => {
                r(&mut t.rect);
                t.size *= ts;
                if let Some(s) = &mut t.stroke {
                    s.width *= ts;
                }
                if let Some(s) = &mut t.shadow {
                    s.offset = [s.offset[0] * ts, s.offset[1] * ts];
                    s.blur *= ts;
                }
            }
            Some(Element::Image { rect, .. } | Element::Video { rect, .. } | Element::Shape { rect, .. }) => r(rect),
            None => {}
        }
    }
    l.size = to;
}

/// E6: Helvetica Neue (any of its names) becomes Segoe UI Variable in the stage layouts; a bold or
/// italic name keeps its weight in the text box.
pub fn stage_fonts(lib: &mut Library) -> Vec<Step> {
    let helvetica = |f: &str| f.replace([' ', '-'], "").to_lowercase().starts_with("helveticaneue");
    let mut steps: Vec<Step> = Vec::new();
    for l in &mut lib.stage_layouts {
        let mut by_font: Vec<(String, Vec<usize>)> = Vec::new();
        for (i, e) in l.elements.iter_mut().enumerate() {
            if let Some(Element::Text(t)) = &mut e.element
                && helvetica(&t.font)
            {
                let style = t.font.split_once('-').map_or("", |x| x.1);
                t.bold |= ["Bold", "Black", "Heavy", "Medium"].iter().any(|w| style.contains(w));
                t.italic |= style.contains("Italic");
                match by_font.iter_mut().find(|(f, _)| *f == t.font) {
                    Some((_, v)) => v.push(i),
                    None => by_font.push((t.font.clone(), vec![i])),
                }
                t.font = STAGE_FONT.into();
            }
        }
        steps.extend(by_font.into_iter().map(|(from, elements)| Step::ReplaceFont { layout: l.name.clone(), elements, from, to: STAGE_FONT.into() }));
    }
    steps
}

/// Puts back what `steps` changed, newest first.
pub fn undo(lib: &mut Library, steps: &[Step]) -> Result<(), String> {
    for step in steps.iter().rev() {
        match step {
            Step::RenameLook { from, to } => {
                lib.rename_look(to, from)?;
            }
            Step::CopyLook { to, .. } => lib.looks.retain(|l| &l.name != to),
            Step::RepointLook { from, to, slides } => {
                for (p, s) in slides {
                    let slide = lib.presentations.iter_mut().filter(|x| &x.id == p).flat_map(|x| x.groups.iter_mut().flat_map(|g| g.slides.iter_mut())).find(|x| &x.id == s);
                    for a in slide.into_iter().flat_map(|x| x.actions.iter_mut()) {
                        if matches!(a, Action::AudienceLook { name } if name == to) {
                            *a = Action::AudienceLook { name: from.clone() };
                        }
                    }
                }
            }
            Step::ArchiveLook { name } => lib.looks.iter_mut().filter(|l| &l.name == name).for_each(|l| l.archived = false),
            Step::RemoveActions { actions } => {
                lib.restore_actions(actions);
            }
            Step::RenameStageLayout { from, to } => {
                lib.rename_stage_layout(to, from)?;
            }
            Step::CopyStageLayout { to, .. } => lib.stage_layouts.retain(|l| &l.name != to),
            Step::Relink { links } => lib.restore_links(links),
            Step::RemoveRepeatedLooks { actions } => {
                lib.restore_actions(actions);
            }
            Step::SetTemplate { look, screen_id, before, .. } => {
                for s in lib.looks.iter_mut().filter(|l| &l.name == look).flat_map(|l| l.screens.iter_mut()).filter(|s| &s.screen_id == screen_id) {
                    s.template = before.clone();
                }
            }
            Step::SetBand { look, screen_id, before, .. } => {
                for s in lib.looks.iter_mut().filter(|l| &l.name == look).flat_map(|l| l.screens.iter_mut()).filter(|s| &s.screen_id == screen_id) {
                    s.band = *before;
                }
            }
            Step::ResizeStageLayout { before, .. } => {
                if let Some(l) = lib.stage_layouts.iter_mut().find(|l| l.id == before.id) {
                    // the name may have been changed since by a later step being undone first: keep it
                    *l = StageLayout { name: l.name.clone(), ..before.clone() };
                }
            }
            Step::Rundowns { playlists, rundowns, template } => {
                lib.rundowns.retain(|r| !rundowns.contains(&r.id));
                lib.templates.retain(|t| Some(&t.id) != template.as_ref());
                lib.playlists.splice(0..0, playlists.iter().cloned());
            }
            Step::ReplaceFont { layout, elements, from, .. } => {
                for l in lib.stage_layouts.iter_mut().filter(|l| &l.name == layout) {
                    for i in elements {
                        if let Some(Element::Text(t)) = l.elements.get_mut(*i).and_then(|e| e.element.as_mut()) {
                            t.font = from.clone();
                        }
                    }
                }
            }
        }
    }
    Ok(())
}

/// The renames among `steps`, in order: (looks, stage layouts), for settings that name them.
pub fn renames(steps: &[Step]) -> (Vec<(String, String)>, Vec<(String, String)>) {
    let (mut looks, mut stage) = (Vec::new(), Vec::new());
    for s in steps {
        match s {
            Step::RenameLook { from, to } => looks.push((from.clone(), to.clone())),
            Step::RenameStageLayout { from, to } => stage.push((from.clone(), to.clone())),
            _ => {}
        }
    }
    (looks, stage)
}

fn slide_actions(lib: &Library) -> impl Iterator<Item = &Action> {
    lib.presentations.iter().chain(&lib.props).flat_map(|p| p.groups.iter().flat_map(|g| &g.slides)).flat_map(|s| &s.actions)
}

fn copy_look(lib: &mut Library, from: &str, to: &str) -> Result<(), String> {
    let mut copy = lib.looks.iter().find(|l| l.name == from).cloned().ok_or_else(|| format!("no look {from}"))?;
    copy.id = format!("{}-{}", copy.id, to.to_lowercase());
    copy.name = to.into();
    lib.looks.push(copy);
    Ok(())
}

/// Look actions `from` on the slides of presentations `which` switch to `to`; returns the slides.
fn repoint(lib: &mut Library, from: &str, to: &str, which: &dyn Fn(&crate::model::Presentation) -> bool) -> Vec<(String, String)> {
    let mut slides = Vec::new();
    for p in lib.presentations.iter_mut().filter(|p| which(p)) {
        for s in p.groups.iter_mut().flat_map(|g| g.slides.iter_mut()) {
            let mut hit = false;
            for a in &mut s.actions {
                if matches!(a, Action::AudienceLook { name } if name == from) {
                    *a = Action::AudienceLook { name: to.into() };
                    hit = true;
                }
            }
            if hit {
                slides.push((p.id.clone(), s.id.clone()));
            }
        }
    }
    slides
}

/// Look actions naming a look the library does not have: they did nothing; Auto decides instead.
fn remove_unknown_looks(lib: &mut Library) -> Vec<RemovedAction> {
    let names: Vec<String> = lib.looks.iter().map(|l| l.name.clone()).collect();
    let mut removed = Vec::new();
    for p in &mut lib.presentations {
        for s in p.groups.iter_mut().flat_map(|g| g.slides.iter_mut()) {
            for (index, a) in s.actions.iter().enumerate() {
                if matches!(a, Action::AudienceLook { name } if !names.contains(name)) {
                    removed.push(RemovedAction { presentation_id: p.id.clone(), slide_id: s.id.clone(), index, action: a.clone() });
                }
            }
            s.actions.retain(|a| !matches!(a, Action::AudienceLook { name } if !names.contains(name)));
        }
    }
    removed
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::model::{Group, Look, Presentation, Screen, ScreenLook, StageElement, StageLink};

    fn text(t: &str, font: &str, size: f32) -> Element {
        Element::Text(TextBox { text: t.into(), font: font.into(), size, rect: [0.0, 0.0, 960.0, 540.0], ..Default::default() })
    }

    // E1 to E4 and E6 on a small library, then undone in reverse.
    #[test]
    fn the_editors_steps_and_their_undo() {
        let screen = |id: &str, stage: bool, output: &str, w, h| Screen { id: id.into(), name: id.into(), stage, output: output.into(), width: w, height: h, ..Default::default() };
        let slide = |id: &str, look: Option<&str>| crate::model::Slide {
            id: id.into(),
            elements: vec![text("Haleluya", "GillSansMT-Bold", 60.0)],
            actions: look.map(|n| Action::AudienceLook { name: n.into() }).into_iter().collect(),
            ..Default::default()
        };
        let mut lib = Library {
            screens: vec![screen("Broadcast", false, "ndi:NDI 1", 1920, 1080), screen("Screen", false, "ndi:VMix", 1920, 1080), screen("Stage", true, "display:x", 1024, 768)],
            looks: vec![
                Look {
                    name: "Lirik".into(),
                    screens: vec![
                        ScreenLook { screen_id: "Screen".into(), foreground: true, background: true, ..Default::default() },
                        ScreenLook { screen_id: "Broadcast".into(), foreground: true, template: Some(crate::model::Slide { size: [1920.0, 1080.0], elements: vec![Element::Text(TextBox { rect: [240.0, 833.0, 1440.0, 174.0], ..Default::default() })], ..Default::default() }), ..Default::default() },
                    ],
                    ..Default::default()
                },
                Look { name: "Ayat".into(), ..Default::default() },
            ],
            presentations: vec![Presentation { id: "p".into(), library: "Song".into(), groups: vec![Group { slides: vec![slide("a", Some("Lirik")), slide("b", Some("Ayat")), slide("c", None)], ..Default::default() }], ..Default::default() }],
            stage_layouts: vec![StageLayout {
                id: "l".into(),
                name: "Lirik".into(),
                size: [1920.0, 1080.0],
                background: None,
                elements: vec![StageElement { rect: [0.0, 0.0, 960.0, 540.0], element: Some(text("", "HelveticaNeue-Bold", 100.0)), link: StageLink::Clock }],
                ..Default::default()
            }],
            ..Default::default()
        };
        let before = serde_json::to_string(&lib).unwrap();
        let mut steps: Vec<Step> = repeated_looks(&mut lib).into_iter().collect();
        steps.extend(soft_band(&mut lib));
        steps.extend(one_style(&mut lib));
        steps.extend(projector_layouts(&mut lib));
        steps.extend(stage_fonts(&mut lib));
        let actions = |l: &Library| l.presentations[0].groups[0].slides.iter().map(|s| s.actions.len()).collect::<Vec<_>>();
        assert_eq!(actions(&lib), [0, 1, 0], "E2: Lirik on a song slide repeats the automatic look; Ayat stays");
        let row = |l: &Library, id: &str| l.looks[0].screens.iter().find(|s| s.screen_id == id).unwrap().clone();
        assert_eq!(row(&lib, "Broadcast").band, Band::SOFT, "E3");
        assert_eq!((row(&lib, "Screen").band, row(&lib, "Screen").template.is_some()), (ONE_STYLE_BAND, true), "E1");
        assert_eq!(lib.main_screen().map(|s| s.id.as_str()), Some("Screen"));
        // The preset editor can put lyrics at the bottom. The named audience output stays the main one.
        let lirik = lib.looks.iter_mut().find(|l| l.name == "Lirik").unwrap();
        let screen = lirik.screens.iter_mut().find(|s| s.screen_id == "Screen").unwrap();
        let Element::Text(text) = &mut screen.template.as_mut().unwrap().elements[0] else { panic!() };
        text.rect = [188.0, 833.0, 1544.0, 174.0];
        assert_eq!(lib.main_screen().map(|s| s.id.as_str()), Some("Screen"));
        let l = &lib.stage_layouts[0];
        let Some(Element::Text(t)) = &l.elements[0].element else { panic!() };
        assert_eq!((l.size, l.elements[0].rect, (t.size * 100.0).round(), t.font.as_str(), t.bold), ([1024.0, 768.0], [0.0, 0.0, 512.0, 384.0], 5333.0, STAGE_FONT, true), "E4, E6");
        undo(&mut lib, &steps).unwrap();
        let mut back: serde_json::Value = serde_json::to_value(&lib).unwrap();
        // E6 keeps the bold the font's name implied: it draws the same
        back["stage_layouts"][0]["elements"][0]["element"]["bold"] = false.into();
        assert_eq!(back, serde_json::from_str::<serde_json::Value>(&before).unwrap());
    }
}
