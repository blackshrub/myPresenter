//! engine::model <-> protobuf, kept separate so the core's model can change without touching the wire
//! (owner's decision). Both directions are exact: model -> pb -> model gives the same document.

use crate::pb;
use engine::model as m;

fn rgba(v: &[f32]) -> Option<[f32; 4]> {
    (v.len() == 4).then(|| [v[0], v[1], v[2], v[3]])
}
fn arr<const N: usize>(v: &[f32]) -> [f32; N] {
    let mut a = [0.0; N];
    for (d, s) in a.iter_mut().zip(v) {
        *d = *s;
    }
    a
}

fn transition(t: &m::Transition) -> pb::Transition {
    pb::Transition { name: t.name.clone(), duration: t.duration, direction: t.direction.clone() }
}
fn transition_back(t: &pb::Transition) -> m::Transition {
    m::Transition { name: t.name.clone(), duration: t.duration, direction: t.direction.clone() }
}

pub fn presentation(p: &m::Presentation) -> pb::Presentation {
    pb::Presentation {
        id: p.id.clone(),
        name: p.name.clone(),
        library: p.library.clone(),
        groups: p
            .groups
            .iter()
            .map(|g| pb::Group {
                id: g.id.clone(),
                name: g.name.clone(),
                color: g.color.map(|c| c.to_vec()).unwrap_or_default(),
                slides: g.slides.iter().map(slide).collect(),
            })
            .collect(),
        arrangements: p.arrangements.iter().map(|a| pb::Arrangement { id: a.id.clone(), name: a.name.clone(), groups: a.groups.clone() }).collect(),
        selected_arrangement: p.selected_arrangement.clone(),
        ccli_song_number: p.ccli_song_number,
        bible_reference: p.bible_reference.clone(),
        transition: p.transition.as_ref().map(transition),
        verified: p.verified,
        lyrics_unchecked: p.lyrics_unchecked,
        deck: p.deck.as_ref().map(deck),
        liturgy_screen_id: p.liturgy_screen_id.clone(),
    }
}

pub fn resume(p: &m::ResumePoint) -> pb::ResumePoint {
    pb::ResumePoint {
        segment_id: p.segment_id.clone(), presentation_id: p.presentation_id.clone(),
        revision: p.revision, slide_id: p.slide_id.clone(), index: p.index,
        occurrence: p.occurrence, confirmed_ms: p.confirmed_ms, preset: p.preset.clone(),
        hidden: p.hidden.clone(),
    }
}

pub fn deck(d: &m::DeckImport) -> pb::DeckImport {
    pb::DeckImport {
        original_id: d.original_id.clone(),
        editable_source: d.editable_source, review_pages: d.review_pages.clone(), overflow_pages: d.overflow_pages.clone(),
        file: d.file.clone(),
        pictures: match d.pictures {
            m::DeckPictures::Canva => pb::DeckPictures::Canva,
            m::DeckPictures::Pdf => pb::DeckPictures::Pdf,
            m::DeckPictures::PowerPoint => pb::DeckPictures::Powerpoint,
            m::DeckPictures::Renderer => pb::DeckPictures::Renderer,
        } as i32,
        missing_fonts: d.missing_fonts.iter().map(|f| pb::MissingFont { substitutes: f.substitutes.clone(), family: f.family.clone(), slides: f.slides.clone() }).collect(),
    }
}

fn deck_back(d: &pb::DeckImport) -> Option<m::DeckImport> {
    let pictures = match pb::DeckPictures::try_from(d.pictures) {
        Ok(pb::DeckPictures::Canva) => m::DeckPictures::Canva,
        Ok(pb::DeckPictures::Pdf) => m::DeckPictures::Pdf,
        Ok(pb::DeckPictures::Powerpoint) => m::DeckPictures::PowerPoint,
        Ok(pb::DeckPictures::Renderer) => m::DeckPictures::Renderer,
        _ => return None,
    };
    Some(m::DeckImport { original_id: d.original_id.clone(), editable_source: d.editable_source, review_pages: d.review_pages.clone(), overflow_pages: d.overflow_pages.clone(), file: d.file.clone(), pictures, missing_fonts: d.missing_fonts.iter().map(|f| m::MissingFont { substitutes: f.substitutes.clone(), family: f.family.clone(), slides: f.slides.clone() }).collect() })
}

pub fn presentation_back(p: &pb::Presentation) -> m::Presentation {
    m::Presentation {
        id: p.id.clone(),
        name: p.name.clone(),
        library: p.library.clone(),
        groups: p
            .groups
            .iter()
            .map(|g| m::Group { id: g.id.clone(), name: g.name.clone(), color: rgba(&g.color), slides: g.slides.iter().map(slide_back).collect() })
            .collect(),
        arrangements: p.arrangements.iter().map(|a| m::Arrangement { id: a.id.clone(), name: a.name.clone(), groups: a.groups.clone() }).collect(),
        selected_arrangement: p.selected_arrangement.clone(),
        ccli_song_number: p.ccli_song_number,
        bible_reference: p.bible_reference.clone(),
        transition: p.transition.as_ref().map(transition_back),
        verified: p.verified,
        lyrics_unchecked: p.lyrics_unchecked,
        spelling: Default::default(), // the core's record and the reference verdict: a replace keeps them
        reference: None,
        deck: p.deck.as_ref().and_then(deck_back),
        liturgy_screen_id: p.liturgy_screen_id.clone(),
    }
}

pub fn correction(c: &m::Correction) -> pb::Correction {
    pb::Correction {
        id: c.id,
        slide_id: c.slide_id.clone(),
        element: c.element,
        rule: c.rule.clone(),
        at: c.at,
        before: c.before.clone(),
        after: c.after.clone(),
        auto: c.auto,
        decided_by: c.decided_by.clone(),
        private: c.private,
    }
}

pub fn correction_back(c: &pb::Correction) -> m::Correction {
    m::Correction {
        id: c.id,
        slide_id: c.slide_id.clone(),
        element: c.element,
        rule: c.rule.clone(),
        at: c.at,
        before: c.before.clone(),
        after: c.after.clone(),
        auto: c.auto,
        undone: false,
        decided_by: c.decided_by.clone(),
        private: c.private,
    }
}

fn lyric_style(style: &m::LyricStyle) -> pb::LyricStyle {
    pb::LyricStyle {
        font: style.font.clone(), size: style.size, color: style.color.to_vec(),
        bold: style.bold, italic: style.italic, all_caps: style.all_caps,
    }
}

fn lyric_style_back(style: &pb::LyricStyle) -> m::LyricStyle {
    m::LyricStyle {
        font: style.font.clone(), size: style.size, color: arr(&style.color),
        bold: style.bold, italic: style.italic, all_caps: style.all_caps,
    }
}

pub fn slide(s: &m::Slide) -> pb::Slide {
    pb::Slide {
        id: s.id.clone(),
        label: s.label.clone(),
        enabled: s.enabled,
        size: s.size.to_vec(),
        background: s.background.map(|c| c.to_vec()).unwrap_or_default(),
        elements: s.elements.iter().map(|e| pb::Element { kind: Some(element(e)) }).collect(),
        actions: s.actions.iter().map(|a| pb::Action { kind: Some(action(a)) }).collect(),
        notes: s.notes.clone(),
        transition: s.transition.as_ref().map(transition),
        pptx_track: s.pptx_track.iter().flatten().copied().collect(),
        pptx_alpha: s.pptx_alpha,
        pptx_audio: s.pptx_audio.clone(),
        pptx_phases: s.pptx_phases.iter().map(|p| pb::PptxPhase {
            delay_ms: p.delay_ms, transition: Some(transition(&p.transition)),
            bounds: p.bounds.map(|rect| rect.to_vec()).unwrap_or_default(),
        }).collect(),
        completion: s.completion.map(|c| pb::Completion {
            target: match c.target {
                m::CompletionTarget::Next => pb::CompletionTarget::Next,
                m::CompletionTarget::First => pb::CompletionTarget::First,
            } as i32,
            seconds: c.seconds,
        }),
        lyric_languages: s.lyric_languages.as_ref().map(|x| pb::LyricLanguages {
            source: x.source.clone(), primary: x.primary.clone(),
            continuation_of: x.continuation_of.clone(), pairs_per_slide: x.pairs_per_slide,
            translations: x.translations.iter().map(|t| pb::LyricTranslation { language: t.language.clone(), text: t.text.clone() }).collect(),
        }),
        source_text: s.source_text.as_ref().map(|t| pb::SourceText { paragraphs: t.paragraphs.clone(), clicks: t.clicks.clone() }),
    }
}

pub fn slide_back(s: &pb::Slide) -> m::Slide {
    m::Slide {
        id: s.id.clone(),
        label: s.label.clone(),
        enabled: s.enabled,
        size: arr(&s.size),
        background: rgba(&s.background),
        elements: s.elements.iter().filter_map(|e| e.kind.as_ref().map(element_back)).collect(),
        actions: s.actions.iter().filter_map(|a| a.kind.as_ref().map(action_back)).collect(),
        notes: s.notes.clone(),
        transition: s.transition.as_ref().map(transition_back),
        pptx_track: s.pptx_track.chunks_exact(4).take(65).map(arr).collect(),
        pptx_alpha: s.pptx_alpha,
        pptx_audio: s.pptx_audio.clone(),
        pptx_phases: s.pptx_phases.iter().filter_map(|p| Some(m::PptxPhase {
            delay_ms: p.delay_ms, transition: transition_back(p.transition.as_ref()?),
            bounds: p.bounds.as_slice().try_into().ok(),
        })).collect(),
        completion: s.completion.as_ref().and_then(|c| {
            let target = match pb::CompletionTarget::try_from(c.target) {
                Ok(pb::CompletionTarget::Next) => m::CompletionTarget::Next,
                Ok(pb::CompletionTarget::First) => m::CompletionTarget::First,
                _ => return None,
            };
            Some(m::Completion { target, seconds: c.seconds.max(0.0) })
        }),
        lyric_languages: s.lyric_languages.as_ref().map(|x| Box::new(m::LyricLanguages {
            source: x.source.clone(), primary: x.primary.clone(),
            continuation_of: x.continuation_of.clone(), pairs_per_slide: x.pairs_per_slide,
            translations: x.translations.iter().map(|t| m::LyricTranslation { language: t.language.clone(), text: t.text.clone() }).collect(),
        })),
        source_text: s.source_text.as_ref().map(|t| m::SourceText { paragraphs: t.paragraphs.clone(), clicks: t.clicks.clone() }),
        playback: None,
    }
}

pub fn element(e: &m::Element) -> pb::element::Kind {
    use pb::element::Kind as E;
    match e {
        m::Element::Text(t) => E::Text(pb::TextBox {
            name: t.name.clone(),
            rect: t.rect.to_vec(),
            text: t.text.clone(),
            font: t.font.clone(),
            size: t.size,
            bold: t.bold,
            italic: t.italic,
            color: t.color.to_vec(),
            all_caps: t.all_caps,
            align: match t.align {
                m::Align::Center => pb::Align::Center,
                m::Align::Left => pb::Align::Left,
                m::Align::Right => pb::Align::Right,
                m::Align::Justified => pb::Align::Justified,
            } as i32,
            valign: match t.valign {
                m::VAlign::Middle => pb::VAlign::Middle,
                m::VAlign::Top => pb::VAlign::Top,
                m::VAlign::Bottom => pb::VAlign::Bottom,
            } as i32,
            scale: match t.scale {
                m::TextScale::ShrinkToFit => pb::TextScale::ShrinkToFit,
                m::TextScale::Fixed => pb::TextScale::Fixed,
                m::TextScale::GrowAndShrink => pb::TextScale::GrowAndShrink,
            } as i32,
            stroke: t.stroke.as_ref().map(|s| pb::Stroke { width: s.width, color: s.color.to_vec() }),
            shadow: t.shadow.as_ref().map(|s| pb::Shadow { color: s.color.to_vec(), offset: s.offset.to_vec(), blur: s.blur }),
            group: t.group.clone(),
            field: text_field(t.field) as i32,
        }),
        m::Element::Image { name, rect, path, opacity, group } => E::Image(pb::Image { name: name.clone(), rect: rect.to_vec(), path: path.clone(), opacity: *opacity, group: group.clone() }),
        m::Element::Video { name, rect, path, opacity, looping } => {
            E::Video(pb::Video { name: name.clone(), rect: rect.to_vec(), path: path.clone(), opacity: *opacity, looping: *looping })
        }
        m::Element::Shape { name, rect, color, style } => E::Shape(pb::Shape {
            name: name.clone(), rect: rect.to_vec(), color: color.to_vec(), style: style.as_ref().map(shape_style),
        }),
    }
}

const FORMS: [(m::ShapeForm, pb::ShapeForm); 14] = [
    (m::ShapeForm::Rectangle, pb::ShapeForm::Rectangle), (m::ShapeForm::Ellipse, pb::ShapeForm::Ellipse),
    (m::ShapeForm::Triangle, pb::ShapeForm::Triangle), (m::ShapeForm::RightTriangle, pb::ShapeForm::RightTriangle),
    (m::ShapeForm::Diamond, pb::ShapeForm::Diamond), (m::ShapeForm::Polygon, pb::ShapeForm::Polygon),
    (m::ShapeForm::Star, pb::ShapeForm::Star), (m::ShapeForm::Arrow, pb::ShapeForm::Arrow),
    (m::ShapeForm::DoubleArrow, pb::ShapeForm::DoubleArrow), (m::ShapeForm::Chevron, pb::ShapeForm::Chevron),
    (m::ShapeForm::Cross, pb::ShapeForm::Cross), (m::ShapeForm::Heart, pb::ShapeForm::Heart),
    (m::ShapeForm::Bubble, pb::ShapeForm::Bubble), (m::ShapeForm::Line, pb::ShapeForm::Line),
];

fn shape_style(s: &m::ShapeStyle) -> pb::ShapeStyle {
    pb::ShapeStyle {
        form: FORMS.iter().find(|f| f.0 == s.form).map_or(0, |f| f.1 as i32),
        points: s.points, inner: s.inner, radius: s.radius,
        outline: s.outline.as_ref().map(|o| pb::Stroke { width: o.width, color: o.color.to_vec() }),
        dash: match s.dash { m::Dash::Solid => pb::Dash::Solid, m::Dash::Dashed => pb::Dash::Dashed, m::Dash::Dotted => pb::Dash::Dotted } as i32,
        gradient: s.gradient.as_ref().map(|g| pb::Gradient { color: g.color.to_vec(), angle: g.angle, radial: g.radial }),
        no_fill: s.no_fill, rotation: s.rotation, flip_x: s.flip_x, flip_y: s.flip_y, opacity: s.opacity,
        shadow: s.shadow.as_ref().map(|d| pb::Shadow { color: d.color.to_vec(), offset: d.offset.to_vec(), blur: d.blur }),
        blur: s.blur,
        group: s.group.clone(),
        hug: s.hug.map(|h| pb::Hug {
            target: h.target.map(|f| text_field(f) as i32), padding: h.padding.to_vec(),
            side: HUG_SIDES.iter().find(|x| x.0 == h.side).map_or(0, |x| x.1 as i32),
        }),
    }
}

const HUG_SIDES: [(m::HugSide, pb::HugSide); 8] = [
    (m::HugSide::Fill, pb::HugSide::Fill), (m::HugSide::Left, pb::HugSide::Left), (m::HugSide::Right, pb::HugSide::Right),
    (m::HugSide::Top, pb::HugSide::Top), (m::HugSide::Bottom, pb::HugSide::Bottom),
    (m::HugSide::TopLeft, pb::HugSide::TopLeft), (m::HugSide::TopRight, pb::HugSide::TopRight), (m::HugSide::Height, pb::HugSide::Height),
];

fn text_field(f: m::TextField) -> pb::TextField {
    match f {
        m::TextField::Typed => pb::TextField::Typed,
        m::TextField::Speaker => pb::TextField::Speaker,
        m::TextField::Topic => pb::TextField::Topic,
        m::TextField::Segment => pb::TextField::Segment,
        m::TextField::Initials => pb::TextField::Initials,
        m::TextField::Title => pb::TextField::Title,
        m::TextField::Service => pb::TextField::Service,
        m::TextField::Clock => pb::TextField::Clock,
        m::TextField::Countdown => pb::TextField::Countdown,
        m::TextField::Lines => pb::TextField::Lines,
    }
}

fn text_field_back(f: pb::TextField) -> m::TextField {
    match f {
        pb::TextField::Typed => m::TextField::Typed,
        pb::TextField::Speaker => m::TextField::Speaker,
        pb::TextField::Topic => m::TextField::Topic,
        pb::TextField::Segment => m::TextField::Segment,
        pb::TextField::Initials => m::TextField::Initials,
        pb::TextField::Title => m::TextField::Title,
        pb::TextField::Service => m::TextField::Service,
        pb::TextField::Clock => m::TextField::Clock,
        pb::TextField::Countdown => m::TextField::Countdown,
        pb::TextField::Lines => m::TextField::Lines,
    }
}

fn shape_style_back(s: &pb::ShapeStyle) -> m::ShapeStyle {
    m::ShapeStyle {
        form: FORMS.iter().find(|f| f.1 == s.form()).map_or_else(Default::default, |f| f.0),
        points: s.points, inner: s.inner, radius: s.radius,
        outline: s.outline.as_ref().map(|o| m::Stroke { width: o.width, color: arr(&o.color) }),
        dash: match s.dash() { pb::Dash::Solid => m::Dash::Solid, pb::Dash::Dashed => m::Dash::Dashed, pb::Dash::Dotted => m::Dash::Dotted },
        gradient: s.gradient.as_ref().map(|g| m::Gradient { color: arr(&g.color), angle: g.angle, radial: g.radial }),
        no_fill: s.no_fill, rotation: s.rotation, flip_x: s.flip_x, flip_y: s.flip_y, opacity: s.opacity,
        shadow: s.shadow.as_ref().map(|d| m::Shadow { color: arr(&d.color), offset: arr(&d.offset), blur: d.blur }),
        blur: s.blur,
        group: s.group.clone(),
        hug: s.hug.as_ref().map(|h| m::Hug {
            target: h.target.map(|_| text_field_back(h.target())), padding: arr(&h.padding),
            side: HUG_SIDES.iter().find(|x| x.1 == h.side()).map_or_else(Default::default, |x| x.0),
        }),
    }
}

pub fn element_back(e: &pb::element::Kind) -> m::Element {
    use pb::element::Kind as E;
    match e {
        E::Text(t) => m::Element::Text(m::TextBox {
            name: t.name.clone(),
            rect: arr(&t.rect),
            text: t.text.clone(),
            font: t.font.clone(),
            size: t.size,
            bold: t.bold,
            italic: t.italic,
            color: arr(&t.color),
            all_caps: t.all_caps,
            align: match t.align() {
                pb::Align::Center => m::Align::Center,
                pb::Align::Left => m::Align::Left,
                pb::Align::Right => m::Align::Right,
                pb::Align::Justified => m::Align::Justified,
            },
            valign: match t.valign() {
                pb::VAlign::Middle => m::VAlign::Middle,
                pb::VAlign::Top => m::VAlign::Top,
                pb::VAlign::Bottom => m::VAlign::Bottom,
            },
            scale: match t.scale() {
                pb::TextScale::ShrinkToFit => m::TextScale::ShrinkToFit,
                pb::TextScale::Fixed => m::TextScale::Fixed,
                pb::TextScale::GrowAndShrink => m::TextScale::GrowAndShrink,
            },
            stroke: t.stroke.as_ref().map(|s| m::Stroke { width: s.width, color: arr(&s.color) }),
            shadow: t.shadow.as_ref().map(|s| m::Shadow { color: arr(&s.color), offset: arr(&s.offset), blur: s.blur }),
            group: t.group.clone(),
            field: text_field_back(t.field()),
        }),
        E::Image(i) => m::Element::Image { name: i.name.clone(), rect: arr(&i.rect), path: i.path.clone(), opacity: i.opacity, group: i.group.clone() },
        E::Video(v) => m::Element::Video { name: v.name.clone(), rect: arr(&v.rect), path: v.path.clone(), opacity: v.opacity, looping: v.looping },
        E::Shape(s) => m::Element::Shape {
            name: s.name.clone(), rect: arr(&s.rect), color: arr(&s.color), style: s.style.as_ref().map(shape_style_back),
        },
    }
}

pub(crate) fn action(a: &m::Action) -> pb::action::Kind {
    use pb::action::Kind as A;
    match a {
        m::Action::Media { path, foreground, looping } => A::Media(pb::MediaAction { path: path.clone(), foreground: *foreground, looping: *looping }),
        m::Action::AudienceLook { name } => A::AudienceLook(name.clone()),
        m::Action::StageLayout { screen_id, name } => A::StageLayout(pb::StageLayoutAction { screen_id: screen_id.clone(), name: name.clone() }),
        m::Action::Timer { name } => A::Timer(name.clone()),
        m::Action::Clear { target } => A::Clear(target.clone()),
        m::Action::Prop { name } => A::Prop(name.clone()),
        m::Action::Message { name } => A::Message(name.clone()),
        m::Action::ClearGroup { name } => A::ClearGroup(name.clone()),
        m::Action::SlideDestination { stage_only } => A::StageOnly(*stage_only),
        m::Action::Other { kind } => A::Other(kind.clone()),
    }
}

fn action_back(a: &pb::action::Kind) -> m::Action {
    use pb::action::Kind as A;
    match a {
        A::Media(x) => m::Action::Media { path: if x.foreground { x.path.clone() } else { renew(&x.path) }, foreground: x.foreground, looping: x.looping },
        A::AudienceLook(name) => m::Action::AudienceLook { name: name.clone() },
        A::StageLayout(x) => m::Action::StageLayout { screen_id: x.screen_id.clone(), name: x.name.clone() },
        A::Timer(name) => m::Action::Timer { name: name.clone() },
        A::Clear(target) => m::Action::Clear { target: target.clone() },
        A::Prop(name) => m::Action::Prop { name: name.clone() },
        A::Message(name) => m::Action::Message { name: name.clone() },
        A::ClearGroup(name) => m::Action::ClearGroup { name: name.clone() },
        A::StageOnly(stage_only) => m::Action::SlideDestination { stage_only: *stage_only },
        A::Other(kind) => m::Action::Other { kind: kind.clone() },
    }
}

/// A playlist tree; `revision` gives each node's revision by id.
pub fn playlist(n: &m::PlaylistNode, revision: &dyn Fn(&str) -> u64) -> pb::PlaylistNode {
    pb::PlaylistNode {
        id: n.id.clone(),
        name: n.name.clone(),
        revision: revision(&n.id),
        children: n.children.iter().map(|c| playlist(c, revision)).collect(),
        items: n.items.iter().map(playlist_item).collect(),
    }
}

pub fn playlist_back(n: &pb::PlaylistNode) -> Result<m::PlaylistNode, pb::Error> {
    Ok(m::PlaylistNode {
        id: n.id.clone(),
        name: n.name.clone(),
        children: n.children.iter().map(playlist_back).collect::<Result<_, _>>()?,
        items: n.items.iter().filter_map(|i| i.kind.as_ref()).map(playlist_item_back).collect::<Result<_, _>>()?,
    })
}

pub fn media_playback(p: m::MediaPlayback) -> pb::MediaPlayback {
    pb::MediaPlayback {
        fill: p.fill, start_ms: p.start_ms, end_ms: p.end_ms,
        volume_percent: p.volume_percent, audio_fade_ms: p.audio_fade_ms, image_seconds: p.image_seconds, pause_music: p.pause_music,
        on_end: match p.on_end {
            m::MediaEnd::Hold => pb::MediaEnd::Hold,
            m::MediaEnd::Loop => pb::MediaEnd::Loop,
            m::MediaEnd::Next => pb::MediaEnd::Next,
            m::MediaEnd::Inherit => pb::MediaEnd::Inherit,
        } as i32,
    }
}

pub fn playlist_item(i: &m::PlaylistItem) -> pb::PlaylistItem {
    use pb::playlist_item::Kind as K;
    let kind = match i {
        m::PlaylistItem::Presentation { name, presentation_id, path, arrangement, group_order, background_path, display_preset_id, display_override, slide_range, timing } => K::Presentation(pb::PresentationItem {
            name: name.clone(),
            presentation_id: presentation_id.clone(),
            path: path.clone(),
            arrangement: arrangement.clone(),
            group_order: group_order.clone(),
            background_path: background_path.clone(),
            display_preset_id: display_preset_id.clone(),
            display_override: display_override.as_deref().map(card_display),
            slide_range: slide_range.as_ref().map(slide_range_pb),
            timing: timing.map(|t| pb::CardTiming {
                on_end: match t.on_end {
                    m::MediaEnd::Loop => pb::MediaEnd::Loop,
                    m::MediaEnd::Next => pb::MediaEnd::Next,
                    _ => pb::MediaEnd::Hold,
                } as i32,
                seconds: t.seconds,
            }),
        }),
        m::PlaylistItem::Media { name, path, standalone, playback, display_preset_id, display_override } => K::Media(pb::MediaItem {
            name: name.clone(), path: path.clone(), standalone: *standalone,
            playback: playback.map(media_playback),
            display_preset_id: display_preset_id.clone(),
            display_override: display_override.as_deref().map(card_display),
        }),
        m::PlaylistItem::Header { name } => K::Header(name.clone()),
        m::PlaylistItem::Placeholder { name } => K::Placeholder(name.clone()),
        m::PlaylistItem::Cue { name } => K::Cue(name.clone()),
        m::PlaylistItem::StageNote { text } => K::StageNote(text.clone()),
        m::PlaylistItem::Laptop { name } => K::Laptop(name.clone()),
    };
    pb::PlaylistItem { kind: Some(kind), ..Default::default() }
}

pub fn playback_back(p: &pb::MediaPlayback) -> m::MediaPlayback {
    m::MediaPlayback {
        fill: p.fill, start_ms: p.start_ms, end_ms: p.end_ms,
        volume_percent: p.volume_percent, audio_fade_ms: p.audio_fade_ms, image_seconds: p.image_seconds, pause_music: p.pause_music,
        on_end: match p.on_end() {
            pb::MediaEnd::Hold => m::MediaEnd::Hold,
            pb::MediaEnd::Loop => m::MediaEnd::Loop,
            pb::MediaEnd::Next => m::MediaEnd::Next,
            pb::MediaEnd::Inherit => m::MediaEnd::Inherit,
        },
    }
}

pub fn validate_playback(p: &pb::MediaPlayback, path: &str, standalone: bool) -> Result<(), pb::Error> {
    if !standalone || p.volume_percent.is_some_and(|v| v > 150)
        || p.audio_fade_ms.is_some_and(|v| v > 5_000)
        || p.end_ms.is_some_and(|end| end <= p.start_ms)
        || pb::MediaEnd::try_from(p.on_end).is_err()
        || m::is_video(path) && p.image_seconds.is_some()
        || !m::is_video(path) && (p.start_ms != 0 || p.end_ms.is_some()
            || p.on_end() == pb::MediaEnd::Loop
            || (p.on_end() == pb::MediaEnd::Next) != p.image_seconds.is_some()
            || p.image_seconds.is_some_and(|v| !(1..=86400).contains(&v))
            || p.volume_percent.is_some() || p.audio_fade_ms.is_some())
    {
        return Err(crate::library::error(pb::ErrorCode::BadRequest, "Invalid media playback settings."));
    }
    Ok(())
}

pub fn playlist_item_back(k: &pb::playlist_item::Kind) -> Result<m::PlaylistItem, pb::Error> {
    use pb::playlist_item::Kind as K;
    Ok(match k {
        K::Presentation(p) => m::PlaylistItem::Presentation {
            name: p.name.clone(),
            presentation_id: p.presentation_id.clone(),
            path: p.path.clone(),
            arrangement: p.arrangement.clone(),
            group_order: p.group_order.clone(),
            background_path: p.background_path.as_deref().map(renew),
            display_preset_id: p.display_preset_id.clone(),
            display_override: p.display_override.as_ref().map(card_display_back).transpose()?,
            timing: p.timing.as_ref().map(|t| {
                let on_end = match pb::MediaEnd::try_from(t.on_end) {
                    Ok(pb::MediaEnd::Hold) if t.seconds == 0 => m::MediaEnd::Hold,
                    Ok(pb::MediaEnd::Loop) if (1..=86400).contains(&t.seconds) => m::MediaEnd::Loop,
                    Ok(pb::MediaEnd::Next) if (1..=86400).contains(&t.seconds) => m::MediaEnd::Next,
                    _ => return Err(crate::library::error(pb::ErrorCode::BadRequest, "Invalid slide timing.")),
                };
                Ok(m::CardTiming { on_end, seconds: t.seconds })
            }).transpose()?,
            slide_range: p.slide_range.as_ref().and_then(|range| {
                let first_slide_id = range.first_slide_id.clone().filter(|id| !id.is_empty());
                let last_slide_id = range.last_slide_id.clone().filter(|id| !id.is_empty());
                (first_slide_id.is_some() || last_slide_id.is_some() || !range.verses.is_empty() || !range.slide_order.is_empty()).then(|| m::SlideRange {
                    first_slide_id, last_slide_id, slide_order: range.slide_order.clone(),
                    verses: range.verses.iter().map(|v| m::VerseBreaks {
                        first_slide_id: v.first_slide_id.clone(), source_slides: v.source_slides, after_characters: v.after_characters.clone(),
                    }).collect(),
                })
            }),
        },
        K::Media(x) => m::PlaylistItem::Media {
            name: x.name.clone(), path: x.path.clone(), standalone: x.standalone,
            display_preset_id: x.display_preset_id.clone(),
            display_override: x.display_override.as_ref().map(card_display_back).transpose()?,
            playback: x.playback.as_ref().map(|p| {
                validate_playback(p, &x.path, x.standalone)?;
                Ok(playback_back(p))
            }).transpose()?,
        },
        K::Header(name) => m::PlaylistItem::Header { name: name.clone() },
        K::Placeholder(name) => m::PlaylistItem::Placeholder { name: name.clone() },
        K::Cue(name) => m::PlaylistItem::Cue { name: name.clone() },
        K::StageNote(text) => m::PlaylistItem::StageNote { text: text.clone() },
        K::Laptop(name) => m::PlaylistItem::Laptop { name: name.clone() },
    })
}

pub fn slide_range_pb(range: &m::SlideRange) -> pb::SlideRange {
    pb::SlideRange {
        first_slide_id: range.first_slide_id.clone(), last_slide_id: range.last_slide_id.clone(),
        slide_order: range.slide_order.clone(),
        verses: range.verses.iter().map(|v| pb::VerseBreaks {
            first_slide_id: v.first_slide_id.clone(), source_slides: v.source_slides, after_characters: v.after_characters.clone(),
        }).collect(),
    }
}

fn card_display(d: &m::CardDisplay) -> pb::DisplayPreset {
    pb::DisplayPreset {
        name: String::new(),
        look: Some(card_look(&d.look)),
        stage: d.stage.as_ref().map(|stage| stage_layout(stage, &stage.name)),
        own: d.own_backgrounds.clone().map(|backgrounds| pb::CardOwn { backgrounds }),
    }
}

fn card_display_back(d: &pb::DisplayPreset) -> Result<Box<m::CardDisplay>, pb::Error> {
    let invalid = || crate::library::error(pb::ErrorCode::BadRequest, "Invalid card layout.");
    let look = d.look.as_ref().ok_or_else(invalid)?;
    if look.screens.len() > 128 || look.screens.iter().any(|s| s.screen_id.is_empty()) {
        return Err(invalid());
    }
    validate_slide_motions(look)?;
    for s in &look.screens {
        if let Some(design) = &s.design {
            validate_screen_design(design)?;
        }
    }
    if let Some(stage) = d.stage.as_ref() { validate_stage(stage)?; }
    Ok(Box::new(m::CardDisplay {
        look: card_look_back(look), stage: d.stage.as_ref().map(|s| {
            let mut stage = stage_layout_back(s);
            stage.name = format!("card-stage:{}", look.id);
            stage
        }),
        own_backgrounds: d.own.as_ref().map(|own| own.backgrounds.clone()),
    }))
}

pub fn text_motion(m: &m::TextMotion) -> pb::TextMotion {
    pb::TextMotion {
        entrance: pb::Entrance::from(m.entrance) as i32, duration_ms: m.duration_ms,
        direction: pb::RevealDirection::from(m.direction) as i32,
        after: pb::AfterMotion::from(m.after) as i32, amount: pb::MotionAmount::from(m.amount) as i32,
        adaptive: m.adaptive, around_opacity: m.around_opacity,
    }
}

fn text_motion_back(m: &pb::TextMotion) -> m::TextMotion {
    m::TextMotion {
        entrance: m.entrance().into(), duration_ms: m.duration_ms, direction: m.direction().into(),
        after: m.after().into(), amount: m.amount().into(), adaptive: m.adaptive,
        around_opacity: m.around_opacity,
    }
}

pub fn screen_design(d: &m::ScreenDesign) -> pb::ScreenDesign {
    pb::ScreenDesign {
        motion: d.motion.as_ref().map(text_motion),
        safe_margins: d.safe_margins.map(Vec::from).unwrap_or_default(),
        minimum_text_percent: d.minimum_text_percent.unwrap_or(0),
        lyric_main: d.lyric_main.as_ref().map(lyric_style),
        lyric_translation: d.lyric_translation.as_ref().map(lyric_style),
        translation_above: d.translation_above,
        layers: layer_settings(&d.layers),
        picture_layers: layer_settings(&d.picture_layers),
        picture_overlay: d.picture_overlay.as_deref().map(slide),
        hide_segment_logo: d.hide_segment_logo,
        picture_fill: d.picture_fill,
        hide_segment_countdown: d.hide_segment_countdown,
        picture_rect: d.picture_rect.map(Vec::from).unwrap_or_default(),
        background_color: d.background_color.map(Vec::from).unwrap_or_default(),
        background_path: d.background_path.clone().unwrap_or_default(),
        text_backdrop: d.text_backdrop.map(|t| match t {
            m::TextBackdrop::Soften => pb::TextBackdrop::Soften as i32,
            m::TextBackdrop::Slide => pb::TextBackdrop::Slide as i32,
        }),
    }
}

/// Picture overlays are static. The clip, its timing and its audio always
/// belong to the card itself, never to a display preset.
fn valid_artwork(e: &pb::Element) -> bool {
    use pb::element::Kind;
    let color = |c: &[f32]| c.len() == 4 && c.iter().all(|v| (0.0..=1.0).contains(v));
    let rect = match e.kind.as_ref() {
        Some(Kind::Shape(s)) if color(&s.color) => &s.rect,
        Some(Kind::Image(i)) if !i.path.is_empty() && i.path.len() <= 32768 && !i.path.contains('\0')
            && (0.0..=1.0).contains(&i.opacity) => &i.rect,
        Some(Kind::Text(t)) if color(&t.color) && t.text.len() <= 65536 && (1.0..=4096.0).contains(&t.size)
            && t.stroke.as_ref().is_none_or(|s| (0.0..=256.0).contains(&s.width) && color(&s.color))
            && t.shadow.as_ref().is_none_or(|s| (0.0..=256.0).contains(&s.blur) && color(&s.color)
                && s.offset.len() == 2 && s.offset.iter().all(|v| v.abs() <= 4096.)) => &t.rect,
        _ => return false,
    };
    matches!(&rect[..], [_, _, w, h] if *w > 0. && *h > 0.) && rect.iter().all(|n| n.abs() <= 131072.)
}

fn valid_motion(m: &pb::TextMotion) -> bool {
    matches!(m.duration_ms, 0 | 100..=10000) && m.around_opacity.is_none_or(|v| v <= 100)
        && pb::Entrance::try_from(m.entrance).is_ok()
        && pb::RevealDirection::try_from(m.direction).is_ok()
        && pb::AfterMotion::try_from(m.after).is_ok()
        && pb::MotionAmount::try_from(m.amount).is_ok()
}

/// A background as clients before 1.84 name it, by today's name. Files keep their path.
pub fn renew(path: &str) -> String {
    background::current(path).unwrap_or_else(|| path.to_owned())
}

/// Names a background made of layers, the church's or a ready one, or a camera of the settings.
pub fn made(path: &str) -> bool {
    path.strip_prefix(background::PATH).or_else(|| path.strip_prefix(engine::model::CAMERA)).is_some_and(|id| !id.is_empty() && id.len() <= 80
        && id.bytes().all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || b == b'-'))
}

pub fn validate_slide_motions(look: &pb::LookInfo) -> Result<(), pb::Error> {
    let mut keys = std::collections::HashSet::new();
    let mut directions = std::collections::HashSet::new();
    if look.directions.len() > 4096 || look.directions.iter().any(|d| {
        d.screen_id.len() > 512 || d.slide_id.len() > 512 || d.phrase.len() > 512
            || d.slide_id.is_empty() && (d.occurrence != 0 || !d.phrase.is_empty())
            || d.profile > 11 || d.accent.is_some_and(|a| a > 6) || d.continuity.is_some_and(|c| c > 6)
            || !matches!(d.scene.as_str(), "" | "off") && !made(&renew(&d.scene))
            || !directions.insert((&d.slide_id, &d.screen_id, d.occurrence))
            || d.motion.as_ref().is_some_and(|m| d.occurrence == 0 || !valid_motion(m) || m.entrance() == pb::Entrance::None)
    }) {
        return Err(crate::library::error(pb::ErrorCode::BadRequest, "Invalid song direction."));
    }
    if look.slide_motions.len() > 4096 || look.slide_motions.iter().any(|entry| {
        entry.slide_id.trim().is_empty() || entry.slide_id.len() > 512 || entry.screen_id.len() > 512
            || !keys.insert((&entry.slide_id, &entry.screen_id))
            || entry.motion.as_ref().is_none_or(|m| !valid_motion(m) || m.entrance() == pb::Entrance::None)
    }) {
        return Err(crate::library::error(pb::ErrorCode::BadRequest, "Invalid slide animation."));
    }
    Ok(())
}

pub fn validate_screen_design(d: &pb::ScreenDesign) -> Result<(), pb::Error> {
    let invalid = || crate::library::error(pb::ErrorCode::BadRequest, "Invalid output layout.");
    if d.motion.as_ref().is_some_and(|m| !valid_motion(m)) { return Err(invalid()); }
    if d.minimum_text_percent > 100 || !d.safe_margins.is_empty()
        && (d.safe_margins.len() != 4 || d.safe_margins.iter().any(|v| !(0.0..=0.45).contains(v))) {
        return Err(invalid());
    }
    for style in d.lyric_main.iter().chain(&d.lyric_translation) {
        if style.font.trim().is_empty() || style.font.len() > 256 || !(6.0..=800.0).contains(&style.size)
            || style.color.len() != 4 || style.color.iter().any(|v| !(0.0..=1.0).contains(v)) {
            return Err(invalid());
        }
    }
    let artwork = d.picture_overlay.as_ref();
    if !valid_layers(d.layers.as_ref(), 4096)
        || !valid_layers(d.picture_layers.as_ref(), 1 + artwork.map_or(0, |art| art.elements.len()))
        || artwork.is_some_and(|art| {
            art.elements.len() > 256 || art.size.len() != 2 || art.size.iter().any(|v| !(1.0..=32768.0).contains(v))
                || !art.background.is_empty() || !art.actions.is_empty() || art.transition.is_some()
                || art.completion.is_some() || art.source_text.is_some() || !art.notes.is_empty()
                || !art.elements.iter().all(valid_artwork)
        }) { return Err(invalid()); }
    if !d.picture_rect.is_empty() {
        if d.picture_fill.is_some() { return Err(invalid()); }
        let [x, y, w, h] = d.picture_rect[..] else { return Err(invalid()); };
        if ![x, y, w, h].iter().all(|v| v.is_finite() && v.abs() <= 128.)
            || w <= 0. || h <= 0. || x >= 1. || y >= 1. || x + w <= 0. || y + h <= 0. {
            return Err(invalid());
        }
    }
    if !d.background_color.is_empty() && (!d.background_path.is_empty() || d.background_color.len() != 4
        || d.background_color.iter().any(|v| !(0.0..=1.0).contains(v)))
        || d.background_path.len() > 32768 || d.background_path.contains('\0')
        || d.text_backdrop.is_some_and(|v| pb::TextBackdrop::try_from(v).is_err()) {
        return Err(invalid());
    }
    Ok(())
}

pub fn screen_design_back(d: &pb::ScreenDesign) -> Option<m::ScreenDesign> {
    let design = m::ScreenDesign {
        motion: d.motion.as_ref().map(text_motion_back),
        safe_margins: d.safe_margins.as_slice().try_into().ok(),
        minimum_text_percent: (d.minimum_text_percent > 0).then_some(d.minimum_text_percent),
        lyric_main: d.lyric_main.as_ref().map(lyric_style_back),
        lyric_translation: d.lyric_translation.as_ref().map(lyric_style_back),
        translation_above: d.translation_above,
        layers: layer_settings_back(d.layers.as_ref()),
        picture_layers: layer_settings_back(d.picture_layers.as_ref()),
        picture_overlay: d.picture_overlay.as_ref().map(|s| Box::new(slide_back(s))),
        hide_segment_logo: d.hide_segment_logo,
        picture_fill: d.picture_fill,
        hide_segment_countdown: d.hide_segment_countdown,
        picture_rect: d.picture_rect.as_slice().try_into().ok(),
        background_color: rgba(&d.background_color),
        background_path: (!d.background_path.is_empty()).then(|| renew(&d.background_path)),
        text_backdrop: d.text_backdrop.map(|v| if v == pb::TextBackdrop::Soften as i32 {
            m::TextBackdrop::Soften
        } else { m::TextBackdrop::Slide }),
    };
    (design != m::ScreenDesign::default()).then_some(design)
}


// Keep the editor, the card stored in a rundown and the shared preset on the same wire format.
macro_rules! look_enum {
    ($name:ident: $($v:ident),+) => {
        impl From<m::$name> for pb::$name {
            fn from(v: m::$name) -> Self {
                match v { $(m::$name::$v => Self::$v,)+ }
            }
        }
        impl From<pb::$name> for m::$name {
            fn from(v: pb::$name) -> Self {
                match v { $(pb::$name::$v => Self::$v,)+ }
            }
        }
    };
}
look_enum!(Entrance: None, Fade, Rise, Lines, Words, Characters, Off,
    FocusCharacters, FocusWords, PopWords, WaveCharacters, SlideLines, ZoomLines,
    LightSweep, UnveilLines, CurtainLines, GatherLines, CascadeLetters,
    SwingWords, BounceWords, FoldWords, ScatterLetters, ElasticLines, Carousel);
look_enum!(RevealDirection: Start, Center, End);
look_enum!(AfterMotion: None, Grow, Shrink, Up, Down);
look_enum!(MotionAmount: Subtle, Standard, Dramatic);

pub fn read_animation(l: &pb::LookInfo, look: &mut m::Look) {
    look.entrance = l.entrance().into();
    look.entrance_duration_ms = (l.entrance_duration_ms != 0).then(|| l.entrance_duration_ms.clamp(100, 10000));
    look.reveal_direction = l.reveal_direction().into();
    look.after_motion = l.after_motion().into();
    look.motion_amount = l.motion_amount().into();
    look.around_opacity = l.around_opacity.map(|v| v.min(100));
    look.lyric_default = l.lyric_default;
    look.directions = l.directions.iter().map(|d| m::SongDirection {
        screen_id: d.screen_id.clone(), slide_id: d.slide_id.clone(), occurrence: d.occurrence,
        profile: d.profile, scene: renew(&d.scene), phrase: d.phrase.clone(), accent: d.accent,
        continuity: d.continuity, motion: d.motion.as_ref().map(text_motion_back),
    }).collect();
    if let Some(dissolve) = l.poster_dissolve { look.poster_dissolve = dissolve; }
}

pub fn card_look(l: &m::Look) -> pb::LookInfo {
    pb::LookInfo {
        id: l.id.clone(), name: l.name.clone(),
        text_backdrop: match l.text_backdrop { m::TextBackdrop::Soften => pb::TextBackdrop::Soften, _ => pb::TextBackdrop::Slide } as i32,
        entrance: pb::Entrance::from(l.entrance) as i32,
        entrance_duration_ms: l.entrance_duration_ms.unwrap_or_default(),
        reveal_direction: pb::RevealDirection::from(l.reveal_direction) as i32,
        after_motion: pb::AfterMotion::from(l.after_motion) as i32,
        motion_amount: pb::MotionAmount::from(l.motion_amount) as i32,
        around_opacity: l.around_opacity,
        lyric_default: l.lyric_default,
        directions: l.directions.iter().map(|d| pb::SongDirection {
            screen_id: d.screen_id.clone(), slide_id: d.slide_id.clone(), occurrence: d.occurrence,
            profile: d.profile, scene: d.scene.clone(), phrase: d.phrase.clone(), accent: d.accent,
            continuity: d.continuity, motion: d.motion.as_ref().map(text_motion),
        }).collect(),
        slide_motions: l.slide_motions.iter().map(|entry| pb::SlideMotion {
            slide_id: entry.slide_id.clone(), screen_id: entry.screen_id.clone(),
            motion: Some(text_motion(&entry.motion)),
        }).collect(),
        poster_dissolve: Some(l.poster_dissolve),
        background: l.background.clone().unwrap_or_default(),
        screens: l.screens.iter().map(|row| pb::ScreenLookInfo {
            screen_id: row.screen_id.clone(), foreground: row.foreground, background: row.background,
            props: row.props, messages: row.messages, announcements: row.announcements, live_video: row.live_video,
            design: row.design.as_ref().map(screen_design),
            themed: row.template.is_some(), template: row.template.as_ref().map(slide),
            band: Some(band(row.band)),
        }).collect(),
        ..Default::default()
    }
}

pub fn card_look_back(l: &pb::LookInfo) -> m::Look {
    let mut look = m::Look::default();
    read_animation(l, &mut look);
    m::Look {
        slide_motions: l.slide_motions.iter().filter_map(|entry| Some(m::SlideMotion {
            slide_id: entry.slide_id.clone(), screen_id: entry.screen_id.clone(),
            motion: text_motion_back(entry.motion.as_ref()?),
        })).collect(),
        id: l.id.clone(), name: String::new(),
        text_backdrop: match l.text_backdrop() { pb::TextBackdrop::Soften => m::TextBackdrop::Soften, _ => m::TextBackdrop::Slide },
        background: (!l.background.is_empty()).then(|| renew(&l.background)),
        screens: l.screens.iter().map(|row| m::ScreenLook {
            screen_id: row.screen_id.clone(), foreground: row.foreground, background: row.background,
            props: row.props, messages: row.messages, announcements: row.announcements, live_video: row.live_video,
            design: row.design.as_ref().and_then(screen_design_back),
            template: row.template.as_ref().map(slide_back),
            band: row.band.as_ref().map_or(m::Band::None, band_back),
            ..Default::default()
        }).collect(),
        ..look
    }
}

fn layer_settings(layers: &m::LayerSettings) -> Option<pb::LayerSettings> {
    (!layers.is_empty()).then(|| pb::LayerSettings { hidden: layers.hidden.clone(), locked: layers.locked.clone() })
}

fn layer_settings_back(layers: Option<&pb::LayerSettings>) -> m::LayerSettings {
    layers.map(|l| m::LayerSettings { hidden: l.hidden.clone(), locked: l.locked.clone() }).unwrap_or_default()
}

fn valid_layers(layers: Option<&pb::LayerSettings>, count: usize) -> bool {
    layers.is_none_or(|s| [&s.hidden, &s.locked].into_iter().all(|indices|
        indices.len() <= count && indices.iter().all(|&i| (i as usize) < count)))
}

/// Validate every output, including variants on screens currently disconnected.
pub fn validate_stage(layout: &pb::StageLayoutInfo) -> Result<(), pb::Error> {
    let invalid = || crate::library::error(pb::ErrorCode::BadRequest, "Invalid stage layout.");
    let valid = |elements: &[pb::StageElementInfo], bg: &[f32], layers: Option<&pb::LayerSettings>| {
        elements.len() <= 256 && valid_layers(layers, elements.len())
            && (bg.is_empty() || bg.len() == 4 && bg.iter().all(|v| (0.0..=1.0).contains(v)))
            && elements.iter().all(|e| matches!(&e.rect[..], [_, _, w, h] if *w > 0. && *h > 0.)
                && e.rect.iter().all(|n| n.abs() <= 131072.))
    };
    if layout.size.len() != 2 || layout.size.iter().any(|n| !(1.0..=131072.0).contains(n))
        || layout.screens.len() > 128 || !valid(&layout.elements, &layout.background, layout.layers.as_ref()) {
        return Err(invalid());
    }
    let mut seen = std::collections::HashSet::new();
    for variant in &layout.screens {
        if variant.screen_id.is_empty() || !seen.insert(&variant.screen_id)
            || !valid(&variant.elements, &variant.background, variant.layers.as_ref()) {
            return Err(invalid());
        }
    }
    Ok(())
}


/// A stage layout for Screens' editor, with `name` (its name now).
pub fn stage_layout(l: &m::StageLayout, name: &str) -> pb::StageLayoutInfo {
    pb::StageLayoutInfo {
        id: l.id.clone(),
        name: name.to_owned(),
        size: l.size.to_vec(),
        background: l.background.map(|c| c.to_vec()).unwrap_or_default(),
        layers: layer_settings(&l.layers),
        elements: stage_elements(&l.elements),
        speaker_monitor: l.speaker_monitor,
        screens: l.screens.iter().map(|s| pb::StageVariant {
            screen_id: s.screen_id.clone(), speaker_monitor: s.speaker_monitor,
            elements: stage_elements(&s.elements),
            background: s.background.map(Vec::from).unwrap_or_default(),
            layers: layer_settings(&s.layers),
        }).collect(),
    }
}

fn stage_elements(elements: &[m::StageElement]) -> Vec<pb::StageElementInfo> {
    use pb::stage_link::Kind as K;
    elements.iter().map(|e| pb::StageElementInfo {
                rect: e.rect.to_vec(),
                element: e.element.as_ref().map(|x| pb::Element { kind: Some(element(x)) }),
                link: Some(pb::StageLink {
                    kind: Some(match &e.link {
                        m::StageLink::None => K::None(pb::Empty {}),
                        m::StageLink::SlideText { next, notes } => K::SlideText(pb::SlideTextLink { next: *next, notes: *notes }),
                        m::StageLink::SlideImage { next } => K::SlideImage(*next),
                        m::StageLink::Timer { name } => K::Timer(name.clone()),
                        m::StageLink::Clock => K::Clock(pb::Empty {}),
                        m::StageLink::Message => K::Message(pb::Empty {}),
                        m::StageLink::OutputScreen { screen_id } => K::OutputScreen(screen_id.clone()),
                        m::StageLink::Section { next } => K::Section(*next),
                        m::StageLink::Title => K::Title(pb::Empty {}),
                        m::StageLink::NextTitle => K::NextTitle(pb::Empty {}),
                        m::StageLink::Countdown => K::Countdown(pb::Empty {}),
                        m::StageLink::VideoRemaining => K::VideoRemaining(pb::Empty {}),
                        m::StageLink::Other { name } => K::Other(name.clone()),
                    }),
                }),
            })
            .collect()
}

/// The model's stage layout from the editor's (its name is the caller's to keep).
pub fn stage_layout_back(l: &pb::StageLayoutInfo) -> m::StageLayout {
    m::StageLayout {
        id: l.id.clone(),
        name: l.name.clone(),
        size: arr(&l.size),
        background: rgba(&l.background),
        layers: layer_settings_back(l.layers.as_ref()),
        elements: stage_elements_back(&l.elements),
        speaker_monitor: l.speaker_monitor,
        screens: l.screens.iter().map(|s| m::StageVariant {
            screen_id: s.screen_id.clone(), speaker_monitor: s.speaker_monitor,
            elements: stage_elements_back(&s.elements),
            background: rgba(&s.background),
            layers: layer_settings_back(s.layers.as_ref()),
        }).collect(),
    }
}

fn stage_elements_back(elements: &[pb::StageElementInfo]) -> Vec<m::StageElement> {
    use pb::stage_link::Kind as K;
    elements.iter().map(|e| m::StageElement {
                rect: arr(&e.rect),
                element: e.element.as_ref().and_then(|x| x.kind.as_ref()).map(element_back),
                link: match e.link.as_ref().and_then(|k| k.kind.as_ref()) {
                    None | Some(K::None(_)) => m::StageLink::None,
                    Some(K::SlideText(t)) => m::StageLink::SlideText { next: t.next, notes: t.notes },
                    Some(K::SlideImage(next)) => m::StageLink::SlideImage { next: *next },
                    Some(K::Timer(name)) => m::StageLink::Timer { name: name.clone() },
                    Some(K::Clock(_)) => m::StageLink::Clock,
                    Some(K::Message(_)) => m::StageLink::Message,
                    Some(K::OutputScreen(id)) => m::StageLink::OutputScreen { screen_id: id.clone() },
                    Some(K::Section(next)) => m::StageLink::Section { next: *next },
                    Some(K::Title(_)) => m::StageLink::Title,
                    Some(K::NextTitle(_)) => m::StageLink::NextTitle,
                    Some(K::Countdown(_)) => m::StageLink::Countdown,
                    Some(K::VideoRemaining(_)) => m::StageLink::VideoRemaining,
                    Some(K::Other(name)) => m::StageLink::Other { name: name.clone() },
                },
            })
            .collect()
}

/// A look's band for the editor and back.
pub fn band(b: m::Band) -> pb::Band {
    match b {
        m::Band::None => pb::Band { kind: pb::BandKind::None as i32, ..Default::default() },
        m::Band::Soft { color } => pb::Band { kind: pb::BandKind::Soft as i32, color: color.map(|c| c.to_vec()).unwrap_or_default(), ..Default::default() },
        m::Band::Solid { color, radius, padding } => boxed(pb::BandKind::Solid, color, radius, padding),
        m::Band::Glass { color, radius, padding } => boxed(pb::BandKind::Glass, color, radius, padding),
        m::Band::Ribbon { color, radius, padding } => boxed(pb::BandKind::Ribbon, color, radius, padding),
    }
}

fn boxed(kind: pb::BandKind, color: [f32; 4], radius: f32, padding: Option<[f32; 2]>) -> pb::Band {
    pb::Band { kind: kind as i32, color: color.to_vec(), radius, padding: padding.map(|p| p.to_vec()).unwrap_or_default() }
}

pub fn band_back(b: &pb::Band) -> m::Band {
    let radius = b.radius.max(0.0);
    let padding = (b.padding.len() == 2).then(|| [b.padding[0].max(0.0), b.padding[1].max(0.0)]);
    match b.kind() {
        pb::BandKind::None => m::Band::None,
        pb::BandKind::Soft => m::Band::Soft { color: rgba(&b.color) },
        pb::BandKind::Solid => m::Band::Solid { color: rgba(&b.color).unwrap_or([0.0, 0.0, 0.0, 0.85]), radius, padding },
        // the prototype's glass: rgba(16, 19, 28, 0.5) over the blur
        pb::BandKind::Glass => m::Band::Glass { color: rgba(&b.color).unwrap_or([0.063, 0.075, 0.11, 0.5]), radius, padding },
        pb::BandKind::Ribbon => m::Band::Ribbon { color: rgba(&b.color).unwrap_or([0.0, 0.0, 0.0, 0.85]), radius, padding },
    }
}

pub fn summary(p: &m::Presentation, revision: u64) -> pb::PresentationSummary {
    pb::PresentationSummary {
        id: p.id.clone(),
        name: p.name.clone(),
        library: p.library.clone(),
        revision,
        slides: p.groups.iter().map(|g| g.slides.len() as u32).sum(),
        lyrics_unchecked: p.lyrics_unchecked,
    }
}

#[cfg(test)]
mod tests {
    use engine::model as m;

    #[test]
    fn text_entrances_survive_card_and_preset_round_trips() {
        use m::Entrance::*;
        for (id, entrance) in [None, Fade, Rise, Lines, Words, Characters, Off,
            FocusCharacters, FocusWords, PopWords, WaveCharacters, SlideLines, ZoomLines,
    LightSweep, UnveilLines, CurtainLines, GatherLines, CascadeLetters,
    SwingWords, BounceWords, FoldWords, ScatterLetters, ElasticLines, Carousel].into_iter().enumerate() {
            let look = m::Look {
                entrance, entrance_duration_ms: Some(2240), reveal_direction: m::RevealDirection::Center,
                after_motion: m::AfterMotion::Shrink, motion_amount: m::MotionAmount::Standard, around_opacity: Some(0), lyric_default: true, poster_dissolve: true,
                screens: vec![m::ScreenLook { screen_id: "bc".into(), design: Some(m::ScreenDesign {
                    motion: Some(m::TextMotion { entrance, duration_ms: 1440, adaptive: true,
                        direction: m::RevealDirection::End, after: m::AfterMotion::Up,
                        amount: m::MotionAmount::Standard, around_opacity: Some(20) }), ..Default::default()
                }), ..Default::default() }],
                ..Default::default()
            };
            let wire = super::card_look(&look);
            assert_eq!(wire.entrance, id as i32);
            assert_eq!(super::card_look_back(&wire), look);
        }
    }

    #[test]
    fn song_corrections_round_trip_and_reject_untrusted_values() {
        use super::pb::*;
        let change = SongDirection { screen_id: "led".into(), slide_id: "chorus".into(), occurrence: 2,
            profile: 3, scene: "latar:laut-tenang".into(), phrase: "Sungguh baik".into(), accent: Some(2), continuity: Some(0),
            motion: Some(TextMotion { entrance: Entrance::Words as i32, ..Default::default() }) };
        let mut input = LookInfo { directions: vec![change.clone()], ..Default::default() };
        super::validate_slide_motions(&input).unwrap();
        assert_eq!(super::card_look(&super::card_look_back(&input)).directions, input.directions);
        input.directions.push(change);
        assert!(super::validate_slide_motions(&input).is_err());
        input.directions[1].occurrence = 3;
        // A client from before the maker still names the old picture. It gets the one that replaced it.
        for (scene, now) in [("art:cross", "latar:jumat-agung-salib-di-tirai"), ("latar:golgota-senja-merah", "latar:jumat-agung-hujan-di-golgota"),
            ("latar:laut-tenang", "latar:laut-tenang"), ("latar:our-own-1", "latar:our-own-1")] {
            input.directions[1].scene = scene.into();
            super::validate_slide_motions(&input).unwrap();
            assert_eq!(super::card_look(&super::card_look_back(&input)).directions[1].scene, now);
        }
        input.directions[1].scene = "latar:../path".into();
        assert!(super::validate_slide_motions(&input).is_err());
        input.directions[1].scene = "art:../path".into();
        assert!(super::validate_slide_motions(&input).is_err());
        input.directions[1].scene.clear();
        input.directions[1].accent = Some(7);
        assert!(super::validate_slide_motions(&input).is_err());
    }

    #[test]
    fn slide_motion_is_per_screen_and_rejects_duplicates_or_invalid_timing() {
        use super::pb;
        let mut wire = pb::LookInfo::default();
        let entry = pb::SlideMotion {
            slide_id: "chorus".into(), screen_id: "stage".into(),
            motion: Some(pb::TextMotion { entrance: pb::Entrance::PopWords as i32, ..Default::default() }),
        };
        wire.slide_motions.push(entry.clone());
        super::validate_slide_motions(&wire).unwrap();
        assert_eq!(super::card_look(&super::card_look_back(&wire)).slide_motions, wire.slide_motions);
        wire.slide_motions.push(entry);
        assert!(super::validate_slide_motions(&wire).is_err());
        wire.slide_motions[1].screen_id.clear();
        super::validate_slide_motions(&wire).unwrap();
        wire.slide_motions[1].motion.as_mut().unwrap().duration_ms = 10;
        assert!(super::validate_slide_motions(&wire).is_err());
    }

    #[test]
    fn screen_readability_is_optional_and_bounded() {
        let mut design = crate::pb::ScreenDesign::default();
        assert!(super::screen_design_back(&design).is_none());
        design.safe_margins = vec![0.01, 0., 0.1, 0.38];
        design.minimum_text_percent = 92;
        super::validate_screen_design(&design).unwrap();
        assert_eq!(super::screen_design(&super::screen_design_back(&design).unwrap()), design);
        design.minimum_text_percent = 101;
        assert!(super::validate_screen_design(&design).is_err());
        design.minimum_text_percent = 0;
        for bad in [vec![0.05; 3], vec![f32::NAN; 4], vec![0.46; 4], vec![-0.1; 4]] {
            design.safe_margins = bad;
            assert!(super::validate_screen_design(&design).is_err());
        }
    }

    #[test]
    fn picture_artwork_is_separate_from_text_and_cannot_change_playback() {
        use crate::pb;
        let mut design = pb::ScreenDesign {
            picture_fill: Some(false),
            picture_overlay: Some(pb::Slide {
                id: "poster".into(), size: vec![1920.,1080.], enabled:true,
                elements: vec![pb::Element {kind: Some(pb::element::Kind::Image(pb::Image {
                    path:"logo.png".into(), rect:vec![1600., 70., 132., 132.], opacity:0.65, ..Default::default()
                }))}], ..Default::default()
            }),
            picture_layers: Some(pb::LayerSettings {locked: vec![0], hidden: vec![1]}),
            hide_segment_countdown: true,
            ..Default::default()
        };
        super::validate_screen_design(&design).unwrap();
        let model = super::screen_design_back(&design).unwrap();
        assert_eq!(super::screen_design(&model),design);
        design.picture_rect = vec![0.,0.,1.,1.];
        assert!(super::validate_screen_design(&design).is_err());
        design.picture_rect.clear();
        design.picture_layers.as_mut().unwrap().hidden = vec![2];
        assert!(super::validate_screen_design(&design).is_err());
        design.picture_layers = None;
        design.picture_overlay.as_mut().unwrap().elements[0].kind = Some(pb::element::Kind::Video(pb::Video::default()));
        assert!(super::validate_screen_design(&design).is_err());
    }

    #[test]
    fn media_settings_round_trip_and_reject_invalid_cues() {
        use crate::pb::{self, playlist_item::Kind};
        let mut media = pb::MediaItem { standalone: true, path: "clip.MP4".into(), ..Default::default() };
        let round_trip = |m: &pb::MediaItem| {
            super::playlist_item_back(&Kind::Media(m.clone())).map(|item| super::playlist_item(&item).kind.unwrap())
        };
        assert_eq!(round_trip(&media).unwrap(), Kind::Media(media.clone()));
        let good = pb::MediaPlayback {
            fill: true, start_ms: 250, end_ms: Some(5000), volume_percent: Some(0),
            audio_fade_ms: Some(350), on_end: pb::MediaEnd::Next as i32, image_seconds: None, pause_music: None,
        };
        media.playback = Some(good);
        assert_eq!(round_trip(&media).unwrap(), Kind::Media(media.clone()));
        for bad in [
            pb::MediaPlayback { end_ms: Some(250), ..good },
            pb::MediaPlayback { on_end: 99, ..good },
            pb::MediaPlayback { volume_percent: Some(151), ..good },
            pb::MediaPlayback { audio_fade_ms: Some(5001), ..good },
        ] {
            media.playback = Some(bad);
            assert!(round_trip(&media).is_err());
        }
        media.playback = Some(good);
        media.path = "poster.png".into();
        assert!(round_trip(&media).is_err());
        media.playback = Some(pb::MediaPlayback { fill: true, ..Default::default() });
        assert!(round_trip(&media).is_ok());
    }

    #[test]
    fn kept_text_survives_the_api() {
        let kept = m::SourceText { paragraphs: vec!["Rancangan damai".into(), "Firman-Nya".into()], clicks: vec![0, 1] };
        let picture = m::Slide { source_text: Some(kept.clone()), ..Default::default() };
        assert_eq!(super::slide_back(&super::slide(&picture)).source_text, Some(kept));
        assert_eq!(super::slide_back(&super::slide(&m::Slide::default())).source_text, None, "unset stays unset");
    }

    #[test]
    fn powerpoint_effects_survive_a_slide_round_trip() {
        let slide = m::Slide { pptx_alpha: true, pptx_audio: vec!["voice.wav".into()],
            pptx_track: vec![[0., 0., 0.2, 0.1], [0.5, 0.2, 0.2, 0.1]],
            pptx_phases: vec![m::PptxPhase {
            delay_ms: 250, bounds: Some([0.05, 0.2, 0.2, 0.25]),
            transition: m::Transition { name: "wipe".into(), direction: Some("left".into()), duration: 0.4 },
        }], ..Default::default() };
        assert_eq!(super::slide_back(&super::slide(&slide)), slide);
    }

    #[test]
    fn a_decks_import_record_survives_the_api() {
        let deck = m::DeckImport { original_id: "deck-first".into(), file: "khotbah.pptx".into(), pictures: m::DeckPictures::Renderer, editable_source: true, review_pages: vec![7], overflow_pages: vec![2], missing_fonts: vec![m::MissingFont { substitutes: vec!["Noto Sans".into()], family: "Oswald".into(), slides: vec![1, 2, 7] }] };
        let p = m::Presentation { deck: Some(deck.clone()), ..Default::default() };
        assert_eq!(super::presentation_back(&super::presentation(&p)).deck, Some(deck));
        assert_eq!(super::presentation_back(&super::presentation(&m::Presentation::default())).deck, None);
    }
}
