//! The last picture stays under the output window and shows when the engine's process ends. Windows only:
//! this program starts itself as the engine, and ends it without a chance to clean up. It needs a
//! signed-in user, or Wine with its display driver off (Drivers\Graphics=null): X11 orders windows itself.
#![cfg(windows)]

use display::hold::{Holder, Keeper};
use std::io::{BufRead, BufReader, Write};
use std::process::{Child, Command, Stdio};
use std::time::Duration;
use windows_sys::Win32::Foundation::HWND;
use windows_sys::Win32::Graphics::Gdi::{GetDC, GetPixel, ReleaseDC};
use windows_sys::Win32::UI::WindowsAndMessaging::*;

const RED: [u8; 4] = [200, 30, 10, 255];
const BLUE: [u8; 4] = [10, 40, 220, 255];

struct Engine {
    child: Child,
    lines: std::io::Lines<BufReader<std::process::ChildStdout>>,
    output: HWND,
}

impl Engine {
    fn start(holder: &Holder, covered: bool) -> Engine {
        let mut child = Command::new(std::env::current_exe().unwrap())
            .args(["--exact", "engine", "--nocapture", "--test-threads=1"])
            .env("HOLD", holder.address()).env("COVERED", if covered { "1" } else { "0" })
            .stdin(Stdio::piped()).stdout(Stdio::piped()).spawn().unwrap();
        let lines = BufReader::new(child.stdout.take().unwrap()).lines();
        let mut e = Engine { child, lines, output: std::ptr::null_mut() };
        e.output = e.answer().parse::<isize>().unwrap() as HWND;
        e
    }

    /// The next line that the engine wrote for us; the test harness writes to the same stream.
    fn answer(&mut self) -> String {
        loop {
            let line = self.lines.next().expect("the engine ended").unwrap();
            if let Some((_, a)) = line.split_once("engine: ") { return a.to_owned(); }
        }
    }

    fn tell(&mut self, what: &str) {
        writeln!(self.child.stdin.as_mut().unwrap(), "{what}").unwrap();
        if what != "crash" { self.answer(); } else { self.child.wait().unwrap(); }
        std::thread::sleep(Duration::from_millis(100));
    }
}

/// Not a test of its own: the process that the test below starts.
#[test]
fn engine() {
    let Ok(holder) = std::env::var("HOLD") else { return };
    display::COVERED.store(std::env::var("COVERED").as_deref() == Ok("1"), std::sync::atomic::Ordering::Relaxed);
    let m = display::monitors().into_iter().next().expect("a monitor");
    let outputs = display::open(&[(m.id.clone(), 640, 360)]);
    let window = outputs.windows[0].as_ref().expect("an output window");
    if window.monitor().is_none() {
        // A build machine without a signed-in user has one stand-in monitor, which no output takes.
        // SAFETY: our own window.
        unsafe {
            SetWindowPos(window.id() as HWND, std::ptr::null_mut(), 0, 0, 0, 0,
                SWP_NOACTIVATE | SWP_NOMOVE | SWP_NOSIZE | SWP_NOZORDER | SWP_SHOWWINDOW)
        };
    }
    let keeper = Keeper::new(&holder).expect("the starter's window");
    println!("engine: {}", window.id());
    for line in std::io::stdin().lines() {
        let picture = |c: [u8; 4]| keeper.keep(window.id(), 0, 64, 36, &c.repeat(64 * 36), 256);
        match line.unwrap().as_str() {
            "red" => picture(RED),
            "blue" => picture(BLUE),
            "raise" => window.raise(),
            "close" => keeper.forget(window.id(), 0),
            "crash" => std::process::abort(),
            other => panic!("{other}"),
        }
        println!("engine: done");
    }
}

fn cover() -> Option<HWND> {
    let class: Vec<u16> = "myPresenterLastPicture\0".encode_utf16().collect();
    let mut at = std::ptr::null_mut();
    loop {
        // SAFETY: class ends with a zero.
        at = unsafe { FindWindowExW(std::ptr::null_mut(), at, class.as_ptr(), std::ptr::null()) };
        if at.is_null() { return None; }
        if unsafe { IsWindowVisible(at) } != 0 { return Some(at); }
    }
}

fn above(a: HWND, b: HWND) -> bool {
    let mut at = a;
    while !at.is_null() {
        if at == b { return true; }
        // SAFETY: a question about a window.
        at = unsafe { GetWindow(at, GW_HWNDNEXT) };
    }
    false
}

/// What a window shows in the middle, as red, green and blue.
fn colour(hwnd: HWND) -> [u8; 3] {
    // SAFETY: the device context is released.
    unsafe {
        let mut r = std::mem::zeroed();
        GetClientRect(hwnd, &mut r);
        let dc = GetDC(hwnd);
        let c = GetPixel(dc, r.right / 2, r.bottom / 2);
        ReleaseDC(hwnd, dc);
        [c as u8, (c >> 8) as u8, (c >> 16) as u8]
    }
}

fn topmost(hwnd: HWND) -> bool {
    unsafe { GetWindowLongPtrW(hwnd, GWL_EXSTYLE) as u32 & WS_EX_TOPMOST != 0 }
}

#[test]
fn the_last_picture_stays_until_the_next_engine_has_drawn() {
    if std::env::var("HOLD").is_ok() { return; }
    let holder = Holder::start().expect("the window that keeps the pictures");
    let mut first = Engine::start(&holder, false);
    if unsafe { IsWindowVisible(first.output) } == 0 {
        eprintln!("not tested: nobody is signed in here, so Windows shows no windows");
        first.tell("crash");
        return;
    }
    assert!(cover().is_none(), "nothing to keep yet");
    first.tell("red");
    let kept = cover().expect("the picture is kept");
    assert!(above(first.output, kept), "directly under the output");
    assert!(topmost(first.output) && topmost(kept), "above other programs: {} {}", topmost(first.output), topmost(kept));
    first.tell("blue");
    assert_eq!(cover(), Some(kept), "one window per output");
    first.tell("crash");
    assert_eq!(cover(), Some(kept), "the picture stays without the engine");
    assert_eq!(colour(kept), BLUE[..3], "and it is the last one");

    let mut second = Engine::start(&holder, true);
    assert!(above(kept, second.output), "the new engine opens under the picture");
    second.tell("raise");
    assert!(above(second.output, kept) && topmost(second.output), "and comes to the front");
    second.tell("red");
    assert_eq!(cover(), Some(kept), "the same place uses the same window");
    second.tell("close");
    assert!(cover().is_none(), "an output that closes leaves nothing on its monitor");
    second.tell("red");
    assert!(cover().is_none(), "also when a picture arrives late");
    second.tell("crash");

    let mut third = Engine::start(&holder, false);
    third.tell("red");
    holder.accept(false);
    third.tell("blue");
    assert!(cover().is_none(), "nothing stays when the app quits");
    third.tell("crash");
    assert!(cover().is_none());
}
