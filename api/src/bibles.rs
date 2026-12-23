//! The Bibles that clients can look up. A text is read from its file when it is asked for, and leaves
//! memory after ten quiet minutes: eleven of them hold about 50 MB.

use crate::library::error;
use crate::pb;
use engine::bible::Bible;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex, RwLock};
use std::time::{Duration, Instant};

const QUIET: Duration = Duration::from_secs(600);

#[derive(Default)]
pub struct Bibles {
    all: RwLock<Vec<Arc<Entry>>>,
    /// The thread that forgets quiet texts runs.
    watched: AtomicBool,
}

struct Entry {
    info: pb::BibleInfo,
    /// None: given in memory, and it stays there.
    file: Option<PathBuf>,
    text: Mutex<Option<(Arc<Bible>, Instant)>>,
}

/// What the list of Bibles shows of a file, without keeping its verses.
pub fn info(file: &Path) -> Result<pb::BibleInfo, String> {
    #[derive(serde::Deserialize)]
    struct Head {
        abbreviation: String,
        name: String,
        language: String,
        copyright: String,
        books: Vec<serde::de::IgnoredAny>,
    }
    let head: Head = read(file)?;
    Ok(pb::BibleInfo {
        abbreviation: head.abbreviation, name: head.name, language: head.language,
        copyright: head.copyright, books: head.books.len() as u32,
    })
}

fn read<T: serde::de::DeserializeOwned>(file: &Path) -> Result<T, String> {
    let bytes = std::fs::read(file).map_err(|e| e.to_string())?;
    serde_json::from_slice(&bytes).map_err(|e| e.to_string())
}

impl Entry {
    fn loaded(&self) -> Option<Arc<Bible>> {
        let mut text = self.text.lock().expect("Bible");
        let (bible, used) = text.as_mut()?;
        *used = Instant::now();
        Some(bible.clone())
    }

    fn forget(&self, quiet: Duration) -> bool {
        let mut text = self.text.lock().expect("Bible");
        if self.file.is_some() && text.as_ref().is_some_and(|(_, used)| used.elapsed() >= quiet) { *text = None; }
        self.file.is_some() && text.is_some()
    }
}

impl Bibles {
    pub(crate) fn set(&self, bibles: Vec<Bible>) {
        *self.all.write().expect("Bibles") = bibles.into_iter().map(|b| Arc::new(Entry {
            info: pb::BibleInfo {
                abbreviation: b.abbreviation.clone(), name: b.name.clone(), language: b.language.clone(),
                copyright: b.copyright.clone(), books: b.books.len() as u32,
            },
            file: None,
            text: Mutex::new(Some((Arc::new(b), Instant::now()))),
        })).collect();
    }

    pub(crate) fn set_files(&self, files: Vec<(pb::BibleInfo, PathBuf)>) {
        *self.all.write().expect("Bibles") = files.into_iter()
            .map(|(info, file)| Arc::new(Entry { info, file: Some(file), text: Mutex::default() })).collect();
    }

    pub(crate) fn list(&self) -> Vec<pb::BibleInfo> {
        self.all.read().expect("Bibles").iter().map(|b| b.info.clone()).collect()
    }

    fn entries(&self) -> Vec<Arc<Entry>> {
        self.all.read().expect("Bibles").clone()
    }

    /// Reads the text when it is not in memory: tens of milliseconds, never on the frame thread.
    fn text(self: &Arc<Self>, entry: &Entry) -> Result<Arc<Bible>, pb::Error> {
        if let Some(bible) = entry.loaded() { return Ok(bible); }
        let mut text = entry.text.lock().expect("Bible");
        if let Some((bible, _)) = &*text { return Ok(bible.clone()); }
        let file = entry.file.as_deref().expect("a Bible without a file is in memory");
        let bible: Bible = read(file)
            .map_err(|e| error(pb::ErrorCode::Rejected, format!("{} cannot be read: {e}", entry.info.abbreviation)))?;
        let bible = Arc::new(bible);
        *text = Some((bible.clone(), Instant::now()));
        drop(text);
        self.watch();
        Ok(bible)
    }

    fn watch(self: &Arc<Self>) {
        if self.watched.swap(true, Ordering::AcqRel) { return; }
        let shelf = Arc::downgrade(self);
        std::thread::spawn(move || loop {
            std::thread::sleep(QUIET / 2);
            let Some(shelf) = shelf.upgrade() else { return; };
            // Cleared first: a text read from here on starts the next watch or is seen below.
            shelf.watched.store(false, Ordering::Release);
            if !shelf.forget(QUIET) || shelf.watched.swap(true, Ordering::AcqRel) { return; }
        });
    }

    /// True while a text that has a file is in memory.
    fn forget(&self, quiet: Duration) -> bool {
        self.entries().iter().fold(false, |held, b| b.forget(quiet) || held)
    }

    pub(crate) fn find(self: &Arc<Self>, abbreviation: &str) -> Result<Arc<Bible>, pb::Error> {
        let all = self.entries();
        if all.is_empty() {
            return Err(error(pb::ErrorCode::Rejected, "the Bibles are still loading"));
        }
        let entry = all.iter().find(|b| b.info.abbreviation.eq_ignore_ascii_case(abbreviation))
            .ok_or_else(|| error(pb::ErrorCode::NotFound, format!("no Bible {abbreviation}")))?;
        self.text(entry)
    }

    /// The Bibles that tell scripture boxes apart: Indonesian and English (the church's slides).
    pub(crate) fn scripture(self: &Arc<Self>) -> Vec<Arc<Bible>> {
        self.entries().iter().filter(|b| b.compares()).filter_map(|b| self.text(b).ok()).collect()
    }

    /// The same without reading a file, for the frame thread: all of them or none. With none a box of
    /// a scripture presentation counts as scripture and stays as typed.
    pub(crate) fn scripture_in_memory(&self) -> Vec<Arc<Bible>> {
        self.entries().iter().filter(|b| b.compares()).map(|b| b.loaded()).collect::<Option<_>>().unwrap_or_default()
    }
}

impl Entry {
    fn compares(&self) -> bool {
        matches!(self.info.language.as_str(), "id" | "en")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_text_is_read_when_asked_for_and_forgotten_after_a_quiet_time() {
        let data = Path::new(env!("CARGO_MANIFEST_DIR")).join("../data/bibles");
        let files: Vec<_> = ["KJV", "CUVS"].map(|n| data.join(format!("{n}.json")))
            .into_iter().map(|f| (info(&f).unwrap(), f)).collect();
        let bibles = Arc::new(Bibles::default());
        assert!(bibles.find("KJV").is_err(), "still loading");
        bibles.set_files(files);
        assert_eq!(bibles.list()[0].abbreviation, "KJV");
        assert!(bibles.scripture_in_memory().is_empty());
        assert!(bibles.find("none").is_err());
        let kjv = bibles.find("kjv").unwrap();
        assert_eq!(kjv.books.len() as u32, bibles.list()[0].books);
        assert!(Arc::ptr_eq(&kjv, &bibles.scripture_in_memory()[0]), "only id and en compare");
        assert!(bibles.forget(QUIET), "just used");
        assert!(!bibles.forget(Duration::ZERO));
        assert!(bibles.scripture_in_memory().is_empty());
        assert_eq!(bibles.scripture().len(), 1);
    }
}
