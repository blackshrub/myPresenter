//! Importer for a ProPresenter 7 data folder (the user's Documents\ProPresenter, or a copy of it):
//! libraries of presentations, the three playlist documents and the configuration (screens, looks,
//! timers, props, stage layouts, messages). Broken files are skipped and counted, never fatal.

use super::rtf;
use crate::model::*;
use crate::pp7;
use prost::Message;
use std::path::Path;

#[derive(Debug, Default)]
pub struct Report {
    pub presentations: usize,
    pub skipped: Vec<(String, String)>,
}

/// Imports everything under `root` (the folder holding Libraries, Playlists and Configuration).
pub fn import(root: &Path) -> (Library, Report) {
    let mut lib = Library::default();
    let mut report = Report::default();
    let mut seen = std::collections::HashSet::new();
    // "<library>/<file stem>", lowercased -> presentation id, for playlist items (they name files)
    let mut by_file: std::collections::HashMap<String, String> = std::collections::HashMap::new();
    if let Ok(libraries) = std::fs::read_dir(root.join("Libraries")) {
        let mut dirs: Vec<_> = libraries.flatten().filter(|e| e.path().is_dir()).collect();
        dirs.sort_by_key(|e| e.file_name());
        for dir in dirs {
            let name = dir.file_name().to_string_lossy().into_owned();
            let mut files: Vec<_> = std::fs::read_dir(dir.path()).into_iter().flatten().flatten()
                .map(|e| e.path()).filter(|p| p.extension().is_some_and(|x| x.eq_ignore_ascii_case("pro"))).collect();
            files.sort();
            for file in files {
                match read::<pp7::Presentation>(&file) {
                    Ok(p) => {
                        let mut pres = presentation(&p, &name);
                        // Empty files also decode as valid, empty protobuf messages.
                        if pres.id.trim().is_empty() {
                            report.skipped.push((file.display().to_string(), "missing presentation ID".into()));
                            continue;
                        }
                        let stem = file.file_stem().unwrap_or_default().to_string_lossy();
                        // Preserve existing copy IDs where possible. Copies in
                        // different libraries can share both UUID and filename.
                        if !seen.insert(pres.id.clone()) {
                            let copy = format!("{}#{stem}", pres.id);
                            pres.id.clone_from(&copy);
                            let mut n = 2;
                            while !seen.insert(pres.id.clone()) {
                                pres.id = format!("{copy}#{n}");
                                n += 1;
                            }
                        }
                        by_file.insert(format!("{name}/{stem}").to_lowercase(), pres.id.clone());
                        lib.presentations.push(pres);
                    }
                    Err(e) => report.skipped.push((file.display().to_string(), e)),
                }
            }
        }
    }
    report.presentations = lib.presentations.len();
    for (file, target) in [("Library", &mut lib.playlists), ("Media", &mut lib.media_playlists), ("Audio", &mut lib.audio_playlists)] {
        match read::<pp7::PlaylistDocument>(&root.join("Playlists").join(file)) {
            Ok(doc) => {
                if let Some(rootnode) = &doc.root_node {
                    *target = playlist(rootnode).children;
                    for node in target.iter_mut() {
                        link_items(node, &by_file);
                    }
                }
            }
            Err(e) => report.skipped.push((format!("Playlists/{file}"), e)),
        }
    }
    let conf = root.join("Configuration");
    match read::<pp7::ProPresenterWorkspace>(&conf.join("Workspace")) {
        Ok(ws) => {
            lib.screens = ws.pro_screens.iter().map(screen).collect();
            for map in &ws.stage_layout_mappings {
                let (Some(screen), Some(layout)) = (&map.screen, &map.layout) else { continue };
                if let Some(sc) = lib.screens.iter_mut().find(|sc| sc.id == uuid(&screen.parameter_uuid)) {
                    sc.stage_layout = Some(layout.parameter_name.clone());
                }
            }
            let mut themes = std::collections::HashMap::new();
            lib.looks = ws.audience_looks.iter().map(|l| look(l, root, &mut themes)).collect();
        }
        Err(e) => report.skipped.push(("Configuration/Workspace".into(), e)),
    }
    match read::<pp7::TimersDocument>(&conf.join("Timers")) {
        Ok(doc) => lib.timers = doc.timers.iter().map(timer).collect(),
        Err(e) => report.skipped.push(("Configuration/Timers".into(), e)),
    }
    match read::<pp7::PropDocument>(&conf.join("Props")) {
        Ok(doc) => {
            lib.props = doc
                .cues
                .iter()
                .map(|c| Presentation {
                    id: uuid(&c.uuid),
                    name: c.name.clone(),
                    library: "Props".into(),
                    groups: vec![Group { id: uuid(&c.uuid), name: c.name.clone(), color: None, slides: vec![slide(c)] }],
                    ..Default::default()
                })
                .collect()
        }
        Err(e) => report.skipped.push(("Configuration/Props".into(), e)),
    }
    match read::<pp7::stage::Document>(&conf.join("Stage")) {
        Ok(doc) => lib.stage_layouts = doc.layouts.iter().map(stage_layout).collect(),
        Err(e) => report.skipped.push(("Configuration/Stage".into(), e)),
    }
    match read::<pp7::MessageDocument>(&conf.join("Messages")) {
        Ok(doc) => lib.messages = doc.messages.iter().map(|m| m.title.clone()).collect(),
        Err(e) => report.skipped.push(("Configuration/Messages".into(), e)),
    }
    (lib, report)
}

/// One .pro file, for the import of songs.
pub(super) fn single(bytes: &[u8]) -> Result<Presentation, String> {
    decode::<pp7::Presentation>(bytes).map(|p| presentation(&p, ""))
}

fn read<T: Message + Default>(path: &Path) -> Result<T, String> {
    decode(&std::fs::read(path).map_err(|e| e.to_string())?)
}

fn decode<T: Message + Default>(bytes: &[u8]) -> Result<T, String> {
    T::decode(bytes).map_err(|e| format!("not a ProPresenter 7 file: {e}"))
}

fn uuid(u: &Option<pp7::Uuid>) -> String {
    u.as_ref().map(|u| u.string.clone()).unwrap_or_default()
}

fn color(c: &Option<pp7::Color>) -> Option<[f32; 4]> {
    c.as_ref().map(|c| [c.red, c.green, c.blue, c.alpha])
}

fn url_path(u: &Option<pp7::Url>) -> String {
    match u.as_ref().and_then(|u| u.storage.as_ref()) {
        Some(pp7::url::Storage::AbsoluteString(s)) => s.strip_prefix("file:///").map(|p| p.replace("%20", " ")).unwrap_or_else(|| s.clone()),
        Some(pp7::url::Storage::RelativePath(s)) => s.clone(),
        None => String::new(),
    }
}

fn transition(t: &Option<pp7::Transition>) -> Option<Transition> {
    let t = t.as_ref()?;
    let name = t.effect.as_ref().map(|e| if e.name.is_empty() { e.render_id.clone() } else { e.name.clone() }).unwrap_or_else(|| "Cut".into());
    use pp7::effect::effect_variable::{Type, effect_direction::EffectDirection};
    let direction = t.effect.as_ref().and_then(|e| {
        e.variables.iter().find_map(|v| match &v.r#type {
            Some(Type::Direction(d)) => EffectDirection::try_from(d.direction).ok().map(|d| format!("{d:?}").to_lowercase()),
            _ => None,
        })
    });
    Some(Transition { name, duration: t.duration as f32, direction })
}

fn presentation(p: &pp7::Presentation, library: &str) -> Presentation {
    let cues: std::collections::HashMap<String, &pp7::Cue> = p.cues.iter().map(|c| (uuid(&c.uuid), c)).collect();
    let groups = p
        .cue_groups
        .iter()
        .map(|g| {
            let group = g.group.clone().unwrap_or_default();
            Group {
                id: uuid(&group.uuid),
                name: group.name.clone(),
                color: color(&group.color),
                slides: g.cue_identifiers.iter().filter_map(|id| cues.get(&id.string)).map(|c| slide(c)).collect(),
            }
        })
        .collect();
    Presentation {
        id: uuid(&p.uuid),
        name: p.name.clone(),
        library: library.to_owned(),
        groups,
        arrangements: p.arrangements.iter().map(|a| Arrangement { id: uuid(&a.uuid), name: a.name.clone(), groups: a.group_identifiers.iter().map(|g| g.string.clone()).collect() }).collect(),
        selected_arrangement: p.selected_arrangement.as_ref().map(|u| u.string.clone()).filter(|s| !s.is_empty()),
        ccli_song_number: p.ccli.as_ref().map(|c| c.song_number).filter(|n| *n > 0),
        bible_reference: p.bible_reference.as_ref().map(|b| {
            let range = |r: &Option<pp7::IntRange>| r.as_ref().map(|r| if r.end > r.start { format!("{}-{}", r.start, r.end) } else { r.start.to_string() }).unwrap_or_default();
            format!("{} {}:{} {}", b.book_name, range(&b.chapter_range), range(&b.verse_range), b.translation_display_abbreviation).trim().to_owned()
        }),
        transition: transition(&p.transition),
        ..Default::default()
    }
}

/// The cue's completion. The church's library has Next and First after a time (179 and 16 slides);
/// ProPresenter's after first or last action has no time and imports as 0 s (a video that plays once
/// holds its slide until it ends anyway). Random and Cue targets are not in it and are left out.
fn completion(cue: &pp7::Cue) -> Option<Completion> {
    use pp7::cue::{CompletionActionType as After, CompletionTargetType as To};
    let target = match To::try_from(cue.completion_target_type) {
        Ok(To::Next) => CompletionTarget::Next,
        Ok(To::First) => CompletionTarget::First,
        _ => return None,
    };
    let seconds = if cue.completion_action_type == After::AfterTime as i32 { cue.completion_time.max(0.0) } else { 0.0 };
    Some(Completion { target, seconds })
}

fn slide(cue: &pp7::Cue) -> Slide {
    let mut out = Slide { id: uuid(&cue.uuid), label: cue.name.clone(), enabled: cue.is_enabled, size: [1920.0, 1080.0], completion: completion(cue), ..Default::default() };
    for action in &cue.actions {
        match &action.action_type_data {
            Some(pp7::action::ActionTypeData::Slide(s)) => {
                if let Some(pp7::action::slide_type::Slide::Prop(ps)) = &s.slide {
                    // a prop is one slide drawn over everything on screens whose look shows props
                    if let Some(base) = &ps.base_slide {
                        if let Some(size) = &base.size {
                            out.size = [size.width as f32, size.height as f32];
                        }
                        out.elements = base.elements.iter().rev().filter_map(|e| e.element.as_ref()).filter(|e| !e.hidden).filter_map(element).collect();
                    }
                    out.transition = transition(&ps.transition);
                }
                if let Some(pp7::action::slide_type::Slide::Presentation(ps)) = &s.slide {
                    if let Some(base) = &ps.base_slide {
                        if let Some(size) = &base.size {
                            out.size = [size.width as f32, size.height as f32];
                        }
                        out.background = base.draws_background_color.then(|| color(&base.background_color)).flatten();
                        // ProPresenter lists elements front to back; the model stores drawing order, back to front.
                        out.elements = base.elements.iter().rev().filter_map(|e| e.element.as_ref()).filter(|e| !e.hidden).filter_map(element).collect();
                    }
                    out.notes = ps.notes.as_ref().map(|n| rtf::plain_text(&n.rtf_data)).unwrap_or_default();
                    out.transition = transition(&ps.transition);
                }
            }
            Some(pp7::action::ActionTypeData::Media(m)) => out.actions.push(Action::Media {
                path: url_path(&m.element.as_ref().and_then(|e| e.url.clone())),
                foreground: m.layer_type == pp7::action::LayerType::Foreground as i32,
                looping: true,
            }),
            Some(pp7::action::ActionTypeData::AudienceLook(l)) => out.actions.push(Action::AudienceLook { name: l.identification.as_ref().map(|i| i.parameter_name.clone()).unwrap_or_default() }),
            Some(pp7::action::ActionTypeData::Stage(s)) => {
                for a in &s.stage_screen_assignments {
                    let name = a.layout.as_ref().map(|l| l.parameter_name.clone()).unwrap_or_default();
                    if !name.is_empty() {
                        // an empty layout name leaves that stage screen as it is
                        out.actions.push(Action::StageLayout { screen_id: a.screen.as_ref().map(|s| uuid(&s.parameter_uuid)).unwrap_or_default(), name });
                    }
                }
            }
            Some(pp7::action::ActionTypeData::Timer(t)) => out.actions.push(Action::Timer { name: t.timer_identification.as_ref().map(|i| i.parameter_name.clone()).unwrap_or_default() }),
            Some(pp7::action::ActionTypeData::Clear(c)) => out.actions.push(Action::Clear { target: format!("{:?}", pp7::action::clear_type::ClearTargetLayer::try_from(c.target_layer).unwrap_or_default()).to_lowercase() }),
            Some(pp7::action::ActionTypeData::Prop(p)) => out.actions.push(Action::Prop { name: p.identification.as_ref().map(|i| i.parameter_name.clone()).unwrap_or_default() }),
            Some(pp7::action::ActionTypeData::Message(m)) => out.actions.push(Action::Message { name: m.message_identificaton.as_ref().map(|i| i.parameter_name.clone()).unwrap_or_default() }),
            Some(pp7::action::ActionTypeData::ClearGroup(g)) => out.actions.push(Action::ClearGroup { name: g.identification.as_ref().map(|i| i.parameter_name.clone()).unwrap_or_default() }),
            Some(pp7::action::ActionTypeData::SlideDestination(d)) => match pp7::action::stage_layout_type::SlideTarget::try_from(d.slide_target) {
                Ok(pp7::action::stage_layout_type::SlideTarget::StageOnly) => out.actions.push(Action::SlideDestination { stage_only: true }),
                Ok(pp7::action::stage_layout_type::SlideTarget::All) => out.actions.push(Action::SlideDestination { stage_only: false }),
                _ => {} // no change
            },
            Some(other) => out.actions.push(Action::Other { kind: format!("{other:?}").split(['(', ' ', '{']).next().unwrap_or("").to_owned() }),
            None => {}
        }
    }
    out
}

fn element(e: &pp7::graphics::Element) -> Option<Element> {
    element_with(e, false)
}

/// `keep_empty_text` keeps a text box whose text is empty, for its font and colour (stage elements
/// whose text comes from a data link).
fn element_with(e: &pp7::graphics::Element, keep_empty_text: bool) -> Option<Element> {
    let rect = e.bounds.as_ref().map(|b| {
        let (o, s) = (b.origin.clone().unwrap_or_default(), b.size.clone().unwrap_or_default());
        [o.x as f32, o.y as f32, s.width as f32, s.height as f32]
    })?;
    if let Some(text) = &e.text {
        // ProPresenter renders from the RTF, so its font, bold, size and colour win over the attributes.
        let parsed = rtf::parse(&text.rtf_data);
        let words = parsed.text.clone();
        // an empty text box with a fill is a shape (a theme's full-frame band, for instance)
        let filled = e.fill.as_ref().is_some_and(|f| f.enable);
        if (keep_empty_text && !filled) || !words.trim().is_empty() {
            let attrs = text.attributes.clone().unwrap_or_default();
            let font = attrs.font.clone().unwrap_or_default();
            use pp7::graphics::text::{ScaleBehavior, VerticalAlignment, attributes::Capitalization};
            let shadow = text.shadow.as_ref().or(e.shadow.as_ref()).filter(|s| s.enable).map(|s| Shadow {
                color: color(&s.color).unwrap_or([0.0, 0.0, 0.0, 1.0]),
                offset: [(s.angle.to_radians().cos() * s.offset) as f32, (-s.angle.to_radians().sin() * s.offset) as f32],
                blur: s.radius as f32,
            });
            let align = attrs.paragraph_style.as_ref().map_or(Align::Center, |p| match p.alignment {
                0 => Align::Left,
                1 => Align::Right,
                3 => Align::Justified,
                _ => Align::Center,
            });
            return Some(Element::Text(TextBox {
                name: e.name.clone(),
                rect,
                text: words,
                font: parsed.font.clone().unwrap_or_else(|| if font.family.is_empty() { font.name.clone() } else { font.family.clone() }),
                size: parsed.size.unwrap_or(font.size as f32),
                bold: parsed.bold.unwrap_or(font.bold),
                italic: parsed.italic.unwrap_or(font.italic),
                color: parsed.color.unwrap_or(match &attrs.fill {
                    Some(pp7::graphics::text::attributes::Fill::TextSolidFill(c)) => [c.red, c.green, c.blue, c.alpha],
                    _ => [1.0, 1.0, 1.0, 1.0],
                }),
                all_caps: attrs.capitalization == Capitalization::AllCaps as i32,
                align,
                valign: match VerticalAlignment::try_from(text.vertical_alignment).unwrap_or(VerticalAlignment::Middle) {
                    VerticalAlignment::Top => VAlign::Top,
                    VerticalAlignment::Bottom => VAlign::Bottom,
                    VerticalAlignment::Middle => VAlign::Middle,
                },
                scale: match ScaleBehavior::try_from(text.scale_behavior).unwrap_or(ScaleBehavior::ScaleFontDown) {
                    ScaleBehavior::None | ScaleBehavior::AdjustContainerHeight => TextScale::Fixed,
                    ScaleBehavior::ScaleFontDown => TextScale::ShrinkToFit,
                    ScaleBehavior::ScaleFontUp | ScaleBehavior::ScaleFontUpDown => TextScale::GrowAndShrink,
                },
                stroke: (attrs.stroke_width > 0.0).then(|| Stroke { width: attrs.stroke_width as f32, color: color(&attrs.stroke_color).unwrap_or([0.0, 0.0, 0.0, 1.0]) }),
                shadow,
                ..Default::default()
            }));
        }
    }
    match e.fill.as_ref().filter(|f| f.enable).and_then(|f| f.fill_type.as_ref()) {
        Some(pp7::graphics::fill::FillType::Media(m)) => Some(match &m.type_properties {
            Some(pp7::media::TypeProperties::Video(v)) => Element::Video {
                name: e.name.clone(),
                rect,
                path: url_path(&m.url),
                opacity: e.opacity as f32,
                looping: v.transport.as_ref().is_some_and(|t| t.playback_behavior != pp7::media::transport_properties::PlaybackBehavior::Stop as i32),
            },
            _ => Element::Image { name: e.name.clone(), rect, path: url_path(&m.url), opacity: e.opacity as f32, group: String::new() },
        }),
        Some(pp7::graphics::fill::FillType::Color(c)) => Some(Element::Shape { name: e.name.clone(), rect, color: [c.red, c.green, c.blue, c.alpha * e.opacity as f32], style: None }),
        _ => None,
    }
}

/// Fills in presentation_id of playlist items from the file they name (...\Libraries\<library>\<name>.pro).
fn link_items(node: &mut PlaylistNode, by_file: &std::collections::HashMap<String, String>) {
    for item in &mut node.items {
        if let PlaylistItem::Presentation { presentation_id, path, .. } = item {
            let parts: Vec<&str> = path.split(['\\', '/']).collect();
            if let [.., library, file] = parts[..] {
                let stem = file.rsplit_once('.').filter(|(_, ext)| ext.eq_ignore_ascii_case("pro"))
                    .map_or(file, |(stem, _)| stem);
                *presentation_id = by_file.get(&format!("{library}/{stem}").to_lowercase()).cloned();
            }
        }
    }
    for child in &mut node.children {
        link_items(child, by_file);
    }
}

fn playlist(p: &pp7::Playlist) -> PlaylistNode {
    let mut node = PlaylistNode { id: uuid(&p.uuid), name: p.name.clone(), ..Default::default() };
    match &p.children_type {
        Some(pp7::playlist::ChildrenType::Playlists(list)) => node.children = list.playlists.iter().map(playlist).collect(),
        Some(pp7::playlist::ChildrenType::Items(list)) => {
            node.items = list
                .items
                .iter()
                .filter_map(|it| {
                    let name = it.name.clone();
                    Some(match it.item_type.as_ref()? {
                        pp7::playlist_item::ItemType::Header(_) => PlaylistItem::Header { name },
                        pp7::playlist_item::ItemType::Presentation(pr) => PlaylistItem::Presentation {
                            name,
                            presentation_id: None,
                            path: url_path(&pr.document_path),
                            arrangement: pr.arrangement.as_ref().map(|a| a.string.clone()).filter(|s| !s.is_empty()),
                            group_order: Vec::new(),
                            background_path: None,
                            display_preset_id: None,
                            display_override: None,
                            timing: None,
                            slide_range: None,
                        },
                        pp7::playlist_item::ItemType::Cue(c) => match c.actions.iter().find_map(|a| match &a.action_type_data {
                            Some(pp7::action::ActionTypeData::Media(m)) => Some(url_path(&m.element.as_ref().and_then(|e| e.url.clone()))),
                            _ => None,
                        }) {
                            Some(path) => PlaylistItem::Media { name, path, standalone: false, display_preset_id: None, display_override: None, playback: None },
                            None => PlaylistItem::Cue { name },
                        },
                        pp7::playlist_item::ItemType::Placeholder(_) => PlaylistItem::Placeholder { name },
                        _ => PlaylistItem::Cue { name },
                    })
                })
                .collect()
        }
        None => {}
    }
    node
}

fn screen(s: &pp7::ProPresenterScreen) -> Screen {
    let first = match &s.arrangement {
        Some(pp7::pro_presenter_screen::Arrangement::ArrangementSingle(a)) => a.screens.first().cloned(),
        _ => None,
    };
    let display = first.as_ref().and_then(|f| f.output_display.clone()).unwrap_or_default();
    let mode = display.mode.clone().unwrap_or_default();
    let kind = format!("{:?}", pp7::output_display::Type::try_from(display.r#type).unwrap_or_default());
    use pp7::screen::alpha_settings::Mode as AlphaMode;
    let alpha = first.as_ref().and_then(|f| f.alpha_settings.clone()).and_then(|a| AlphaMode::try_from(a.mode).ok()).unwrap_or(AlphaMode::Disabled);
    Screen {
        id: uuid(&s.uuid),
        name: s.name.clone(),
        stage: s.screen_type == pp7::pro_presenter_screen::ScreenType::Stage as i32,
        output: match kind.as_str() {
            "Ndi" => format!("ndi:{}", display.name),
            // render_id is the monitor's device interface path: it names one physical monitor
            "Screen" => format!("display:{}", if display.render_id.is_empty() { &display.name } else { &display.render_id }),
            _ => "none".into(),
        },
        width: mode.width as u32,
        height: mode.height as u32,
        fps: mode.refresh_rate,
        premultiplied_alpha: alpha == AlphaMode::Premultiplied,
        alpha: matches!(alpha, AlphaMode::Premultiplied | AlphaMode::Straight),
        key: None,
        stage_layout: None,
    }
}

/// Theme documents read so far, by path.
type Themes = std::collections::HashMap<String, Option<pp7::template::Document>>;

fn look(l: &pp7::ProAudienceLook, root: &Path, themes: &mut Themes) -> Look {
    Look {
        id: uuid(&l.uuid),
        name: l.name.clone(),
        screens: l
            .screen_looks
            .iter()
            .map(|s| ScreenLook {
                screen_id: uuid(&s.pro_screen_uuid),
                foreground: s.presentation_foreground_enabled,
                background: s.presentation_background_enabled,
                props: s.props_enabled || s.props_layer_enabled,
                messages: s.messages_layer_enabled,
                announcements: s.announcements_enabled,
                live_video: s.live_video_enabled,
                theme: Some(url_path(&s.template_document_file_path)).filter(|p| !p.is_empty()),
                template: theme_slide(&url_path(&s.template_document_file_path), &uuid(&s.template_slide_uuid), root, themes),
                band: Default::default(),
                design: None,
            })
            .collect(),
        ..Default::default()
    }
}

/// The slide `slide_id` of the theme at `path`. The path is the Windows path ProPresenter saved; on
/// another machine (the server's copy) it is found again under `root`/Themes.
fn theme_slide(path: &str, slide_id: &str, root: &Path, themes: &mut Themes) -> Option<Slide> {
    if path.is_empty() || slide_id.is_empty() {
        return None;
    }
    let doc = themes.entry(path.to_owned()).or_insert_with(|| {
        let saved = Path::new(path);
        let unix = path.replace('\\', "/");
        let local = unix.find("/Themes/").map(|i| root.join(&unix[i + 1..]));
        let file = if saved.exists() { saved.to_path_buf() } else { local? };
        read::<pp7::template::Document>(&file).ok()
    });
    let base = doc.as_ref()?.slides.iter().filter_map(|s| s.base_slide.as_ref()).find(|b| uuid(&b.uuid) == slide_id)?;
    Some(Slide {
        id: slide_id.to_owned(),
        size: base.size.as_ref().map_or([1920.0, 1080.0], |s| [s.width as f32, s.height as f32]),
        background: base.draws_background_color.then(|| color(&base.background_color)).flatten(),
        // front to back in the file; text boxes are kept even when empty, for their style
        elements: base.elements.iter().rev().filter_map(|e| e.element.as_ref()).filter(|e| !e.hidden).filter_map(|e| element_with(e, true)).collect(),
        enabled: true,
        ..Default::default()
    })
}

fn timer(t: &pp7::Timer) -> Timer {
    let config = t.configuration.clone().unwrap_or_default();
    Timer {
        id: uuid(&t.uuid),
        name: t.name.clone(),
        countdown_seconds: match &config.timer_type {
            Some(pp7::timer::configuration::TimerType::Countdown(c)) => Some(c.duration),
            _ => None,
        },
        allows_overrun: config.allows_overrun,
    }
}

fn stage_layout(l: &pp7::stage::Layout) -> StageLayout {
    let slide = l.slide.clone().unwrap_or_default();
    let size = slide.size.as_ref().map_or([1920.0, 1080.0], |s| [s.width as f32, s.height as f32]);
    let background = if slide.draws_background_color { color(&slide.background_color) } else { None };
    let mut elements: Vec<StageElement> = slide
        .elements
        .iter()
        .filter_map(|e| {
            let g = e.element.as_ref().filter(|g| !g.hidden)?;
            let b = g.bounds.clone()?;
            let (o, sz) = (b.origin.unwrap_or_default(), b.size.unwrap_or_default());
            let link = e.data_links.first().and_then(|d| d.property_type.as_ref()).map_or(StageLink::None, stage_link);
            let element = element_with(g, link != StageLink::None);
            Some(StageElement { rect: [o.x as f32, o.y as f32, sz.width as f32, sz.height as f32], element, link })
        })
        .collect();
    elements.reverse(); // stored front to back, like slide elements
    StageLayout { id: uuid(&l.uuid), name: l.name.clone(), size, background, elements, ..Default::default() }
}

fn stage_link(p: &pp7::slide::element::data_link::PropertyType) -> StageLink {
    use pp7::slide::element::data_link::{PropertyType as P, SlideSourceType, slide_text::TextSourceOption};
    let next = |source: i32| source == SlideSourceType::NextSlide as i32;
    match p {
        P::SlideText(t) => StageLink::SlideText { next: next(t.source_slide), notes: t.source_option == TextSourceOption::Notes as i32 },
        P::SlideImage(i) => StageLink::SlideImage { next: next(i.source_slide) },
        P::TimerText(t) => StageLink::Timer { name: t.timer_name.clone() },
        P::ClockText(_) => StageLink::Clock,
        P::StageMessage(_) => StageLink::Message,
        P::OutputScreen(o) => StageLink::OutputScreen { screen_id: uuid(&o.screen_id) },
        other => StageLink::Other { name: format!("{other:?}").split(['(', ' ', '{']).next().unwrap_or("").to_owned() },
    }
}
