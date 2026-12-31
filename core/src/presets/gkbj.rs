//! The original GKBJ library split the LED wall over two feeds. Project its
//! active screens before building either the operator catalog or the show.
//! Keep the source library intact and keep NDI names (used by vMix) stable.
use engine::model::*;

const ROOM: &str = "cc102f91-68b4-4ada-8d54-650bdd10db15";
const STAGE: &str = "d5600763-0652-40aa-ac91-eebd44202896";
const BROADCAST: &str = "f0d9b569-1302-47f0-831b-571ff12c1214";
const BACKGROUND: &str = "94a3685f-00e9-4299-9c96-f668e51ca201";
const MULTIVIEW: &str = "8705a7fd-082e-4913-9ef7-7b1b41f658c1";

fn morning(screens: &[Screen]) -> bool {
    [ROOM, STAGE, BROADCAST].iter().all(|id| screens.iter().any(|s| s.id == *id))
        && screens.iter().all(|s| match s.id.as_str() {
            ROOM | BROADCAST => !s.stage,
            STAGE => s.stage,
            BACKGROUND => s.name == "BG Only" && (s.output.ends_with("BG Only") || s.output == "none"),
            MULTIVIEW => s.output == "none",
            _ => false,
        })
}

/// Also covers Settings saved from the old import. A different set of
/// devices, including an active multiview, is an operator configuration.
pub fn outputs(screens: &mut Vec<Screen>) {
    if !morning(screens) {
        return;
    }
    // Three configured outputs already reflect the operator’s own alpha settings.
    let split = screens.iter().any(|s| s.id == BACKGROUND);
    screens.retain(|s| !matches!(s.id.as_str(), BACKGROUND | MULTIVIEW));
    for s in screens {
        if s.id == ROOM && split {
            s.alpha = false;
            s.premultiplied_alpha = false;
        }
    }
}

pub fn prepare(lib: &mut Library, local: &[Screen]) {
    // A booth can add a confidence monitor after retiring the split. Keep
    // the local routing, but don't send the imported backdrop to a missing feed.
    let combined_room = !local.iter().any(|s| matches!(s.id.as_str(), BACKGROUND | MULTIVIEW))
        && [ROOM, STAGE, BROADCAST].iter().all(|id| local.iter().any(|s| s.id == *id && s.stage == (*id == STAGE)));
    if !morning(&lib.screens) || (!local.is_empty() && !morning(local) && !combined_room) {
        return;
    }
    outputs(&mut lib.screens);
    for look in &mut lib.looks {
        combine(look, None);
    }
    // Explicit overlay positions are independent of the slide preset. An
    // empty list already follows the foreground on every participating screen.
    let templates = lib.templates.iter_mut().flat_map(|t| &mut t.segments).filter_map(|s| s.media.as_mut());
    let services = lib.rundowns.iter_mut().flat_map(|r| &mut r.segments).filter_map(|s| s.media.as_mut());
    for media in templates.chain(services) {
        if let Some(timer) = &mut media.countdown { combine_positions(&mut timer.positions); }
        if let Some(logo) = &mut media.logo { combine_positions(&mut logo.positions); }
    }
    lib.visit_items_mut(|item| {
        if let PlaylistItem::Presentation { display_override: Some(display), .. }
            | PlaylistItem::Media { display_override: Some(display), .. } = item {
            combine(&mut display.look, display.own_backgrounds.as_mut());
        }
    });
}

fn combine_positions(positions: &mut Vec<OverlayPlacement>) {
    let Some(index) = positions.iter().position(|p| p.screen_id == BACKGROUND) else { return };
    if positions.iter().any(|p| p.screen_id == ROOM) {
        positions.remove(index);
    } else {
        positions[index].screen_id = ROOM.into();
    }
}

fn combine(look: &mut Look, own: Option<&mut Vec<String>>) {
    let active = |id: &str| !matches!(id, BACKGROUND | MULTIVIEW);
    let full = own.is_none();
    let mut own_split = false;
    if let Some(ids) = own {
        own_split = ids.iter().any(|i| i == BACKGROUND) && !ids.iter().any(|i| i == ROOM);
        ids.retain(|id| active(id));
        if own_split { ids.push(ROOM.into()); }
    }
    let old = look.screens.iter().position(|s| s.screen_id == BACKGROUND).map(|i| look.screens.remove(i));
    look.screens.retain(|r| active(&r.screen_id));
    look.slide_motions.retain(|m| active(&m.screen_id));
    let scenes: Vec<_> = look.directions.extract_if(.., |d| !active(&d.screen_id))
        .filter(|d| d.screen_id == BACKGROUND && !d.scene.is_empty()).collect();
    // A saved three-output preset has no split row. In particular, turning
    // off its background in the editor must survive a restart.
    let Some(old) = old.filter(|s| own_split || full && s.background && !s.foreground) else { return };
    if own_split && !look.screens.iter().any(|s| s.screen_id == ROOM) {
        look.screens.push(ScreenLook { screen_id: ROOM.into(), foreground: true, ..Default::default() });
    }
    if let Some(row) = look.screens.iter_mut().find(|s| s.screen_id == ROOM && (own_split || s.foreground && !s.background)) {
        row.background = old.background;
        if let Some(from) = old.design.filter(|d| d.background_path.is_some() || d.background_color.is_some()) {
            let design = row.design.get_or_insert_with(Default::default);
            design.background_path = from.background_path;
            design.background_color = from.background_color;
        }
        for mut scene in scenes {
            if let Some(here) = look.directions.iter_mut().find(|d| d.screen_id == ROOM && d.slide_id == scene.slide_id && d.occurrence == scene.occurrence) {
                if here.scene.is_empty() { here.scene = scene.scene; }
            } else {
                scene.screen_id = ROOM.into();
                look.directions.push(scene);
            }
        }
        if let Some(slide) = &mut row.template
            && slide.id.ends_with("-one-style")
            && let [Element::Text(text)] = slide.elements.as_mut_slice()
            && text.rect == engine::cutover::ONE_STYLE_RECT
        {
            text.rect[1] = (slide.size[1] - text.rect[3]) / 2.;
            if row.band == engine::cutover::ONE_STYLE_BAND
                && row.design.as_ref().is_none_or(|d| d.text_backdrop.is_none())
            {
                row.band = Band::None;
                row.design.get_or_insert_with(Default::default).text_backdrop = Some(TextBackdrop::Soften);
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn imported() -> Library {
        serde_json::from_str(include_str!("../../tests/data/church-autolook.json")).unwrap()
    }

    #[test]
    fn old_gkbj_split_becomes_one_room_output_for_presets_and_existing_cards() {
        let mut lib = imported();
        engine::cutover::one_style(&mut lib);
        let mut saved = lib.screens.clone();
        let stage = saved.iter().find(|s| s.id == STAGE).unwrap().clone();
        let broadcast = lib.looks[0].screens.iter().find(|s| s.screen_id == BROADCAST).unwrap().clone();
        let mut card = lib.looks[0].clone();
        card.screens.iter_mut().find(|s| s.screen_id == ROOM).unwrap().band = Band::SOFT;
        lib.rundowns.push(Rundown {
            segments: vec![RundownSegment {
                after: vec![Item {
                    id: "card".into(),
                    kind: PlaylistItem::Presentation {
                        display_override: Some(Box::new(CardDisplay { look: card, ..Default::default() })),
                        name: "song".into(),
                        presentation_id: None,
                        path: String::new(),
                        arrangement: None,
                        group_order: vec![],
                        background_path: None,
                        display_preset_id: None,
                        slide_range: None,
                        timing: None,
                    },
                    operator_note: String::new(),
                    plan: Default::default(),
                }],
                ..Default::default()
            }],
            ..Default::default()
        });
        outputs(&mut saved);
        prepare(&mut lib, &[]);
        assert_eq!(lib.screens, saved);
        assert_eq!(saved.len(), 3);
        assert!(saved.contains(&stage));
        let mut edited = saved.clone();
        let led = edited.iter_mut().find(|s| s.id == ROOM).unwrap();
        led.alpha = true;
        led.premultiplied_alpha = true;
        outputs(&mut edited);
        assert!(edited.iter().any(|s| s.id == ROOM && s.alpha && s.premultiplied_alpha));
        assert!(saved.iter().any(|s| s.id == ROOM && s.name == "Screen" && !s.alpha && !s.premultiplied_alpha));
        assert!(saved.iter().any(|s| s.id == BROADCAST && s.alpha));
        assert!(lib.looks[0].screens.contains(&broadcast));
        assert!(lib.looks.iter().flat_map(|l| &l.screens).all(|r| r.screen_id != BACKGROUND));
        let PlaylistItem::Presentation { display_override: Some(card), .. } =
            &lib.rundowns[0].segments[0].after[0].kind
        else {
            panic!()
        };
        assert!(card.look.screens.iter().any(|r| r.screen_id == ROOM && r.background && r.band == Band::SOFT));
        let room = lib.looks[0].screens.iter_mut().find(|r| r.screen_id == ROOM).unwrap();
        assert!(room.foreground && room.background);
        let slide = room.template.as_ref().unwrap();
        let Element::Text(text) = &slide.elements[0] else { panic!() };
        assert_eq!(text.rect[1] * 2. + text.rect[3], slide.size[1]);
        room.background = false;
        prepare(&mut lib, &saved);
        assert!(!lib.looks[0].screens.iter().find(|r| r.screen_id == ROOM).unwrap().background);
    }

    #[test]
    fn explicit_segment_overlays_follow_the_merged_screen_once() {
        let mut lib = imported();
        let frame = OverlayFrame { x: 200, y: 500, width: 3200, height: 2700 };
        let old = OverlayPlacement { screen_id: BACKGROUND.into(), frame };
        let room = OverlayPlacement { screen_id: ROOM.into(), frame: OverlayFrame { x: 800, ..frame } };
        let stream = OverlayPlacement { screen_id: BROADCAST.into(), frame };
        let timer = SegmentCountdown {
            positions: vec![old.clone(), stream.clone()], frame, seconds: 300,
            label: String::new(), font: String::new(), bold: false, color_rgb: 0xffffff,
            backing: false, target_minute: None, follow_service_start: false, finish_text: String::new(),
        };
        let logo = SegmentLogo {
            path: "mark.png".into(), opacity_percent: 100, frame,
            positions: vec![old, room.clone()],
        };
        let mut media = SegmentMedia { countdown: Some(timer), logo: Some(logo), ..Default::default() };
        lib.templates.push(Template {
            segments: vec![Segment { media: Some(media.clone()), ..Default::default() }],
            ..Default::default()
        });
        media.countdown.as_mut().unwrap().positions.clear();
        lib.rundowns.push(Rundown {
            segments: vec![RundownSegment { media: Some(media), ..Default::default() }],
            ..Default::default()
        });
        prepare(&mut lib, &[]);
        prepare(&mut lib, &[]);
        let template = lib.templates.last().unwrap().segments[0].media.as_ref().unwrap();
        assert_eq!(template.countdown.as_ref().unwrap().positions, [
            OverlayPlacement { screen_id: ROOM.into(), frame }, stream,
        ]);
        assert_eq!(template.logo.as_ref().unwrap().positions, [room.clone()]);
        let run = lib.rundowns.last().unwrap().segments[0].media.as_ref().unwrap();
        assert!(run.countdown.as_ref().unwrap().positions.is_empty());
        assert_eq!(run.logo.as_ref().unwrap().positions, [room]);
    }

    #[test]
    fn media_cards_and_nested_playlists_keep_the_background_on_the_room_screen() {
        let mut lib = imported();
        let mut look = lib.looks.iter().find(|l| l.name == "Lirik").unwrap().clone();
        look.directions.push(SongDirection { screen_id: BACKGROUND.into(), scene: "art:cross".into(), ..Default::default() });
        let background = look.screens.iter_mut().find(|s| s.screen_id == BACKGROUND).unwrap();
        background.design = Some(ScreenDesign { background_path: Some("custom.png".into()), ..Default::default() });
        let media = PlaylistItem::Media {
            name: "Opening".into(), path: "opening.mp4".into(), standalone: true, playback: None,
            display_preset_id: None, display_override: Some(Box::new(CardDisplay { look, ..Default::default() })),
        };
        lib.playlists = vec![PlaylistNode {
            children: vec![PlaylistNode { items: vec![media.clone()], ..Default::default() }], ..Default::default()
        }];
        lib.rundowns = vec![Rundown { segments: vec![RundownSegment {
            before: vec![Item { id: "intro".into(), kind: media, operator_note: String::new(), plan: Default::default() }],
            ..Default::default()
        }], ..Default::default() }];
        lib.renew_backgrounds();
        prepare(&mut lib, &[]);
        for item in [&lib.playlists[0].children[0].items[0], &lib.rundowns[0].segments[0].before[0].kind] {
            let PlaylistItem::Media { display_override: Some(display), .. } = item else { panic!() };
            let room = display.look.screens.iter().find(|s| s.screen_id == ROOM && s.background).unwrap();
            assert_eq!(room.design.as_ref().unwrap().background_path.as_deref(), Some("custom.png"));
            assert!(!display.look.screens.iter().any(|s| s.screen_id == BACKGROUND));
            assert!(display.look.directions.iter().any(|d| d.screen_id == ROOM && d.scene.starts_with(background::PATH)));
        }
    }

    #[test]
    fn an_explicit_room_choice_takes_precedence_over_a_retired_output() {
        let mut look = Look { screens: vec![ScreenLook {
            screen_id: BACKGROUND.into(), foreground: true, background: true, ..Default::default()
        }], ..Default::default() };
        let mut own = vec![BACKGROUND.to_owned()];
        combine(&mut look, Some(&mut own));
        assert_eq!(own, [ROOM]);
        assert!(look.screens[0].background);
        look.screens[0].background = false;
        own.push(BACKGROUND.into());
        look.screens.push(ScreenLook { screen_id: BACKGROUND.into(), background: true, ..Default::default() });
        combine(&mut look, Some(&mut own));
        assert_eq!(own, [ROOM]);
        assert!(!look.screens[0].background);
    }

    #[test]
    fn extra_output_after_retiring_the_split_keeps_the_room_background() {
        let mut lib = imported();
        let mut local = lib.screens.clone();
        outputs(&mut local);
        local.push(Screen { id: "aux".into(), output: "none".into(), ..Default::default() });
        let before = local.clone();
        outputs(&mut local);
        prepare(&mut lib, &local);
        assert_eq!(local, before);
        let lyrics = lib.looks.iter().find(|l| l.name == "Lirik").unwrap();
        assert!(lyrics.screens.iter().any(|s| s.screen_id == ROOM && s.foreground && s.background));
    }

    #[test]
    fn a_different_booth_or_an_active_multiview_keeps_its_own_routing() {
        let mut lib = imported();
        let before = lib.screens.clone();
        let mut local = before.clone();
        local.iter_mut().find(|s| s.id == MULTIVIEW).unwrap().output = "ndi:Monitor".into();
        outputs(&mut local);
        prepare(&mut lib, &local);
        assert_eq!(lib.screens, before);
        lib.screens[0].id = "other".into();
        prepare(&mut lib, &[]);
        assert_eq!(lib.screens.len(), 5);
        assert!(lib.looks[0].screens.iter().any(|s| s.screen_id == BACKGROUND));
    }
}
