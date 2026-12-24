//! The installed program's entry: Velopack's main exe, which the Start menu shortcut and sign-in
//! start. It answers Velopack's --veloapp-* calls at once, then supervises the engine
//! (mypresenter.exe, which holds the outputs) and the operator window (mypresenter_ui.exe) beside it:
//! either one that crashes starts again, and the outputs stay up while the window restarts. When the
//! engine crashes, the screens keep its last picture until it is back (display::hold).
//! Closing the operator window (it asks first when something is on air) quits everything: the
//! engine is asked to quit by closing its standard input, so its saves are written. An engine that
//! exits cleanly by itself ("Restart to update") takes the window with it.
//! The engine's output goes to %LOCALAPPDATA%\myPresenter\logs\core.log.
//! MYPRESENTER_NO_WINDOW=1: the engine only, no operator window (a computer driven over the network,
//! or a test on a PC someone is using); the variable survives an update's restart, which an argument
//! would not.
#![cfg_attr(windows, windows_subsystem = "windows")]

use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::{Child, Command, Stdio};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

fn main() {
    let mut app = velopack::VelopackApp::build().set_auto_apply_on_startup(false); // the operator applies (core::update)
    #[cfg(windows)]
    {
        app = app.on_before_uninstall_fast_callback(|_| {
            core::backup::stop_tray();
            let _ = core::system::sync_at_sign_in(None);
            let _ = core::system::set_start_at_sign_in(false); // no Run entry pointing at nothing
        });
        // right after an install or an update nothing is on air: the one moment to ask for the rule
        app = app.on_first_run(|_| allow_firewall()).on_restarted(|_| allow_firewall());
    }
    app.run(); // exits for --veloapp-* calls

    #[cfg(windows)]
    if std::env::args_os().nth(1).as_deref() == Some(std::ffi::OsStr::new("--sync")) {
        if let Some(_sync) = core::system::sync_instance() {
            let _ = core::backup::run(core::settings::data_dir());
        }
        return;
    }

    let Some(_one) = core::system::single_instance() else {
        return; // a copy runs already
    };
    let dir = std::env::current_exe()
        .ok()
        .and_then(|e| Some(e.parent()?.to_path_buf()))
        .unwrap_or_default();
    let exe = |name: &str| dir.join(format!("{name}{}", std::env::consts::EXE_SUFFIX));
    let (engine_exe, ui_exe) = (exe("mypresenter"), exe("mypresenter_ui"));
    let data = core::settings::data_dir();
    let log = data.join("logs").join("core.log");
    if let Err(e) = std::fs::create_dir_all(data.join("logs")) {
        eprintln!("{}: {e}", data.display());
    }
    if std::fs::metadata(&log).is_ok_and(|m| m.len() > 10 << 20) {
        let _ = std::fs::rename(&log, log.with_extension("old.log")); // keep one older log
    }
    // Only the installed profile may register background work. Package tests redirect LOCALAPPDATA.
    let sync = cfg!(windows) && dir.join("sq.version").is_file()
        && data.parent().is_some_and(|home| dir.starts_with(home.join("myPresenter.App")));
    if sync {
        if let Err(e) = core::backup::install(&data) {
            note(&log, &format!("Could not install transfer: {e}"));
            return; // Never open a partially switched database.
        }
        #[cfg(windows)]
        {
            let launcher = exe("mypresenter-start");
            if let Err(e) = core::system::sync_at_sign_in(Some(&launcher)) { note(&log, &e); }
            if let Err(e) = Command::new(launcher).arg("--sync").spawn() { note(&log, &e.to_string()); }
        }
    }
    // The window talks to the engine on this computer, on the port in settings.json.
    let port = core::settings::Settings::load_or_create(&data.join("settings.json"))
        .ok()
        .and_then(|s| s.api.listen.parse::<std::net::SocketAddr>().ok())
        .map_or(4710, |a| a.port());
    let core_url = format!("ws://127.0.0.1:{port}/api");
    let window = std::env::var_os("MYPRESENTER_NO_WINDOW").is_none_or(|v| v != "1");

    let holder = display::hold::Holder::start();
    let mut engine: Option<Child> = None;
    // After a crash the last slide goes on air again, but not the slide that crashes the engine each time.
    let (mut crashed, mut taken_again, mut started_ms) = (false, None::<Instant>, 0);
    let mut opened = false; // the operator window came up in this run
    let (mut engine_due, mut engine_wait, mut engine_since) =
        (Instant::now(), Duration::from_secs(1), Instant::now());
    let mut ui: Option<Child> = None;
    let (mut ui_due, mut ui_wait, mut ui_since) =
        (Instant::now(), Duration::from_secs(1), Instant::now());
    loop {
        if engine.is_none() && Instant::now() >= engine_due {
            let retake = (crashed && taken_again.is_none_or(|at| at.elapsed() >= RETAKE_EVERY)).then_some(started_ms);
            if retake.is_some() { taken_again = Some(Instant::now()); }
            started_ms = SystemTime::now().duration_since(UNIX_EPOCH).unwrap_or_default().as_millis();
            note(&log, if retake.is_some() { "engine starts with the last slide" } else { "engine starts" });
            if let Some(h) = &holder { h.accept(true); }
            match start_engine(&engine_exe, &dir, &log, sync, retake, holder.as_ref().map(|h| (h.address(), crashed))) {
                Ok(c) => engine = Some(c),
                Err(e) => note(&log, &format!("{}: {e}", engine_exe.display())),
            }
            engine_since = Instant::now();
        }
        if window && ui.is_none() && Instant::now() >= ui_due {
            let mut launch = Command::new(&ui_exe);
            if sync { launch.env("MP_BOOTH_SYNC", "1"); }
            let started = launch
                .args(["--core", &core_url, "--supervised"])
                .current_dir(&dir)
                .stdin(Stdio::null())
                .stdout(Stdio::null())
                .stderr(Stdio::null())
                .spawn();
            match started {
                Ok(c) => (ui, opened) = (Some(c), true),
                // A broken install: without a first window nobody can run or close the show.
                Err(e) if !opened && ui_wait >= LONGEST_WAIT => {
                    note(&log, &format!("{}: {e}; stopping", ui_exe.display()));
                    stop(engine.take(), holder.as_ref(), &log);
                    return;
                }
                Err(e) => {
                    ui_wait = again(ui_wait, Instant::now());
                    ui_due = Instant::now() + ui_wait;
                    note(&log, &format!("{}: {e}; trying again in {ui_wait:?}", ui_exe.display()));
                }
            }
            ui_since = Instant::now();
        }
        std::thread::sleep(Duration::from_millis(100));

        if let Some(status) = engine.as_mut().and_then(|c| c.try_wait().ok().flatten()) {
            engine = None;
            if status.success() {
                note(&log, "engine quit; closing the operator window"); // an update restarts both
                if let Some(h) = &holder { h.accept(false); }
                if let Some(mut w) = ui.take() {
                    let _ = w.kill();
                    let _ = w.wait();
                }
                return;
            }
            // starts again at once after a long run; a crash loop waits longer each time, up to 30 s
            engine_wait = again(engine_wait, engine_since);
            engine_due = Instant::now() + engine_wait;
            crashed = true;
            note(
                &log,
                &format!("engine exited with {status}; starting it again in {engine_wait:?}"),
            );
        }
        if let Some(status) = ui.as_mut().and_then(|c| c.try_wait().ok().flatten()) {
            ui = None;
            if status.success() {
                note(&log, "operator window closed; the engine quits");
                stop(engine.take(), holder.as_ref(), &log);
                if sync && data.join("sync/install").exists() {
                    match core::backup::install(&data) {
                        Ok(true) => continue,
                        Ok(false) => {}
                        Err(e) => note(&log, &format!("Could not install transfer: {e}")),
                    }
                }
                return;
            }
            ui_wait = again(ui_wait, ui_since);
            ui_due = Instant::now() + ui_wait;
            note(
                &log,
                &format!("operator window exited with {status}; opening it again in {ui_wait:?}"),
            );
        }
    }
}

/// Asks Windows once (UAC) for the firewall rule that NDI receivers and a guest laptop on this
/// network need, on a thread of its own so the engine starts at once. Declined: Readiness offers it.
#[cfg(windows)]
fn allow_firewall() {
    std::thread::spawn(|| {
        if core::system::ndi_firewall() {
            return;
        }
        let log = core::settings::data_dir().join("logs").join("core.log");
        match core::system::allow_ndi() {
            Ok(()) => note(&log, "firewall rule added"),
            Err(e) => note(&log, &format!("firewall rule not added: {e}")),
        }
    });
}

/// The longest wait before the next start.
const LONGEST_WAIT: Duration = Duration::from_secs(30);
/// A crash puts the last slide on air again at most this often.
const RETAKE_EVERY: Duration = Duration::from_secs(60);

/// The wait before the next start: none after a run of a minute or more, else twice the last, 1 to 30 s.
fn again(last: Duration, since: Instant) -> Duration {
    if since.elapsed() >= Duration::from_secs(60) {
        Duration::ZERO
    } else {
        (last * 2).clamp(Duration::from_secs(1), LONGEST_WAIT)
    }
}

/// `retake`: when the run that crashed started, in Unix ms. A slide it had on air goes on air again.
/// `hold`: where the last pictures are kept, and whether the screens show them now.
fn start_engine(
    exe: &Path, dir: &Path, log: &PathBuf, sync: bool, retake: Option<u128>, hold: Option<(String, bool)>,
) -> std::io::Result<Child> {
    let out = std::fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(log)?;
    let mut c = Command::new(exe);
    if sync { c.env("MP_BOOTH_SYNC", "1"); }
    if let Some(since) = retake { c.args(["--take-again", &since.to_string()]); }
    if let Some((holder, covered)) = hold {
        c.args(["--hold", &holder]);
        if covered { c.arg("--covered"); }
    }
    c.args(["--seconds", "0", "--displays", "--supervised", "--system-fonts"])
        .current_dir(dir)
        .stdin(Stdio::piped()) // closed to ask it to quit
        .stdout(out.try_clone()?)
        .stderr(out);
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        c.creation_flags(0x0800_0000); // CREATE_NO_WINDOW: the engine is a console program
    }
    c.spawn()
}

/// Asks the engine to quit (its saves are written), and ends it after 20 s if it has not.
fn stop(engine: Option<Child>, holder: Option<&display::hold::Holder>, log: &Path) {
    if let Some(h) = holder { h.accept(false); } // the screens go dark with the engine
    let Some(mut c) = engine else { return };
    drop(c.stdin.take());
    let until = Instant::now() + Duration::from_secs(20);
    while Instant::now() < until {
        if let Ok(Some(_)) = c.try_wait() {
            return;
        }
        std::thread::sleep(Duration::from_millis(100));
    }
    note(log, "engine did not quit within 20 s; ending it");
    let _ = c.kill();
    let _ = c.wait();
}

fn note(log: &Path, what: &str) {
    let (h, m, s) = core::wall::now();
    if let Ok(mut f) = std::fs::OpenOptions::new()
        .create(true)
        .append(true)
        .open(log)
    {
        let _ = writeln!(f, "--- {h:02}:{m:02}:{s:02} start: {what}");
    }
}

#[cfg(test)]
mod tests {
    use std::time::{Duration, Instant};

    #[test]
    fn crash_loops_wait_longer() {
        let now = Instant::now();
        assert_eq!(
            super::again(Duration::from_secs(1), now),
            Duration::from_secs(2)
        );
        assert_eq!(
            super::again(Duration::from_secs(20), now),
            Duration::from_secs(30)
        );
        let long_ago = now - Duration::from_secs(120);
        assert_eq!(
            super::again(Duration::from_secs(30), long_ago),
            Duration::ZERO,
            "the first crash of a service: the screens show the last picture, and every second counts"
        );
        assert_eq!(super::again(Duration::ZERO, now), Duration::from_secs(1));
    }
}
