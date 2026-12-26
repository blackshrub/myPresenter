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
    /// Where a Bible that is added in the app goes.
    folder: std::sync::OnceLock<PathBuf>,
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
        copyright: head.copyright, books: head.books.len() as u32, added: false,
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
                copyright: b.copyright.clone(), books: b.books.len() as u32, added: false,
            },
            file: None,
            text: Mutex::new(Some((Arc::new(b), Instant::now()))),
        })).collect();
    }

    pub(crate) fn set_files(&self, files: Vec<(pb::BibleInfo, PathBuf)>) {
        let folder = self.folder.get();
        *self.all.write().expect("Bibles") = files.into_iter().map(|(mut info, file)| {
            info.added = folder.is_some_and(|f| file.parent() == Some(f));
            Arc::new(Entry { info, file: Some(file), text: Mutex::default() })
        }).collect();
    }

    pub(crate) fn set_folder(&self, folder: PathBuf) { let _ = self.folder.set(folder); }

    /// Reads a Bible file, saves it under the names the operator chose, or removes one that was added here.
    pub(crate) fn import(&self, request: pb::ImportBible) -> Result<Vec<pb::BibleInfo>, pb::Error> {
        let refuse = |e: String| error(pb::ErrorCode::Rejected, e);
        let folder = self.folder.get().ok_or_else(|| refuse("This computer has no folder for Bibles.".into()))?;
        if !request.remove.is_empty() {
            let mut all = self.all.write().expect("Bibles");
            let at = all.iter().position(|b| b.info.added && b.info.abbreviation == request.remove)
                .ok_or_else(|| error(pb::ErrorCode::NotFound, "BIBLE_NOT_ADDED"))?;
            std::fs::remove_file(all[at].file.as_deref().expect("an added Bible has a file")).map_err(|e| refuse(e.to_string()))?;
            all.remove(at);
            drop(all);
            return Ok(self.list());
        }
        let mut bible = engine::import::bibles::read(Path::new(&request.path)).map_err(|_| refuse("BIBLE_NOT_READ".into()))?;
        let Some(info) = request.info else {
            return Ok(vec![pb::BibleInfo {
                abbreviation: bible.abbreviation, name: bible.name, language: bible.language,
                copyright: bible.copyright, books: bible.books.len() as u32, added: false,
            }]);
        };
        let short = info.abbreviation.trim();
        if short.is_empty() || short.chars().count() > 12 || !short.chars().all(|c| c.is_alphanumeric()) || info.name.trim().is_empty() {
            return Err(error(pb::ErrorCode::BadRequest, "BIBLE_NAMES"));
        }
        let taken = |all: &[Arc<Entry>]| all.iter().any(|b| !b.info.added && b.info.abbreviation.eq_ignore_ascii_case(short));
        if taken(&self.entries()) { return Err(refuse("BIBLE_EXISTS".into())); }
        (bible.abbreviation, bible.name, bible.copyright) = (short.to_owned(), info.name.trim().to_owned(), info.copyright.trim().to_owned());
        if bible.language != info.language { bible.speak(&info.language); }
        let saved = pb::BibleInfo {
            abbreviation: bible.abbreviation.clone(), name: bible.name.clone(), language: bible.language.clone(),
            copyright: bible.copyright.clone(), books: bible.books.len() as u32, added: true,
        };
        let file = folder.join(format!("{}.json", short.to_lowercase()));
        let part = file.with_extension("part");
        std::fs::create_dir_all(folder).and_then(|()| std::fs::write(&part, serde_json::to_vec(&bible).expect("a Bible as JSON")))
            .and_then(|()| std::fs::rename(&part, &file)).map_err(|e| refuse(e.to_string()))?;
        let mut all = self.all.write().expect("Bibles");
        all.retain(|b| !b.info.abbreviation.eq_ignore_ascii_case(short));
        all.push(Arc::new(Entry { info: saved, file: Some(file), text: Mutex::default() }));
        drop(all);
        Ok(self.list())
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

    #[test]
    fn the_king_james_text_has_no_marks_of_its_source_file() {
        // The source put added words in brackets, the words of Jesus between ‹ and ›, and the Hebrew letter in the verse (#20)
        let kjv: engine::bible::Bible = read(&Path::new(env!("CARGO_MANIFEST_DIR")).join("../data/bibles/KJV.json")).unwrap();
        let verses = || kjv.books.iter().flat_map(|b| b.chapters.iter().flatten());
        assert_eq!(verses().count(), 31_102);
        assert_eq!(verses().find(|v| v.contains(['[', ']', '‹', '›'])), None);
        assert_eq!(kjv.books[18].chapters[118][104], "Thy word is a lamp unto my feet, and a light unto my path.");
    }

    #[test]
    fn the_chinese_bibles_are_whole() {
        // The source of the 1919 text had lost characters ("?") and verses that held only "a"
        let read = |name: &str| -> engine::bible::Bible {
            read(&Path::new(env!("CARGO_MANIFEST_DIR")).join(format!("../data/bibles/{name}.json"))).unwrap()
        };
        let (simple, full) = (read("CUVS"), read("CUVT"));
        assert_eq!((simple.language.as_str(), full.language.as_str()), ("zh", "zh"));
        for bible in [&simple, &full] {
            let verses = || bible.books.iter().flat_map(|b| b.chapters.iter().flatten());
            assert_eq!(verses().count(), 31_103); // 3 John 15 has its own verse
            assert_eq!(verses().find(|v| v.is_empty() || v.contains(['?', 'a', '{', '}', '\u{fffd}'])), None);
        }
        let john = |bible: &engine::bible::Bible| bible.books[42].chapters[2][15].clone();
        assert!(john(&simple).contains("将他的独生子赐给他们"));
        assert!(john(&full).contains("將他的獨生子賜給他們"));
        assert_eq!((simple.books[1].name.as_str(), full.books[1].name.as_str()), ("出埃及记", "出埃及記"));
    }

    #[test]
    fn a_bible_from_a_file_is_read_saved_replaced_and_removed() {
        let dir = std::env::temp_dir().join(format!("mp-bibles-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&dir);
        std::fs::create_dir_all(&dir).unwrap();
        let file = dir.join("contoh.xml");
        std::fs::write(&file, r#"<XMLBIBLE biblename="Alkitab Contoh"><INFORMATION><language>IND</language></INFORMATION><BIBLEBOOK bnumber="43"><CHAPTER cnumber="3"><VERS vnumber="16">Kasih</VERS></CHAPTER></BIBLEBOOK></XMLBIBLE>"#).unwrap();
        let path = file.to_string_lossy().into_owned();
        let bibles = Arc::new(Bibles::default());
        let data = Path::new(env!("CARGO_MANIFEST_DIR")).join("../data/bibles/KJV.json");
        assert!(bibles.import(pb::ImportBible { path: path.clone(), ..Default::default() }).is_err(), "no folder");
        bibles.set_folder(dir.join("own"));
        bibles.set_files(vec![(info(&data).unwrap(), data)]);
        let mut found = bibles.import(pb::ImportBible { path: path.clone(), ..Default::default() }).unwrap().remove(0);
        assert_eq!((found.name.as_str(), found.language.as_str(), found.books), ("Alkitab Contoh", "id", 1));
        assert_eq!(bibles.list().len(), 1, "a look saves nothing");
        let save = |info: &pb::BibleInfo| bibles.import(pb::ImportBible { path: path.clone(), info: Some(info.clone()), ..Default::default() });
        for wrong in ["", "../x", "KJV"] {
            found.abbreviation = wrong.into();
            assert!(save(&found).is_err(), "{wrong:?}");
        }
        found.abbreviation = "ALC".into();
        assert_eq!(save(&found).unwrap().len(), 2);
        assert_eq!(save(&found).unwrap().len(), 2, "the same short name replaces it");
        assert_eq!(bibles.find("alc").unwrap().books[0].name, "Yohanes");
        assert!(info(&dir.join("own/alc.json")).is_ok(), "the next start finds it");
        let remove = |name: &str| bibles.import(pb::ImportBible { remove: name.into(), ..Default::default() });
        assert!(remove("KJV").is_err(), "a Bible of the program stays");
        assert_eq!(remove("ALC").unwrap().len(), 1);
        assert!(!dir.join("own/alc.json").exists());
        std::fs::remove_dir_all(&dir).unwrap();
    }
}
