//! The library store: what survives a restart or a power cut. Only the core process opens it; the
//! UI goes through the core. The owner chose SQLite (2026-12-11) after the measured comparison with
//! Turso and redb (trail notes on the store); it stays behind the `Store` trait so a backend can be
//! swapped by measuring it with store_check.
//!
//! Every backend keeps presentations and top-level playlists as one serialized document each, plus
//! one document for the rest of the Library, so model changes rarely need a schema change.

pub mod backup;
pub mod check;
mod sqlite;

pub use sqlite::SqliteStore;

use crate::model::{Element, Library, PlaylistNode, Presentation, Rundown, Template};

/// A template or a rundown, as the store keeps them (one row each, in the `plan` table).
pub enum Plan<'a> {
    Template(&'a Template),
    Rundown(&'a Rundown),
}

pub type Result<T> = std::result::Result<T, Box<dyn std::error::Error + Send + Sync>>;

/// Which of the Library's playlist trees a playlist belongs to.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Tree {
    Library,
    Media,
    Audio,
}

impl Tree {
    pub const ALL: [Tree; 3] = [Tree::Library, Tree::Media, Tree::Audio];

    pub fn name(self) -> &'static str {
        match self {
            Tree::Library => "library",
            Tree::Media => "media",
            Tree::Audio => "audio",
        }
    }

    pub fn from_name(name: &str) -> Result<Tree> {
        Tree::ALL.into_iter().find(|t| t.name() == name).ok_or_else(|| format!("unknown playlist tree {name:?}").into())
    }

    pub fn of(self, lib: &Library) -> &Vec<PlaylistNode> {
        match self {
            Tree::Library => &lib.playlists,
            Tree::Media => &lib.media_playlists,
            Tree::Audio => &lib.audio_playlists,
        }
    }

    pub fn of_mut(self, lib: &mut Library) -> &mut Vec<PlaylistNode> {
        match self {
            Tree::Library => &mut lib.playlists,
            Tree::Media => &mut lib.media_playlists,
            Tree::Audio => &mut lib.audio_playlists,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Hit {
    pub id: String,
    pub name: String,
    pub library: String,
}

pub trait Store {
    /// Replaces everything with `lib` in one transaction.
    fn import(&mut self, lib: &Library) -> Result<()>;
    fn load(&self) -> Result<Library>;
    /// Replaces the presentation with the same id in place, or adds it after the others.
    fn save_presentation(&mut self, p: &Presentation) -> Result<()>;
    /// An unknown id is an error, so a caller's mistake cannot pass for a delete.
    fn delete_presentation(&mut self, id: &str) -> Result<()>;
    /// `node` is a top-level node of `tree` with its subtree; for a nested playlist save its
    /// top-level folder. Replaces in place, or adds it after the others.
    fn save_playlist(&mut self, tree: Tree, node: &PlaylistNode) -> Result<()>;
    /// Top-level ids only; an unknown id is an error.
    fn delete_playlist(&mut self, id: &str) -> Result<()>;
    /// A template or a rundown (`doc`), replacing the one with its id in place, or after the others.
    fn save_plan(&mut self, doc: Plan) -> Result<()>;
    /// A template or rundown id; an unknown id is no error (the core deletes what it holds).
    fn delete_plan(&mut self, id: &str) -> Result<()>;
    /// Presentations whose title or slide text holds every word of `query` as a word or word
    /// prefix, best first.
    fn search(&self, query: &str, limit: usize) -> Result<Vec<Hit>>;
    /// Reads every stored byte, not only what `load` parses; for startup and the crash checks.
    fn verify(&mut self) -> Result<()>;
}

/// What search covers besides the title: the text of every text box, and the kept text of picture
/// slides. Notes stay out (cues, not lyrics).
pub fn slide_text(p: &Presentation) -> String {
    let mut text = String::new();
    for s in p.groups.iter().flat_map(|g| &g.slides) {
        for e in &s.elements {
            if let Element::Text(t) = e {
                text.push_str(&t.text);
                text.push('\n');
            }
        }
        for para in s.source_text.iter().flat_map(|t| &t.paragraphs) {
            text.push_str(para);
            text.push('\n');
        }
    }
    text
}

/// The Library without presentations and playlists, stored as one document: a field added to the
/// model later is stored without a schema change.
pub fn rest(lib: &Library) -> Library {
    Library {
        presentations: Vec::new(),
        playlists: Vec::new(),
        media_playlists: Vec::new(),
        audio_playlists: Vec::new(),
        templates: Vec::new(),
        rundowns: Vec::new(),
        ..lib.clone()
    }
}
