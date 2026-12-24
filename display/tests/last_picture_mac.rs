//! The last picture on a Mac, with real windows: this program starts itself as the engine, and ends it
//! without a chance to clean up. The process that keeps the pictures is this program once more. A picture
//! is on a screen for about two seconds: on an external one with the engine's own window, or else on the
//! main one without it. AppKit needs the main thread, so there is no test harness.

#[cfg(not(target_os = "macos"))]
fn main() {}

#[cfg(target_os = "macos")]
fn main() {
    use std::ffi::OsStr;
    let first = std::env::args_os().nth(1);
    match first.as_deref() {
        Some(a) if a == OsStr::new(display::hold::ASIDE) => display::hold::aside(),
        Some(a) if a == OsStr::new("engine") => display::run(mac::engine),
        _ => display::run(mac::test),
    }
}

#[cfg(target_os = "macos")]
mod mac {
    use objc2_core_foundation::CFRetained;
    use objc2_core_graphics::{CGMainDisplayID, CGWindowListCopyWindowInfo, CGWindowListOption};
    use objc2_foundation::{NSArray, NSDictionary, NSNumber, NSString};
    use std::io::{BufRead, BufReader, Write};
    use std::process::{Child, Command, Stdio};
    use std::sync::atomic::Ordering;
    use std::time::{Duration, Instant};

    struct Engine {
        child: Child,
        lines: std::io::Lines<BufReader<std::process::ChildStdout>>,
    }

    impl Engine {
        fn start(path: &str) -> (Engine, String) {
            let mut child = Command::new(std::env::current_exe().unwrap()).args(["engine", path])
                .env("MYPRESENTER_TEST_MAIN_SCREEN", "1")
                .stdin(Stdio::piped()).stdout(Stdio::piped()).spawn().unwrap();
            let lines = BufReader::new(child.stdout.take().unwrap()).lines();
            let mut e = Engine { child, lines };
            let first = e.answer();
            (e, first)
        }
        fn answer(&mut self) -> String {
            self.lines.next().expect("the engine ended").unwrap()
        }
        fn tell(&mut self, what: &str) {
            writeln!(self.child.stdin.as_mut().unwrap(), "{what}").unwrap();
            assert_eq!(self.answer(), what);
        }
    }

    pub fn engine() {
        let path = std::env::args().nth(2).unwrap();
        let (keeper, covered) = display::hold::Keeper::beside(path.as_ref());
        display::COVERED.store(covered, Ordering::Relaxed);
        let outside = display::monitors().into_iter().find(|m| !m.primary && !m.id.is_empty());
        let outputs = outside.map(|m| display::open(&[(m.id, 640, 360)]));
        let window = outputs.as_ref().and_then(|o| o.windows[0].as_ref()).filter(|w| w.screen() != 0);
        if let Some(w) = window {
            w.take_changed();
            w.reveal();
        }
        let screen = window.map_or_else(|| CGMainDisplayID(), display::Window::screen);
        println!("{covered} {}", window.is_some());
        for line in std::io::stdin().lines() {
            let line = line.unwrap();
            match line.as_str() {
                "picture" => keeper.keep(7, screen, 64, 36, &[20, 60, 90, 255].repeat(64 * 36), 256),
                "raise" => if let Some(w) = window { w.raise() },
                "close" => keeper.forget(7, screen),
                "end" => keeper.end(),
                other => panic!("{other}"),
            }
            println!("{line}");
        }
    }

    /// Windows of this program's processes from front to back: the process and the level of each.
    fn windows(ours: &[i64]) -> Vec<(i64, i64)> {
        let Some(list) = CGWindowListCopyWindowInfo(CGWindowListOption::OptionOnScreenOnly, 0) else { return vec![] };
        // SAFETY: a CFArray of CFDictionary with CFString keys is the same object as its Foundation class.
        let list = unsafe { &*(CFRetained::as_ptr(&list).as_ptr() as *const NSArray<NSDictionary<NSString>>) };
        let number = |d: &NSDictionary<NSString>, key: &str| {
            d.objectForKey(&NSString::from_str(key)).and_then(|n| n.downcast::<NSNumber>().ok()).map_or(0, |n| n.as_i64())
        };
        list.iter().map(|d| (number(&d, "kCGWindowOwnerPID"), number(&d, "kCGWindowLayer")))
            .filter(|(pid, _)| ours.contains(pid)).collect()
    }

    /// The process that keeps the pictures: it lives longer than the engine that started it.
    fn aside(path: &str) -> Option<i64> {
        let what = format!("{} {path}", display::hold::ASIDE.trim_start_matches('-')); // pgrep reads "--" as an option
        let found = Command::new("/usr/bin/pgrep").args(["-f", &what]).output().unwrap();
        assert!(found.stderr.is_empty(), "{}", String::from_utf8_lossy(&found.stderr));
        String::from_utf8_lossy(&found.stdout).lines().next()?.parse().ok()
    }

    fn wait(what: &str, is: impl Fn() -> bool) {
        let until = Instant::now() + Duration::from_secs(5);
        while !is() {
            assert!(Instant::now() < until, "{what}");
            std::thread::sleep(Duration::from_millis(20));
        }
    }

    pub fn test() {
        let path = format!("/tmp/mp-{}.sock", std::process::id());
        let (mut first, answer) = Engine::start(&path);
        let outside = answer.ends_with("true");
        assert!(answer.starts_with("false"), "nothing to keep yet: {answer}");
        first.tell("picture");
        wait("the second process runs", || aside(&path).is_some());
        let aside = aside(&path).unwrap();
        let kept = || windows(&[aside]).len() == 1;
        wait("the picture is kept", kept);
        let one = i64::from(first.child.id());
        if outside {
            wait("the engine's window is over it", || windows(&[aside, one]).first().is_some_and(|w| w.0 == one));
        }
        first.child.kill().unwrap();
        first.child.wait().unwrap();
        std::thread::sleep(Duration::from_millis(500));
        assert!(kept(), "the picture stays without the engine");

        let (mut second, answer) = Engine::start(&path);
        assert!(answer.starts_with("true"), "the new engine knows that a picture is up: {answer}");
        let two = i64::from(second.child.id());
        if outside {
            wait("the new window opens under the picture", || {
                let all = windows(&[aside, two]);
                all.len() == 2 && all[0].0 == aside
            });
        }
        second.tell("picture");
        second.tell("raise");
        if outside {
            wait("and comes to the front", || windows(&[aside, two]).first().is_some_and(|w| w.0 == two));
        }
        assert!(kept(), "one window for each screen");
        second.tell("close");
        wait("an output that closes leaves nothing on its screen", || windows(&[aside]).is_empty());
        second.tell("end");
        wait("the second process ends with the engine", || self::aside(&path).is_none());
        second.child.kill().unwrap();
        second.child.wait().unwrap();
        println!("last_picture_mac: ok, {}", if outside { "with an external screen" } else { "main screen only" });
        std::process::exit(0);
    }
}
