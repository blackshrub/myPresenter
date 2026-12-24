//! SQLite backend: one row per presentation and per top-level playlist holding its JSON document,
//! name and library as columns for result lists, and an FTS5 index over title and slide text.

use super::{rest, Plan, Result, Store, Tree};
use crate::model::{Library, Look, PlaylistNode, Presentation, StageLayout};
use rusqlite::{params, Connection, OptionalExtension, Row};
use serde::de::DeserializeOwned;
use std::path::Path;
use std::time::Duration;

/// Format of the JSON documents in the `doc` columns. Bump it, with a migration that rewrites the
/// documents, when the model changes in a way serde defaults cannot absorb.
const DOC_VERSION: i64 = 1;

/// Schema steps, append only; PRAGMA user_version counts how many have run.
const MIGRATIONS: &[&str] = &["
    -- seq: stable order (VACUUM keeps an INTEGER PRIMARY KEY) and the rowid of the FTS row.
    -- doc is TEXT so SQLite's JSON functions can rewrite documents in a migration.
    CREATE TABLE presentation (
        seq INTEGER PRIMARY KEY,
        id TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        library TEXT NOT NULL,
        v INTEGER NOT NULL,
        doc TEXT NOT NULL
    );
    CREATE TABLE playlist (
        seq INTEGER PRIMARY KEY,
        id TEXT NOT NULL UNIQUE,
        tree TEXT NOT NULL,
        v INTEGER NOT NULL,
        doc TEXT NOT NULL
    );
    CREATE TABLE library_rest (
        one INTEGER PRIMARY KEY CHECK (one = 1),
        v INTEGER NOT NULL,
        doc TEXT NOT NULL
    );
    -- Contentless: the text lives in the documents, the index only maps words to seq.
    -- remove_diacritics 2 folds the pinyin and accented lyrics (wǒ finds wo).
    CREATE VIRTUAL TABLE presentation_fts USING fts5(
        name, text, content = '', contentless_delete = 1, tokenize = 'unicode61 remove_diacritics 2'
    );
", "
    -- Templates and rundowns (kind 'template' or 'rundown'), one JSON document each.
    CREATE TABLE plan (
        seq INTEGER PRIMARY KEY,
        id TEXT NOT NULL UNIQUE,
        kind TEXT NOT NULL,
        v INTEGER NOT NULL,
        doc TEXT NOT NULL
    );
", "
    CREATE TABLE preset_version (
        seq INTEGER PRIMARY KEY,
        look_id TEXT NOT NULL,
        replaced_ms INTEGER NOT NULL,
        doc TEXT NOT NULL
    );
    CREATE INDEX preset_versions ON preset_version(look_id, seq);
"];

pub struct SqliteStore {
    db: Connection,
}

impl SqliteStore {
    pub fn open(path: &Path) -> Result<Self> {
        let mut db = Connection::open(path)?;
        // Windows releases a killed process's file lock with a delay: wait instead of failing the restart.
        db.busy_timeout(Duration::from_secs(5))?;
        // EXCLUSIVE before the first read: a second core process cannot open the store beside this
        // one, and WAL needs no shared-memory file. WAL + FULL: every commit is on disk before a
        // save returns, so a power cut keeps every acknowledged save.
        db.pragma_update(None, "locking_mode", "EXCLUSIVE")?;
        db.pragma_update(None, "journal_mode", "WAL")?;
        db.pragma_update(None, "synchronous", "FULL")?;
        let tx = db.transaction()?;
        let done = tx.pragma_query_value(None, "user_version", |r| r.get::<_, i64>(0))? as usize;
        if done > MIGRATIONS.len() {
            return Err(format!("{} was written by a newer myPresenter (schema {done})", path.display()).into());
        }
        for m in &MIGRATIONS[done..] {
            tx.execute_batch(m)?;
        }
        tx.pragma_update(None, "user_version", MIGRATIONS.len() as i64)?;
        // Up to 0.4.26 every save also filled a full-text table that nothing read: the app searches in
        // memory (api/src/search.rs). The empty table stays, so an older version still opens the file.
        if tx.query_row("SELECT EXISTS (SELECT 1 FROM presentation_fts_docsize)", [], |r| r.get(0))? {
            tx.execute_batch("INSERT INTO presentation_fts (presentation_fts) VALUES ('delete-all')")?;
        }
        tx.commit()?;
        Ok(Self { db })
    }
}

impl SqliteStore {
    /// A consistent copy of the store at `path` through SQLite's online backup, so a save in progress
    /// is either in the copy whole or not at all.
    pub fn backup_to(&self, path: &Path) -> Result<()> {
        let mut dst = Connection::open(path)?;
        let backup = rusqlite::backup::Backup::new(&self.db, &mut dst)?;
        backup.run_to_completion(256, Duration::ZERO, None)?;
        Ok(())
    }

    /// Saves `presentations`, and with `rest` the library's looks, screens, stage layouts and the
    /// like, its service playlists, templates and rundowns (replacing the stored ones), in one
    /// transaction: all of it is on disk or none.
    pub fn save_all(&mut self, presentations: &[&Presentation], rest: Option<&Library>) -> Result<()> {
        let tx = self.db.transaction()?;
        for p in presentations {
            put_presentation(&tx, p)?;
        }
        if let Some(lib) = rest {
            tx.execute("UPDATE library_rest SET v = ?1, doc = ?2 WHERE one = 1", params![DOC_VERSION, serde_json::to_string(&super::rest(lib))?])?;
            tx.execute("DELETE FROM playlist WHERE tree = ?1", [Tree::Library.name()])?;
            for n in &lib.playlists {
                put_playlist(&tx, Tree::Library, n)?;
            }
            tx.execute("DELETE FROM plan", [])?;
            for t in &lib.templates {
                put_plan(&tx, Plan::Template(t))?;
            }
            for r in &lib.rundowns {
                put_plan(&tx, Plan::Rundown(r))?;
            }
        }
        tx.commit()?;
        Ok(())
    }

    /// Renames stage layout `from` to `to` (with the layout a screen starts on) and saves
    /// `presentations`, the slides renamed with it, in one transaction.
    pub fn rename_stage_layout(&mut self, from: &str, to: &str, presentations: &[&Presentation]) -> Result<()> {
        let tx = self.db.transaction()?;
        let mut rest: Library = tx.query_row("SELECT v, doc FROM library_rest", [], |r| Ok(doc::<Library>(r, 1)))??;
        rest.rename_stage_layout(from, to)?;
        for p in presentations {
            put_presentation(&tx, p)?;
        }
        tx.execute("UPDATE library_rest SET v = ?1, doc = ?2 WHERE one = 1", params![DOC_VERSION, serde_json::to_string(&rest)?])?;
        tx.commit()?;
        Ok(())
    }

    /// Deleting a template materializes its items in dependent rundowns.
    /// A failure must leave the template and those rundowns together.
    pub fn detach_template<'a>(&mut self, id: &str, rundowns: impl Iterator<Item = &'a crate::model::Rundown>) -> Result<()> {
        let tx = self.db.transaction()?;
        tx.execute("DELETE FROM plan WHERE id = ?1 AND kind = 'template'", [id])?;
        for rundown in rundowns {
            put_plan(&tx, Plan::Rundown(rundown))?;
        }
        tx.commit()?;
        Ok(())
    }

    /// Renames look `from` to `to` (with the props' actions) and saves `presentations`, the slides
    /// renamed with it (Library::rename_look), in one transaction: all of it is on disk or none.
    pub fn rename_look(&mut self, from: &str, to: &str, presentations: &[&Presentation]) -> Result<()> {
        let tx = self.db.transaction()?;
        let mut rest: Library = tx.query_row("SELECT v, doc FROM library_rest", [], |r| Ok(doc::<Library>(r, 1)))??;
        rest.rename_look(from, to)?;
        for p in presentations {
            put_presentation(&tx, p)?;
        }
        tx.execute("UPDATE library_rest SET v = ?1, doc = ?2 WHERE one = 1", params![DOC_VERSION, serde_json::to_string(&rest)?])?;
        tx.commit()?;
        Ok(())
    }
}

impl SqliteStore {
    /// Many presentations in one step: all of them, or none.
    pub fn save_presentations<'a>(&mut self, docs: impl IntoIterator<Item = &'a Presentation>) -> Result<()> {
        let tx = self.db.transaction()?;
        for p in docs { put_presentation(&tx, p)?; }
        Ok(tx.commit()?)
    }

    /// Save only catalog metadata. A fresh store has no library_rest row yet.
    pub fn save_catalog(&mut self, lib: &Library) -> Result<()> {
        self.db.execute(
            "INSERT INTO library_rest (one, v, doc) VALUES (1, ?1, ?2)
             ON CONFLICT(one) DO UPDATE SET v = excluded.v, doc = excluded.doc",
            params![DOC_VERSION, serde_json::to_string(&super::rest(lib))?],
        )?;
        Ok(())
    }

    pub fn add_display_preset(&mut self, look: &Look, stage: Option<&StageLayout>) -> Result<()> {
        let tx = self.db.transaction()?;
        let mut rest: Library = tx.query_row("SELECT v, doc FROM library_rest", [], |r| Ok(doc::<Library>(r, 1)))??;
        if rest.looks.iter().any(|l| l.name.eq_ignore_ascii_case(&look.name))
            || stage.is_some_and(|stage| rest.stage_layouts.iter().any(|s| s.name.eq_ignore_ascii_case(&stage.name)))
        {
            return Err(format!("The preset {} already exists", look.name).into());
        }
        rest.looks.push(look.clone());
        rest.stage_layouts.extend(stage.cloned());
        tx.execute("UPDATE library_rest SET v = ?1, doc = ?2 WHERE one = 1", params![DOC_VERSION, serde_json::to_string(&rest)?])?;
        tx.commit()?;
        Ok(())
    }

    /// Replaces the look with `look`'s id (its layers and options; Screens edits them).
    pub fn save_look(&mut self, look: &Look) -> Result<()> {
        self.save_display_preset(look, None)
    }

    /// Keep the audience and confidence monitor edits together on disk.
    pub fn save_display_preset(&mut self, look: &Look, stage: Option<&StageLayout>) -> Result<()> {
        let tx = self.db.transaction()?;
        let mut rest: Library = tx.query_row("SELECT v, doc FROM library_rest", [], |r| Ok(doc::<Library>(r, 1)))??;
        let slot = rest.looks.iter_mut().find(|l| l.id == look.id).ok_or_else(|| format!("no look {}", look.id))?;
        let previous = rest.stage_layouts.iter().find(|s| s.name == slot.name);
        if slot != look || stage.is_some_and(|s| Some(s) != previous) {
            remember_preset(&tx, slot, previous)?;
        }
        *slot = look.clone();
        if let Some(layout) = stage {
            let found = rest.stage_layouts.iter_mut().find(|l| l.id == layout.id)
                .ok_or_else(|| format!("no stage layout {}", layout.id))?;
            *found = layout.clone();
        }
        tx.execute("UPDATE library_rest SET v = ?1, doc = ?2 WHERE one = 1", params![DOC_VERSION, serde_json::to_string(&rest)?])?;
        tx.commit()?;
        Ok(())
    }

    /// Replaces the stage layout with `layout`'s id (Screens edits its elements and size).
    pub fn save_stage_layout(&mut self, layout: &StageLayout) -> Result<()> {
        let tx = self.db.transaction()?;
        let mut rest: Library = tx.query_row("SELECT v, doc FROM library_rest", [], |r| Ok(doc::<Library>(r, 1)))??;
        let slot = rest.stage_layouts.iter_mut().find(|l| l.id == layout.id).ok_or_else(|| format!("no stage layout {}", layout.id))?;
        if slot != layout {
            if let Some(look) = rest.looks.iter().find(|l| l.name == slot.name) {
                remember_preset(&tx, look, Some(slot))?;
            }
        }
        *slot = layout.clone();
        tx.execute("UPDATE library_rest SET v = ?1, doc = ?2 WHERE one = 1", params![DOC_VERSION, serde_json::to_string(&rest)?])?;
        tx.commit()?;
        Ok(())
    }

    /// Replaces the backgrounds the church made.
    pub fn save_backgrounds(&mut self, list: &[background::Made]) -> Result<()> {
        let tx = self.db.transaction()?;
        let mut rest: Library = tx.query_row("SELECT v, doc FROM library_rest", [], |r| Ok(doc::<Library>(r, 1)))??;
        rest.backgrounds = list.to_vec();
        tx.execute("UPDATE library_rest SET v = ?1, doc = ?2 WHERE one = 1", params![DOC_VERSION, serde_json::to_string(&rest)?])?;
        tx.commit()?;
        Ok(())
    }

    /// Called only on a fresh, staged database before installing a transferred library.
    pub fn load_preset_versions(&mut self, history: &[(u64, Look, Option<StageLayout>)]) -> Result<()> {
        let tx = self.db.transaction()?;
        for (time, look, stage) in history.iter().rev() {
            tx.execute("INSERT INTO preset_version (look_id, replaced_ms, doc) VALUES (?1, ?2, ?3)",
                params![look.id, i64::try_from(*time)?, serde_json::to_string(&(look, stage))?])?;
        }
        tx.commit()?;
        Ok(())
    }

    /// A restore is an ordinary preset edit. It records the version that it replaces too.
    pub fn preset_history(&self, id: &str) -> Result<Vec<(u64, Look, Option<StageLayout>)>> {
        let mut query = self.db.prepare_cached(
            "SELECT replaced_ms, doc FROM preset_version WHERE look_id = ?1 ORDER BY seq DESC LIMIT ?2",
        )?;
        let mut rows = query.query(params![id, PRESET_VERSIONS])?;
        let mut out = Vec::new();
        let mut remaining = 4 * 1024 * 1024;
        while let Some(row) = rows.next()? {
            let json = row.get_ref(1)?.as_str()?;
            if json.len() > remaining {
                if out.is_empty() { return Err("Preset history is too large.".into()); }
                break;
            }
            remaining -= json.len();
            let (mut look, stage): (Look, _) = serde_json::from_str(json)?;
            look.renew_backgrounds();
            out.push((row.get::<_, i64>(0)?.try_into()?, look, stage));
        }
        Ok(out)
    }
}

const PRESET_VERSIONS: i64 = 12;

fn remember_preset(db: &Connection, look: &Look, stage: Option<&StageLayout>) -> Result<()> {
    let now = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH)
        .unwrap_or_default().as_millis() as i64;
    db.execute(
        "INSERT INTO preset_version(look_id, replaced_ms, doc) VALUES (?1, ?2, ?3)",
        params![look.id, now, serde_json::to_string(&(look, stage))?],
    )?;
    db.execute(
        "DELETE FROM preset_version WHERE look_id = ?1 AND seq NOT IN
         (SELECT seq FROM preset_version WHERE look_id = ?1 ORDER BY seq DESC LIMIT ?2)",
        params![look.id, PRESET_VERSIONS],
    )?;
    Ok(())
}

fn put_presentation(db: &Connection, p: &Presentation) -> Result<()> {
    db.prepare_cached(
        "INSERT INTO presentation (id, name, library, v, doc) VALUES (?1, ?2, ?3, ?4, ?5)
         ON CONFLICT (id) DO UPDATE SET name = excluded.name, library = excluded.library, v = excluded.v, doc = excluded.doc",
    )?
    .execute(params![p.id, p.name, p.library, DOC_VERSION, serde_json::to_string(p)?])?;
    Ok(())
}

fn put_playlist(db: &Connection, tree: Tree, node: &PlaylistNode) -> Result<()> {
    db.prepare_cached(
        "INSERT INTO playlist (id, tree, v, doc) VALUES (?1, ?2, ?3, ?4)
         ON CONFLICT (id) DO UPDATE SET tree = excluded.tree, v = excluded.v, doc = excluded.doc",
    )?
    .execute(params![node.id, tree.name(), DOC_VERSION, serde_json::to_string(node)?])?;
    Ok(())
}

fn put_plan(db: &Connection, doc: Plan) -> Result<()> {
    let (id, kind, json) = match doc {
        Plan::Template(t) => (&t.id, "template", serde_json::to_string(t)?),
        Plan::Rundown(r) => (&r.id, "rundown", serde_json::to_string(r)?),
    };
    db.prepare_cached(
        "INSERT INTO plan (id, kind, v, doc) VALUES (?1, ?2, ?3, ?4)
         ON CONFLICT (id) DO UPDATE SET kind = excluded.kind, v = excluded.v, doc = excluded.doc",
    )?
    .execute(params![id, kind, DOC_VERSION, json])?;
    Ok(())
}

/// The document in column `col`, whose version is in the column before it.
fn doc<T: DeserializeOwned>(r: &Row, col: usize) -> Result<T> {
    parse(r.get(col - 1)?, r.get_ref(col)?.as_str()?)
}

fn parse<T: DeserializeOwned>(v: i64, json: &str) -> Result<T> {
    if v != DOC_VERSION {
        return Err(format!("document format {v}, this build reads {DOC_VERSION}").into());
    }
    Ok(serde_json::from_str(json)?)
}

/// Reading the documents is most of the time that a start takes: share it between processors.
fn parse_all(texts: &[(i64, String)]) -> Result<Vec<Presentation>> {
    let threads = std::thread::available_parallelism().map_or(1, |n| n.get().min(8));
    // The error keeps its type: a start falls back to a backup only for a document that cannot be read
    let read = |part: &[(i64, String)]| part.iter().map(|(v, json)| parse(*v, json)).collect::<Result<Vec<Presentation>>>();
    std::thread::scope(|s| {
        let parts: Vec<_> = texts.chunks(texts.len().div_ceil(threads).max(128)).map(|part| s.spawn(move || read(part))).collect();
        let mut all = Vec::with_capacity(texts.len());
        for part in parts { all.append(&mut part.join().map_err(|_| "a document could not be read")??); }
        Ok(all)
    })
}

impl SqliteStore {
    /// A ProPresenter export has no myPresenter plans. Leave their rows
    /// untouched, including edits queued while the export was being read.
    pub fn import_content(&mut self, lib: &Library) -> Result<()> {
        self.replace_library(lib, false)
    }

    fn replace_library(&mut self, lib: &Library, replace_plans: bool) -> Result<()> {
        let tx = self.db.transaction()?;
        tx.execute_batch(
            "DELETE FROM presentation; DELETE FROM playlist; DELETE FROM library_rest; DELETE FROM preset_version;",
        )?;
        for p in &lib.presentations {
            put_presentation(&tx, p)?;
        }
        for t in Tree::ALL {
            for n in t.of(lib) {
                put_playlist(&tx, t, n)?;
            }
        }
        if replace_plans {
            tx.execute("DELETE FROM plan", [])?;
            for t in &lib.templates {
                put_plan(&tx, Plan::Template(t))?;
            }
            for r in &lib.rundowns {
                put_plan(&tx, Plan::Rundown(r))?;
            }
        }
        tx.execute("INSERT INTO library_rest (one, v, doc) VALUES (1, ?1, ?2)", params![DOC_VERSION, serde_json::to_string(&rest(lib))?])?;
        tx.commit()?;
        // The import passed through the WAL; move it into the database file and give the space back.
        self.db.query_row("PRAGMA wal_checkpoint(TRUNCATE)", [], |_| Ok(()))?;
        Ok(())
    }
}

impl Store for SqliteStore {
    fn import(&mut self, lib: &Library) -> Result<()> {
        self.replace_library(lib, true)
    }

    fn load(&self) -> Result<Library> {
        let rest = self.db.query_row("SELECT v, doc FROM library_rest", [], |r| Ok(doc::<Library>(r, 1))).optional()?;
        let mut lib = rest.transpose()?.unwrap_or_default();
        let mut st = self.db.prepare_cached("SELECT v, doc FROM presentation ORDER BY seq")?;
        let mut rows = st.query([])?;
        let mut texts: Vec<(i64, String)> = Vec::new();
        while let Some(r) = rows.next()? { texts.push((r.get(0)?, r.get(1)?)); }
        lib.presentations = parse_all(&texts)?;
        let mut st = self.db.prepare_cached("SELECT tree, v, doc FROM playlist ORDER BY seq")?;
        let mut rows = st.query([])?;
        while let Some(r) = rows.next()? {
            let tree = Tree::from_name(r.get_ref(0)?.as_str()?)?;
            tree.of_mut(&mut lib).push(doc(r, 2)?);
        }
        let mut st = self.db.prepare_cached("SELECT kind, v, doc FROM plan ORDER BY seq")?;
        let mut rows = st.query([])?;
        while let Some(r) = rows.next()? {
            match r.get_ref(0)?.as_str()? {
                "template" => lib.templates.push(doc(r, 2)?),
                _ => lib.rundowns.push(doc(r, 2)?),
            }
        }
        lib.renew_backgrounds();
        Ok(lib)
    }

    fn save_presentation(&mut self, p: &Presentation) -> Result<()> {
        let tx = self.db.transaction()?;
        put_presentation(&tx, p)?;
        tx.commit()?;
        Ok(())
    }

    fn delete_presentation(&mut self, id: &str) -> Result<()> {
        match self.db.execute("DELETE FROM presentation WHERE id = ?1", [id])? {
            0 => Err(format!("no presentation {id}").into()),
            _ => Ok(()),
        }
    }

    fn save_playlist(&mut self, tree: Tree, node: &PlaylistNode) -> Result<()> {
        put_playlist(&self.db, tree, node)
    }

    fn delete_playlist(&mut self, id: &str) -> Result<()> {
        match self.db.execute("DELETE FROM playlist WHERE id = ?1", [id])? {
            0 => Err(format!("no top-level playlist {id}").into()),
            _ => Ok(()),
        }
    }

    fn save_plan(&mut self, doc: Plan) -> Result<()> {
        put_plan(&self.db, doc)
    }

    fn delete_plan(&mut self, id: &str) -> Result<()> {
        self.db.execute("DELETE FROM plan WHERE id = ?1", [id])?;
        Ok(())
    }

    fn verify(&mut self) -> Result<()> {
        let first: String = self.db.query_row("PRAGMA integrity_check", [], |r| r.get(0))?;
        if first != "ok" {
            return Err(format!("integrity_check: {first}").into());
        }
        Ok(())
    }
}
