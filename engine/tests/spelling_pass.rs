//! The cutover pass over a real store, as the church PC will run it.
use engine::model::{Element, Group, Library, Presentation, Slide, TextBox};
use engine::store::{SqliteStore, Store};

fn song(texts: &[&str]) -> Presentation {
    let slides = texts
        .iter()
        .enumerate()
        .map(|(i, t)| Slide { id: format!("s{i}"), enabled: true, elements: vec![Element::Text(TextBox { text: (*t).into(), ..Default::default() })], ..Default::default() })
        .collect();
    Presentation { id: "p".into(), name: "Indah RencanaMu".into(), library: "Song".into(), groups: vec![Group { id: "g".into(), slides, ..Default::default() }], ..Default::default() }
}

fn run(store: &std::path::Path, write: bool) -> String {
    run_with(store, write, &[])
}

fn run_with(store: &std::path::Path, write: bool, extra: &[&str]) -> String {
    let data = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../data");
    let mut cmd = std::process::Command::new(env!("CARGO_BIN_EXE_spelling_pass"));
    cmd.args(["--store", store.to_str().unwrap(), "--data", data.to_str().unwrap()]).args(extra);
    if write {
        cmd.arg("--write");
    }
    let out = cmd.output().unwrap();
    assert!(out.status.success(), "{}", String::from_utf8_lossy(&out.stderr));
    String::from_utf8(out.stdout).unwrap()
}

#[test]
fn the_cutover_pass_writes_the_record_once() {
    let dir = std::path::PathBuf::from(env!("CARGO_TARGET_TMPDIR")).join("spelling-pass");
    std::fs::create_dir_all(&dir).unwrap();
    let path = dir.join("library.db");
    let _ = std::fs::remove_file(&path);
    {
        let mut s = SqliteStore::open(&path).unwrap();
        s.import(&Library { presentations: vec![song(&["Indah rencanaMu Tuhan", "Dia lah Raja"])], ..Default::default() }).unwrap();
    }
    assert!(run(&path, false).contains("nothing written"));
    let out = run(&path, true);
    assert!(out.contains("2 corrections in 1 of 1 presentations, written"), "{out}");
    let lib = SqliteStore::open(&path).unwrap().load().unwrap();
    let p = &lib.presentations[0];
    let text = |i: usize| match &p.groups[0].slides[i].elements[0] {
        Element::Text(t) => t.text.clone(),
        _ => unreachable!(),
    };
    assert_eq!((text(0).as_str(), text(1).as_str()), ("Indah rencana-Mu Tuhan", "Dialah Raja"));
    assert_eq!(p.spelling.corrections.iter().map(|c| c.rule.as_str()).collect::<Vec<_>>(), ["god.hyphen", "particle.join"]);
    // a second run finds nothing left
    assert!(run(&path, true).contains("0 corrections"));
    std::fs::remove_dir_all(&dir).unwrap();
}

// The cutover renames the church's full-picture look "Khotbah" to "Pengumuman" (owner), with every
// slide and prop that switches to it, and makes a new "Khotbah" as its copy for the PPT library's
// decks; after the spelling pass and keeping its corrections.
#[test]
fn the_cutover_renames_looks_with_their_slides() {
    use engine::model::{Action, Look};
    let dir = std::path::PathBuf::from(env!("CARGO_TARGET_TMPDIR")).join("look-rename");
    std::fs::create_dir_all(&dir).unwrap();
    let path = dir.join("library.db");
    let _ = std::fs::remove_file(&path);
    let mut p = song(&["Dia lah Raja"]);
    p.groups[0].slides[0].actions.push(Action::AudienceLook { name: "Khotbah".into() });
    let look = |n: &str| Look { id: n.into(), name: n.into(), ..Default::default() };
    let mut prop = song(&["logo"]);
    prop.id = "prop".into();
    prop.groups[0].slides[0].actions.push(Action::AudienceLook { name: "Khotbah".into() });
    SqliteStore::open(&path).unwrap().import(&Library { presentations: vec![p], looks: vec![look("Lirik"), look("Khotbah")], props: vec![prop], ..Default::default() }).unwrap();
    assert!(run_with(&path, false, &["--keep-names"]).contains("nothing written"));
    let out = run(&path, true);
    assert!(out.contains("look Khotbah -> Pengumuman") && out.contains("look Khotbah: a new copy of Pengumuman"), "{out}");
    let lib = SqliteStore::open(&path).unwrap().load().unwrap();
    assert_eq!(lib.looks.iter().map(|l| l.name.as_str()).collect::<Vec<_>>(), ["Lirik", "Pengumuman", "Khotbah"]);
    let named = |p: &engine::model::Presentation| p.groups[0].slides[0].actions.clone();
    assert_eq!(named(&lib.presentations[0]), [Action::AudienceLook { name: "Pengumuman".into() }], "a song is not a deck");
    assert_eq!(named(&lib.props[0]), [Action::AudienceLook { name: "Pengumuman".into() }]);
    assert_eq!(lib.presentations[0].spelling.corrections.len(), 1, "the spelling correction is kept");
    assert!(run(&path, true).contains("cutover steps: 0 steps"), "a second run changes nothing");
    std::fs::remove_dir_all(&dir).unwrap();
}

// The cutover's own steps on a small library like the church's, recorded and undone as one: the
// Full stage layout becomes Pengumuman (owner, 2026-12-11) with the screen that starts on it and
// this computer's settings; every slide's stage action goes (look actions stay); a stage element
// showing a deleted output shows the main audience screen. The --keep and none flags skip steps.
#[test]
fn the_cutover_steps_are_recorded_and_undone_as_one() {
    use engine::model::{Action, Look, Screen, StageElement, StageLayout, StageLink};
    let dir = std::path::PathBuf::from(env!("CARGO_TARGET_TMPDIR")).join("cutover-steps");
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    let path = dir.join("library.db");
    let record = dir.join("record.json");
    let settings = dir.join("settings.json");
    let original_settings = r#"{"auto":{"looks":{"full_picture":"Khotbah"},"stage_layouts":{"stage":{"full_picture":"Full"}}}}"#;
    std::fs::write(&settings, original_settings).unwrap();
    let stage = |name: &str| Action::StageLayout { screen_id: "stage".into(), name: name.into() };
    let mut p = song(&["Haleluya", "Amin"]);
    let first = vec![Action::AudienceLook { name: "Not Show Broadcast".into() }, stage("Lirik"), Action::Timer { name: "P&W".into() }];
    p.groups[0].slides[0].actions = first.clone();
    p.groups[0].slides[1].actions = vec![stage("Full")];
    let layout = |name: &str, link: StageLink| StageLayout { id: name.into(), name: name.into(), size: [1920.0, 1080.0], background: None, elements: vec![StageElement { rect: [0.0, 0.0, 1920.0, 1080.0], element: None, link }], ..Default::default() };
    let screen = |id: &str, stage: bool, start: Option<&str>| Screen { id: id.into(), name: id.into(), stage, output: "ndi:x".into(), width: 1920, height: 1080, stage_layout: start.map(Into::into), ..Default::default() };
    let lib = Library {
        presentations: vec![p],
        looks: vec![Look { id: "k".into(), name: "Khotbah".into(), ..Default::default() }, Look { id: "n".into(), name: "Not Show Broadcast".into(), ..Default::default() }],
        stage_layouts: vec![layout("Lirik", StageLink::Clock), layout("Full", StageLink::OutputScreen { screen_id: "deleted".into() })],
        screens: vec![screen("screen", false, None), screen("stage", true, Some("Full"))],
        ..Default::default()
    };
    SqliteStore::open(&path).unwrap().import(&lib).unwrap();
    let load = || SqliteStore::open(&path).unwrap().load().unwrap();
    let state = |l: &Library| {
        let actions: Vec<Vec<Action>> = l.presentations[0].groups[0].slides.iter().map(|s| s.actions.clone()).collect();
        let layouts: Vec<(String, StageLink)> = l.stage_layouts.iter().map(|x| (x.name.clone(), x.elements[0].link.clone())).collect();
        (actions, layouts, l.screens[1].stage_layout.clone(), l.looks[0].name.clone())
    };
    let skip = ["--keep-names", "--keep-stage-actions", "--keep-stage-links", "--keep-playlists"];
    assert!(run_with(&path, true, &skip).contains("cutover steps: 0 steps"));
    assert_eq!(state(&load()), state(&lib), "every step skipped");

    let out = run_with(&path, true, &["--record", record.to_str().unwrap()]);
    for line in [
        "stage layout Full -> Pengumuman",
        "stage layout Ayat: a new copy of Lirik",
        "actions taken out of 2 slides in 1 presentations: {\"stage layout\": 2}",
        "stage layout Pengumuman showed output deleted, which is not in the library: now screen",
        "settings: ",
    ] {
        assert!(out.contains(line), "{line}\n{out}");
    }
    let after = load();
    let (actions, layouts, start, look) = state(&after);
    let quiet = Action::AudienceLook { name: "Tanpa Siaran".into() }; // Not Show Broadcast, renamed
    assert_eq!(actions, [vec![quiet, first[2].clone()], vec![]], "the look and the timer stay");
    assert_eq!(layouts[1], ("Pengumuman".into(), StageLink::OutputScreen { screen_id: "screen".into() }));
    assert_eq!(layouts[2].0, "Ayat");
    assert_eq!((start.as_deref(), look.as_str()), (Some("Pengumuman"), "Pengumuman"));
    let s: serde_json::Value = serde_json::from_slice(&std::fs::read(&settings).unwrap()).unwrap();
    assert_eq!((s["auto"]["looks"]["full_picture"].as_str(), s["auto"]["stage_layouts"]["stage"]["full_picture"].as_str()), (Some("Pengumuman"), Some("Pengumuman")));

    let out = run_with(&path, true, &["--undo", record.to_str().unwrap()]);
    assert!(out.contains("put back from"), "{out}");
    assert_eq!(state(&load()), state(&lib), "all put back where it was");
    let s: serde_json::Value = serde_json::from_slice(&std::fs::read(&settings).unwrap()).unwrap();
    assert_eq!(s, serde_json::from_str::<serde_json::Value>(original_settings).unwrap());
    std::fs::remove_dir_all(&dir).unwrap();
}

// The cutover pass on the church's whole library (MYPRESENTER_LIBRARY, pp_import's library.json;
// skipped without it), with the owner's names: no Full, Slide or Not Show Broadcast remains,
// Pengumuman shows the Screen output, decks of the PPT library switch to the new Khotbah look and
// nothing else does, Lirik 1 and Kinetic are archived, no slide keeps a stage action or a look that
// does not exist; the record undoes every step of it.
#[test]
fn the_cutover_on_the_church_library() {
    use engine::model::{Action, StageLink};
    let Ok(json) = std::env::var("MYPRESENTER_LIBRARY") else { return };
    let lib: Library = serde_json::from_slice(&std::fs::read(json).unwrap()).unwrap();
    let dir = std::path::PathBuf::from(env!("CARGO_TARGET_TMPDIR")).join("cutover-church");
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    let (path, record) = (dir.join("library.db"), dir.join("record.json"));
    SqliteStore::open(&path).unwrap().import(&lib).unwrap();
    let out = run_with(&path, true, &["--record", record.to_str().unwrap()]);
    println!("{}", out.lines().filter(|l| !l.starts_with(' ')).collect::<Vec<_>>().join("\n"));
    let after = SqliteStore::open(&path).unwrap().load().unwrap();
    let names = |l: &Library| (l.looks.iter().map(|x| (x.name.clone(), x.archived)).collect::<Vec<_>>(), l.stage_layouts.iter().map(|x| x.name.clone()).collect::<Vec<_>>());
    let (looks, layouts) = names(&after);
    println!("looks {looks:?}\nstage layouts {layouts:?}");
    for gone in ["Full", "Slide", "Not Show Broadcast", "Khotbah "] {
        assert!(!looks.iter().any(|l| l.0 == gone) && !layouts.iter().any(|l| l == gone), "{gone}");
    }
    for (name, archived) in [("Lirik", false), ("Ayat", false), ("Pengumuman", false), ("Khotbah", false), ("Tanpa Siaran", false), ("Lirik 1", true), ("Kinetic", true)] {
        assert!(looks.contains(&(name.to_owned(), archived)), "{name}");
    }
    assert_eq!(layouts.iter().filter(|l| ["Lirik", "Ayat", "Pengumuman", "Khotbah", "Multiview"].contains(&l.as_str())).count(), 5);
    let screen = after.screens.iter().find(|s| s.name == "Screen").unwrap();
    let p = after.stage_layouts.iter().find(|l| l.name == "Pengumuman").unwrap();
    assert!(matches!(&p.elements[0].link, StageLink::OutputScreen { screen_id } if *screen_id == screen.id));
    let known: Vec<&str> = after.looks.iter().map(|l| l.name.as_str()).collect();
    for p in &after.presentations {
        for a in p.groups.iter().flat_map(|g| &g.slides).flat_map(|s| &s.actions) {
            assert!(!matches!(a, Action::StageLayout { .. }), "{}", p.name);
            if let Action::AudienceLook { name } = a {
                assert!(known.contains(&name.as_str()), "{} names {name}", p.name);
                assert_eq!(name == "Khotbah", p.library == "PPT" && name == "Khotbah", "{}", p.name);
            }
        }
    }
    run_with(&path, true, &["--undo", record.to_str().unwrap()]);
    let back = SqliteStore::open(&path).unwrap().load().unwrap();
    let rest = |l: &Library| serde_json::to_value((&l.stage_layouts, &l.screens, &l.looks, &l.props)).unwrap();
    assert_eq!(rest(&back), rest(&lib), "the stage layouts, screens, looks and props are back");
    let actions = |l: &Library| l.presentations.iter().flat_map(|p| p.groups.iter().flat_map(|g| &g.slides)).flat_map(|s| s.actions.clone()).filter(|a| matches!(a, Action::StageLayout { .. } | Action::AudienceLook { .. })).collect::<Vec<_>>();
    assert_eq!(actions(&back), actions(&lib), "every look and stage action is back");
    std::fs::remove_dir_all(&dir).unwrap();
}
