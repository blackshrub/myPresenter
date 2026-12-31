//! Local diagnostics for the supervised booth. Only counters, positions and
//! command types cross the queue. No text, file paths, addresses or media.
use api::pb::{self, live_command::Cmd};
use serde::Serialize;
use std::collections::hash_map::RandomState;
use std::hash::BuildHasher;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::sync::mpsc;
use std::time::{Instant, SystemTime, UNIX_EPOCH};

const SLOTS: u64 = 6;
const BYTES: u64 = 1024 * 1024;

#[derive(Default, Serialize)]
pub struct Sample {
    pub rate: (u64, u64),
    pub peak_work_us: u32,
    pub p99_us: u32,
    pub peak_copy_us: u32,
    pub peak_send_us: u32,
    pub skipped: u64,
    pub gpu_cache_mib: u32,
    pub decoder_failures: u32,
    pub audio_sink: i32,
    pub outputs: Vec<Output>,
}

#[derive(Serialize)]
pub struct Output {
    connections: u32,
    program: bool,
    preview: bool,
    dropped: u64,
    gap_samples: u64,
}

impl From<&pb::OutputState> for Output {
    fn from(s: &pb::OutputState) -> Self {
        Self {
            connections: s.receivers,
            program: s.program,
            preview: s.preview,
            dropped: s.dropped,
            gap_samples: s.recent_audio_gap,
        }
    }
}

#[derive(Serialize)]
#[serde(tag = "event", rename_all = "snake_case")]
enum Event {
    Live {
        command: &'static str,
        accepted: bool,
    },
    Frame(Sample),
}

#[derive(Serialize)]
struct Entry {
    ms: u64,
    frame: u64,
    // Session-local pseudonyms let two different songs on slide 1 be
    // distinguished without a stable library identifier on disk.
    source: Option<u64>,
    slide: Option<usize>,
    lost_entries: u64,
    #[serde(flatten)]
    event: Event,
}

pub fn command(cmd: &pb::LiveCommand) -> &'static str {
    match cmd.cmd.as_ref() {
        Some(Cmd::GoSlide(_) | Cmd::GoNumber(_)) => "slide",
        Some(Cmd::GoSection(_)) => "section",
        Some(Cmd::Next(_)) => "next",
        Some(Cmd::Previous(_)) => "previous",
        Some(Cmd::GoItemId(_) | Cmd::GoItem(_)) => "item",
        Some(Cmd::NextItem(_)) => "next_item",
        Some(Cmd::PreviousItem(_)) => "previous_item",
        Some(Cmd::SelectRundown(_) | Cmd::SelectPlaylist(_)) => "rundown",
        Some(Cmd::SetOutputVisible(v)) => {
            if v.visible {
                "show"
            } else {
                "hide"
            }
        }
        Some(Cmd::Standby(on)) => if *on { "standby" } else { "standby_end" },
        Some(Cmd::Clear(_)) => "clear",
        Some(Cmd::ShowBackground(_)) => "background",
        Some(Cmd::StartOver(_)) => "restart",
        Some(Cmd::SetDisplayPreset(_) | Cmd::AutoDisplayPreset(_) | Cmd::SetLook(_)) => "look",
        Some(Cmd::SegmentControl(_)) => "segment",
        Some(Cmd::DeckStep(_)) => "deck",
        Some(Cmd::StageTimer(_) | Cmd::Timer(_)) => "timer",
        Some(Cmd::StageMessage(_)) => "message",
        Some(Cmd::PlayAudio(_)) => "audio",
        Some(Cmd::Prop(_)) => "graphic",
        Some(Cmd::Undo(_)) => "undo",
        Some(_) => "layout",
        None => "invalid",
    }
}

pub struct Recorder {
    tx: mpsc::SyncSender<Entry>,
    epoch_ms: u64,
    start: Instant,
    hashes: RandomState,
    lost: u64,
}

impl Recorder {
    pub fn start(folder: PathBuf) -> Option<Self> {
        let (tx, rx) = mpsc::sync_channel(128);
        std::thread::Builder::new()
            .name("flight".into())
            .spawn(move || {
                crate::system::awaited_thread();
                if std::fs::create_dir_all(&folder).is_err() {
                    return;
                }
                let mut files = Files::default();
                for entry in rx {
                    // Best effort. A failing drive must never stop the presentation.
                    let _ = files.append(&folder, &entry);
                }
            })
            .ok()?;
        Some(Self {
            tx,
            epoch_ms: SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .ok()?
                .as_millis() as u64,
            start: Instant::now(),
            hashes: RandomState::new(),
            lost: 0,
        })
    }

    pub fn live(
        &mut self,
        frame: u64,
        show: &crate::show::Show,
        command: &'static str,
        accepted: bool,
    ) {
        self.enqueue(frame, show, Event::Live { command, accepted });
    }

    pub fn sample(&mut self, frame: u64, show: &crate::show::Show, sample: Sample) {
        self.enqueue(frame, show, Event::Frame(sample));
    }

    fn enqueue(&mut self, frame: u64, show: &crate::show::Show, event: Event) {
        let ok = self
            .tx
            .try_send(Entry {
                ms: self.epoch_ms + self.start.elapsed().as_millis() as u64,
                frame,
                source: (!show.cleared).then(|| self.hashes.hash_one(&show.presentation.id)),
                slide: (!show.cleared).then_some(show.index + 1),
                lost_entries: self.lost,
                event,
            })
            .is_ok();
        self.lost = if ok { 0 } else { self.lost.saturating_add(1) };
    }
}

#[derive(Default)]
struct Files {
    current: Option<(u64, std::fs::File, u64)>,
}

impl Files {
    fn append(&mut self, dir: &Path, item: &Entry) -> std::io::Result<()> {
        let minute = item.ms / 60_000;
        if self.current.as_ref().map(|c| c.0) != Some(minute) {
            let path = dir.join(format!("flight-{}.jsonl", minute % SLOTS));
            // Preserve the last few records if the supervisor restarts in this minute.
            let same = std::fs::metadata(&path)
                .and_then(|m| m.modified())
                .ok()
                .and_then(|t| t.duration_since(UNIX_EPOCH).ok())
                .is_some_and(|d| d.as_secs() / 60 == minute);
            let file = std::fs::OpenOptions::new()
                .write(true)
                .create(true)
                .append(same)
                .truncate(!same)
                .open(path)?;
            let bytes = file.metadata()?.len();
            self.current = Some((minute, file, bytes));
        }
        let (_, file, bytes) = self.current.as_mut().expect("open flight log");
        let mut line = serde_json::to_vec(item)?;
        line.push(b'\n');
        if *bytes + line.len() as u64 <= BYTES {
            *bytes += line.len() as u64;
            file.write_all(&line)?;
        }
        Ok(())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn samples_survive_a_restart_in_the_same_minute() {
        let dir = std::env::temp_dir().join(format!("mp-sample-{}", std::process::id()));
        std::fs::create_dir(&dir).unwrap();
        let ms = SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_millis() as u64;
        let entry = Entry {
            ms,
            frame: 60,
            source: Some(43),
            slide: Some(4),
            lost_entries: 0,
            event: Event::Frame(Sample {
                rate: (60, 1),
                skipped: 3,
                peak_copy_us: 41000,
                ..Default::default()
            }),
        };
        let path = dir.join(format!("flight-{}.jsonl", ms / 60_000 % SLOTS));
        Files::default().append(&dir, &entry).unwrap();
        // Pin the modification time in case the first write crossed a minute.
        std::fs::File::options()
            .write(true)
            .open(&path)
            .unwrap()
            .set_modified(UNIX_EPOCH + std::time::Duration::from_millis(ms))
            .unwrap();
        Files::default().append(&dir, &entry).unwrap();
        let s = std::fs::read_to_string(path).unwrap();
        assert_eq!(s.lines().count(), 2);
        let v: serde_json::Value = serde_json::from_str(s.lines().last().unwrap()).unwrap();
        assert_eq!(v["event"], "frame");
        assert_eq!(v["peak_copy_us"], 41000);
        assert_eq!(v["skipped"], 3);
        std::fs::remove_dir_all(dir).unwrap();
    }

    #[test]
    fn bounded_log_does_not_record_operator_text() {
        let dir = std::env::temp_dir().join(format!("mp-flight-{}", std::process::id()));
        std::fs::create_dir(&dir).unwrap();
        let c = pb::LiveCommand {
            cmd: Some(Cmd::StageMessage(pb::StageMessage {
                text: Some("not for the log".into()),
                ..Default::default()
            })),
            ..Default::default()
        };
        let mut files = Files::default();
        for i in 0..=SLOTS {
            let entry = Entry {
                ms: i * 60_000,
                frame: i,
                source: None,
                slide: None,
                lost_entries: 0,
                event: Event::Live {
                    command: command(&c),
                    accepted: true,
                },
            };
            files.append(&dir, &entry).unwrap();
        }
        drop(files);
        assert_eq!(dir.read_dir().unwrap().count() as u64, SLOTS);
        let last = std::fs::read_to_string(dir.join("flight-0.jsonl")).unwrap();
        let v: serde_json::Value = serde_json::from_str(&last).unwrap();
        assert_eq!(v["command"], "message");
        assert_eq!(v["frame"], SLOTS);
        assert!(!last.contains("not for the log"));
        std::fs::remove_dir_all(dir).unwrap();
    }
}
