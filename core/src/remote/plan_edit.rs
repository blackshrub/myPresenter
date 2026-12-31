//! Publish a committed booth edit without putting network I/O on the deck or Live worker.
//! Each pending record points to the latest immutable import, never a copy of the slides.
use super::{Access, plan_file};
use api::pb;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::{
    fs,
    io::{self, Read},
    path::{Path, PathBuf},
    sync::{Arc, Mutex, OnceLock, mpsc},
    time::Duration,
};
use url::Url;

#[derive(Default)]
pub(super) struct Queue {
    pub(super) wake: OnceLock<mpsc::SyncSender<()>>,
    writer: Mutex<()>,
}

#[derive(Serialize, Deserialize)]
struct Edit {
    booth: String,
    deck: String,
    document: String,
    item: String,
    name: String,
    folder: String,
    bases: Vec<String>,
}

fn hex(value: &str, len: usize) -> bool {
    value.len() == len && value.bytes().all(|c| c.is_ascii_hexdigit())
}

pub(super) fn valid_deck(deck: &str, asset: Option<&str>) -> bool {
    deck.strip_prefix("deck-").is_some_and(|id| hex(id, 16))
        || deck
            .strip_prefix("plan-deck-")
            .and_then(|s| s.split_once('-'))
            .is_some_and(|(id, version)| {
                hex(id, 32) && hex(version, 32) && asset.is_none_or(|a| a == id)
            })
}

fn read(path: &Path) -> io::Result<Edit> {
    let meta = fs::symlink_metadata(path)?;
    if !meta.is_file() || meta.len() > 16384 {
        return Err(io::Error::other("Invalid myPlan upload record"));
    }
    serde_json::from_slice(&fs::read(path)?).map_err(io::Error::other)
}

impl Access {
    fn edit_folder(&self) -> PathBuf {
        self.path.with_file_name("myPlan-pptx-edits")
    }

    pub(crate) fn queue_pptx(
        &self,
        req: &pb::ImportDeck,
        folder: &Path,
        name: &str,
        old: &[u8],
    ) -> io::Result<()> {
        let Some(card) = req.edit_card.as_ref() else {
            return Ok(());
        };
        if self.edits.wake.get().is_none() || !valid_deck(&req.source_id, None) {
            return Ok(());
        }
        let booth = self.profile.borrow().access_id.clone();
        let root = self.edit_folder();
        fs::create_dir_all(&root)?;
        let path = root.join(format!("{}.json", req.source_id));
        let digest = format!("{:x}", Sha256::digest(old));
        let _lock = self.edits.writer.lock().expect("myPlan edit queue");
        let mut edit = Edit {
            booth,
            deck: req.source_id.clone(),
            document: card.document_id.clone(),
            item: card.item_id.clone(),
            name: if name.len() <= 195
                && !name.is_empty()
                && !name
                    .chars()
                    .any(|c| c.is_control() || r#"/\:*?"<>|"#.contains(c))
            {
                format!("{name}.pptx")
            } else {
                "Presentation.pptx".into()
            },
            folder: folder
                .file_name()
                .and_then(|s| s.to_str())
                .unwrap_or_default()
                .to_owned(),
            bases: Vec::new(),
        };
        // The network may have accepted a previous upload without its reply
        // reaching us. Keep the first base and recent intermediate digests.
        if let Ok(prior) = read(&path)
            && prior.booth == edit.booth
            && prior.deck == edit.deck
        {
            edit.bases = prior.bases;
            if edit.bases.len() >= 64 {
                edit.bases.remove(1);
            }
        }
        edit.bases.push(digest);
        plan_file::write_json(&path, &edit)?;
        self.edits.notify();
        Ok(())
    }

    fn flush_edits(&self, imports: &Path) -> io::Result<bool> {
        let files = match fs::read_dir(self.edit_folder()) {
            Ok(files) => files,
            Err(e) if e.kind() == io::ErrorKind::NotFound => return Ok(false),
            Err(e) => return Err(e),
        };
        let mut pending = false;
        for entry in files {
            let path = entry?.path();
            if path.extension().is_none_or(|x| x != "json") {
                continue;
            }
            let Some((url, token)) = self.agent_endpoint("plan-files") else {
                return Ok(true);
            };
            let Ok(job) = read(&path) else { continue };
            if job.booth != self.profile.borrow().access_id
                || !valid_deck(&job.deck, None)
                || path.file_stem().and_then(|s| s.to_str()) != Some(&job.deck)
            {
                continue;
            }
            let result = crate::system::beside_live(|| job.upload(imports, url, &token));
            match result {
                Ok(()) => {
                    let _lock = self.edits.writer.lock().expect("myPlan edit queue");
                    // A later local save owns the slot, even if our PUT succeeded.
                    if read(&path).is_ok_and(|latest| latest.folder == job.folder) {
                        fs::remove_file(path)?;
                    }
                }
                Err(e) => {
                    eprintln!("myPlan PowerPoint sync: {e}");
                    pending = true;
                }
            }
        }
        Ok(pending)
    }
}

impl Queue {
    pub(super) fn notify(&self) {
        if let Some(tx) = self.wake.get() {
            let _ = tx.try_send(());
        }
    }

    pub(super) fn start(access: &Arc<Access>, imports: PathBuf) {
        let (tx, rx) = mpsc::sync_channel(1);
        if access.edits.wake.set(tx).is_err() {
            return;
        }
        let access = Arc::downgrade(access);
        let _ = std::thread::Builder::new()
            .name("myPlan PPTX sync".into())
            .spawn(move || {
                crate::system::awaited_thread();
                lyricref::sources::tls();
                let mut retry = 1;
                loop {
                    let Some(owner) = access.upgrade() else { break };
                    let pending = owner.flush_edits(&imports).unwrap_or(true);
                    drop(owner);
                    if pending {
                        match rx.recv_timeout(Duration::from_secs(retry)) {
                            Err(mpsc::RecvTimeoutError::Disconnected) => break,
                            Err(mpsc::RecvTimeoutError::Timeout) => {
                                retry = (retry * 2).min(30);
                                continue;
                            }
                            Ok(()) => {}
                        }
                    } else if rx.recv().is_err() {
                        break;
                    }
                    retry = 1;
                    std::thread::sleep(Duration::from_millis(300));
                }
            });
    }
}

impl Edit {
    fn upload(&self, imports: &Path, mut url: Url, token: &str) -> io::Result<()> {
        let suffix = self
            .folder
            .strip_prefix(&self.deck)
            .and_then(|s| s.strip_prefix('-'));
        if !suffix.is_some_and(|s| hex(s, 16)) {
            return Err(io::Error::other("Invalid PowerPoint revision"));
        }
        let file = imports.join(&self.folder).join("source.pptx");
        let meta = fs::symlink_metadata(&file)?;
        if !meta.is_file()
            || meta.len() > 64 * 1024 * 1024
            || !file.canonicalize()?.starts_with(imports.canonicalize()?)
        {
            return Err(io::Error::other("Invalid PowerPoint attachment"));
        }
        let bytes = fs::read(file)?;
        url.path_segments_mut()
            .expect("gateway URL")
            .extend(["edited", &self.deck]);
        let agent: ureq::Agent = ureq::Agent::config_builder()
            .proxy(None)
            .max_redirects(0)
            .http_status_as_error(false)
            .timeout_connect(Some(Duration::from_secs(8)))
            .timeout_global(Some(Duration::from_secs(180)))
            .build()
            .into();
        let encode = |s: &str| {
            url::form_urlencoded::byte_serialize(s.as_bytes())
                .collect::<String>()
                .replace('+', "%20")
        };
        let response = agent
            .put(url.as_str())
            .header("Authorization", &format!("Bearer {token}"))
            .header("Content-Type", plan_file::PPTX)
            .header("X-File-Name", encode(&self.name))
            .header("X-Plan-Document", encode(&self.document))
            .header("X-Plan-Item", encode(&self.item))
            .header("X-Base-Digest", self.bases.join(","))
            .send(bytes.as_slice())
            .map_err(io::Error::other)?;
        if response.status().as_u16() == 409
            && response
                .headers()
                .get("X-Plan-Edit")
                .is_some_and(|v| v == "superseded")
        {
            eprintln!("A newer myPlan attachment superseded this local PowerPoint edit");
            return Ok(());
        }
        if !matches!(response.status().as_u16(), 200 | 201) {
            return Err(io::Error::other(format!(
                "PowerPoint sync was not confirmed ({})",
                response.status()
            )));
        }
        let result: serde_json::Value =
            serde_json::from_reader(response.into_body().into_reader().take(16384))?;
        if result["presentationId"] != self.deck
            || result["digest"] != format!("{:x}", Sha256::digest(bytes))
        {
            return Err(io::Error::other("Unexpected PowerPoint receipt"));
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn offline_edits_keep_one_durable_job_with_the_original_base() -> io::Result<()> {
        let root = std::env::temp_dir().join(format!("plan-edit-{}", api::new_token()));
        let access = Access::load(root.join("settings.access.json"))?;
        let (tx, rx) = mpsc::sync_channel(1);
        access.edits.wake.set(tx).unwrap();
        let mut req = pb::ImportDeck {
            source_id: "deck-0123456789abcdef".into(),
            edit_card: Some(pb::PlanAttachmentCard {
                document_id: "service".into(),
                item_id: "talk".into(),
            }),
            ..Default::default()
        };
        let first = root.join("deck-0123456789abcdef-1111111111111111");
        let last = root.join("deck-0123456789abcdef-2222222222222222");
        access.queue_pptx(&req, &first, "Judul", b"original")?;
        access.queue_pptx(&req, &last, "Judul", b"new box")?;
        assert_eq!(rx.try_iter().count(), 1);
        assert!(access.flush_edits(&root)?);
        drop(access);
        let restarted = Access::load(root.join("settings.access.json"))?;
        let mut records = fs::read_dir(restarted.edit_folder())?;
        let job = read(&records.next().unwrap()?.path())?;
        assert!(records.next().is_none());
        assert_eq!(job.booth, restarted.profile.borrow().access_id);
        assert_eq!(job.folder, last.file_name().unwrap().to_str().unwrap());
        assert_eq!(
            job.bases,
            [
                format!("{:x}", Sha256::digest(b"original")),
                format!("{:x}", Sha256::digest(b"new box"))
            ]
        );
        req.source_id = "deck-../../another".into();
        assert!(!valid_deck(&req.source_id, None));
        fs::remove_dir_all(root)
    }
}
