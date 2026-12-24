//! The last pictures on a Mac. No program there watches the engine from start to end: the operator app
//! can close while the show goes on. So the engine starts a second process of itself ([`ASIDE`]), which
//! only shows pictures. It ends when the engine quits on purpose, and soon after a crash if no new engine
//! comes.
//!
//! A new connection first gets one byte: 1 when a picture is up now. After that only the engine talks.

#[cfg(any(target_os = "macos", test))]
use super::{HEADER, Header};
use std::io::{Read, Write};
#[cfg(any(target_os = "macos", test))]
use std::{io::ErrorKind, os::unix::net::UnixListener};
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};
use std::sync::Mutex;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant};

/// The first argument of the process that shows the pictures. The second is its socket.
#[cfg(target_os = "macos")]
pub const ASIDE: &str = "--last-pictures";
/// The operator app starts the engine again within seconds. A picture that nobody can take away must not
/// stay on a projector.
#[cfg(target_os = "macos")]
const PATIENCE: Duration = Duration::from_secs(60);
#[cfg(any(target_os = "macos", test))]
const FIRST: Duration = Duration::from_secs(10);
/// A new engine that has not sent a picture for a screen by now does not use that screen any more.
#[cfg(target_os = "macos")]
const TAKEOVER: Duration = Duration::from_secs(30);

/// The engine's end.
pub struct Link {
    path: PathBuf,
    stream: Mutex<Option<UnixStream>>,
    /// The other process did not answer, so its pictures are given up until the next start.
    lost: AtomicBool,
}

fn greet(path: &Path) -> Option<(UnixStream, bool)> {
    let mut s = UnixStream::connect(path).ok()?;
    s.set_read_timeout(Some(Duration::from_millis(500))).ok()?;
    s.set_write_timeout(Some(Duration::from_secs(1))).ok()?;
    let mut shown = [0];
    s.read_exact(&mut shown).ok()?;
    Some((s, shown[0] == 1))
}

impl Link {
    pub fn new(path: &Path) -> (Link, bool) {
        let (stream, covered) = greet(path).map_or((None, false), |(s, covered)| (Some(s), covered));
        let lost = stream.is_none() && !start(path);
        (Link { path: path.to_owned(), stream: Mutex::new(stream), lost: AtomicBool::new(lost) }, covered)
    }

    /// Waits for a process that has just started. Only the thread that sends the pictures calls it.
    pub fn ready(&self) {
        if self.lost.load(Ordering::Relaxed) || self.stream.lock().expect("last pictures").is_some() { return; }
        let until = Instant::now() + Duration::from_secs(3);
        loop {
            if let Some((s, _)) = greet(&self.path) {
                *self.stream.lock().expect("last pictures") = Some(s);
                return;
            }
            if Instant::now() > until { break; }
            std::thread::sleep(Duration::from_millis(50));
        }
        self.lost.store(true, Ordering::Relaxed);
        eprintln!("last pictures: no answer, so a crash of the engine leaves the screens empty");
    }

    pub fn send(&self, message: &[u8]) {
        let mut stream = self.stream.lock().expect("last pictures");
        // Half a message would be read as something else: the next one takes a new connection.
        if stream.as_mut().is_some_and(|s| s.write_all(message).is_err()) { *stream = None; }
    }
}

#[cfg(target_os = "macos")]
fn start(path: &Path) -> bool {
    use std::os::unix::process::CommandExt;
    use std::process::{Command, Stdio};
    let started = std::env::current_exe().and_then(|exe| {
        Command::new(exe).arg(ASIDE).arg(path).process_group(0)
            .stdin(Stdio::null()).stdout(Stdio::null()).stderr(Stdio::null()).spawn()
    });
    if let Err(e) = &started { eprintln!("last pictures: {e}"); }
    started.is_ok()
}

#[cfg(not(target_os = "macos"))]
fn start(_path: &Path) -> bool {
    false
}

/// Where the pictures go: windows on a Mac, a list in the tests.
#[cfg(any(target_os = "macos", test))]
pub(crate) trait Screens {
    fn show(&mut self, header: Header, pixels: Vec<u8>);
    /// Without an output: whatever is on that screen.
    fn hide(&mut self, output: Option<u64>, screen: u32);
    /// The screens that have a picture.
    fn shown(&mut self) -> Vec<u32>;
}

/// Follows one engine after the other until one says goodbye, or none comes back.
#[cfg(any(target_os = "macos", test))]
fn serve(listener: &UnixListener, screens: &mut dyn Screens, patience: Duration, takeover: Duration) -> std::io::Result<()> {
    listener.set_nonblocking(true)?;
    let mut until = Instant::now() + FIRST;
    loop {
        match listener.accept() {
            Ok((engine, _)) => {
                engine.set_nonblocking(false)?;
                let goodbye = follow(engine, screens, takeover).unwrap_or(false);
                if goodbye || screens.shown().is_empty() { break; }
                until = Instant::now() + patience;
            }
            Err(_) if Instant::now() < until => std::thread::sleep(Duration::from_millis(20)),
            Err(_) => break,
        }
    }
    for screen in screens.shown() { screens.hide(None, screen); }
    Ok(())
}

/// True: the engine quits on purpose. False or an error: it is gone.
#[cfg(any(target_os = "macos", test))]
fn follow(mut engine: UnixStream, screens: &mut dyn Screens, takeover: Duration) -> std::io::Result<bool> {
    let (since, mut old) = (Instant::now(), screens.shown());
    engine.write_all(&[u8::from(!old.is_empty())])?;
    let mut head = [0; HEADER];
    loop {
        if since.elapsed() > takeover {
            for screen in old.drain(..) { screens.hide(None, screen); }
        }
        // Until the old pictures are gone, look at the clock from time to time.
        engine.set_read_timeout((!old.is_empty()).then_some(Duration::from_millis(200)))?;
        match engine.read(&mut head[..1]) {
            Err(e) if matches!(e.kind(), ErrorKind::WouldBlock | ErrorKind::TimedOut | ErrorKind::Interrupted) => continue,
            other => if other? == 0 { return Ok(false); }
        }
        engine.set_read_timeout(Some(Duration::from_secs(5)))?;
        engine.read_exact(&mut head[1..])?;
        let Some(header) = Header::parse(&head) else { return Ok(false) };
        old.retain(|&screen| screen != header.screen);
        match header.pixels() {
            0 if header.output == 0 => return Ok(true),
            0 => screens.hide(Some(header.output), header.screen),
            n => {
                let mut pixels = vec![0; n];
                engine.read_exact(&mut pixels)?;
                screens.show(header, pixels);
            }
        }
    }
}

/// The whole life of the second process. Call it from the main thread, before anything else.
#[cfg(target_os = "macos")]
pub fn aside() {
    crate::macos::run(|| {
        let Some(path) = std::env::args_os().nth(2).map(PathBuf::from) else { return };
        // Only a process that nobody answers from leaves its socket behind: `Link::new` asked first.
        let _ = std::fs::remove_file(&path);
        let served = UnixListener::bind(&path)
            .and_then(|listener| serve(&listener, &mut crate::macos::Covers, PATIENCE, TAKEOVER));
        if served.is_ok() { let _ = std::fs::remove_file(&path); }
    });
}

#[cfg(test)]
mod tests {
    use super::super::Keeper;
    use super::*;
    use std::sync::Arc;

    #[derive(Clone, Default)]
    struct List(Arc<Mutex<Vec<(Header, Vec<u8>)>>>);

    impl Screens for List {
        fn show(&mut self, header: Header, pixels: Vec<u8>) {
            let mut all = self.0.lock().unwrap();
            all.retain(|(h, _)| h.screen != header.screen);
            all.push((header, pixels));
        }
        fn hide(&mut self, output: Option<u64>, screen: u32) {
            self.0.lock().unwrap().retain(|(h, _)| h.screen != screen || output.is_some_and(|o| o != h.output));
        }
        fn shown(&mut self) -> Vec<u32> { self.0.lock().unwrap().iter().map(|(h, _)| h.screen).collect() }
    }

    impl List {
        fn wait(&self, what: &str, is: impl Fn(&[(Header, Vec<u8>)]) -> bool) {
            let until = Instant::now() + Duration::from_secs(5);
            while !is(&self.0.lock().unwrap()) {
                assert!(Instant::now() < until, "{what}: {:?}", self.0.lock().unwrap().iter().map(|(h, _)| *h).collect::<Vec<_>>());
                std::thread::sleep(Duration::from_millis(5));
            }
        }
    }

    const LONG: Duration = Duration::from_secs(30);

    fn holder(name: &str, patience: Duration, takeover: Duration) -> (PathBuf, List, std::thread::JoinHandle<()>) {
        let path = std::env::temp_dir().join(format!("mp-{}-{name}", std::process::id()));
        let _ = std::fs::remove_file(&path);
        let (listener, list) = (UnixListener::bind(&path).unwrap(), List::default());
        let mut screens = list.clone();
        let served = std::thread::spawn(move || serve(&listener, &mut screens, patience, takeover).unwrap());
        (path, list, served)
    }

    #[test]
    fn a_picture_stays_after_a_crash_until_the_new_engine_replaces_it() {
        let (path, list, served) = holder("crash", LONG, LONG);
        let (engine, covered) = Keeper::beside(&path);
        assert!(!covered);
        let rows = [1, 2, 3, 4, 5, 6, 7, 8, 0, 0, 0, 0];
        engine.keep(70, 5, 2, 1, &rows, 12);
        engine.keep(71, 6, 1, 1, &[9, 9, 9, 9], 4);
        list.wait("two pictures", |all| all.len() == 2);
        assert_eq!(list.0.lock().unwrap()[0].1, rows[..8]);
        engine.forget(71, 6); // that output closed
        engine.keep(71, 6, 1, 1, &[9, 9, 9, 9], 4); // and a late picture does not bring it back
        list.wait("one picture", |all| all.len() == 1);
        drop(engine); // the connection ends without a goodbye

        let (engine, covered) = Keeper::beside(&path);
        assert!(covered, "the new engine opens its windows under the picture");
        engine.keep(90, 5, 1, 1, &[1, 1, 1, 1], 4);
        list.wait("the picture of the new engine", |all| all.len() == 1 && all[0].0.output == 90);
        engine.end();
        served.join().unwrap();
        assert!(list.0.lock().unwrap().is_empty(), "the screens go dark with the engine");
        engine.keep(90, 5, 1, 1, &[1, 1, 1, 1], 4);
        std::fs::remove_file(path).unwrap();
    }

    #[test]
    fn a_picture_goes_when_no_engine_comes_back() {
        let (path, list, served) = holder("alone", Duration::from_millis(300), LONG);
        let (engine, _) = Keeper::beside(&path);
        engine.keep(70, 5, 1, 1, &[9, 9, 9, 9], 4);
        list.wait("a picture", |all| all.len() == 1);
        drop(engine);
        served.join().unwrap();
        assert!(list.0.lock().unwrap().is_empty());
        std::fs::remove_file(path).unwrap();
    }

    #[test]
    fn a_screen_that_the_new_engine_does_not_use_goes_dark() {
        let (path, list, served) = holder("unused", LONG, Duration::from_millis(400));
        let (engine, _) = Keeper::beside(&path);
        engine.keep(70, 5, 1, 1, &[9, 9, 9, 9], 4);
        engine.keep(71, 6, 1, 1, &[9, 9, 9, 9], 4);
        list.wait("two pictures", |all| all.len() == 2);
        drop(engine);
        let (engine, _) = Keeper::beside(&path);
        engine.keep(90, 5, 1, 1, &[1, 1, 1, 1], 4);
        list.wait("only the screen in use", |all| all.len() == 1 && all[0].0.output == 90);
        engine.end();
        served.join().unwrap();
        std::fs::remove_file(path).unwrap();
    }

    #[test]
    fn an_engine_without_a_picture_leaves_nothing_behind() {
        let (path, _, served) = holder("empty", LONG, LONG);
        drop(Keeper::beside(&path));
        served.join().unwrap();
        std::fs::remove_file(path).unwrap();
    }

    #[test]
    fn a_message_that_is_not_ours_ends_the_connection() {
        let (path, list, served) = holder("strange", LONG, LONG);
        let (mut s, _) = greet(&path).unwrap();
        s.write_all(&[255; HEADER]).unwrap();
        served.join().unwrap();
        assert!(list.0.lock().unwrap().is_empty());
        std::fs::remove_file(path).unwrap();
    }
}
