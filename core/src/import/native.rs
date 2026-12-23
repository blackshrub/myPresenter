//! One current PPTX per presentation. Undo uses an in-memory editing baseline,
//! never a second entry in the library. The desktop's path is booth-private.
use super::*;
use std::cell::RefCell;
use std::fs;
use std::io::Write;

pub(super) const CHANGED: &str = "PPTX_CHANGED";
const WRITE: &str = "PPTX_WRITE";

struct Session {
    id: String,
    base: u64,
    latest: u64,
    source: Arc<Vec<u8>>,
    last: pb::ImportDeck,
}
thread_local! {
    static SESSION: RefCell<Option<Session>> = const { RefCell::new(None) };
}

pub(super) fn input(
    path: &Path,
    req: &pb::ImportDeck,
) -> Result<(Arc<Vec<u8>>, pb::ImportDeck), String> {
    if req.edit_base == 0 || req.edit_base == req.source_revision {
        let bytes = fs::read(path).map_err(|_| CHANGED)?;
        return Ok((Arc::new(bytes), Default::default()));
    }
    SESSION.with_borrow(|state| {
        let prior = state.as_ref().ok_or(CHANGED)?;
        if prior.id != req.source_id
            || prior.latest != req.source_revision
            || prior.base != req.edit_base
        {
            return Err(CHANGED.into());
        }
        Ok((prior.source.clone(), prior.last.clone()))
    })
}

pub(super) fn register(out: &Path, file: &Path) -> std::io::Result<()> {
    let file = file.canonicalize()?;
    if !file.is_file()
        || !file
            .extension()
            .is_some_and(|ext| ext.eq_ignore_ascii_case("pptx"))
    {
        return Err(std::io::Error::other("Invalid PowerPoint file"));
    }
    fs::write(out.join("origin.json"), serde_json::to_vec(&file)?)
}

// Stage next to the source so that a failed write or a locked PowerPoint
// document leaves the previous file intact. Do not overwrite external edits.
fn replace(path: &Path, expected: &[u8], content: &[u8]) -> Result<(), String> {
    let staged = path.with_file_name(format!(
        ".mypresenter-{:016x}.tmp",
        unique("save", content.len())
    ));
    let meta = fs::symlink_metadata(path).map_err(|_| WRITE)?;
    if !meta.is_file()
        || meta.permissions().readonly()
        || path.canonicalize().ok().as_deref() != Some(path)
    {
        return Err(WRITE.into());
    }
    let mut file = fs::OpenOptions::new()
        .write(true)
        .create_new(true)
        .open(&staged)
        .map_err(|_| WRITE)?;
    let result = (|| {
        file.set_permissions(meta.permissions())
            .map_err(|_| WRITE)?;
        file.write_all(content)
            .and_then(|_| file.sync_all())
            .map_err(|_| WRITE)?;
        drop(file);
        if fs::read(path).map_err(|_| WRITE)? != expected {
            return Err(CHANGED.into());
        }
        fs::rename(&staged, path).map_err(|_| WRITE.to_owned())
    })();
    if result.is_err() {
        let _ = fs::remove_file(staged);
    }
    result
}

pub(super) fn commit(
    queue: &Sender<(api::Command, api::Reply)>,
    dir: &Path,
    req: &pb::ImportDeck,
    current: &SourceDeck,
    imported: Imported,
    access: Option<&crate::remote::Access>,
) -> Result<pb::DeckImported, String> {
    let before = folder(dir, &current.doc).ok_or(CHANGED)?.to_owned();
    let after = folder(dir, &imported.doc).ok_or(CHANGED)?.to_owned();
    if before == after {
        return Err(CHANGED.into());
    }
    let (source, _) = input(&before.join("source.pptx"), req)?;
    let old = fs::read(before.join("source.pptx")).map_err(|_| CHANGED)?;
    let data = fs::read(after.join("source.pptx")).map_err(|_| WRITE)?;
    let target = match fs::read(dir.join(&req.source_id).join("origin.json")) {
        Ok(bytes) => Some(serde_json::from_slice::<PathBuf>(&bytes).map_err(|_| WRITE)?),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => None,
        Err(_) => return Err(WRITE.into()),
    };
    if let Some(path) = &target {
        replace(path, &old, &data)?;
    }
    match save_deck(queue, imported, req.source_revision) {
        Ok(saved) => {
            SESSION.set(Some(Session {
                id: req.source_id.clone(),
                base: req.edit_base,
                latest: saved.revision,
                source,
                last: req.clone(),
            }));
            if let Some(access) = access
                && let Err(e) = access.queue_pptx(req, &after, &current.doc.name, &old)
            {
                eprintln!("Could not queue the saved PowerPoint for myPlan: {e}");
            }
            // Older slide pictures may still be on air. The source itself
            // is private and can be retired as soon as the new version commits.
            let _ = fs::remove_file(before.join("source.pptx"));
            Ok(saved)
        }
        Err(error) => {
            if let Some(path) = &target {
                replace(path, &data, &old)?;
            }
            Err(error)
        }
    }
}
