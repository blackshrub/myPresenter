//! Sends the content layer (lyrics with alpha) as an NDI source and receives it back on the same
//! machine, to prove the alpha channel survives NDI. Also times unpaced sends.
//! Usage: ndi_check [out_dir] [--force-format-switch]

use renderer::ndi::{FOURCC_RGBA, Ndi};
use renderer::{AlphaMode, Renderer, Scene, SlideState, Transition, demo_lyric};
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::Instant;

const W: u32 = 1920;
const H: u32 = 1080;
const RATE: (i32, i32) = (30000, 1001); // vMix project rate
const NAME: &str = "myPresenter Konten (test)";

fn make_sender<'a>(ndi: &'a Ndi, name: &str, clock: bool) -> renderer::ndi::Sender<'a> {
    ndi.sender(name, clock).unwrap_or_else(|e| {
        eprintln!("{e}");
        std::process::exit(2)
    })
}

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    if let [flag, source, seconds] = &args[..]
        && flag == "--watch"
    {
        return watch(source, seconds.parse().unwrap_or(20.0));
    }
    let out = std::path::PathBuf::from(std::env::args().nth(1).unwrap_or_else(|| "out".into()));
    std::fs::create_dir_all(&out).expect("create output dir");
    let font = include_bytes!("../../../assets/fonts/NotoSans-Black.ttf").to_vec();
    let mut r = Renderer::new(font, false);
    let mut target = r.output(W, H);
    println!("adapter: {}", r.adapter());
    // Charles Wesley, 1739 (public domain)
    let lyric = demo_lyric(
        1,
        "HARK! THE HERALD ANGELS SING,\n\"GLORY TO THE NEWBORN KING!\"",
    );
    let slide = SlideState {
        current: Some(&lyric),
        previous: None,
        progress: 1.0,
        transition: Transition::Cut,
    };
    let transparent_scene = Scene {
        slide_media: &[],
        background: None,
        slide,
        props: None,
        message: None,
        backdrop: None,
        column: &[],
    };
    r.render(&mut target, &transparent_scene);
    let sent = r.read_rgba(&target, AlphaMode::Straight);
    // Check both possible transports, then test the actual output policy.
    let drop_opaque_plane = r.ndi_opaque_uyvy || args.iter().any(|a| a == "--force-format-switch");
    let mut opaque = r.output(W, H);
    let full_scene = Scene {
        background: Some(renderer::Fill::Color([0.10, 0.12, 0.30, 1.0])),
        ..transparent_scene
    };
    r.render(&mut opaque, &full_scene);
    r.ndi_opaque_uyvy = false;
    let opaque_uyva = r.read_ndi(&mut opaque, true, true);
    r.ndi_opaque_uyvy = true;
    let opaque_uyvy = r.read_ndi(&mut opaque, true, true);
    let keyed = r.read_ndi(&mut target, true, true);
    let px = (W * H) as usize;
    println!(
        "alpha screen, opaque picture: {} bytes as UYVA, {} as UYVY; text over transparency: {} bytes",
        opaque_uyva.len(),
        opaque_uyvy.len(),
        keyed.len()
    );
    if (opaque_uyva.len(), opaque_uyvy.len(), keyed.len()) != (px * 3, px * 2, px * 3)
        || opaque_uyvy[..] != opaque_uyva[..px * 2]
    {
        eprintln!("opaque detection FAILED");
        std::process::exit(1);
    }

    // Swap opaque and transparent content on the same pair of outputs.
    // The batched bytes must match the individual renders, including the
    // alpha plane disappearing and returning without a stale tail.
    let mut buffers = [Vec::with_capacity(px * 3), Vec::with_capacity(px * 3)];
    let allocations = buffers.each_ref().map(|v| v.as_ptr());
    let mut left = r.output(640, 360);
    let mut right = r.output(640, 360);
    r.downscale(&mut left, &target);
    r.downscale(&mut right, &opaque);
    let on_black = r.read_rgba(&left, AlphaMode::Premultiplied);
    let on_color = r.read_rgba(&right, AlphaMode::Premultiplied);
    assert!(on_black.chunks_exact(4).all(|p| p[3] == 255));
    assert_eq!(&on_black[..4], &[0, 0, 0, 255]);
    assert!(on_black != on_color);
    for (first, second, a, b, expected) in [
        (full_scene, transparent_scene, &opaque_uyvy, &keyed, [&on_color, &on_black]),
        (transparent_scene, full_scene, &keyed, &opaque_uyvy, [&on_black, &on_color]),
    ] {
        let draws = vec![r.compose(&mut target, &first), r.compose(&mut opaque, &second)];
        r.submit_outputs(draws);
        let monitors = vec![r.compose_downscale(&left, &target), r.compose_downscale(&right, &opaque)];
        r.submit_outputs(monitors);
        let mut seen = [false; 2];
        r.read_ndi_into(
            &mut [(&mut target, true, true), (&mut opaque, true, true)],
            &mut buffers,
            &[&left, &right],
            |i, rows| {
                assert!(rows == expected[i].as_slice(), "monitor {i} differs from its separate draw");
                seen[i] = true;
            },
        );
        assert_eq!(seen, [true, true]);
        assert_eq!(buffers.each_ref().map(|v| v.as_ptr()), allocations);
        assert!(&buffers[0] == a && &buffers[1] == b, "batched NDI pixels differ");
    }
    println!("batched NDI: identical UYVY, UYVA and both RGBA monitors, buffers reused");

    let ndi = Ndi::load().unwrap_or_else(|e| {
        eprintln!("{e}");
        std::process::exit(2)
    });

    {
        let bench = make_sender(&ndi, "myPresenter bench (test)", false);
        let t = Instant::now();
        for _ in 0..120 {
            bench.send(&sent, W, H, RATE);
        }
        println!(
            "ndi send: {:.2} ms per 1080p RGBA frame (unpaced, 120 frames)",
            t.elapsed().as_secs_f64() * 1e3 / 120.0
        );
    }

    let stop = AtomicBool::new(false);
    let received = std::thread::scope(|scope| {
        scope.spawn(|| {
            let sender = make_sender(&ndi, NAME, true);
            while !stop.load(Ordering::Relaxed) {
                sender.send(&sent, W, H, RATE);
            }
        });
        let result = ndi.receive_one(NAME, 15_000);
        stop.store(true, Ordering::Relaxed);
        result
    });
    let (w, h, fourcc, got) = received.unwrap_or_else(|e| {
        eprintln!("receive failed: {e}");
        std::process::exit(1)
    });
    image::save_buffer(
        out.join("ndi-received.png"),
        &got,
        w,
        h,
        image::ExtendedColorType::Rgba8,
    )
    .expect("write png");

    let mut failures = Vec::new();
    if (w, h) != (W, H) {
        failures.push(format!("size {w}x{h}"));
    }
    if fourcc != FOURCC_RGBA {
        failures.push(format!("fourcc {fourcc:#x}: alpha was dropped"));
    }
    if got.len() == sent.len() {
        let alpha_diff: Vec<u32> = sent
            .chunks(4)
            .zip(got.chunks(4))
            .map(|(a, b)| a[3].abs_diff(b[3]) as u32)
            .collect();
        let mean = alpha_diff.iter().sum::<u32>() as f64 / alpha_diff.len() as f64;
        let max = alpha_diff.iter().max().copied().unwrap_or(0);
        let opaque = |px: &[u8]| px.chunks(4).filter(|p| p[3] == 255).count();
        println!(
            "alpha: mean diff {mean:.2}, max diff {max}, opaque px sent {} received {}, corner alpha {}",
            opaque(&sent),
            opaque(&got),
            got[3]
        );
        if mean > 4.0 || got[3] != 0 {
            failures.push("alpha differs from what was sent".into());
        }
    }
    // Tally: a receiver that puts the source on its program bus (as vMix does for the input on air)
    // must show up at the sender, with the receiver count; the core reports both to the operator.
    let stop = AtomicBool::new(false);
    let tally = std::thread::scope(|scope| {
        let sending = scope.spawn(|| {
            let sender = make_sender(&ndi, "myPresenter tally (test)", true);
            let mut seen = renderer::ndi::Tally::default();
            while !stop.load(Ordering::Relaxed) {
                sender.send(&sent, W, H, RATE);
                let t = sender.tally();
                seen.receivers = seen.receivers.max(t.receivers);
                seen.program |= t.program;
                seen.preview |= t.preview;
            }
            seen
        });
        let mut frames = 0;
        let _ = ndi.receive_tallied("myPresenter tally (test)", 15_000, true, |_| {
            frames += 1;
            frames < 60
        });
        stop.store(true, Ordering::Relaxed);
        sending.join().expect("sender thread")
    });
    println!(
        "tally at the sender: {} receiver(s), program {}, preview {}",
        tally.receivers, tally.program, tally.preview
    );
    if tally.receivers == 0 || !tally.program {
        failures.push("the sender did not see the receiver's program tally".into());
    }
    // The core's own frames (UYVA from the GPU): what one synchronous send costs, back to back and
    // paced as the core sends (29.97 fps), and three screens one after another as the core's NDI
    // thread sends them; CPU of the whole process, NDI's own threads included.
    let uyva = r.read_ndi(&mut target, true, true);
    let bench = make_sender(&ndi, "myPresenter bench (test)", false);
    let t = Instant::now();
    for _ in 0..120 {
        bench.send_uyva(&uyva, W, H, RATE, true, 0);
    }
    println!(
        "ndi send: {:.2} ms per 1080p UYVA frame (unpaced, 120 frames)",
        t.elapsed().as_secs_f64() * 1e3 / 120.0
    );
    drop(bench);
    let senders: Vec<_> = (1..=3)
        .map(|i| make_sender(&ndi, &format!("myPresenter bench {i} (test)"), false))
        .collect();
    for screens in [1, 3] {
        let (start, cpu) = (Instant::now(), cpu_time::ProcessTime::now());
        let (mut worst, mut total) = (0.0f64, 0.0);
        for n in 0..150u64 {
            let due = std::time::Duration::from_nanos(n * 1_001_000_000_000 / 30_000);
            std::thread::sleep(due.saturating_sub(start.elapsed()));
            let t = Instant::now();
            for s in &senders[..screens] {
                s.send_uyva(&uyva, W, H, RATE, true, 0);
            }
            let ms = t.elapsed().as_secs_f64() * 1e3;
            (worst, total) = (worst.max(ms), total + ms);
        }
        println!(
            "{screens} screen(s) at 29.97 fps, one after another: {:.2} ms per frame (max {worst:.2} ms), {:.2} ms of CPU per frame (all threads)",
            total / 150.0,
            cpu.elapsed().as_secs_f64() * 1e3 / 150.0
        );
    }
    drop(senders);
    // What the alpha plane costs on the calling thread, on the opaque picture.
    let bench = make_sender(&ndi, "myPresenter bench (test)", false);
    for (data, alpha) in [(&opaque_uyva, true), (&opaque_uyvy, false)] {
        let (t, cpu) = (Instant::now(), cpu_time::ProcessTime::now());
        for _ in 0..120 {
            bench.send_uyva(data, W, H, RATE, alpha, 0);
        }
        println!(
            "ndi send of the opaque picture as {}: {:.2} ms per frame, {:.2} ms of CPU (all threads; unpaced, 120 frames)",
            if alpha { "UYVA" } else { "UYVY" },
            t.elapsed().as_secs_f64() * 1e3 / 120.0,
            cpu.elapsed().as_secs_f64() * 1e3 / 120.0
        );
    }
    drop(bench);
    // Alternate a transparent corner with a fully opaque frame at constant
    // YUV. Assert both the received alpha transitions and RGB continuity.
    r.ndi_opaque_uyvy = drop_opaque_plane;
    let normal = r.read_ndi(&mut opaque, true, true);
    assert_eq!(normal.len(), px * if drop_opaque_plane { 2 } else { 3 });
    let mut corner = opaque_uyva.clone();
    for y in 0..16 {
        let start = 2 * px + y * W as usize;
        corner[start..start + 16].fill(0);
    }
    let name = "myPresenter switch (test)";
    let stop = AtomicBool::new(false);
    let frames = std::thread::scope(|scope| {
        scope.spawn(|| {
            let sender = make_sender(&ndi, name, false);
            let start = Instant::now();
            let mut n = 0u64;
            while !stop.load(Ordering::Relaxed) {
                let due = std::time::Duration::from_nanos(n * 1_001_000_000_000 / 30_000);
                std::thread::sleep(due.saturating_sub(start.elapsed()));
                let (data, alpha) = if (n / 15) % 2 == 0 {
                    (&corner, true)
                } else {
                    (&normal, !drop_opaque_plane)
                };
                sender.send_uyva(data, W, H, RATE, alpha, (due.as_nanos() / 100) as i64);
                n += 1;
            }
        });
        let mut seen = Vec::new();
        let _ = ndi.receive(name, 15_000, |f| {
            if let renderer::ndi::Received::Video { fourcc, pixels, .. } = f {
                seen.push((Instant::now(), fourcc, pixels));
            }
            seen.first()
                .is_none_or(|first| first.0.elapsed().as_secs_f64() < 4.0)
        });
        stop.store(true, Ordering::Relaxed);
        seen
    });
    let rgb_diff = |a: &[u8], b: &[u8]| {
        a.chunks(4)
            .zip(b.chunks(4))
            .map(|(x, y)| (0..3).map(|c| x[c].abs_diff(y[c]) as u64).sum::<u64>())
            .sum::<u64>() as f64
            / (a.len() / 4 * 3).max(1) as f64
    };
    let switches = frames.windows(2).filter(|w| w[0].1 != w[1].1).count();
    let changes = frames.windows(2).filter(|w| {
        let transparent = |i: usize| w[i].1 == FOURCC_RGBA && w[i].2[3] < 64;
        transparent(0) != transparent(1)
    }).count();
    let worst_gap = frames
        .windows(2)
        .map(|w| w[1].0.duration_since(w[0].0).as_secs_f64() * 1e3)
        .fold(0.0, f64::max);
    let worst_diff = frames
        .windows(2)
        .map(|w| rgb_diff(&w[0].2, &w[1].2))
        .fold(0.0, f64::max);
    let darkest = frames
        .iter()
        .map(|f| f.2.chunks(4).map(|p| p[2] as u64).sum::<u64>() as f64 / (f.2.len() / 4) as f64)
        .fold(f64::MAX, f64::min);
    println!(
        "NDI receiver: {} frames in 4 s, {changes} alpha changes, {switches} format changes, largest gap {worst_gap:.0} ms, largest change between frames {worst_diff:.2}/255, darkest frame blue mean {darkest:.1}",
        frames.len()
    );
    if frames.len() < 100 || changes < 6 || (!drop_opaque_plane && switches != 0)
        || worst_gap > 100.0 || worst_diff > 1.0 || darkest < 40.0
    {
        failures.push("alpha transitions were not seamless at the receiver".into());
    }
    // A still picture: every frame for 3 s, then once a second for 6 s. What a receiver gets: the
    // gaps between frames as they arrive and the steps of their timecodes.
    let name = "myPresenter still (test)";
    let (stop, slow) = (AtomicBool::new(false), AtomicBool::new(false));
    let arrivals = std::thread::scope(|scope| {
        scope.spawn(|| {
            let sender = make_sender(&ndi, name, false);
            let start = Instant::now();
            let mut n = 0u64;
            while !stop.load(Ordering::Relaxed) {
                let due = std::time::Duration::from_nanos(n * 1_001_000_000_000 / 30_000);
                std::thread::sleep(due.saturating_sub(start.elapsed()));
                if !slow.load(Ordering::Relaxed) || n % 30 == 0 {
                    let timecode = (due.as_nanos() / 100) as i64;
                    sender.send_uyva(&uyva, W, H, RATE, true, timecode);
                }
                n += 1;
            }
        });
        let mut seen = Vec::new();
        let _ = ndi.receive(name, 15_000, |f| {
            if let renderer::ndi::Received::Video { timecode, .. } = f {
                seen.push((Instant::now(), timecode));
            }
            let since = seen
                .first()
                .map_or(0.0, |first| first.0.elapsed().as_secs_f64());
            slow.store(since >= 3.0, Ordering::Relaxed); // every frame for the receiver's first 3 s
            since < 9.0
        });
        stop.store(true, Ordering::Relaxed);
        seen
    });
    let gaps = |from: f64, to: f64| -> (usize, f64, f64) {
        let t0 = arrivals.first().map(|a| a.0);
        let part: Vec<&(Instant, i64)> = arrivals
            .iter()
            .filter(|a| {
                let at = t0.map_or(0.0, |t| a.0.duration_since(t).as_secs_f64());
                at >= from && at < to
            })
            .collect();
        let step = |f: &dyn Fn(&[&(Instant, i64)]) -> f64| {
            part.windows(2).map(|w| f(w)).fold(0.0, f64::max)
        };
        (
            part.len(),
            step(&|w| w[1].0.duration_since(w[0].0).as_secs_f64() * 1e3),
            step(&|w| (w[1].1 - w[0].1) as f64 / 1e4),
        )
    };
    let (steady, steady_gap, steady_tc) = gaps(0.5, 2.5);
    let (still, still_gap, still_tc) = gaps(3.5, 8.5);
    println!(
        "still picture at the receiver: every frame: {steady} frames in 2 s, largest gap {steady_gap:.0} ms, timecode step up to {steady_tc:.1} ms; once a second: {still} frames in 5 s, largest gap {still_gap:.0} ms, timecode step up to {still_tc:.0} ms"
    );
    if steady < 50 || still < 4 {
        failures.push("the receiver missed frames of the still picture".into());
    }
    if failures.is_empty() {
        println!("NDI round trip OK: {w}x{h} RGBA at {}/{}", RATE.0, RATE.1);
    } else {
        eprintln!("NDI round trip FAILED: {}", failures.join("; "));
        std::process::exit(1);
    }
}

/// `ndi_check --watch <source> <seconds>`: receives a running source (the core's NDI screens) and
/// reports what a receiver gets: frames per second, the largest gap between arrivals and the
/// smallest and largest timecode steps.
fn watch(source: &str, seconds: f64) {
    let ndi = Ndi::load().unwrap_or_else(|e| {
        eprintln!("{e}");
        std::process::exit(2)
    });
    let mut seen: Vec<(Instant, i64)> = Vec::new();
    let found = ndi.receive(source, 15_000, |f| {
        if let renderer::ndi::Received::Video { timecode, .. } = f {
            seen.push((Instant::now(), timecode));
        }
        seen.first()
            .is_none_or(|first| first.0.elapsed().as_secs_f64() < seconds)
    });
    if let Err(e) = found {
        eprintln!("{source}: {e}");
        std::process::exit(1);
    }
    let span = seen
        .last()
        .zip(seen.first())
        .map_or(0.0, |(l, f)| l.0.duration_since(f.0).as_secs_f64());
    let gap = seen
        .windows(2)
        .map(|w| w[1].0.duration_since(w[0].0).as_secs_f64() * 1e3)
        .fold(0.0, f64::max);
    let steps: Vec<f64> = seen
        .windows(2)
        .map(|w| (w[1].1 - w[0].1) as f64 / 1e4)
        .collect();
    println!(
        "{source}: {} frames in {span:.1} s ({:.2} fps), largest gap {gap:.0} ms, timecode steps {:.1} to {:.1} ms",
        seen.len(),
        (seen.len().max(1) - 1) as f64 / span.max(1e-9),
        steps.iter().copied().fold(f64::MAX, f64::min),
        steps.iter().copied().fold(0.0, f64::max)
    );
}
