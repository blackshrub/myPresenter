//! A bounded review worker checks lyrics on request and returns suggestions tied to the input.
//! The background preparation worker remains for other text. Both stay off the frame thread.

use api::{Command, Prepared};
use engine::model::Presentation;
use lyricref::stage::Outcome;
use std::collections::HashMap;
use std::sync::Arc;
use std::sync::mpsc::{Receiver, RecvTimeoutError, Sender, channel};
use std::time::{Duration, Instant};

/// Every Bible file in `dirs` (the first folder wins for one abbreviation), Indonesian first.
pub fn bible_files(dirs: &[std::path::PathBuf]) -> Vec<(api::pb::BibleInfo, std::path::PathBuf)> {
    let mut bibles: Vec<(api::pb::BibleInfo, std::path::PathBuf)> = Vec::new();
    for dir in dirs {
        let Ok(entries) = std::fs::read_dir(dir) else {
            continue;
        };
        let mut files: Vec<_> = entries
            .flatten()
            .map(|e| e.path())
            .filter(|p| p.extension().is_some_and(|x| x == "json"))
            .collect();
        files.sort();
        for f in files {
            match api::bibles::info(&f) {
                Ok(b) if !bibles.iter().any(|(x, _)| x.abbreviation == b.abbreviation) => bibles.push((b, f)),
                Ok(_) => {} // the same Bible from an earlier folder wins
                Err(e) => eprintln!("Bible {} not loaded: {e}", f.display()),
            }
        }
    }
    // Indonesian first, then English, then the rest by name
    bibles.sort_by_key(|(b, _)| (b.language != "id", b.abbreviation != "TB", b.language != "en", b.abbreviation.clone()));
    bibles
}

/// Accepts below this confidence stay held for the pre-service check (measured: 80 of 80 right).
pub const MIN_CONFIDENCE: f32 = lyricref::stage::MIN_CONFIDENCE;
/// An edited song waits this long without further edits before it is looked up.
const QUIET: Duration = Duration::from_secs(20);
/// After a round that found no network, try again after this.
const OFFLINE_RETRY: Duration = Duration::from_secs(30 * 60);
const MODEL: &str = lyricref::stage::MODEL;

/// A presentation to check: a snapshot of it at a revision.
pub struct Job {
    pub doc: Arc<Presentation>,
    pub revision: u64,
    /// From a playlist: no need to wait for typing to settle.
    pub now: bool,
}

/// Starts the prep thread; None (said once) when there is no Claude API key.
pub fn start(
    api: api::Api,
    queue: Sender<(Command, api::Reply)>,
    search: String,
) -> Option<Sender<Job>> {
    let Some(key) = crate::secrets::anthropic_key() else {
        println!(
            "lyric references: no Claude API key (myPresenter/anthropic); songs are not checked against references"
        );
        return None;
    };
    lyricref::adjudicate::use_key(key);
    let (tx, rx) = channel::<Job>();
    std::thread::Builder::new()
        .name("lyricref-prep".into())
        .spawn(move || {
            lower_priority();
            run(api, queue, rx, search);
        })
        .ok()?;
    println!("lyric references: checked at prep time against hymnals and the web");
    Some(tx)
}

/// Imported non-song text keeps the background house-rules pass. The words of a speaker's file are
/// the speaker's: they go to no check and no model.
fn wanted(p: &Presentation) -> bool {
    !matches!(p.library.as_str(), "Ayat" | "Song" | "SING" | "Teks rundown" | "Liturgi") && p.bible_reference.is_none()
        && !engine::spelling::net::speakers_own(p)
}

pub type ReviewJob = (Arc<Presentation>, u64, api::pb::CheckLyrics, api::Reply);

fn section_renames(doc: &Presentation) -> Vec<api::pb::LyricSectionRename> {
    // Suggest a refrain only when one unnamed part repeats more than every other part.
    if doc.groups.iter().any(|g| {
        let name = g.name.to_lowercase();
        ["chorus", "reff", "ref", "refrain"].iter().any(|word| name.split_whitespace().next() == Some(*word))
    }) { return Vec::new(); }
    let Some(order) = doc.arrangements.iter().find(|a| doc.selected_arrangement.as_ref() == Some(&a.id)) else {
        return Vec::new();
    };
    let mut counts = HashMap::new();
    for id in &order.groups { *counts.entry(id.as_str()).or_insert(0) += 1; }
    let max = counts.values().copied().max().unwrap_or(0);
    if max < 2 || counts.values().filter(|n| **n == max).count() != 1 { return Vec::new(); }
    doc.groups.iter().filter(|g| counts.get(g.id.as_str()) == Some(&max)
        && matches!(g.name.to_lowercase().split_whitespace().next(), Some("verse" | "bait" | "section" | "bagian") | None))
        .map(|g| api::pb::LyricSectionRename { group_id: g.id.clone(), before: g.name.clone(), after: "Chorus".into() })
        .collect()
}

// Refine all sends a connectivity check (FitSavedLyrics) and CheckLyrics in the
// same frame. Accept both before the worker gets CPU time. Live must never wait.
fn review_queue() -> (std::sync::mpsc::SyncSender<ReviewJob>, Receiver<ReviewJob>) {
    std::sync::mpsc::sync_channel(2)
}

/// One bounded worker for both sets of clients. A review never writes to a song.
pub fn spawn_lyric_review(api: api::Api) -> std::sync::mpsc::SyncSender<ReviewJob> {
    use api::pb::{self, LyricReferenceStatus as Status};
    use lyricref::{adjudicate, sources, stage};
    let (tx, rx) = review_queue();
    std::thread::Builder::new().name("lyric-review".into()).spawn(move || {
        lower_priority();
        if let Some(key) = crate::secrets::anthropic_key() { adjudicate::use_key(key); }
        let search = std::env::var("MP_LYRIC_SEARCH").ok()
            .filter(|url| !url.trim().is_empty()).unwrap_or_else(|| "free".into());
        let mut net = sources::Net::new(sources::default_cache(), false);
        for (doc, revision, check, reply) in rx {
            if reply.is_closed() { continue; }
            let mut review = pb::LyricReview { base_revision: revision, ..Default::default() };
            net.begin_review(Duration::from_secs(6));
            let offline = |net: &sources::Net| api::library::error(pb::ErrorCode::Rejected, if net.connected {
                api::LYRICS_UNAVAILABLE
            } else {
                api::LYRICS_OFFLINE
            });
            if check.skip_wording {
                if !net.check_connection() {
                    let _ = reply.send(Err(offline(&net)));
                    continue;
                }
                if !check.skip_sections { review.section_renames = section_renames(&doc); }
                let _ = reply.send(Ok(api::Answer::LyricReview(review)));
                continue;
            }
            let Some(spelling) = api.spelling_net() else {
                let _ = reply.send(Err(api::library::error(pb::ErrorCode::Rejected, "Lyric rules are still loading.")));
                continue;
            };
            let found = stage::look_up(&doc, &mut net, &search);
            if !net.answered {
                let _ = reply.send(Err(offline(&net)));
                continue;
            }
            if !check.skip_sections { review.section_renames = section_renames(&doc); }
            let evidence = &found["evidence"];
            let mut accepted = Vec::new();
            let mut rejected = Vec::new();
            if !reply.is_closed() && adjudicate::api_key().is_some()
                && evidence["questions"].as_array().is_some_and(|q| !q.is_empty())
            {
                let packet = adjudicate::reference_packet(evidence);
                let cache_key = format!("interactive-adjudicate:{MODEL}:{packet}");
                let answer = net.cached(&cache_key, || {
                    adjudicate::ask_within(&packet, MODEL, "low", Duration::from_secs(8), 1200)
                        .ok().map(|a| a["verdicts"].to_string())
                });
                if let Some(Ok(values)) = answer.as_deref().map(serde_json::from_str::<Vec<serde_json::Value>>) {
                    for v in values {
                        if v["decision"] == "accept" && v["confidence"].as_f64().unwrap_or(0.0) >= MIN_CONFIDENCE as f64 {
                            accepted.extend(v["id"].as_str().map(str::to_owned));
                        } else if v["decision"] == "reject" {
                            rejected.extend(v["id"].as_str().map(str::to_owned));
                        }
                    }
                }
            }
            let mut candidates = accepted;
            for q in evidence["questions"].as_array().into_iter().flatten() {
                if stage::pronoun_question(q) && let Some(id) = q["id"].as_str()
                    && !rejected.iter().any(|r| r == id)
                {
                    candidates.push(id.to_owned());
                }
            }
            let reference = stage::verdict(&doc, &spelling.house, &found, &candidates);
            let status = if reference.is_some() { Status::Matched } else { Status::NoMatch };
            let suggestions = engine::spelling::net::lyric_review(&spelling, &doc, &reference.unwrap_or_default());
            review.suggestions = suggestions.iter().map(api::convert::correction).map(|mut c| {
                // A change of speaker needs confirmation even on the first paste.
                use lyricref::text::{key, pronoun_swap};
                if c.rule == "reference" && pronoun_swap(&key(&c.before), &key(&c.after)) {
                    c.rule = "reference.pronoun".into();
                }
                c
            }).collect();
            review.status = status.into();
            let _ = reply.send(Ok(api::Answer::LyricReview(review)));
        }
    }).expect("lyric review worker");
    tx
}

/// The lyric text the stage compares: what decides whether a song needs another look.
fn text_hash(p: &Presentation) -> u64 {
    lyricref::stage::groups(p)
        .iter()
        .fold(0xcbf29ce484222325u64, |h, (g, t)| {
            format!("{g}\n{t}")
                .bytes()
                .fold(h, |h, b| (h ^ b as u64).wrapping_mul(0x100000001b3))
        })
}

fn run(api: api::Api, queue: Sender<(Command, api::Reply)>, rx: Receiver<Job>, search: String) {
    let mut net = lyricref::sources::Net::new(lyricref::sources::default_cache(), false);
    // id -> (latest snapshot, when it came, whether it may run at once)
    let mut waiting: HashMap<String, (Job, Instant)> = HashMap::new();
    // id -> lyric text hash already checked
    let mut checked: HashMap<String, u64> = HashMap::new();
    // replies to prepared documents the frame thread has not applied yet
    let mut pending: Vec<(String, u64, api::ReplyReceiver)> = Vec::new();
    let mut offline_until: Option<Instant> = None;
    let mut said_offline = false;
    loop {
        match rx.recv_timeout(Duration::from_secs(2)) {
            Ok(job) => {
                if wanted(&job.doc) {
                    let id = job.doc.id.clone();
                    waiting.insert(id, (job, Instant::now()));
                }
                continue; // take everything queued before working
            }
            Err(RecvTimeoutError::Timeout) => {}
            Err(RecvTimeoutError::Disconnected) => return,
        }
        // answers from the frame thread
        pending.retain_mut(|(id, hash, reply)| match api::poll_reply(reply) {
            Some(Ok(_)) => {
                checked.insert(id.clone(), *hash);
                false
            }
            Some(Err(_)) => false, // changed since: its edit brings a new job
            None => true,          // held back while the song is on air
        });
        if offline_until.is_some_and(|t| Instant::now() < t) {
            continue;
        }
        let Some(spelling) = api.spelling_net() else {
            continue;
        }; // the house rules are still loading
        // the next song that is ready: a playlist song at once, an edited one after QUIET
        let ready = waiting
            .iter()
            .filter(|(id, (job, at))| {
                (job.now || at.elapsed() >= QUIET) && !pending.iter().any(|(p, _, _)| p == *id)
            })
            .map(|(id, _)| id.clone())
            .next();
        let Some(id) = ready else { continue };
        let (job, _) = waiting.remove(&id).expect("listed above");
        let hash = text_hash(&job.doc);
        if checked.get(&id) == Some(&hash) {
            continue;
        }
        match lyricref::stage::prepare(
            &job.doc,
            &spelling,
            &mut net,
            &search,
            MODEL,
            MIN_CONFIDENCE,
        ) {
            Outcome::Offline => {
                if !said_offline {
                    println!("lyric references: no network; songs are checked when it is back");
                    said_offline = true;
                }
                offline_until = Some(Instant::now() + OFFLINE_RETRY);
                waiting.insert(id, (job, Instant::now() - QUIET));
            }
            Outcome::Unchanged => {
                said_offline = false;
                checked.insert(id, hash);
            }
            Outcome::Prepared(doc, corrections) => {
                said_offline = false;
                let new_hash = text_hash(&doc);
                let (reply, answer) = api::reply_channel();
                let command = Command::Prepared(Prepared {
                    id: id.clone(),
                    base_revision: job.revision,
                    doc: Arc::new(doc),
                    corrections,
                });
                if queue.send((command, reply)).is_err() {
                    return; // the core is ending
                }
                pending.push((id, new_hash, answer));
            }
        }
    }
}

#[cfg(windows)]
pub(crate) fn lower_priority() {
    use windows_sys::Win32::System::Threading::{
        GetCurrentThread, SetThreadPriority, THREAD_PRIORITY_LOWEST,
    };
    // SAFETY: the pseudo-handle of the calling thread needs no closing
    unsafe {
        SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_LOWEST);
    }
}

#[cfg(target_os = "macos")]
pub(crate) fn lower_priority() {
    // Only this worker. Lowering the whole process would affect Live.
    unsafe { libc::setpriority(libc::PRIO_DARWIN_THREAD, 0, libc::PRIO_DARWIN_BG); }
}

#[cfg(target_os = "linux")]
pub(crate) fn lower_priority() {
    // SAFETY: setpriority on this thread's id only lowers its own priority
    unsafe {
        let tid = libc::syscall(libc::SYS_gettid) as libc::id_t;
        libc::setpriority(libc::PRIO_PROCESS, tid, 19);
    }
}

/// The jobs for every presentation in the playlists (the coming services).
pub fn playlist_jobs(docs: &api::Library) -> Vec<Job> {
    fn walk(nodes: &[engine::model::PlaylistNode], ids: &mut Vec<String>) {
        for n in nodes {
            for i in &n.items {
                if let engine::model::PlaylistItem::Presentation {
                    presentation_id: Some(id),
                    ..
                } = i
                    && !ids.contains(id)
                {
                    ids.push(id.clone());
                }
            }
            walk(&n.children, ids);
        }
    }
    let mut ids = Vec::new();
    walk(docs.playlists(), &mut ids);
    ids.iter()
        .filter_map(|id| docs.presentation(id))
        .map(|e| Job {
            doc: e.doc.clone(),
            revision: e.revision,
            now: true,
        })
        .collect()
}

/// The job after an applied edit or playlist change (None for other commands).
pub fn jobs_after(command: &Command, docs: &api::Library) -> Vec<Job> {
    match command {
        Command::EditPresentation(e) => docs
            .presentation(&e.id)
            .map(|p| Job {
                doc: p.doc.clone(),
                revision: p.revision,
                now: false,
            })
            .into_iter()
            .collect(),
        Command::EditPlaylist(_) => playlist_jobs(docs),
        _ => Vec::new(), // its own Prepared documents come back through the hash check
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn refine_all_queues_both_checks_before_the_worker_wakes() {
        let (tx, rx) = review_queue();
        let job = |skip_wording| (Arc::new(Presentation::default()), 1, api::pb::CheckLyrics {
            skip_wording, skip_sections: skip_wording, ..Default::default()
        }, api::reply_channel().0);
        for first in [true, false] {
            assert!(tx.try_send(job(first)).is_ok());
            assert!(tx.try_send(job(!first)).is_ok());
            assert!(matches!(tx.try_send(job(first)), Err(std::sync::mpsc::TrySendError::Full(_))));
            assert_eq!(rx.recv().unwrap().2.skip_wording, first);
            assert_eq!(rx.recv().unwrap().2.skip_wording, !first);
        }
    }

    #[test]
    fn songs_only_and_text_decides() {
        let mut p = Presentation {
            id: "a".into(),
            library: "Song".into(),
            ..Default::default()
        };
        assert!(!wanted(&p));
        let empty = text_hash(&p);
        p.groups.push(engine::model::Group {
            name: "V".into(),
            slides: vec![engine::model::Slide {
                id: "s".into(),
                enabled: true,
                elements: vec![engine::model::Element::Text(engine::model::TextBox {
                    text: "Kasih-Mu".into(),
                    ..Default::default()
                })],
                ..Default::default()
            }],
            ..Default::default()
        });
        assert_ne!(text_hash(&p), empty);
        p.library = "Others".into();
        assert!(wanted(&p)); // announcements: the model, no web lookup
        p.library = "Ayat".into();
        assert!(!wanted(&p)); // scripture stays with TB
        p.library = "PPT".into();
        assert!(!wanted(&p)); // the words of a speaker's file are the speaker's
    }
}
