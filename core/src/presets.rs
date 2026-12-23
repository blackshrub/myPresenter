//! First-run display presets for a booth that starts without an import. Output IDs
//! belong to the computer. Adding a screen must leave the edited rows intact.
use engine::kind::{Kind, LOOK_DEFAULTS};
use engine::model::*;

pub mod card;
pub mod gkbj;

const BUILTIN: &str = "mypresenter-preset-";

fn text(name: &str, rect: [f32; 4], size: f32) -> TextBox {
    TextBox {
        name: name.into(),
        rect,
        size,
        font: "Noto Sans".into(),
        bold: true,
        color: [1.; 4],
        ..Default::default()
    }
}

fn theme(kind: Kind, lower: bool) -> Option<Slide> {
    let words = match (kind, lower) {
        (Kind::Lyrics, false) => vec![text("", [144., 186., 1632., 708.], 82.)],
        (Kind::Lyrics, true) => vec![text("", [156., 774., 1608., 214.], 59.)],
        (Kind::Scripture, false) => vec![
            text(engine::bible::VERSE_BOX, [180., 150., 1560., 624.], 68.),
            text(engine::bible::REFERENCE_BOX, [180., 806., 1560., 110.], 48.),
        ],
        (Kind::Scripture, true) => vec![
            text(engine::bible::VERSE_BOX, [150., 606., 1620., 302.], 50.),
            text(engine::bible::REFERENCE_BOX, [150., 910., 1620., 84.], 36.),
        ],
        _ => return None,
    };
    Some(Slide {
        id: format!("native-{kind:?}-{lower}"),
        elements: words.into_iter().map(Element::Text).collect(),
        size: [1920., 1080.],
        enabled: true,
        ..Default::default()
    })
}

fn stage(kind: Kind, name: &str, main: &str) -> StageLayout {
    let mut elements = vec![];
    let clock = [1430., 24., 426., 87.];
    elements.push(StageElement {
        rect: clock,
        link: StageLink::Clock,
        element: Some(Element::Text(TextBox {
            align: Align::Right,
            ..text("", clock, 58.)
        })),
    });
    if matches!(kind, Kind::Presentation | Kind::FullPicture) {
        for (next, rect) in [
            (false, [62., 146., 1152., 648.]),
            (true, [1250., 146., 608., 342.]),
        ] {
            elements.push(StageElement {
                rect,
                element: None,
                link: if next {
                    StageLink::SlideImage { next: true }
                } else {
                    StageLink::OutputScreen { screen_id: main.into() }
                },
            });
        }
        let notes = [62., 828., 1796., 186.];
        elements.push(StageElement {
            rect: notes,
            link: StageLink::SlideText {
                next: false,
                notes: true,
            },
            element: Some(Element::Text(text("", notes, 50.))),
        });
    } else {
        let verse = kind == Kind::Scripture;
        for (next, rect, size) in [
            (
                false,
                [76., 118., 1768., 511.],
                if verse { 68. } else { 96. },
            ),
            (
                true,
                [76., 678., 1768., 346.],
                if verse { 51. } else { 64. },
            ),
        ] {
            let mut style = text("", rect, size);
            if next {
                style.color = [0.73, 0.8, 0.89, 1.];
            }
            elements.push(StageElement {
                rect,
                element: Some(Element::Text(style)),
                link: StageLink::SlideText { next, notes: false },
            });
        }
    }
    StageLayout {
        id: format!("{BUILTIN}stage-{name}"),
        name: name.into(),
        size: [1920., 1080.],
        background: Some([0., 0., 0., 1.]),
        elements,
        ..Default::default()
    }
}

/// Only create the catalog if none exists. Never add style rules to imported looks.
pub fn complete(lib: &mut Library, screens: &[Screen]) -> bool {
    let mut changed = false;
    if lib.looks.is_empty() && lib.stage_layouts.is_empty() {
        let audience = || screens.iter().filter(|s| !s.stage && s.output != "none");
        let main = audience().find(|s| s.name == "Screen").or_else(|| audience().find(|s| !s.alpha))
            .or_else(|| audience().next()).map_or("", |s| s.id.as_str());
        for (kind, name) in LOOK_DEFAULTS {
            lib.looks.push(Look {
                id: format!("{BUILTIN}{name}"),
                name: name.into(),
                text_backdrop: if matches!(kind, Kind::Scripture | Kind::Lyrics) {
                    TextBackdrop::Soften
                } else {
                    TextBackdrop::Slide
                },
                ..Default::default()
            });
            lib.stage_layouts.push(stage(kind, name, main));
        }
        changed = true;
    }
    for look in &mut lib.looks {
        let Some((kind, _)) = LOOK_DEFAULTS
            .iter()
            .find(|(_, name)| look.id.strip_prefix(BUILTIN) == Some(*name))
        else {
            continue;
        };
        for screen in screens.iter().filter(|s| !s.stage) {
            if look.screens.iter().any(|s| s.screen_id == screen.id) {
                continue;
            }
            let lower = screen.alpha
                && (screen.name.eq_ignore_ascii_case("Broadcast")
                    || screen.id.eq_ignore_ascii_case("Broadcast"));
            let template = theme(*kind, lower);
            look.screens.push(ScreenLook {
                screen_id: screen.id.clone(),
                foreground: true,
                background: !lower || template.is_none(),
                props: true,
                messages: true,
                announcements: true,
                band: if lower && template.is_some() {
                    Band::SOFT
                } else {
                    Band::None
                },
                template,
                ..Default::default()
            });
            changed = true;
        }
    }
    changed
}

pub fn default_sermon(layout: &StageLayout) -> bool {
    // Edited, imported and output-specific layouts retain all their own geometry.
    if !layout.id.starts_with("mypresenter-preset-stage-") { return false; }
    let Some(StageLink::OutputScreen { screen_id }) = layout.elements.get(1).map(|e| &e.link) else { return false; };
    *layout == stage(Kind::Presentation, &layout.name, screen_id)
}

pub fn default_stage(lib: &Library) -> bool {
    lib.stage_layouts.iter().any(|s| s.id.starts_with(BUILTIN))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn native_screens_get_presets_without_erasing_edited_or_imported_rows() {
        let led = Screen {
            id: "led".into(),
            ..Default::default()
        };
        let key = Screen {
            id: "stream".into(),
            name: "Broadcast".into(),
            alpha: true,
            ..Default::default()
        };
        let mut lib = Library::default();
        assert!(complete(&mut lib, std::slice::from_ref(&led)));
        assert_eq!(lib.looks.len(), 4);
        assert_eq!(lib.stage_layouts.len(), 4);
        lib.looks[1].screens[0].foreground = false;
        assert!(complete(&mut lib, &[led, key]));
        assert!(!lib.looks[1].screens[0].foreground);
        let broadcast = &lib.looks[1].screens[1];
        assert!(!broadcast.background);
        assert_eq!(broadcast.template.as_ref().unwrap().elements.len(), 2);
        assert!(!complete(&mut lib, &[]));
        lib.looks = vec![Look {
            id: "custom".into(),
            ..Default::default()
        }];
        assert!(!complete(&mut lib, &[Screen::default()]));
        assert!(lib.looks[0].screens.is_empty());
    }
}
