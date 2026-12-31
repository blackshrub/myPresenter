//! The library store's own thread: it saves edits and backs up at each local midnight, so the frame
//! thread never waits on a disk (a save takes 2-6 ms on the church PC's C:, 25-90 ms on its D:).
//! Background progress can be coalesced. Operator edits get a reply from the writer after commit.

use engine::model::{Library, Look, PlaylistNode, Presentation, Rundown, Template};
use engine::store::{Plan, SqliteStore, Store, Tree};
use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::Arc;
use std::sync::mpsc::{RecvTimeoutError, Sender, channel};
use std::thread::JoinHandle;
use std::time::Duration;

pub enum Save {
    /// Send the operator's acknowledgement only after this write succeeds.
    Confirm(Box<Save>, api::pb::Done, api::Reply),
    /// Ordered behind pending writes. Never read SQLite on the render thread.
    PresetHistory(String, api::Reply),
    Air(Option<String>),
    Presentation(Arc<Presentation>),
    /// New songs from other programs, in one transaction. True: back up the library before.
    Presentations(Vec<Arc<Presentation>>, bool),
    Removed(String),
    /// A top-level playlist of the library, whole.
    Playlist(PlaylistNode),
    Template(Arc<Template>),
    DetachTemplate(String, Vec<Arc<Rundown>>),
    /// A rundown by id, whole. None means deleted.
    Rundown(String, Option<Arc<Rundown>>),
    /// A look renamed with the presentations whose slides switch to it, in one transaction.
    RenameLook {
        from: String,
        to: String,
        presentations: Vec<Arc<Presentation>>,
    },
    /// A stage layout renamed with the presentations whose slides switch to it, in one transaction.
    RenameStageLayout {
        from: String,
        to: String,
        presentations: Vec<Arc<Presentation>>,
    },
    /// A look edited in Screens.
    Look(Look),
    AddDisplayPreset(Box<Look>, Option<Box<engine::model::StageLayout>>),
    /// Replace the audience and Stage layouts in one transaction.
    DisplayPreset(Box<Look>, Option<Box<engine::model::StageLayout>>),
    /// The backgrounds the church made, all of them.
    Backgrounds(Vec<background::Made>),
    /// A stage layout edited in Screens.
    StageLayout(engine::model::StageLayout),
    /// Content from ProPresenter replaces the library, keeping local plans and progress.
    /// The store is backed up first, so the library before it can be restored.
    Import(Box<Library>, Sender<Result<(), String>>),
    /// The library in a backup file replacing the store's (backed up first); `done` gets it.
    Restore(PathBuf, Sender<Result<Box<Library>, String>>),
    /// Settings changed the backup folder or how many backups are kept.
    Backups(PathBuf, usize),
}

fn preset_history(store: &SqliteStore, id: &str) -> Result<api::Answer, api::pb::Error> {
    use api::{convert, pb};
    let history = store.preset_history(id).map_err(|e| {
        eprintln!("preset history: {e}");
        api::library::error(pb::ErrorCode::Rejected, "Could not read the preset history.")
    })?;
    let versions = history.into_iter().map(|(replaced_ms, look, stage)| {
        let preset = pb::DisplayPreset {
            look: Some(convert::card_look(&look)),
            stage: stage.as_ref().map(|s| convert::stage_layout(s, &s.name)),
            name: look.name,
            own: None,
        };
        pb::PresetVersion {
            replaced_ms,
            preset: Some(preset),
            booth_offset_minutes: crate::wall::offset_minutes_at(replaced_ms),
        }
    }).collect();
    Ok(api::Answer::DisplayPresets(pb::DisplayPresetList { versions, ..Default::default() }))
}

impl Save {
    fn key(&self) -> String {
        match self {
            Save::Air(_) => "air".into(),
            Save::Presentation(p) => format!("p:{}", p.id),
            Save::Presentations(..) => "songs".into(),
            Save::Removed(id) => format!("p:{id}"),
            Save::Playlist(n) => format!("l:{}", n.id),
            Save::Confirm(save, ..) => save.key(),
            Save::Template(t) => format!("plan:{}", t.id),
            Save::DetachTemplate(id, _) | Save::Rundown(id, _) => format!("plan:{id}"),
            Save::RenameLook { from, to, .. } => format!("look:{from}:{to}"),
            Save::RenameStageLayout { from, to, .. } => format!("stage:{from}:{to}"),
            Save::Look(l) => format!("look:{}", l.id),
            Save::DisplayPreset(l, _) => format!("preset:{}", l.id),
            Save::AddDisplayPreset(l, _) => format!("new look:{}", l.id),
            Save::StageLayout(l) => format!("stage layout:{}", l.id),
            Save::Backgrounds(_) => "backgrounds".into(),
            Save::Import(..) | Save::Restore(..) => "import".into(),
            Save::PresetHistory(id, _) => format!("history:{id}"),
            Save::Backups(..) => "backups".into(),
        }
    }
}

/// Rundown `id` as the library holds it now (its progress included), for the store.
pub fn rundown(docs: &api::Library, id: &str) -> Save {
    Save::Rundown(id.to_owned(), docs.rundown(id).map(|e| e.doc.clone()))
}

/// What an applied API edit changes in the store (`docs` is the library after the edit, `id` the
/// object it changed or created).
pub fn save_for(command: &api::Command, docs: &api::Library, id: &str) -> Option<Save> {
    match command {
        api::Command::EditRundown(_) => Some(rundown(docs, id)),
        api::Command::EditTemplate(_) => Some(match docs.template(id) {
            Some(t) => Save::Template(t.doc.clone()),
            None => Save::DetachTemplate(id.to_owned(), docs.rundown_ids()
                .filter_map(|r| docs.rundown(r).map(|e| e.doc.clone())).collect()),
        }),
        api::Command::EditPresentation(e) => Some(match docs.presentation(&e.id) {
            Some(p) => Save::Presentation(p.doc.clone()),
            None => Save::Removed(e.id.clone()),
        }),
        api::Command::AddSongs { songs, first } => Some(Save::Presentations(
            songs.iter().filter_map(|s| docs.presentation(&s.id).map(|p| p.doc.clone())).collect(), *first,
        )),
        api::Command::Prepared(p) | api::Command::ApplyLyricFit(p) => docs
            .presentation(&p.id)
            .map(|p| Save::Presentation(p.doc.clone())),
        api::Command::EditPlaylist(e) => {
            fn holds(n: &PlaylistNode, id: &str) -> bool {
                n.id == id || n.children.iter().any(|c| holds(c, id))
            }
            docs.playlists()
                .iter()
                .find(|top| holds(top, &e.id))
                .map(|top| Save::Playlist(top.clone()))
        }
        api::Command::RenameLook(r) => {
            let to = r.to.trim();
            let uses = |p: &Presentation| {
                p.groups
                    .iter()
                    .flat_map(|g| &g.slides)
                    .flat_map(|s| &s.actions)
                    .any(
                        |a| matches!(a, engine::model::Action::AudienceLook { name } if name == to),
                    )
            };
            Some(Save::RenameLook {
                from: r.from.clone(),
                to: to.to_owned(),
                presentations: docs
                    .presentations()
                    .filter(|e| uses(&e.doc))
                    .map(|e| e.doc.clone())
                    .collect(),
            })
        }
        api::Command::RenameStageLayout(r) => {
            let to = r.to.trim();
            let uses = |p: &Presentation| {
                p.groups.iter().flat_map(|g| &g.slides).flat_map(|s| &s.actions).any(
                    |a| matches!(a, engine::model::Action::StageLayout { name, .. } if name == to),
                )
            };
            Some(Save::RenameStageLayout {
                from: r.from.clone(),
                to: to.to_owned(),
                presentations: docs
                    .presentations()
                    .filter(|e| uses(&e.doc))
                    .map(|e| e.doc.clone())
                    .collect(),
            })
        }
        _ => None, // live and setup commands change no stored object
    }
}

fn not_saved() -> api::pb::Error {
    api::library::error(api::pb::ErrorCode::SaveFailed,
        "Not saved. Check the drive on the booth computer. Then try again.")
}

pub fn confirm(tx: &Sender<Save>, change: Save, done: api::pb::Done, reply: api::Reply) {
    if let Err(std::sync::mpsc::SendError(Save::Confirm(_, _, reply))) =
        tx.send(Save::Confirm(Box::new(change), done, reply))
    {
        let _ = reply.send(Err(not_saved()));
    }
}

/// Moves `store` to its own thread. Dropping the sender lets the thread write what is queued and
/// end; join the handle before exiting so no edit is lost.
pub fn spawn(store: SqliteStore, backups: PathBuf, keep: usize) -> (Sender<Save>, JoinHandle<()>) {
    spawn_booth(None, store, backups, keep)
}

pub fn spawn_booth(
    folder: Option<PathBuf>,
    mut store: SqliteStore,
    backups: PathBuf,
    keep: usize,
) -> (Sender<Save>, JoinHandle<()>) {
    let (tx, rx) = channel::<Save>();
    let handle = std::thread::Builder::new()
        .name("store".into())
        .spawn(move || {
            crate::system::awaited_thread();
            let (mut backups, mut keep) = (backups, keep);
            let mut hour = crate::wall::now().0;
            let mut snapshot = folder.map(crate::backup::Publisher::new);
            loop {
                if let Some(s) = &mut snapshot { s.publish(&store, false); }
                let first = match rx.recv_timeout(Duration::from_secs(if snapshot.is_some() { 2 } else { 60 })) {
                    Ok(s) => Some(s),
                    Err(RecvTimeoutError::Timeout) => None,
                    Err(RecvTimeoutError::Disconnected) => {
                        if let Some(s) = &mut snapshot { s.publish(&store, true); }
                        return;
                    }
                };
                let mut latest: HashMap<String, Save> = HashMap::new();
                let now = || {
                    std::time::SystemTime::now()
                        .duration_since(std::time::UNIX_EPOCH)
                        .map_or(0, |d| d.as_secs())
                };
                let write = |store: &mut SqliteStore,
                             s: &Save,
                             backups: &std::path::Path,
                             keep: usize| {
                    let saved = match s {
                        Save::Presentation(p) => store.save_presentation(p),
                        Save::Presentations(docs, backup) => if *backup {
                            engine::store::backup::rotate(store, backups, keep, now()).map(|_| ())
                        } else { Ok(()) }.and_then(|()| store.save_presentations(docs.iter().map(AsRef::as_ref))),
                        Save::Removed(id) => store.delete_presentation(id),
                        Save::Playlist(n) => store.save_playlist(Tree::Library, n),
                        Save::Template(t) => store.save_plan(Plan::Template(t)),
                        Save::DetachTemplate(id, plans) => store.detach_template(id, plans.iter().map(AsRef::as_ref)),
                        Save::Rundown(_, Some(r)) => store.save_plan(Plan::Rundown(r)),
                        Save::Rundown(id, None) => store.delete_plan(id),
                        Save::RenameLook {
                            from,
                            to,
                            presentations,
                        } => {
                            let docs: Vec<&Presentation> =
                                presentations.iter().map(|p| p.as_ref()).collect();
                            store.rename_look(from, to, &docs)
                        }
                        Save::RenameStageLayout {
                            from,
                            to,
                            presentations,
                        } => {
                            let docs: Vec<&Presentation> =
                                presentations.iter().map(|p| p.as_ref()).collect();
                            store.rename_stage_layout(from, to, &docs)
                        }
                        Save::Look(l) => store.save_look(l),
                        Save::DisplayPreset(l, stage) => store.save_display_preset(l, stage.as_deref()),
                        Save::AddDisplayPreset(l, stage) => store.add_display_preset(l, stage.as_deref()),
                        Save::StageLayout(l) => store.save_stage_layout(l),
                        Save::Backgrounds(list) => store.save_backgrounds(list),
                        Save::Import(lib, done) => {
                            let r = engine::store::backup::rotate(store, backups, keep, now())
                                .and_then(|_| store.import_content(lib));
                            let _ = done.send(r.as_ref().map(|_| ()).map_err(|e| e.to_string()));
                            r
                        }
                        Save::Restore(path, done) => {
                            let r = engine::store::backup::read(path).and_then(|lib| {
                                engine::store::backup::rotate(store, backups, keep, now())?;
                                store.import(&lib)?;
                                Ok(lib)
                            });
                            let answer = match &r {
                                Ok(lib) => Ok(Box::new(lib.clone())),
                                Err(e) => Err(e.to_string()),
                            };
                            let _ = done.send(answer);
                            r.map(|_| ())
                        }
                        Save::Air(_) | Save::Backups(..) | Save::PresetHistory(..) | Save::Confirm(..) => Ok(()), // taken by the loop below
                    };
                    if let Err(e) = &saved {
                        eprintln!("not saved: {}: {e}", s.key()); // kept in memory; the next edit retries
                    }
                    saved.is_ok()
                };
                for s in first.into_iter().chain(rx.try_iter()) {
                    if let Save::Air(live) = s {
                        if let Some(p) = &mut snapshot { p.live(live); }
                        continue;
                    }
                    if let Some(p) = &mut snapshot && !matches!(s, Save::PresetHistory(..)) { p.dirty = true; }
                    if let Save::Backups(dir, k) = s {
                        (backups, keep) = (dir, k);
                        continue;
                    }
                    if matches!(
                        s,
                        Save::Confirm(..)
                            | Save::Presentations(..)
                            | Save::DetachTemplate(..)
                            | Save::RenameLook { .. }
                            | Save::RenameStageLayout { .. }
                            | Save::PresetHistory(..)
                            | Save::AddDisplayPreset(..)
                            | Save::DisplayPreset(..)
                            | Save::Import(..)
                            | Save::Restore(..)
                    ) {
                        // in order: saves queued before it hold the old name and must not land after it
                        for s in latest.drain().map(|(_, s)| s) {
                            write(&mut store, &s, &backups, keep);
                        }
                        if let Save::Confirm(change, done, reply) = s {
                            let saved = write(&mut store, &change, &backups, keep);
                            let _ = reply.send(if saved { Ok(api::Answer::Done(done)) } else { Err(not_saved()) });
                        } else if let Save::PresetHistory(id, reply) = s {
                            if !reply.is_closed() {
                                let _ = reply.send(preset_history(&store, &id));
                            }
                        } else {
                            write(&mut store, &s, &backups, keep);
                        }
                        continue;
                    }
                    latest.insert(s.key(), s); // a later edit of the same object replaces the earlier
                }
                for s in latest.into_values() {
                    write(&mut store, &s, &backups, keep);
                }
                // a backup each local midnight, when no service runs (UTC midnight is 07:00 WIB)
                let h = crate::wall::now().0;
                if h < hour
                    && let Err(e) = engine::store::backup::rotate(&store, &backups, keep, now())
                {
                    eprintln!("nightly backup to {} failed: {e}", backups.display());
                }
                hour = h;
            }
        })
        .expect("store thread");
    (tx, handle)
}

#[cfg(test)]
mod tests {
    use super::*;
    use engine::model as m;

    // Songs from another program arrive a few at a time. The library is backed up once, before the first.
    #[test]
    fn imported_songs_all_land_after_one_backup() {
        let dir = std::env::temp_dir().join(format!("mp-persist-songs-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        let (path, backups) = (dir.join("library.sqlite"), dir.join("backups"));
        let song = |id: &str, name: &str| Arc::new(m::Presentation { id: id.into(), name: name.into(), ..Default::default() });
        let mut store = SqliteStore::open(&path).unwrap();
        store.save_presentation(&song("old", "Old")).unwrap();
        let (tx, thread) = spawn(store, backups.clone(), 3);
        tx.send(Save::Presentations(vec![song("a", "A"), song("b", "B")], true)).unwrap();
        tx.send(Save::Presentations(vec![song("c", "C")], false)).unwrap();
        tx.send(Save::Presentation(song("a", "A corrected"))).unwrap();
        drop(tx);
        thread.join().unwrap();
        let library = SqliteStore::open(&path).unwrap().load().unwrap();
        let mut names: Vec<_> = library.presentations.iter().map(|p| p.name.as_str()).collect();
        names.sort_unstable();
        assert_eq!(names, ["A corrected", "B", "C", "Old"]);
        let kept = engine::store::backup::list(&backups);
        assert_eq!(kept.len(), 1);
        std::fs::remove_dir_all(&dir).unwrap();
    }

    // An edit sent to the store thread is on disk after the thread is joined: the core exits right
    // after an operator's last keystroke without losing it.
    #[test]
    fn a_stage_layout_rename_lands_after_older_saves() {
        use engine::model::{Action, Group, Screen, Slide, StageLayout};
        let dir = std::env::temp_dir().join(format!("mp-persist-stage-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        let deck = |layout: &str| m::Presentation {
            id: "d".into(),
            name: "Deck".into(),
            groups: vec![Group {
                slides: vec![Slide {
                    id: "s".into(),
                    actions: vec![Action::StageLayout {
                        screen_id: "stage".into(),
                        name: layout.into(),
                    }],
                    ..Default::default()
                }],
                ..Default::default()
            }],
            ..Default::default()
        };
        let lib = m::Library {
            presentations: vec![deck("Full")],
            stage_layouts: vec![StageLayout {
                name: "Full".into(),
                ..Default::default()
            }],
            screens: vec![Screen {
                id: "stage".into(),
                stage: true,
                stage_layout: Some("Full".into()),
                ..Default::default()
            }],
            ..Default::default()
        };
        let mut store = SqliteStore::open(&dir.join("library.db")).unwrap();
        store.import(&lib).unwrap();
        let (tx, handle) = spawn(store, dir.join("backups"), 3);
        tx.send(Save::Presentation(Arc::new(deck("Full")))).unwrap(); // queued before the rename
        tx.send(Save::RenameStageLayout {
            from: "Full".into(),
            to: "Pengumuman".into(),
            presentations: vec![Arc::new(deck("Pengumuman"))],
        })
        .unwrap();
        drop(tx);
        handle.join().unwrap();
        let loaded = SqliteStore::open(&dir.join("library.db"))
            .unwrap()
            .load()
            .unwrap();
        assert_eq!(loaded.stage_layouts[0].name, "Pengumuman");
        assert_eq!(
            loaded.screens[0].stage_layout.as_deref(),
            Some("Pengumuman")
        );
        assert_eq!(
            loaded.presentations[0].groups[0].slides[0].actions,
            [Action::StageLayout {
                screen_id: "stage".into(),
                name: "Pengumuman".into()
            }]
        );
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn operator_confirmation_follows_the_write_and_reports_a_stopped_writer() {
        let dir = std::env::temp_dir().join(format!("mp-confirm-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        let path = dir.join("library.db");
        let (tx, handle) = spawn(SqliteStore::open(&path).unwrap(), dir.join("backups"), 3);
        let edit = |tx: &Sender<Save>, change| {
            let (reply, result) = api::reply_channel();
            let done = api::pb::Done { id: "song".into(), revision: 7, ..Default::default() };
            confirm(tx, change, done, reply);
            result.blocking_recv().unwrap()
        };
        // A rejected write must not acknowledge the edit or poison later requests.
        assert!(edit(&tx, Save::Removed("missing".into())).is_err());
        let song = Arc::new(m::Presentation { id: "song".into(), name: "New".into(), ..Default::default() });
        let saved = edit(&tx, Save::Presentation(song)).unwrap();
        assert!(matches!(saved, api::Answer::Done(d) if d.id == "song" && d.revision == 7));
        drop(tx);
        handle.join().unwrap();
        assert_eq!(SqliteStore::open(&path).unwrap().load().unwrap().presentations[0].name, "New");
        let (tx, rx) = channel();
        drop(rx);
        assert!(edit(&tx, Save::Removed("song".into())).is_err());
        let _ = std::fs::remove_dir_all(&dir);
    }

    #[test]
    fn edits_reach_the_disk_before_exit() {
        let dir = std::env::temp_dir().join(format!("mp-persist-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        let song = |id: &str, name: &str| m::Presentation {
            id: id.into(),
            name: name.into(),
            library: "Song".into(),
            ..Default::default()
        };
        let lib = m::Library {
            presentations: vec![song("a", "Old"), song("b", "Gone")],
            ..Default::default()
        };
        let mut store = SqliteStore::open(&dir.join("library.db")).unwrap();
        store.import(&lib).unwrap();
        let (tx, handle) = spawn(store, dir.join("backups"), 3);
        for name in ["N", "Ne", "New"] {
            tx.send(Save::Presentation(Arc::new(song("a", name))))
                .unwrap(); // typing
        }
        tx.send(Save::Removed("b".into())).unwrap();
        // Settings moves the backups: an import backs up first, into the new folder
        tx.send(Save::Backups(dir.join("moved"), 2)).unwrap();
        let (done, heard) = channel();
        tx.send(Save::Import(
            Box::new(m::Library {
                presentations: vec![song("c", "Imported")],
                ..Default::default()
            }),
            done,
        ))
        .unwrap();
        heard.recv().unwrap().unwrap();
        let before = engine::store::backup::list(&dir.join("moved"));
        assert_eq!(before.len(), 1);
        let (done, heard) = channel();
        tx.send(Save::Restore(before[0].0.clone(), done)).unwrap();
        let restored = heard.recv().unwrap().unwrap();
        assert_eq!(restored.presentations[0].name, "New");
        drop(tx);
        handle.join().unwrap();
        let loaded = SqliteStore::open(&dir.join("library.db"))
            .unwrap()
            .load()
            .unwrap();
        let names: Vec<&str> = loaded
            .presentations
            .iter()
            .map(|p| p.name.as_str())
            .collect();
        assert_eq!(names, ["New"]);
        let _ = std::fs::remove_dir_all(&dir);
    }
}
