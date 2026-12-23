//! Compositor check at 1080p: program and content-alpha PNGs, self-checks for the Dissolve, Wipe and
//! Fade transitions, then 300 frames at real time (29.97 fps) with a slide change every 2 s and a
//! 0.3 s dissolve, as the church runs it. With --video the background is that file, looping.
//! Usage: render_frame [out_dir] [--video <file>] [--visuals-bench]
//! --visuals-bench instead measures the GPU time of a frame with the text backdrop, the ready
//! backgrounds and a text entrance (GPU timestamps; no hardware video device).

use renderer::{
    AlphaMode, Backdrop, Direction, Element, Fill, Renderer, Scene, Slide, SlideState,
    TextBackdrop, TextGroup, Transition, demo_lyric,
};
use std::time::{Duration, Instant};

const W: u32 = 1920;
const H: u32 = 1080;
const FPS: f64 = 30000.0 / 1001.0; // vMix project rate

fn main() {
    let mut args = std::env::args().skip(1);
    let (mut out_dir, mut video, mut bench) = ("out".to_owned(), None, false);
    while let Some(a) = args.next() {
        match a.as_str() {
            "--video" => video = args.next().map(std::path::PathBuf::from),
            "--visuals-bench" => bench = true,
            _ => out_dir = a,
        }
    }
    if bench {
        // SAFETY: nothing else runs yet; the renderer reads these when it makes its device
        unsafe {
            std::env::set_var("MYPRESENTER_GPU_TIMING", "1");
            std::env::set_var("MYPRESENTER_NO_HW_VIDEO", "1");
        }
    }
    let out_dir = std::path::PathBuf::from(out_dir);
    std::fs::create_dir_all(&out_dir).expect("create output dir");
    let font = include_bytes!("../../../assets/fonts/NotoSans-Black.ttf").to_vec();

    let started = Instant::now();
    let mut r = Renderer::new(font, false);
    println!(
        "adapter: {}, hardware video decode: {}",
        r.adapter(),
        r.hardware_video()
    );
    println!("startup: {:.0} ms", started.elapsed().as_secs_f64() * 1e3);
    let mut out = r.output(W, H);
    if bench {
        visuals_bench(&mut r, &mut out, &out_dir);
        return;
    }
    // Charles Wesley, 1739 (public domain)
    let slides = [
        demo_lyric(
            1,
            "HARK! THE HERALD ANGELS SING,\n\"GLORY TO THE NEWBORN KING!\"",
        ),
        demo_lyric(
            2,
            "PEACE ON EARTH AND MERCY MILD,\nGOD AND SINNERS RECONCILED",
        ),
    ];
    let (background, video_id) = match &video {
        Some(path) => match r.load_video(path, FPS) {
            Ok((id, info)) => {
                println!("video: {info}");
                (Fill::Media(id), Some(id))
            }
            Err(e) => {
                eprintln!("video {}: {e}", path.display());
                std::process::exit(1);
            }
        },
        None => (Fill::Color([0.10, 0.12, 0.30, 1.0]), None),
    };

    for (name, bg, mode) in [
        ("program.png", Some(background), AlphaMode::Opaque),
        ("content-alpha.png", None, AlphaMode::Straight),
    ] {
        let t = Instant::now();
        r.update(2.0);
        r.render(
            &mut out,
            &Scene {
                slide_media: &[],
                background: bg,
                slide: still(&slides[0]),
                props: None,
                message: None,
                backdrop: None,
                column: &[],
            },
        );
        save(&r, &out, &out_dir.join(name), mode);
        println!(
            "{name}: {:.1} ms render + readback",
            t.elapsed().as_secs_f64() * 1e3
        );
    }

    if let Err(e) = check_transitions(&mut r, &mut out, &out_dir) {
        eprintln!("transition check FAILED: {e}");
        std::process::exit(1);
    }
    println!(
        "transitions: dissolve, wipe, fade, iris, fly in, fade through gray, cube, enter, lyric groups and text backdrop checks passed"
    );

    for slide in &slides {
        r.preload(&out, slide); // as the engine does for the next slide in the playlist
    }
    // Real time, as an output runs: frame i is due at i / FPS; the work is timed, the rest is waiting.
    let frames = 300;
    let change_every = 60; // frames, about 2 s
    let dissolve = 0.3; // seconds, the church's slide transition
    let cpu = cpu_time::ProcessTime::now();
    let clock = Instant::now();
    let mut work = Vec::with_capacity(frames);
    for i in 0..frames {
        let due = Duration::from_secs_f64(i as f64 / FPS);
        if let Some(wait) = due.checked_sub(clock.elapsed()) {
            std::thread::sleep(wait);
        }
        let t = Instant::now();
        let time = i as f64 / FPS;
        let n = i / change_every;
        let since = (i % change_every) as f64 / FPS;
        let slide = SlideState {
            current: Some(&slides[n % 2]),
            previous: (n > 0).then(|| &slides[(n + 1) % 2]),
            progress: (since / dissolve).min(1.0) as f32,
            transition: Transition::Dissolve,
        };
        r.update(time);
        r.render(
            &mut out,
            &Scene {
                slide_media: &[],
                background: Some(background),
                slide,
                props: None,
                message: None,
                backdrop: None,
                column: &[],
            },
        );
        r.wait();
        work.push(t.elapsed().as_secs_f64() * 1e3);
        if i == change_every + 4 {
            save(
                &r,
                &out,
                &out_dir.join("program-dissolving.png"),
                AlphaMode::Opaque,
            );
        }
    }
    let (cpu_s, wall_s) = (cpu.elapsed().as_secs_f64(), clock.elapsed().as_secs_f64());
    let threads = std::thread::available_parallelism().map_or(1, |n| n.get()) as f64;
    println!(
        "cpu during real time: {:.1}% of one core ({:.2}% of all {threads} threads)",
        100.0 * cpu_s / wall_s,
        100.0 * cpu_s / wall_s / threads
    );
    // Cost of turning a finished frame into an NDI UYVA frame (GPU convert + synchronous readback).
    let mut ndi_ms: Vec<f64> = (0..120)
        .map(|_| {
            let t = Instant::now();
            let frame = r.read_ndi(&mut out, true, true);
            std::hint::black_box(frame);
            t.elapsed().as_secs_f64() * 1e3
        })
        .collect();
    ndi_ms.sort_by(f64::total_cmp);
    println!(
        "ndi uyva readback (sync): median {:.2} ms, p99 {:.2} ms per 1080p frame",
        ndi_ms[60], ndi_ms[118]
    );
    work.sort_by(f64::total_cmp);
    println!(
        "real time {frames} frames: work median {:.2} ms, p99 {:.2} ms, max {:.2} ms (budget 33.37 ms); late video frames {}",
        work[frames / 2],
        work[frames * 99 / 100],
        work[frames - 1],
        video_id.map_or(0, |id| r.late_frames(id))
    );
}

/// Red slide to blue slide, full-frame, no background: the expected pixels are known exactly.
fn check_transitions(
    r: &mut Renderer,
    out: &mut renderer::Output,
    dir: &std::path::Path,
) -> Result<(), String> {
    let solid = |id, color| Slide {
        id,
        elements: vec![Element::Rect {
            rect: [0.0, 0.0, W as f32, H as f32],
            color,
        }],
    };
    let (red, blue) = (
        solid(100, [1.0, 0.0, 0.0, 1.0]),
        solid(101, [0.0, 0.0, 1.0, 1.0]),
    );
    let srgb_half = 188; // 0.5 linear encoded as sRGB
    let mut frame = |transition, progress, name: &str| {
        let slide = SlideState {
            current: Some(&blue),
            previous: Some(&red),
            progress,
            transition,
        };
        r.render(
            out,
            &Scene {
                slide_media: &[],
                background: None,
                slide,
                props: None,
                message: None,
                backdrop: None,
                column: &[],
            },
        );
        let px = r.read_rgba(out, AlphaMode::Premultiplied);
        save_px(&px, &dir.join(name));
        move |x: u32, y: u32| {
            let i = ((y * W + x) * 4) as usize;
            [px[i], px[i + 1], px[i + 2], px[i + 3]]
        }
    };
    let near = |got: [u8; 4], want: [u8; 4], what: &str| {
        if got.iter().zip(want).all(|(g, w)| g.abs_diff(w) <= 2) {
            Ok(())
        } else {
            Err(format!("{what}: got {got:?}, want {want:?}"))
        }
    };
    let mid = frame(Transition::Dissolve, 0.5, "dissolve-50.png");
    near(
        mid(W / 2, H / 2),
        [srgb_half, 0, srgb_half, 255],
        "dissolve at 50% is half red, half blue, fully opaque",
    )?;
    let wipe = frame(Transition::Wipe(Direction::Left), 0.5, "wipe-50.png");
    near(
        wipe(W / 4, H / 2),
        [0, 0, 255, 255],
        "wipe at 50%: left half is the new slide",
    )?;
    near(
        wipe(3 * W / 4, H / 2),
        [255, 0, 0, 255],
        "wipe at 50%: right half is the old slide",
    )?;
    for (transition, file) in [
        (Transition::Push(Direction::Right), "push-right-50.png"),
        (Transition::Pull(Direction::Right), "pull-right-50.png"),
    ] {
        let halfway = frame(transition, 0.5, file);
        near(halfway(W/4, H/2), [255, 0, 0, 255], "departing page at the left")?;
        near(halfway(W*3/4, H/2), [0, 0, 255, 255], "incoming page at the right")?;
        near(halfway(W/2, H/2), [0, 0, 255, 255], "no gap at the seam")?;
    }
    let fade = frame(Transition::Fade, 0.25, "fade-25.png");
    near(
        fade(W / 2, H / 2),
        [srgb_half, 0, 0, 128],
        "fade at 25%: old slide at half opacity",
    )?;
    let iris = frame(Transition::Iris, 0.5, "iris-50.png");
    near(
        iris(W / 2, H / 2),
        [0, 0, 255, 255],
        "iris at 50%: the centre is the new slide",
    )?;
    near(
        iris(2, 2),
        [255, 0, 0, 255],
        "iris at 50%: the corner is still the old slide",
    )?;
    use renderer::Mask;
    let pattern = |mask, inward| Transition::Pattern { mask, inward, spokes: 4, rect: [0.,0.,1.,1.] };
    for mask in [Mask::Box, Mask::Circle, Mask::Plus, Mask::Diamond, Mask::SplitHorizontal, Mask::SplitVertical] {
        for inward in [false, true] {
            let result = frame(pattern(mask, inward), 0.5, &format!("pptx-{mask:?}-{inward}.png"));
            let (red,blue) = ([255,0,0,255],[0,0,255,255]);
            near(result(W/2, H/2), if inward { red } else { blue }, "centre of the PPTX shape")?;
            near(result(4, 4), if inward { blue } else { red }, "corner of the PPTX shape")?;
        }
    }
    for mask in [Mask::BlindsHorizontal, Mask::BlindsVertical, Mask::CheckerAcross, Mask::CheckerDown, Mask::Wedge, Mask::Wheel] {
        let result = frame(pattern(mask, false), 0.5, &format!("pptx-{mask:?}.png"));
        let blue = (0..40).flat_map(|x| (0..40).map(move |y| (x*W/40+5, y*H/40+5)))
            .filter(|&(x,y)| result(x,y)[2] > 128).count();
        if !(700..=900).contains(&blue) { return Err(format!("{mask:?} at 50% covered {blue}/1600")); }
    }
    let fly = frame(Transition::FlyIn(Direction::Top), 0.5, "fly-in-top-50.png");
    near(
        fly(W / 2, H / 4),
        [0, 0, 255, 255],
        "fly in from the top at 50%: top half is the new slide",
    )?;
    near(
        fly(W / 2, 3 * H / 4),
        [255, 0, 0, 255],
        "fly in from the top at 50%: bottom half is the old slide",
    )?;
    let gray = frame(
        Transition::FadeThrough([0.5, 0.5, 0.5, 1.0]),
        0.5,
        "fade-gray-50.png",
    );
    near(
        gray(W / 2, H / 2),
        [srgb_half, srgb_half, srgb_half, 255],
        "fade through gray at 50%: all gray",
    )?;
    for (t, name) in [
        (Transition::Cube(Direction::Right), "cube-right"),
        (Transition::Cube(Direction::Top), "cube-top"),
        (Transition::Door, "door"),
    ] {
        for at in [0.25, 0.5, 0.75] {
            let _ = frame(t, at, &format!("{name}-{}.png", (at * 100.0) as u32));
        }
    }
    let cube = frame(Transition::Cube(Direction::Right), 0.5, "cube-right-50.png");
    near(
        cube(W / 4, H / 2),
        [255, 0, 0, 255],
        "cube right at 50%: the old face turns away on the left",
    )?;
    near(
        cube(3 * W / 4, H / 2),
        [0, 0, 255, 255],
        "cube right at 50%: the new face comes in on the right",
    )?;
    // Quiet entrance: the old slide alone at the start, the new one landed at the end.
    let enter = frame(Transition::Enter(16.0), 0.0, "enter-0.png");
    near(
        enter(W / 2, H / 2),
        [255, 0, 0, 255],
        "enter at 0%: only the old slide",
    )?;
    let enter = frame(Transition::Enter(16.0), 0.999, "enter-100.png");
    near(
        enter(W / 2, H / 2),
        [0, 0, 255, 255],
        "enter at the end: the new slide in place",
    )?;
    check_reveals(r, out, dir)?;
    check_backdrop(r, out, dir)?;
    // NDI conversion of a fully red frame: BT.709 limited range red is Y 63, U 102, V 240.
    let red_only = SlideState {
        current: Some(&red),
        previous: None,
        progress: 1.0,
        transition: Transition::Cut,
    };
    r.render(
        out,
        &Scene {
            slide_media: &[],
            background: None,
            slide: red_only,
            props: None,
            message: None,
            backdrop: None,
            column: &[],
        },
    );
    // A fully opaque frame goes out as plain UYVY by default; this check is about the UYVA conversion.
    let drop_opaque_plane = r.ndi_opaque_uyvy;
    r.ndi_opaque_uyvy = false;
    let ndi = r.read_ndi(out, true, true);
    r.ndi_opaque_uyvy = drop_opaque_plane;
    let uyvy = &ndi[..4];
    let alpha = ndi[(W * H * 2) as usize];
    if uyvy
        .iter()
        .zip([102u8, 63, 240, 63])
        .any(|(g, w)| g.abs_diff(w) > 1)
        || alpha != 255
    {
        return Err(format!(
            "NDI UYVA of red: got U Y V Y {uyvy:?} alpha {alpha}, want [102, 63, 240, 63] alpha 255"
        ));
    }
    Ok(())
}

/// Text backdrop over a white frame: between two lines of a lyric the backdrop is full, so the white
/// is brought under the luminance ceiling (0.1, sRGB 89); far from the text the frame stays white.
/// The scrim on a transparent frame: 55 % black there and at the frame's side at that height,
/// nothing far above. Glass over the white frame, half-way through a change to the same text:
/// under its tint the white is dark between the lines; far from the text the frame stays white.
fn check_backdrop(
    r: &mut Renderer,
    out: &mut renderer::Output,
    dir: &std::path::Path,
) -> Result<(), String> {
    let lyric = demo_lyric(
        300,
        "HARK! THE HERALD ANGELS SING,\n\"GLORY TO THE NEWBORN KING!\"",
    );
    // the middle of the gap between the two lines, at the centre column
    let cover = r.text_reference(&lyric, W, H);
    let inked: Vec<bool> = (0..H)
        .map(|y| (W / 4..3 * W / 4).any(|x| cover[(y * W + x) as usize] > 0.0))
        .collect();
    let first = inked.iter().position(|&i| i).ok_or("lyric has no ink")? as u32;
    let gap_start = first
        + inked[first as usize..]
            .iter()
            .position(|&i| !i)
            .ok_or("one line")? as u32;
    let gap_len = inked[gap_start as usize..]
        .iter()
        .position(|&i| i)
        .ok_or("one line")? as u32;
    let gap = gap_start + gap_len / 2;
    let mut glass = lyric.clone();
    glass.id += 1;
    for e in &mut glass.elements {
        if let Element::Text { style, .. } = e {
            style.band_mode = renderer::BandMode::Glass;
        }
    }
    for (kind, background, name, lyric, progress) in [
        (
            Backdrop::Soften,
            Some(Fill::Color([1.0; 4])),
            "backdrop-soften.png",
            &lyric,
            1.0,
        ),
        (Backdrop::Scrim, None, "backdrop-scrim.png", &lyric, 1.0),
        (
            Backdrop::Glass,
            Some(Fill::Color([1.0; 4])),
            "backdrop-glass.png",
            &glass,
            0.5,
        ),
    ] {
        let previous = (progress < 1.0).then_some(lyric);
        r.render(
            out,
            &Scene {
                slide_media: &[],
                background,
                slide: SlideState {
                    current: Some(lyric),
                    previous,
                    progress,
                    transition: Transition::Dissolve,
                },
                props: None,
                message: None,
                backdrop: Some(TextBackdrop {
                    kind,
                    current: Some(lyric),
                    previous,
                    progress,
                    color: [0.0, 0.0, 0.0, 0.55],
                }),
                column: &[],
            },
        );
        let px = r.read_rgba(out, AlphaMode::Premultiplied);
        save_px(&px, &dir.join(name));
        let at = |x: u32, y: u32| {
            let i = ((y * W + x) * 4) as usize;
            [px[i], px[i + 1], px[i + 2], px[i + 3]]
        };
        let (mid, corner) = (at(W / 2, gap), at(8, 8));
        let ok = match kind {
            Backdrop::Soften | Backdrop::Glass => mid[..3].iter().all(|c| *c <= 90) && corner == [255; 4],
            Backdrop::Scrim => {
                mid[3].abs_diff(140) <= 3
                    && mid[..3] == [0, 0, 0]
                    && at(2, gap) == mid
                    && corner[3] == 0
            }
        };
        if !ok {
            return Err(format!(
                "{kind:?}: between the lines {mid:?}, far away {corner:?} (soften, glass: rgb <= 90 then white; scrim: black at alpha 140 then clear)"
            ));
        }
    }
    Ok(())
}

/// Check real glyphs, outlines and shadows, including an interrupted transition on the same output.
fn check_reveals(r: &mut Renderer, out: &mut renderer::Output, dir: &std::path::Path) -> Result<(), String> {
    let lyric = demo_lyric(401, "KAMI DATANG\nDENGAN SYUKUR");
    let before = demo_lyric(402, "TERANG");
    let mut render = |slide: SlideState<'_>| {
        r.render(out, &Scene { slide, background: None, slide_media: &[], props: None, message: None, backdrop: None, column: &[] });
        r.read_rgba(out, AlphaMode::Premultiplied)
    };
    let old = render(still(&before));
    let full = render(still(&lyric));
    let mut last = Vec::new();
    for group in [TextGroup::Line, TextGroup::Word, TextGroup::Character,
        TextGroup::FocusCharacters, TextGroup::FocusWords, TextGroup::PopWords,
        TextGroup::WaveCharacters, TextGroup::SlideLines, TextGroup::ZoomLines,
        TextGroup::LightSweep, TextGroup::UnveilLines, TextGroup::CurtainLines, TextGroup::GatherLines, TextGroup::CascadeLetters,
        TextGroup::SwingWords, TextGroup::BounceWords, TextGroup::FoldWords, TextGroup::ScatterLetters, TextGroup::ElasticLines] {
        let cue = |progress| SlideState {
            current: Some(&lyric), previous: Some(&before),
            transition: Transition::Reveal(group, renderer::TextOrder::Start), progress,
        };
        if render(cue(0.)) != old {
            return Err(format!("{group:?}: the first frame changed the previous lyric"));
        }
        let mid = render(cue(0.44));
        save_px(&mid, &dir.join(format!("reveal-{group:?}.png")));
        if mid == last || mid == full || !mid.chunks_exact(4).any(|p| p[3] > 64) {
            return Err(format!("{group:?}: missing or indistinct stagger"));
        }
        last = mid;
        let landed = render(cue(0.9999));
        if landed.iter().zip(&full).filter(|(a,b)| a.abs_diff(**b) > 2).count() > 50 {
            return Err(format!("{group:?}: lyric jumps as it settles"));
        }
        if render(cue(1.)) != full {
            return Err(format!("{group:?}: the final frame differs from the static lyric"));
        }
    }
    let mut frames = Vec::new();
    for order in [renderer::TextOrder::Start, renderer::TextOrder::Center, renderer::TextOrder::End] {
        let mid = render(SlideState { transition: Transition::Reveal(TextGroup::Word, order),
            progress: 0.42, ..still(&lyric) });
        if frames.contains(&mid) { return Err("reveal directions look identical".into()); }
        frames.push(mid);
    }
    for (scale, dy) in [(1.04, 0.), (0.96, 0.), (1., 0.02), (1., -0.02)] {
        let moved = render(SlideState { transition: Transition::Drift { scale, dy }, ..still(&lyric) });
        if moved == full { return Err("no motion after reveal".into()); }
        let exit = render(SlideState { current: Some(&before), previous: Some(&lyric), progress: 0.,
            transition: Transition::Reveal(TextGroup::Line, renderer::TextOrder::Start) });
        if moved != exit { return Err("motion jumped at the next take".into()); }
    }
    // A repeated line stays legible even during the gap in a normal reveal.
    // The bottom line changes and must still follow the selected stagger.
    let repeat = demo_lyric(405, "KAMI DATANG\nMENYEMBAH-MU");
    let old_repeat = render(still(&repeat));
    let mut accents = vec![];
    for (accent, continuity) in (0..=6).map(|i| (i, 0)).chain((1..=6).map(|i| (0, i))) {
        let mut next = lyric.clone();
        next.id = 420 + (accent + continuity * 10) as u64;
        if let Element::Text { style, .. } = &mut next.elements[0] {
            style.lyric = Some(renderer::LyricMotion { phrase: "DATANG".into(), accent, continuity });
        }
        let cue = |progress| SlideState {
            current: Some(&next), previous: Some(&repeat),
            transition: Transition::Reveal(TextGroup::Line, renderer::TextOrder::Start), progress,
        };
        let name = format!("lyric-{accent}-{continuity}");
        if render(cue(0.)) != old_repeat { return Err(format!("{name}: first frame changed")); }
        let mid = render(cue(if continuity == 0 { 0.35 } else { 0.20 }));
        save_px(&mid, &dir.join(format!("{name}.png")));
        if continuity == 0 {
            if accents.contains(&mid) { return Err(format!("{name}: indistinct accent")); }
            accents.push(mid);
        } else if continuity <= 2 {
            let top = (W * (H / 2 - 20) * 4) as usize;
            if mid[..top] != old_repeat[..top] { return Err(format!("{name}: held text blinked")); }
            let changed = render(SlideState { previous: Some(&before), ..cue(0.20) });
            if changed == mid { return Err(format!("{name}: reused an unrelated lyric")); }
        } else if matches!(continuity, 3 | 4 | 6) {
            // The returning verse must not have the old refrain behind it.
            for p in [0.2, 0.35, 0.5, 0.75] {
                if render(cue(p)) != render(SlideState { previous: None, ..cue(p) }) {
                    return Err(format!("{name}: old and new lyrics overlap at {p}"));
                }
            }
        }
        if render(cue(0.9999)).iter().zip(&full).filter(|(a,b)| a.abs_diff(**b) > 2).count() > 50
            || render(cue(1.)) != full {
            return Err(format!("{name}: lyric did not settle"));
        }
    }
    // On Stage the current lyric enters over a fully visible clock. Reuse
    // the same layer ID through the entrance, its final frame and a replay.
    let mut clock = demo_lyric(403, "09:45");
    if let Element::Text { rect, .. } = &mut clock.elements[0] { *rect = [60., 0., 460., 125.]; }
    let clock_only = render(still(&clock));
    let mut stage = clock.clone();
    stage.id = 404;
    stage.elements.extend(lyric.elements.clone());
    let mut animate = |p: Option<f32>| {
        if let Element::Text { style, .. } = &mut stage.elements[1] {
            style.stage_entry = p.map(|p| (TextGroup::FocusWords, renderer::TextOrder::Start, p));
        }
        r.render(out, &Scene { slide: still(&stage), background: None, slide_media: &[], props: None, message: None, backdrop: None, column: &[] });
        r.read_rgba(out, AlphaMode::Premultiplied)
    };
    let first = animate(Some(0.));
    let mid = animate(Some(0.48));
    let end = animate(None);
    if first != clock_only || mid[..1920*125*4] != first[..1920*125*4] || first == mid || mid == end || animate(Some(0.)) != first {
        return Err("stage lyric did not advance or replay".into());
    }
    Ok(())
}

fn save(r: &Renderer, out: &renderer::Output, path: &std::path::Path, mode: AlphaMode) {
    save_px(&r.read_rgba(out, mode), path);
}

fn save_px(px: &[u8], path: &std::path::Path) {
    image::save_buffer(path, px, W, H, image::ExtendedColorType::Rgba8).expect("write png");
}

fn still(current: &Slide) -> SlideState<'_> {
    SlideState {
        current: Some(current),
        previous: None,
        progress: 1.0,
        transition: Transition::Cut,
    }
}

/// GPU milliseconds per 1080p frame, from timestamps around render(), each scene 300 frames at
/// real-time spacing as the frame loop runs them: a picture background with a two-line lyric
/// (110 px, larger than the church's 60 px, so a larger backdrop), then the same with the text
/// backdrop, the scrim, some ready backgrounds, and a text entrance halfway.
fn visuals_bench(r: &mut Renderer, out: &mut renderer::Output, dir: &std::path::Path) {
    let lyric = demo_lyric(
        1,
        "HARK! THE HERALD ANGELS SING,\n\"GLORY TO THE NEWBORN KING!\"",
    );
    let before = demo_lyric(
        2,
        "PEACE ON EARTH AND MERCY MILD,\nGOD AND SINNERS RECONCILED",
    );
    // a detailed picture: per-pixel noise, so nothing is cheaper than on a real frame
    let picture: Vec<u8> = (0..W * H)
        .flat_map(|i| {
            let v = (i.wrapping_mul(2654435761) >> 24) as u8;
            [v, v / 2 + 60, 255 - v, 255]
        })
        .collect();
    let picture = r.upload_image(W, H, &picture);
    let mut made = |name| {
        let id = r.add_made(std::sync::Arc::new(background::ready(name).expect("a ready background").recipe.clone()));
        r.finish_made(id);
        (name, Fill::Media(id))
    };
    let backgrounds = [("picture", Fill::Media(picture)), made("laut-tenang"), made("jumat-agung-batu-terbelah"), made("minggu-biasa-gravir-pohon")];
    let still = SlideState {
        current: Some(&lyric),
        previous: None,
        progress: 1.0,
        transition: Transition::Cut,
    };
    let entering = SlideState {
        current: Some(&lyric),
        previous: Some(&before),
        progress: 0.5,
        transition: Transition::Enter(16.0),
    };
    let backdrop = |kind| TextBackdrop {
        kind,
        current: Some(&lyric),
        previous: Some(&before),
        progress: 0.5,
        color: [0.0, 0.0, 0.0, 0.55],
    };
    let mut cases: Vec<(String, Scene)> = Vec::new();
    for (name, fill) in backgrounds {
        let scene = Scene {
            background: Some(fill),
            slide_media: &[],
            slide: still,
            props: None,
            message: None,
            backdrop: None,
            column: &[],
        };
        cases.push((format!("{name} + lyric"), scene));
        cases.push((
            format!("{name} + lyric + soften (mid-transition, two text shapes)"),
            Scene {
                backdrop: Some(backdrop(Backdrop::Soften)),
                ..scene
            },
        ));
    }
    let base = cases[0].1;
    cases.push((
        "no background + lyric + scrim".into(),
        Scene {
            background: None,
            backdrop: Some(backdrop(Backdrop::Scrim)),
            ..base
        },
    ));
    cases.push((
        "picture + lyric entering (Enter, halfway)".into(),
        Scene {
            slide: entering,
            ..base
        },
    ));
    cases.push((
        "picture + lyric by word (halfway)".into(),
        Scene {
            slide: SlideState { transition: Transition::Reveal(TextGroup::Word, renderer::TextOrder::Start), ..entering },
            ..base
        },
    ));
    cases.push((
        "picture + lyric focusing by character (halfway)".into(),
        Scene {
            slide: SlideState { transition: Transition::Reveal(TextGroup::FocusCharacters, renderer::TextOrder::Start), ..entering },
            ..base
        },
    ));
    for slide in [&lyric, &before] {
        r.preload(out, slide);
    }
    let mut baseline = None;
    for (i, (name, scene)) in cases.iter().enumerate() {
        let mut ms = Vec::new();
        for f in 0..330 {
            r.update(f as f64 / FPS);
            r.render(out, scene);
            let Some(t) = r.render_gpu_ms() else {
                eprintln!("no GPU timestamps inside command encoders on this GPU and backend");
                std::process::exit(1);
            };
            if f >= 30 {
                ms.push(t); // the first frames build pipelines and caches
            }
            std::thread::sleep(Duration::from_secs_f64(1.0 / FPS));
        }
        ms.sort_by(f64::total_cmp);
        let (median, p95) = (ms[ms.len() / 2], ms[ms.len() * 95 / 100]);
        let base = *baseline.get_or_insert(median);
        println!(
            "{name}: GPU median {median:.3} ms, p95 {p95:.3} ms, {:+.3} ms against picture + lyric",
            median - base
        );
        save(
            r,
            out,
            &dir.join(format!("bench-{i}.png")),
            AlphaMode::Opaque,
        );
    }
}
