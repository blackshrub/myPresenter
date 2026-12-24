//! An SDI output against a simulated Blackmagic driver, made from Blackmagic's own headers
//! (core/tests/decklink). It checks every call, the pictures, the key and the pace. Not a real card.
#![cfg(target_os = "linux")]

use core::sdi::{Problem, Route, SdiOut, cards};
use engine::model::{KeyColor, Screen};
use std::time::{Duration, Instant};

type State = unsafe extern "C" fn(i32, *mut u32, *mut u32, *mut u32, *mut u8, i64, i64) -> u64;

struct Shown { frames: u64, mode: [u8; 4], key: u32, late: bool, pixel: [u8; 4] }

fn wait(what: &str, limit: Duration, mut ready: impl FnMut() -> bool) {
    let start = Instant::now();
    while !ready() {
        assert!(start.elapsed() < limit, "{what}");
        std::thread::sleep(Duration::from_millis(5));
    }
}

fn picture(renderer: &mut renderer::Renderer, out: &mut renderer::Output, color: [f32; 4]) {
    renderer.render(out, &renderer::Scene {
        background: Some(renderer::Fill::Color(color)),
        slide_media: &[], props: None, message: None, backdrop: None,
        slide: renderer::SlideState { current: None, previous: None, progress: 1., transition: renderer::Transition::Cut },
        column: &[],
    });
}

// One test: the driver and its two cards belong to the process.
#[test]
fn a_card_shows_the_screen_as_picture_or_as_key_and_fill() {
    let driver = std::env::temp_dir().join(format!("decklink-{}.so", std::process::id()));
    let built = std::process::Command::new(concat!(env!("CARGO_MANIFEST_DIR"), "/tests/decklink/build.sh")).arg(&driver).status();
    assert!(built.is_ok_and(|s| s.success()), "a C++ compiler builds the simulated driver");
    // SAFETY: nothing else in this test program reads the environment now.
    unsafe { std::env::set_var("MYPRESENTER_DECKLINK", &driver); }
    // SAFETY: our own library.
    let library = unsafe { libloading::Library::new(&driver) }.unwrap();
    let state: libloading::Symbol<State> = unsafe { library.get(b"sim_state") }.unwrap();
    let shown = |card: i32| {
        let (mut mode, mut key, mut late, mut pixel) = (0, 0, 0, [0; 4]);
        // SAFETY: the type is that of driver.cpp, and the pixel lies inside the picture.
        let frames = unsafe { state(card, &mut mode, &mut key, &mut late, pixel.as_mut_ptr(), 700, 500) };
        Shown { frames, mode: mode.to_be_bytes(), key, late: late != 0, pixel }
    };

    let found = cards();
    assert_eq!(found.iter().map(|c| (c.id.as_str(), c.name.as_str(), c.key_and_fill)).collect::<Vec<_>>(),
        [("1a2b3c4d", "UltraStudio 4K Mini", true), ("81:0", "DeckLink Mini Monitor", false)]);

    let mut r = renderer::Renderer::new(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
    let mut out = r.output(1920, 1080);
    let screen = |card: &str, alpha: bool, key: Option<KeyColor>, fps: f64| Screen {
        id: "s".into(), name: "Broadcast".into(), output: format!("sdi:{card}"),
        width: 1920, height: 1080, fps, alpha, key, ..Default::default()
    };
    let limit = Duration::from_secs(10);
    let fps = 60000. / 1001.;

    // key and fill: half transparent white is half white with half a key, in video levels
    let mut sdi = SdiOut::open(Route::of(&screen("1a2b3c4d", true, None, fps)).unwrap());
    wait("the card starts", limit, || shown(0).frames > 0);
    assert_eq!(shown(0).pixel, [0; 4], "nothing before the first picture");
    picture(&mut r, &mut out, [1., 1., 1., 0.5]);
    sdi.frame(&r, &out, true);
    r.wait();
    wait("half white and half a key", limit, || matches!(shown(0).pixel, [127..=129, 127..=129, 127..=129, 127..=129]));
    let s = shown(0);
    assert_eq!((&s.mode, s.key), (b"Hp59", 255));
    assert_eq!(sdi.link().signal, "1080p59.94");
    assert_eq!(sdi.link().problem, None);

    // a new picture is on the card within a few frames, and a still one costs no picture
    let mut slowest = Duration::ZERO;
    for n in 0..20 {
        let red = n % 2 == 0;
        picture(&mut r, &mut out, if red { [1., 0., 0., 1.] } else { [0., 0., 1., 1.] });
        let start = Instant::now();
        sdi.frame(&r, &out, true);
        r.wait();
        wait("the next picture", limit, || shown(0).pixel == if red { [0, 0, 255, 255] } else { [255, 0, 0, 255] });
        slowest = slowest.max(start.elapsed());
    }
    println!("slowest picture: {slowest:?}, late {}", shown(0).late);
    let before = shown(0).frames;
    std::thread::sleep(Duration::from_millis(500));
    let sent = shown(0).frames - before;
    assert!((25..=35).contains(&sent), "{sent} frames in half a second");
    // an unoptimised build takes longer than a frame to convert a picture
    if !cfg!(debug_assertions) {
        assert!(!shown(0).late, "no gap and no late frame");
        assert!(slowest < Duration::from_millis(100), "{slowest:?}");
    }

    // the same card with a key colour: the next output waits until the first has let go of it
    drop(sdi);
    let mut sdi = SdiOut::open(Route::of(&screen("1a2b3c4d", true, Some(KeyColor::Green), 60.)).unwrap());
    picture(&mut r, &mut out, [0., 0., 0., 0.]);
    sdi.frame(&r, &out, true);
    r.wait();
    let green = KeyColor::Green.rgb();
    wait("green where nothing is", limit, || shown(0).pixel == [green[2], green[1], green[0], 255]);
    let s = shown(0);
    assert_eq!((&s.mode, s.key), (b"Hp60", 0), "no key goes out");
    // a second output on the same card
    let second = SdiOut::open(Route::of(&screen("1a2b3c4d", false, None, 60.)).unwrap());
    wait("the card is in use", limit, || second.link().problem == Some(Problem::InUse));
    drop((sdi, second));

    // a card that ends at 30 frames a second takes half of them, and has no key
    let sdi = SdiOut::open(Route::of(&screen("81:0", false, None, fps)).unwrap());
    wait("half the rate", limit, || sdi.link().signal == "1080p29.97");
    wait("black without a picture", limit, || shown(1).pixel == [0, 0, 0, 255]);
    drop(sdi);
    let sdi = SdiOut::open(Route::of(&screen("81:0", true, None, fps)).unwrap());
    wait("no key", limit, || sdi.link().problem == Some(Problem::NoKey));
    drop(sdi);
    let odd = Screen { width: 1024, height: 768, ..screen("81:0", false, None, fps) };
    let sdi = SdiOut::open(Route::of(&odd).unwrap());
    wait("no such size", limit, || sdi.link().problem == Some(Problem::Format));
    drop(sdi);

    // unplugged while it runs, and back by itself
    let mut sdi = SdiOut::open(Route::of(&screen("81:0", false, None, 30.)).unwrap());
    picture(&mut r, &mut out, [1., 1., 1., 1.]);
    sdi.frame(&r, &out, true);
    r.wait();
    wait("white", limit, || shown(1).pixel == [255; 4]);
    // SAFETY: only this process's driver reads it.
    unsafe { std::env::set_var("SIM_CARDS", "0"); }
    wait("unplugged", limit, || sdi.link() == core::sdi::Link { signal: String::new(), problem: Some(Problem::NotConnected) });
    assert!(cards().is_empty());
    unsafe { std::env::remove_var("SIM_CARDS"); }
    wait("the last picture is back", limit, || shown(1).pixel == [255; 4] && !sdi.link().signal.is_empty());
    sdi.close();
    assert_eq!(shown(1).mode, [0; 4], "the card is free when the program ends");
    let _ = std::fs::remove_file(driver);
}
