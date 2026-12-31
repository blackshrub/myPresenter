//! What the installed program changes in Windows for its user (docs/install/README.md): starting at
//! sign-in (HKCU Run, no administrator), the firewall rule NDI receivers on other computers need
//! (one UAC prompt), one copy at a time. Elsewhere these do nothing.

use std::path::PathBuf;

// myPresenter carries a live show, so no part of it that matters runs below other programs. Three levels:
// Live (`live_thread`: frames, outputs, sound and video) stands above ordinary programs. What an operator waits
// for (`awaited_thread`: previews, editors, imports) runs like an ordinary program and below Live. Only what nobody
// waits for (backup, looking up lyrics) is low.

/// Raises this process, called by its frame thread. Windows also may not save power on it: a window that nobody
/// clicks counts as idle there, and an output window always is one.
pub fn prioritize_playback() {
    #[cfg(windows)]
    {
        use windows_sys::Win32::System::Threading::{
            ABOVE_NORMAL_PRIORITY_CLASS, BELOW_NORMAL_PRIORITY_CLASS, GetCurrentProcess, GetPriorityClass,
            IDLE_PRIORITY_CLASS, NORMAL_PRIORITY_CLASS, PROCESS_POWER_THROTTLING_CURRENT_VERSION,
            PROCESS_POWER_THROTTLING_EXECUTION_SPEED, PROCESS_POWER_THROTTLING_IGNORE_TIMER_RESOLUTION,
            PROCESS_POWER_THROTTLING_STATE, ProcessPowerThrottling, SetPriorityClass, SetProcessInformation,
        };
        // With few processors the operator window needs its share too: there only the frame thread goes up.
        let many = std::thread::available_parallelism().is_ok_and(|n| n.get() >= 8);
        let class = if many { ABOVE_NORMAL_PRIORITY_CLASS } else { NORMAL_PRIORITY_CLASS };
        // SAFETY: the pseudo-handle denotes this engine process for its entire lifetime.
        unsafe {
            let process = GetCurrentProcess();
            let now = GetPriorityClass(process);
            // A task scheduler starts programs below normal. A higher class was somebody's choice.
            if matches!(now, IDLE_PRIORITY_CLASS | BELOW_NORMAL_PRIORITY_CLASS | NORMAL_PRIORITY_CLASS)
                && now != class
                && SetPriorityClass(process, class) == 0
            {
                eprintln!("playback priority unchanged: {}", std::io::Error::last_os_error());
            }
            // One at a time: Windows 10 does not know the second.
            for control in [PROCESS_POWER_THROTTLING_EXECUTION_SPEED, PROCESS_POWER_THROTTLING_IGNORE_TIMER_RESOLUTION] {
                let state = PROCESS_POWER_THROTTLING_STATE {
                    Version: PROCESS_POWER_THROTTLING_CURRENT_VERSION, ControlMask: control, StateMask: 0,
                };
                SetProcessInformation(process, ProcessPowerThrottling, (&raw const state).cast(),
                    size_of::<PROCESS_POWER_THROTTLING_STATE>() as u32);
            }
        }
    }
    live_thread();
}

/// The calling thread carries Live. Workers of the renderer take the level of the thread that starts them.
pub fn live_thread() {
    #[cfg(windows)]
    if !raised() {
        use windows_sys::Win32::System::Threading::{GetCurrentThread, SetThreadPriority, THREAD_PRIORITY_ABOVE_NORMAL};
        // SAFETY: the pseudo-handle of the calling thread needs no closing
        unsafe { SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_ABOVE_NORMAL) };
    }
    // SAFETY: changes only the class of the calling thread
    #[cfg(target_os = "macos")]
    unsafe { libc::pthread_set_qos_class_self_np(libc::qos_class_t::QOS_CLASS_USER_INTERACTIVE, 0) };
}

/// An operator waits for the calling thread. A new thread is an ordinary one, except in a raised process on Windows:
/// there the lowest level inside it equals that of ordinary programs.
pub fn awaited_thread() {
    #[cfg(windows)]
    if raised() {
        use windows_sys::Win32::System::Threading::{GetCurrentThread, SetThreadPriority, THREAD_PRIORITY_LOWEST};
        // SAFETY: the pseudo-handle of the calling thread needs no closing
        unsafe { SetThreadPriority(GetCurrentThread(), THREAD_PRIORITY_LOWEST) };
    }
}

#[cfg(windows)]
fn raised() -> bool {
    use windows_sys::Win32::System::Threading::{ABOVE_NORMAL_PRIORITY_CLASS, GetCurrentProcess, GetPriorityClass};
    // SAFETY: asks about this process
    unsafe { GetPriorityClass(GetCurrentProcess()) == ABOVE_NORMAL_PRIORITY_CLASS }
}

/// Run an operator request on its worker. Windows background mode would lower CPU priority too.
pub fn awaited_work<T>(work: impl FnOnce() -> T) -> T {
    awaited_thread();
    work()
}

static ON_AIR: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

/// The frame loop says whether an output shows something.
pub fn set_on_air(on: bool) {
    ON_AIR.store(on, std::sync::atomic::Ordering::Relaxed);
}

/// Files for the library may be large. While something is on air they leave the disk to its videos, and otherwise
/// they go at full speed.
pub fn beside_live<T>(work: impl FnOnce() -> T) -> T {
    if ON_AIR.load(std::sync::atomic::Ordering::Relaxed) { background_io(work) } else { work() }
}

/// Background I/O and memory scheduling on Windows, for the calling thread only.
pub fn background_io<T>(work: impl FnOnce() -> T) -> T {
    #[cfg(windows)]
    {
        use windows_sys::Win32::System::Threading::{
            GetCurrentThread, SetThreadPriority, THREAD_MODE_BACKGROUND_BEGIN, THREAD_MODE_BACKGROUND_END,
        };
        let current = unsafe { GetCurrentThread() };
        let lowered = unsafe { SetThreadPriority(current, THREAD_MODE_BACKGROUND_BEGIN) } != 0;
        let result = work();
        if lowered {
            unsafe { SetThreadPriority(current, THREAD_MODE_BACKGROUND_END) };
        }
        result
    }
    #[cfg(not(windows))]
    work()
}

/// Ends this process at once, without unwinding and without waiting for a stuck thread or graphics
/// driver. The supervisor starts it again.
pub fn abandon() -> ! {
    #[cfg(windows)]
    unsafe {
        use windows_sys::Win32::System::Threading::{GetCurrentProcess, TerminateProcess};
        TerminateProcess(GetCurrentProcess(), 101);
    }
    #[cfg(unix)]
    unsafe {
        libc::_exit(101)
    }
    #[allow(unreachable_code)]
    std::process::abort()
}

/// How often the watch looks at the frame count, and how many looks without a new frame end the
/// core. Looks are counted, not time, so a PC that slept is not a stopped core.
const LOOK: std::time::Duration = std::time::Duration::from_millis(500);
const STOPPED_LOOKS: u32 = 20;

/// Watches the frame loop: call it right before the loop starts, add one to the number per frame and
/// drop the Arc when the loop ends. A loop that stands still for ten seconds ends the core.
pub fn watch_frames() -> std::sync::Arc<std::sync::atomic::AtomicU64> {
    let frames = std::sync::Arc::new(std::sync::atomic::AtomicU64::new(0));
    let watched = std::sync::Arc::downgrade(&frames);
    std::thread::spawn(move || {
        let mut seen = (0, 0);
        while let Some(frames) = watched.upgrade() {
            if stopped(&mut seen, frames.load(std::sync::atomic::Ordering::Relaxed)) {
                eprintln!("no frame for {:?}; ending the core so that it starts again", LOOK * STOPPED_LOOKS);
                abandon();
            }
            drop(frames);
            std::thread::sleep(LOOK);
        }
    });
    frames
}

fn stopped(seen: &mut (u64, u32), frames: u64) -> bool {
    *seen = if frames == seen.0 { (frames, seen.1 + 1) } else { (frames, 0) };
    seen.1 >= STOPPED_LOOKS
}

/// The supervisor, which starts the engine and the operator window (core/src/bin/mypresenter-start.rs).
pub const START_EXE: &str = if cfg!(windows) {
    "mypresenter-start.exe"
} else {
    "mypresenter-start"
};
#[cfg(windows)]
const RUN_KEY: &str = "Software\\Microsoft\\Windows\\CurrentVersion\\Run";
#[cfg(windows)]
const RUN_VALUE: &str = "myPresenter";
#[cfg(windows)]
const FIREWALL_RULE: &str = "myPresenter NDI";

/// What Windows starts at sign-in: a launcher in the install folder if Velopack made one (1.2 makes
/// none), else the supervisor beside this program, in `current\`, whose path survives updates. None
/// for a development build without the supervisor.
pub fn start_exe() -> Option<PathBuf> {
    let dir = std::env::current_exe().ok()?.parent()?.to_path_buf();
    let root = dir.parent().map(|r| r.join(START_EXE));
    root.into_iter()
        .chain([dir.join(START_EXE)])
        .find(|p| p.is_file())
}

/// Whether this user's sign-in starts myPresenter.
pub fn starts_at_sign_in() -> bool {
    #[cfg(windows)]
    {
        win::run_value().is_some()
    }
    #[cfg(not(windows))]
    {
        false
    }
}

/// Starts myPresenter at this user's sign-in, or stops doing so.
pub fn set_start_at_sign_in(on: bool) -> Result<(), String> {
    #[cfg(windows)]
    {
        if !on {
            return win::delete_run_value(RUN_VALUE);
        }
        let exe = start_exe().ok_or(
            "start at sign-in needs a copy installed with Setup.exe (mypresenter-start.exe)",
        )?;
        win::set_run_value(RUN_VALUE, &format!("\"{}\"", exe.display()))
    }
    #[cfg(not(windows))]
    {
        if on {
            Err("start at sign-in is for Windows".into())
        } else {
            Ok(())
        }
    }
}

/// Whether our firewall rule for NDI exists. Runs netsh (about 100 ms): call it off the frame thread.
pub fn ndi_firewall() -> bool {
    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        std::process::Command::new("netsh")
            .args(["advfirewall", "firewall", "show", "rule"])
            .arg(format!("name={FIREWALL_RULE}"))
            .creation_flags(0x0800_0000) // CREATE_NO_WINDOW
            .output()
            .is_ok_and(|o| o.status.success())
    }
    #[cfg(not(windows))]
    {
        false
    }
}

/// Lets NDI receivers and a guest laptop on private and domain networks reach the engine
/// (mypresenter.exe, beside this program, so the supervisor can ask too): one administrator prompt
/// (UAC), then netsh removes every inbound rule Windows made for the engine (a volunteer who
/// cancelled Windows' own question leaves block rules, and block wins over allow) and adds ours.
/// Blocks until the prompt is answered: call it off the frame thread.
pub fn allow_ndi() -> Result<(), String> {
    #[cfg(windows)]
    {
        let exe = std::env::current_exe()
            .map_err(|e| e.to_string())?
            .with_file_name("mypresenter.exe");
        let program = format!("program=\"{}\"", exe.display());
        let cmd = format!(
            "/c netsh advfirewall firewall delete rule name=all dir=in {program} & netsh advfirewall firewall add rule name=\"{FIREWALL_RULE}\" dir=in action=allow {program} profile=private,domain enable=yes"
        );
        win::run_elevated("cmd.exe", &cmd)
    }
    #[cfg(not(windows))]
    {
        Err("the firewall rule is for Windows".into())
    }
}

/// Holds the named mutex that keeps a second copy from starting (port 4710 and the NDI names would
/// clash); None when another copy holds it.
pub fn single_instance() -> Option<impl Sized> {
    #[cfg(windows)]
    {
        win::mutex("Local\\myPresenter")
    }
    #[cfg(not(windows))]
    {
        Some(())
    }
}

#[cfg(windows)]
pub fn sync_instance() -> Option<impl Sized> {
    win::mutex("Local\\myPresenterSync")
}

#[cfg(windows)]
pub fn sync_at_sign_in(exe: Option<&std::path::Path>) -> Result<(), String> {
    const SYNC: &str = "myPresenter Sync";
    match exe {
        Some(path) => win::set_run_value(SYNC, &format!("\"{}\" --sync", path.display())),
        None => win::delete_run_value(SYNC),
    }
}

#[cfg(windows)]
mod win {
    use windows_sys::Win32::Foundation::{
        CloseHandle, ERROR_ALREADY_EXISTS, ERROR_FILE_NOT_FOUND, GetLastError, HANDLE,
    };
    use windows_sys::Win32::System::Registry::{
        HKEY_CURRENT_USER, REG_SZ, RRF_RT_REG_SZ, RegDeleteKeyValueW, RegGetValueW, RegSetKeyValueW,
    };
    use windows_sys::Win32::System::Threading::{
        CreateMutexW, GetExitCodeProcess, INFINITE, WaitForSingleObject,
    };
    use windows_sys::Win32::UI::Shell::{
        SEE_MASK_NOCLOSEPROCESS, SHELLEXECUTEINFOW, ShellExecuteExW,
    };
    use windows_sys::Win32::UI::WindowsAndMessaging::{GetForegroundWindow, SW_HIDE};

    fn wide(s: &str) -> Vec<u16> {
        s.encode_utf16().chain([0]).collect()
    }

    pub fn run_value() -> Option<String> {
        let (key, name) = (wide(super::RUN_KEY), wide(super::RUN_VALUE));
        let mut buf = [0u16; 1024];
        let mut bytes = (buf.len() * 2) as u32;
        // SAFETY: the strings are NUL-terminated; buf holds `bytes` bytes.
        let r = unsafe {
            RegGetValueW(
                HKEY_CURRENT_USER,
                key.as_ptr(),
                name.as_ptr(),
                RRF_RT_REG_SZ,
                std::ptr::null_mut(),
                buf.as_mut_ptr().cast(),
                &mut bytes,
            )
        };
        (r == 0).then(|| {
            let n = (bytes as usize / 2).saturating_sub(1);
            String::from_utf16_lossy(&buf[..n])
        })
    }

    pub fn set_run_value(entry: &str, command: &str) -> Result<(), String> {
        let (key, name, data) = (wide(super::RUN_KEY), wide(entry), wide(command));
        // SAFETY: NUL-terminated strings; data is REG_SZ including its NUL.
        let r = unsafe {
            RegSetKeyValueW(
                HKEY_CURRENT_USER,
                key.as_ptr(),
                name.as_ptr(),
                REG_SZ,
                data.as_ptr().cast(),
                (data.len() * 2) as u32,
            )
        };
        if r == 0 {
            Ok(())
        } else {
            Err(format!("HKCU Run: Windows error {r}"))
        }
    }

    pub fn delete_run_value(entry: &str) -> Result<(), String> {
        let (key, name) = (wide(super::RUN_KEY), wide(entry));
        // SAFETY: NUL-terminated strings.
        let r = unsafe { RegDeleteKeyValueW(HKEY_CURRENT_USER, key.as_ptr(), name.as_ptr()) };
        if r == 0 || r == ERROR_FILE_NOT_FOUND {
            Ok(())
        } else {
            Err(format!("HKCU Run: Windows error {r}"))
        }
    }

    pub fn run_elevated(file: &str, params: &str) -> Result<(), String> {
        let (verb, file, params) = (wide("runas"), wide(file), wide(params));
        let mut info = SHELLEXECUTEINFOW {
            cbSize: std::mem::size_of::<SHELLEXECUTEINFOW>() as u32,
            fMask: SEE_MASK_NOCLOSEPROCESS,
            // UAC puts its prompt in front only for the foreground window (the operator's, who
            // asked); otherwise it only flashes on the taskbar
            hwnd: unsafe { GetForegroundWindow() },
            lpVerb: verb.as_ptr(),
            lpFile: file.as_ptr(),
            lpParameters: params.as_ptr(),
            nShow: SW_HIDE,
            ..Default::default()
        };
        // SAFETY: info points at NUL-terminated strings that outlive the call.
        if unsafe { ShellExecuteExW(&mut info) } == 0 {
            // ERROR_CANCELLED (1223) when the prompt was answered No
            return Err(format!("not allowed (Windows error {})", unsafe {
                GetLastError()
            }));
        }
        let mut code = 1u32;
        // SAFETY: hProcess is ours (SEE_MASK_NOCLOSEPROCESS) and closed once.
        unsafe {
            WaitForSingleObject(info.hProcess, INFINITE);
            GetExitCodeProcess(info.hProcess, &mut code);
            CloseHandle(info.hProcess);
        }
        if code == 0 {
            Ok(())
        } else {
            Err(format!("netsh exited with {code}"))
        }
    }

    pub struct Mutex(HANDLE);
    impl Drop for Mutex {
        fn drop(&mut self) {
            // SAFETY: the handle came from CreateMutexW.
            unsafe { CloseHandle(self.0) };
        }
    }

    pub fn mutex(name: &str) -> Option<Mutex> {
        let name = wide(name);
        // SAFETY: a NUL-terminated name, default security.
        let h = unsafe { CreateMutexW(std::ptr::null(), 0, name.as_ptr()) };
        let taken = unsafe { GetLastError() } == ERROR_ALREADY_EXISTS;
        if h.is_null() || taken {
            if !h.is_null() {
                unsafe { CloseHandle(h) };
            }
            return None;
        }
        Some(Mutex(h))
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn a_frame_loop_that_stands_still_is_stopped_only_after_the_whole_limit() {
        let mut seen = (0, 0);
        assert!((1..1000).all(|frame| !super::stopped(&mut seen, frame)));
        assert!((1..super::STOPPED_LOOKS).all(|_| !super::stopped(&mut seen, 999)));
        assert!(!super::stopped(&mut seen, 1000));
        assert!((1..super::STOPPED_LOOKS).all(|_| !super::stopped(&mut seen, 1000)));
        assert!(super::stopped(&mut seen, 1000));
    }

    /// A busy computer once made an operator wait seconds for a preview, because its worker had the lowest level.
    #[cfg(target_os = "linux")]
    #[test]
    fn no_worker_that_an_operator_waits_for_runs_below_other_programs() {
        let (draft, ready, drawing) = crate::draft_output::spawn(false);
        let _editors = crate::editors::spawn(false);
        let _posters = crate::editors::spawn_media_posters();
        let _fonts = crate::editors::spawn_font_samples(false);
        let _imports = crate::import::MediaWorker::spawn("awaited import");
        ready.recv().unwrap();
        std::thread::sleep(std::time::Duration::from_millis(200));
        let nice_of = |name: &str| {
            std::fs::read_dir("/proc/self/task").unwrap().flatten().find_map(|task| {
                let stat = std::fs::read_to_string(task.path().join("stat")).ok()?;
                let (own, rest) = stat.split_once('(')?.1.rsplit_once(')')?;
                // the 19th field, and the third follows the name
                (own == name).then(|| rest.split_whitespace().nth(16).unwrap().parse::<i32>().unwrap())
            }).unwrap_or_else(|| panic!("no thread {name}"))
        };
        // SAFETY: asks for the level of the calling thread
        let own = unsafe { libc::getpriority(libc::PRIO_PROCESS, 0) };
        for name in ["draft output", "editors", "media posters", "font samples", "awaited import"] {
            assert_eq!(nice_of(name), own, "{name}");
        }
        // The graphics driver must not lose a device while the process ends.
        drop(draft);
        drawing.join().unwrap();
    }

    #[cfg(target_os = "macos")]
    #[test]
    fn live_stands_above_ordinary_threads_and_hands_its_class_to_its_workers() {
        unsafe extern "C" { fn qos_class_self() -> u32; }
        // SAFETY: asks for the class of the calling thread
        let class = || unsafe { qos_class_self() };
        std::thread::spawn(move || {
            let plain = std::thread::spawn(class).join().unwrap();
            super::live_thread();
            assert!(class() > plain, "{} {plain}", class());
            let same = renderer::same_priority();
            assert_eq!(std::thread::spawn(move || { same(); class() }).join().unwrap(), class());
        }).join().unwrap();
    }

    #[cfg(windows)]
    #[test]
    fn a_raised_process_keeps_awaited_work_at_the_level_of_other_programs() {
        use windows_sys::Win32::System::Threading::*;
        super::prioritize_playback();
        // SAFETY: asks about this process and the calling thread
        let (class, live) = unsafe { (GetPriorityClass(GetCurrentProcess()), GetThreadPriority(GetCurrentThread())) };
        let awaited = std::thread::spawn(|| super::awaited_work(|| unsafe { GetThreadPriority(GetCurrentThread()) })).join().unwrap();
        match class {
            ABOVE_NORMAL_PRIORITY_CLASS => assert_eq!((live, awaited), (THREAD_PRIORITY_NORMAL, THREAD_PRIORITY_LOWEST)),
            _ => assert_eq!((class, live, awaited), (NORMAL_PRIORITY_CLASS, THREAD_PRIORITY_ABOVE_NORMAL, THREAD_PRIORITY_NORMAL)),
        }
    }
}
