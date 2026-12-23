//! The spoke stores verified myPlan attachments for operator preparation.

use std::{
    fs::{self, File, OpenOptions},
    io::{self, Read, Write},
    path::{Path, PathBuf},
    time::Duration,
};

use api::pb;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use url::Url;

const MIB: u64 = 1024 * 1024;
pub(super) const PPTX: &str = "application/vnd.openxmlformats-officedocument.presentationml.presentation";
static INDEX_WRITER: std::sync::Mutex<()> = std::sync::Mutex::new(());

#[derive(Deserialize, Serialize)]
pub(super) struct Transfer {
    id: String,
    document: String,
    item: String,
    name: String,
    mime: String,
    bytes: u64,
    digest: String,
    version: String,
    #[serde(default, rename = "presentationId", skip_serializing_if = "String::is_empty")]
    presentation_id: String,
    #[serde(default, skip_serializing_if = "String::is_empty")]
    canva: String,
    #[serde(default, skip_serializing)]
    ticket: String,
}

impl Transfer {
    pub(super) fn receive(
        self,
        server: &Url,
        folder: &Path,
        booth: &str,
        agent_token: &str,
        permitted: impl Fn() -> bool,
        state: &std::sync::RwLock<super::GatewayStatus>,
    ) {
        let Some(extension) = self.extension() else {
            return;
        };
        if !hex(&self.id, 32)
            || !hex(&self.version, 32)
            || !hex(&self.digest, 64)
            || !self.ticket.split_once('.').is_some_and(|(until, sig)| {
                until.len() <= 12 && until.parse::<u64>().is_ok() && hex(sig, 64)
            })
            || self.document.len() > 96
            || self.item.len() > 96
        {
            return;
        }
        let Ok(mut url) = server.join(&format!(
            "/agent/plan-files/{booth}/{}/{}",
            self.id, self.digest
        )) else {
            return;
        };
        if url
            .set_scheme(if url.scheme() == "wss" {
                "https"
            } else {
                "http"
            })
            .is_err()
        {
            return;
        }
        let agent: ureq::Agent = ureq::Agent::config_builder()
            .proxy(None)
            .max_redirects(0)
            .timeout_connect(Some(Duration::from_secs(8)))
            .timeout_global(Some(Duration::from_secs(890)))
            .build()
            .into();
        let auth = format!("Bearer {agent_token}");
        let meter = state.write().expect("gateway status").sync.begin(pb::PlanTransfer {
            id: self.id.clone(), version: self.version.clone(), bytes: self.bytes as u32,
            ..Default::default()
        });
        let result = self.store(folder, extension, &permitted, || {
            let response = agent
                .get(url.as_str())
                .header("Authorization", &auth)
                .header("X-Plan-File-Ticket", &self.ticket)
                .call()
                .map_err(io::Error::other)?;
            if response.status().as_u16() != 200
                || response
                    .headers()
                    .get("Content-Length")
                    .and_then(|x| x.to_str().ok())
                    .and_then(|x| x.parse::<u64>().ok())
                    != Some(self.bytes)
            {
                return Err(io::Error::other("Attachment size changed"));
            }
            Ok(super::plan_sync::Counting(response.into_body().into_reader(), &meter))
        });
        if !permitted() {
            return;
        }
        let status = if result.is_ok() {
            "confirmed"
        } else {
            "failed"
        };
        let _ = agent
            .post(&format!("{url}/receipt"))
            .header("Authorization", &auth)
            .header("X-Plan-File-Ticket", &self.ticket)
            .header("X-Plan-File-Result", status)
            .send_empty();
    }

    fn extension(&self) -> Option<&str> {
        if !self.presentation_id.is_empty() && (self.mime != PPTX
            || !super::plan_edit::valid_deck(&self.presentation_id, Some(&self.id)))
        {
            return None;
        }
        if self.name.is_empty()
            || self.name.len() > 200
            || self.name.chars().any(|ch| {
                ch.is_control()
                    || matches!(ch, '/' | '\\' | ':' | '*' | '?' | '<' | '>' | '|' | '"')
            })
        {
            return None;
        }
        let extension = self.name.rsplit_once('.')?.1;
        let max = match (extension.to_ascii_lowercase().as_str(), self.mime.as_str()) {
            ("pdf", "application/pdf") | ("pptx", PPTX) => 64,
            ("png", "image/png") | ("jpg" | "jpeg", "image/jpeg") | ("webp", "image/webp") => 24,
            ("mp4", "video/mp4") => 512,
            _ => return None,
        };
        (self.bytes > 0 && self.bytes <= max * MIB).then_some(extension)
    }

    fn store<R: Read>(
        &self,
        root: &Path,
        extension: &str,
        permitted: impl Fn() -> bool,
        open: impl FnOnce() -> io::Result<R>,
    ) -> io::Result<()> {
        // Paths come from generated IDs. The display name is metadata for the card.
        let directory = root.join(&self.id).join(&self.version);
        fs::create_dir_all(&directory)?;
        if !directory.canonicalize()?.starts_with(root.canonicalize()?) {
            return Err(io::Error::other("Attachment directory moved"));
        }
        let final_path = directory.join(format!("material.{}", extension.to_ascii_lowercase()));
        if fs::symlink_metadata(&final_path).is_ok_and(|m| m.is_file() && m.len() == self.bytes)
            && self
                .verify(File::open(&final_path)?, io::sink(), &permitted)
                .is_ok()
        {
            return self.manifest(root, &directory);
        }
        let staged = directory.join("download.part");
        let result = (|| {
            let mut input = open()?;
            remove(&staged)?;
            let mut file = OpenOptions::new()
                .create_new(true)
                .write(true)
                .open(&staged)?;
            self.verify(&mut input, &mut file, &permitted)?;
            file.sync_all()?;
            drop(file);
            if !permitted() {
                return Err(io::Error::other("Booth access turned off"));
            }
            fs::rename(&staged, final_path)?;
            self.manifest(root, &directory)
        })();
        let _ = remove(&staged);
        result
    }

    fn manifest(&self, root: &Path, directory: &Path) -> io::Result<()> {
        write_json(&directory.join("attachment.json"), self)?;
        self.index(root, true)
    }

    fn index(&self, root: &Path, update: bool) -> io::Result<()> {
        let _lock = INDEX_WRITER
            .lock()
            .map_err(|_| io::Error::other("Attachment index is unavailable"))?;
        if !update { self.file(root)?; }
        let card = pb::PlanAttachmentCard {
            document_id: self.document.clone(),
            item_id: self.item.clone(),
        };
        let folder = card_folder(root, &card)?;
        fs::create_dir_all(&folder)?;
        if !folder.canonicalize()?.starts_with(root.canonicalize()?) {
            return Err(io::Error::other("Attachment directory moved"));
        }
        let record = folder.join(format!("{}.json", self.id));
        if update || !record.exists() {
            let prior = if self.presentation_id.is_empty() { None } else {
                read_manifest(&record, root, &card, &self.id).ok()
            };
            write_json(&record, self)?;
            // Retire only the superseded, verified PPTX cache after switching
            // the index. The imported pictures can still be on air.
            if let Some(old) = prior.filter(|p| p.version != self.version && p.mime == PPTX)
                && let Ok(file) = old.file(root)
                && let Some(directory) = file.parent()
                && fs::symlink_metadata(directory).is_ok_and(|m| m.is_dir())
                && remove(&file).is_ok()
            {
                let _ = remove(&directory.join("attachment.json"));
                let _ = fs::remove_dir(directory);
            }
        }
        Ok(())
    }

    fn file(&self, root: &Path) -> io::Result<PathBuf> {
        let extension = self
            .extension()
            .ok_or_else(|| io::Error::other("Invalid file type"))?;
        if !hex(&self.id, 32) || !hex(&self.version, 32) || !hex(&self.digest, 64) {
            return Err(io::Error::other("Invalid file identifier"));
        }
        let path = root
            .join(&self.id)
            .join(&self.version)
            .join(format!("material.{}", extension.to_ascii_lowercase()));
        let metadata = fs::symlink_metadata(&path)?;
        if !metadata.is_file()
            || metadata.len() != self.bytes
            || !path.canonicalize()?.starts_with(root.canonicalize()?)
        {
            return Err(io::Error::other("The local attachment is incomplete"));
        }
        Ok(path)
    }

    fn info(&self) -> pb::PlanAttachment {
        pb::PlanAttachment {
            id: self.id.clone(),
            version: self.version.clone(),
            name: self.name.clone(),
            mime: self.mime.clone(),
            bytes: self.bytes,
            presentation_id: self.presentation_id.clone(),
            ..Default::default()
        }
    }

    fn verify(
        &self,
        mut input: impl Read,
        mut output: impl Write,
        permitted: impl Fn() -> bool,
    ) -> io::Result<()> {
        let mut hash = Sha256::new();
        let mut received = 0_u64;
        let mut buffer = vec![0_u8; 128 * 1024];
        let header_length = 16_u64.min(self.bytes) as usize;
        input.read_exact(&mut buffer[..header_length])?;
        let header = &buffer[..header_length];
        let recognized = match self.mime.as_str() {
            "application/pdf" => header.starts_with(b"%PDF-"),
            PPTX => header.starts_with(b"PK\x03\x04"),
            "image/png" => header.starts_with(b"\x89PNG\r\n\x1a\n"),
            "image/jpeg" => header.starts_with(b"\xff\xd8\xff"),
            "image/webp" => header.starts_with(b"RIFF") && header.get(8..12) == Some(b"WEBP"),
            "video/mp4" => {
                header.len() >= 16
                    && header.get(4..8) == Some(b"ftyp")
                    && u32::from_be_bytes(header[..4].try_into().expect("four bytes")) >= 16
            }
            _ => false,
        };
        if !recognized {
            return Err(io::Error::other("Attachment signature changed"));
        }
        hash.update(header);
        output.write_all(header)?;
        received += header_length as u64;
        loop {
            if !permitted() {
                return Err(io::Error::other("Booth access turned off"));
            }
            let length = input.read(&mut buffer)?;
            if length == 0 {
                break;
            }
            received += length as u64;
            if received > self.bytes {
                return Err(io::Error::other("Attachment size exceeded"));
            }
            hash.update(&buffer[..length]);
            output.write_all(&buffer[..length])?;
        }
        if received != self.bytes || format!("{:x}", hash.finalize()) != self.digest {
            return Err(io::Error::other("Attachment checksum changed"));
        }
        Ok(())
    }
}

#[derive(Deserialize)]
pub(super) struct Removal {
    id: String,
    document: String,
    item: String,
}

impl Removal {
    /// Only remove our own verified cache. A presentation or media item that the
    /// operator already imported has a separate copy and can still be on air.
    pub(super) fn apply(self, root: &Path) -> io::Result<String> {
        if !hex(&self.id, 32) {
            return Err(io::Error::other("Invalid attachment identifier"));
        }
        let _lock = INDEX_WRITER.lock().map_err(|_| io::Error::other("Attachment index is unavailable"))?;
        let card = pb::PlanAttachmentCard { document_id: self.document, item_id: self.item };
        let index = card_folder(root, &card)?.join(format!("{}.json", self.id));
        if index.try_exists()? { read_manifest(&index, root, &card, &self.id)?; }
        let folder = root.join(&self.id);
        if folder.try_exists()? {
            if !fs::symlink_metadata(&folder)?.is_dir() || !folder.canonicalize()?.starts_with(root.canonicalize()?) {
                return Err(io::Error::other("Attachment directory moved"));
            }
            for entry in fs::read_dir(&folder)? {
                let version = entry?;
                let name = version.file_name();
                let Some(key) = name.to_str().filter(|id| hex(id, 32)) else { continue };
                if !version.file_type()?.is_dir() { continue; }
                let manifest = version.path().join("attachment.json");
                if !manifest.try_exists()? { continue; }
                let file = read_manifest(&manifest, root, &card, &self.id)?;
                if file.version != key { return Err(io::Error::other("Attachment version changed")); }
                let ext = file.extension().ok_or_else(|| io::Error::other("Invalid attachment type"))?;
                remove(&version.path().join(format!("material.{}", ext.to_ascii_lowercase())))?;
                remove(&manifest)?;
                let _ = fs::remove_dir(version.path());
            }
            let _ = fs::remove_dir(folder);
        }
        remove(&index)?;
        Ok(self.id)
    }
}

/// Older callers list one card. For a document-wide request, include the
/// source ID on each file without exposing a path on the booth computer.
pub(super) fn list_saved(
    root: &Path,
    card: &pb::PlanAttachmentCard,
    items: Vec<String>,
) -> io::Result<pb::PlanAttachmentList> {
    if !card.item_id.is_empty() {
        return list(root, card);
    }
    let mut files = Vec::new();
    for item_id in items {
        let source = pb::PlanAttachmentCard { document_id: card.document_id.clone(), item_id };
        for mut file in list(root, &source)?.files {
            file.item_id.clone_from(&source.item_id);
            files.push(file);
        }
    }
    Ok(pb::PlanAttachmentList { files })
}

fn list(
    root: &Path,
    card: &pb::PlanAttachmentCard,
) -> io::Result<pb::PlanAttachmentList> {
    let entries = match fs::read_dir(card_folder(root, card)?) {
        Ok(entries) => entries,
        Err(error) if error.kind() == io::ErrorKind::NotFound => return Ok(Default::default()),
        Err(error) => return Err(error),
    };
    let mut files: Vec<_> = entries
        .filter_map(Result::ok)
        .filter_map(|entry| {
            let path = entry.path();
            let manifest = read_manifest(&path, root, card, path.file_stem()?.to_str()?).ok()?;
            manifest.file(root).ok()?;
            Some(manifest.info())
        })
        .collect();
    files.sort_by(|a, b| a.name.cmp(&b.name).then_with(|| a.id.cmp(&b.id)));
    Ok(pb::PlanAttachmentList { files })
}

pub(super) fn to_import(
    root: &Path,
    request: &pb::ImportPlanAttachment,
) -> io::Result<(pb::PlanAttachment, PathBuf)> {
    let card = request
        .card
        .as_ref()
        .ok_or_else(|| io::Error::other("Select a rundown card"))?;
    let folder = card_folder(root, card)?;
    if !hex(&request.attachment_id, 32) {
        return Err(io::Error::other("Invalid attachment identifier"));
    }
    let manifest = read_manifest(
        &folder.join(format!("{}.json", request.attachment_id)),
        root,
        card,
        &request.attachment_id,
    )?;
    if manifest.version != request.version {
        return Err(io::Error::other(
            "A new attachment version is available. Select it again.",
        ));
    }
    let path = manifest.file(root)?;
    manifest.verify(File::open(&path)?, io::sink(), || true)?;
    Ok((manifest.info(), path))
}

/// Index the on-disk pilot format once. New receipts write the index as they arrive.
pub(super) fn index_previous(root: &Path) {
    let Ok(assets) = fs::read_dir(root) else {
        return;
    };
    for asset in assets.flatten() {
        let id = asset.file_name();
        if !id.to_str().is_some_and(|id| hex(id, 32))
            || !asset.file_type().is_ok_and(|typ| typ.is_dir())
        {
            continue;
        }
        let Ok(versions) = fs::read_dir(asset.path()) else {
            continue;
        };
        let newest = versions
            .flatten()
            .filter_map(|entry| {
                if !entry.file_name().to_str().is_some_and(|v| hex(v, 32))
                    || !entry.file_type().is_ok_and(|typ| typ.is_dir())
                {
                    return None;
                }
                let path = entry.path().join("attachment.json");
                let modified = fs::symlink_metadata(&path).ok()?.modified().ok()?;
                let manifest = checked_json(&path, root).ok()?;
                if manifest.id != id.to_str()? || manifest.version != entry.file_name().to_str()? {
                    return None;
                }
                manifest.file(root).ok()?;
                Some((modified, manifest))
            })
            .max_by_key(|(modified, _)| *modified);
        if let Some((_, manifest)) = newest {
            let _ = manifest.index(root, false);
        }
    }
}

pub(super) fn write_json(path: &Path, manifest: &impl Serialize) -> io::Result<()> {
    let stage = path.with_extension("part");
    remove(&stage)?;
    let mut file = OpenOptions::new()
        .create_new(true)
        .write(true)
        .open(&stage)?;
    serde_json::to_writer(&mut file, manifest)?;
    file.sync_all()?;
    drop(file);
    fs::rename(stage, path)
}

fn checked_json(path: &Path, root: &Path) -> io::Result<Transfer> {
    let file = fs::symlink_metadata(path)?;
    if !file.is_file()
        || file.len() > 4096
        || !path.canonicalize()?.starts_with(root.canonicalize()?)
    {
        return Err(io::Error::other("Invalid attachment record"));
    }
    Ok(serde_json::from_reader(File::open(path)?)?)
}

fn read_manifest(
    path: &Path,
    root: &Path,
    card: &pb::PlanAttachmentCard,
    id: &str,
) -> io::Result<Transfer> {
    if path.extension().and_then(|v| v.to_str()) != Some("json") || !hex(id, 32) {
        return Err(io::Error::other("Invalid attachment record"));
    }
    let manifest = checked_json(path, root)?;
    if manifest.id != id || manifest.document != card.document_id || manifest.item != card.item_id {
        return Err(io::Error::other("Attachment belongs to another card"));
    }
    Ok(manifest)
}

fn card_folder(root: &Path, card: &pb::PlanAttachmentCard) -> io::Result<PathBuf> {
    for id in [&card.document_id, &card.item_id] {
        if id.is_empty() || id.len() > 96 || id.chars().any(char::is_control) {
            return Err(io::Error::other("Invalid card identifier"));
        }
    }
    let key = Sha256::digest(format!("{}\0{}", card.document_id, card.item_id).as_bytes());
    Ok(root.join("cards").join(format!("{key:x}")))
}

fn hex(value: &str, length: usize) -> bool {
    value.len() == length
        && value
            .bytes()
            .all(|b| matches!(b, b'0'..=b'9' | b'a'..=b'f'))
}

fn remove(path: &Path) -> io::Result<()> {
    match fs::remove_file(path) {
        Ok(()) => Ok(()),
        Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(()),
        Err(error) => Err(error),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn edited_attachment_reuses_the_placed_deck_and_retires_only_the_previous_cache() -> io::Result<()> {
        let root = std::env::temp_dir().join(format!("plan-edit-cache-{}", api::new_token()));
        let id = "1".repeat(32);
        let card = pb::PlanAttachmentCard { document_id: "sun".into(), item_id: "talk".into() };
        let mut transfer = Transfer {
            id: id.clone(), document: card.document_id.clone(), item: card.item_id.clone(),
            name: "Slides.pptx".into(), mime: PPTX.into(), bytes: 0, digest: String::new(),
            version: "a".repeat(32), presentation_id: String::new(), canva: String::new(), ticket: String::new(),
        };
        let deck = crate::import::attachment_deck_id(&transfer.info());
        let first = root.join(&id).join(&transfer.version);
        for (version, data) in [("a", b"PK\x03\x04original".as_slice()), ("b", b"PK\x03\x04modified")] {
            transfer.version = version.repeat(32);
            transfer.digest = format!("{:x}", Sha256::digest(data));
            transfer.bytes = data.len() as u64;
            transfer.store(&root, "pptx", || true, || Ok(data))?;
            transfer.presentation_id = deck.clone();
        }
        assert!(!first.exists());
        let import = pb::ImportPlanAttachment {
            card: Some(card), attachment_id: id, version: transfer.version.clone(), ..Default::default()
        };
        let (file, path) = to_import(&root, &import)?;
        assert_eq!(crate::import::attachment_deck_id(&file), deck);
        assert_eq!(fs::read(path)?, b"PK\x03\x04modified");
        transfer.presentation_id = crate::import::plan_deck_id(&"2".repeat(32), &transfer.version);
        assert!(transfer.extension().is_none());
        fs::remove_dir_all(root)
    }

    #[test]
    fn document_lists_only_received_files_for_its_saved_cards() -> io::Result<()> {
        let root = std::env::temp_dir().join(format!("myplan-list-{}", std::process::id()));
        fs::create_dir(&root)?;
        let bytes = b"%PDF-1.7\n%%EOF\n";
        for (id, document, item) in [('a', "sun", "first"), ('b', "sun", "second"),
                                     ('c', "other", "first"), ('d', "sun", "removed")] {
            Transfer {
                id: id.to_string().repeat(32), document: document.into(), item: item.into(),
                name: "Slides.pdf".into(), bytes: bytes.len() as u64, mime: "application/pdf".into(),
                digest: format!("{:x}", Sha256::digest(bytes)), version: "1".repeat(32), presentation_id: String::new(), canva: String::new(), ticket: String::new(),
            }.store(&root, "pdf", || true, || Ok(&bytes[..]))?;
        }
        let mut card = pb::PlanAttachmentCard { document_id: "sun".into(), item_id: String::new() };
        let files = list_saved(&root, &card, vec!["first".into(), "second".into(), "empty".into()])?.files;
        assert_eq!(files.iter().map(|f| f.item_id.as_str()).collect::<Vec<_>>(), ["first", "second"]);
        card.item_id = "first".into();
        let single = list_saved(&root, &card, vec!["first".into()])?.files;
        assert_eq!(single.len(), 1);
        assert_eq!(single[0].id, files[0].id);
        assert!(single[0].item_id.is_empty());
        fs::remove_dir_all(root)
    }
}
