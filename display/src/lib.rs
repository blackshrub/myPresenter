//! Output windows on physical monitors. One borderless, topmost, never-activated window covers each
//! chosen monitor exactly (so Windows can hand it to independent flip), hides the mouse pointer and
//! follows display changes: re-covers its monitor when the resolution or arrangement changes, hides
//! when the monitor is unplugged, so it never lands on the operator's screen, and appears when its
//! monitor is plugged in or switched on later (Windows does not list a DisplayPort monitor that is off).
//! AppKit runs on the core's main thread on macOS. Linux checks run without physical outputs.

#[cfg(not(target_os = "macos"))]
use raw_window_handle::RawWindowHandle;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};

#[derive(Clone, Debug)]
pub struct Monitor {
    /// Friendly name, e.g. "Generic PnP Monitor" (often the same for several monitors).
    pub name: String,
    /// Device interface path, e.g. \\?\DISPLAY#SECA11A#5&674eb8&0&UID4354#{e6f07b5f-...}.
    /// ProPresenter stores this as the screen's render_id; it identifies one physical monitor.
    pub id: String,
    /// GDI device, e.g. \\.\DISPLAY2 (changes with the arrangement).
    pub device: String,
    /// x, y, width, height in physical pixels on the virtual desktop.
    pub rect: [i32; 4],
    pub primary: bool,
}

/// The monitor a screen wants: its interface path, or else a name only one non-primary monitor has.
/// Never guesses the primary (operator) monitor from a name.
pub fn find<'a>(monitors: &'a [Monitor], wanted: &str) -> Option<&'a Monitor> {
    if let Some(m) = monitors
        .iter()
        .find(|m| !m.id.is_empty() && m.id.eq_ignore_ascii_case(wanted))
    {
        return Some(m);
    }
    let mut named = monitors
        .iter()
        .filter(|m| !m.primary && (m.name == wanted || m.device.eq_ignore_ascii_case(wanted)));
    match (named.next(), named.next()) {
        (Some(m), None) => Some(m),
        _ => None,
    }
}

struct Shared {
    /// The monitor now, None while it is not connected.
    monitor: Mutex<Option<Monitor>>,
    changed: AtomicBool,
}

pub struct Window {
    #[cfg(not(target_os = "macos"))]
    hwnd: isize,
    #[cfg(not(target_os = "macos"))]
    hinstance: isize,
    #[cfg(target_os = "macos")]
    layer: usize,
    shared: Arc<Shared>,
}

impl Window {
    #[cfg(target_os = "macos")]
    pub fn handle(&self) -> *mut std::ffi::c_void {
        self.layer as *mut _
    }

    #[cfg(not(target_os = "macos"))]
    pub fn handle(&self) -> RawWindowHandle {
        let mut h = raw_window_handle::Win32WindowHandle::new(
            std::num::NonZeroIsize::new(self.hwnd).expect("window handle"),
        );
        h.hinstance = std::num::NonZeroIsize::new(self.hinstance);
        RawWindowHandle::Win32(h)
    }

    /// The monitor the window covers now, None while it is not connected.
    pub fn monitor(&self) -> Option<Monitor> {
        self.shared.monitor.lock().expect("monitor").clone()
    }

    /// Size in pixels now, None while the monitor is not connected (nothing to present to).
    pub fn size(&self) -> Option<(u32, u32)> {
        self.monitor().map(|m| (m.rect[2] as u32, m.rect[3] as u32))
    }

    /// True once after each display change that touched this window.
    pub fn take_changed(&self) -> bool {
        self.shared.changed.swap(false, Ordering::Acquire)
    }

    pub fn retry(&self) {
        self.shared.changed.store(true, Ordering::Release);
    }

    /// The window's number, for [`hold::Keeper`].
    pub fn id(&self) -> isize {
        #[cfg(not(target_os = "macos"))]
        return self.hwnd;
        #[cfg(target_os = "macos")]
        return self.layer as isize;
    }

    /// The screen that a Mac's window covers now, 0 while it covers none. Windows needs no number: the
    /// starter finds the window itself.
    pub fn screen(&self) -> u32 {
        #[cfg(target_os = "macos")]
        return self.shared.monitor.lock().expect("monitor").as_ref().and_then(|m| m.device.parse().ok()).unwrap_or(0);
        #[cfg(not(target_os = "macos"))]
        return 0;
    }

    /// Brings a window that opened under the last picture ([`COVERED`]) to the front.
    #[cfg(not(target_os = "macos"))]
    pub fn raise(&self) {
        #[cfg(windows)]
        win::raise(self.hwnd);
    }
}

/// After a crash the screens still show the last picture ([`hold`]). Windows opened while this is set
/// go under it, so the screens do not turn black before the new engine has drawn.
pub static COVERED: AtomicBool = AtomicBool::new(false);

pub mod hold;

/// The output windows and the thread that owns them (Win32 delivers a window's messages to the
/// thread that created it, so they live on their own thread, away from the frame clock).
pub struct Outputs {
    /// One entry per wanted monitor; None only if Windows refused to create the window.
    pub windows: Vec<Option<Window>>,
    #[cfg_attr(not(windows), allow(dead_code))]
    thread: Option<(u32, std::thread::JoinHandle<()>)>,
}

#[cfg(target_os = "macos")]
mod macos;
#[cfg(any(target_os = "macos", test))]
mod routes;
#[cfg(target_os = "macos")]
pub use macos::{Presentation, identify, monitors, open, run, set_operator_screen};

#[cfg(not(any(windows, target_os = "macos")))]
pub fn monitors() -> Vec<Monitor> {
    Vec::new()
}

/// A window per (monitor id, width, height); width and height size it while its monitor is absent.
#[cfg(not(any(windows, target_os = "macos")))]
pub fn open(wanted: &[(String, u32, u32)]) -> Outputs {
    Outputs {
        windows: wanted.iter().map(|_| None).collect(),
        thread: None,
    }
}

/// Shows each monitor's number (its place in [`monitors`], from 1) in a small borderless window in
/// the middle of it for `secs` seconds, then closes them. Returns at once. Windows only.
#[cfg(not(any(windows, target_os = "macos")))]
pub fn identify(_secs: u32) {}

#[cfg(windows)]
pub use win::{identify, monitors, open};

#[cfg(windows)]
mod win {
    use super::*;
    use std::mem::{size_of, zeroed};
    use std::ptr::{null, null_mut};
    use windows_sys::Win32::Foundation::{HWND, LPARAM, LRESULT, RECT, WPARAM};
    use windows_sys::Win32::Graphics::Gdi::{
        ANTIALIASED_QUALITY, BLACK_BRUSH, BeginPaint, CLIP_DEFAULT_PRECIS, CreateFontW,
        DEFAULT_CHARSET, DISPLAY_DEVICE_ACTIVE, DISPLAY_DEVICEW, DT_CENTER, DT_SINGLELINE,
        DT_VCENTER, DeleteObject, DrawTextW, EndPaint, EnumDisplayDevicesW, EnumDisplayMonitors,
        FW_SEMIBOLD, FillRect, GetMonitorInfoW, GetStockObject, HBRUSH, HDC, HMONITOR,
        MONITORINFO, MONITORINFOEXW, OUT_DEFAULT_PRECIS, PAINTSTRUCT, SelectObject, SetBkMode,
        SetTextColor, TRANSPARENT,
    };
    use windows_sys::Win32::System::LibraryLoader::GetModuleHandleW;
    use windows_sys::Win32::System::Power::{
        ES_CONTINUOUS, ES_DISPLAY_REQUIRED, ES_SYSTEM_REQUIRED, SetThreadExecutionState,
    };
    use windows_sys::Win32::System::Threading::GetCurrentThreadId;
    use windows_sys::Win32::UI::HiDpi::{
        DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2, SetThreadDpiAwarenessContext,
    };
    use windows_sys::Win32::UI::WindowsAndMessaging::{
        CreateWindowExW, DefWindowProcW, DestroyWindow, DispatchMessageW,
        EDD_GET_DEVICE_INTERFACE_NAME, GWLP_USERDATA, GetClientRect, GetMessageW,
        GetWindowLongPtrW, HWND_TOPMOST, MA_NOACTIVATE, SetTimer, SetWindowLongPtrW, WM_PAINT,
        WM_TIMER,
        MONITORINFOF_PRIMARY, MSG, PostMessageW, PostThreadMessageW, RegisterClassExW, SW_HIDE,
        SW_SHOWNOACTIVATE, SWP_NOACTIVATE, SWP_NOMOVE, SWP_NOSIZE, SWP_SHOWWINDOW, SetCursor, SetWindowPos, ShowWindow,
        TranslateMessage, WM_APP, WM_CLOSE, WM_DISPLAYCHANGE, WM_ERASEBKGND, WM_MOUSEACTIVATE,
        WM_QUIT, WM_SETCURSOR, WNDCLASSEXW, WS_EX_NOACTIVATE, WS_EX_TOOLWINDOW, WS_EX_TOPMOST,
        WS_POPUP,
    };
    use windows_sys::core::BOOL;

    // posted to each window on a display change; each output thread re-covers its own windows (an
    // output set up while running has a thread of its own)
    const WM_RECOVER: u32 = WM_APP + 1;
    const WM_RAISE: u32 = WM_APP + 2;

    pub fn raise(hwnd: isize) {
        // SAFETY: a posted message; a window that closed meanwhile makes it fail without effect.
        unsafe { PostMessageW(hwnd as HWND, WM_RAISE, 0, 0) };
    }

    fn wide(s: &str) -> Vec<u16> {
        s.encode_utf16().chain(Some(0)).collect()
    }

    fn text(s: &[u16]) -> String {
        String::from_utf16_lossy(&s[..s.iter().position(|&c| c == 0).unwrap_or(s.len())])
    }

    pub fn monitors() -> Vec<Monitor> {
        unsafe extern "system" fn each(m: HMONITOR, _: HDC, _: *mut RECT, data: LPARAM) -> BOOL {
            // SAFETY: data is the &mut Vec passed below; info is sized for MONITORINFOEXW.
            unsafe {
                let list = &mut *(data as *mut Vec<Monitor>);
                let mut info: MONITORINFOEXW = zeroed();
                info.monitorInfo.cbSize = size_of::<MONITORINFOEXW>() as u32;
                if GetMonitorInfoW(m, &mut info as *mut MONITORINFOEXW as *mut MONITORINFO) != 0 {
                    let r = info.monitorInfo.rcMonitor;
                    let (name, id) = monitor_device(&info.szDevice);
                    list.push(Monitor {
                        name,
                        id,
                        device: text(&info.szDevice),
                        rect: [r.left, r.top, r.right - r.left, r.bottom - r.top],
                        primary: info.monitorInfo.dwFlags & MONITORINFOF_PRIMARY != 0,
                    });
                }
            }
            1
        }
        let mut list: Vec<Monitor> = Vec::new();
        // SAFETY: the callback only runs during this call, while list is alive.
        unsafe {
            EnumDisplayMonitors(
                null_mut(),
                null(),
                Some(each),
                &mut list as *mut Vec<Monitor> as LPARAM,
            )
        };
        list
    }

    /// Friendly name and interface path of the active monitor on GDI device `adapter`.
    unsafe fn monitor_device(adapter: &[u16; 32]) -> (String, String) {
        // SAFETY: dd is sized; adapter is NUL-terminated by Windows.
        unsafe {
            let mut dd: DISPLAY_DEVICEW = zeroed();
            dd.cb = size_of::<DISPLAY_DEVICEW>() as u32;
            let mut i = 0;
            while EnumDisplayDevicesW(adapter.as_ptr(), i, &mut dd, EDD_GET_DEVICE_INTERFACE_NAME)
                != 0
            {
                if dd.StateFlags & DISPLAY_DEVICE_ACTIVE != 0 {
                    return (text(&dd.DeviceString), text(&dd.DeviceID));
                }
                i += 1;
            }
        }
        (String::new(), String::new())
    }

    unsafe extern "system" fn proc(hwnd: HWND, msg: u32, wp: WPARAM, lp: LPARAM) -> LRESULT {
        // SAFETY: standard window procedure calls on our own window.
        unsafe {
            match msg {
                WM_DISPLAYCHANGE => {
                    // sent, not posted: GetMessage would not return for it, so post a wake-up
                    PostMessageW(hwnd, WM_RECOVER, 0, 0);
                    DefWindowProcW(hwnd, msg, wp, lp)
                }
                WM_RAISE => {
                    SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOACTIVATE | SWP_NOMOVE | SWP_NOSIZE);
                    0
                }
                WM_MOUSEACTIVATE => MA_NOACTIVATE as LRESULT,
                WM_SETCURSOR => {
                    SetCursor(null_mut()); // no pointer on the projector
                    1
                }
                WM_CLOSE => 0, // an output closes with the app, not with Alt+F4
                WM_ERASEBKGND => 1,
                _ => DefWindowProcW(hwnd, msg, wp, lp),
            }
        }
    }

    /// Without keys or mouse Windows turns the displays off, also in the middle of a sermon. While an output is on a
    /// monitor, the thread of the windows asks it to wait. The request ends when that thread ends.
    fn keep_awake(shown: bool) -> u32 {
        let wait = if shown { ES_DISPLAY_REQUIRED | ES_SYSTEM_REQUIRED } else { 0 };
        // SAFETY: a plain call that takes flags and returns the flags from before.
        unsafe { SetThreadExecutionState(ES_CONTINUOUS | wait) }
    }

    pub fn open(wanted: &[(String, u32, u32)]) -> Outputs {
        let wanted = wanted.to_vec();
        let (tx, rx) = std::sync::mpsc::channel();
        let join = std::thread::Builder::new()
            .name("output windows".into())
            // SAFETY: Win32 calls on windows this thread creates and owns.
            .spawn(move || unsafe { run(wanted, tx) })
            .expect("window thread");
        let (thread, windows) = rx.recv().expect("output windows");
        Outputs {
            windows,
            thread: Some((thread, join)),
        }
    }

    unsafe fn run(
        wanted: Vec<(String, u32, u32)>,
        tx: std::sync::mpsc::Sender<(u32, Vec<Option<Window>>)>,
    ) {
        // SAFETY: plain Win32 calls; every handle used here was created on this thread.
        unsafe {
            SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2); // physical pixels
            let hinstance = GetModuleHandleW(null());
            let class = wide("myPresenterOutput");
            let wc = WNDCLASSEXW {
                cbSize: size_of::<WNDCLASSEXW>() as u32,
                lpfnWndProc: Some(proc),
                hInstance: hinstance,
                hbrBackground: GetStockObject(BLACK_BRUSH) as HBRUSH, // black until the first frame
                lpszClassName: class.as_ptr(),
                ..zeroed()
            };
            RegisterClassExW(&wc);
            let found = monitors();
            let mut made: Vec<(HWND, String, Arc<Shared>)> = Vec::new(); // window, wanted monitor id, state
            let windows = wanted
                .iter()
                .map(|(w, width, height)| {
                    let m = find(&found, w).cloned();
                    // monitor absent: a hidden window of the screen's size, shown once the monitor appears
                    let [x, y, cx, cy] = m
                        .as_ref()
                        .map_or([0, 0, *width as i32, *height as i32], |m| m.rect);
                    let title = wide("myPresenter output");
                    let front = if COVERED.load(Ordering::Relaxed) { 0 } else { WS_EX_TOPMOST };
                    let hwnd = CreateWindowExW(
                        WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW | front,
                        class.as_ptr(),
                        title.as_ptr(),
                        WS_POPUP,
                        x,
                        y,
                        cx,
                        cy,
                        null_mut(),
                        null_mut(),
                        hinstance,
                        null(),
                    );
                    if hwnd.is_null() {
                        return None;
                    }
                    if m.is_some() {
                        ShowWindow(hwnd, SW_SHOWNOACTIVATE);
                    }
                    let shared = Arc::new(Shared {
                        monitor: Mutex::new(m),
                        changed: AtomicBool::new(false),
                    });
                    made.push((hwnd, w.clone(), shared.clone()));
                    Some(Window {
                        hwnd: hwnd as isize,
                        hinstance: hinstance as isize,
                        shared,
                    })
                })
                .collect();
            let shown = |made: &[(HWND, String, Arc<Shared>)]| {
                made.iter().any(|(.., s)| s.monitor.lock().expect("monitor").is_some())
            };
            keep_awake(shown(&made));
            if tx.send((GetCurrentThreadId(), windows)).is_err() {
                return;
            }
            let mut msg: MSG = zeroed();
            while GetMessageW(&mut msg, null_mut(), 0, 0) > 0 {
                TranslateMessage(&msg);
                DispatchMessageW(&msg);
                if msg.message == WM_RECOVER {
                    let now = monitors();
                    for (hwnd, wanted, shared) in &made {
                        let m = find(&now, wanted).cloned();
                        match &m {
                            Some(m) => {
                                let [x, y, cx, cy] = m.rect;
                                SetWindowPos(
                                    *hwnd,
                                    HWND_TOPMOST,
                                    x,
                                    y,
                                    cx,
                                    cy,
                                    SWP_NOACTIVATE | SWP_SHOWWINDOW,
                                )
                            }
                            None => ShowWindow(*hwnd, SW_HIDE), // unplugged: never fall onto another monitor
                        };
                        *shared.monitor.lock().expect("monitor") = m;
                        shared.changed.store(true, Ordering::Relaxed);
                    }
                    keep_awake(shown(&made));
                }
            }
            for (hwnd, ..) in made {
                DestroyWindow(hwnd);
            }
        }
    }

    #[test]
    fn displays_wait_only_while_an_output_is_shown() {
        keep_awake(true);
        // Windows keeps the display part only in a session with a desktop, which a build over SSH does not have.
        assert_eq!(keep_awake(false) | ES_DISPLAY_REQUIRED, ES_CONTINUOUS | ES_DISPLAY_REQUIRED | ES_SYSTEM_REQUIRED);
        assert_eq!(keep_awake(false), ES_CONTINUOUS);
    }

    /// Draws the window's number, white on black (the number is in its user data).
    unsafe extern "system" fn number(hwnd: HWND, msg: u32, wp: WPARAM, lp: LPARAM) -> LRESULT {
        // SAFETY: standard window procedure calls on our own window; GDI objects are released here.
        unsafe {
            match msg {
                WM_PAINT => {
                    let mut ps: PAINTSTRUCT = zeroed();
                    let dc = BeginPaint(hwnd, &mut ps);
                    let mut r: RECT = zeroed();
                    GetClientRect(hwnd, &mut r);
                    FillRect(dc, &r, GetStockObject(BLACK_BRUSH) as HBRUSH);
                    let face = wide("Segoe UI");
                    let font = CreateFontW(
                        -(r.bottom * 3 / 4),
                        0,
                        0,
                        0,
                        FW_SEMIBOLD as i32,
                        0,
                        0,
                        0,
                        DEFAULT_CHARSET as u32,
                        OUT_DEFAULT_PRECIS as u32,
                        CLIP_DEFAULT_PRECIS as u32,
                        ANTIALIASED_QUALITY as u32,
                        0,
                        face.as_ptr(),
                    );
                    let old = SelectObject(dc, font);
                    SetTextColor(dc, 0x00ff_ffff);
                    SetBkMode(dc, TRANSPARENT as i32);
                    let text = wide(&GetWindowLongPtrW(hwnd, GWLP_USERDATA).to_string());
                    DrawTextW(
                        dc,
                        text.as_ptr(),
                        -1,
                        &mut r,
                        DT_CENTER | DT_VCENTER | DT_SINGLELINE,
                    );
                    SelectObject(dc, old);
                    DeleteObject(font);
                    EndPaint(hwnd, &ps);
                    0
                }
                WM_MOUSEACTIVATE => MA_NOACTIVATE as LRESULT,
                _ => DefWindowProcW(hwnd, msg, wp, lp),
            }
        }
    }

    pub fn identify(secs: u32) {
        // SAFETY: Win32 calls on windows this thread creates, shows and destroys.
        std::thread::spawn(move || unsafe {
            SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2);
            let hinstance = GetModuleHandleW(null());
            let class = wide("myPresenterIdentify");
            let wc = WNDCLASSEXW {
                cbSize: size_of::<WNDCLASSEXW>() as u32,
                lpfnWndProc: Some(number),
                hInstance: hinstance,
                lpszClassName: class.as_ptr(),
                ..zeroed()
            };
            RegisterClassExW(&wc); // fails harmlessly when an earlier Identify registered it
            let title = wide("myPresenter - Identify displays");
            let mut made = Vec::new();
            for (i, m) in monitors().iter().enumerate() {
                // a square of a third of the height: readable from the back, most of the output still visible
                let side = m.rect[3] / 3;
                let hwnd = CreateWindowExW(
                    WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW | WS_EX_TOPMOST,
                    class.as_ptr(),
                    title.as_ptr(),
                    WS_POPUP,
                    m.rect[0] + (m.rect[2] - side) / 2,
                    m.rect[1] + (m.rect[3] - side) / 2,
                    side,
                    side,
                    null_mut(),
                    null_mut(),
                    hinstance,
                    null(),
                );
                if hwnd.is_null() {
                    continue;
                }
                SetWindowLongPtrW(hwnd, GWLP_USERDATA, i as isize + 1);
                ShowWindow(hwnd, SW_SHOWNOACTIVATE);
                made.push(hwnd);
            }
            SetTimer(null_mut(), 0, secs * 1000, None);
            let mut msg: MSG = zeroed();
            while GetMessageW(&mut msg, null_mut(), 0, 0) > 0 {
                if msg.message == WM_TIMER && msg.hwnd.is_null() {
                    break;
                }
                TranslateMessage(&msg);
                DispatchMessageW(&msg);
            }
            for hwnd in made {
                DestroyWindow(hwnd);
            }
        });
    }

    impl Drop for Outputs {
        fn drop(&mut self) {
            if let Some((thread, join)) = self.thread.take() {
                // SAFETY: posting to the window thread's queue.
                unsafe { PostThreadMessageW(thread, WM_QUIT, 0, 0) };
                join.join().ok();
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{Monitor, find};

    fn monitor(name: &str, id: &str, primary: bool) -> Monitor {
        Monitor {
            name: name.into(),
            id: id.into(),
            device: String::new(),
            rect: [0, 0, 1024, 768],
            primary,
        }
    }

    // A wrong match puts the output over the operator's screen during a service.
    #[test]
    fn matching_never_guesses_the_operator_monitor() {
        let list = [
            monitor("Generic PnP Monitor", r"\\?\DISPLAY#A", true),
            monitor("Generic PnP Monitor", r"\\?\DISPLAY#B", false),
        ];
        assert_eq!(
            find(&list, r"\\?\display#b").map(|m| m.id.as_str()),
            Some(r"\\?\DISPLAY#B")
        ); // id, any case
        assert_eq!(
            find(&list, "Generic PnP Monitor").map(|m| m.id.as_str()),
            Some(r"\\?\DISPLAY#B")
        ); // name: primary excluded
        let two = [
            monitor("Generic PnP Monitor", "1", false),
            monitor("Generic PnP Monitor", "2", false),
        ];
        assert!(find(&two, "Generic PnP Monitor").is_none()); // ambiguous name: no window
        assert!(find(&list, r"\\?\DISPLAY#C").is_none()); // unplugged
    }
}
