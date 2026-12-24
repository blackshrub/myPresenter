//! Keeps the last picture of each display output with another program (display::hold), so the screens
//! show it when the engine stops and until it is back.

use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::sync::{Arc, OnceLock, mpsc};
use std::time::{Duration, Instant};

struct Keep {
    keeper: Arc<display::hold::Keeper>,
    queue: mpsc::Sender<Picture>,
    /// Copies that the GPU or the sending thread still has.
    busy: Arc<AtomicUsize>,
    /// One output a frame: three copies at once make a frame twice as long.
    copied: AtomicBool,
}

struct Picture {
    output: isize,
    screen: u32,
    behind: [u8; 3],
    kept: Arc<renderer::Kept>,
}

static KEEP: OnceLock<Keep> = OnceLock::new();

/// `holder`: --hold from the starter. `covered`: it shows a picture now, because the engine crashed.
#[cfg(windows)]
pub fn start(holder: &str, covered: bool) {
    if let Some(keeper) = display::hold::Keeper::new(holder) { run(keeper, covered); }
}

/// On a Mac a second process of the engine keeps them. It is still there after a crash.
#[cfg(target_os = "macos")]
pub fn start(data: &std::path::Path) {
    let (keeper, covered) = display::hold::Keeper::beside(&data.join("pictures.sock"));
    run(keeper, covered);
}

/// The engine quits on purpose: the screens go dark with it. On Windows the starter does this.
pub fn end() {
    if let Some(k) = KEEP.get() { k.keeper.end(); }
}

#[cfg_attr(not(any(windows, target_os = "macos")), allow(dead_code))]
fn run(keeper: display::hold::Keeper, covered: bool) {
    let keeper = Arc::new(keeper);
    let (queue, pictures) = mpsc::channel::<Picture>();
    let busy = Arc::new(AtomicUsize::new(0));
    let (to, left) = (keeper.clone(), busy.clone());
    let sender = std::thread::Builder::new().name("last pictures".into()).spawn(move || {
        for Picture { output, screen, behind, kept } in pictures {
            kept.read(|rows| {
                let line = renderer::padded_row(kept.width) as usize;
                match behind {
                    [0, 0, 0] => to.keep(output, screen, kept.width, kept.height, rows, line),
                    colour => to.keep(output, screen, kept.width, kept.height, &over(rows, colour), line),
                }
            });
            left.fetch_sub(1, Ordering::Release);
        }
    });
    if sender.is_ok() && KEEP.set(Keep { keeper, queue, busy, copied: AtomicBool::new(false) }).is_ok() {
        display::COVERED.store(covered, Ordering::Relaxed);
    }
}

/// The picture as a monitor shows it: with the key colour of a video switcher where it is transparent.
fn over(rows: &[u8], behind: [u8; 3]) -> Vec<u8> {
    let mut rows = rows.to_vec();
    for p in rows.chunks_exact_mut(4) {
        let left = 255 - u16::from(p[3]);
        for (c, b) in p.iter_mut().zip(behind) { *c = c.saturating_add((u16::from(b) * left / 255) as u8); }
    }
    rows
}

/// Once a frame: copies that the GPU finished go to the starter, also while nothing is drawn.
pub fn poll(r: &renderer::Renderer) {
    let Some(k) = KEEP.get() else { return };
    k.copied.store(false, Ordering::Relaxed);
    if k.busy.load(Ordering::Acquire) > 0 { r.poll(); }
}

/// One output window. Dropping it says that the output closed, so nothing stays on its monitor.
pub struct Held {
    output: isize,
    screen: u32,
    due: Due,
    /// Opened under the last picture; comes to the front with its first finished picture.
    under: Option<Instant>,
}

/// A slide that never gets ready must not leave the old picture up for good.
const COVER_AT_MOST: Duration = Duration::from_secs(5);

impl Held {
    pub fn new(window: &display::Window) -> Option<Held> {
        let keep = KEEP.get()?;
        let (output, screen) = (window.id(), window.screen());
        keep.keeper.opened(output, screen);
        let under = display::COVERED.load(Ordering::Relaxed).then(Instant::now);
        Some(Held { output, screen, due: Due::default(), under })
    }

    /// After the output was presented, or left as it is.
    pub fn frame(&mut self, r: &renderer::Renderer, out: &renderer::Output, window: &display::Window, now: f64, f: Frame) {
        if let Some(since) = self.under && (f.presented && f.settled || since.elapsed() > COVER_AT_MOST) {
            window.raise();
            self.under = None;
            display::COVERED.store(false, Ordering::Relaxed);
        }
        let Some(k) = KEEP.get() else { return };
        let screen = window.screen();
        if screen != self.screen {
            // A Mac's window left its screen: the monitor went, or the operator window is there now.
            k.keeper.forget(self.output, self.screen);
            k.keeper.opened(self.output, screen);
            self.screen = screen;
            self.due.again();
        }
        if !self.due.tick(now, f) { return; }
        if k.copied.swap(true, Ordering::Relaxed) { return self.due.again(); }
        k.busy.fetch_add(1, Ordering::AcqRel);
        let (output, behind, queue) = (self.output, f.behind, k.queue.clone());
        if !r.keep(out, move |kept| { let _ = queue.send(Picture { output, screen, behind, kept }); }) {
            k.busy.fetch_sub(1, Ordering::AcqRel);
            self.due.again();
        }
    }
}

impl Drop for Held {
    fn drop(&mut self) {
        if let Some(k) = KEEP.get() { k.keeper.forget(self.output, self.screen); }
    }
}

#[derive(Clone, Copy, Default)]
pub struct Frame {
    /// The output shows something else than one frame ago.
    pub presented: bool,
    /// Nothing on it moves by itself.
    pub still: bool,
    /// No slide is on its way in: its media is there and its transition is over.
    pub settled: bool,
    /// The operator changed what is on air, or the monitor changed.
    pub taken: bool,
    /// The colour behind the lyrics, for a video switcher.
    pub behind: [u8; 3],
}

/// When a picture is worth copying: soon after each change, and every two seconds while it moves.
#[derive(Default)]
struct Due {
    stale: bool,
    at: f64,
    last: f64,
}

const MOVING: f64 = 2.0;
/// A clock on the Stage output changes every second, a stopwatch faster.
const CHANGING: f64 = 0.25;

impl Due {
    fn tick(&mut self, now: f64, f: Frame) -> bool {
        self.stale |= f.presented;
        if f.taken { self.at = now; }
        if !f.settled {
            self.at = now; // the finished slide is copied at once
            return false;
        }
        if f.presented && f.still { self.at = self.at.min(self.last + CHANGING); }
        if !self.stale || now < self.at { return false; }
        (self.stale, self.at, self.last) = (false, now + MOVING, now);
        true
    }

    fn again(&mut self) {
        (self.stale, self.at) = (true, self.last);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn copies(frames: usize, from: usize, due: &mut Due, f: impl Fn(usize) -> Frame) -> Vec<usize> {
        (from..from + frames).filter(|&n| due.tick(n as f64 / 60.0, f(n))).collect()
    }
    const REST: Frame = Frame { presented: false, still: true, settled: true, taken: false, behind: [0; 3] };

    #[test]
    fn a_new_slide_is_copied_when_its_transition_ends() {
        let mut due = Due::default();
        let at = copies(120, 0, &mut due, |n| Frame { presented: n < 25, settled: n >= 24, taken: n == 0, ..REST });
        assert_eq!(at, [24]);
        // and it is not copied again while nothing changes
        assert!(copies(600, 120, &mut due, |_| REST).is_empty());
        // a cut straight to the next slide
        assert_eq!(copies(60, 720, &mut due, |n| Frame { presented: n == 730, taken: n == 730, ..REST }), [730]);
    }

    #[test]
    fn a_moving_picture_is_copied_every_two_seconds_and_when_a_slide_cuts_in() {
        let mut due = Due::default();
        let moving = Frame { presented: true, still: false, ..REST };
        let at = copies(300, 0, &mut due, |n| Frame { taken: n == 30, ..moving });
        assert_eq!(at, [0, 30, 150, 270]);
        // the picture after the movement stopped
        assert_eq!(copies(60, 300, &mut due, |n| Frame { presented: n == 300, ..REST }), [300]);
    }

    #[test]
    fn a_copy_shows_the_output_and_waits_for_nobody() {
        let mut r = renderer::Renderer::new(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
        let mut out = r.output(100, 40); // rows with padding
        let draw = |r: &mut renderer::Renderer, out: &mut renderer::Output, colour| {
            let scene = renderer::Scene {
                background: Some(renderer::Fill::Color(colour)), slide_media: &[],
                slide: renderer::SlideState { current: None, previous: None, progress: 1.0, transition: renderer::Transition::Cut },
                props: None, message: None, backdrop: None, column: &[],
            };
            let commands = r.compose(out, &scene);
            r.submit_outputs(vec![commands]);
        };
        draw(&mut r, &mut out, [0.8, 0.1, 0.3, 1.0]);
        let (to, copies) = mpsc::channel();
        let give = to.clone();
        assert!(r.keep(&out, move |kept| give.send(kept).unwrap()));
        let give = to.clone();
        assert!(!r.keep(&out, move |kept| give.send(kept).unwrap()), "one copy at a time");
        let expected = r.read_rgba(&out, renderer::AlphaMode::Premultiplied);
        draw(&mut r, &mut out, [0.0, 0.0, 1.0, 1.0]); // the show goes on
        let kept = loop {
            r.poll();
            if let Ok(kept) = copies.try_recv() { break kept; }
        };
        let line = renderer::padded_row(100) as usize;
        let rows: Vec<u8> = kept.read(|rows| rows.chunks(line).flat_map(|row| row[..400].to_vec()).collect()).unwrap();
        assert_eq!(rows, expected);
        assert!(r.keep(&out, move |kept| drop(to.send(kept))), "the buffer is free again");
    }

    #[test]
    fn a_switcher_keeps_its_green_through_a_crash() {
        let rows = [255, 255, 255, 255, 0, 0, 0, 0, 0, 0, 0, 255, 100, 100, 100, 100];
        assert_eq!(over(&rows, [0, 255, 0]), [255, 255, 255, 255, 0, 255, 0, 0, 0, 0, 0, 255, 100, 255, 100, 100]);
    }

    #[test]
    fn a_clock_does_not_copy_every_frame() {
        let mut due = Due::default();
        assert!(copies(60, 0, &mut due, |_| Frame { presented: true, ..REST }).len() <= 5);
        due.again();
        assert!(due.tick(2.0, REST), "a copy that found the buffer in use is made up for");
    }
}
