//! Prototype: one JSON file per presentation and per top-level playlist (as ProPresenter keeps
//! .pro files), an index file for order and the rest of the Library, search in memory. Every write
//! goes to a temporary file, is synced, then renamed over the old one.

use crate::mem_search::MemSearch;
use engine::model::{Library, PlaylistNode, Presentation};
use engine::store::{rest, Hit, Result, Store, Tree};
use serde::{Deserialize, Serialize};
use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};

#[derive(Serialize, Deserialize, Default)]
struct Index {
    presentations: Vec<String>,
    playlists: Vec<(String, String)>,
    rest: Library,
}

pub struct FilesStore {
    dir: PathBuf,
    index: Index,
    search: MemSearch,
}

fn write_atomic(path: &Path, bytes: &[u8]) -> Result<()> {
    let tmp = path.with_extension("tmp");
    let mut f = fs::File::create(&tmp)?;
    f.write_all(bytes)?;
    f.sync_all()?;
    drop(f);
    fs::rename(&tmp, path)?;
    // shortcut: the rename itself is only made durable on unix (directory fsync); Windows would need
    // MoveFileExW with MOVEFILE_WRITE_THROUGH.
    #[cfg(unix)]
    fs::File::open(path.parent().unwrap())?.sync_all()?;
    Ok(())
}

impl FilesStore {
    pub fn open(dir: &Path) -> Result<Self> {
        fs::create_dir_all(dir.join("p"))?;
        fs::create_dir_all(dir.join("l"))?;
        let index = match fs::read(dir.join("index.json")) {
            Ok(bytes) => serde_json::from_slice(&bytes)?,
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Index::default(),
            Err(e) => return Err(e.into()),
        };
        let mut store = Self { dir: dir.to_owned(), index, search: MemSearch::default() };
        for p in store.load()?.presentations {
            store.search.put(&p);
        }
        Ok(store)
    }

    fn file(&self, kind: &str, id: &str) -> Result<PathBuf> {
        if id.is_empty() || !id.chars().all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '_') {
            return Err(format!("id {id:?} is not a safe file name").into());
        }
        Ok(self.dir.join(kind).join(format!("{id}.json")))
    }

    fn write_index(&self) -> Result<()> {
        write_atomic(&self.dir.join("index.json"), &serde_json::to_vec(&self.index)?)
    }
}

impl Store for FilesStore {
    fn import(&mut self, lib: &Library) -> Result<()> {
        for p in &lib.presentations {
            write_atomic(&self.file("p", &p.id)?, &serde_json::to_vec(p)?)?;
        }
        let mut playlists = Vec::new();
        for t in Tree::ALL {
            for n in t.of(lib) {
                write_atomic(&self.file("l", &n.id)?, &serde_json::to_vec(n)?)?;
                playlists.push((t.name().to_owned(), n.id.clone()));
            }
        }
        self.index = Index { presentations: lib.presentations.iter().map(|p| p.id.clone()).collect(), playlists, rest: rest(lib) };
        self.write_index()?;
        self.search = MemSearch::default();
        lib.presentations.iter().for_each(|p| self.search.put(p));
        Ok(())
    }

    fn load(&self) -> Result<Library> {
        let mut lib = self.index.rest.clone();
        for id in &self.index.presentations {
            lib.presentations.push(serde_json::from_slice(&fs::read(self.file("p", id)?)?)?);
        }
        for (tree, id) in &self.index.playlists {
            Tree::from_name(tree)?.of_mut(&mut lib).push(serde_json::from_slice(&fs::read(self.file("l", id)?)?)?);
        }
        Ok(lib)
    }

    fn save_presentation(&mut self, p: &Presentation) -> Result<()> {
        // The file before the index, so the index never names a missing file.
        write_atomic(&self.file("p", &p.id)?, &serde_json::to_vec(p)?)?;
        if !self.index.presentations.contains(&p.id) {
            self.index.presentations.push(p.id.clone());
            self.write_index()?;
        }
        self.search.put(p);
        Ok(())
    }

    fn delete_presentation(&mut self, id: &str) -> Result<()> {
        let pos = self.index.presentations.iter().position(|x| x == id).ok_or_else(|| format!("no presentation {id}"))?;
        self.index.presentations.remove(pos);
        self.write_index()?;
        fs::remove_file(self.file("p", id)?)?;
        self.search.remove(id);
        Ok(())
    }

    fn save_playlist(&mut self, tree: Tree, node: &PlaylistNode) -> Result<()> {
        write_atomic(&self.file("l", &node.id)?, &serde_json::to_vec(node)?)?;
        match self.index.playlists.iter_mut().find(|(_, id)| *id == node.id) {
            Some(entry) if entry.0 == tree.name() => return Ok(()),
            Some(entry) => entry.0 = tree.name().to_owned(),
            None => self.index.playlists.push((tree.name().to_owned(), node.id.clone())),
        }
        self.write_index()
    }

    fn delete_playlist(&mut self, id: &str) -> Result<()> {
        let pos = self.index.playlists.iter().position(|(_, x)| x == id).ok_or_else(|| format!("no top-level playlist {id}"))?;
        self.index.playlists.remove(pos);
        self.write_index()?;
        fs::remove_file(self.file("l", id)?)?;
        Ok(())
    }

    fn search(&self, query: &str, limit: usize) -> Result<Vec<Hit>> {
        Ok(self.search.search(query, limit))
    }

    fn verify(&mut self) -> Result<()> {
        // No checksums: parsing every file is the whole check.
        self.load().map(|_| ())
    }
}
