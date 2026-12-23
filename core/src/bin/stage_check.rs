//! Stage check (2026-12-11): what the singers' monitor shows for an announcement. The church's
//! announcement stage layout ("Full", "Pengumuman" after the cutover) shows a picture of another
//! output, through a link to an output their configuration no longer has. This renders the Screen
//! output and the Stage Screen for the first slide of WOW - SLD BREAK TIME 2 through the core's own
//! path, offscreen, draws the stage's pictures of other outputs as the frame loop does, and compares
//! the stage's picture of Screen with the Screen output pixel by pixel; then once more without the
//! fallback, as before the fix.
//!
//! Usage: stage_check --library library.json [--cutover] [--keep-media]
//! --cutover applies the cutover's steps first (renames, stage actions out, the stale link pointed
//! at Screen). The church's pictures are not on every computer: the slide's picture is replaced by
//! generated colour bars (ffmpeg, FFMPEG_DIR/bin or PATH) unless --keep-media.

use core::cue::{Command, Cue};
use core::show::{self, Cache};
use engine::model::{Element, Library};
use renderer::AlphaMode;
use std::path::Path;

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let opt = |name: &str| {
        args.iter()
            .position(|a| a == name)
            .and_then(|i| args.get(i + 1))
            .cloned()
    };
    let flag = |name: &str| args.iter().any(|a| a == name);
    let path = opt("--library").unwrap_or_else(|| fail("--library library.json"));
    let mut lib: Library = serde_json::from_slice(
        &std::fs::read(&path).unwrap_or_else(|e| fail(&format!("{path}: {e}"))),
    )
    .unwrap_or_else(|e| fail(&e.to_string()));
    let main = lib
        .main_screen()
        .cloned()
        .unwrap_or_else(|| fail("no audience screen"));
    let layout = if flag("--cutover") {
        // the cutover's own steps, as the pass runs them
        let steps = engine::cutover::names(&mut lib).unwrap_or_else(|e| fail(&e));
        engine::cutover::strip_stage_actions(&mut lib);
        let relinked = engine::cutover::relink(&mut lib).is_some();
        println!(
            "cutover: {} naming steps; the stale link pointed at {}: {relinked}",
            steps.len(),
            main.name
        );
        "Pengumuman"
    } else {
        "Full"
    };
    let dir = std::env::temp_dir().join(format!("mypresenter-stage-check-{}", std::process::id()));
    std::fs::create_dir_all(&dir).unwrap_or_else(|e| fail(&e.to_string()));
    let p = lib
        .presentations
        .iter()
        .position(|p| p.name == "WOW - SLD BREAK TIME 2")
        .unwrap_or_else(|| fail("no WOW - SLD BREAK TIME 2"));
    if !flag("--keep-media") {
        let bars = dir.join("bars.png");
        let ffmpeg = std::env::var_os("FFMPEG_DIR")
            .map(|d| Path::new(&d).join("bin").join("ffmpeg"))
            .filter(|p| p.exists() || p.with_extension("exe").exists())
            .unwrap_or_else(|| "ffmpeg".into());
        let ok = std::process::Command::new(&ffmpeg)
            .args([
                "-y",
                "-v",
                "error",
                "-f",
                "lavfi",
                "-i",
                "testsrc2=s=1920x1080",
                "-frames:v",
                "1",
            ])
            .arg(&bars)
            .status()
            .is_ok_and(|s| s.success());
        if !ok {
            fail("ffmpeg could not make the test picture");
        }
        for e in lib.presentations[p]
            .groups
            .iter_mut()
            .flat_map(|g| g.slides.iter_mut())
            .flat_map(|s| s.elements.iter_mut())
        {
            if let Element::Image { path, .. } = e {
                *path = bars.to_string_lossy().into_owned();
            }
        }
    }
    let stage = lib
        .screens
        .iter()
        .find(|s| s.name == "Stage Screen")
        .cloned()
        .unwrap_or_else(|| fail("no Stage Screen"));
    let font = include_bytes!("../../../assets/fonts/NotoSans-Black.ttf").to_vec();
    let mut r = renderer::Renderer::new(font, false);
    println!("adapter: {}", r.adapter());
    let (mut main_out, mut stage_out) = (
        r.output(main.width, main.height),
        r.output(stage.width, stage.height),
    );
    let mut cue = Cue::new(&lib, api::Library::from_model(&lib), None).expect("show");
    let id = lib.presentations[p].id.clone();
    cue.apply(
        Command::GoSlide {
            presentation_id: id,
            index: 0,
            item: None,
        },
        1.0,
    )
    .unwrap_or_else(|e| fail(&e));
    let on = cue
        .telemetry(1.0)
        .stage_layouts
        .into_iter()
        .find(|s| s.0 == stage.id)
        .map(|s| s.1)
        .unwrap_or_default();
    println!(
        "audience screens show look \"{}\", Stage Screen shows \"{on}\" for the announcement{}",
        cue.telemetry(1.0).look.unwrap_or_default(),
        if flag("--cutover") {
            " (automatic)"
        } else {
            ""
        }
    );
    if on != layout {
        cue.apply(
            Command::SetStageLayout {
                screen_id: stage.id.clone(),
                name: layout.into(),
            },
            1.0,
        )
        .unwrap_or_else(|e| fail(&e));
        println!("  (its slide picks \"{on}\" itself; \"{layout}\" picked by hand for this check)");
    }
    cue.show.settle();
    let mut cache = Cache::default();
    let mut compare = |cue: &Cue, label: &str| -> (f64, f64) {
        let mut frames = (None, None);
        for n in 0..6 {
            let t = 2.0 + n as f64 / 30.0;
            r.update(t);
            let f = show::frame(&cue.show, &main, t, 30.0, &mut cache, &mut r);
            r.render(&mut main_out, &f.scene());
            let s = show::frame(&cue.show, &stage, t, 30.0, &mut cache, &mut r);
            r.render(&mut stage_out, &s.scene());
            let views: Vec<_> = s.previews.iter()
                .map(|p| p.view((p.screen_id == main.id).then_some(&main_out)))
                .collect();
            r.draw_previews(&mut stage_out, &views);
            frames = (Some(s.previews.clone()), views.iter().find(|v| v.source.is_some()).map(|v| v.rect));
            cache.finish_media(&mut r);
        }
        let (a, b) = (
            r.read_rgba(&main_out, AlphaMode::Opaque),
            r.read_rgba(&stage_out, AlphaMode::Opaque),
        );
        let luma = |p: &[u8]| 0.2126 * p[0] as f64 + 0.7152 * p[1] as f64 + 0.0722 * p[2] as f64;
        let main_luma = a.chunks_exact(4).map(luma).sum::<f64>() / (a.len() / 4) as f64;
        let Some([x, y, w, h]) = frames.1 else {
            println!(
                "{label}: the stage draws no picture of {} (its layout lists {:?})",
                main.name,
                frames.0.unwrap_or_default()
            );
            return (f64::NAN, 0.0);
        };
        let (sw, mw, mh) = (stage.width as usize, main.width as f64, main.height as f64);
        let (mut diff, mut lum, mut n) = (0.0, 0.0, 0usize);
        // the inner part of the picture: its edges blend with the stage's black at sub-pixel places
        for py in (y + 2.0) as usize..(y + h - 2.0) as usize {
            for px in (x + 2.0) as usize..(x + w - 2.0) as usize {
                let sp = &b[(py * sw + px) * 4..][..4];
                let (mx, my) = (
                    ((px as f64 + 0.5 - x as f64) / w as f64 * mw) as usize,
                    ((py as f64 + 0.5 - y as f64) / h as f64 * mh) as usize,
                );
                let mp = &a[(my * main.width as usize + mx) * 4..][..4];
                diff += (0..3)
                    .map(|c| (sp[c] as f64 - mp[c] as f64).abs())
                    .sum::<f64>()
                    / 3.0;
                lum += luma(sp);
                n += 1;
            }
        }
        let (diff, lum) = (diff / n as f64, lum / n as f64);
        println!(
            "{label}: the stage's picture of {} ({w:.0}x{h:.0} at {x:.0},{y:.0}): mean luma {lum:.1} (the {} output: {main_luma:.1}), mean difference {diff:.2} of 255 per channel over {n} pixels",
            main.name, main.name
        );
        (diff, lum)
    };
    let (diff, lum) = compare(&cue, "with the fallback");
    let fallback = cue.show.stage_fallback.take();
    let before = if flag("--cutover") {
        None
    } else {
        Some(compare(&cue, "without it (before the fix)"))
    };
    cue.show.stage_fallback = fallback;
    let _ = std::fs::remove_dir_all(&dir);
    let ok = diff < 8.0 && lum > 20.0 && before.is_none_or(|b| b.0.is_nan());
    println!(
        "{}",
        if ok {
            "ok   the stage shows the Screen output's picture"
        } else {
            "FAIL"
        }
    );
    if !ok {
        std::process::exit(1);
    }
}

fn fail(msg: &str) -> ! {
    eprintln!("{msg}");
    std::process::exit(2)
}
