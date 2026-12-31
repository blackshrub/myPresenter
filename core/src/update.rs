//! Updates of an installed copy through Velopack (docs/install/README.md). A helper thread checks
//! and downloads in the background on any day; nothing applies by itself: the operator chooses
//! "Restart to update" (the window asks first while something is on air). When to update is the
//! operator's decision, not the program's (owner, 2026-12-11): no day or on-air rule here.
//! Where from: the church's feed built into the program (no token, the same for every install), or
//! a folder set in settings.json as the offline fallback.

use crate::settings;
use std::sync::mpsc::{Receiver, RecvTimeoutError, Sender};
use std::sync::{Arc, Mutex};
use std::time::Duration;
use velopack::sources::{AutoSource, HttpSource, UpdateSource};
use velopack::{UpdateCheck, UpdateManager, UpdateOptions, VelopackAsset};

mod reuse;
mod signed;

// Do not let a stalled public feed keep the launch check pending indefinitely.
// Full installers need more time than the small index and detached signature.
const METADATA_TIMEOUT_MS: u64 = 15_000;
const PACKAGE_TIMEOUT_MS: u64 = 600_000;

const DEVELOPMENT: &str = "development build without an installed updater";

/// Stable builds receive the public HTTPS URL. Only internal testers receive the
/// church feed path. Never embed either the internal path or its demo in public builds.
pub fn feed() -> Option<String> {
    let v = option_env!("MYPRESENTER_UPDATE_FEED")?
        .trim()
        .trim_matches('/');
    match v {
        "" => None,
        v if v.starts_with("https://") => Some(format!("{v}/")),
        v => Some(format!("https://mypresenter.app/updates/{v}/")),
    }
}

pub fn test_library_feed() -> Option<String> {
    feed().filter(|url| internal_feed(url))
}

fn internal_feed(url: &str) -> bool {
    url.strip_prefix("https://mypresenter.app/updates/")
        .and_then(|s| s.strip_suffix('/'))
        .is_some_and(|s| !s.is_empty() && s != "." && s != ".." && !s.contains(['/', '?', '#']))
}

fn now_secs() -> u64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0, |d| d.as_secs())
}

#[derive(Default)]
struct State {
    version: String,
    ready: Option<VelopackAsset>,
    checked_ms: i64,
    error: String,
    checking: bool,
    transfer: Option<Receiver<i16>>,
    percent: Option<u32>,
}

/// The update thread's handle.
pub struct Updates {
    state: Arc<Mutex<State>>,
    settings: Arc<Mutex<settings::Update>>,
    wake: Sender<()>,
}

impl Updates {
    /// Check immediately on the worker, then every 10 minutes and on configuration changes.
    pub fn start(settings: settings::Update) -> Updates {
        Self::start_with(settings, installed_version(), check_and_download)
    }

    fn start_with(
        settings: settings::Update,
        version: Option<String>,
        check: impl Fn(&settings::Update, Sender<i16>) -> Result<Option<VelopackAsset>, String> + Send + 'static,
    ) -> Updates {
        let state = Arc::new(Mutex::new(State {
            error: match version {
                None => DEVELOPMENT.into(),
                Some(_) => String::new(),
            },
            checking: version.is_some(),
            version: version.clone().unwrap_or_default(),
            ..Default::default()
        }));
        let settings = Arc::new(Mutex::new(settings));
        let (wake, woken) = std::sync::mpsc::channel::<()>();
        let (s, st) = (settings.clone(), state.clone());
        let updates = Updates {
            state,
            settings,
            wake,
        };
        if version.is_none() {
            return updates; // test and development runs: no thread, no network
        }
        std::thread::Builder::new()
            .name("updates".into())
            .spawn(move || {
                crate::system::awaited_thread();
                let mut wait = Duration::ZERO;
                let mut retry = false;
                loop {
                    match woken.recv_timeout(wait) {
                        Ok(()) => retry = false, // explicit check or new settings
                        Err(RecvTimeoutError::Timeout) => {}
                        Err(RecvTimeoutError::Disconnected) => return,
                    }
                    // Coalesce queued changes and use the latest configuration.
                    while woken.try_recv().is_ok() {}
                    let cfg = s.lock().expect("update settings").clone();
                    let (progress, transfer) = std::sync::mpsc::channel();
                    {
                        let mut state = st.lock().expect("update state");
                        state.checking = true;
                        state.transfer = Some(transfer);
                        state.percent = None;
                        state.error.clear();
                    }
                    let result = check(&cfg, progress);
                    let current = s.lock().expect("update settings");
                    if *current != cfg {
                        continue;
                    }
                    let mut st = st.lock().expect("update state");
                    st.transfer = None;
                    st.percent = None;
                    // A network or installer lock may not be ready yet at sign-in.
                    // Retry once, with the same verification, without blocking the UI.
                    if !retry && let Err(e) = &result {
                        eprintln!("update check: {e}, retrying once");
                        retry = true;
                        wait = Duration::from_secs(5);
                        continue;
                    }
                    retry = false;
                    wait = Duration::from_secs(600);
                    st.checking = false;
                    st.checked_ms = (now_secs() * 1000) as i64;
                    match result {
                        Ok(ready) => {
                            st.error.clear();
                            // The check also looks for a usable download on disk.
                            st.ready = ready;
                        }
                        Err(e) => {
                            eprintln!("update check: {e}");
                            st.error = e;
                        }
                    }
                }
            })
            .expect("updates thread");
        updates
    }

    pub fn set_settings(&self, s: settings::Update) {
        let mut cur = self.settings.lock().expect("update settings");
        if *cur != s {
            *cur = s;
            let mut state = self.state.lock().expect("update state");
            state.ready = None;
            state.transfer = None;
            state.percent = None;
            if !state.version.is_empty() {
                state.checked_ms = 0;
                state.error.clear();
                state.checking = true;
            }
            let _ = self.wake.send(());
        }
    }

    /// The operator's "Check for updates": now, on any day.
    pub fn check_now(&self) -> Result<(), String> {
        let mut st = self.state.lock().expect("update state");
        if st.version.is_empty() {
            return Err(st.error.clone()); // a development build: no update thread
        }
        if st.checking {
            return Ok(()); // Share the automatic check already in flight.
        }
        st.checking = true; // GetSetup shows it at once; the thread clears it
        let _ = self.wake.send(());
        Ok(())
    }

    /// Only packaged copies can offer updates.
    pub fn installed(&self) -> bool {
        !self.state.lock().expect("update state").version.is_empty()
    }

    /// For GetSetup.
    pub fn to_pb(&self) -> api::pb::UpdateState {
        let st = self.state.lock().expect("update state");
        api::pb::UpdateState {
            version: st.version.clone(),
            ready: st
                .ready
                .as_ref()
                .map(|a| a.Version.clone())
                .unwrap_or_default(),
            checked_ms: st.checked_ms,
            error: st.error.clone(),
            checking: st.checking,
        }
    }

    /// Velopack reports 5% steps. Only the latest step matters to a frame.
    /// Never signal a ready package until signature and checksum verification finish.
    pub fn telemetry(&self, frame: &mut api::pb::Telemetry) {
        let mut st = self.state.lock().expect("update state");
        if let Some(step) = st.transfer.as_ref().and_then(|rx| rx.try_iter().last()) {
            st.percent = Some(step.clamp(0, 100) as u32);
        }
        frame.update_checking = (!st.version.is_empty()).then_some(st.checking);
        frame.update_download_percent = st.percent;
        frame.update_ready = st.ready.as_ref().map(|a| a.Version.clone()).unwrap_or_default();
    }

    /// The operator can restart on any day, including during Live. Do not
    /// extend a confirmation to another cue or a different download.
    pub fn may_apply(&self, request: &api::pb::ApplyUpdate, live: Option<u64>) -> Result<VelopackAsset, api::pb::Error> {
        use api::{library::error, pb::ErrorCode};
        if request.confirmed_position != live || live.is_some() && request.version.is_empty() {
            return Err(error(ErrorCode::StaleRevision, "Check Live and confirm the restart again."));
        }
        let ready = self.state.lock().expect("update state").ready.clone()
            .ok_or_else(|| error(ErrorCode::Rejected, "no update is downloaded"))?;
        if !request.version.is_empty() && request.version != ready.Version {
            return Err(error(ErrorCode::StaleRevision, "Check the new version before restarting."));
        }
        Ok(ready)
    }

    /// The Windows supervisor handles launch failure. On Mac, reopen the
    /// unchanged app if we could not safely hand off to UpdateMac.
    pub fn restart_current(&self) {
        #[cfg(target_os = "macos")]
        if let Ok(app) = velopack::locator::auto_locate_app_manifest(
            velopack::locator::LocationContext::FromCurrentExe,
        ) {
            let _ = std::process::Command::new("/usr/bin/open")
                .arg("-n")
                .arg(app.get_root_dir())
                .spawn();
        }
    }

    /// Hand over only after persistence and backup. UpdateMac waits for this
    /// core to exit. The Mac window exits on the accepted ApplyUpdate reply.
    pub fn apply(&self, asset: &VelopackAsset) -> String {
        let cfg = self.settings.lock().expect("update settings").clone();
        hand_over(&cfg, asset)
    }
}

/// Gives a downloaded version to the updater and ends this process, which the updater waits for.
/// Returns only when that failed, with the reason.
fn hand_over(cfg: &settings::Update, asset: &VelopackAsset) -> String {
    if signed::ENABLED
        && let Err(e) = signed::verify_cached(cfg, asset)
    {
        return e;
    }
    #[cfg(target_os = "macos")]
    if let Err(e) = crate::backup::macos::stop() {
        return e.to_string();
    }
    #[cfg(windows)]
    if std::env::var_os("MP_BOOTH_SYNC").is_some() {
        crate::backup::stop_tray();
    }
    match manager(cfg, METADATA_TIMEOUT_MS) {
        // Flutter retains the branded progress view. The updater runs
        // silently and opens the app after a successful swap or rollback.
        Ok(m) => {
            match m.wait_exit_then_apply_updates(asset, true, true, Vec::<String>::new()) {
                Ok(()) => {
                    crate::hold::end();
                    std::process::exit(0)
                }
                Err(e) => e.to_string(),
            }
        }
        Err(e) => e,
    }
}

/// `--fetch-update` and `--apply-update`: the operator window runs these when the engine keeps stopping,
/// because an engine that ends after a second never finishes a download (#23). No renderer, outputs,
/// sound or library, so what stops the engine cannot stop this. `say` gets "percent N", then
/// "ready VERSION" or "none".
pub fn fetch(cfg: &settings::Update, say: impl Fn(&str) + Send + 'static) -> Result<(), String> {
    if installed_version().is_none() {
        return Err(DEVELOPMENT.into());
    }
    fetch_with(cfg, say, Duration::from_secs(5), check_and_download)
}

fn fetch_with(
    cfg: &settings::Update,
    say: impl Fn(&str) + Send + 'static,
    pause: Duration,
    check: impl Fn(&settings::Update, Sender<i16>) -> Result<Option<VelopackAsset>, String>,
) -> Result<(), String> {
    let say = Arc::new(Mutex::new(say));
    let mut tries = 0;
    loop {
        let (progress, transfer) = std::sync::mpsc::channel::<i16>();
        let told = say.clone();
        let teller = std::thread::spawn(move || {
            crate::system::awaited_thread();
            let mut last = -1;
            for percent in transfer {
                if percent != last {
                    last = percent;
                    told.lock().expect("update output")(&format!("percent {percent}"));
                }
            }
        });
        let found = check(cfg, progress);
        let _ = teller.join(); // the sender went with the check
        match found {
            Ok(asset) => {
                let line = asset.map_or("none".into(), |a| format!("ready {}", a.Version));
                say.lock().expect("update output")(&line);
                return Ok(());
            }
            // The engine that starts and stops beside this process may hold the same file for a moment.
            Err(e) if tries < 3 => {
                eprintln!("update check: {e}, trying again");
                tries += 1;
                std::thread::sleep(pause);
            }
            Err(e) => return Err(e),
        }
    }
}

/// Installs the version that [`fetch`] named. Does not return when the updater took it over.
pub fn apply_fetched(cfg: &settings::Update, version: &str) -> String {
    let pending = match manager(cfg, METADATA_TIMEOUT_MS) {
        Ok(m) => m.get_update_pending_restart(),
        Err(e) => return e,
    };
    match pending {
        Some(asset) if asset.Version == version => hand_over(cfg, &asset),
        _ => format!("version {version} is not downloaded"),
    }
}

/// The installed Windows or macOS package version.
fn installed_version() -> Option<String> {
    UpdateManager::new(AutoSource::new("."), None, None)
        .ok()
        .map(|m| m.get_current_version_as_string())
}

fn source(s: &settings::Update, timeout_ms: u64) -> Result<Box<dyn UpdateSource>, String> {
    Ok(match s.source.trim() {
        "" => {
            let url = feed().ok_or(
                "this copy was built without the update feed; set a folder in settings.json (update.source)",
            )?;
            let options = velopack::HttpOptions {
                TimeoutMilliseconds: timeout_ms,
                ..Default::default()
            };
            Box::new(reuse::Reuse {
                full: HttpSource::new_with_options(&url, options),
                url,
                timeout: Duration::from_millis(timeout_ms),
            })
        }
        folder_or_web => Box::new(AutoSource::new(folder_or_web)),
    })
}

fn manager(s: &settings::Update, timeout_ms: u64) -> Result<UpdateManager, String> {
    let options = UpdateOptions {
        ExplicitChannel: if signed::ENABLED {
            Some(signed::channel(s)?)
        } else {
            (!s.channel.is_empty()).then(|| s.channel.clone())
        },
        ..Default::default() // no downgrades: an older version may not read a newer library
    };
    UpdateManager::new_boxed(source(s, timeout_ms)?, Some(options), None).map_err(|e| match e {
        velopack::Error::NotInstalled(_) => DEVELOPMENT.into(),
        e => e.to_string(),
    })
}

/// The newer version, downloaded; None when this one is the newest.
fn check_and_download(s: &settings::Update, progress: Sender<i16>) -> Result<Option<VelopackAsset>, String> {
    let m = manager(s, METADATA_TIMEOUT_MS)?;
    if let Some(pending) = m.get_update_pending_restart()
        && (!signed::ENABLED || signed::verify_cached(s, &pending).is_ok())
    {
        return Ok(Some(pending));
    }
    match m.check_for_updates().map_err(|e| e.to_string())? {
        UpdateCheck::UpdateAvailable(mut info) => {
            if signed::ENABLED {
                signed::authorize(s, &mut info)?;
            }
            let _ = progress.send(0);
            manager(s, PACKAGE_TIMEOUT_MS)?
                .download_updates(&info, Some(progress))
                .map_err(|e| format!("download of {}: {e}", info.TargetFullRelease.Version))?;
            if signed::ENABLED {
                signed::verify_cached(s, &info.TargetFullRelease)?;
            }
            println!("update {} downloaded", info.TargetFullRelease.Version);
            Ok(Some(info.TargetFullRelease))
        }
        UpdateCheck::NoUpdateAvailable | UpdateCheck::RemoteIsEmpty => Ok(None),
    }
}

/// The church library copy for testers (owner, 2026-12-11) from `feed`: test-library/test-library.txt
/// names test-library-<sha256>.db, which is downloaded into `dir` and kept only when its bytes match
/// that name. The caller opens it like a backup, which refuses a file that is no library.
pub fn fetch_test_library(feed: &str, dir: &std::path::Path) -> Result<std::path::PathBuf, String> {
    use sha2::{Digest, Sha256};
    crate::help::claude::tls();
    let agent: ureq::Agent = ureq::Agent::config_builder()
        .timeout_connect(Some(Duration::from_secs(10)))
        .timeout_global(Some(Duration::from_secs(540))) // inside the API's 600 s for the request
        .http_status_as_error(true)
        .build()
        .into();
    let get = |name: &str| {
        agent
            .get(&format!("{feed}test-library/{name}"))
            .call()
            .map_err(|e| format!("{name}: {e}"))
    };
    let name = get("test-library.txt")?
        .body_mut()
        .read_to_string()
        .map_err(|e| e.to_string())?
        .trim()
        .to_owned();
    let hex = name
        .strip_prefix("test-library-")
        .and_then(|n| n.strip_suffix(".db"))
        .filter(|h| h.len() == 64 && h.bytes().all(|b| matches!(b, b'0'..=b'9' | b'a'..=b'f')))
        .ok_or(format!("the feed names {name:?}, not a test library"))?;
    std::fs::create_dir_all(dir).map_err(|e| e.to_string())?;
    let path = dir.join(&name);
    let part = dir.join("test-library.part");
    let io = |e: std::io::Error| format!("{}: {e}", part.display());
    let mut sum = Sha256::new();
    {
        let mut body = get(&name)?;
        let mut file = std::fs::File::create(&part).map_err(io)?;
        let mut reader = body.body_mut().as_reader();
        let mut buf = vec![0u8; 1 << 16];
        loop {
            let n = std::io::Read::read(&mut reader, &mut buf).map_err(io)?;
            if n == 0 {
                break;
            }
            sum.update(&buf[..n]);
            std::io::Write::write_all(&mut file, &buf[..n]).map_err(io)?;
        }
        file.sync_all().map_err(io)?;
    }
    if format!("{:x}", sum.finalize()) != hex {
        let _ = std::fs::remove_file(&part);
        return Err(format!(
            "{name} arrived with other bytes than its name says"
        ));
    }
    std::fs::rename(&part, &path).map_err(io)?;
    Ok(path)
}

#[cfg(test)]
mod tests {
    #[test]
    fn only_an_internal_feed_can_supply_the_church_library() {
        assert!(super::internal_feed("https://mypresenter.app/updates/example/"));
        for url in [
            "https://mypresenter.app/download/",
            "https://mypresenter.app/updates/",
            "https://mypresenter.app/updates/../",
            "https://example.org/updates/example/",
        ] {
            assert!(!super::internal_feed(url));
        }
    }

    #[test]
    fn development_builds_have_no_feed() {
        // the server's test builds run without MYPRESENTER_UPDATE_FEED
        if option_env!("MYPRESENTER_UPDATE_FEED").is_none() {
            assert_eq!(super::feed(), None);
        }
    }

    #[test]
    fn launch_checks_once_without_blocking_the_window() {
        use std::sync::mpsc;
        let (started, calls) = mpsc::channel();
        let (finish, wait) = mpsc::channel();
        let u = super::Updates::start_with(Default::default(), Some("1.0.0".into()), move |_, progress| {
            progress.send(0).unwrap();
            progress.send(60).unwrap();
            started.send(()).unwrap();
            wait.recv().unwrap();
            Ok(None)
        });
        assert!(u.to_pb().checking);
        calls.recv_timeout(super::Duration::from_secs(2)).unwrap();
        let mut frame = api::pb::Telemetry::default();
        u.telemetry(&mut frame);
        assert_eq!((frame.update_checking, frame.update_download_percent), (Some(true), Some(60)));
        assert!(frame.update_ready.is_empty());
        u.telemetry(&mut frame);
        assert_eq!(frame.update_download_percent, Some(60));
        u.check_now().unwrap();
        finish.send(()).unwrap();
        let deadline = std::time::Instant::now() + super::Duration::from_secs(2);
        while u.to_pb().checking && std::time::Instant::now() < deadline {
            std::thread::sleep(super::Duration::from_millis(5));
        }
        assert!(u.to_pb().checked_ms > 0 && !u.to_pb().checking && calls.try_recv().is_err());
        u.telemetry(&mut frame);
        assert_eq!((frame.update_checking, frame.update_download_percent), (Some(false), None));
        let dev = super::Updates::start_with(Default::default(), None, |_, _| panic!("development check"));
        assert!(!dev.to_pb().checking && dev.check_now().is_err());
    }

    /// #23: the window's own request, which outlives an engine that stops after a second.
    #[test]
    fn a_fetch_says_its_progress_and_survives_a_file_that_is_held() {
        use std::sync::{Arc, Mutex};
        let said = Arc::new(Mutex::new(Vec::<String>::new()));
        let run = |results: Vec<Result<Option<velopack::VelopackAsset>, String>>| {
            said.lock().unwrap().clear();
            let results = Mutex::new(results.into_iter());
            let told = said.clone();
            let end = super::fetch_with(&Default::default(), move |line| told.lock().unwrap().push(line.into()),
                std::time::Duration::ZERO, move |_, progress| {
                    for percent in [0, 40, 40, 100] { progress.send(percent).unwrap(); }
                    results.lock().unwrap().next().unwrap()
                });
            (end, said.lock().unwrap().clone())
        };
        let asset = velopack::VelopackAsset { Version: "9.9.9".into(), ..Default::default() };
        let (end, lines) = run(vec![Err("in use".into()), Ok(Some(asset))]);
        assert_eq!(end, Ok(()));
        assert_eq!(lines, ["percent 0", "percent 40", "percent 100", "percent 0", "percent 40", "percent 100", "ready 9.9.9"]);
        let (end, lines) = run(vec![Ok(None)]);
        assert_eq!((end, lines.last().map(String::as_str)), (Ok(()), Some("none")));
        let (end, _) = run((0..4).map(|_| Err("no network".into())).collect());
        assert_eq!(end, Err("no network".into()));
    }

    #[test]
    fn a_missing_download_no_longer_offers_a_restart_after_a_fresh_check() {
        let (reply, checks) = std::sync::mpsc::channel();
        let u = super::Updates::start_with(Default::default(), Some("1.0.0".into()), move |_, _| {
            Ok(checks.recv().unwrap())
        });
        let answer = |result| {
            reply.send(result).unwrap();
            let until = std::time::Instant::now() + super::Duration::from_secs(2);
            while u.to_pb().checking && std::time::Instant::now() < until {
                std::thread::sleep(super::Duration::from_millis(10));
            }
            assert!(!u.to_pb().checking);
        };
        answer(Some(velopack::VelopackAsset { Version: "1.0.1".into(), ..Default::default() }));
        assert_eq!(u.to_pb().ready, "1.0.1");
        u.check_now().unwrap();
        answer(None);
        assert!(u.to_pb().ready.is_empty());
        let mut frame = api::pb::Telemetry::default();
        u.telemetry(&mut frame);
        assert!(frame.update_ready.is_empty());
        assert!(u.may_apply(&Default::default(), None).is_err());
    }

    #[test]
    fn launch_recovers_from_a_temporary_failure_without_another_click() {
        use std::sync::atomic::{AtomicUsize, Ordering};
        let calls = AtomicUsize::new(0);
        let u = super::Updates::start_with(Default::default(), Some("1.0.0".into()), move |_, _| {
            match calls.fetch_add(1, Ordering::Relaxed) {
                0 => Err("temporarily unavailable".into()),
                1 => Ok(Some(velopack::VelopackAsset {
                    Version: "1.0.1".into(),
                    ..Default::default()
                })),
                _ => panic!("unbounded retry"),
            }
        });
        let deadline = std::time::Instant::now() + super::Duration::from_secs(8);
        while u.to_pb().checking && std::time::Instant::now() < deadline {
            std::thread::sleep(super::Duration::from_millis(20));
        }
        assert_eq!(u.to_pb().ready, "1.0.1");
        assert!(u.to_pb().error.is_empty());
    }

    // Updates run on any day and with anything on air (owner): nothing in the update path reads the
    // clock or the screens, so a check and a restart on Saturday 2026-12-12 behave as on a Monday.
    #[test]
    fn check_and_restart_on_any_day() {
        let (wake, woken) = std::sync::mpsc::channel();
        let u = super::Updates {
            state: std::sync::Arc::new(std::sync::Mutex::new(super::State {
                version: "0.1.0".into(),
                ..Default::default()
            })),
            settings: Default::default(),
            wake,
        };
        let legacy = api::pb::ApplyUpdate::default();
        assert!(u.may_apply(&legacy, None).is_err(), "nothing downloaded yet");
        u.check_now().unwrap();
        assert!(woken.try_recv().is_ok() && u.to_pb().checking);
        u.state.lock().unwrap().ready = Some(velopack::VelopackAsset {
            Version: "0.1.1".into(),
            ..Default::default()
        });
        assert_eq!(
            (u.to_pb().ready, u.may_apply(&legacy, None).unwrap().Version),
            ("0.1.1".into(), "0.1.1".into())
        );
        let mut request = api::pb::ApplyUpdate { version: "0.1.1".into(), confirmed_position: None };
        assert!(u.may_apply(&request, None).is_ok());
        assert!(u.may_apply(&legacy, Some(2)).is_err());
        assert!(u.may_apply(&request, Some(2)).is_err());
        request.confirmed_position = Some(2);
        assert!(u.may_apply(&request, Some(2)).is_ok());
        assert!(u.may_apply(&request, Some(3)).is_err());
        assert!(u.may_apply(&request, None).is_err());
        request.version = "0.1.2".into();
        assert!(u.may_apply(&request, Some(2)).is_err());
        {
            let mut state = u.state.lock().unwrap();
            state.error = "old channel".into();
            state.checked_ms = 500;
            state.checking = false;
        }
        u.set_settings(crate::settings::Update { channel: "stable".into(), ..Default::default() });
        let current = u.to_pb();
        assert!(current.checking && current.error.is_empty() && current.ready.is_empty());
        assert_eq!(current.checked_ms, 0);
        assert!(woken.try_recv().is_ok());
    }

    /// The download-and-open path against a local feed: a store that matches its name comes back and
    /// opens like a backup; other bytes are refused and leave nothing behind.
    #[test]
    fn the_test_library_downloads_checks_and_opens() {
        use engine::store::Store;
        use sha2::{Digest, Sha256};
        use std::io::{Read, Write};
        let tmp = std::env::temp_dir().join(format!("mp-test-library-{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&tmp);
        std::fs::create_dir_all(tmp.join("feed")).unwrap();
        let src = tmp.join("src.db");
        let mut lib = engine::model::Library::default();
        lib.presentations.push(engine::model::Presentation {
            id: "p1".into(),
            name: "Above All".into(),
            ..Default::default()
        });
        engine::store::SqliteStore::open(&src)
            .unwrap()
            .import(&lib)
            .unwrap();
        let one = tmp.join("one.db");
        engine::store::SqliteStore::open(&src)
            .unwrap()
            .backup_to(&one)
            .unwrap();
        let bytes = std::fs::read(&one).unwrap();
        let name = format!("test-library-{:x}.db", Sha256::digest(&bytes));
        let serve = |index: String, db: Vec<u8>| {
            let l = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
            let port = l.local_addr().unwrap().port();
            std::thread::spawn(move || {
                for c in l.incoming().take(2) {
                    let mut c = c.unwrap();
                    let mut req = [0u8; 2048];
                    let n = c.read(&mut req).unwrap();
                    let body = if String::from_utf8_lossy(&req[..n]).contains("test-library.txt") {
                        index.clone().into_bytes()
                    } else {
                        db.clone()
                    };
                    write!(
                        c,
                        "HTTP/1.1 200 OK\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                        body.len()
                    )
                    .unwrap();
                    c.write_all(&body).unwrap();
                }
            });
            format!("http://127.0.0.1:{port}/updates/x/")
        };
        let got = super::fetch_test_library(&serve(name.clone(), bytes.clone()), &tmp.join("dl"))
            .unwrap();
        assert_eq!(got.file_name().unwrap().to_str(), Some(name.as_str()));
        let opened = engine::store::backup::read(&got).unwrap();
        assert_eq!(opened.presentations[0].name, "Above All");

        let mut other = bytes.clone();
        other[100] ^= 1;
        let e =
            super::fetch_test_library(&serve(name.clone(), other), &tmp.join("bad")).unwrap_err();
        assert!(e.contains("other bytes"), "{e}");
        assert_eq!(
            std::fs::read_dir(tmp.join("bad")).unwrap().count(),
            0,
            "a refused file stays behind"
        );
        let e = super::fetch_test_library(&serve("../x.db".into(), bytes), &tmp.join("bad"))
            .unwrap_err();
        assert!(e.contains("not a test library"), "{e}");
        let _ = std::fs::remove_dir_all(&tmp);
    }
}
