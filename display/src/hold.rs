//! The last picture of each output window, kept by the starter program. It lies directly under the
//! engine's window, so the screens show it at the moment that the engine stops, and until the engine
//! is back. Windows only: on a Mac the operator app starts the engine (docs/roadmap.md).
//!
//! The engine sends a picture with WM_COPYDATA: [`Header`], then rows of RGBA. The starter paints it
//! with GDI, so it needs no graphics device of its own and survives a driver that fails.

/// The parts of a message that both programs agree on.
#[derive(Clone, Copy, Debug, PartialEq)]
struct Header {
    output: u64,
    width: u32,
    height: u32,
}

const HEADER: usize = 16;
#[cfg(any(windows, test))]
const LARGEST: u32 = 16384;

impl Header {
    fn bytes(self) -> [u8; HEADER] {
        let mut b = [0; HEADER];
        b[..8].copy_from_slice(&self.output.to_le_bytes());
        b[8..12].copy_from_slice(&self.width.to_le_bytes());
        b[12..].copy_from_slice(&self.height.to_le_bytes());
        b
    }

    /// The header and its pixels; None for a message that is not one of ours. No pixels: the output closed.
    #[cfg(any(windows, test))]
    fn read(message: &[u8]) -> Option<(Header, &[u8])> {
        let (head, pixels) = message.split_at_checked(HEADER)?;
        let header = Header {
            output: u64::from_le_bytes(head[..8].try_into().ok()?),
            width: u32::from_le_bytes(head[8..12].try_into().ok()?),
            height: u32::from_le_bytes(head[12..].try_into().ok()?),
        };
        (header.width <= LARGEST && header.height <= LARGEST
            && pixels.len() == header.width as usize * header.height as usize * 4)
            .then_some((header, pixels))
    }
}

/// A message: the header, then the rows without the padding that a GPU copy has.
fn message(output: isize, width: u32, height: u32, rows: &[u8], row_bytes: usize) -> Vec<u8> {
    let line = width as usize * 4;
    let mut m = Vec::with_capacity(HEADER + line * height as usize);
    m.extend(Header { output: output as u64, width, height }.bytes());
    for row in rows.chunks(row_bytes.max(1)).take(height as usize) { m.extend(&row[..line]); }
    m
}

/// The engine's side: sends pictures to the starter.
pub struct Keeper {
    holder: isize,
    /// Outputs that closed. A picture still on its way must not bring them back.
    gone: std::sync::Mutex<std::collections::HashSet<isize>>,
}

impl Keeper {
    /// `holder`: what [`Holder::address`] gave the engine as an argument.
    pub fn new(holder: &str) -> Option<Self> {
        let holder = holder.parse().ok().filter(|&h| cfg!(windows) && h != 0)?;
        Some(Keeper { holder, gone: Default::default() })
    }

    /// Keeps this picture for an output window ([`crate::Window::id`]). Call it from a thread of its own.
    pub fn keep(&self, output: isize, width: u32, height: u32, rows: &[u8], row_bytes: usize) {
        let m = message(output, width, height, rows, row_bytes);
        let gone = self.gone.lock().expect("closed outputs");
        if !gone.contains(&output) { imp::send(self.holder, &m); }
    }

    /// The output closes on purpose: nothing stays on its monitor.
    pub fn forget(&self, output: isize) {
        let mut gone = self.gone.lock().expect("closed outputs");
        gone.insert(output);
        imp::send(self.holder, &message(output, 0, 0, &[], 1));
    }

    /// A new window can get the number of one that closed.
    pub fn opened(&self, output: isize) {
        self.gone.lock().expect("closed outputs").remove(&output);
    }
}

pub use imp::Holder;

#[cfg(not(windows))]
mod imp {
    pub struct Holder;
    impl Holder {
        pub fn start() -> Option<Holder> { None }
        pub fn address(&self) -> String { String::new() }
        pub fn accept(&self, _on: bool) {}
    }
    pub fn send(_holder: isize, _message: &[u8]) {}
}

#[cfg(windows)]
mod imp {
    use super::Header;
    use std::cell::RefCell;
    use std::mem::{size_of, zeroed};
    use std::ptr::{null, null_mut};
    use windows_sys::Win32::Foundation::{HWND, LPARAM, LRESULT, RECT, WPARAM};
    use windows_sys::Win32::Graphics::Gdi::{
        BI_BITFIELDS, BITMAPV4HEADER, BeginPaint, COLORONCOLOR, DIB_RGB_COLORS, EndPaint, InvalidateRect,
        PAINTSTRUCT, SRCCOPY, SetStretchBltMode, StretchDIBits, UpdateWindow,
    };
    use windows_sys::Win32::System::DataExchange::COPYDATASTRUCT;
    use windows_sys::Win32::System::LibraryLoader::GetModuleHandleW;
    use windows_sys::Win32::UI::HiDpi::{DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2, SetThreadDpiAwarenessContext};
    use windows_sys::Win32::UI::WindowsAndMessaging::{
        CreateWindowExW, DefWindowProcW, DispatchMessageW, GW_HWNDPREV, GetClassNameW, GetMessageW, GetWindow, GetWindowRect,
        IsWindowVisible, MA_NOACTIVATE, MSG, PostMessageW, RegisterClassExW, SMTO_ABORTIFHUNG, SW_HIDE,
        SWP_NOACTIVATE, SWP_SHOWWINDOW, SendMessageTimeoutW, SetCursor, SetTimer, SetWindowPos, ShowWindow, WM_APP,
        WM_CLOSE, WM_COPYDATA, WM_DISPLAYCHANGE, WM_ERASEBKGND, WM_MOUSEACTIVATE, WM_PAINT, WM_SETCURSOR, WM_TIMER,
        WNDCLASSEXW, WS_EX_NOACTIVATE, WS_EX_TOOLWINDOW, WS_EX_TOPMOST, WS_POPUP,
    };

    /// "mpHP": other programs may send WM_COPYDATA too.
    const PICTURE: usize = 0x6d70_4850;
    const WM_ACCEPT: u32 = WM_APP + 1;

    fn wide(s: &str) -> Vec<u16> {
        s.encode_utf16().chain(Some(0)).collect()
    }

    pub fn send(holder: isize, message: &[u8]) {
        let data = COPYDATASTRUCT {
            dwData: PICTURE,
            cbData: message.len() as u32,
            lpData: message.as_ptr() as *mut _,
        };
        // SAFETY: the call returns after the receiver has read the message, or after the time limit.
        unsafe {
            SendMessageTimeoutW(holder as HWND, WM_COPYDATA, 0, &data as *const _ as LPARAM,
                SMTO_ABORTIFHUNG, 1000, null_mut());
        }
    }

    /// The starter's side: one window per output, on a thread of its own.
    pub struct Holder(isize);

    impl Holder {
        pub fn start() -> Option<Holder> {
            let (tx, rx) = std::sync::mpsc::channel();
            std::thread::Builder::new().name("last pictures".into())
                // SAFETY: Win32 calls on windows that this thread creates and owns.
                .spawn(move || unsafe { run(tx) }).ok()?;
            rx.recv().ok().filter(|&h| h != 0).map(Holder)
        }

        /// For the engine's command line.
        pub fn address(&self) -> String {
            self.0.to_string()
        }

        /// Off: the engine is about to quit on purpose, so the pictures go and no new one comes.
        pub fn accept(&self, on: bool) {
            // SAFETY: a message to our own window.
            unsafe { SendMessageTimeoutW(self.0 as HWND, WM_ACCEPT, on as WPARAM, 0, SMTO_ABORTIFHUNG, 1000, null_mut()) };
        }
    }

    struct Cover {
        hwnd: HWND,
        output: HWND,
        rect: [i32; 4],
        shown: bool,
        width: u32,
        height: u32,
        pixels: Vec<u8>,
    }

    thread_local! {
        static COVERS: RefCell<Vec<Cover>> = const { RefCell::new(Vec::new()) };
        static ACCEPT: std::cell::Cell<bool> = const { std::cell::Cell::new(true) };
    }

    unsafe fn run(tx: std::sync::mpsc::Sender<isize>) {
        // SAFETY: plain Win32 calls; every handle used here was created on this thread.
        unsafe {
            SetThreadDpiAwarenessContext(DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2); // physical pixels
            let class = wide("myPresenterLastPicture");
            RegisterClassExW(&WNDCLASSEXW {
                cbSize: size_of::<WNDCLASSEXW>() as u32,
                lpfnWndProc: Some(proc),
                hInstance: GetModuleHandleW(null()),
                lpszClassName: class.as_ptr(),
                ..zeroed()
            });
            // Never shown: it receives the pictures, and the news of a display change.
            let receiver = window(&class);
            SetTimer(receiver, 1, 500, None);
            let _ = tx.send(receiver as isize);
            let mut msg: MSG = zeroed();
            while GetMessageW(&mut msg, null_mut(), 0, 0) > 0 {
                DispatchMessageW(&msg);
            }
        }
    }

    unsafe fn window(class: &[u16]) -> HWND {
        let title = wide("myPresenter last picture");
        // SAFETY: class and title end with a zero and live through the call.
        unsafe {
            CreateWindowExW(WS_EX_NOACTIVATE | WS_EX_TOOLWINDOW | WS_EX_TOPMOST, class.as_ptr(), title.as_ptr(),
                WS_POPUP, 0, 0, 1, 1, null_mut(), null_mut(), GetModuleHandleW(null()), null())
        }
    }

    /// Only the engine's output windows get a cover.
    unsafe fn is_output(hwnd: HWND) -> bool {
        let mut name = [0u16; 32];
        // SAFETY: name has the length given. A handle that is no window gives 0.
        let n = unsafe { GetClassNameW(hwnd, name.as_mut_ptr(), name.len() as i32) };
        String::from_utf16_lossy(&name[..n.max(0) as usize]) == "myPresenterOutput"
    }

    unsafe fn is_under(hwnd: HWND, output: HWND) -> bool {
        // SAFETY: questions about windows; a window that closes meanwhile ends the walk.
        unsafe {
            let mut at = GetWindow(hwnd, GW_HWNDPREV);
            while !at.is_null() && at != output { at = GetWindow(at, GW_HWNDPREV); }
            !at.is_null()
        }
    }

    /// Directly under the engine's window. A picture over the output would hold the screens while the show
    /// goes on, and no picture is better than that.
    unsafe fn place(hwnd: HWND, output: HWND, [x, y, cx, cy]: [i32; 4]) {
        // SAFETY: calls on a window of this thread.
        unsafe {
            for _ in 0..2 {
                SetWindowPos(hwnd, output, x, y, cx, cy, SWP_NOACTIVATE | SWP_SHOWWINDOW);
                if is_under(hwnd, output) { return; }
            }
            hide(|c| c.hwnd == hwnd);
        }
    }

    /// Other programs can change the order of the windows too.
    unsafe fn check_places() {
        let shown: Vec<_> = COVERS.with_borrow(|all| all.iter().filter(|c| c.shown).map(|c| (c.hwnd, c.output, c.rect)).collect());
        for (hwnd, output, rect) in shown {
            // SAFETY: as above. Without its output a picture stays: the engine stopped.
            unsafe { if is_output(output) && !is_under(hwnd, output) { place(hwnd, output, rect); } }
        }
    }

    /// Shows or replaces the picture under one output. The borrow ends before each call that can send a
    /// message back to this thread.
    unsafe fn keep(message: &[u8]) {
        let Some((header, pixels)) = Header::read(message) else { return };
        let output = header.output as isize as HWND;
        // SAFETY: Win32 calls on windows of this thread, and questions about the engine's window.
        unsafe {
            let mut r: RECT = zeroed();
            let open = !pixels.is_empty() && ACCEPT.get() && is_output(output) && IsWindowVisible(output) != 0
                && GetWindowRect(output, &mut r) != 0;
            if !open {
                hide(|c| c.output == output);
                return;
            }
            let rect = [r.left, r.top, r.right - r.left, r.bottom - r.top];
            // The engine starts again with new windows at the same place.
            let at = COVERS.with_borrow(|all| all.iter().position(|c| c.output == output)
                .or_else(|| all.iter().position(|c| c.rect == rect)).or_else(|| all.iter().position(|c| !c.shown)));
            let at = match at {
                Some(at) => at,
                None => {
                    let hwnd = window(&wide("myPresenterLastPicture"));
                    if hwnd.is_null() { return; }
                    COVERS.with_borrow_mut(|all| {
                        all.push(Cover { hwnd, output, rect, shown: false, width: 0, height: 0, pixels: Vec::new() });
                        all.len() - 1
                    })
                }
            };
            let hwnd = COVERS.with_borrow_mut(|all| {
                let c = &mut all[at];
                (c.output, c.rect, c.shown, c.width, c.height) = (output, rect, true, header.width, header.height);
                c.pixels.clear();
                c.pixels.extend_from_slice(pixels);
                c.hwnd
            });
            place(hwnd, output, rect);
            InvalidateRect(hwnd, null(), 0);
            UpdateWindow(hwnd);
        }
    }

    unsafe fn hide(which: impl Fn(&Cover) -> bool) {
        let gone: Vec<HWND> = COVERS.with_borrow_mut(|all| all.iter_mut().filter(|c| which(c)).map(|c| {
            (c.shown, c.pixels) = (false, Vec::new());
            c.hwnd
        }).collect());
        // SAFETY: windows of this thread.
        for hwnd in gone { unsafe { ShowWindow(hwnd, SW_HIDE) }; }
    }

    unsafe fn paint(hwnd: HWND) {
        // SAFETY: BeginPaint and EndPaint come in a pair; the pixels have the size that the header names.
        unsafe {
            let mut ps: PAINTSTRUCT = zeroed();
            let dc = BeginPaint(hwnd, &mut ps);
            COVERS.with_borrow(|all| {
                let Some(c) = all.iter().find(|c| c.hwnd == hwnd && !c.pixels.is_empty()) else { return };
                let info = BITMAPV4HEADER {
                    bV4Size: size_of::<BITMAPV4HEADER>() as u32,
                    bV4Width: c.width as i32,
                    bV4Height: -(c.height as i32), // the first row is the top
                    bV4Planes: 1,
                    bV4BitCount: 32,
                    bV4V4Compression: BI_BITFIELDS,
                    bV4RedMask: 0x0000_00ff,
                    bV4GreenMask: 0x0000_ff00,
                    bV4BlueMask: 0x00ff_0000,
                    ..zeroed()
                };
                SetStretchBltMode(dc, COLORONCOLOR);
                StretchDIBits(dc, 0, 0, c.rect[2], c.rect[3], 0, 0, c.width as i32, c.height as i32,
                    c.pixels.as_ptr().cast(), (&raw const info).cast(), DIB_RGB_COLORS, SRCCOPY);
            });
            EndPaint(hwnd, &ps);
        }
    }

    unsafe extern "system" fn proc(hwnd: HWND, msg: u32, wp: WPARAM, lp: LPARAM) -> LRESULT {
        // SAFETY: standard window procedure calls on our own windows; WM_COPYDATA's memory is valid
        // during the message.
        unsafe {
            match msg {
                WM_COPYDATA => {
                    let data = &*(lp as *const COPYDATASTRUCT);
                    if data.dwData != PICTURE || data.lpData.is_null() { return 0; }
                    keep(std::slice::from_raw_parts(data.lpData.cast(), data.cbData as usize));
                    1
                }
                WM_ACCEPT => {
                    ACCEPT.set(wp != 0);
                    if wp == 0 { hide(|_| true); }
                    1
                }
                // A monitor came, went or changed: the engine moves its windows and sends the pictures again.
                WM_DISPLAYCHANGE => {
                    PostMessageW(hwnd, WM_APP, 0, 0);
                    DefWindowProcW(hwnd, msg, wp, lp)
                }
                WM_APP => {
                    hide(|c| c.hwnd == hwnd);
                    0
                }
                WM_TIMER => {
                    check_places();
                    0
                }
                WM_PAINT => {
                    paint(hwnd);
                    0
                }
                WM_ERASEBKGND => 1,
                WM_MOUSEACTIVATE => MA_NOACTIVATE as LRESULT,
                WM_SETCURSOR => {
                    SetCursor(null_mut()); // no pointer on the projector
                    1
                }
                WM_CLOSE => 0,
                _ => DefWindowProcW(hwnd, msg, wp, lp),
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_message_carries_the_rows_without_padding() {
        let rows = [1, 2, 3, 4, 5, 6, 7, 8, 0, 0, 0, 0, 9, 10, 11, 12, 13, 14, 15, 16, 0, 0, 0, 0];
        let m = message(-7, 2, 2, &rows, 12);
        let (header, pixels) = Header::read(&m).expect("a picture");
        assert_eq!(header, Header { output: -7isize as u64, width: 2, height: 2 });
        assert_eq!(pixels, (1..=16).collect::<Vec<u8>>());
        let closed = message(-7, 0, 0, &[], 1);
        assert_eq!(Header::read(&closed).expect("closed").1, &[] as &[u8]);
    }

    #[test]
    fn a_message_with_a_wrong_size_is_refused() {
        let m = message(7, 2, 2, &[0; 16], 8);
        assert!(Header::read(&m[..m.len() - 1]).is_none());
        assert!(Header::read(&m[..10]).is_none());
        assert!(Header::read(&Header { output: 7, width: u32::MAX, height: 0 }.bytes()).is_none());
    }
}
