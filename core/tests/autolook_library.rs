//! The automatic look and stage layouts and the look rename on the church's whole library. Runs when
//! MYPRESENTER_LIBRARY names a library.json (pp_import's output); skipped otherwise.
//!   MYPRESENTER_LIBRARY=library.json cargo test --test autolook_library -- --nocapture
use core::cue::{Command, Cue};
use core::show::{AutoRules, Kind, kind};
use engine::model::{Action, Library, StageLink};
use std::collections::BTreeMap;

fn library() -> Option<Library> {
    let path = std::env::var("MYPRESENTER_LIBRARY").ok()?;
    Some(serde_json::from_slice(&std::fs::read(path).expect("library")).expect("library.json"))
}

// What the church's slides switch to, per kind: the choices are the most common ones. Printed for
// the owner (which layout is the singers', the full picture's and the presenter's).
#[test]
fn the_choices_are_what_the_library_does_most() {
    let Some(lib) = library() else { return };
    let mut counts: BTreeMap<(Kind, String, String), usize> = BTreeMap::new();
    let screen = |id: &str| {
        lib.screens
            .iter()
            .find(|s| s.id == id)
            .map_or(id.to_owned(), |s| s.name.clone())
    };
    for p in &lib.presentations {
        for s in p.groups.iter().flat_map(|g| &g.slides) {
            let Some(k) = kind(p, s) else { continue };
            let look = s.actions.iter().find_map(|a| match a {
                Action::AudienceLook { name } => Some(name.clone()),
                _ => None,
            });
            *counts
                .entry((k, "look".into(), look.unwrap_or("-".into())))
                .or_default() += 1;
            for st in lib.screens.iter().filter(|x| x.stage) {
                let layout = s.actions.iter().find_map(|a| match a {
                    Action::StageLayout { screen_id, name } if *screen_id == st.id => {
                        Some(name.clone())
                    }
                    _ => None,
                });
                *counts
                    .entry((k, screen(&st.id), layout.unwrap_or("-".into())))
                    .or_default() += 1;
            }
        }
    }
    for ((k, what, name), n) in &counts {
        println!("{k:?}\t{what}\t{name}\t{n}");
    }
    let rules = AutoRules::learn(&lib);
    let look = |k| rules.look(k).map(|i| lib.looks[i].name.as_str());
    assert_eq!(
        (
            look(Kind::FullPicture),
            look(Kind::Lyrics),
            look(Kind::Scripture)
        ),
        (Some("Khotbah"), Some("Lirik"), Some("Ayat"))
    );
    assert_eq!(
        look(Kind::Presentation),
        Some("Khotbah"),
        "a deck takes the full-picture look"
    );
    let layout = |screen: &str, k| {
        let id = &lib.screens.iter().find(|s| s.name == screen).unwrap().id;
        rules
            .stage_layouts(k)
            .find(|(s, _)| *s == id.as_str())
            .map(|(_, l)| l.to_owned())
    };
    let kinds = [
        Kind::Lyrics,
        Kind::Scripture,
        Kind::FullPicture,
        Kind::Presentation,
    ];
    // the owner's layouts on the singers' monitor; Multiview keeps its own
    assert_eq!(
        kinds.map(|k| layout("Stage Screen", k)),
        ["Lirik", "Lirik", "Full", "Slide"].map(|l| Some(l.to_owned()))
    );
    assert_eq!(
        kinds.map(|k| layout("Multiview", k)),
        ["Multiview"; 4].map(|l| Some(l.to_owned()))
    );
}

// The cutover's first step, renaming the full-picture look "Khotbah" to "Pengumuman": afterwards no
// slide names Khotbah, and every slide that switched to it switches to the same look.
#[test]
fn renaming_khotbah_keeps_every_slide_on_its_look() {
    let Some(lib) = library() else { return };
    let uses = |l: &Library, name: &str| -> Vec<(String, usize)> {
        l.presentations
            .iter()
            .flat_map(|p| {
                engine::model::Presentation::slides_in_order(p)
                    .into_iter()
                    .enumerate()
                    .filter(|(_, s)| {
                        s.actions
                            .iter()
                            .any(|a| matches!(a, Action::AudienceLook { name: n } if n == name))
                    })
                    .map(|(i, _)| (p.id.clone(), i))
                    .collect::<Vec<_>>()
            })
            .collect()
    };
    let before = uses(&lib, "Khotbah");
    let mut renamed = lib.clone();
    let changed = renamed.rename_look("Khotbah", "Pengumuman").unwrap();
    assert!(uses(&renamed, "Khotbah").is_empty());
    assert_eq!(uses(&renamed, "Pengumuman"), before);
    println!(
        "{} slides in {} presentations switch to Khotbah",
        before.len(),
        changed.len()
    );

    // through the live show: each of those slides on air, before and after the rename
    let khotbah = lib.looks.iter().position(|l| l.name == "Khotbah").unwrap();
    let mut docs = api::Library::from_model(&lib);
    let mut cue = Cue::new(&lib, docs.clone(), None).unwrap();
    let check = |cue: &mut Cue, name: &str| {
        for (i, (id, index)) in before.iter().enumerate() {
            cue.apply(
                Command::GoSlide {
                    presentation_id: id.clone(),
                    index: *index,
                    item: None,
                },
                i as f64,
            )
            .unwrap();
            let on_air = cue.show.look.as_deref().unwrap();
            assert_eq!(on_air.id, lib.looks[khotbah].id, "{id} {index}");
            assert_eq!(cue.telemetry(0.0).look.as_deref(), Some(name));
        }
    };
    check(&mut cue, "Khotbah");
    docs.rename_look(&api::pb::RenameLook {
        from: "Khotbah".into(),
        to: "Pengumuman".into(),
    })
    .unwrap();
    cue.set_docs(docs);
    cue.rename_look("Khotbah", "Pengumuman");
    check(&mut cue, "Pengumuman");
}

// The cutover's stage step on the whole library (owner, 2026-12-11): no slide keeps a stage layout
// action, look actions are unchanged, BREAK TIME 2's announcements show Full, a deck slide that
// picked Full shows Slide, and the record puts every action back where it was.
#[test]
fn the_cutover_takes_out_every_stage_action() {
    let Some(lib) = library() else { return };
    let screen = |id: &str| {
        lib.screens
            .iter()
            .find(|s| s.id == id)
            .map_or(id.to_owned(), |s| s.name.clone())
    };
    let actions = |l: &Library, f: fn(&Action) -> bool| -> Vec<Vec<Action>> {
        l.presentations
            .iter()
            .flat_map(|p| p.groups.iter().flat_map(|g| &g.slides))
            .map(|s| s.actions.iter().filter(|a| f(a)).cloned().collect())
            .collect()
    };
    let mut cut = lib.clone();
    let taken = cut.strip_stage_layouts();
    let mut by: BTreeMap<(String, String), usize> = BTreeMap::new();
    for r in &taken {
        if let Action::StageLayout { screen_id, name } = &r.action {
            *by.entry((screen(screen_id), name.clone())).or_default() += 1;
        }
    }
    let mut slides: Vec<(&str, &str)> = taken
        .iter()
        .map(|r| (r.presentation_id.as_str(), r.slide_id.as_str()))
        .collect();
    slides.dedup();
    let mut docs: Vec<&str> = slides.iter().map(|s| s.0).collect();
    docs.dedup();
    println!(
        "{} stage layout actions taken out of {} slides in {} presentations",
        taken.len(),
        slides.len(),
        docs.len()
    );
    for ((s, l), n) in &by {
        println!("  {s}\t{l}\t{n}");
    }
    assert!(
        actions(&cut, |a| matches!(a, Action::StageLayout { .. }))
            .iter()
            .all(|a| a.is_empty())
    );
    let looks = |a: &Action| matches!(a, Action::AudienceLook { .. });
    assert_eq!(
        actions(&cut, looks),
        actions(&lib, looks),
        "look actions are unchanged"
    );

    let stage = lib
        .screens
        .iter()
        .find(|s| s.name == "Stage Screen")
        .unwrap()
        .id
        .clone();
    let mut cue = Cue::new(&cut, api::Library::from_model(&cut), None).unwrap();
    let mut go = |p: &engine::model::Presentation, index: usize| {
        cue.apply(
            Command::GoSlide {
                presentation_id: p.id.clone(),
                index,
                item: None,
            },
            1.0,
        )
        .unwrap();
        cue.telemetry(1.0)
            .stage_layouts
            .into_iter()
            .find(|s| s.0 == stage)
            .map(|s| s.1)
    };
    let break_time = cut
        .presentations
        .iter()
        .find(|p| p.name == "WOW - SLD BREAK TIME 2")
        .unwrap();
    assert_eq!(go(break_time, 0).as_deref(), Some("Full"));
    // a deck slide (a picture in the PPT library) that switched the singers' monitor to Full itself
    let (deck, index) = lib
        .presentations
        .iter()
        .find_map(|p| {
            p.slides_in_order().iter().position(|s| {
                kind(p, s) == Some(Kind::Presentation) && s.actions.iter().any(|a| matches!(a, Action::StageLayout { screen_id, name } if *screen_id == stage && name == "Full"))
            }).map(|i| (p, i))
        })
        .unwrap();
    let deck = cut.presentations.iter().find(|p| p.id == deck.id).unwrap();
    assert_eq!(
        go(deck, index).as_deref(),
        Some("Slide"),
        "{} slide {index}",
        deck.name
    );

    let mut back = cut.clone();
    back.restore_actions(&taken);
    assert_eq!(
        serde_json::to_value(&back.presentations).unwrap(),
        serde_json::to_value(&lib.presentations).unwrap(),
        "the record puts it all back"
    );
}

// The cutover's steps on the whole library, as the pass runs them (engine::cutover; owner,
// 2026-12-11: one word per kind for its look and its stage layout). The audience screens and the
// singers' monitor then show Pengumuman and Pengumuman for an announcement, Khotbah and Khotbah for
// a deck slide, Lirik and Lirik for lyrics, Ayat and Ayat for scripture; Multiview stays Multiview;
// no Full, Slide or Not Show Broadcast remains.
#[test]
fn after_the_cutover_each_kind_has_its_own_look_and_stage_layout() {
    fn own_look(s: &engine::model::Slide) -> Option<&Action> {
        s.actions
            .iter()
            .find(|a| matches!(a, Action::AudienceLook { .. }))
    }
    let Some(mut lib) = library() else { return };
    engine::cutover::names(&mut lib).unwrap();
    engine::cutover::strip_stage_actions(&mut lib).unwrap();
    engine::cutover::relink(&mut lib).unwrap();
    let main = lib.main_screen().unwrap().clone();
    assert_eq!(main.name, "Screen");
    for gone in ["Full", "Slide", "Not Show Broadcast"] {
        assert!(
            lib.looks.iter().all(|l| l.name != gone)
                && lib.stage_layouts.iter().all(|l| l.name != gone),
            "{gone}"
        );
    }
    let pengumuman = lib
        .stage_layouts
        .iter()
        .find(|l| l.name == "Pengumuman")
        .unwrap();
    assert!(
        matches!(&pengumuman.elements[0].link, StageLink::OutputScreen { screen_id } if *screen_id == main.id)
    );
    let all = |f: &dyn Fn(&Action) -> bool| {
        lib.presentations
            .iter()
            .flat_map(|p| p.groups.iter().flat_map(|g| &g.slides))
            .flat_map(|s| &s.actions)
            .any(f)
    };
    assert!(!all(&|a| matches!(a, Action::StageLayout { .. })));

    let screen = |name: &str| {
        lib.screens
            .iter()
            .find(|s| s.name == name)
            .unwrap()
            .id
            .clone()
    };
    let (stage, multiview) = (screen("Stage Screen"), screen("Multiview"));
    let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).unwrap();
    let mut on =
        |name: &str,
         library: &str,
         pick: fn(&engine::model::Presentation, &engine::model::Slide) -> bool| {
            let (p, index) = lib
                .presentations
                .iter()
                .filter(|p| p.name == name || (name.is_empty() && p.library == library))
                .find_map(|p| {
                    p.slides_in_order()
                        .iter()
                        .position(|s| s.enabled && pick(p, s))
                        .map(|i| (p, i))
                })
                .unwrap();
            cue.apply(
                Command::GoSlide {
                    presentation_id: p.id.clone(),
                    index,
                    item: None,
                },
                1.0,
            )
            .unwrap();
            let t = cue.telemetry(1.0);
            let layout = |id: &str| {
                t.stage_layouts
                    .iter()
                    .find(|s| s.0 == id)
                    .map(|s| s.1.clone())
                    .unwrap_or_default()
            };
            (
                t.look.clone().unwrap_or_default(),
                layout(&stage),
                layout(&multiview),
            )
        };
    let both = |n: &str| (n.to_owned(), n.to_owned(), "Multiview".to_owned());
    // slides without a look action of their own, so the kind decides both
    assert_eq!(
        on("", "Others", |p, s| kind(p, s) == Some(Kind::FullPicture)
            && own_look(s).is_none()),
        both("Pengumuman")
    );
    assert_eq!(
        on("", "PPT", |p, s| kind(p, s) == Some(Kind::Presentation)
            && own_look(s).is_none()),
        both("Khotbah")
    );
    assert_eq!(
        on("", "Song", |p, s| kind(p, s) == Some(Kind::Lyrics)
            && own_look(s).is_none()),
        both("Lirik")
    );
    assert_eq!(
        on("", "Ayat", |p, s| kind(p, s) == Some(Kind::Scripture)
            && own_look(s).is_none()),
        both("Ayat")
    );
    // an announcement that carried the old full-picture look: the same look, now named Pengumuman
    assert_eq!(
        on("WOW - SLD BREAK TIME 2", "", |_, _| true).1,
        "Pengumuman"
    );
}
