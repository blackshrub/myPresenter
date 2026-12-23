//! The rules the store must keep: nothing lost or reordered on a round trip, a killed writer never
//! leaves a damaged or half-saved store, and search finds lyrics the way operators type them.
//! store_check (tools/store-check) runs the same on the church's real library.

use engine::model::*;
use engine::store::{check, SqliteStore, Store, Tree};
use std::path::PathBuf;
use std::process::{Command, Stdio};

fn fresh(name: &str) -> PathBuf {
    let dir = PathBuf::from(env!("CARGO_TARGET_TMPDIR")).join(name);
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(&dir).unwrap();
    dir.join("library.db")
}

fn song(id: &str, name: &str, library: &str, lyrics: &[&str]) -> Presentation {
    let slides = lyrics
        .iter()
        .enumerate()
        .map(|(i, text)| Slide {
            id: format!("{id}-s{i}"),
            elements: vec![
                Element::Shape { name: "box".into(), rect: [0.0, 800.0, 1920.0, 280.0], color: [0.0, 0.0, 0.0, 0.85], style: None },
                Element::Text(TextBox { text: text.to_string(), font: "Gill Sans MT".into(), size: 60.5, color: [1.0, 1.0, 1.0, 1.0], ..Default::default() }),
            ],
            actions: vec![Action::AudienceLook { name: "Lirik".into() }, Action::Media { path: "D:/bg.mp4".into(), foreground: false, looping: true }],
            size: [1920.0, 1080.0],
            enabled: true,
            ..Default::default()
        })
        .collect();
    Presentation { id: id.into(), name: name.into(), library: library.into(), groups: vec![Group { id: format!("{id}-g"), name: "Verse 1".into(), color: Some([0.1, 0.2, 0.3, 1.0]), slides }], ..Default::default() }
}

/// An imported sermon deck: the slide is a picture, its text kept beside it, never drawn.
fn sermon() -> Presentation {
    let slide = Slide {
        id: "p6-s0".into(),
        enabled: true,
        size: [1920.0, 1080.0],
        elements: vec![Element::Image { group: String::new(), name: "Slide".into(), rect: [0.0, 0.0, 1920.0, 1080.0], path: "D:/import/001.png".into(), opacity: 1.0 }],
        source_text: Some(SourceText { paragraphs: vec!["Rancangan damai sejahtera".into(), "Firman-Nya pelita bagi kakiku".into()], clicks: vec![0, 1] }),
        ..Default::default()
    };
    Presentation { id: "p6".into(), name: "Khotbah Minggu".into(), library: "PPT".into(), groups: vec![Group { id: "p6-g".into(), slides: vec![slide], ..Default::default() }], ..Default::default() }
}

fn playlist(id: &str, name: &str, items: Vec<PlaylistItem>) -> PlaylistNode {
    PlaylistNode { id: id.into(), name: name.into(), children: vec![], items }
}

fn sample() -> Library {
    Library {
        backgrounds: vec![],
        presentations: vec![
            song("p1", "Kasih-Mu Ya Tuhan", "Song", &["Kasih-Mu Tuhan sungguh ajaib", "Kau’lah gembalaku"]),
            song("p2", "Yohanes 3:16", "Ayat", &["Karena begitu besar kasih Allah akan dunia ini"]),
            song("p3", "我爱祢", "Song", &["wǒ ài nǐ, Yesus", "Haleluya"]),
            song("p4", "Pengumuman", "Others", &[]),
            sermon(),
        ],
        playlists: vec![
            playlist("l1", "IBADAH", vec![PlaylistItem::Header { name: "Pujian".into() }, PlaylistItem::Presentation { name: "Kasih-Mu".into(), presentation_id: Some("p1".into()), path: "Song/Kasih.pro".into(), arrangement: None, group_order: Vec::new(), background_path: None, display_preset_id: None, display_override: None, timing: None, slide_range: None }]),
            PlaylistNode { id: "l2".into(), name: "Folder".into(), children: vec![playlist("l3", "Natal", vec![PlaylistItem::Cue { name: "x".into() }])], items: vec![] },
        ],
        media_playlists: vec![playlist("m1", "Backgrounds", vec![PlaylistItem::Media { name: "bg".into(), path: "D:/bg.mp4".into(), standalone: false, display_preset_id: None, display_override: None, playback: None }])],
        audio_playlists: vec![playlist("a1", "Musik", vec![PlaylistItem::Placeholder { name: "later".into() }])],
        screens: vec![Screen { id: "s1".into(), name: "Screen".into(), output: "ndi:VMix".into(), width: 1920, height: 1080, fps: 30000.0 / 1001.0, premultiplied_alpha: true, alpha: true, ..Default::default() }],
        looks: vec![Look { id: "k1".into(), name: "Lirik".into(), screens: vec![ScreenLook { screen_id: "s1".into(), foreground: true, theme: Some("Layout VMix".into()), ..Default::default() }], ..Default::default() }],
        timers: vec![Timer { id: "t1".into(), name: "Khotbah".into(), countdown_seconds: Some(1800.0), allows_overrun: true }],
        props: vec![song("pr1", "Logo", "", &[])],
        stage_layouts: vec![StageLayout { id: "st1".into(), name: "Lirik".into(), size: [1024.0, 768.0], background: None, speaker_monitor: None, layers: Default::default(), screens: Vec::new(), elements: vec![StageElement { rect: [0.0; 4], element: None, link: StageLink::SlideText { next: true, notes: false } }] }],
        messages: vec!["Mobil B 1234 XY".into()],
        templates: vec![Template {
            id: "t".into(),
            name: "Ibadah Minggu".into(),
            segments: vec![Segment { id: "pre".into(), name: "Pre-service".into(), receives: Receives::Announcements, media: None, items: vec![Item { id: "i1".into(), kind: PlaylistItem::Media { name: "loop".into(), path: "D:/loop.mp4".into(), standalone: false, display_preset_id: None, display_override: None, playback: None }, operator_note: "Put this after the announcement.".into(), plan: PlanItemDetails { duration_seconds: Some(0), ..Default::default() } }] }],
        }],
        rundowns: vec![Rundown {
            id: "r".into(),
            name: "Ibadah Minggu".into(),
            date: "2026-12-14".into(),
            template_id: Some("t".into()),
            start_minute: Some(9 * 60),
            target_end_minute: Some(10 * 60 + 15),
            segments: vec![RundownSegment { id: "pre".into(), name: "Pre-service".into(), after: vec![Item { id: "i2".into(), kind: PlaylistItem::StageNote { text: "Doa".into() }, operator_note: String::new(), plan: PlanItemDetails { duration_seconds: Some(180), placement: Some(PlanPlacement { anchor_item_id: "i1".into(), position: PlanPosition::After, slide_index: None }), clarification: Some(PlanClarification { question: "Apakah pembuka siap?".into(), answer: "Ya.".into() }), library_category: "Liturgi".into(), planning_title: "Doa pembuka".into(), liturgy_text: "Pemimpin: Damai sejahtera.\nJemaat: Amin.".into(), ..Default::default() } }], ..Default::default() }],
            progress: Progress {
                item: Some("i2".into()), done: vec!["i1".into()], run: 2, skipped: vec!["i3".into()],
                resume: Some(ResumePoint {
                    content: 42, occurrence: 2, confirmed_ms: 5000, segment_id: "pre".into(), presentation_id: "song".into(),
                    slide_id: "verse".into(), index: 7, revision: 3, hidden: vec!["bc".into()], preset: "Lirik".into(),
                }),
            },
            ..Default::default()
        }],
    }
}

fn json(lib: &Library) -> String {
    serde_json::to_string_pretty(lib).unwrap()
}

#[test]
fn copied_presentations_keep_distinct_ids_after_a_restart() {
    use engine::pp7;
    use prost::Message;
    let path = fresh("copied-presentations");
    let root = path.parent().unwrap();
    let libraries = root.join("Libraries");
    for name in ["Morning", "Noon", "Evening"] {
        let folder = libraries.join(name);
        std::fs::create_dir_all(&folder).unwrap();
        let file = if name == "Morning" { "Intro.PRO" } else { "Intro.pro" };
        let doc = pp7::Presentation {
            uuid: Some(pp7::Uuid { string: "shared".into() }),
            name: name.into(),
            ..Default::default()
        };
        std::fs::write(folder.join(file), doc.encode_to_vec()).unwrap();
    }
    std::fs::write(libraries.join("Noon/Empty.pro"), []).unwrap();
    let (lib, report) = engine::import::propresenter::import(root);
    assert_eq!(report.presentations, 3);
    assert!(report.skipped.iter().any(|(file, _)| file.ends_with("Empty.pro")));
    SqliteStore::open(&path).unwrap().import(&lib).unwrap();
    let reopened = SqliteStore::open(&path).unwrap().load().unwrap();
    let names: Vec<_> = reopened.presentations.iter().map(|p| p.name.as_str()).collect();
    assert_eq!(names, ["Evening", "Morning", "Noon"]);
    assert_eq!(json(&reopened), json(&engine::import::propresenter::import(root).0));
}

#[test]
fn a_failed_template_detach_rolls_back_the_whole_change() {
    let path = fresh("detach-template");
    let mut store = SqliteStore::open(&path).unwrap();
    let original = sample();
    let id = &original.templates[0].id;
    store.import(&original).unwrap();
    drop(store);
    let db = rusqlite::Connection::open(&path).unwrap();
    db.execute_batch("CREATE TRIGGER fail_on_rundown BEFORE INSERT ON plan
        WHEN NEW.kind = 'rundown' BEGIN SELECT RAISE(ABORT, 'write failed'); END").unwrap();
    drop(db);
    let mut store = SqliteStore::open(&path).unwrap();
    let mut detached = original.rundowns.clone();
    detached[0].template_id = None;
    assert!(store.detach_template(id, detached.iter()).is_err());
    assert_eq!(json(&store.load().unwrap()), json(&original));
    drop(store);
    let db = rusqlite::Connection::open(&path).unwrap();
    db.execute_batch("DROP TRIGGER fail_on_rundown").unwrap();
    drop(db);
    let mut store = SqliteStore::open(&path).unwrap();
    store.detach_template(id, detached.iter()).unwrap();
    let loaded = store.load().unwrap();
    assert!(!loaded.templates.iter().any(|t| t.id == *id));
    assert!(loaded.rundowns[0].template_id.is_none());
}

#[test]
fn restore_never_initializes_an_empty_file_or_another_apps_database() {
    use engine::store::backup;
    let path = fresh("invalid-backup");
    std::fs::write(&path, []).unwrap();
    assert!(backup::read(&path).is_err());
    assert_eq!(std::fs::metadata(&path).unwrap().len(), 0);

    let db = rusqlite::Connection::open(&path).unwrap();
    db.execute_batch("CREATE TABLE other (data TEXT)").unwrap();
    drop(db);
    let original = std::fs::read(&path).unwrap();
    assert!(backup::read(&path).is_err());
    assert_eq!(std::fs::read(&path).unwrap(), original);

    // A genuine backup from before plans and preset history is still readable.
    std::fs::remove_file(&path).unwrap();
    let mut old = sample();
    old.templates.clear();
    old.rundowns.clear();
    let mut store = SqliteStore::open(&path).unwrap();
    store.import(&old).unwrap();
    drop(store);
    let db = rusqlite::Connection::open(&path).unwrap();
    db.execute_batch("DROP TABLE plan; DROP TABLE preset_version; PRAGMA user_version = 1").unwrap();
    drop(db);
    assert_eq!(json(&backup::read(&path).unwrap()), json(&old));
    let mut truncated = std::fs::read(&path).unwrap();
    truncated.truncate(truncated.len() / 2);
    std::fs::write(&path, truncated).unwrap();
    assert!(backup::read(&path).is_err());
}

#[test]
fn quick_backups_are_independent_and_rotation_only_removes_our_snapshots() {
    use engine::store::backup;
    let path = fresh("quick-backups");
    let mut store = SqliteStore::open(&path).unwrap();
    let dir = path.with_file_name("backups");
    let first = backup::rotate(&store, &dir, 2, 300).unwrap();
    store.import(&sample()).unwrap();
    let second = backup::rotate(&store, &dir, 2, 300).unwrap();
    assert_ne!(first, second);
    assert!(backup::read(&first).unwrap().presentations.is_empty());
    assert_eq!(json(&backup::read(&second).unwrap()), json(&sample()));
    assert_eq!(backup::list(&dir)[0].0, second);
    let other = dir.join("library-0000000教00000Z.db");
    std::fs::write(&other, b"operator copy").unwrap();
    let third = backup::rotate(&store, &dir, 2, 299).unwrap();
    assert!(third.exists() && second.exists() && !first.exists());
    // Even after the unsuffixed name rotates out, older names must not be reused.
    let fourth = backup::rotate(&store, &dir, 2, 300).unwrap();
    let fifth = backup::rotate(&store, &dir, 2, 300).unwrap();
    assert_eq!(backup::list(&dir).into_iter().map(|x| x.0).collect::<Vec<_>>(), [fifth, fourth]);
    assert_eq!(std::fs::read(&other).unwrap(), b"operator copy");
}

#[test]
fn a_damaged_store_gives_way_to_the_newest_readable_backup() {
    use engine::store::backup;
    for damage in ["header", "pages", "document"] {
        let path = fresh(&format!("damaged-{damage}"));
        let dir = path.with_file_name("backups");
        let mut store = SqliteStore::open(&path).unwrap();
        store.import(&sample()).unwrap();
        let good = backup::rotate(&store, &dir, 5, 1_000).unwrap();
        std::fs::write(dir.join("library-19700101-003320Z.db"), b"a damaged newer backup").unwrap();
        drop(store);
        if damage == "document" {
            let db = rusqlite::Connection::open(&path).unwrap();
            db.execute("UPDATE presentation SET doc = substr(doc, 1, 20)", []).unwrap();
        } else {
            let mut bytes = std::fs::read(&path).unwrap();
            let from = if damage == "header" { 0 } else { 4096 };
            bytes[from..].fill(0x5a);
            std::fs::write(&path, bytes).unwrap();
        }
        // nothing to fall back to: the damaged store stays
        assert!(backup::open_or_recover(&path, &path.with_file_name("none"), 5_000).is_err(), "{damage}");
        let broken = std::fs::read(&path).unwrap();

        let (store, lib, taken) = backup::open_or_recover(&path, &dir, 5_000).unwrap();
        assert_eq!((json(&lib), taken), (json(&sample()), Some(1_000)), "{damage}");
        drop(store);
        let aside = path.with_extension(format!("damaged-{}.db", backup::stamp(5_000)));
        let kept = std::fs::read(aside).unwrap();
        // SQLite counts each open in the header of a file it can still read
        assert_eq!((kept.len(), &kept[100..]), (broken.len(), &broken[100..]), "{damage}");
        assert!(good.exists());
        assert_eq!(backup::open_or_recover(&path, &dir, 5_001).unwrap().2, None, "healthy again");
    }
}

#[test]
fn a_store_from_a_newer_version_is_never_replaced_and_restarts_keep_older_backups() {
    use engine::store::backup;
    let path = fresh("newer");
    let dir = path.with_file_name("backups");
    let store = SqliteStore::open(&path).unwrap();
    assert!(backup::due(&dir, 10_000));
    backup::rotate(&store, &dir, 5, 10_000).unwrap();
    assert!(!backup::due(&dir, 10_030) && !backup::due(&dir, 9_970), "a restart loop, or a clock set back a little");
    assert!(backup::due(&dir, 13_600) && backup::due(&dir, 6_000));
    drop(store);
    rusqlite::Connection::open(&path).unwrap().pragma_update(None, "user_version", 999).unwrap();
    assert!(backup::open_or_recover(&path, &dir, 20_000).err().unwrap().to_string().contains("newer"));
}

#[test]
fn edits_in_a_fresh_store_load_before_the_first_import() {
    let path = fresh("fresh-edits");
    let mut store = SqliteStore::open(&path).unwrap();
    let lib = sample();
    store.save_presentation(&lib.presentations[0]).unwrap();
    store.save_plan(engine::store::Plan::Template(&lib.templates[0])).unwrap();
    store.save_plan(engine::store::Plan::Rundown(&lib.rundowns[0])).unwrap();
    drop(store);
    let loaded = SqliteStore::open(&path).unwrap().load().unwrap();
    assert_eq!(json(&loaded), json(&Library {
        presentations: vec![lib.presentations[0].clone()],
        templates: lib.templates,
        rundowns: lib.rundowns,
        ..Default::default()
    }));
}

#[test]
fn round_trip_and_edits_lose_nothing() {
    let path = fresh("round_trip");
    let mut lib = sample();
    SqliteStore::open(&path).unwrap().import(&lib).unwrap();
    assert_eq!(json(&SqliteStore::open(&path).unwrap().load().unwrap()), json(&lib));

    let mut store = SqliteStore::open(&path).unwrap();
    lib.presentations[1].name = "Yohanes 3:16-17".into();
    store.save_presentation(&lib.presentations[1]).unwrap();
    let new = song("p5", "Baru", "Song", &["lagu baru"]);
    store.save_presentation(&new).unwrap();
    lib.presentations.push(new);
    store.delete_presentation("p1").unwrap();
    lib.presentations.remove(0);
    lib.playlists[1].children[0].name = "Natal 2026".into();
    store.save_playlist(Tree::Library, &lib.playlists[1]).unwrap();
    store.delete_playlist("l1").unwrap();
    lib.playlists.remove(0);
    let added = playlist("a2", "Instrumental", vec![]);
    store.save_playlist(Tree::Audio, &added).unwrap();
    lib.audio_playlists.push(added);
    lib.looks[0].text_backdrop = TextBackdrop::Soften;
    // An old background moves to the one that replaced it, and a file of the church stays.
    lib.looks[0].background = Some("generated:calm-blue".into());
    lib.looks[0].directions = ["art:cross", "silk", "off", "latar:golgota-senja-merah"].map(|scene| engine::model::SongDirection {
        scene: scene.into(), slide_id: scene.into(), ..Default::default() }).into();
    store.save_look(&lib.looks[0]).unwrap();
    lib.looks[0].background = background::current("generated:calm-blue");
    assert!(lib.looks[0].background.as_ref().unwrap().starts_with(background::PATH));
    lib.looks[0].directions[0].scene = "latar:jumat-agung-salib-di-tirai".into();
    lib.looks[0].directions[1].scene = background::current("silk").unwrap();
    lib.looks[0].directions[3].scene = "latar:jumat-agung-hujan-di-golgota".into();
    lib.backgrounds = vec![background::Made { id: "m1".into(), name: "Natal".into(), recipe: background::ready("laut-tenang").unwrap().recipe.clone() }];
    store.save_backgrounds(&lib.backgrounds).unwrap();
    assert!(store.save_look(&Look { id: "nope".into(), ..Default::default() }).is_err(), "an unknown look is not added");
    assert!(store.delete_presentation("p1").is_err(), "deleting a missing presentation must fail loudly");
    assert!(store.delete_playlist("l3").is_err(), "nested playlists are saved through their top-level folder");
    drop(store);

    let mut store = SqliteStore::open(&path).unwrap();
    store.verify().unwrap();
    assert_eq!(json(&store.load().unwrap()), json(&lib));
    assert!(store.search("Kasih-Mu", 10).unwrap().is_empty(), "a deleted presentation must leave the index");
}

#[test]
fn preset_history_is_atomic_bounded_and_paired_across_restarts() {
    let path = fresh("preset_versions");
    let mut store = SqliteStore::open(&path).unwrap();
    let mut look = Look { id: "p".into(), name: "Song".into(), ..Default::default() };
    let mut stage = StageLayout { id: "s".into(), name: look.name.clone(), ..Default::default() };
    let lib = Library { looks: vec![look.clone()], stage_layouts: vec![stage.clone()], ..Default::default() };
    store.import(&lib).unwrap();
    store.save_display_preset(&look, Some(&stage)).unwrap();
    look.background = Some("a".into());
    assert!(store.save_display_preset(&look, Some(&StageLayout::default())).is_err());
    assert!(store.preset_history("p").unwrap().is_empty());
    for i in 1..=14 {
        look.background = Some(format!("image{i}"));
        stage.size = [i as f32, 720.];
        store.save_display_preset(&look, Some(&stage)).unwrap();
    }
    stage.size = [99., 720.];
    store.save_stage_layout(&stage).unwrap();
    drop(store);
    let mut store = SqliteStore::open(&path).unwrap();
    let history = store.preset_history("p").unwrap();
    assert_eq!(history.len(), 12);
    let mut restored = SqliteStore::open(&fresh("transferred_versions")).unwrap();
    restored.import(&store.load().unwrap()).unwrap();
    restored.load_preset_versions(&history).unwrap();
    assert_eq!(restored.preset_history("p").unwrap(), history);
    for (i, (stamp, saved, old)) in history.into_iter().enumerate() {
        assert!(stamp > 0);
        let n = 14 - i;
        assert_eq!(saved.background, Some(format!("image{n}")));
        assert_eq!(old.unwrap().size, [n as f32, 720.]);
    }
    assert!(store.preset_history("other").unwrap().is_empty());
    store.import(&lib).unwrap();
    assert!(store.preset_history("p").unwrap().is_empty());
}

#[test]
fn search_finds_lyrics_as_typed() {
    let path = fresh("search");
    let mut store = SqliteStore::open(&path).unwrap();
    store.import(&sample()).unwrap();
    let ids = |q: &str| store.search(q, 10).unwrap().into_iter().map(|h| h.id).collect::<Vec<_>>();
    assert_eq!(ids("kasih"), ["p1", "p2"], "title match ranks above a lyric-only match");
    assert_eq!(ids("sungguh aja"), ["p1"], "every word must match, the last as a prefix");
    assert_eq!(ids("kasih-mu"), ["p1"]);
    assert_eq!(ids("kau'lah"), ["p1"], "typed apostrophe finds the curly one");
    assert_eq!(ids("wo ai"), ["p3"], "pinyin without tone marks");
    assert_eq!(ids("HALELUYA"), ["p3"]);
    assert_eq!(ids("begitu besar"), ["p2"]);
    assert_eq!(ids("rancangan damai"), ["p6"], "a picture slide's kept text is searchable");
    assert_eq!(json(&sample()).matches("source_text").count(), 1, "slides without kept text store no source_text key");
    assert!(ids("tidak ada").is_empty());
    for q in ["", "   ", "\"", "-", "AND OR NOT", "NEAR(a b)", "kasih*", "col:x", "\"kasih"] {
        store.search(q, 10).unwrap_or_else(|e| panic!("query {q:?} must not reach FTS syntax: {e}"));
    }
}

#[test]
fn search_treats_the_house_typography_as_plain() {
    // owner, 2026-12-11: slides use ’ “ ” …; operators type ' " ...
    let path = fresh("typography");
    let mut store = SqliteStore::open(&path).unwrap();
    let lib = Library { presentations: vec![song("t1", "Salib", "Song", &["Mereka berseru: “Salibkan Dia!”", "Halleluya… s’mua"])], ..Default::default() };
    store.import(&lib).unwrap();
    let ids = |q: &str| store.search(q, 10).unwrap().into_iter().map(|h| h.id).collect::<Vec<_>>();
    for q in ["\"Salibkan Dia!\"", "salibkan", "halleluya...", "s'mua", "s’mua"] {
        assert_eq!(ids(q), ["t1"], "{q}");
    }
}

/// The writer half of `killed_writer_leaves_a_whole_store`, started by it in a child process.
#[test]
#[ignore]
fn crash_writer() {
    let Ok(arg) = std::env::var("STORE_CRASH_WRITER") else { return };
    let (path, from) = arg.rsplit_once('|').unwrap();
    check::write_forever(Box::new(SqliteStore::open(path.as_ref()).unwrap()), from.parse().unwrap()).unwrap();
}

#[test]
fn killed_writer_leaves_a_whole_store() {
    let path = fresh("crash");
    let base = sample();
    SqliteStore::open(&path).unwrap().import(&base).unwrap();
    let exe = std::env::current_exe().unwrap();
    let spawn = |from: u64| {
        Command::new(&exe)
            .args(["--exact", "crash_writer", "--ignored", "--nocapture"])
            .env("STORE_CRASH_WRITER", format!("{}|{from}", path.display()))
            .stdout(Stdio::piped())
            .spawn()
    };
    let report = check::crash_loop(&base, 20, &spawn, &|| Ok(Box::new(SqliteStore::open(&path)?))).unwrap();
    assert!(report.steps > 20, "the writer must get saves done between kills ({} steps)", report.steps);
}

#[test]
fn importing_content_keeps_plans_and_progress_even_if_the_export_is_stale() {
    let path = fresh("content-only");
    let mut store = SqliteStore::open(&path).unwrap();
    let mut local = sample();
    let mut incoming = local.clone();
    incoming.presentations[0].name = "Imported song".into();
    local.rundowns[0].name = "Edited during import".into();
    local.rundowns[0].progress.run += 1;
    local.templates[0].name = "Current template".into();
    store.import(&local).unwrap();
    store.import_content(&incoming).unwrap();
    drop(store);

    let mut reopened = SqliteStore::open(&path).unwrap();
    let loaded = reopened.load().unwrap();
    assert_eq!(loaded.rundowns, local.rundowns);
    assert_eq!(loaded.templates, local.templates);
    assert_eq!(loaded.presentations[0].name, "Imported song");

    // A full backup restore still replaces plans.
    reopened.import(&incoming).unwrap();
    assert_eq!(reopened.load().unwrap().rundowns, incoming.rundowns);
}
