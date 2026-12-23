//! A card that chose only a background or movement keeps following its preset for everything else.
//! `over` draws such a card on the preset as it is now. `own` finds what the card chose itself in a
//! whole copy of the preset: clients send one, and cards of versions before 1.84 were saved as one.
//! The app previews with the same rule (`cardOver` in ui/lib/editors/look_editor.dart).

use crate::show::AutoRules;
use engine::model::*;

/// Text without a preset: the outputs of the automatic one, and none of its text style.
pub fn plain(preset: &Look) -> Look {
    let mut look = preset.clone();
    look.name.clear();
    look.directions.clear();
    look.id = format!("card-text:{}", preset.id);
    if look.lyric_default {
        // Plain text keeps the routes but still follows future song defaults.
        look.entrance = Entrance::None;
        look.lyric_default = false;
        for row in &mut look.screens {
            if let Some(d) = &mut row.design { d.motion = None; }
        }
    }
    look.background = None;
    for row in &mut look.screens { row.template = None; row.band = Band::None; }
    look
}

/// The preset as a card starts from it. The movement of the automatic song preset stays out: every
/// song already inherits it.
fn start(preset: &Look) -> Look {
    let mut look = preset.clone();
    look.archived = false;
    if std::mem::take(&mut look.lyric_default) {
        set_movement(&mut look, &Look::default());
        look.directions.clear();
        for d in look.screens.iter_mut().filter_map(|r| r.design.as_mut()) { d.motion = None; }
    }
    look
}

fn movement(l: &Look) -> impl PartialEq {
    (l.entrance, l.entrance_duration_ms, l.reveal_direction, l.after_motion, l.motion_amount, l.around_opacity)
}

fn set_movement(to: &mut Look, from: &Look) {
    to.entrance = from.entrance;
    to.entrance_duration_ms = from.entrance_duration_ms;
    to.reveal_direction = from.reveal_direction;
    to.after_motion = from.after_motion;
    to.motion_amount = from.motion_amount;
    to.around_opacity = from.around_opacity;
}

fn motion(row: Option<&ScreenLook>) -> Option<&TextMotion> {
    row?.design.as_ref()?.motion.as_ref()
}

fn background(row: &ScreenLook) -> (bool, Option<[f32; 4]>, Option<&String>) {
    let design = row.design.as_ref();
    (row.background, design.and_then(|d| d.background_color), design.and_then(|d| d.background_path.as_ref()))
}

/// The look of a card on its preset as it is now.
pub fn over(preset: &Look, card: &CardDisplay) -> Look {
    let Some(own) = &card.own_backgrounds else { return card.look.clone() };
    let mut look = start(preset);
    look.id = card.look.id.clone();
    if card.look.entrance != Entrance::None { set_movement(&mut look, &card.look); }
    for row in &card.look.screens {
        let at = look.screens.iter().position(|r| r.screen_id == row.screen_id).unwrap_or_else(|| {
            look.screens.push(ScreenLook {
                screen_id: row.screen_id.clone(), foreground: true, background: true, ..Default::default()
            });
            look.screens.len() - 1
        });
        let to = &mut look.screens[at];
        let mut design = to.design.take().unwrap_or_default();
        if own.contains(&row.screen_id) {
            to.background = row.background;
            design.background_color = row.design.as_ref().and_then(|d| d.background_color);
            design.background_path = row.design.as_ref().and_then(|d| d.background_path.clone());
        }
        if let Some(m) = motion(Some(row)) { design.motion = Some(m.clone()); }
        to.design = (design != ScreenDesign::default()).then_some(design);
    }
    // Each choice of the card wins by itself: a background leaves the mood of the preset.
    for d in &card.look.directions {
        let Some(to) = look.directions.iter_mut().find(|p| same_place(p, d)) else {
            look.directions.push(d.clone());
            continue;
        };
        if d.profile != 0 { to.profile = d.profile; }
        if !d.scene.is_empty() { to.scene.clone_from(&d.scene); }
        if !d.phrase.is_empty() { to.phrase.clone_from(&d.phrase); }
        if d.accent.is_some() { to.accent = d.accent; }
        if d.continuity.is_some() { to.continuity = d.continuity; }
        if d.motion.is_some() { to.motion.clone_from(&d.motion); }
    }
    look.slide_motions.clone_from(&card.look.slide_motions);
    look
}

fn same_place(a: &SongDirection, b: &SongDirection) -> bool {
    (&a.screen_id, &a.slide_id, a.occurrence) == (&b.screen_id, &b.slide_id, b.occurrence)
}

/// A look as it reads after a trip to an editor and back, so a copy can be compared with its source.
fn tidy(look: &Look) -> Look {
    let mut look = api::convert::card_look_back(&api::convert::card_look(look));
    look.id.clear();
    look.archived = false;
    look.directions.sort_by(|a, b| (&a.screen_id, &a.slide_id, a.occurrence).cmp(&(&b.screen_id, &b.slide_id, b.occurrence)));
    look
}

fn tidy_stage(stage: &StageLayout) -> StageLayout {
    let mut stage = api::convert::stage_layout_back(&api::convert::stage_layout(stage, ""));
    stage.id.clear();
    stage.name.clear();
    stage
}

/// What `copy` chose itself, when the rest of it is still `preset`. None: a layout of its own.
fn own(preset: &Look, copy: &Look) -> Option<CardDisplay> {
    let from = start(preset);
    let mut look = Look { id: copy.id.clone(), slide_motions: copy.slide_motions.clone(), ..Default::default() };
    if movement(copy) != movement(&from) { set_movement(&mut look, copy); }
    let mut backgrounds = Vec::new();
    for row in &copy.screens {
        let was = from.screens.iter().find(|r| r.screen_id == row.screen_id);
        let moved = motion(Some(row)).filter(|m| Some(*m) != motion(was));
        // A chosen background holds the whole background of its screen: a file the preset gets later stays out.
        let scene = |l: &Look| l.directions.iter().find(|d| d.screen_id == row.screen_id && d.slide_id.is_empty())
            .map(|d| d.scene.clone()).unwrap_or_default();
        let chosen = scene(copy);
        let backed = was.is_none_or(|w| background(w) != background(row)) || !chosen.is_empty() && chosen != scene(&from);
        if !backed && moved.is_none() { continue; }
        let design = row.design.as_ref().filter(|_| backed);
        let design = ScreenDesign {
            background_color: design.and_then(|d| d.background_color),
            background_path: design.and_then(|d| d.background_path.clone()),
            motion: moved.cloned(),
            ..Default::default()
        };
        look.screens.push(ScreenLook {
            screen_id: row.screen_id.clone(), foreground: true, background: !backed || row.background,
            design: (design != ScreenDesign::default()).then_some(design), ..Default::default()
        });
        if backed { backgrounds.push(row.screen_id.clone()); }
    }
    for d in &copy.directions {
        let mut d = d.clone();
        if let Some(p) = from.directions.iter().find(|p| same_place(p, &d)) {
            if d.profile == p.profile { d.profile = 0; }
            if d.scene == p.scene { d.scene.clear(); }
            if d.phrase == p.phrase { d.phrase.clear(); }
            if d.accent == p.accent { d.accent = None; }
            if d.continuity == p.continuity { d.continuity = None; }
            if d.motion == p.motion { d.motion = None; }
        }
        let empty = SongDirection {
            screen_id: d.screen_id.clone(), slide_id: d.slide_id.clone(), occurrence: d.occurrence, ..Default::default()
        };
        if d != empty { look.directions.push(d); }
    }
    let card = CardDisplay { look, stage: None, own_backgrounds: Some(backgrounds) };
    (tidy(&over(preset, &card)) == tidy(copy)).then_some(card)
}

/// A preset a copy may come from: its id (None: the automatic one), its look and its stage layout.
pub type Source = (Option<String>, Look, Option<StageLayout>);

/// The automatic presets first: a card without a preset of its own follows the one of its content.
pub fn sources(looks: &[Look], stages: &[StageLayout], auto: &AutoRules) -> Vec<Source> {
    let stage = |l: &Look| stages.iter().find(|s| s.name == l.name).cloned();
    let automatic: std::collections::BTreeSet<usize> =
        if auto.on { auto.look_choices().map(|(_, i)| i).filter(|i| *i < looks.len()).collect() } else { Default::default() };
    let first = automatic.iter().map(|&i| (None, looks[i].clone(), stage(&looks[i])));
    let plain = automatic.iter().map(|&i| (Some(String::new()), plain(&looks[i]), stage(&looks[i])));
    let named = looks.iter().filter(|l| !l.id.is_empty()).map(|l| (Some(l.id.clone()), l.clone(), stage(l)));
    first.chain(named).chain(plain).collect()
}

/// The card went back to its preset in everything.
fn nothing(card: &CardDisplay) -> bool {
    card.stage.is_none() && card.look == Look { id: card.look.id.clone(), ..Default::default() }
}

/// Makes a whole copy follow the preset it still equals. `known`: only the preset the card names.
fn follow(item: &mut PlaylistItem, sources: &[Source], known: bool) {
    let (PlaylistItem::Presentation { display_preset_id: id, display_override, .. }
        | PlaylistItem::Media { display_preset_id: id, display_override, .. }) = item else { return };
    let Some(card) = display_override else { return };
    if card.own_backgrounds.is_some() {
        if nothing(card) { *display_override = None; }
        return;
    }
    for (source, look, stage) in sources.iter().filter(|(source, ..)| !known || source == id) {
        // Copies of before 1.84 left out the mood and background of the preset.
        let bare = || (!known && !look.directions.is_empty())
            .then(|| own(&Look { directions: Vec::new(), ..look.clone() }, &card.look)).flatten();
        let Some(mut found) = own(look, &card.look).or_else(bare) else { continue };
        // The editor sends the stage along. Only a changed one belongs to the card.
        found.stage = card.stage.take().filter(|s| stage.as_ref().is_none_or(|p| tidy_stage(p) != tidy_stage(s)));
        id.clone_from(source);
        *display_override = Some(Box::new(found)).filter(|c| !nothing(c));
        return;
    }
    if known { *id = None; }
}

/// A card as an editor saved it.
pub fn follow_saved(item: &mut PlaylistItem, sources: &[Source]) { follow(item, sources, true); }

/// The library as it opens: cards of versions before 1.84 have a copy of the whole preset.
pub fn follow_all(lib: &mut Library, sources: &[Source]) {
    items(lib).for_each(|i| follow(&mut i.kind, sources, false));
}

/// Whether a card still has a copy that may follow a preset.
pub fn has_copies(lib: &mut Library) -> bool {
    items(lib).any(|i| matches!(&i.kind, PlaylistItem::Presentation { display_override: Some(d), .. }
        | PlaylistItem::Media { display_override: Some(d), .. } if d.own_backgrounds.is_none()))
}

fn items(lib: &mut Library) -> impl Iterator<Item = &mut Item> {
    lib.templates.iter_mut().flat_map(|t| &mut t.segments).flat_map(|s| &mut s.items)
        .chain(lib.rundowns.iter_mut().flat_map(|r| &mut r.segments).flat_map(|s| s.before.iter_mut().chain(&mut s.after)))
}

#[cfg(test)]
mod tests {
    use super::*;
    use api::{convert, pb};

    #[derive(serde::Deserialize)]
    struct Example { name: String, preset: pb::LookInfo, card: pb::DisplayPreset, look: pb::LookInfo }

    fn examples() -> Vec<Example> {
        serde_json::from_str(include_str!("../../../contracts/presenter/card-on-preset.json")).unwrap()
    }

    fn read(l: &pb::LookInfo) -> Look {
        Look { name: l.name.clone(), archived: l.archived, ..convert::card_look_back(l) }
    }

    fn card(d: &pb::DisplayPreset) -> CardDisplay {
        let item = pb::playlist_item::Kind::Presentation(pb::PresentationItem { display_override: Some(d.clone()), ..Default::default() });
        let PlaylistItem::Presentation { display_override: Some(card), .. } = convert::playlist_item_back(&item).unwrap() else { unreachable!() };
        *card
    }

    /// The app reads the same examples (ui/test/card_on_preset_test.dart).
    #[test]
    fn a_card_shows_its_own_choices_on_its_preset() {
        for e in examples() {
            assert_eq!(over(&read(&e.preset), &card(&e.card)), read(&e.look), "{}", e.name);
        }
    }

    #[test]
    fn a_whole_copy_of_a_preset_becomes_only_what_the_card_chose() {
        for e in examples() {
            assert_eq!(own(&read(&e.preset), &read(&e.look)), Some(card(&e.card)), "{}", e.name);
        }
    }

    #[test]
    fn a_chosen_background_stays_when_the_preset_gets_a_file_later() {
        let preset = Look { id: "p".into(), screens: vec![ScreenLook { screen_id: "room".into(), foreground: true,
            background: true, ..Default::default() }], ..Default::default() };
        let mut copy = Look { id: "card:1".into(), ..preset.clone() };
        copy.directions.push(SongDirection { screen_id: "room".into(), scene: "latar:lilin-malam".into(), ..Default::default() });
        let card = own(&preset, &copy).unwrap();
        assert_eq!(card.own_backgrounds, Some(vec!["room".into()]));
        let mut later = preset;
        later.screens[0].design = Some(ScreenDesign { background_path: Some("church/new.mp4".into()), ..Default::default() });
        assert_eq!(over(&later, &card), copy);
    }

    fn song(id: Option<&str>, look: Look, stage: Option<StageLayout>) -> PlaylistItem {
        PlaylistItem::Presentation {
            name: String::new(), presentation_id: Some("song".into()), path: String::new(), arrangement: None,
            group_order: vec![], background_path: None, display_preset_id: id.map(Into::into),
            display_override: Some(Box::new(CardDisplay { look, stage, own_backgrounds: None })), slide_range: None, timing: None,
        }
    }

    fn parts(item: &PlaylistItem) -> (Option<&str>, Option<&CardDisplay>) {
        let PlaylistItem::Presentation { display_preset_id, display_override, .. } = item else { unreachable!() };
        (display_preset_id.as_deref(), display_override.as_deref())
    }

    #[test]
    fn a_card_from_before_follows_again_also_when_its_preset_has_changed_since() {
        let e = &examples()[0];
        let (before, copy) = (read(&e.preset), read(&e.look));
        let mut now = before.clone();
        now.text_backdrop = TextBackdrop::Slide;
        let layout = |size| StageLayout { id: "s".into(), name: "Lagu".into(), speaker_monitor: Some(size), ..Default::default() };
        let auto = AutoRules::default().with(
            &crate::settings::Auto { on: true, looks: [(crate::show::Kind::Lyrics, "Lagu".to_owned())].into(), ..Default::default() },
            &["Lagu".into(), "Lain".into()], &[]);
        let other = Look { id: "other".into(), name: "Lain".into(), entrance: Entrance::Rise, ..Default::default() };
        let mut all = sources(&[now.clone(), other.clone()], &[layout(true)], &auto);
        all.extend(sources(&[before, other.clone()], &[layout(false)], &auto));

        // The stage layout the editor copied along is not a choice of the card.
        let mut old = song(None, copy.clone(), Some(StageLayout { id: "card:1:stage".into(), name: "card-stage:card:1".into(), ..layout(false) }));
        follow(&mut old, &all, false);
        assert_eq!(parts(&old), (None, Some(&card(&e.card))));

        let mut named = song(None, Look { id: "card:9".into(), slide_motions: vec![SlideMotion::default()], ..other.clone() }, None);
        follow(&mut named, &all, false);
        assert_eq!(parts(&named).0, Some("other"));
        assert_eq!(parts(&named).1.unwrap().own_backgrounds, Some(vec![]));

        // Such a copy left out the mood of its preset. It gets it back, under its own background.
        let calm = examples().remove(1);
        let mut plain = read(&calm.look);
        plain.directions[0].profile = 0;
        let mut moodless = song(None, plain, None);
        follow(&mut moodless, &sources(&[read(&calm.preset)], &[], &AutoRules::default()), false);
        assert_eq!(parts(&moodless), (Some("calm"), Some(&card(&calm.card))));

        // Another text style is a layout of its own. It stays whole.
        let mut whole = copy.clone();
        whole.screens[1].template = Some(Slide { id: "mine".into(), ..Default::default() });
        let mut kept = song(None, whole.clone(), None);
        follow(&mut kept, &all, false);
        assert_eq!(parts(&kept).1.unwrap(), &CardDisplay { look: whole, ..Default::default() });

        // Nothing left of its own: the card has no layout any more.
        let mut same = song(Some("other"), Look { id: "card:4".into(), ..other }, None);
        follow_saved(&mut same, &all);
        assert_eq!(parts(&same), (Some("other"), None));
    }
}
