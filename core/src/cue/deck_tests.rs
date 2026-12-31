use super::{tests::presentation, *};
use api::pb;
use engine::model::{Completion, DeckImport, DeckPictures, Rundown, RundownSegment, SegmentMedia};
use prost::Message;

fn part(id: &str, source: &str, range: Option<SlideRange>) -> Item {
    Item {
        id: id.into(), plan: Default::default(), operator_note: String::new(),
        kind: PlaylistItem::Presentation {
            name: source.into(), presentation_id: Some(source.into()), path: String::new(),
            arrangement: None, group_order: vec![], background_path: None, display_preset_id: None,
            display_override: None, timing: None, slide_range: range,
        },
    }
}

fn service() -> Library {
    let mut deck = presentation("deck", 5);
    deck.deck = Some(DeckImport {
        file: "sermon.pdf".into(), pictures: DeckPictures::Pdf, missing_fonts: vec![],
        original_id: String::new(), editable_source: false, review_pages: vec![], overflow_pages: vec![], google_slides: false,
    });
    for slide in &mut deck.groups[0].slides {
        slide.elements.push(Element::Image { group: String::new(),
            name: "Page".into(), path: "page.png".into(), rect: [0., 0., 1920., 1080.], opacity: 1.,
        });
    }
    deck.groups[0].slides[2].enabled = false;
    let segment = |id: &str, after| RundownSegment { id: id.into(), after, ..Default::default() };
    let range = |a, b| Some(SlideRange {
        first_slide_id: Some(format!("deck-{a}")), last_slide_id: Some(format!("deck-{b}")), ..Default::default()
    });
    let clip = Item {
        id: "clip".into(), plan: Default::default(), operator_note: String::new(),
        kind: PlaylistItem::Media {
            name: "Interview".into(), path: "clip.mp4".into(), standalone: true,
            display_preset_id: None, display_override: None, playback: None,
        },
    };
    Library {
        presentations: vec![deck, presentation("song", 2)],
        rundowns: vec![Rundown {
            id: "sunday".into(),
            segments: vec![
                segment("opening", vec![part("before", "song", None)]),
                segment("sermon", vec![part("first", "deck", range(1, 3)), clip, part("last", "deck", range(4, 4))]),
                segment("closing", vec![part("after", "song", None)]),
            ], ..Default::default()
        }], ..Default::default()
    }
}

fn first(lib: &Library) -> Cue {
    let mut cue = Cue::new(lib, api::Library::from_model(lib), None).unwrap();
    cue.apply(Command::SelectPlaylist { id: "sunday".into() }, 0.).unwrap();
    cue.apply(Command::GoItemId { id: "first".into() }, 1.).unwrap();
    cue
}

fn page_of_last(index: usize) -> Command {
    Command::GoSlideIn { presentation_id: "deck".into(), index, item_id: "last".into() }
}

#[test]
fn a_live_sequence_protects_the_clip_and_its_destination_but_allows_notes() {
    let mut lib = service();
    for item in &mut lib.rundowns[0].segments[1].after {
        item.plan.sequence_id = "talk".into();
    }
    let mut cue = first(&lib);
    let check = |cue: &Cue, lib: &Library| cue.changes_live_range(&pb::EditRundown {
        id: "sunday".into(),
        change: Some(pb::edit_rundown::Change::Replace(api::Library::from_model(lib).rundowns().remove(0))),
        ..Default::default()
    });
    lib.rundowns[0].segments[1].after[0].operator_note = "Reminder".into();
    assert!(!check(&cue, &lib));
    lib.rundowns[0].segments[1].after.swap(1, 2);
    assert!(check(&cue, &lib));
    cue.apply(Command::GoItemId { id: "clip".into() }, 2.).unwrap();
    assert!(check(&cue, &lib));
    lib.rundowns[0].segments[1].after.pop();
    assert!(check(&cue, &lib));
    cue.apply(Command::GoItemId { id: "after".into() }, 3.).unwrap();
    assert!(!check(&cue, &lib));
}

#[test]
fn reused_slot_after_removal_takes_the_requested_card_and_pages() {
    let mut lib = service();
    let mut cue = first(&lib);
    lib.rundowns[0].segments[1].after.drain(..2);
    cue.set_docs(api::Library::from_model(&lib));
    cue.rundown_edited();
    assert_eq!(cue.show.current().unwrap().id, "deck-1");
    cue.apply(page_of_last(0), 2.).unwrap();
    assert_eq!(cue.show.current().unwrap().id, "deck-4");
    assert_eq!(cue.show.segment.as_ref().unwrap().item, "last");
    assert_eq!(cue.progress().unwrap().1.item.as_deref(), Some("last"));
}

#[test]
fn reused_slot_in_another_rundown_does_not_borrow_the_live_range() {
    let mut lib = service();
    let mut other = lib.rundowns[0].clone();
    other.id = "evening".into();
    other.segments[1].after.drain(..2);
    other.progress.item = Some("last".into());
    lib.rundowns.push(other);
    let mut cue = first(&lib);
    cue.apply(Command::SelectPlaylist { id: "evening".into() }, 2.).unwrap();
    assert_eq!(cue.show.current().unwrap().id, "deck-1");
    cue.apply(page_of_last(0), 3.).unwrap();
    assert_eq!(cue.show.current().unwrap().id, "deck-4");
    assert_eq!(cue.show.segment.as_ref().unwrap().rundown, "evening");
}

#[test]
fn rejected_page_leaves_the_live_card_design_intact_on_next() {
    let mut lib = service();
    for (i, name) in [(0, "First part"), (2, "Final part")] {
        let kind = &mut lib.rundowns[0].segments[1].after[i].kind;
        let PlaylistItem::Presentation { display_override, .. } = kind else { unreachable!() };
        let mut design = engine::model::CardDisplay::default();
        design.look.name = name.into();
        *display_override = Some(Box::new(design));
    }
    let mut cue = first(&lib);
    assert_eq!(cue.show.look_name().as_deref(), Some("First part"));
    assert!(cue.apply(page_of_last(1), 2.).is_err());
    cue.apply(Command::Next, 3.).unwrap();
    assert_eq!(cue.show.current().unwrap().id, "deck-3");
    assert_eq!(cue.show.look_name().as_deref(), Some("First part"));
}

#[test]
fn the_last_display_choice_wins_on_repeat_and_next_without_touching_other_outputs() {
    use engine::model::{CardDisplay, Screen, StageLayout};
    let mut lib = service();
    lib.screens.push(Screen { id: "stage".into(), stage: true, ..Default::default() });
    lib.looks.push(Look { id: "temp".into(), name: "Temporary".into(), ..Default::default() });
    lib.stage_layouts.push(StageLayout { id: "temp-stage".into(), name: "Temporary".into(), ..Default::default() });
    let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
    cue.apply(Command::SelectPlaylist { id: "sunday".into() }, 0.).unwrap();
    cue.apply(Command::GoItemId { id: "before".into() }, 1.).unwrap();
    let pick = Command::SetDisplayPreset { name: "Temporary".into() };
    cue.apply(pick.clone(), 2.).unwrap();
    let save = |cue: &mut Cue, lib: &mut Library, look: &str, stage: Option<&str>| {
        let PlaylistItem::Presentation { display_override, .. } = &mut lib.rundowns[0].segments[0].after[0].kind else { unreachable!() };
        *display_override = Some(Box::new(CardDisplay {
            look: Look { id: "private".into(), name: look.into(), ..Default::default() },
            stage: stage.map(|name| StageLayout { id: "local".into(), name: name.into(), ..Default::default() }),
            ..Default::default()
        }));
        cue.set_docs(api::Library::from_model(lib));
        cue.rundown_edited();
    };
    save(&mut cue, &mut lib, "New", None);
    assert!(cue.show.look_picked() && cue.show.stage_picked("stage"));
    let take = |index| Command::GoSlideIn { presentation_id: "song".into(), item_id: "before".into(), index };
    assert!(cue.apply(take(4), 2.1).is_err());
    assert!(cue.show.look_picked(), "a rejected take must not release the choice");
    assert_eq!(cue.telemetry(2.1).revised_slide, Some(0));
    let mut later = cue.clone();
    later.apply(pick.clone(), 2.2).unwrap();
    later.set_docs(api::Library::from_model(&lib));
    assert_eq!(later.telemetry(2.2).revised_slide, None);
    let mut undo = later.clone();
    undo.apply(Command::Undo, 2.4).unwrap();
    assert_eq!(undo.telemetry(2.4).revised_slide, Some(0));
    undo.apply(take(0), 2.5).unwrap();
    assert_eq!(undo.show.look_name().as_deref(), Some("New"));
    assert_eq!(undo.telemetry(2.5).revised_slide, None);
    undo.apply(Command::Undo, 2.6).unwrap();
    assert_eq!(undo.show.look_name().as_deref(), Some("New"), "old history must not reapply a retired design");
    later.apply(Command::Next, 3.).unwrap();
    assert_eq!(later.show.look_name().as_deref(), Some("Temporary"), "a later pick still wins");
    assert!(later.show.look_picked());
    cue.apply(take(0), 3.).unwrap();
    assert_eq!(cue.show.look_name().as_deref(), Some("New"));
    assert!(!cue.show.look_picked() && cue.show.stage_picked("stage"));
    cue.apply(pick, 4.).unwrap();
    save(&mut cue, &mut lib, "New", Some("Saved stage"));
    assert_eq!(cue.telemetry(4.).revised_slide, Some(0));
    cue.apply(Command::Next, 5.).unwrap();
    assert_eq!(cue.telemetry(5.).revised_slide, None);
    assert!(cue.show.look_picked() && !cue.show.stage_picked("stage"));
    assert_eq!(cue.show.stage_layouts()["stage"], "Saved stage");
}

#[test]
fn saved_card_layers_follow_the_next_take_without_restarting_the_segment() {
    use engine::model::{CardDisplay, CardTiming, Entrance, Screen, StageLayout, TextBox};
    let mut lib = service();
    lib.screens.push(Screen { id: "stage".into(), stage: true, ..Default::default() });
    lib.looks.push(Look { id: "base".into(), name: "Base".into(), ..Default::default() });
    let song = &mut lib.presentations[1];
    song.library = "Song".into();
    for slide in &mut song.groups[0].slides {
        slide.elements.push(Element::Text(TextBox { text: "A lyric".into(), ..Default::default() }));
    }
    lib.rundowns[0].segments[0].media = Some(SegmentMedia {
        advance: Some(true), seconds: 4, music_tracks: vec!["one.mp3".into()], ..Default::default()
    });
    let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
    cue.apply(Command::SelectPlaylist { id: "sunday".into() }, 0.).unwrap();
    cue.apply(Command::GoItemId { id: "before".into() }, 1.).unwrap();
    let track = cue.show.segment.as_ref().unwrap().track_run;
    let segment = &mut lib.rundowns[0].segments[0];
    segment.media.as_mut().unwrap().music_volume_percent = Some(65);
    let PlaylistItem::Presentation { display_override, background_path, timing, .. } = &mut segment.after[0].kind else { unreachable!() };
    *display_override = Some(Box::new(CardDisplay {
        look: Look { id: "card:before".into(), name: "Local".into(), entrance: Entrance::Words, ..Default::default() },
        stage: Some(StageLayout { id: "sd".into(), name: "Stage local".into(), ..Default::default() }),
        ..Default::default()
    }));
    *background_path = Some("sky.jpg".into());
    *timing = Some(CardTiming { on_end: MediaEnd::Next, seconds: 13 });
    cue.set_docs(api::Library::from_model(&lib));
    cue.rundown_edited();
    let ahead = cue.ahead(&[Command::Next], 2.).unwrap();
    assert_eq!(cue.telemetry(2.).revised_slide, Some(0));
    assert_eq!(ahead.look_name().as_deref(), Some("Local"));
    assert_eq!(ahead.background(), Some("sky.jpg"));
    assert_eq!(cue.show.background(), None);
    assert_eq!(cue.show.active_entrance(), Entrance::None);
    assert_eq!(cue.advance_at(), Some(5.));
    assert!(!cue.tick(5., None).is_empty());
    assert_eq!(cue.show.index, 1);
    assert_eq!(cue.show.active_entrance(), Entrance::Words);
    assert_eq!(cue.telemetry(5.).revised_slide, None);
    assert_eq!(cue.show.stage_layouts()["stage"], "Stage local");
    assert_eq!(cue.show.background(), Some("sky.jpg"));
    let live = cue.show.segment.as_ref().unwrap();
    assert_eq!((live.started, live.item_started, live.track_run), (1., 1., track));
    assert_eq!(live.media.music_volume_percent, Some(65));
    assert_eq!(live.timing.unwrap().seconds, 13);
    cue.apply(Command::Clear(Layer::Background), 6.).unwrap();
    cue.apply(Command::Previous, 7.).unwrap();
    assert_eq!(cue.show.background(), None, "an unchanged backdrop stays cleared");
    assert_eq!(cue.advance_at(), Some(20.));
    let PlaylistItem::Presentation { display_override, .. } = &mut lib.rundowns[0].segments[0].after[0].kind else { unreachable!() };
    *display_override = None;
    cue.set_docs(api::Library::from_model(&lib));
    cue.rundown_edited();
    cue.apply(Command::GoSlideIn { presentation_id: "song".into(), item_id: "before".into(), index: 0 }, 8.).unwrap();
    assert_eq!(cue.show.active_entrance(), Entrance::None);
    assert_ne!(cue.show.look_name().as_deref(), Some("Local"));
    assert!(!cue.show.stage_layouts().contains_key("stage"));
}

#[test]
fn remote_deck_step_uses_the_saved_design_but_keeps_its_own_boundaries() {
    let mut lib = service();
    let mut cue = first(&lib);
    let nav = navigation(&cue);
    let PlaylistItem::Presentation { display_override, .. } = &mut lib.rundowns[0].segments[1].after[0].kind else { unreachable!() };
    let mut style = engine::model::CardDisplay::default();
    style.look.name = "Sermon".into();
    *display_override = Some(Box::new(style));
    cue.set_docs(api::Library::from_model(&lib));
    cue.rundown_edited();
    cue.apply(step(&nav.token, 0, false), 2.).unwrap();
    assert_eq!(cue.show.look_name().as_deref(), Some("Sermon"));
    assert_eq!(cue.show.current().unwrap().id, "deck-3");
    assert!(cue.apply(step(&nav.token, 2, false), 3.).is_err());
}

#[test]
fn pptx_autosave_holds_the_live_frame_and_keeps_speaker_navigation() {
    let mut lib = service();
    let source = lib.presentations[0].deck.as_mut().unwrap();
    source.file = "sermon.pptx".into();
    source.editable_source = true;
    source.pictures = DeckPictures::Renderer;
    let mut cue = first(&lib);
    let token = navigation(&cue).token;
    let live = cue.show.on_air().unwrap().clone();
    let mut docs = api::Library::from_model(&lib);
    for revision in 1..=2 {
        let doc = &mut lib.presentations[0];
        for slide in &mut doc.groups[0].slides {
            let Element::Image { path, .. } = slide.elements.last_mut().unwrap() else { unreachable!() };
            *path = format!("edited-{revision}.png");
        }
        let edit = pb::EditPresentation {
            id: doc.id.clone(), base_revision: revision,
            ops: vec![pb::PresentationOp { op: Some(pb::presentation_op::Op::Replace(api::convert::presentation(doc))) }],
            ..Default::default()
        };
        docs.apply_presentation_if(&edit, None, |_| true).unwrap();
        cue.commit_docs(docs.clone(), &api::Command::EditPresentation(edit));
        assert_eq!(cue.show.on_air(), Some(&live));
        assert_eq!(navigation(&cue).token, token);
    }
    cue.apply(step(&token, 0, false), 2.).unwrap();
    assert_eq!(cue.show.current().unwrap().id, "deck-3");
    assert_eq!(cue.show.revision, 3);
    assert_eq!(cue.show.current().unwrap().elements, lib.presentations[0].groups[0].slides[3].elements);
}

fn step(token: &str, from_slide: u32, previous: bool) -> Command {
    let wire = pb::LiveCommand { expected: None, cmd: Some(pb::live_command::Cmd::DeckStep(pb::DeckStep {
        token: token.into(), from_slide, previous,
    })) };
    let command = pb::LiveCommand::decode(wire.encode_to_vec().as_slice()).unwrap();
    assert_eq!(command, wire);
    crate::control::command(command.cmd.unwrap()).unwrap()
}

fn navigation(cue: &Cue) -> pb::DeckNavigation {
    let state = crate::control::telemetry(cue.telemetry(1.), 1, 1., 0, &[], Default::default());
    let wire = pb::Telemetry::decode(state.encode_to_vec().as_slice()).unwrap();
    assert!(wire.deck_boundary);
    wire.deck_navigation.unwrap()
}

#[test]
fn canva_revision_keeps_the_live_page_and_remote_after_an_extra_build() {
    let mut lib = service();
    let deck = &mut lib.presentations[0];
    deck.id = "canva-example".into();
    deck.deck.as_mut().unwrap().pictures = DeckPictures::Canva;
    for (i, s) in deck.groups[0].slides.iter_mut().enumerate() {
        s.id = format!("canva-example-s{}", i+1);
        s.label = (i+1).to_string();
        s.enabled = true;
    }
    let mut docs = api::Library::from_model(&lib);
    let mut cue = Cue::new(&lib, docs.clone(), Some("canva-example")).unwrap();
    let token = navigation(&cue).token;
    cue.apply(step(&token, 0, false), 1.).unwrap();
    let mut next = lib.presentations[0].clone();
    for (i, s) in next.groups[0].slides.iter_mut().enumerate() {
        s.label = ["1", "1.1", "2", "3", "4"][i].into();
    }
    let edit = pb::EditPresentation {
        id: next.id.clone(), base_revision: 1,
        ops: vec![pb::PresentationOp { op: Some(pb::presentation_op::Op::Replace(
            api::convert::presentation(&next))) }], ..Default::default()
    };
    docs.apply_presentation(&edit).unwrap();
    assert!(docs.apply_presentation(&edit).is_err());
    cue.commit_docs(docs, &api::Command::EditPresentation(edit));
    let after = navigation(&cue);
    assert_eq!((after.page, after.pages, cue.show.index), (2, 4, 2));
    assert_eq!(after.token, token);
    assert!(cue.apply(step(&token, 1, false), 2.).is_err());
    cue.apply(step(&token, 2, false), 3.).unwrap();
    assert_eq!(navigation(&cue).page, 3);
}

#[test]
fn canva_clicks_keep_the_public_page_and_skip_stale_transitions() {
    let mut lib = service();
    let deck = &mut lib.presentations[0];
    deck.deck.as_mut().unwrap().pictures = DeckPictures::Canva;
    for (i, s) in deck.groups[0].slides.iter_mut().enumerate() {
        s.id = format!("canva-example-s{}", i+1);
        s.label = ["1", "1.1", "2", "3", "4"][i].into();
    }
    let mut cue = Cue::new(&lib, api::Library::from_model(&lib), Some("deck")).unwrap();
    let nav = navigation(&cue);
    assert_eq!((nav.page, nav.pages), (1, 4));
    cue.apply(step(&nav.token, 0, false), 1.).unwrap();
    assert_eq!(navigation(&cue).page, 1);
    cue.apply(step(&nav.token, 1, false), 2.).unwrap();
    assert_eq!(navigation(&cue).page, 3);
    let slides = &lib.presentations[0].groups[0].slides;
    use crate::import::canva::plays_after;
    assert!(plays_after(&slides[1], Some(&slides[0])));
    assert!(!plays_after(&slides[3], Some(&slides[1])));
    assert!(!plays_after(&slides[1], Some(&slides[3])));
    assert!(!plays_after(&slides[1], None));
}

#[test]
fn manual_picture_sequences_are_limited_to_one_presentation() {
    let mut lib = service();
    let deck = &mut lib.presentations[0];
    deck.library = "PPT".into();
    deck.deck = None;
    for s in &mut deck.groups[0].slides { s.elements.retain(|e| matches!(e, Element::Image { .. })); }
    let mut cue = first(&lib);
    let nav = navigation(&cue);
    cue.apply(step(&nav.token, 0, false), 1.).unwrap();
    assert_eq!(navigation(&cue).next, None);
    assert!(cue.apply(step(&nav.token, 2, false), 2.).is_err());
    lib.presentations[0].groups[0].slides[3].completion = Some(Completion { target: CompletionTarget::Next, seconds: 2. });
    assert!(first(&lib).telemetry(1.).deck_navigation.is_none());
}

#[test]
fn library_membership_controls_native_slides_and_stays_inside_the_live_card() {
    let mut lib = service();
    let source = &mut lib.presentations[0];
    source.deck = None;
    source.library = "PPT".into();
    let slides = &mut source.groups[0].slides;
    slides[1].elements = vec![Element::Text(engine::model::TextBox { text: "Opening".into(), ..Default::default() })];
    slides[3].elements.push(Element::Shape { name: "Title".into(), rect: [0., 0., 50., 50.], color: [1.; 4], style: None });
    let mut cue = first(&lib);
    let nav = navigation(&cue);
    assert_eq!(nav.next, Some(2));
    cue.apply(step(&nav.token, 0, false), 2.).unwrap();
    assert_eq!(navigation(&cue).previous, Some(0));
    assert!(cue.apply(step(&nav.token, 2, false), 3.).is_err());
    cue.apply(Command::GoItemId { id: "last".into() }, 4.).unwrap();
    let single = navigation(&cue);
    assert_eq!((single.next, single.previous), (None, None));
    assert!(cue.apply(step(&single.token, 0, true), 5.).is_err());
    lib.presentations[0].groups[0].slides[3].actions.push(Action::Timer { name: "Service".into() });
    assert!(navigation(&first(&lib)).next.is_none());
    for category in ["Song", "Liturgi", "Ayat", "Teks rundown"] {
        lib.presentations[0].library = category.into();
        assert!(first(&lib).telemetry(1.).deck_navigation.is_none());
    }
}

#[test]
fn standalone_deck_rejects_an_old_position_after_returning_to_the_same_page() {
    let lib = service();
    let mut cue = Cue::new(&lib, api::Library::from_model(&lib), Some("deck")).unwrap();
    cue.refresh_stage_next(1.);
    let pos = cue.telemetry(1.).cue_preview.unwrap().position;
    let guard = pb::RundownTarget { from_position: Some(pos), ..Default::default() };
    let token = navigation(&cue).token;
    let guarded = |action| Command::AtRundown { expected: guard.clone(), action: Box::new(action) };
    assert!(cue.apply(guarded(Command::Next), 1.).is_err());
    let old = guarded(step(&token, 0, false));
    cue.apply(old.clone(), 1.).unwrap();
    cue.apply(step(&token, 1, true), 2.).unwrap();
    assert_eq!(navigation(&cue).token, token);
    assert!(cue.apply(old, 3.).is_err());
    assert_eq!(cue.show.index, 0);
}

#[test]
fn image_only_deck_steps_are_conditional_and_do_not_follow_the_operator_preview() {
    let lib = service();
    let start = || Cue::new(&lib, api::Library::from_model(&lib), Some("deck")).unwrap();
    let mut cue = start();
    let nav = navigation(&cue);
    assert_eq!((nav.previous, nav.next), (None, Some(1)));
    assert!(!nav.token.is_empty());
    assert_ne!(navigation(&start()).token, nav.token);
    let old = step(&nav.token, 0, false);
    assert!(cue.apply(step("wrong", 0, false), 1.).is_err());
    assert!(cue.apply(step(&nav.token, 0, true), 1.).is_err());
    cue.ahead(&[Command::GoSlide { presentation_id: "song".into(), item: None, index: 1 }], 1.).unwrap();
    cue.apply(old.clone(), 1.).unwrap();
    assert!(cue.apply(old.clone(), 2.).is_err());
    assert_eq!(cue.show.index, 1);
    let second = navigation(&cue);
    assert_eq!((second.previous, second.next), (Some(0), Some(3)));
    assert_eq!(second.token, nav.token);
    cue.apply(step(&nav.token, 1, true), 3.).unwrap();
    cue.apply(Command::Clear(Layer::Slide), 4.).unwrap();
    assert!(cue.telemetry(4.).deck_navigation.is_none());
    assert!(cue.apply(old.clone(), 4.).is_err());
    cue.apply(Command::Undo, 5.).unwrap();
    assert_ne!(navigation(&cue).token, nav.token);
    assert!(cue.apply(old, 6.).is_err());
}

#[test]
fn a_rundown_can_reorder_pages_before_a_clip_without_editing_the_shared_deck() {
    let mut lib = service();
    let PlaylistItem::Presentation { slide_range: Some(range), .. } =
        &mut lib.rundowns[0].segments[1].after[0].kind else { panic!() };
    range.slide_order = [3, 1, 0, 2, 4].map(|i| format!("deck-{i}")).to_vec();
    range.first_slide_id = Some("deck-3".into());
    range.last_slide_id = Some("deck-1".into());
    let mut cue = first(&lib);
    let nav = navigation(&cue);
    assert_eq!((nav.page, nav.pages, nav.next), (4, 5, Some(1)));
    cue.apply(step(&nav.token, 0, false), 2.).unwrap();
    assert_eq!(cue.show.current().unwrap().id, "deck-1");
    assert!(navigation(&cue).next.is_none());
    assert_eq!(cue.show.presentation.groups[0].slides[0].id, "deck-0");
    cue.apply(Command::Next, 3.).unwrap();
    assert_eq!(cue.item_id.as_deref(), Some("clip"));
}

#[test]
fn speaker_stops_at_the_card_and_operator_stops_at_the_segment_in_both_directions() {
    let mut cue = first(&service());
    let nav = navigation(&cue);
    assert_eq!((nav.previous, nav.next), (None, Some(2)));
    assert!(cue.apply(Command::Previous, 2.).is_err());
    assert!(cue.apply(Command::PreviousItem, 2.).is_err());
    cue.apply(step(&nav.token, 0, false), 3.).unwrap();
    assert_eq!(cue.show.current().unwrap().id, "deck-3");
    assert!(cue.apply(step(&nav.token, 2, false), 4.).is_err());
    cue.apply(Command::Next, 5.).unwrap();
    assert_eq!(cue.item_id.as_deref(), Some("clip"));
    assert!(cue.telemetry(5.).deck_boundary);
    assert!(cue.telemetry(5.).deck_navigation.is_none());
    cue.apply(Command::NextItem, 6.).unwrap();
    let last = navigation(&cue);
    assert_eq!((last.previous, last.next), (None, None));
    assert_ne!(last.token, nav.token);
    assert_eq!((last.page, last.pages), (5, 5));
    assert!(cue.apply(step(&nav.token, 0, false), 7.).is_err());
    assert!(cue.apply(Command::Next, 8.).is_err());
    assert!(cue.apply(Command::NextItem, 9.).is_err());
    cue.apply(Command::Previous, 10.).unwrap();
    cue.apply(Command::PreviousItem, 11.).unwrap();
    assert_ne!(navigation(&cue).token, nav.token);
    cue.apply(Command::GoItemId { id: "after".into() }, 12.).unwrap();
    assert!(!cue.telemetry(12.).deck_boundary);
    assert!(cue.telemetry(12.).deck_navigation.is_none());
    cue.apply(Command::Next, 13.).unwrap();
    assert_eq!(cue.show.index, 1);
}

fn correct_first_card(lib: &mut Library) {
    let mut copy = lib.presentations[0].clone();
    copy.id = "revision".into();
    copy.deck.as_mut().unwrap().original_id = "deck".into();
    for (i, slide) in copy.groups[0].slides.iter_mut().enumerate() {
        slide.id = format!("revision-{i}");
    }
    lib.presentations.push(copy);
    lib.rundowns[0].segments[1].after[0] = part("first", "revision", Some(SlideRange {
        first_slide_id: Some("revision-1".into()), last_slide_id: Some("revision-3".into()), ..Default::default()
    }));
}

#[test]
fn a_corrected_copy_follows_next_repeat_and_previous_inside_the_confirmed_page_range() {
    let mut lib = service();
    let mut cue = first(&lib);
    let visit = navigation(&cue);
    let started = cue.show.segment.as_ref().unwrap().started;
    correct_first_card(&mut lib);
    cue.set_docs(api::Library::from_model(&lib));
    cue.rundown_edited();
    assert_eq!(cue.show.current().unwrap().id, "deck-1");
    assert_eq!(cue.telemetry(2.).deck_copy_id, "revision");
    assert!(cue.apply(step(&visit.token, 0, false), 2.).is_err());
    assert_eq!(cue.ahead(&[Command::Next], 3.).unwrap().current().unwrap().id, "revision-3");
    let mut repeat = cue.clone();
    repeat.apply(Command::GoSlideIn { presentation_id: "deck".into(), item_id: "first".into(), index: 0 }, 3.).unwrap();
    assert_eq!(repeat.show.current().unwrap().id, "revision-1");
    cue.apply(Command::Next, 3.).unwrap();
    assert_eq!(cue.show.current().unwrap().id, "revision-3");
    assert_eq!(cue.show.segment.as_ref().unwrap().started, started);
    assert_ne!(navigation(&cue).token, visit.token);
    assert!(cue.telemetry(3.).deck_copy_id.is_empty());
    cue.apply(Command::Previous, 4.).unwrap();
    assert_eq!(cue.show.current().unwrap().id, "revision-1");
}

#[test]
fn equal_filenames_and_changed_ranges_do_not_identify_the_same_pages() {
    for change in 0..4 {
        let mut lib = service();
        let mut cue = first(&lib);
        correct_first_card(&mut lib);
        match change {
            0 => lib.presentations.last_mut().unwrap().deck.as_mut().unwrap().original_id.clear(),
            1 => lib.presentations.last_mut().unwrap().groups[0].slides[2].enabled = true,
            2 => lib.rundowns[0].segments[1].after[0] = part("first", "revision", None),
            _ => {
                cue.set_docs(api::Library::from_model(&lib));
                cue.apply(Command::StartOver, 2.).unwrap();
            }
        }
        cue.set_docs(api::Library::from_model(&lib));
        assert!(cue.telemetry(3.).deck_copy_id.is_empty());
        if change < 3 {
            assert_eq!(cue.apply(Command::Next, 3.).unwrap_err(), STALE_TARGET);
            assert_eq!(cue.apply(Command::Previous, 4.).unwrap_err(), STALE_TARGET);
        }
        assert_eq!(cue.show.current().unwrap().id, "deck-1");
    }
}

#[test]
fn unrelated_edits_keep_the_visit_and_deck_revisions_invalidate_it() {
    let lib = service();
    let mut cue = first(&lib);
    let nav = navigation(&cue);
    let mut docs = cue.docs.clone();
    let mut service = docs.rundown_pb(docs.rundown("sunday").unwrap());
    service.segments[1].items[0].operator_note = "Presenter on the left".into();
    let mut video = service.segments[1].items[1].clone();
    video.id = "new-video".into();
    service.segments[0].items.push(video);
    docs.apply_rundown(&pb::EditRundown {
        id: "sunday".into(), base_revision: 1,
        change: Some(pb::edit_rundown::Change::Replace(service)), ..Default::default()
    }).unwrap();
    let revise = |id: &str, slide: &str| pb::EditPresentation {
        id: id.into(), base_revision: 1,
        ops: vec![pb::PresentationOp { op: Some(pb::presentation_op::Op::SetSlideEnabled(
            pb::SlideEnabled { slide_id: slide.into(), enabled: false },
        )) }], ..Default::default()
    };
    docs.apply_presentation(&revise("song", "song-1")).unwrap();
    cue.set_docs(docs.clone());
    cue.rundown_edited();
    assert_eq!(cue.item, Some(2));
    assert_eq!(navigation(&cue), nav);
    docs.apply_presentation(&revise("deck", "deck-3")).unwrap();
    cue.set_docs(docs);
    assert_ne!(navigation(&cue).token, nav.token);
    assert_eq!(navigation(&cue).next, None);
    assert!(cue.apply(step(&nav.token, 0, false), 2.).is_err());
}

#[test]
fn removal_replacement_and_order_changes_revoke_a_visit_even_while_the_picture_is_held() {
    for edit in 0..4 {
        let mut lib = service();
        let mut cue = first(&lib);
        let nav = navigation(&cue);
        let cards = &mut lib.rundowns[0].segments[1].after;
        match edit {
            0 => { cards.remove(0); }
            1 => cards[0] = part("first", "song", None),
            2 => cards[0] = part("first", "deck", None),
            _ => if let PlaylistItem::Presentation { group_order, .. } = &mut cards[0].kind {
                group_order.push("deck-g".into());
            },
        }
        cue.set_docs(api::Library::from_model(&lib));
        cue.rundown_edited();
        assert!(cue.telemetry(2.).deck_navigation.is_none());
        assert!(cue.apply(step(&nav.token, 0, false), 2.).is_err());
        assert_eq!(cue.show.current().unwrap().id, "deck-1");
    }
}

#[test]
fn repeated_legacy_items_get_distinct_visits_and_require_an_explicit_take() {
    let mut lib = service();
    let deck = lib.presentations[0].deck.as_mut().unwrap();
    deck.file = "sermon.pptx".into();
    deck.pictures = DeckPictures::PowerPoint;
    let card = part("same", "deck", Some(SlideRange {
        last_slide_id: Some("deck-0".into()), ..Default::default()
    })).kind;
    lib.playlists.push(PlaylistNode {
        id: "list".into(), name: "List".into(), children: vec![], items: vec![card.clone(), card],
    });
    let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
    cue.apply(Command::SelectPlaylist { id: "list".into() }, 0.).unwrap();
    cue.apply(Command::GoItem { index: 0 }, 1.).unwrap();
    let first = navigation(&cue);
    cue.apply(Command::SelectPlaylist { id: "list".into() }, 1.5).unwrap();
    assert_eq!(cue.item, Some(0));
    assert_eq!(navigation(&cue).token, first.token);
    assert!(cue.apply(Command::Next, 2.).is_err());
    assert!(cue.apply(Command::NextItem, 2.).is_err());
    cue.apply(Command::GoItem { index: 1 }, 3.).unwrap();
    assert_ne!(navigation(&cue).token, first.token);
    assert!(cue.apply(Command::Previous, 4.).is_err());
    assert!(cue.apply(Command::PreviousItem, 4.).is_err());
    cue.apply(Command::StartOver, 5.).unwrap();
    assert!(cue.telemetry(5.).deck_navigation.is_none());
    cue.apply(Command::Next, 6.).unwrap();
    assert_ne!(navigation(&cue).token, first.token);
}

#[test]
fn automatic_cards_and_an_automatic_neighbor_are_not_remote_targets() {
    let mut lib = service();
    lib.rundowns[0].segments[1].media = Some(SegmentMedia {
        advance: Some(true), seconds: 2, ..Default::default()
    });
    let mut cue = first(&lib);
    assert!(cue.telemetry(1.).deck_navigation.is_none());
    assert!(!cue.telemetry(1.).deck_boundary, "no speaker steps through a deck that plays by itself");
    cue.apply(Command::GoItemId { id: "last".into() }, 2.).unwrap();
    // Even a target saved before a segment change cannot leak into the next segment.
    cue.show.segment.as_mut().unwrap().next = Some("after".into());
    assert!(cue.tick(10., None).is_empty());
    assert_eq!(cue.item_id.as_deref(), Some("last"));
    lib.presentations[0].groups[0].slides[1].completion = Some(Completion {
        target: CompletionTarget::Next, seconds: 2.,
    });
    let mut cue = Cue::new(&lib, api::Library::from_model(&lib), Some("deck")).unwrap();
    let nav = navigation(&cue);
    assert!(nav.next.is_none());
    assert!(cue.apply(step(&nav.token, 0, false), 1.).is_err());
    cue.apply(Command::Next, 2.).unwrap();
    assert!(cue.telemetry(2.).deck_navigation.is_none());
}

#[test]
fn a_disabled_or_removed_card_does_not_let_a_clip_skip_to_the_next_segment() {
    for edit in 0..4 {
        let mut lib = service();
        let mut cue = first(&lib);
        cue.apply(Command::GoItemId { id: "clip".into() }, 2.).unwrap();
        let cards = &mut lib.rundowns[0].segments[1].after;
        match edit {
            0 => { cards.pop(); }
            1 => { cards.remove(1); } // the clip itself was removed
            2 => cards.retain(|c| c.id == "clip"),
            _ => lib.presentations[0].groups[0].slides[4].enabled = false,
        }
        cue.set_docs(api::Library::from_model(&lib));
        cue.rundown_edited();
        assert!(cue.telemetry(3.).deck_boundary);
        assert!(cue.ahead(&[Command::Next], 3.).is_err());
        assert!(cue.apply(Command::Next, 3.).is_err());
        assert!(cue.apply(Command::NextItem, 3.).is_err());
        assert_eq!(cue.item_id.as_deref(), Some("clip"));
        cue.apply(Command::GoItemId { id: "after".into() }, 4.).unwrap();
        assert!(!cue.telemetry(4.).deck_boundary);
    }
}

#[test]
fn a_legacy_ppt_library_protects_the_operator_without_arming_a_speaker_remote() {
    let mut lib = service();
    let legacy = &mut lib.presentations[0];
    legacy.library = "PPT".into();
    legacy.deck = None;
    legacy.groups[0].slides.truncate(1);
    legacy.groups[0].slides[0].completion = Some(Completion { target: CompletionTarget::Next, seconds: 1. });
    lib.playlists.push(PlaylistNode {
        id: "legacy".into(), name: "Legacy".into(), children: vec![],
        items: vec![part("a", "song", None).kind, part("b", "deck", None).kind, part("c", "song", None).kind],
    });
    let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
    cue.apply(Command::SelectPlaylist { id: "legacy".into() }, 0.).unwrap();
    cue.apply(Command::GoItem { index: 1 }, 1.).unwrap();
    let on_air = cue.telemetry(1.);
    assert!(on_air.deck_boundary);
    assert!(on_air.deck_navigation.is_none());
    assert!(on_air.advance_at.is_none());
    assert!(cue.tick(4., None).is_empty());
    for command in [Command::Next, Command::Previous, Command::NextItem, Command::PreviousItem] {
        assert!(cue.apply(command, 5.).is_err());
        assert_eq!(cue.item, Some(1));
    }
    cue.apply(Command::GoItem { index: 2 }, 6.).unwrap();
    assert!(!cue.telemetry(6.).deck_boundary);
}

#[test]
fn confirmed_resume_and_host_titles_follow_the_held_card_and_manual_boundary() {
    let mut lib = service();
    lib.rundowns[0].segments[1].after[0].plan.planning_title = "Sunday message".into();
    let mut revised = lib.presentations[0].clone();
    revised.id = "revision".into();
    lib.presentations.push(revised);
    let mut cue = first(&lib);
    cue.refresh_stage_next(1.);
    assert_eq!(cue.show.stage_title.as_deref(), Some("Sunday message"));
    assert_eq!(cue.show.next_title, "Interview");
    let mut copy = lib.clone();
    copy.rundowns[0].segments[1].after[0] = part("first", "revision", None);
    let replacement = api::Library::from_model(&copy).rundowns().remove(0);
    let edit = pb::EditRundown { id: "sunday".into(),
        change: Some(pb::edit_rundown::Change::Replace(replacement)), ..Default::default() };
    assert!(!cue.changes_live_range(&edit));
    let mut holding = cue.clone();
    holding.set_docs(api::Library::from_model(&copy));
    holding.rundown_edited();
    assert_eq!(holding.show.presentation.id, "deck");
    assert!(holding.telemetry(1.).deck_navigation.is_none());
    holding.apply(Command::GoItemId { id: "first".into() }, 2.).unwrap();
    assert_eq!(holding.show.presentation.id, "revision");
    cue.checkpoint(400);
    cue.checkpoint(500);
    let (id, progress) = cue.progress().unwrap();
    let point = progress.resume.as_ref().unwrap();
    assert_eq!(point.confirmed_ms, 400);
    assert_eq!((&*point.segment_id, &*point.slide_id, point.index, point.occurrence), ("sermon", "deck-1", 0, 1));
    let mut docs = api::Library::from_model(&lib);
    assert!(docs.set_progress(&id, &progress));
    let mark = docs.rundowns().remove(0).progress.unwrap().resume.unwrap();
    assert_eq!(mark.slide_id, "deck-1");
    let mut disk = lib.clone();
    disk.rundowns[0].progress = progress.clone();
    disk.rundowns[0].progress.resume.as_mut().unwrap().revision = 12;
    let revision = |library: &Library| api::Library::from_model(library)
        .rundowns().remove(0).progress.unwrap().resume.unwrap().revision;
    assert_eq!(revision(&disk), 1);
    disk.presentations[0].groups[0].slides[1].elements.clear();
    assert_eq!(revision(&disk), 0, "changed slide with a reused id");
    let mut reopened = Cue::new(&lib, docs, None).unwrap();
    reopened.apply(Command::SelectPlaylist { id }, 2.).unwrap();
    assert!(reopened.show.on_air().is_none());
    assert_eq!(reopened.progress().unwrap().1.resume, progress.resume);
    cue.apply(Command::Next, 2.).unwrap();
    cue.checkpoint(600);
    assert_eq!(cue.progress().unwrap().1.resume.unwrap().slide_id, "deck-3");
    cue.apply(Command::Next, 3.).unwrap();
    cue.checkpoint(700);
    assert!(cue.progress().unwrap().1.resume.is_none(), "a clip must not play on recovery");
    cue.apply(Command::NextItem, 4.).unwrap();
    cue.refresh_stage_next(4.);
    assert!(cue.show.next_title.is_empty(), "the closing segment is beyond the manual stop");
    cue.checkpoint(800);
    cue.apply(Command::Clear(Layer::All), 5.).unwrap();
    assert!(cue.progress().unwrap().1.resume.is_none());
}

#[test]
fn a_crash_puts_only_the_last_slide_of_that_run_back_on_air() {
    let mut lib = service();
    lib.screens.push(engine::model::Screen { id: "cast".into(), output: "ndi:Broadcast".into(), ..Default::default() });
    let mut cue = first(&lib);
    cue.apply(Command::SetOutputVisible { screen_id: "cast".into(), visible: false }, 1.5).unwrap();
    cue.apply(Command::Next, 2.).unwrap();
    cue.checkpoint(500);
    lib.rundowns[0].progress = cue.progress().unwrap().1;
    let restart = |lib: &Library| Cue::new(lib, api::Library::from_model(lib), None).unwrap();
    let mut again = restart(&lib);
    assert!(again.take_again(501, 0.).is_err(), "a page from an earlier run stays off");
    assert!(again.show.on_air().is_none());
    again.take_again(400, 0.).unwrap();
    assert_eq!(again.show.output_opacity("cast", 0.), 0., "the first frame must already be hidden");
    assert_eq!(again.show.on_air().unwrap().id, "deck-3");
    assert_eq!(again.item_id, cue.item_id);
    again.checkpoint(900);
    assert_eq!(again.progress().unwrap().1.resume.unwrap().confirmed_ms, 900);

    let mut changed = lib.clone();
    changed.presentations[0].groups[0].slides.iter_mut().for_each(|s| s.elements.clear());
    assert!(restart(&changed).take_again(400, 0.).is_err(), "the slide changed");
    let mut changed = lib.clone();
    changed.rundowns[0].segments[1].id = "another-sermon".into();
    assert!(restart(&changed).take_again(400, 0.).is_err(), "the card moved to another segment");
    let mut changed = lib.clone();
    changed.rundowns[0].archived = true;
    assert!(restart(&changed).take_again(400, 0.).is_err(), "the service was archived");
    let mut changed = lib.clone();
    changed.rundowns[0].progress.skipped.push("first".into());
    assert!(restart(&changed).take_again(400, 0.).is_err(), "the card was skipped");
    let mut changed = lib.clone();
    changed.rundowns[0].progress.resume.as_mut().unwrap().occurrence += 1;
    assert!(restart(&changed).take_again(400, 0.).is_err(), "another repetition");
    cue.apply(Command::Clear(Layer::All), 3.).unwrap();
    cue.checkpoint(600);
    lib.rundowns[0].progress = cue.progress().unwrap().1;
    assert!(restart(&lib).take_again(400, 0.).is_err(), "the screens were cleared");
}

#[test]
fn a_standalone_take_retires_the_last_rundown_picture_even_while_browsing() {
    let mut lib = service();
    lib.rundowns.push(Rundown { id: "evening".into(), ..lib.rundowns[0].clone() });
    let mut cue = first(&lib);
    let mut docs = cue.docs.clone();
    let mut last = None;
    cue.save_progress(&mut docs, &mut last, 1000);
    cue.set_docs(docs.clone());
    cue.apply(Command::SelectPlaylist { id: "evening".into() }, 2.).unwrap();
    cue.apply(Command::GoSlide { presentation_id: "song".into(), index: 1, item: None }, 3.).unwrap();
    assert_eq!(cue.live_rundown(), None);
    cue.save_progress(&mut docs, &mut last, 3000);
    assert!(docs.last_on_air().is_none());
    assert_eq!(docs.rundown("sunday").unwrap().doc.progress.item.as_deref(), Some("first"));
}

#[test]
fn a_crash_brings_the_lyric_column_back_and_the_next_cue_rolls_it() {
    use engine::model::{Entrance, Look, ScreenLook, TextBox};
    let screen = engine::model::Screen { id: "led".into(), name: "LED".into(), width: 1920, height: 1080, ..Default::default() };
    let look = |name: &str, entrance| Look {
        id: name.into(), name: name.into(), entrance,
        screens: vec![ScreenLook { screen_id: "led".into(), foreground: true, ..Default::default() }], ..Default::default()
    };
    let mut song = presentation("song", 5);
    song.library = "Song".into();
    for (slide, word) in song.groups[0].slides.iter_mut().zip(["one", "two", "three", "four", "five"]) {
        slide.elements.push(Element::Text(TextBox {
            text: word.into(), rect: [96., 240., 1728., 600.], size: 90., color: [1.; 4], ..Default::default()
        }));
    }
    let mut r = renderer::Renderer::new(include_bytes!("../../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
    // The preset came by itself, or the operator picked it during the song.
    for picked in [false, true] {
        let mut lib = service();
        lib.screens = vec![screen.clone()];
        lib.presentations[1] = song.clone();
        lib.looks = if picked { vec![look("plain", Entrance::None), look("roll", Entrance::Carousel)] }
            else { vec![look("roll", Entrance::Carousel)] };
        let start = |lib: &Library| Cue::new(lib, api::Library::from_model(lib), None).unwrap();
        let mut cue = start(&lib);
        cue.apply(Command::SelectPlaylist { id: "sunday".into() }, 0.).unwrap();
        cue.apply(Command::GoItemId { id: "before".into() }, 1.).unwrap();
        if picked { cue.apply(Command::SetLook { name: "roll".into() }, 1.5).unwrap(); }
        cue.apply(Command::Next, 2.).unwrap();
        cue.checkpoint(500);
        lib.rundowns[0].progress = cue.progress().unwrap().1;

        let mut again = start(&lib);
        again.take_again(400, 0.).unwrap();
        let mut cache = crate::show::Cache::default();
        // The place and the opacity of each lyric, from top to bottom.
        let mut column = |cue: &Cue, now: f64| {
            let mut rows: Vec<_> = crate::show::frame(&cue.show, &screen, now, 60., &mut cache, &mut r).column.iter()
                .map(|v| (v.rows[0], v.opacity[0].max(v.opacity[1]))).collect();
            rows.sort_by(|a, b| a.0.total_cmp(&b.0));
            rows
        };
        column(&again, 0.1);
        let still = column(&again, 5.);
        assert_eq!(still.len(), 3, "picked: {picked}, {still:?}");
        again.apply(Command::Next, 10.).unwrap();
        column(&again, 10.);
        let moving = column(&again, 10.2);
        let lyric = moving.iter().find(|v| v.0 < still[2].0 && v.0 > still[1].0);
        assert!(lyric.is_some_and(|v| v.1 > still[2].1), "picked: {picked}, {still:?} {moving:?}");
    }
}

#[test]
fn a_saved_clip_in_another_service_is_not_the_song_on_stage() {
    let mut lib = service();
    let mut evening = Rundown { id: "evening".into(), ..lib.rundowns[0].clone() };
    for item in &mut evening.segments[1].after {
        item.plan.sequence_id = "talk".into();
    }
    evening.progress.item = Some("clip".into());
    lib.rundowns.push(evening);
    lib.rundowns[0].segments[1].after[1] = part("clip", "song", None);
    let mut cue = first(&lib);
    cue.apply(Command::GoSlideIn {
        item_id: "clip".into(), presentation_id: "song".into(), index: 1,
    }, 2.).unwrap();
    cue.apply(Command::SelectPlaylist { id: "evening".into() }, 3.).unwrap();
    cue.refresh_stage_next(3.);
    assert_eq!(cue.show.presentation.id, "song");
    assert!(cue.show.speaker_video.is_none());
}

#[test]
fn a_held_insert_keeps_the_original_title_duration_and_range_protection() {
    let mut lib = service();
    let cards = &mut lib.rundowns[0].segments[1].after;
    for card in cards.iter_mut() {
        card.plan.sequence_id = "talk".into();
    }
    cards[1].plan.duration_seconds = Some(72);
    cards[1].plan.planning_title = "Sunday interview".into();
    let mut evening = Rundown { id: "evening".into(), ..lib.rundowns[0].clone() };
    evening.progress.item = Some("clip".into());
    evening.segments[1].after[1].plan.duration_seconds = Some(18);
    evening.segments[1].after[1].plan.planning_title = "Evening announcement".into();
    lib.rundowns.push(evening);
    let mut cue = first(&lib);
    cue.apply(Command::GoItemId { id: "clip".into() }, 2.).unwrap();
    cue.apply(Command::SelectPlaylist { id: "evening".into() }, 3.).unwrap();
    cue.refresh_stage_next(3.);
    let reorder = |mut plan: pb::Rundown| {
        plan.segments[1].items.swap(1, 2);
        pb::EditRundown { id: plan.id.clone(),
            change: Some(pb::edit_rundown::Change::Replace(plan)), ..Default::default() }
    };
    for plan in api::Library::from_model(&lib).rundowns() {
        let live = plan.id == "sunday";
        assert_eq!(cue.changes_live_range(&reorder(plan)), live);
    }
    assert_eq!(cue.show.stage_title.as_deref(), Some("Sunday interview"));
    let clip = cue.show.speaker_video.as_ref().unwrap();
    assert!(clip.playing);
    assert_eq!(clip.duration, Some(72));
}

#[test]
fn end_live_guards_the_visit_and_keeps_progress_even_after_clear() {
    let mut lib = service();
    lib.rundowns.push(Rundown { id: "evening".into(), ..lib.rundowns[0].clone() });
    let mut cue = first(&lib);
    let end = |cue: &Cue| {
        let live = cue.show.segment.as_ref().unwrap();
        Command::SegmentControl(pb::SegmentControl {
            rundown_id: live.rundown.clone(), segment_id: live.id.clone(), started: Some(live.started),
            action: pb::segment_control::Action::EndLive as i32,
            rundown_revision: Some(cue.docs.rundown(&live.rundown).unwrap().revision),
            run_change: Some(pb::RunChange {
                item_id: live.item.clone(), item_started: Some(live.item_started), run: cue.run,
                from_position: Some(cue.position), ..Default::default()
            }),
        })
    };
    let old = end(&cue);
    cue.apply(Command::Clear(Layer::All), 2.).unwrap();
    assert!(cue.apply(old, 3.).is_err());
    assert_eq!(cue.live_rundown(), Some("sunday"));
    cue.apply(page_of_last(0), 4.).unwrap();
    assert_eq!(cue.show.segment.as_ref().unwrap().run_started, 1.);
    cue.show.audio = Some("ambient".into());
    cue.checkpoint(4000);
    let mut kept = cue.progress().unwrap().1;
    kept.resume = None;
    cue.show.set_background(Some("morning.jpg".into()));
    cue.apply(Command::Clear(Layer::Background), 4.5).unwrap();
    assert!(cue.show.background_hidden());
    let mut covered = cue.clone();
    covered.apply(Command::Standby(true), 4.6).unwrap();
    assert!(covered.show.standby_on());
    covered.apply(end(&covered), 5.1).unwrap();
    assert!(!covered.show.standby_on(), "standby must not persist after End Live");
    assert!(covered.show.previous_slide().is_none(), "leaving standby cannot reveal the retired slide");
    let finish = end(&cue);
    cue.apply(finish.clone(), 5.).unwrap();
    assert_eq!(cue.live_rundown(), None);
    assert!(cue.show.on_air().is_none() && cue.show.audio.is_none() && cue.deck.is_none());
    assert!(cue.apply(finish, 6.).is_err());
    assert!(cue.apply(Command::Undo, 7.).is_err());
    assert!(cue.apply(Command::GoNumber(1), 7.).is_err(), "a controller must not revive the retired deck");
    cue.apply(Command::ShowBackground, 7.).unwrap();
    assert!(cue.show.background_on_air().is_none(), "an earlier background cannot come back after End Live");
    assert_eq!(cue.progress().unwrap().1, kept);
    cue.refresh_stage_next(7.);
    assert!(!cue.preview.as_ref().unwrap().restore);
    let mut browsing = cue.clone();
    browsing.apply(Command::SelectPlaylist { id: "evening".into() }, 7.).unwrap();
    assert!(browsing.apply(Command::Previous, 7.).is_err());
    browsing.apply(Command::Next, 8.).unwrap();
    assert_eq!(browsing.show.on_air().unwrap().id, "song-0");
    cue.apply(Command::GoItemId { id: "first".into() }, 8.).unwrap();
    assert_eq!(cue.live_rundown(), Some("sunday"));
    assert_eq!(cue.show.segment.as_ref().unwrap().run_started, 8.);
    cue.apply(Command::Clear(Layer::All), 9.).unwrap();
    assert!(cue.restart_position(9.).is_some());
    cue.apply(end(&cue), 10.).unwrap();
    assert_eq!(cue.live_rundown(), None);
    assert_eq!(cue.restart_position(10.), None);
}

#[test]
fn browsing_a_reset_service_does_not_end_a_different_live_run() {
    let mut lib = service();
    let mut evening = Rundown { id: "evening".into(), ..lib.rundowns[0].clone() };
    evening.progress.run = 2;
    lib.rundowns.push(evening);
    let mut cue = first(&lib);
    cue.apply(Command::SelectPlaylist { id: "evening".into() }, 2.).unwrap();
    assert_eq!(cue.live_rundown(), Some("sunday"));
    assert_eq!(cue.confirmed_rundown(), None);
    cue.apply(Command::Next, 3.).unwrap();
    assert_eq!(cue.live_rundown(), Some("evening"));
    cue.apply(Command::StartOver, 4.).unwrap();
    assert_eq!(cue.live_rundown(), None);
    cue.apply(Command::SelectPlaylist { id: "sunday".into() }, 5.).unwrap();
    assert_eq!(cue.live_rundown(), None);
}

#[test]
fn speaker_video_only_appears_at_the_boundary_and_during_the_insert() {
    let mut lib = service();
    for item in &mut lib.rundowns[0].segments[1].after {
        item.plan.sequence_id = "talk".into();
    }
    lib.rundowns[0].segments[1].after[1].plan.duration_seconds = Some(72);
    let mut cue = first(&lib);
    cue.refresh_stage_next(1.);
    assert!(cue.show.speaker_video.is_none());
    cue.apply(Command::Next, 2.).unwrap();
    cue.refresh_stage_next(2.);
    let clip = cue.show.speaker_video.as_ref().unwrap();
    assert_eq!((&*clip.root, &*clip.item, clip.duration, clip.playing), ("first", "clip", Some(72), false));
    cue.apply(Command::Next, 3.).unwrap();
    cue.refresh_stage_next(3.);
    assert!(cue.show.speaker_video.as_ref().unwrap().playing);
    assert!(cue.telemetry(3.).deck_navigation.is_none());
    cue.apply(Command::Next, 4.).unwrap();
    cue.refresh_stage_next(4.);
    assert!(cue.show.speaker_video.is_none());
    assert_eq!(cue.item_id.as_deref(), Some("last"));
}

#[test]
fn one_confirmed_step_per_position_with_real_deck_and_operator_handoff() {
    let mut lib = service();
    let items = &mut lib.rundowns[0].segments[1].after;
    for item in &mut *items { item.plan.sequence_id = "talk".into(); }
    items[1].plan.duration_seconds = Some(72);
    let mut cue = first(&lib);
    cue.refresh_stage_next(1.);
    let p = cue.telemetry(1.).cue_preview.unwrap();
    assert_eq!((p.item_id.as_str(),p.slide), ("first",Some(2)));
    let guard = pb::RundownTarget { rundown_id:"sunday".into(), revision:p.revision, run:1,
        from_position:Some(p.position), ..Default::default() };
    let advance = |expected| Command::AtRundown { expected, action:Box::new(Command::Next) };
    let late = advance(guard.clone());
    let nav = navigation(&cue);
    cue.apply(step(&nav.token,0,false),2.).unwrap();
    assert!(cue.apply(late,2.).is_err());
    cue.refresh_stage_next(2.);
    let clip = cue.telemetry(2.).cue_preview.unwrap();
    assert!(clip.video);
    assert_eq!((clip.item_id.as_str(), clip.seconds),("clip",Some(72)));
    cue.apply(Command::Previous,2.1).unwrap();
    assert!(cue.apply(advance(guard.clone()),2.2).is_err());
    assert_eq!(cue.show.index,0);
    for offset in 0..3 {
        cue.refresh_stage_next(3.);
        let p = cue.telemetry(3.).cue_preview.unwrap();
        cue.apply(advance(pb::RundownTarget {from_position:Some(p.position),..guard.clone()}),3.+offset as f64).unwrap();
        assert_eq!(cue.item_id.as_ref(),Some(&p.item_id));
        assert_eq!(cue.show.index as u32,p.slide.unwrap());
    }
    cue.refresh_stage_next(6.);
    assert!(cue.telemetry(6.).cue_preview.unwrap().slide.is_none());
    assert!(cue.apply(Command::Next,6.).is_err());
}

fn take_reading(cue: &mut Cue) {
    cue.refresh_stage_next(2.);
    let p = cue.telemetry(2.).cue_preview.unwrap();
    cue.apply(Command::AtRundown {
        expected:pb::RundownTarget { rundown_id:"sunday".into(), run:1, revision:p.revision,
            temporary_reading:true, from_position:Some(p.position), ..Default::default() },
        action:Box::new(Command::GoItemId {id:"verse".into()})
    },3.).unwrap();
}

#[test]
fn a_background_card_has_its_own_step_without_a_checkpoint_for_the_previous_song() {
    let mut lib = service();
    let mut background = part("backdrop", "", None);
    background.kind = PlaylistItem::Media {
        name: "Backdrop".into(), path: "background.png".into(), standalone: false,
        display_preset_id: None, display_override: None, playback: None,
    };
    lib.rundowns[0].segments[0].after.extend([background, part("again", "song", None)]);
    let mut cue = first(&lib);
    cue.apply(Command::GoSlideIn { item_id: "before".into(), presentation_id: "song".into(), index: 1 }, 2.).unwrap();
    cue.checkpoint(2000);
    assert!(cue.progress().unwrap().1.resume.is_some());
    cue.refresh_stage_next(2.);
    let before = cue.telemetry(2.).cue_preview.unwrap();
    assert_eq!((before.item_id.as_str(), before.slide), ("backdrop", Some(0)));
    assert!(before.presentation_id.is_empty());
    let advance = |position| Command::AtRundown {
        expected: pb::RundownTarget { rundown_id: "sunday".into(), run: 1, revision: before.revision,
            from_position: Some(position), ..Default::default() },
        action: Box::new(Command::Next),
    };
    cue.apply(advance(before.position), 3.).unwrap();
    assert_eq!(cue.show.current().unwrap().id, "song-1");
    assert!(cue.apply(advance(before.position), 3.).is_err());
    assert_eq!(cue.item_id.as_deref(), Some("backdrop"));
    cue.checkpoint(3000);
    assert!(cue.progress().unwrap().1.resume.is_none());
    cue.refresh_stage_next(3.);
    let after = cue.telemetry(3.).cue_preview.unwrap();
    assert_eq!(after.position, before.position + 1);
    assert_eq!((after.item_id.as_str(), after.slide), ("again", Some(0)));
    cue.apply(advance(after.position), 4.).unwrap();
    cue.checkpoint(4000);
    assert_eq!(cue.progress().unwrap().1.resume.unwrap().slide_id, "song-0");
}

#[test]
fn a_rejected_selection_cannot_erase_the_return_from_a_reading() {
    let mut lib = service();
    lib.presentations.push(presentation("reading", 1));
    lib.rundowns[0].segments[1].after.push(part("verse", "reading", None));
    let mut cue = first(&lib);
    cue.apply(Command::Next, 1.5).unwrap();
    take_reading(&mut cue);
    assert!(cue.apply(Command::SelectPlaylist { id: "gone".into() }, 4.).is_err());
    cue.refresh_stage_next(4.);
    let preview = cue.telemetry(4.).cue_preview.unwrap();
    assert!(preview.returning);
    assert_eq!((preview.return_item_id.as_str(), preview.slide), ("first", Some(2)));
    cue.apply(Command::Next, 5.).unwrap();
    assert_eq!(cue.item_id.as_deref(), Some("first"));
    assert_eq!(cue.show.current().unwrap().id, "deck-3");
}

#[test]
fn a_restart_checks_the_actual_output_before_the_next_preview() {
    let mut cue = first(&service());
    cue.refresh_stage_next(1.);
    let position = cue.telemetry(1.).cue_preview.unwrap().position;
    assert_eq!(cue.restart_position(1.), Some(position));
    cue.apply(Command::Next, 2.).unwrap();
    assert_ne!(cue.restart_position(2.).unwrap(), position);
    cue.apply(Command::Clear(Layer::All), 3.).unwrap();
    cue.refresh_stage_next(3.);
    let cleared = cue.telemetry(3.).cue_preview.unwrap().position;
    assert_eq!(cue.restart_position(3.), Some(cleared));
    cue.apply(Command::StageMessage { text: Some("Wait".into()) }, 4.).unwrap();
    assert!(cue.restart_position(4.).is_some());
}

#[test]
fn a_slide_waiting_for_its_picture_is_not_a_confirmed_frame() {
    let mut cue = first(&service());
    let mut docs = cue.docs.clone();
    let mut last = None;
    cue.save_progress(&mut docs, &mut last, 1000);
    cue.set_docs(docs.clone());
    cue.apply(Command::Next, 2.).unwrap();
    cue.show.drawn(true, 2.);
    cue.save_progress(&mut docs, &mut last, 2000);
    assert!(docs.last_on_air().is_none(), "the new picture has not been drawn yet");
    cue.set_docs(docs.clone());
    cue.show.drawn(false, 2.5);
    cue.save_progress(&mut docs, &mut last, 2500);
    let (_, _, point) = docs.last_on_air().unwrap();
    assert_eq!((point.slide_id.as_str(), point.confirmed_ms), ("deck-3", 2500));
}

#[test]
fn studio_checks_the_preset_of_a_standalone_clip_before_the_take() {
    let mut lib = service();
    let clip = &mut lib.rundowns[0].segments[1].after[1];
    let PlaylistItem::Media { display_preset_id, .. } = &mut clip.kind else { unreachable!() };
    *display_preset_id = Some("clip-look".into());
    assert!(first(&lib).looks_in_use().contains("clip-look"));
}

#[test]
fn a_frame_saves_the_last_visible_slide_and_the_cursor_of_each_service() {
    let mut lib = service();
    lib.rundowns.push(Rundown { id: "evening".into(), ..lib.rundowns[0].clone() });
    let mut cue = first(&lib);
    let mut docs = cue.docs.clone();
    let mut last = None;
    let select = |id: &str| Command::SelectPlaylist { id: id.into() };
    let save = |cue: &mut Cue, docs: &mut api::Library, last: &mut Option<String>, ms| {
        let changes = cue.save_progress(docs, last, ms);
        if !changes.is_empty() { cue.set_docs(docs.clone()); }
        changes
    };
    save(&mut cue, &mut docs, &mut last, 1000);
    // Two clients can both receive a receipt for the same frame.
    cue.apply(Command::GoItemId { id: "before".into() }, 2.).unwrap();
    cue.apply(select("evening"), 2.).unwrap();
    save(&mut cue, &mut docs, &mut last, 2000);
    let sunday = &docs.rundown("sunday").unwrap().doc.progress;
    assert_eq!(sunday.item.as_deref(), Some("before"));
    assert!(sunday.done.iter().any(|id| id == "first"));
    assert_eq!(sunday.resume.as_ref().unwrap().slide_id, "song-0");
    cue.apply(Command::Next, 3.).unwrap();
    save(&mut cue, &mut docs, &mut last, 3000);
    let point = docs.rundown("sunday").unwrap().doc.progress.resume.as_ref().unwrap();
    assert_eq!((point.slide_id.as_str(), point.confirmed_ms), ("song-1", 3000));
    assert!(save(&mut cue, &mut docs, &mut last, 3500).is_empty());
    cue.apply(Command::Clear(Layer::Slide), 4.).unwrap();
    save(&mut cue, &mut docs, &mut last, 4000);
    assert!(docs.rundown("sunday").unwrap().doc.progress.resume.is_none());
    cue.apply(Command::Next, 5.).unwrap();
    save(&mut cue, &mut docs, &mut last, 5000);
    assert!(docs.rundown("sunday").unwrap().doc.progress.resume.is_some());
    // Return to the first service in the same frame that starts the second.
    cue.apply(Command::GoItemId { id: "first".into() }, 6.).unwrap();
    cue.apply(select("sunday"), 6.).unwrap();
    save(&mut cue, &mut docs, &mut last, 6000);
    assert_eq!(last.as_deref(), Some("evening"));
    assert_eq!(cue.item_id.as_deref(), Some("before"));
    assert!(cue.progress().unwrap().1.resume.is_none());
    assert!(docs.rundown("sunday").unwrap().doc.progress.resume.is_none());
    let point = docs.rundown("evening").unwrap().doc.progress.resume.as_ref().unwrap();
    assert_eq!(point.slide_id, "deck-1");
    assert!(save(&mut cue, &mut docs, &mut last, 7000).is_empty());
}

#[test]
fn a_reset_and_round_trip_before_the_writer_runs_cannot_revive_an_earlier_visit() {
    let mut lib = service();
    lib.rundowns.push(Rundown { id: "evening".into(), ..lib.rundowns[0].clone() });
    let mut cue = first(&lib);
    let mut docs = cue.docs.clone();
    let mut last = None;
    cue.save_progress(&mut docs, &mut last, 1000);
    cue.set_docs(docs.clone());
    cue.apply(Command::StartOver, 2.).unwrap();
    for id in ["evening", "sunday"] {
        cue.apply(Command::SelectPlaylist { id: id.into() }, 2.).unwrap();
    }
    assert!(cue.show.start_pending);
    assert_eq!(cue.item_id, None);
    assert_eq!(cue.run, 2);
    cue.save_progress(&mut docs, &mut last, 2000);
    let saved = &docs.rundown("sunday").unwrap().doc.progress;
    assert_eq!(saved.run, 2);
    assert!(saved.item.is_none() && saved.done.is_empty() && saved.resume.is_none());
}

#[test]
fn selecting_the_current_rundown_keeps_the_visit_before_and_after_the_frame_is_saved() {
    let mut lib = service();
    lib.rundowns.push(Rundown { id: "evening".into(), ..lib.rundowns[0].clone() });
    for saved in [false, true] {
        let mut cue = first(&lib);
        let visit = navigation(&cue);
        if saved {
            let mut docs = cue.docs.clone();
            docs.set_progress("sunday", &cue.progress().unwrap().1);
            cue.set_docs(docs);
        }
        cue.apply(Command::SelectPlaylist { id: "sunday".into() }, 2.).unwrap();
        assert_eq!(cue.item_id.as_deref(), Some("first"));
        assert_eq!(navigation(&cue).token, visit.token);
        cue.apply(step(&visit.token, 0, false), 3.).unwrap();
        assert_eq!(cue.show.current().unwrap().id, "deck-3");
        cue.apply(Command::SelectPlaylist { id: "evening".into() }, 4.).unwrap();
        assert!(cue.telemetry(4.).deck_navigation.is_none());
        assert!(cue.apply(step(&visit.token, 2, true), 5.).is_err());
        assert_eq!(cue.show.current().unwrap().id, "deck-3");
        cue.apply(Command::GoItemId { id: "first".into() }, 6.).unwrap();
        assert_ne!(navigation(&cue).token, visit.token);
    }
}

#[test]
fn a_temporary_reading_after_a_clip_does_not_bookmark_a_synthetic_video_slide() {
    let mut lib = service();
    lib.presentations.push(presentation("reading", 1));
    lib.rundowns[0].segments[1].after.insert(2, part("verse", "reading", None));
    let mut cue = first(&lib);
    cue.apply(Command::GoItemId { id: "clip".into() }, 2.).unwrap();
    take_reading(&mut cue);
    cue.refresh_stage_next(3.);
    let p = cue.telemetry(3.).cue_preview.unwrap();
    assert!(p.return_slide.is_none());
    assert_eq!(p.item_id, "last");
    cue.apply(Command::Next, 4.).unwrap();
    assert_eq!(cue.item_id.as_deref(), Some("last"));
}

#[test]
fn a_temporary_reading_cannot_return_to_a_different_occurrence_at_the_same_index() {
    let mut lib = service();
    lib.presentations[1].groups.push(presentation("bridge", 2).groups.remove(0));
    lib.presentations.push(presentation("reading", 1));
    let cards = &mut lib.rundowns[0].segments[0].after;
    cards.push(part("verse", "reading", None));
    let PlaylistItem::Presentation { group_order, .. } = &mut cards[0].kind else { unreachable!() };
    *group_order = vec!["song-g".into(), "song-g".into()];
    let mut cue = first(&lib);
    cue.apply(Command::GoSlideIn {
        item_id: "before".into(), presentation_id: "song".into(), index: 2,
    }, 2.).unwrap();
    take_reading(&mut cue);
    cue.refresh_stage_next(3.);
    assert_eq!(cue.telemetry(3.).cue_preview.unwrap().return_slide, Some(2));
    let PlaylistItem::Presentation { group_order, .. } = &mut lib.rundowns[0].segments[0].after[0].kind else { unreachable!() };
    group_order[0] = "bridge-g".into();
    cue.set_docs(api::Library::from_model(&lib));
    cue.rundown_edited();
    cue.refresh_stage_next(4.);
    assert!(cue.telemetry(4.).cue_preview.unwrap().return_slide.is_none());
    assert!(cue.apply(Command::Next, 4.).is_err());
    assert_eq!(cue.item_id.as_deref(), Some("verse"));
}

#[test]
fn a_temporary_reading_returns_to_the_interrupted_song_step_without_restarting_the_segment() {
    let mut lib = service();
    lib.presentations.push(presentation("reading",2));
    lib.rundowns[0].segments[0].after.push(part("verse","reading",None));
    let mut cue = first(&lib);
    cue.apply(Command::GoSlideIn { item_id:"before".into(), presentation_id:"song".into(), index:1 },2.).unwrap();
    let s = cue.show.segment.as_ref().unwrap().started;
    let card = cue.show.segment.as_ref().unwrap().item_started;
    take_reading(&mut cue);
    assert!(cue.show.segment.as_ref().unwrap().item_started > card);
    cue.apply(Command::Next,4.).unwrap();
    cue.refresh_stage_next(4.);
    let p = cue.telemetry(4.).cue_preview.unwrap();
    assert!(p.returning);
    assert_eq!((p.return_item_id.as_str(),p.slide),("before",Some(1)));
    assert_eq!(cue.show.next_title, "song");
    let mut changed = cue.clone();
    changed.interrupted.as_mut().unwrap().slide = "removed".into();
    assert!(changed.apply(Command::Next,5.).is_err());
    assert_eq!(changed.item_id.as_deref(), Some("verse"));
    changed.refresh_stage_next(5.);
    assert!(changed.telemetry(5.).cue_preview.unwrap().return_slide.is_none());
    // The title and page ID can still match after a co-editor moves the song.
    // An automatic return must stay in the segment where the reading started.
    let mut moved = cue.clone();
    let song = lib.rundowns[0].segments[0].after.remove(0);
    lib.rundowns[0].segments[2].after.push(song);
    moved.set_docs(api::Library::from_model(&lib));
    moved.rundown_edited();
    moved.refresh_stage_next(5.);
    let preview = moved.telemetry(5.).cue_preview.unwrap();
    assert!(preview.return_slide.is_none() && preview.slide.is_none());
    assert!(moved.show.next_title.is_empty());
    assert!(moved.apply(Command::Next,5.).is_err());
    assert_eq!(moved.item_id.as_deref(), Some("verse"));
    cue.apply(Command::Next,5.).unwrap();
    assert_eq!(cue.show.segment.as_ref().unwrap().started,s);
    assert_eq!(cue.show.segment.as_ref().unwrap().item_started,card,"the time of the card runs on during a reading");
    assert!(cue.skipped.iter().any(|id| id == "verse"));
    let mut again = cue.clone();
    again.apply(Command::GoItemId { id: "verse".into() }, 6.).unwrap();
    assert!(!again.skipped.iter().any(|id| id == "verse"));
    assert_eq!(cue.item_id.as_deref(),Some("before"));
    assert_eq!(cue.show.index,1);
    cue.apply(Command::Clear(Layer::Slide),6.).unwrap();
    cue.refresh_stage_next(6.);
    assert!(cue.telemetry(6.).cue_preview.unwrap().restore);
    cue.apply(Command::Next,7.).unwrap();
    assert_eq!(cue.show.index,1);
}

fn picture(id: &str) -> Item {
    Item {
        id: id.into(), plan: Default::default(), operator_note: String::new(),
        kind: PlaylistItem::Media {
            name: id.into(), path: format!("{id}.png"), standalone: true,
            display_preset_id: None, display_override: None, playback: None,
        },
    }
}

#[test]
fn space_leaves_a_repeating_segment_and_the_timer_goes_round() {
    for music in [vec![], vec!["https://www.youtube.com/watch?v=one".to_owned()]] {
        let mut lib = service();
        lib.rundowns[0].segments[0] = RundownSegment {
            id: "news".into(), after: vec![picture("poster"), picture("map")],
            media: Some(SegmentMedia {
                advance: Some(true), repeat: true, seconds: 10, music_tracks: music, ..Default::default()
            }),
            ..Default::default()
        };
        let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
        cue.apply(Command::SelectPlaylist { id: "sunday".into() }, 0.).unwrap();
        cue.apply(Command::GoItemId { id: "poster".into() }, 1.).unwrap();
        cue.tick(1., None);
        cue.tick(11., None);
        assert_eq!(cue.item_id.as_deref(), Some("map"));
        // Space shows the next segment. Stage and the preloader follow the timer back to the start.
        cue.refresh_stage_next(11.);
        assert_eq!(cue.telemetry(11.).cue_preview.unwrap().item_id, "first");
        assert_eq!(cue.show.next_title, "poster");
        assert_eq!(cue.telemetry(11.).segment.unwrap().next_item_id, "poster");
        let mut space = cue.clone();
        space.apply(Command::Next, 12.).unwrap();
        assert_eq!(space.item_id.as_deref(), Some("first"));
        cue.tick(21., None);
        assert_eq!(cue.item_id.as_deref(), Some("poster"));
        assert!(cue.show.segment.as_ref().unwrap().id == "news");
        // With nothing after it, Space goes round too.
        lib.rundowns[0].segments.truncate(1);
        cue.set_docs(api::Library::from_model(&lib));
        cue.rundown_edited();
        cue.apply(Command::Next, 22.).unwrap();
        cue.apply(Command::Next, 23.).unwrap();
        assert_eq!(cue.item_id.as_deref(), Some("poster"));
    }
}

#[test]
fn space_leaves_an_announcement_deck_and_stays_in_a_sermon() {
    use engine::model::Receives;
    let timed = SegmentMedia { advance: Some(true), seconds: 9, ..Default::default() };
    for (name, receives, media, leaves) in [
        ("Firman", Receives::Decks, None, false),
        ("Pewartaan Firman", Receives::Nothing, None, false),
        ("Sesi 1", Receives::Nothing, Some(SegmentMedia { music_tracks: vec!["pad.wav".into()], ..Default::default() }), false),
        ("Kabar", Receives::Announcements, None, true),
        ("Pengumuman & Persembahan", Receives::Nothing, None, true),
        ("Walk-in", Receives::Nothing, Some(timed), true),
    ] {
        let mut lib = service();
        let segment = &mut lib.rundowns[0].segments[1];
        (segment.name, segment.receives, segment.media) = (name.into(), receives, media);
        let mut cue = first(&lib);
        cue.apply(page_of_last(0), 2.).unwrap();
        assert_eq!(cue.telemetry(2.).deck_boundary, !leaves, "{name}");
        assert!(cue.tick(60., None).is_empty(), "{name}: only the operator leaves a segment");
        assert_eq!(cue.apply(Command::Next, 61.).is_ok(), leaves, "{name}");
        assert_eq!(cue.item_id.as_deref(), Some(if leaves { "after" } else { "last" }), "{name}");
    }
}

#[test]
fn a_take_after_clear_all_starts_the_layers_of_the_segment_again() {
    use api::pb::segment_control::Action as Control;
    use engine::model::{OverlayFrame, SegmentCountdown, SegmentLogo};
    let frame = OverlayFrame { x: 100, y: 100, width: 2500, height: 1800 };
    let mut lib = service();
    lib.rundowns[0].segments[0] = RundownSegment {
        id: "news".into(), after: vec![picture("poster"), part("song", "song", None)],
        media: Some(SegmentMedia {
            music_tracks: vec!["one.mp3".into(), "two.mp3".into()], background_path: "loop.mp4".into(),
            logo: Some(SegmentLogo { path: "logo.png".into(), positions: vec![], frame, opacity_percent: 100 }),
            countdown: Some(SegmentCountdown {
                seconds: 600, positions: vec![], frame, label: String::new(), font: "Noto Sans".into(), bold: true,
                backing: true, color_rgb: 0xffffff, target_minute: None, follow_service_start: false,
                finish_text: String::new(),
            }),
            ..Default::default()
        }),
        ..Default::default()
    };
    let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
    cue.apply(Command::SelectPlaylist { id: "sunday".into() }, 0.).unwrap();
    let go = |id: &str| Command::GoItemId { id: id.into() };
    let control = |action: Control| Command::SegmentControl(pb::SegmentControl {
        rundown_id: "sunday".into(), segment_id: "news".into(), action: action as i32, ..Default::default()
    });
    let layers = |cue: &Cue, now| {
        let s = cue.telemetry(now).segment.unwrap();
        (s.music_active, s.background_visible, s.logo_visible, s.countdown_visible)
    };
    cue.apply(go("poster"), 1.).unwrap();
    cue.apply(control(Control::NextTrack), 2.).unwrap();
    assert_eq!(cue.show.audio.as_deref(), Some("two.mp3"));
    let run = cue.show.segment.as_ref().unwrap().track_run;
    // Restoring the slide must not rewind a playlist or bring back a hidden clock.
    let mut held = cue.clone();
    held.apply(Command::Clear(Layer::Slide), 3.).unwrap();
    assert!(held.undo_top().unwrap().audio().is_none());
    held.apply(control(Control::HideTimer), 4.).unwrap();
    held.apply(control(Control::NextTrack), 4.).unwrap();
    let audio = held.show.audio.clone();
    assert_ne!(audio, cue.show.audio);
    held.apply(Command::Undo, 5.).unwrap();
    assert_eq!(held.show.audio, audio);
    assert!(!held.telemetry(5.).segment.unwrap().countdown_visible);
    assert_ne!(held.show.segment.as_ref().unwrap().track_run, run);
    // Space shows the same card again, a click takes a card of the segment.
    for take in [Command::Next, go("poster"), go("song")] {
        let mut cue = cue.clone();
        cue.apply(Command::Clear(Layer::All), 3.).unwrap();
        cue.apply(Command::Clear(Layer::All), 4.).unwrap();
        assert_eq!((layers(&cue, 4.), cue.show.audio.clone()), ((false, false, false, false), None));
        cue.refresh_stage_next(50.);
        assert!(cue.telemetry(50.).cue_preview.unwrap().restarts_music, "the app says so before the take");
        let events = cue.apply(take, 100.).unwrap();
        assert!(events.contains(&Event::AudioChanged { path: Some("two.mp3".into()) }));
        assert_eq!(layers(&cue, 100.), (true, true, true, true));
        assert_eq!(cue.show.audio.as_deref(), Some("two.mp3"));
        assert_eq!(cue.show.segment.as_ref().unwrap().track_run, run + 1, "a new voice, not the one that faded out");
        assert_eq!(cue.telemetry(100.).segment.unwrap().countdown.unwrap().remaining, 501., "it ran on unseen");
        assert_eq!(cue.telemetry(100.).segment.unwrap().started, 1., "the same visit");
        // Later cards leave the music alone.
        cue.apply(go("song"), 101.).unwrap();
        assert_eq!(cue.show.segment.as_ref().unwrap().track_run, run + 1);
    }
    // What the operator had stopped or hidden stays off.
    let mut quiet = cue.clone();
    quiet.apply(Command::Clear(Layer::Audio), 3.).unwrap();
    quiet.apply(control(Control::HideTimer), 3.).unwrap();
    quiet.apply(Command::Clear(Layer::All), 4.).unwrap();
    quiet.refresh_stage_next(4.);
    assert!(!quiet.telemetry(4.).cue_preview.unwrap().restarts_music);
    quiet.apply(Command::Next, 5.).unwrap();
    assert_eq!(layers(&quiet, 5.), (false, true, true, false));
    quiet.apply(control(Control::ShowTimer), 6.).unwrap();
    // Music that the operator starts on a cleared screen plays on through the take.
    let mut early = cue.clone();
    early.apply(Command::Clear(Layer::All), 3.).unwrap();
    early.apply(control(Control::PlayMusic), 4.).unwrap();
    let run = early.show.segment.as_ref().unwrap().track_run;
    early.apply(Command::Next, 5.).unwrap();
    assert_eq!((early.show.segment.as_ref().unwrap().track_run, early.show.audio.as_deref()), (run, Some("two.mp3")));
    // Explicit controls issued under Clear all take priority over the saved state.
    let mut changed = cue.clone();
    changed.apply(Command::Clear(Layer::All), 3.).unwrap();
    changed.apply(control(Control::RestartTimer), 30.).unwrap();
    changed.apply(control(Control::PlayMusic), 31.).unwrap();
    changed.apply(control(Control::StopMusic), 32.).unwrap();
    changed.apply(control(Control::ShowBackground), 33.).unwrap();
    changed.apply(control(Control::HideBackground), 34.).unwrap();
    changed.apply(control(Control::ShowLogo), 35.).unwrap();
    changed.apply(control(Control::HideLogo), 36.).unwrap();
    for take in [Command::Undo, Command::Next] {
        let mut changed = changed.clone();
        changed.apply(take, 50.).unwrap();
        assert_eq!(changed.telemetry(50.).segment.unwrap().countdown.unwrap().remaining, 580.);
        assert_eq!(changed.show.audio, None);
        assert_eq!(layers(&changed, 50.), (false, false, false, true));
    }

    // Undo puts back the track and the clock that were on, and leaves nothing for the next take.
    cue.apply(Command::Clear(Layer::All), 3.).unwrap();
    cue.apply(Command::Undo, 4.).unwrap();
    cue.apply(Command::Next, 5.).unwrap();
    assert_eq!((layers(&cue, 5.), cue.show.audio.as_deref()), ((true, true, true, true), Some("two.mp3")));
    assert_eq!(cue.telemetry(5.).segment.unwrap().countdown.unwrap().remaining, 596.);
}
