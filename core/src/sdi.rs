//! SDI outputs through a Blackmagic card (DeckLink, UltraStudio). The card asks for frames at the pace
//! of its own clock and a thread gives it the newest picture, so the frame clock never waits for it.
//! The lyrics go out over black or a key colour, or as key and fill on two connectors.
//!
//! No sound: at a church the sound reaches the switcher from the sound desk.

mod decklink;

pub use decklink::{Card, Format, Problem, cards};
use decklink::Playing;
use renderer::Kept;
use std::sync::{Arc, Condvar, LazyLock, Mutex};
use std::time::{Duration, Instant};

/// What an output wants from its card.
#[derive(Clone, Debug, PartialEq)]
pub struct Route {
    pub card: String,
    pub format: Format,
    /// The colour behind the lyrics when no key goes out.
    pub behind: [u8; 3],
}

impl Route {
    pub fn of(s: &engine::model::Screen) -> Option<Route> {
        Some(Route {
            card: s.output.strip_prefix("sdi:")?.to_owned(),
            format: Format { width: s.width, height: s.height, fps: s.fps, key: s.key_and_fill() },
            behind: s.key.map_or([0; 3], engine::model::KeyColor::rgb),
        })
    }
}

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Link {
    /// What the card sends, "1080p59.94". Empty: nothing.
    pub signal: String,
    pub problem: Option<Problem>,
}

#[derive(Default)]
struct State {
    kept: Option<Arc<Kept>>,
    link: Link,
    stop: bool,
}

type Shared = Arc<(Mutex<State>, Condvar)>;

pub struct SdiOut {
    pub route: Route,
    shared: Shared,
    /// The card has not got the last picture yet.
    stale: bool,
    worker: std::thread::JoinHandle<()>,
}

impl SdiOut {
    pub fn open(route: Route) -> SdiOut {
        let shared = Shared::default();
        let (worker, to) = (Arc::clone(&shared), route.clone());
        let worker = std::thread::Builder::new().name("sdi-out".into()).spawn(move || run(&worker, &to)).expect("SDI worker");
        SdiOut { route, shared, stale: true, worker }
    }

    /// Once a frame, before the frame's wait for the GPU: that wait also brings this copy.
    pub fn frame(&mut self, r: &renderer::Renderer, out: &renderer::Output, changed: bool) {
        self.stale |= changed;
        if !self.stale { return; }
        let shared = Arc::clone(&self.shared);
        self.stale = !r.keep(out, move |kept| {
            shared.0.lock().expect("SDI state").kept = Some(kept);
            shared.1.notify_one();
        });
    }

    pub fn link(&self) -> Link { self.shared.0.lock().expect("SDI state").link.clone() }

    fn stop(&self) {
        self.shared.0.lock().expect("SDI state").stop = true;
        self.shared.1.notify_one();
    }

    /// At the end of the program: a driver that still plays then calls into a program that is gone.
    pub fn close(self) {
        self.stop();
        let end = Instant::now() + Duration::from_secs(1);
        while !self.worker.is_finished() && Instant::now() < end { std::thread::sleep(Duration::from_millis(2)); }
    }
}

impl Drop for SdiOut {
    fn drop(&mut self) { self.stop(); } // the frame clock goes on, the thread lets go of the card by itself
}

fn run(shared: &Shared, route: &Route) {
    let mut playing: Option<Playing> = None;
    let mut again = Instant::now();
    let mut picture = vec![0; route.format.width as usize * route.format.height as usize * 4];
    let mut version = 1;
    // the table takes longer than the card waits for a frame
    if route.format.key { LazyLock::force(&FILL); } else { behind(&mut picture, route.behind); }
    loop {
        // The card is done with a frame, then takes the newest picture. Without a card: wait for the next try.
        let mut result = playing.as_ref().map_or(Ok(()), Playing::wait);
        let kept = {
            let state = shared.0.lock().expect("SDI state");
            let pause = if playing.is_some() { Duration::ZERO } else { again.saturating_duration_since(Instant::now()) };
            let (mut state, _) = shared.1.wait_timeout_while(state, pause, |s| !s.stop && s.kept.is_none()).expect("SDI state");
            if state.stop { return; }
            state.kept.take()
        };
        if let Some(kept) = kept {
            let line = renderer::padded_row(kept.width) as usize;
            let row = kept.width as usize * 4;
            // the copy of an output that has just got another size
            if row * kept.height as usize == picture.len() {
                // A picture that is half transparent everywhere takes one core 37 ms. The card waits 33 ms.
                let cores = std::thread::available_parallelism().map_or(1, |n| n.get().min(8));
                let band = (kept.height as usize).div_ceil(cores);
                kept.read(|rows| std::thread::scope(|threads| {
                    for (to, from) in picture.chunks_mut(row * band).zip(rows.chunks(line * band)) {
                        threads.spawn(move || for (to, from) in to.chunks_exact_mut(row).zip(from.chunks(line)) {
                            convert(to, from, route);
                        });
                    }
                }));
                version += 1;
            } else {
                kept.read(|_| ());
            }
        }
        if let (Ok(()), Some(card)) = (&result, &mut playing) {
            result = card.fill(version, &picture);
        } else if playing.is_none() && Instant::now() >= again {
            result = Playing::start(&route.card, route.format).map(|card| {
                println!("SDI: {} on card {}", card.signal, route.card);
                shared.0.lock().expect("SDI state").link = Link { signal: card.signal.clone(), problem: None };
                playing = Some(card);
            });
        }
        if let Err(problem) = result {
            playing = None;
            // An output that changed opens its card again before the last thread has let go of it.
            again = Instant::now() + Duration::from_millis(if problem == Problem::InUse { 250 } else { 3000 });
            let link = Link { signal: String::new(), problem: Some(problem) };
            let mut state = shared.0.lock().expect("SDI state");
            if state.link != link { eprintln!("SDI: card {}: {problem:?}", route.card); }
            state.link = link;
        }
    }
}

fn behind(picture: &mut [u8], [r, g, b]: [u8; 3]) {
    for p in picture.chunks_exact_mut(4) { p.copy_from_slice(&[b, g, r, 255]); }
}

/// One row, from what the renderer draws (sRGB, multiplied by alpha in linear light) to BGRA.
/// Most of a picture is empty or opaque, and those parts go in blocks: a whole 4K picture has to
/// be ready well within a frame.
fn convert(to: &mut [u8], from: &[u8], route: &Route) {
    let empty = if route.format.key { [0; 4] } else { let [r, g, b] = route.behind; [b, g, r, 255] };
    let from = &from[..to.len()];
    for (to, from) in to.chunks_mut(64).zip(from.chunks(64)) {
        let pixels = to.as_chunks_mut().0.iter_mut().zip(from.as_chunks::<4>().0);
        if from.iter().fold(0, |any, c| any | c) == 0 {
            pixels.for_each(|(to, _)| *to = empty);
        } else if from.as_chunks::<4>().0.iter().fold(255, |all, p| all & p[3]) == 255 {
            // as one number, which the processor does for several pixels at a time
            pixels.for_each(|(to, &p)| {
                let p = u32::from_le_bytes(p);
                *to = (p & 0xff00_ff00 | (p & 0xff) << 16 | p >> 16 & 0xff).to_le_bytes();
            });
        } else {
            pixels.for_each(|(to, &p)| *to = blend(p, route));
        }
    }
}

fn blend([r, g, b, a]: [u8; 4], route: &Route) -> [u8; 4] {
    if route.format.key {
        let fill = |c: u8| FILL[usize::from(a) << 8 | usize::from(c)];
        return [fill(b), fill(g), fill(r), a];
    }
    let over = |c: u8, back: u8| c.saturating_add((u16::from(back) * u16::from(255 - a) / 255) as u8);
    let [red, green, blue] = route.behind;
    [over(b, blue), over(g, green), over(r, red), 255]
}

/// The fill beside a key: a switcher adds it to the camera times the rest of the key, in video
/// levels. So the colour is multiplied by alpha there, not in linear light. By alpha, then level.
static FILL: LazyLock<Vec<u8>> = LazyLock::new(|| {
    let linear = |c: f32| if c <= 0.04045 { c / 12.92 } else { ((c + 0.055) / 1.055).powf(2.4) };
    let level = |c: f32| if c <= 0.003_130_8 { c * 12.92 } else { 1.055 * c.powf(1. / 2.4) - 0.055 };
    (0..=255u16).flat_map(|a| (0..=255u16).map(move |c| {
        let a = f32::from(a) / 255.;
        if a == 0. { return 0; }
        (level((linear(f32::from(c) / 255.) / a).min(1.)) * a * 255.).round() as u8
    })).collect()
});

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_block_of_pixels_gets_the_same_colours_as_one_pixel() {
        for key in [true, false] {
            let route = Route { card: String::new(), format: Format { width: 1920, height: 1080, fps: 60., key }, behind: [0, 177, 64] };
            // empty, opaque and half transparent, also side by side in one block and in a short last one
            let from: Vec<u8> = (0..100u8).flat_map(|n| match n {
                0..20 => [0; 4],
                20..60 => [n, 2 * n, 255 - n, 255],
                _ => [n / 2, n / 3, n / 4, n],
            }).collect();
            let mut to = vec![7; from.len()];
            convert(&mut to, &from, &route);
            for (to, p) in to.as_chunks().0.iter().zip(from.as_chunks().0) { assert_eq!(*to, blend(*p, &route), "{p:?}"); }
            assert_eq!(to[..4], if key { [0; 4] } else { [64, 177, 0, 255] });
        }
    }
}
