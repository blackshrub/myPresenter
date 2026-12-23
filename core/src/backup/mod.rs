//! Durable handoff between the store writer, the per-user sync process and the
//! installed operator. Only non-sensitive progress is published over the Web API.
mod bundle;
mod cloud;
mod packing;
#[cfg(test)]
mod tests;
mod transfer;
#[cfg(windows)]
mod tray;
#[cfg(target_os = "macos")]
pub mod macos;
use crate::settings::Settings;
use api::pb::BackupProgress;
pub use bundle::install;
use engine::store::{Result, SqliteStore};
use serde::{Deserialize, Serialize};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};
use std::{
    fs,
    io::{Read, Write},
    path::{Path, PathBuf},
    thread,
    time::{Duration, Instant, SystemTime, UNIX_EPOCH},
};
#[cfg(windows)]
pub use tray::stop_tray;

#[cfg(any(windows, target_os = "macos"))]
fn menu_labels(base: &Path) -> (PathBuf, bool, [&'static str; 3]) {
    let id =
        read_json(&base.join("settings.json")).is_ok_and(|v| v["operator"]["language"] == "id");
    let path = base.join("sync/paused");
    let pause = path.exists();
    let labels = if id {
        [
            "Buka myPresenter",
            if pause {
                "Lanjutkan sinkronisasi"
            } else {
                "Jeda sinkronisasi"
            },
            "Tutup sinkronisasi",
        ]
    } else {
        [
            "Open myPresenter",
            if pause { "Resume sync" } else { "Pause sync" },
            "Exit sync",
        ]
    };
    (path, pause, labels)
}

fn id() -> String {
    api::new_token().replace('-', "")
}
fn now() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_secs()
}
pub(crate) fn today() -> String {
    let n = now();
    let offset = crate::wall::offset_minutes_at(n * 1000).unwrap_or_default();
    let stamp = engine::store::backup::stamp(n.saturating_add_signed(offset as i64 * 60));
    format!("{}-{}-{}", &stamp[..4], &stamp[4..6], &stamp[6..8])
}
fn read_json(p: &Path) -> Result<Value> {
    Ok(serde_json::from_slice(&fs::read(p)?)?)
}
pub(crate) fn atomic(p: &Path, data: &[u8]) -> Result<()> {
    atomic_with(p, |file| Ok(file.write_all(data)?))
}
fn atomic_with(p: &Path, write: impl FnOnce(&mut fs::File) -> Result<()>) -> Result<()> {
    let tmp = p.with_file_name(format!(
        ".{}.partial",
        p.file_name().unwrap().to_string_lossy()
    ));
    let result = (|| {
        let mut file = fs::File::create(&tmp)?;
        write(&mut file)?;
        file.sync_all()?;
        drop(file);
        fs::rename(&tmp, p)?;
        Ok(())
    })();
    if result.is_err() {
        let _ = fs::remove_file(tmp);
    }
    result
}
fn write_json(path: &Path, v: &(impl Serialize + ?Sized)) -> Result<()> {
    atomic(path, &serde_json::to_vec(v)?)
}
fn flag(path: &Path, on: bool) {
    if on {
        let _ = fs::write(path, []);
    } else {
        let _ = fs::remove_file(path);
    }
}

pub struct Publisher {
    dir: PathBuf,
    last: Option<Instant>,
    pub dirty: bool,
}
impl Publisher {
    pub fn new(dir: PathBuf) -> Self {
        let _ = fs::create_dir_all(&dir);
        flag(&dir.join("live"), false);
        Self {
            dir,
            last: None,
            dirty: true,
        }
    }
    pub fn live(&self, live: Option<String>) {
        if let Some(id) = live {
            let _ = atomic(&self.dir.join("live"), id.as_bytes());
        } else {
            flag(&self.dir.join("live"), false);
        }
    }
    pub fn publish(&mut self, db: &SqliteStore, closing: bool) {
        if closing {
            self.live(None);
        }
        let request = self.dir.join("refresh");
        if !request.exists()
            && (!self.dirty
                || !closing
                    && self
                        .last
                        .is_some_and(|t| t.elapsed() < Duration::from_secs(10)))
        {
            return;
        }
        let tmp = self.dir.join("snapshot.tmp");
        let _ = fs::remove_file(&tmp);
        self.last = Some(Instant::now());
        match db
            .backup_to(&tmp)
            .and_then(|()| Ok(fs::rename(&tmp, self.dir.join("snapshot.db"))?))
        {
            Ok(()) => {
                self.dirty = false;
                flag(&request, false);
                flag(&self.dir.join("failed"), false);
            }
            Err(e) => {
                flag(&self.dir.join("failed"), true);
                eprintln!("Backup snapshot: {e}");
            }
        }
    }
}

fn heartbeat(dir: &Path) {
    // On NTFS, truncating an already empty file can leave its modification
    // time unchanged. The operator and the Web API both check that timestamp.
    let _ = fs::write(dir.join("heartbeat"), b"1");
}

pub fn progress(dir: &Path) -> Option<BackupProgress> {
    let mut p: BackupProgress =
        serde_json::from_slice(&fs::read(dir.join("progress.json")).ok()?).ok()?;
    if modified(&dir.join("heartbeat"))
        .and_then(|t| t.elapsed().ok())
        .is_none_or(|d| d.as_secs() >= 30)
    {
        p.state = "stopped".into();
        p.speed = 0;
    }
    Some(p)
}

// A newer library takes priority over a long routine media upload. Already
// confirmed blocks can be reused when the next service manifest is staged.
fn revision(dir: &Path) -> [Option<SystemTime>; 3] {
    [
        dir.join("snapshot.db"),
        dir.join("selected"),
        dir.with_file_name("settings.json"),
    ]
    .map(|p| modified(&p))
}

struct Job {
    dir: PathBuf,
    report: BackupProgress,
    start: Instant,
    transferred: u64,
    update: Instant,
    automatic: bool,
    revision: [Option<SystemTime>; 3],
}
impl Job {
    fn new(dir: &Path, mode: &str, automatic: bool) -> Self {
        let previous = progress(dir).unwrap_or_default();
        Self {
            dir: dir.to_owned(),
            report: BackupProgress {
                mode: mode.into(),
                saved: previous.saved,
                data_saved: previous.data_saved,
                expires: previous.expires,
                rundown: previous.rundown,
                ..Default::default()
            },
            automatic,
            revision: revision(dir),
            start: Instant::now(),
            transferred: 0,
            update: Instant::now(),
        }
    }
    fn phase(&mut self, state: &str) {
        self.report.state = state.into();
        self.report.speed = 0;
        let _ = write_json(&self.dir.join("progress.json"), &self.report);
    }
    fn start(&mut self, state: &str, total: u64) {
        self.report.done = 0;
        self.report.total = total;
        self.transferred = 0;
        self.start = Instant::now();
        self.update = self.start;
        self.phase(state);
    }
    fn advance(&mut self, bytes: usize) -> Result<()> {
        self.confirm(bytes as u64, bytes)
    }
    fn confirm(&mut self, original: u64, sent: usize) -> Result<()> {
        self.report.done += original;
        self.transferred += sent as u64;
        if self.update.elapsed() >= Duration::from_millis(250)
            || sent == 0 && self.report.done == original && original > 0
            || self.report.done == self.report.total
        {
            self.report.speed =
                (self.transferred as f64 / self.start.elapsed().as_secs_f64().max(0.001)) as u64;
            self.update = Instant::now();
            write_json(&self.dir.join("progress.json"), &self.report)?;
        }
        Ok(())
    }
    // Retry the individual request, never the entire library. Keep the last
    // confirmed byte count visible and respond to pause, Live and cancellation.
    fn network<T>(&self, mut operation: impl FnMut() -> Result<T>) -> Result<T> {
        let start = Instant::now();
        let mut delay = 1;
        let mut errors = 0;
        loop {
            self.check()?;
            match operation() {
                Ok(result) => {
                    if errors > 0 {
                        let mut p = self.report.clone();
                        p.speed = 0;
                        write_json(&self.dir.join("progress.json"), &p)?;
                    }
                    return Ok(result);
                }
                Err(e) => {
                    self.check()?;
                    let retry = if let Some(http) = e.downcast_ref::<ureq::Error>() {
                        matches!(
                            http,
                            ureq::Error::StatusCode(408 | 425 | 429 | 500 | 502 | 503 | 504)
                                | ureq::Error::Timeout(_)
                                | ureq::Error::HostNotFound
                                | ureq::Error::ConnectionFailed
                                | ureq::Error::Io(_)
                                | ureq::Error::BodyStalled
                                | ureq::Error::Protocol(_)
                        )
                    } else if let Some(io) = e.downcast_ref::<std::io::Error>() {
                        io.kind() != std::io::ErrorKind::InvalidData || errors < 2
                    } else {
                        e.downcast_ref::<serde_json::Error>()
                            .is_some_and(|e| e.is_eof())
                    };
                    if !retry {
                        return Err(e);
                    }
                    if start.elapsed().as_secs() >= if self.automatic { 12 } else { 900 } {
                        return Err("disconnected".into());
                    }
                }
            }
            if errors == 0 {
                let mut p = self.report.clone();
                p.state = "retrying".into();
                p.speed = 0;
                write_json(&self.dir.join("progress.json"), &p)?;
            }
            errors += 1;
            for _ in 0..delay * 10 {
                self.check()?;
                thread::sleep(Duration::from_millis(100));
            }
            delay = (delay * 2).min(30);
        }
    }
    fn check(&self) -> Result<()> {
        if self.dir.join("cancel").exists()
            || self.automatic && self.dir.join("command.json").exists()
        {
            return Err("cancelled".into());
        }
        if self.automatic && self.report.mode == "event" && revision(&self.dir) != self.revision {
            return Err("changed".into());
        }
        if self.dir.join("paused").exists() {
            return Err("paused".into());
        }
        if self.report.mode != "data"
            && (self.dir.join("live").exists()
                || matches!(self.report.mode.as_str(), "event" | "move")
                    && self.dir.join("broadcast").exists())
        {
            return Err("broadcast".into());
        }
        Ok(())
    }
}

fn broadcasting(base: &Path) -> bool {
    let Ok(data) = fs::read(base.join("settings.json")) else {
        return false;
    };
    let Ok(settings) = serde_json::from_slice::<Settings>(&data) else {
        return true;
    };
    let cfg = crate::studio::Config::new(&settings);
    if let Some((host, port)) = cfg.obs {
        let Ok(mut obs) =
            crate::studio::ObsClient::connect(&host, port, cfg.obs_password.as_deref())
        else {
            return true;
        };
        for method in ["GetStreamStatus", "GetRecordStatus"] {
            if !matches!(obs.read(method,Value::Null),Ok(v) if v["outputActive"]==false) {
                return true;
            }
        }
    }
    if let Some(url) = cfg.vmix {
        let Ok(xml) = crate::studio::vmix_get(&url) else {
            return true;
        };
        return vmix_busy(&xml);
    }
    false
}
fn vmix_busy(xml: &str) -> bool {
    let Ok(doc) = roxmltree::Document::parse(xml) else {
        return true;
    };
    ["streaming", "recording"].iter().any(|name| {
        !doc.root_element()
            .children()
            .find(|n| n.has_tag_name(*name))
            .and_then(|e| e.text())
            .is_some_and(|s| s.trim().eq_ignore_ascii_case("false"))
    })
}

fn selected(dir: &Path) -> String {
    fs::read_to_string(dir.join("live"))
        .ok()
        .filter(|s| !s.is_empty())
        .or_else(|| fs::read_to_string(dir.join("selected")).ok())
        .unwrap_or_default()
}

fn task(
    base: &Path,
    machine: &str,
    job: &mut Job,
    cmd: &Value,
    cache: &mut bundle::Cache,
) -> Result<()> {
    let mode = job.report.mode.clone();
    let dir = job.dir.clone();
    let arg = cmd["value"].as_str().unwrap_or("");
    let setup = read_json(&base.join("settings.json"))?["first_run"] == true;
    job.phase("preparing");
    job.check()?;
    if cmd["receive"] == true {
        if !setup || dir.join("review").exists() {
            return Err("fresh".into());
        }
        match mode.as_str() {
            "local" => transfer::read_folder(arg, job)?,
            "lan" => transfer::connect(arg, job)?,
            "event" | "move" | "data" => {
                cloud::Cloud::new(base, machine)?.restore(base, job, &mode, arg)?
            }
            _ => return Err("Unknown transfer".into()),
        }
        // The supervisor applies this only after a clean exit and before opening SQLite.
        atomic(&dir.join("install"), b"verified")?;
        job.phase("ready");
        return Ok(());
    }
    if setup || dir.join("install").exists() {
        return Err("fresh".into());
    }
    let access = read_json(&base.join("settings.access.json"))?;
    atomic(
        &dir.join("booth"),
        access["access_id"].as_str().ok_or("No booth")?.as_bytes(),
    )?;
    let resuming = mode == "move" && cmd["resuming"] == true && dir.join("snapshot.db").is_file();
    if !job.automatic && !resuming {
        flag(&dir.join("refresh"), true);
        for _ in 0..150 {
            if !dir.join("refresh").exists() {
                break;
            }
            job.check()?;
            thread::sleep(Duration::from_millis(100));
        }
        if dir.join("refresh").exists() {
            return Err("snapshot".into());
        }
    }
    if dir.join("failed").exists() {
        return Err("snapshot".into());
    }
    if mode == "move" {
        // No recovery code in the restart marker. A published snapshot is
        // sufficient even if the operator has since closed the application.
        write_json(
            &dir.join("resume.json"),
            &json!({"mode":"move","resuming":true}),
        )?;
    }
    let cloud = if mode == "lan" || mode == "local" {
        None
    } else {
        let cloud = cloud::Cloud::new(base, machine)?;
        let status = cloud.status(job)?;
        Some((cloud, status))
    };
    let active = selected(&dir);
    // An older gateway only knows the gzip manifest. Negotiate before staging
    // either slot, so both can reuse the exact same library blocks.
    let format = cloud.as_ref().map_or(bundle::Format::Zstd, |(_, status)| {
        bundle::Format::for_gateway(status)
    });
    if job.automatic || mode == "data" {
        let (cloud, status) = cloud.as_ref().unwrap();
        let data = bundle::Package::build(base, "data", &active, format, cache, || job.check())?;
        job.report.rundown = data.manifest.label.clone();
        cloud.upload(&data, job, status)?;
        job.report.mode = "event".into();
        job.report.done = 0;
        job.report.total = 0;
        job.check()?;
    }
    let mode = job.report.mode.clone();
    if mode == "move" && job.report.expires > now() {
        if resuming {
            job.phase("complete");
            return Ok(());
        }
        return Err("exists".into());
    }
    job.phase("preparing");
    let pack = bundle::Package::build(base, &mode, &active, format, cache, || job.check())?;
    job.report.rundown = pack.manifest.label.clone();
    if !pack.missing.is_empty() {
        write_json(
            &dir.join("missing.json"),
            &pack.missing[..pack.missing.len().min(5)],
        )?;
        return Err("missing".into());
    }
    match mode.as_str() {
        "local" => transfer::write_folder(&pack, arg, job)?,
        "lan" => transfer::serve(&pack, job)?,
        "event" | "move" => {
            let (cloud, status) = cloud.ok_or("unconfigured")?;
            cloud.upload(&pack, job, &status)?;
        }
        _ => return Err("Unknown transfer".into()),
    }
    job.phase(if matches!(mode.as_str(), "event" | "data") {
        "synced"
    } else {
        "complete"
    });
    Ok(())
}

fn modified(p: &Path) -> Option<SystemTime> {
    fs::metadata(p).ok()?.modified().ok()
}
fn worker(base: &Path, dir: &Path, machine: &str) {
    let mut cache = bundle::Cache::new();
    let cmd = dir.join("command.json");
    let mut last = None;
    let mut wake = Instant::now();
    let mut retry = false;
    let mut resume_after = Instant::now();
    loop {
        thread::sleep(Duration::from_millis(500));
        if dir.join("install").exists()
            || dir.join("review").exists()
                && read_json(&base.join("settings.json"))
                    .ok()
                    .is_some_and(|s| s["first_run"] == true)
        {
            continue;
        }
        if dir.join("review").exists() {
            flag(&dir.join("review"), false);
        }
        let resume = dir.join("resume.json");
        if resume.exists() && (cmd.exists() || dir.join("cancel").exists()) {
            flag(&resume, false);
            if !cmd.exists() {
                Job::new(dir, "move", false).phase("cancelled");
            }
        } else if resume.exists()
            && !dir.join("broadcast").exists()
            && !dir.join("live").exists()
            && !dir.join("paused").exists()
        {
            if Instant::now() < resume_after {
                continue;
            }
            // Keep the marker until the job finishes, including across a crash.
            if let Ok(v) = read_json(&resume) {
                let _ = write_json(&cmd, &v);
            }
        }
        let manual = cmd.exists();
        let stamps = [
            dir.join("snapshot.db"),
            dir.join("failed"),
            base.join("settings.access.json"),
            base.join("settings.json"),
            dir.join("selected"),
            dir.join("paused"),
            dir.join("live"),
            dir.join("broadcast"),
            base.join("imports/media-collections.json"),
        ]
        .map(|p| modified(&p));
        if !manual && (last == Some(stamps) && wake > Instant::now() || stamps[0].is_none()) {
            continue;
        }
        if !manual && last == Some(stamps) && dir.join("paused").exists() {
            wake = Instant::now() + Duration::from_secs(10);
            continue;
        }
        let value = if manual {
            let Ok(v) = read_json(&cmd) else {
                continue;
            };
            flag(&cmd, false);
            v
        } else {
            if read_json(&base.join("settings.json")).is_ok_and(|s| s["first_run"] == true) {
                last = Some(stamps);
                wake = Instant::now() + Duration::from_secs(10);
                continue;
            }
            json!({"mode":"data"})
        };
        last = Some(stamps);
        flag(&dir.join("cancel"), false);
        let mut job = Job::new(dir, value["mode"].as_str().unwrap_or_default(), !manual);
        let moving = manual && value["mode"] == "move" && value["receive"] != true;
        if moving && !resume.exists() && write_json(&resume, &value).is_err() {
            job.phase("error");
            continue;
        }
        if manual {
            flag(&dir.join("result.json"), false);
        }
        let result = task(base, machine, &mut job, &value, &mut cache);
        let mut wait = 120;
        if let Err(e) = result {
            let message = e.to_string();
            let state = match message.as_str() {
                "diskFull" => "diskFull",
                _ if e
                    .downcast_ref::<std::io::Error>()
                    .is_some_and(|io| io.kind() == std::io::ErrorKind::StorageFull) =>
                {
                    "diskFull"
                }
                "disconnected" if moving => {
                    resume_after = Instant::now() + Duration::from_secs(30);
                    "retrying"
                }
                "disconnected" => "error",
                _ if matches!(
                    e.downcast_ref::<ureq::Error>(),
                    Some(ureq::Error::StatusCode(507))
                ) =>
                {
                    "cloudFull"
                }
                "broadcast" | "paused" | "cancelled" | "unconfigured" | "missing" | "occupied"
                | "exists" | "folder" | "network" | "pair" | "expired" | "snapshot" | "fresh" => {
                    message.as_str()
                }
                _ if dir.join("live").exists()
                    || matches!(job.report.mode.as_str(), "event" | "move")
                        && dir.join("broadcast").exists() =>
                {
                    "broadcast"
                }
                _ if dir.join("paused").exists() => "paused",
                _ if dir.join("cancel").exists() => "cancelled",
                _ if message.contains("401") => "wrongCode",
                _ if message.contains("403") => "denied",
                _ if message.contains("404") => "unavailable",
                _ if message.contains("409") => "changed",
                _ => "error",
            };
            if job.automatic && message == "changed" {
                job.start("preparing", 0);
            } else {
                job.phase(state);
            }
            if !manual {
                wait = if retry { 60 } else { 15 };
                retry = true;
            }
        } else {
            retry = false;
        }
        wake = Instant::now() + Duration::from_secs(wait);
        if moving
            && !matches!(
                job.report.state.as_str(),
                "broadcast" | "paused" | "retrying"
            )
        {
            flag(&resume, false);
        }
        if manual && value["receive"] != true && value["mode"] != "data" {
            let _ = write_json(&dir.join("result.json"), &job.report);
        }
    }
}

pub fn run(base: PathBuf) -> Result<()> {
    let dir = base.join("sync");
    fs::create_dir_all(&dir)?;
    let path = dir.join("machine");
    if !path.exists() {
        atomic(&path, id().as_bytes())?;
    }
    let machine = fs::read_to_string(path)?;
    // A crash can leave a pending command. Recheck live conditions before starting it.
    heartbeat(&dir);
    flag(&dir.join("pair"), false);
    if let Some(p) = progress(&dir)
        && matches!(
            p.state.as_str(),
            "preparing"
                | "retrying"
                | "uploading"
                | "sending"
                | "copying"
                | "downloading"
                | "pairing"
                | "verifying"
        )
    {
        Job::new(&dir, &p.mode, false).phase("error");
    }
    let probe = dir.clone();
    let home = base.clone();
    flag(&probe.join("broadcast"), broadcasting(&home));
    thread::spawn(move || {
        loop {
            #[cfg(target_os = "macos")]
            if probe.join("quit").exists() {
                macos::quit();
            }
            heartbeat(&probe);
            let flag_path = probe.join("broadcast");
            let blocked = broadcasting(&home);
            if blocked != flag_path.exists() {
                flag(&flag_path, blocked);
            }
            thread::sleep(Duration::from_secs(3));
        }
    });
    #[cfg(windows)]
    thread::spawn(move || crate::system::background_io(|| worker(&base, &dir, &machine)));
    #[cfg(windows)]
    tray::run();
    #[cfg(target_os = "macos")]
    {
        thread::spawn(move || {
            // SAFETY: set the calling worker's QoS, never that of the renderer.
            unsafe { libc::pthread_set_qos_class_self_np(libc::qos_class_t::QOS_CLASS_BACKGROUND, 0); }
            worker(&base, &dir, &machine)
        });
        macos::menu();
    }
    #[cfg(not(any(windows, target_os = "macos")))]
    worker(&base, &dir, &machine);
    Ok(())
}
