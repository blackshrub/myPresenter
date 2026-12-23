//! The cutover pass on a copy of the church's whole library, in a store of its own: the editors'
//! decisions (E1 to E6) against the design's figures, then --undo back to the library as it was.
//! Runs when MYPRESENTER_LIBRARY names a library.json (pp_import's output); skipped otherwise.
//!   MYPRESENTER_LIBRARY=library.json cargo test --release --test cutover_library -- --nocapture
use engine::model::{Action, Band, Element, Library};
use engine::store::{SqliteStore, Store};

fn run(args: &[&str]) -> String {
    let data = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../data");
    let out = std::process::Command::new(env!("CARGO_BIN_EXE_spelling_pass")).args(["--data", data.to_str().unwrap()]).args(args).output().unwrap();
    assert!(out.status.success(), "{}", String::from_utf8_lossy(&out.stderr));
    String::from_utf8(out.stdout).unwrap()
}

/// Slides that choose a look themselves: those that show something (a kind), and all of them.
fn looks_on_slides(lib: &Library) -> (usize, usize) {
    let mut n = (0, 0);
    for p in &lib.presentations {
        for s in p.groups.iter().flat_map(|g| &g.slides).filter(|s| s.actions.iter().any(|a| matches!(a, Action::AudienceLook { .. }))) {
            n.0 += engine::kind::kind(p, s).is_some() as usize;
            n.1 += 1;
        }
    }
    n
}

#[test]
fn the_editors_decisions_on_the_church_library() {
    let Ok(path) = std::env::var("MYPRESENTER_LIBRARY") else { return };
    let lib: Library = serde_json::from_slice(&std::fs::read(path).unwrap()).unwrap();
    let dir = std::path::PathBuf::from(env!("CARGO_TARGET_TMPDIR")).join("cutover-library");
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    let store = dir.join("library.db");
    SqliteStore::open(&store).unwrap().import(&lib).unwrap();
    let before = SqliteStore::open(&store).unwrap().load().unwrap();
    let record = dir.join("cutover.json");
    let started = std::time::Instant::now();
    let out = run(&["--store", store.to_str().unwrap(), "--record", record.to_str().unwrap(), "--write"]);
    println!("{out}\n({:.1} s)", started.elapsed().as_secs_f64());
    let after = SqliteStore::open(&store).unwrap().load().unwrap();

    // E2: 10,855 repeated choices out, 778 kept (docs/ui/decisions-for-owner.md)
    let steps: Vec<serde_json::Value> = serde_json::from_slice(&std::fs::read(&record).unwrap()).unwrap();
    let removed = steps.iter().find(|s| s["step"] == "remove_repeated_looks").map_or(0, |s| {
        let mut slides: Vec<(String, String)> = s["actions"].as_array().unwrap().iter().map(|a| (a["presentation_id"].to_string(), a["slide_id"].to_string())).collect();
        slides.dedup();
        slides.len()
    });
    let (kept, all) = looks_on_slides(&after);
    println!("E2: {removed} slides lose a look choice that repeats the automatic one; {kept} slides with content keep their own ({all} with blank slides)");
    assert_eq!((removed, kept), (10_855, 778));
    // E1, E3: Lirik restyles Screen with one style and a solid band; the Broadcast lower third gets the soft band
    let lirik = after.looks.iter().find(|l| l.name == "Lirik").unwrap();
    let screen = after.screens.iter().find(|s| s.name == "Screen").unwrap();
    let broadcast = after.screens.iter().find(|s| s.name == "Broadcast").unwrap();
    let on = |id: &str| lirik.screens.iter().find(|s| s.screen_id == id).unwrap();
    let Some(Element::Text(style)) = on(&screen.id).template.as_ref().and_then(|t| t.elements.first()) else { panic!("E1: no style on Screen") };
    println!("E1: Lirik on Screen: {} {} capitals {}, band {:?}", style.font, style.size, style.all_caps, on(&screen.id).band);
    println!("E3: Lirik on Broadcast: band {:?}", on(&broadcast.id).band);
    assert_eq!((style.font.as_str(), style.size, style.all_caps), ("GillSansMT-Bold", 60.0, true));
    assert_eq!(on(&broadcast.id).band, Band::SOFT);
    assert_eq!(after.main_screen().map(|s| s.name.as_str()), Some("Screen"), "a theme in place keeps Screen the main screen");
    // E4: the four layouts the projector shows at its size; Multiview stays 16:9
    for l in &after.stage_layouts {
        println!("E4: stage layout {}: {} x {}", l.name, l.size[0], l.size[1]);
    }
    let size = |n: &str| after.stage_layouts.iter().find(|l| l.name == n).unwrap().size;
    for n in ["Lirik", "Ayat", "Pengumuman", "Khotbah"] {
        assert_eq!(size(n), [1024.0, 768.0], "{n}");
    }
    assert_eq!(size("Multiview"), [1920.0, 1080.0]);
    // E6: no Helvetica Neue left in a stage layout
    let fonts = |lib: &Library| -> Vec<(String, String)> {
        lib.stage_layouts.iter().flat_map(|l| l.elements.iter().filter_map(move |e| match &e.element {
            Some(Element::Text(t)) => Some((l.name.clone(), t.font.clone())),
            _ => None,
        })).collect()
    };
    let helvetica = |lib: &Library| fonts(lib).into_iter().filter(|(_, f)| f.to_lowercase().replace(' ', "").contains("helveticaneue")).count();
    println!("E6: Helvetica Neue in {} stage elements before, {} after", helvetica(&before), helvetica(&after));
    assert_eq!(helvetica(&after), 0);
    assert!(helvetica(&before) > 0);
    // layout v2: every service playlist is an archived rundown with every item, sections as segments
    let items = |lib: &Library| {
        fn count(n: &[engine::model::PlaylistNode], h: bool) -> usize {
            n.iter().map(|n| n.items.iter().filter(|i| h == matches!(i, engine::model::PlaylistItem::Header { .. })).count() + count(&n.children, h)).sum()
        }
        (count(&lib.playlists, false), count(&lib.playlists, true))
    };
    let (in_playlists, headers) = items(&before);
    let in_rundowns: usize = after.rundowns.iter().flat_map(|r| &r.segments).map(|s| s.after.len()).sum();
    let segments: usize = after.rundowns.iter().map(|r| r.segments.len()).sum();
    let sunday = after.templates.iter().find(|t| t.name == "Ibadah Minggu").unwrap();
    println!("rundowns: {} archived from the playlists, {segments} segments from {headers} headers, {in_rundowns} items of {in_playlists}; template {} segments", after.rundowns.len(), sunday.segments.len());
    assert!(after.playlists.is_empty() && after.rundowns.iter().all(|r| r.archived));
    assert_eq!(in_rundowns, in_playlists);
    assert_eq!(sunday.segments.iter().map(|s| s.name.as_str()).collect::<Vec<_>>(), ["Pre-service", "Opening", "Praise & Worship", "Firman", "Penutup", "Pengumuman"]);

    // --undo puts it all back: every presentation and the looks and stage layouts as they were
    let started = std::time::Instant::now();
    println!("{}", run(&["--store", store.to_str().unwrap(), "--undo", record.to_str().unwrap(), "--write"]));
    println!("(undo {:.1} s)", started.elapsed().as_secs_f64());
    let undone = SqliteStore::open(&store).unwrap().load().unwrap();
    let json = |x: &dyn erased::Ser| x.json();
    assert_eq!(json(&undone.looks), json(&before.looks));
    assert_eq!(json(&undone.stage_layouts), json(&before.stage_layouts));
    assert_eq!(looks_on_slides(&undone), looks_on_slides(&before));
    assert_eq!(json(&undone.playlists), json(&before.playlists));
    assert!(undone.rundowns.is_empty() && undone.templates.is_empty());
    let _ = std::fs::remove_dir_all(&dir);
}

mod erased {
    pub trait Ser {
        fn json(&self) -> String;
    }
    impl<T: serde::Serialize> Ser for T {
        fn json(&self) -> String {
            serde_json::to_string(self).unwrap()
        }
    }
}
