//! Mirror only active managed imports. No booth paths or API-provided filenames are read.
use super::Access;
use serde::Serialize;
use sha2::{Digest, Sha256};
use std::{
    collections::HashMap,
    fs,
    io::{self, Read},
    path::{Path, PathBuf},
    sync::Arc,
    time::{Duration, Instant, SystemTime},
};

#[derive(Serialize)]
struct Source {
    source: String,
    revision: String,
    name: String,
    bytes: u64,
    digest: String,
    #[serde(skip)]
    path: PathBuf,
}

type Cache = HashMap<PathBuf, (SystemTime, u64, String)>;

struct Transfer<'a> {
    access: &'a Access,
    file: fs::File,
}

impl Read for Transfer<'_> {
    fn read(&mut self, out: &mut [u8]) -> io::Result<usize> {
        if self.access.live_rundown.borrow().as_deref() != Some("")
            || !self.access.profile.borrow().enabled
            || !self.access.gateway.read().unwrap().connected
        {
            return Err(io::Error::other("booth busy"));
        }
        self.file.read(out)
    }
}

fn inventory(
    access: &Access,
    docs: &api::Library,
    imports: &Path,
    cache: &mut Cache,
) -> io::Result<Vec<Source>> {
    let mut sources = Vec::new();
    let mut next = Cache::new();
    let mut add =
        |source: String, revision: u64, name: &str, path: PathBuf, limit: u64| -> io::Result<()> {
            if name.is_empty()
                || name.len() > 200
                || name
                    .chars()
                    .any(|c| c.is_control() || r#"/\:*?"<>|"#.contains(c))
            {
                return Ok(());
            }
            let meta = match fs::symlink_metadata(&path) {
                Ok(m) if m.is_file() && m.len() > 0 && m.len() <= limit * 1024 * 1024 => m,
                Ok(_) => return Ok(()),
                Err(e) if e.kind() == io::ErrorKind::NotFound => return Ok(()),
                Err(e) => return Err(e),
            };
            let modified = meta.modified()?;
            let bytes = meta.len();
            let digest = match cache.get(&path) {
                Some((stamp, size, digest)) if *stamp == modified && *size == bytes => {
                    digest.clone()
                }
                _ => {
                    let mut hash = Sha256::new();
                    let mut file = Transfer {
                        access,
                        file: fs::File::open(&path)?,
                    };
                    if io::copy(&mut file, &mut hash)? != bytes {
                        return Err(io::Error::other("source changed"));
                    }
                    format!("{:x}", hash.finalize())
                }
            };
            next.insert(path.clone(), (modified, bytes, digest.clone()));
            sources.push(Source {
                source,
                revision: revision.to_string(),
                name: name.into(),
                bytes,
                digest,
                path,
            });
            Ok(())
        };
    for entry in docs.presentations() {
        let doc = &entry.doc;
        let Some(deck) = doc.deck.as_ref() else {
            continue;
        };
        if doc.library != "PPT" || !super::plan_edit::valid_deck(&doc.id, None) {
            continue;
        }
        let Some(dir) = crate::import::folder(imports, doc) else {
            continue;
        };
        if !fs::symlink_metadata(dir).is_ok_and(|m| m.is_dir()) {
            continue;
        }
        let ext = match deck.pictures {
            engine::model::DeckPictures::Pdf => "pdf",
            engine::model::DeckPictures::Renderer | engine::model::DeckPictures::PowerPoint => {
                "pptx"
            }
            _ => continue,
        };
        let name = Path::new(&deck.file)
            .file_stem()
            .and_then(|n| n.to_str())
            .unwrap_or("Slides");
        add(
            doc.id.clone(),
            entry.revision,
            &format!("{name}.{ext}"),
            dir.join(format!("source.{ext}")),
            64,
        )?;
    }
    let dir = imports.join("media");
    if fs::symlink_metadata(&dir).is_ok_and(|m| m.is_dir()) {
        for entry in fs::read_dir(dir)? {
            let path = entry?.path();
            let Some(name) = path.file_name().and_then(|n| n.to_str()) else {
                continue;
            };
            let limit = match path
                .extension()
                .and_then(|s| s.to_str())
                .unwrap_or("")
                .to_ascii_lowercase()
                .as_str()
            {
                "jpg" | "jpeg" | "png" | "webp" => 24,
                "mp4" => 512,
                _ => continue,
            };
            let key = format!(
                "media-{:x}",
                Sha256::digest(path.to_string_lossy().as_bytes())
            );
            add(key, 0, name, path.clone(), limit)?;
        }
    }
    sources.sort_by(|a, b| a.source.cmp(&b.source));
    *cache = next;
    Ok(sources)
}

#[derive(serde::Deserialize)]
struct Reply {
    wanted: Vec<String>,
}

fn sync(
    access: &Access,
    agent: &ureq::Agent,
    imports: &Path,
    cache: &mut Cache,
    previous: &mut Option<(Vec<u8>, Instant)>,
) -> Result<(), Box<dyn std::error::Error>> {
    let Some((mut url, token)) = access.agent_endpoint("plan-files") else {
        *previous = None;
        return Ok(());
    };
    if access.live_rundown.borrow().as_deref() != Some("") {
        return Ok(());
    }
    let docs = access.originals.borrow().clone();
    let sources = inventory(access, &docs, imports, cache)?;
    let data = serde_json::to_vec(&serde_json::json!({"files":sources}))?;
    if previous
        .as_ref()
        .is_some_and(|(old, stamp)| *old == data && stamp.elapsed().as_secs() < 300)
    {
        return Ok(());
    }
    url.path_segments_mut().unwrap().push("library");
    let auth = format!("Bearer {token}");
    let mut reply = agent
        .post(url.as_str())
        .header("Authorization", &auth)
        .header("Content-Type", "application/json")
        .send(data.as_slice())?;
    let reply: Reply = serde_json::from_slice(&reply.body_mut().read_to_vec()?)?;
    let mut pending = false;
    let count = reply.wanted.len();
    for (index, id) in reply.wanted.into_iter().enumerate() {
        if access.live_rundown.borrow().as_deref() != Some("") {
            return Ok(());
        }
        let Some(source) = sources.iter().find(|f| f.source == id) else {
            continue;
        };
        if !fs::symlink_metadata(&source.path)?.is_file() {
            continue;
        }
        let mut upload = url.clone();
        upload.path_segments_mut().unwrap().push(&source.source);
        let meter = access.gateway.write().expect("gateway status").sync.begin(api::pb::PlanTransfer {
            id: source.source.clone(), version: source.digest.clone(), name: source.name.clone(),
            bytes: source.bytes as u32, outgoing: true, count: (count - index) as u32,
            ..Default::default()
        });
        let mut file = super::plan_sync::Counting(Transfer {
            access,
            file: fs::File::open(&source.path)?,
        }, &meter);
        if agent
            .put(upload.as_str())
            .header("Authorization", &auth)
            .header("X-Content-SHA256", &source.digest)
            .header("Content-Length", source.bytes.to_string())
            .send(ureq::SendBody::from_reader(&mut file))
            .is_err()
        {
            pending = true;
        }
    }
    if pending {
        return Err("transfer pending".into());
    }
    *previous = Some((data, Instant::now()));
    Ok(())
}

pub(super) fn start(access: &Arc<Access>, imports: PathBuf) {
    let owner = Arc::downgrade(access);
    let _ = std::thread::Builder::new()
        .name("myPlan originals".into())
        .spawn(move || {
            crate::system::awaited_thread();
            lyricref::sources::tls();
            let agent: ureq::Agent = ureq::Agent::config_builder()
                .proxy(None)
                .max_redirects(0)
                .timeout_connect(Some(Duration::from_secs(8)))
                .timeout_global(Some(Duration::from_secs(900)))
                .build()
                .into();
            let mut cache = Cache::new();
            let mut previous = None;
            let mut delay = 2;
            loop {
                std::thread::sleep(Duration::from_secs(delay));
                let Some(access) = owner.upgrade() else { break };
                let result = crate::system::beside_live(|| {
                    sync(&access, &agent, &imports, &mut cache, &mut previous)
                });
                delay = if result.is_ok() {
                    5
                } else {
                    (delay * 2).min(60)
                };
            }
        });
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_managed_regular_files_are_read_off_air_after_telemetry() {
        let root = std::env::temp_dir().join(format!("mp-originals-{}", api::new_token()));
        let dir = root.join("media");
        fs::create_dir_all(&dir).unwrap();
        let access = Access::load(root.join("test.json")).unwrap();
        access.gateway.write().unwrap().connected = true;
        let path = dir.join("Poster.png");
        fs::write(&path, b"poster").unwrap();
        fs::write(dir.join("private.txt"), b"unrelated").unwrap();
        #[cfg(unix)]
        std::os::unix::fs::symlink(dir.join("private.txt"), dir.join("link.png")).unwrap();
        let mut cache = Cache::new();
        let docs = api::Library::default();
        assert!(inventory(&access, &docs, &root, &mut cache).is_err());
        access.set_live_rundown(None);
        let files = inventory(&access, &docs, &root, &mut cache).unwrap();
        assert_eq!(files.len(), 1);
        assert_eq!(files[0].name, "Poster.png");
        let serialized = serde_json::to_string(&files).unwrap();
        assert!(!serialized.contains("mp-originals-"));
        let mut transfer = Transfer {
            access: &access,
            file: fs::File::open(path).unwrap(),
        };
        access.set_live_rundown(Some("service"));
        assert!(transfer.read(&mut [0; 5]).is_err());
        access.set_live_rundown(None);
        assert_eq!(transfer.read(&mut [0; 5]).unwrap(), 5);
        drop(transfer);
        fs::remove_dir_all(root).unwrap();
    }
}
