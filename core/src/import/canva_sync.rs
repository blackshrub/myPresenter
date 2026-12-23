//! One booth-owned schedule for all operators. Only the deck worker reads
//! public links and captures new files. The ordinary revision-checked edit
//! publishes them together after the complete import has succeeded.
use super::*;
use serde::{Deserialize, Serialize};
use std::collections::{HashMap, VecDeque};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};
use url::Url;

pub(super) const CURRENT: &str = "Canva: current";
const INTERVAL: Duration = Duration::from_secs(90);
const NO_LINK: &str = "Canva: source";
const FILE: &str = ".canva-source.json";

#[derive(Serialize, Deserialize)]
struct Source {
    id: String,
    url: String,
    version: Option<u64>,
    // The requested ceiling, not the number of frames a slow browser delivered.
    #[serde(default)]
    frame_rate: String,
}

impl Source {
    fn needs_upgrade(&self, doc: &Presentation, rate: FrameRate) -> bool {
        // Legacy captures requested every frame, including at 60 Hz.
        self.frame_rate.parse::<FrameRate>().is_ok_and(|r| r.fps().round() < rate.fps().round())
            && doc.groups.iter().flat_map(|g| &g.slides).any(|s| matches!(s.elements.get(1), Some(Element::Video { .. })))
    }
}

pub(super) fn save_source(
    folder: &Path,
    url: &Url,
    id: &str,
    version: Option<u64>,
    rate: FrameRate,
) -> std::io::Result<()> {
    let mut file = std::fs::OpenOptions::new();
    file.create_new(true).write(true);
    #[cfg(unix)]
    std::os::unix::fs::OpenOptionsExt::mode(&mut file, 0o600);
    let file = file.open(folder.join(FILE))?;
    serde_json::to_writer(
        file,
        &Source {
            id: id.into(),
            url: url.to_string(),
            version,
            frame_rate: rate.to_string(),
        },
    )?;
    Ok(())
}

fn source(folder: &Path, id: &str) -> Result<Source, &'static str> {
    let file = std::fs::File::open(folder.join(FILE)).map_err(|_| NO_LINK)?;
    let saved: Source =
        serde_json::from_reader(std::io::Read::take(file, 4096)).map_err(|_| NO_LINK)?;
    if saved.id != id {
        return Err(NO_LINK);
    }
    Ok(saved)
}

pub(super) fn saved_version(folder: &Path, id: &str) -> Option<u64> {
    source(folder, id).ok()?.version
}

// A hint from the public viewer, not a required Canva API. Ignore the site
// build, thumbnail, page count and version numbers of individual assets.
pub(super) fn marker(url: &Url) -> Option<String> {
    let design = url.path_segments()?.nth(1)?;
    Some(format!(r#""A":"{design}","B":"#))
}

fn version(html: &str, url: &Url) -> Option<u64> {
    let (_, tail) = html.split_once(&marker(url)?)?;
    let (number, _) = tail.split_once(',')?;
    number.parse().ok()
}

pub(super) fn probe(url: &Url) -> Result<Option<u64>, &'static str> {
    let mut reply = super::import_agent().get(url.as_str())
        .config().timeout_global(Some(Duration::from_secs(10))).build()
        .header("Accept", "text/html").header("Cache-Control", "no-cache")
        .header("User-Agent", "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/143.0.0.0 Safari/537.36").call().map_err(|_| canva::VIEWER)?;
    if !reply.status().is_success() {
        return Err(canva::VIEWER);
    }
    let html = reply
        .body_mut()
        .with_config()
        .limit(8 * 1024 * 1024)
        .read_to_string()
        .map_err(|_| canva::VIEWER)?;
    Ok(version(&html, url))
}

// Both local and server copies must match the same public revision.
// Keep a confirmed value for this import only. A failed probe can retry.
pub(super) struct PublicLink {
    pub(super) url: Url,
    version: Option<u64>,
}

impl PublicLink {
    pub(super) fn new(url: Url) -> Self {
        Self { url, version: None }
    }

    pub(super) fn version(&mut self) -> Option<u64> {
        if self.version.is_none() {
            self.version = probe(&self.url).ok().flatten();
        }
        self.version
    }
}

fn eligible(p: &Presentation) -> bool {
    p.deck
        .as_ref()
        .is_some_and(|d| d.pictures == DeckPictures::Canva)
        && (canva_package::prepared(&p.id) || p.id.strip_prefix("canva-")
            .is_some_and(|s| s.len() == 16 && s.bytes().all(|b| b.is_ascii_hexdigit())))
}

pub(super) fn register_link(access: &crate::remote::Access, folder: &Path, id: &str) {
    if let Ok(saved) = source(folder, id)
        && let Ok(url) = canva::parse(&saved.url)
        && url.host_str() == Some("www.canva.com")
    {
        access.register_canva(id, &url);
    }
}

fn unchanged(p: &Presentation, revision: u64) -> pb::DeckImported {
    deck_result(p, revision, vec![])
}

// Only reuse a pristine, complete import of this exact public link. A
// speaker may re-import to restore the original order or fix a missing file.
pub(super) fn already_saved(docs: &api::Library, dir: &Path, link: &mut PublicLink, rate: FrameRate) -> Option<pb::DeckImported> {
    for entry in docs.presentations() {
        let doc = &entry.doc;
        if entry.revision != 1 || !eligible(doc) || doc.groups.len() != 1
            || doc.deck.as_ref().is_none_or(|d| !d.review_pages.is_empty()) {
            continue;
        }
        let Some(base) = folder(dir, doc) else { continue };
        let Ok(saved) = source(base, &doc.id) else { continue };
        if saved.url != link.url.as_str() || saved.version.is_none() || saved.needs_upgrade(doc, rate) { continue; }
        let version = link.version()?;
        let steps = &doc.groups[0].slides;
        if Some(version) == saved.version && !steps.is_empty() && steps.iter().enumerate().all(|(i, step)| {
            let image = base.join(format!("{:03}.jpg", i + 1));
            let clip = image.with_extension("mov");
            let regular = |file: &Path| file.symlink_metadata().is_ok_and(|m| m.is_file() && m.len() > 0);
            matches!(step.elements.first(), Some(Element::Image { path, .. }) if Path::new(path) == image)
                && regular(&image) && image::image_dimensions(&image).ok() == Some((WIDTH, 1080))
                && match &step.elements[1..] {
                    [] => true,
                    [Element::Video { path, .. }] => Path::new(path) == clip && regular(&clip),
                    _ => false,
                }
        }) {
            return Some(unchanged(doc, entry.revision));
        }
    }
    None
}

fn refresh(
    queue: &Sender<(api::Command, api::Reply)>,
    dir: &Path,
    before: &Presentation,
    revision: u64,
    manual: bool,
    rate: FrameRate,
    access: Option<&crate::remote::Access>,
    progress: &canva::Progress,
) -> Result<pb::DeckImported, String> {
    progress.phase(Phase::CanvaLink);
    let current = folder(dir, before).ok_or(NO_LINK)?;
    let old = source(current, &before.id)?;
    let url = canva::parse(&old.url)?;
    if url.host_str() != Some("www.canva.com") {
        return Err(NO_LINK.into());
    }
    if let Some(access) = access {
        access.register_canva(&before.id, &url);
    }
    // A manual check can fall back to the browser if a lightweight
    // read is unavailable. Never replace a newer copy with a cached page.
    let hint = match probe(&url) {
        Ok(value) => value,
        Err(_) if manual => None,
        Err(e) => return Err(e.into()),
    };
    // Allow a manual retry to repair a legacy capture warning even when
    // the speaker has not changed the Canva design. Never loop on auto-sync.
    let upgrade = old.needs_upgrade(before, rate);
    let repair = upgrade || manual && before.deck.as_ref().is_some_and(|d| !d.review_pages.is_empty());
    if let (Some(latest), Some(previous)) = (hint, old.version) {
        if latest < previous {
            return Err(canva::VIEWER.into());
        }
        if latest == previous && !repair {
            return Ok(unchanged(before, revision));
        }
    }
    let out = dir.join(format!("{}-{:016x}", before.id, super::unique("canva", 0)));
    std::fs::create_dir(&out).map_err(|_| "Canva: storage")?;
    let result = (|| {
        let mut imported = match canva::capture(&url, &before.id, &out, old.version.filter(|_| !repair), rate, progress) {
            Err(CURRENT) if hint.is_none() || hint == old.version => {
                return Ok(unchanged(before, revision));
            }
            Err(CURRENT) => return Err(canva::VIEWER.into()),
            other => other?,
        };
        let new = source(&out, &before.id)?;
        if let Some(seen) = new.version {
            if [hint, old.version].into_iter().flatten().any(|v| v > seen) {
                return Err(canva::VIEWER.into());
            }
            if Some(seen) == old.version && !repair {
                return Ok(unchanged(before, revision));
            }
        }
        match_recordings(before, &mut imported.doc, current, &out);
        preserve_card(before, &mut imported.doc);
        // A rate change alone must not remove a working animation or a
        // click, even if a browser failed to observe it on the second pass.
        if upgrade && (new.version.is_none() || new.version == old.version)
            && !keeps_motion(before, &imported.doc) {
            return Err(canva::VIEWER.into());
        }
        if !upgrade && (new.version.is_none() || repair && new.version == old.version) && identical(before, &imported.doc, current, &out) {
            return Ok(unchanged(before, revision));
        }
        progress.phase(Phase::Saving);
        save_deck(queue, imported, revision)
    })();
    // Committed revisions have independent paths. Do not remove files used
    // by an earlier frame, backup or another document.
    if result.as_ref().is_ok_and(|d| d.revision == revision) || result.is_err() {
        let _ = std::fs::remove_dir_all(&out);
    }
    result
}

fn keeps_motion(before: &Presentation, after: &Presentation) -> bool {
    let old = &before.groups[0].slides;
    let new = &after.groups[0].slides;
    old.len() == new.len() && old.iter().zip(new).all(|(a, b)|
        a.id == b.id && a.label == b.label && a.elements.len() <= b.elements.len())
}

fn identical(before: &Presentation, after: &Presentation, current: &Path, out: &Path) -> bool {
    let a = &before.groups[0].slides;
    let b = &after.groups[0].slides;
    before.deck == after.deck
        && a.len() == b.len()
        && a.iter().zip(b).enumerate().all(|(i, (old, new))| {
            if old.label != new.label || old.elements.len() != new.elements.len() {
                return false;
            }
            let name = format!("{:03}", i + 1);
            ["jpg", "mov"].iter().all(|ext| {
                let file = format!("{name}.{ext}");
                let a = current.join(&file);
                let b = out.join(&file);
                (*ext == "mov" && !a.exists() && !b.exists()) ||
                    std::fs::read(a).is_ok_and(|bytes| std::fs::read(b).is_ok_and(|new| bytes == new))
            })
        })
}

// A fresh public capture has no Canva page UUID. Keep the IDs that rundown
// boundaries and video insertions point at. Only read known files inside the
// two validated capture directories. Match repeats in source order.
fn match_recordings(before: &Presentation, after: &mut Presentation, old: &Path, new: &Path) {
    use sha2::{Digest, Sha256};
    fn fingerprint(dir: &Path, n: usize) -> Option<[u8; 32]> {
        let bytes = std::fs::read(dir.join(format!("{n:03}.thumb.jpg")))
            .or_else(|_| std::fs::read(dir.join(format!("{n:03}.jpg")))).ok()?;
        Some(Sha256::digest(bytes).into())
    }
    let mut previous: Vec<_> = before.groups[0].slides.iter().collect();
    previous.sort_by_key(|s| canva::recording_step(s));
    let slides = &mut after.groups[0].slides;
    let mut locations = HashMap::<_, VecDeque<usize>>::new();
    for (i, slide) in previous.iter().enumerate() {
        if let Some(key) = canva::recording_step(slide).and_then(|step| fingerprint(old, step)) {
            locations.entry(key).or_default().push_back(i);
        }
    }
    let mut used = vec![false; previous.len()];
    let mut mapping = Vec::new();
    for i in 1..=slides.len() {
        let found = fingerprint(new, i).and_then(|k| locations.get_mut(&k)?.pop_front());
        if let Some(src) = found { used[src] = true; }
        mapping.push(found);
    }
    // In an unchanged-length gap between two anchors, the author edited
    // the artwork in place. Do not let a newly inserted step steal an ID.
    let mut start = 0;
    for end in 0..=mapping.len() {
        if end < mapping.len() && mapping[end].is_none() { continue; }
        let left = if start == 0 { 0 } else { mapping[start-1].unwrap() + 1 };
        let right = mapping.get(end).copied().flatten().unwrap_or(previous.len());
        if left < right && right-left == end-start && !used[left..right].contains(&true) {
            for (i, slot) in mapping[start..end].iter_mut().enumerate() { *slot = Some(left+i); }
        }
        start = end+1;
    }
    let mut next = previous.iter().filter_map(|s| s.id.rsplit_once("-s")?.1.parse::<u64>().ok())
        .max().unwrap_or(0).max(previous.len() as u64);
    for (slide, src) in slides.iter_mut().zip(mapping) {
        if let Some(src) = src {
            slide.id.clone_from(&previous[src].id);
        } else {
            next += 1;
            slide.id = format!("{}-s{next}", before.id);
        }
    }
}

fn source_step(slide: &Slide, deck: &str) -> Option<usize> {
    let (id, step) = slide.id.rsplit_once("-s")?;
    if id != deck || step.parse::<u64>().ok()? == 0 { return None; }
    canva::recording_step(slide)
}

fn preserve_order(before: &Presentation, after: &mut Presentation) {
    let mut starts = Vec::new();
    for s in &before.groups[0].slides {
        if !s.label.contains('.') {
            let Some(n) = source_step(s, &before.id) else { return; };
            starts.push(n);
        }
    }
    let mut sorted = starts.clone();
    sorted.sort_unstable();
    if starts == sorted { return; }
    let slides = &mut after.groups[0].slides;
    // Preserve the operator's permutation of the surviving pages. Newly
    // inserted pages keep their source positions and builds move as a unit.
    let ranks: HashMap<_, _> = before.groups[0].slides.iter().enumerate()
        .map(|(i, s)| (s.id.as_str(), i)).collect();
    let mut matched: Vec<_> = slides.iter().filter(|s| !s.label.contains('.')).enumerate()
        .filter_map(|(i, s)| Some((i, *ranks.get(s.id.as_str())?))).collect();
    let slots: Vec<_> = matched.iter().map(|(i, _)| *i).collect();
    matched.sort_by_key(|(_, rank)| *rank);
    let mut position: Vec<_> = (1..=slides.iter().filter(|s| !s.label.contains('.')).count()).collect();
    for (local, (source, _)) in slots.into_iter().zip(matched) {
        position[source] = local + 1;
    }
    for slide in slides.iter_mut() {
        if let Some(local) = canva::page_number(slide).and_then(|n| position.get((n as usize).wrapping_sub(1))) {
            let end = slide.label.find('.').unwrap_or(slide.label.len());
            slide.label.replace_range(..end, &local.to_string());
        }
    }
    slides.sort_by_key(canva::page_number);
    if let Some(deck) = &mut after.deck {
        let review = std::mem::take(&mut deck.review_pages);
        deck.review_pages = slides.iter().enumerate().filter_map(|(i, s)| {
            review.contains(&(source_step(s, &after.id)? as u32)).then_some(i as u32 + 1)
        }).collect();
    }
}

fn preserve_card(before: &Presentation, after: &mut Presentation) {
    preserve_order(before, after);
    if before.deck.as_ref().is_some_and(|d| before.name != d.file) {
        after.name.clone_from(&before.name);
    }
    for slide in &mut after.groups[0].slides {
        if let Some(old) = before.groups[0]
            .slides
            .iter()
            .find(|s| s.id == slide.id)
        {
            slide.notes.clone_from(&old.notes);
            slide.enabled = old.enabled;
            slide.transition = old.transition.clone();
        }
    }
}

struct Check {
    id: String,
    revision: u64,
    result: api::ReplyReceiver,
    callers: Vec<api::Reply>,
    progress: canva::Progress,
}

#[derive(Default)]
pub struct CanvaSync {
    pub status: Option<pb::CanvaSync>,
    rate: FrameRate,
    next: HashMap<String, Instant>,
    scan: Option<Instant>,
    running: Option<Check>,
    requests: VecDeque<(String, api::Reply, DeckUpdates)>,
}

impl CanvaSync {
    pub(crate) fn phone_album(dir: &Path, doc: &Presentation) -> Option<api::PhoneAlbum> {
        if !eligible(doc) || doc.groups.len() != 1 {
            return None;
        }
        let folder = folder(dir, doc)?.to_owned();
        let slides = &doc.groups[0].slides;
        if !(1..=250).contains(&slides.len()) {
            return None;
        }
        let mut labels = Vec::with_capacity(slides.len());
        let mut indices = Vec::with_capacity(slides.len());
        for slide in slides {
            let Element::Image { path, .. } = slide.elements.first()? else {
                return None;
            };
            let n = source_step(slide, &doc.id)?;
            if !(1..=slides.len()).contains(&n) || indices.contains(&n)
                || Path::new(path) != folder.join(format!("{n:03}.jpg"))
                || slide.label.len() > 6
                || canva::page_number(slide).is_none()
                || !slide.label.bytes().all(|b| b.is_ascii_digit() || b == b'.')
            {
                return None;
            }
            indices.push(n);
            labels.push(if slide.enabled {
                slide.label.clone()
            } else {
                String::new()
            });
        }
        Some(api::PhoneAlbum {
            id: api::new_id().replace('-', ""),
            labels,
            image: Box::new(move |index| {
                let path = folder.join(format!("{:03}.jpg", indices.get(index)?));
                if !path.symlink_metadata().ok()?.is_file()
                    || folder.symlink_metadata().ok()?.is_symlink()
                {
                    return None;
                }
                let thumb = path.with_extension("thumb.jpg");
                if thumb
                    .symlink_metadata()
                    .is_ok_and(|m| m.is_file() && m.len() <= 192 * 1024)
                    && let Ok(bytes) = std::fs::read(&thumb)
                    && bytes.starts_with(&[0xff, 0xd8, 0xff])
                    && bytes.ends_with(&[0xff, 0xd9])
                {
                    return Some(bytes);
                }
                // Imports from before phone previews still work offline.
                canva::thumbnail(&path)
            }),
        })
    }

    // Restore links on the gateway thread before its first connection. A
    // slow or unavailable Canva viewer must not delay an existing remote.
    pub(crate) fn restore_links(
        docs: api::Library,
        dir: PathBuf,
        access: Arc<crate::remote::Access>,
    ) {
        for doc in docs.presentations().map(|entry| &entry.doc) {
            if eligible(doc)
                && let Some(folder) = folder(&dir, doc)
            {
                register_link(&access, folder, &doc.id);
            }
        }
    }

    pub(crate) fn valid(r: &pb::ImportDeck) -> bool {
        r.refresh_canva && r.drive_url.is_empty()
            && r.library == "PPT"
            && r.canva_url.is_empty()
            && r.path.is_empty()
            && !r.source_id.is_empty()
            && r.fonts.is_empty()
            && r.styles.is_empty() && r.page_edits.is_empty() && r.paragraphs.is_empty() && r.moves.is_empty() && r.inserts.is_empty() && r.removals.is_empty() && r.edit_card.is_none() && r.source_revision == 0 && r.edit_base == 0
    }

    pub fn request(&mut self, docs: &api::Library, request: pb::ImportDeck, reply: api::Reply, updates: DeckUpdates) {
        let id = &request.source_id;
        if !Self::valid(&request) || !docs.presentation(id).is_some_and(|p| eligible(&p.doc)) {
            let _ = reply.send(Err(api::library::error(pb::ErrorCode::BadRequest, NO_LINK)));
        } else if self.requests.len() >= 6
            || self
                .running
                .as_ref()
                .is_some_and(|job| job.callers.len() >= 6)
        {
            let _ = reply.send(Err(api::library::error(
                pb::ErrorCode::Rejected,
                "Canva: busy",
            )));
        } else if let Some(job) = self.running.as_mut().filter(|job| &job.id == id) {
            job.progress.watch(updates);
            job.callers.push(reply);
        } else {
            updates.report(Phase::CanvaQueued, "", 0, 0);
            self.requests.push_back((request.source_id, reply, updates));
        }
    }

    pub fn tick(
        &mut self,
        docs: &api::Library,
        worker: &MediaWorker,
        queue: &Sender<(api::Command, api::Reply)>,
        dir: &Path,
        rate: FrameRate,
        access: Option<&Arc<crate::remote::Access>>,
    ) {
        let now = Instant::now();
        if let Some(job) = &mut self.running {
            let Some(result) = api::poll_reply(&mut job.result) else {
                if let Some(status) = &mut self.status && status.transfer_percent.is_some() {
                    status.transfer_percent = Some(job.progress.received());
                }
                return;
            };
            let updated =
                matches!(&result, Ok(api::Answer::DeckImported(d)) if d.revision != job.revision);
            let reason = result.as_ref().err().map_or("", |e| e.message.as_str());
            let transfer = job.revision == 0;
            let delay = if transfer && !updated {
                Duration::from_secs(15)
            } else if transfer {
                Duration::from_secs(3) // Recheck the public revision after a delayed handoff.
            } else if reason == NO_LINK {
                Duration::from_secs(3600)
            } else {
                INTERVAL
            };
            self.next.insert(job.id.clone(), now + delay);
            self.status = Some(pb::CanvaSync {
                presentation_id: job.id.clone(),
                transfer_percent: transfer.then_some(if updated { 100 } else { job.progress.received() }),
                busy: false,
                updated,
                checked_at: SystemTime::now()
                    .duration_since(UNIX_EPOCH)
                    .unwrap_or_default()
                    .as_secs(),
                error: if reason.is_empty() || reason.starts_with("Canva: ") {
                    reason.into()
                } else {
                    canva::VIEWER.into()
                },
            });
            for caller in job.callers.drain(..) {
                let _ = caller.send(result.clone());
            }
            self.running = None;
            self.scan = Some(now + Duration::from_secs(3));
            // Publish the result before the next queued request becomes busy.
            return;
        }
        if self.rate != rate {
            // Reuse higher-rate files on a slower output. On a switch up,
            // check the library as soon as the current worker finishes.
            if self.rate.fps().round() < rate.fps().round() {
                self.next.clear();
                self.scan = None;
            }
            self.rate = rate;
        }
        let (id, mut callers) = if let Some((id, caller, updates)) = self.requests.pop_front() {
            let caller = (caller, updates);
            (id, vec![caller])
        } else {
            if self.scan.is_some_and(|t| t > now) {
                return;
            }
            self.scan = Some(now + Duration::from_secs(5));
            self.next.retain(|id, at| *at > now || docs.presentation(id).is_some());
            // A link from myPlan is already in its final card position. Fetch it
            // before routine version checks, without opening that rundown in Live.
            if let Some(access) = access.filter(|a| a.canva_endpoint().is_some())
                && let Some(id) = docs.plan_presentation_ids().find(|id| canva_package::prepared(id)
                    && docs.presentation(id).is_none() && !self.next.contains_key(*id)) {
                let (reply, result) = api::reply_channel();
                let (queue, dir, access) = (queue.clone(), dir.to_owned(), access.clone());
                let progress = canva::Progress::default();
                let (key, transfer) = (id.to_owned(), progress.clone());
                worker.submit(reply, move || {
                    canva_package::fetch(&queue, &dir, &key, &access, &transfer)
                        .map(api::Answer::DeckImported)
                        .map_err(|e| api::library::error(pb::ErrorCode::Rejected, e))
                });
                self.status = Some(pb::CanvaSync {
                    presentation_id: id.into(), busy: true, transfer_percent: Some(0), ..Default::default()
                });
                self.running = Some(Check { id: id.into(), revision: 0, result, callers: vec![], progress });
                return;
            }
            let Some(id) = docs
                .presentations()
                .filter(|p| eligible(&p.doc))
                .map(|p| &p.doc.id)
                .filter(|id| self.next.get(*id).is_none_or(|at| *at <= now))
                .min_by_key(|id| self.next.get(*id))
            else {
                return;
            };
            (id.clone(), vec![])
        };
        let Some(entry) = docs.presentation(&id).filter(|p| eligible(&p.doc)) else {
            return;
        };
        while self.requests.front().is_some_and(|p| p.0 == id) {
            let (_, caller, updates) = self.requests.pop_front().unwrap();
            callers.push((caller, updates));
        }
        let manual = !callers.is_empty();
        let progress = canva::Progress::default();
        let callers = callers.into_iter().map(|(caller, updates)| {
            progress.watch(updates);
            caller
        }).collect();
        let capture = progress.clone();
        let revision = entry.revision;
        let (queue, dir, doc) = (queue.clone(), dir.to_owned(), entry.doc.clone());
        let (reply, result) = api::reply_channel();
        let access = access.cloned();
        worker.submit(reply, move || {
            refresh(&queue, &dir, &doc, revision, manual, rate, access.as_deref(), &capture)
                .map(api::Answer::DeckImported)
                .map_err(|e| api::library::error(pb::ErrorCode::Rejected, e))
        });
        self.status = Some(pb::CanvaSync {
            presentation_id: id.clone(),
            busy: true,
            ..Default::default()
        });
        self.running = Some(Check {
            id,
            revision,
            result,
            callers,
            progress,
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_higher_clock_only_rebuilds_limited_motion_and_keeps_working_clicks() {
        let id = "canva-0123456789abcdef";
        let deck = |animated| canva::public_deck(id, "Talk".into(),
            vec![canva::public_slide(id, 1, "1".into(), Path::new("001.jpg"), animated)], vec![]).doc;
        let mut saved = Source { id: id.into(), url: String::new(), version: Some(7), frame_rate: "29.97".into() };
        let (still, motion) = (deck(false), deck(true));
        assert!(!saved.needs_upgrade(&still, FrameRate::Fps60));
        assert!(!saved.needs_upgrade(&motion, FrameRate::Fps30));
        assert!(saved.needs_upgrade(&motion, FrameRate::Fps59_94));
        assert!(saved.needs_upgrade(&motion, FrameRate::Fps60));
        saved.frame_rate = "60".into();
        assert!(!saved.needs_upgrade(&motion, FrameRate::Fps30));
        assert!(!saved.needs_upgrade(&motion, FrameRate::Fps60));
        assert!(!keeps_motion(&motion, &still));
        assert!(keeps_motion(&motion, &motion));
        let mut more = motion.clone();
        more.groups[0].slides.push(canva::public_slide(id, 2, "1.1".into(), Path::new("002.jpg"), true));
        assert!(!keeps_motion(&more, &motion));
    }

    #[test]
    fn public_revision_is_shared_only_within_one_import_and_can_retry() {
        use std::io::{BufRead, BufReader, Write};

        let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
        let url = Url::parse(&format!("http://{}/design/ab12/xyz/view", listener.local_addr().unwrap())).unwrap();
        let server = std::thread::spawn(move || {
            // All three probes must use the same keep-alive connection.
            let (stream, _) = listener.accept().unwrap();
            stream.set_read_timeout(Some(Duration::from_secs(3))).unwrap();
            let mut client = BufReader::new(stream);
            for html in [r#""A":"ab12","B":64,"#, "missing", r#""A":"ab12","B":65,"#] {
                let mut headers = String::new();
                while !headers.ends_with("\r\n\r\n") {
                    assert!(client.read_line(&mut headers).unwrap() > 0);
                }
                assert!(headers.starts_with("GET /design/ab12/xyz/view "));
                assert!(!headers.to_ascii_lowercase().contains("authorization:"));
                write!(client.get_mut(), "HTTP/1.1 200 OK\r\nContent-Length: {}\r\n\r\n{html}", html.len()).unwrap();
            }
        });
        let mut first = PublicLink::new(url.clone());
        assert_eq!(first.version(), Some(64));
        assert_eq!(first.version(), Some(64));
        let mut second = PublicLink::new(url);
        assert_eq!(second.version(), None);
        assert_eq!(second.version(), Some(65));
        server.join().unwrap();
    }

    #[test]
    fn read_the_named_design_revision_only() {
        let url = canva::parse("https://www.canva.com/design/ab12/xyz/view").unwrap();
        let html = r#"{"A":"other","B":215,"data":[{"A":"ab12","B":64,"pages":37}]}"#;
        assert_eq!(version(html, &url), Some(64));
        assert_eq!(version(r#"{"A":"ab12","B":"x","pages":37}"#, &url), None);
        assert_eq!(version(r#"{"A":"abc12","B":80,"pages":1}"#, &url), None);
    }

    #[test]
    fn insertions_before_a_video_leave_the_original_range_anchors_in_place() {
        let id = "canva-0123456789abcdef";
        let dir = std::env::temp_dir().join(format!("mp-revision-{}", api::new_id()));
        let deck = |folder: &Path, names: &[&str]| {
            std::fs::create_dir_all(folder).unwrap();
            let slides = names.iter().enumerate().map(|(i, name)| {
                let n = i+1;
                let path = folder.join(format!("{n:03}.jpg"));
                std::fs::write(&path, name).unwrap();
                canva::public_slide(id, n, n.to_string(), &path, false)
            }).collect();
            Presentation { id: id.into(), groups: vec![Group { slides, ..Default::default() }], ..Default::default() }
        };
        let old = dir.join("before");
        let new = dir.join("after");
        let before = deck(&old, &["A", "B", "C", "D", "Kesaksian", "Lanjut"]);
        let mut after = deck(&new, &["I", "II", "III", "A", "B", "C", "D", "Kesaksian", "Lanjut"]);
        match_recordings(&before, &mut after, &old, &new);
        preserve_card(&before, &mut after);
        let slides = &after.groups[0].slides;
        assert_eq!(slides[7].id, before.groups[0].slides[4].id);
        assert_eq!(slides[8].id, before.groups[0].slides[5].id);
        assert_eq!(slides.iter().map(|s| &s.id).collect::<std::collections::HashSet<_>>().len(), 9);
        assert!(canva::plays_after(&slides[3], Some(&slides[2])));
        assert!(!canva::plays_after(&slides[0], Some(&slides[8])));

        let mut reordered = before.clone();
        reordered.groups[0].slides.swap(1, 2);
        preserve_card(&reordered, &mut after);
        let slides = &after.groups[0].slides;
        assert_eq!(slides[4].id, before.groups[0].slides[2].id);
        assert_eq!(slides[5].id, before.groups[0].slides[1].id);
        assert_eq!(slides[7].id, before.groups[0].slides[4].id);
        std::fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn phone_previews_only_publish_the_steps_in_one_import() {
        let id = "canva-0123456789abcdef";
        let dir = Path::new("imports");
        let mut doc = Presentation {
            id: id.into(),
            deck: Some(DeckImport {
                file: "Sermon".into(),
                pictures: DeckPictures::Canva,
                original_id: String::new(),
                editable_source: false,
                review_pages: vec![],
                missing_fonts: vec![],
                overflow_pages: vec![],
            }),
            groups: vec![Group {
                slides: ["1", "1.1", "2"]
                    .into_iter()
                    .enumerate()
                    .map(|(i, label)| {
                        let n = i + 1;
                        Slide {
                            id: format!("{id}-s{n}"),
                            label: label.into(),
                            enabled: i != 2,
                            elements: vec![Element::Image { group: String::new(),
                                name: "Slide".into(),
                                path: dir
                                    .join(id)
                                    .join(format!("{n:03}.jpg"))
                                    .to_string_lossy()
                                    .into_owned(),
                                rect: [0., 0., 1920., 1080.],
                                opacity: 1.,
                            }],
                            ..Default::default()
                        }
                    })
                    .collect(),
                ..Default::default()
            }],
            ..Default::default()
        };
        let first = CanvaSync::phone_album(dir, &doc).unwrap();
        assert_eq!(first.labels, ["1", "1.1", ""]);
        assert_ne!(first.id, CanvaSync::phone_album(dir, &doc).unwrap().id);
        assert!(CanvaSync::phone_album(Path::new("other"), &doc).is_none());
        let mut updated = doc.clone();
        updated.deck.as_mut().unwrap().review_pages = vec![1, 3];
        let slides = &mut doc.groups[0].slides;
        slides.rotate_right(1);
        for (slide, label) in slides.iter_mut().zip(["1", "2", "2.1"]) {
            slide.label = label.into();
        }
        preserve_card(&doc, &mut updated);
        assert_eq!(updated.groups[0].slides, doc.groups[0].slides);
        assert_eq!(updated.deck.unwrap().review_pages, [1, 2]);
        let order = CanvaSync::phone_album(dir, &doc).unwrap();
        assert_eq!(order.labels, ["", "2", "2.1"]);
        assert!((order.image)(3).is_none());
        if let Element::Image { path, .. } = &mut doc.groups[0].slides[1].elements[0] {
            *path = "other/002.jpg".into();
        }
        assert!(CanvaSync::phone_album(dir, &doc).is_none());
    }

    #[test]
    fn refresh_cannot_change_the_saved_source() {
        let mut r = pb::ImportDeck {
            refresh_canva: true,
            library: "PPT".into(),
            source_id: "mydeck".into(),
            ..Default::default()
        };
        assert!(CanvaSync::valid(&r));
        r.canva_url = "https://canva.link/other".into();
        assert!(!CanvaSync::valid(&r));
        r.canva_url.clear();
        r.path = "test.pdf".into();
        assert!(!CanvaSync::valid(&r));
    }
}
