//! Linked Canva announcements. The active cue keeps its own immutable path.
//! Only a completely prepared newer version can edit a saved rundown card.
use super::*;
use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};
use std::fs;
use std::time::{Duration, Instant};

#[derive(Serialize, Deserialize, Debug)]
struct Link {
    url: String,
    version: u64,
    page: u32,
    video: bool,
    audio: bool,
}

impl Link {
    fn accepts(&self, newer: &Self) -> bool {
        self.url == newer.url
            && self.page == newer.page
            && self.video == newer.video
            && (!self.audio || newer.audio)
            && newer.version > self.version
    }
}

fn marker(dir: &Path, path: &str) -> PathBuf {
    dir.join(".canva-media")
        .join(format!("{:x}.json", Sha256::digest(path.as_bytes())))
}

fn read(dir: &Path, path: &str) -> Option<Link> {
    serde_json::from_slice(&fs::read(marker(dir, path)).ok()?).ok()
}

pub(super) fn copy(
    path: &Path,
    name: &str,
    dir: &Path,
    origin: Option<&str>,
) -> Result<String, String> {
    let Some(value) = origin.filter(|s| !s.is_empty()) else {
        return copy_plan_media(path, name, dir);
    };
    let link: Link = serde_json::from_str(value).map_err(|_| "Invalid Canva origin")?;
    if !(1..=150).contains(&link.page) || canva::parse(&link.url).is_err() {
        return Err("Invalid Canva origin".into());
    }
    // Two visually identical pages can have different owners. Keep their bindings distinct.
    let key = format!("{:x}", Sha256::digest(link.url.as_bytes()));
    let title = Path::new(name)
        .file_stem()
        .unwrap_or_default()
        .to_string_lossy();
    let name = format!(
        "{title} · {}.{}",
        &key[..8],
        if link.video { "mp4" } else { "jpg" }
    );
    let saved = copy_plan_media(path, &name, dir)?;
    let file = marker(dir, &saved);
    fs::create_dir_all(file.parent().unwrap()).map_err(|_| "Canva: storage")?;
    fs::write(file, value).map_err(|_| "Canva: storage")?;
    Ok(saved)
}

pub fn copy_attachment(path: &Path, name: &str, dir: &Path) -> Result<String, String> {
    let manifest = fs::read(path.with_file_name("attachment.json"))
        .ok()
        .and_then(|bytes| serde_json::from_slice::<serde_json::Value>(&bytes).ok());
    copy(
        path,
        name,
        dir,
        manifest.as_ref().and_then(|v| v["canva"].as_str()),
    )
}

fn refresh(path: &str, dir: &Path, link: Link, access: &crate::remote::Access) -> Option<String> {
    let url = canva::parse(&link.url).ok()?;
    if canva_sync::probe(&url).ok()?? <= link.version {
        return None;
    }
    let progress = DeckUpdates::default();
    let choices = drive::preview(&link.url, Some(access), &progress).ok()?;
    let page = choices.pages.get(link.page.checked_sub(1)? as usize)?;
    if link.video && (!page.motion || link.audio && !page.audio) {
        return None;
    }
    let request = pb::ImportMedia {
        canva_package: choices.id,
        canva_page: link.page,
        canva_video: link.video,
        ..Default::default()
    };
    let api::Answer::Done(saved) =
        drive::import_remote_media(&request, Some(access), dir, &progress).ok()?
    else {
        return None;
    };
    (saved.id != path && link.accepts(&read(dir, &saved.id)?)).then_some(saved.id)
}

fn replace_media(rundown: &mut pb::Rundown, old: &str, new: &str) {
    for card in rundown.segments.iter_mut().flat_map(|s| &mut s.items) {
        if card.level() == pb::ItemLevel::Rundown
            && let Some(pb::item::Kind::Media(m)) = &mut card.kind
            && m.standalone
            && m.path == old
        {
            m.path = new.into();
        }
    }
}

#[derive(Default)]
pub struct MediaSync {
    next: Option<Instant>,
    active: String,
    job: Option<api::ReplyReceiver>,
}

impl MediaSync {
    pub fn tick(
        &mut self,
        current: Option<&str>,
        docs: &api::Library,
        queue: &Sender<(api::Command, api::Reply)>,
        imports: &Path,
        access: Option<&Arc<crate::remote::Access>>,
    ) -> bool {
        if let Some(job) = &mut self.job {
            let Some(result) = api::poll_reply(job) else {
                return false;
            };
            self.job = None;
            return matches!(result, Ok(api::Answer::Done(_)));
        }
        let (Some(id), Some(access)) = (current, access) else {
            return false;
        };
        let now = Instant::now();
        if self.active == id && self.next.is_some_and(|at| now < at) {
            return false;
        }
        self.active = id.to_owned();
        self.next = Some(now + Duration::from_secs(90));
        let dir = imports.join("media");
        let docs = docs.clone();
        let (access, id, queue) = (access.clone(), id.to_owned(), queue.clone());
        let (reply, receiver) = api::reply_channel();
        self.job = Some(receiver);
        // No filesystem or network work on the render thread. Closing the application
        // or losing the booth pairing leaves the original material usable.
        let _ = std::thread::Builder::new()
            .name("Canva announcements".into())
            .spawn(move || {
                crate::system::awaited_thread();
                if !dir.join(".canva-media").is_dir()
                    || access.agent_endpoint("canva-preview").is_none()
                {
                    return;
                }
                let Some(doc) = docs.rundown(&id).filter(|entry| !entry.doc.archived) else {
                    return;
                };
                let mut next = docs.rundown_pb(doc);
                let paths = next
                    .segments
                    .iter()
                    .flat_map(|s| &s.items)
                    .filter_map(|item| {
                        if let Some(pb::item::Kind::Media(m)) = &item.kind
                            && m.standalone
                            && item.level() == pb::ItemLevel::Rundown
                        {
                            return Some(m.path.clone());
                        }
                        None
                    })
                    .collect::<std::collections::BTreeSet<_>>();
                let mut changed = false;
                for path in paths {
                    if let Some(link) = read(&dir, &path)
                        && let Some(new) = refresh(&path, &dir, link, &access)
                    {
                        replace_media(&mut next, &path, &new);
                        changed = true;
                    }
                }
                if changed && access.agent_endpoint("canva-preview").is_some() {
                    let edit = pb::EditRundown {
                        id,
                        base_revision: doc.revision,
                        change: Some(pb::edit_rundown::Change::Replace(next)),
                        ..Default::default()
                    };
                    let _ = queue.send((api::Command::EditRundown(edit), reply));
                }
            });
        false
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn refresh_guards_identity_audio_and_locked_cards() {
        let link = |version, audio| Link {
            url: "https://www.canva.com/design/a/b/view".into(),
            page: 2,
            version,
            audio,
            video: true,
        };
        assert!(link(1, true).accepts(&link(2, true)));
        assert!(!link(1, true).accepts(&link(2, false)));
        assert!(!link(2, false).accepts(&link(1, true)));
        assert!(!link(1, true).accepts(&Link {
            page: 3,
            ..link(2, true)
        }));
        let card = |level| pb::Item {
            level,
            kind: Some(pb::item::Kind::Media(pb::MediaItem {
                standalone: true,
                path: "original.jpg".into(),
                ..Default::default()
            })),
            ..Default::default()
        };
        let mut run = pb::Rundown {
            segments: vec![pb::Segment {
                items: vec![card(0), card(1)],
                ..Default::default()
            }],
            ..Default::default()
        };
        replace_media(&mut run, "original.jpg", "new.jpg");
        assert!(
            matches!(&run.segments[0].items[0].kind, Some(pb::item::Kind::Media(m)) if m.path=="new.jpg")
        );
        assert_eq!(run.segments[0].items[1], card(1));
    }
}
