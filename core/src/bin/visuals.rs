//! Before/after frames and text contrast of the look options (text backdrop, quiet entrances) and
//! the generated backgrounds, on the church's real slides over real background frames, through the
//! path the frame loop takes (show::frame). The room screen includes the background. The
//! Broadcast lower third is composited over the background frame as a stand-in camera.
//! Usage: visuals <library.json> <out_dir> [--backgrounds <dir of .jpg/.png>] [--system-fonts]
//!   [--shots-every N]: pictures for every Nth background frame only (contrast for all of them)

use core::show::{self, Cache, Show};
use engine::kind::{Kind, kind};
use engine::model::{Entrance, Library, Presentation, Screen, TextBackdrop};
use renderer::{AlphaMode, Element, Output, Renderer, Scene, SlideState, Transition};
use std::path::{Path, PathBuf};
use std::sync::Arc;

const FPS: f64 = 30000.0 / 1001.0;
const W: u32 = 1920;
const H: u32 = 1080;
const MADE: [&str; 3] = [
    "laut-tenang",
    "jumat-agung-tiga-salib",
    "jumat-agung-gravir-salib",
];

fn main() -> Result<(), String> {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let opt = |name: &str| {
        args.iter()
            .position(|a| a == name)
            .and_then(|i| args.get(i + 1))
    };
    if args.len() < 2 {
        eprintln!(
            "Usage: visuals <library.json> <out_dir> [--backgrounds <dir>] [--shots-every N]"
        );
        std::process::exit(2);
    }
    let (lib_path, out) = (&args[0], PathBuf::from(&args[1]));
    std::fs::create_dir_all(&out).expect("out dir");
    let mut lib: Library =
        serde_json::from_slice(&std::fs::read(lib_path).expect("library")).expect("parse library");
    core::presets::gkbj::prepare(&mut lib, &[]);
    let samples = samples(&lib);
    let Some(main) = lib.main_screen().filter(|_| !samples.is_empty()) else {
        eprintln!("Select a library with a room screen and at least one song with text.");
        std::process::exit(2);
    };
    let broadcast = lib.screens.iter().find(|s| {
        !s.stage
            && s.output != "none"
            && (s.name.eq_ignore_ascii_case("Broadcast") || s.id.eq_ignore_ascii_case("Broadcast"))
    });
    let font = include_bytes!("../../../assets/fonts/NotoSans-Black.ttf").to_vec();
    let mut r = Renderer::new(font, args.iter().any(|a| a == "--system-fonts"));
    let mut backgrounds: Vec<String> = opt("--backgrounds").map_or(Vec::new(), |dir| {
        let mut v: Vec<String> = std::fs::read_dir(dir)
            .expect("backgrounds dir")
            .filter_map(|e| e.ok().map(|e| e.path()))
            .filter(|p| p.extension().is_some_and(|x| x == "jpg" || x == "png"))
            .map(|p| p.to_string_lossy().into_owned())
            .collect();
        v.sort();
        v
    });
    backgrounds.extend(MADE.iter().map(|n| format!("{}{n}", background::PATH)));
    let every = opt("--shots-every")
        .and_then(|n| n.parse::<usize>().ok())
        .unwrap_or(1)
        .max(1);
    let mut output = r.output(W, H);
    let with = |backdrop: TextBackdrop, entrance: Entrance| {
        let mut l = lib.clone();
        for look in &mut l.looks {
            look.text_backdrop = backdrop;
            look.entrance = entrance;
        }
        l
    };
    let (boxed, soft) = (
        with(TextBackdrop::Slide, Entrance::None),
        with(TextBackdrop::Soften, Entrance::None),
    );
    let mut csv = String::from("background,sample,mode,feed,p5,median,min,share_4_5,share_7\n");
    for (bi, bg) in backgrounds.iter().enumerate() {
        let shots = bi % every == 0 || bg.starts_with(background::PATH);
        let bg_name = Path::new(bg.trim_start_matches(background::PATH))
            .file_stem()
            .map_or(bg.clone(), |s| s.to_string_lossy().into_owned());
        let camera = (!bg.starts_with(background::PATH)).then(|| load_rgba(bg));
        for (si, (p, index)) in samples.iter().enumerate() {
            let mut pair = Vec::new();
            for (mode, l) in [("box", &boxed), ("soften", &soft)] {
                let mut show = Show::new(l, Arc::new((*p).clone()), 0);
                show.go(*index, 0.0); // its actions first: a media action would replace the background
                show.set_look("Lirik");
                show.set_background(Some(bg.clone()));
                show.settle();
                let mut cache = Cache::default();
                let now = 20.0;
                let (led, f) = shot(&show, main, now, &mut cache, &mut r, &mut output);
                let (slide, under) = without_text(&mut r, &mut output, &f, main)?;
                let stats = contrast(&mut r, slide, &under);
                csv.push_str(&row(&bg_name, si, mode, "led", &stats));
                pair.push(led);
                if let (Some(cam), Some(stream)) = (&camera, broadcast) {
                    let (b_px, bf) = shot(&show, stream, now, &mut cache, &mut r, &mut output);
                    let (lower, bare) = without_text(&mut r, &mut output, &bf, stream)?;
                    let comp = over(&b_px, cam);
                    let under = over(&bare, cam);
                    let stats = contrast(&mut r, lower, &under);
                    csv.push_str(&row(&bg_name, si, mode, "broadcast", &stats));
                    if si == 0 && shots {
                        save(
                            &out.join(format!("broadcast-{mode} {bg_name}.png")),
                            &comp,
                            W,
                            H,
                        );
                    }
                }
            }
            if !shots {
                continue;
            }
            let name = format!("led {si} {bg_name}");
            save_pair(
                &out.join(format!("{name} (box and soften).png")),
                &pair[0],
                &pair[1],
            );
            if si == 0 {
                save(&out.join(format!("{name} soften.png")), &pair[1], W, H);
            }
        }
    }
    for name in MADE {
        let made = r.add_made(Arc::new(
            background::ready(name).expect(name).recipe.clone(),
        ));
        r.finish_made(made);
        for t in [0.0, 30.0] {
            r.update(t);
            r.render(
                &mut output,
                &Scene {
                    background: Some(renderer::Fill::Living(made, [0.; 2])),
                    slide_media: &[],
                    slide: SlideState {
                        current: None,
                        previous: None,
                        progress: 1.0,
                        transition: Transition::Cut,
                    },
                    props: None,
                    message: None,
                    backdrop: None,
                    column: &[],
                },
            );
            let px = r.read_rgba(&output, AlphaMode::Opaque);
            save(
                &out.join(format!("generated {name} at {t} s.png")),
                &px,
                W,
                H,
            );
        }
    }
    std::fs::write(out.join("contrast.csv"), &csv).expect("csv");
    summary(&csv);
    entrance_strip(&lib, &samples, main, &mut r, &mut output, &out);
    Ok(())
}

/// Sample enabled lyrics from the supplied library, including the public test library.
fn samples(lib: &Library) -> Vec<(&Presentation, usize)> {
    lib.presentations
        .iter()
        .filter(|p| matches!(p.library.as_str(), "Song" | "SING"))
        .filter_map(|p| {
            let index = p
                .slides_in_order()
                .iter()
                .position(|s| s.enabled && kind(p, s) == Some(Kind::Lyrics))?;
            Some((p, index))
        })
        .take(2)
        .collect()
}

fn alpha(screen: &Screen) -> AlphaMode {
    if screen.alpha {
        AlphaMode::Straight
    } else {
        AlphaMode::Opaque
    }
}

/// Use the same alpha mode as the live screen snapshot.
fn shot(
    show: &Show,
    screen: &Screen,
    now: f64,
    cache: &mut Cache,
    r: &mut Renderer,
    out: &mut Output,
) -> (Vec<u8>, show::Frame) {
    show::frame(show, screen, now, FPS, cache, r); // asks for its pictures
    cache.finish_media(r);
    r.update(now);
    let f = show::frame(show, screen, now, FPS, cache, r);
    r.render(out, &f.scene());
    (r.read_rgba(out, alpha(screen)), f)
}

/// The frame with its slide's text left out, backdrop kept (what the text sits on), straight alpha.
fn without_text<'a>(
    r: &mut Renderer,
    out: &mut Output,
    f: &'a show::Frame,
    screen: &Screen,
) -> Result<(&'a renderer::Slide, Vec<u8>), String> {
    let slide = f
        .current
        .as_ref()
        .ok_or_else(|| format!("No lyric slide on {}. Check the active look.", screen.name))?;
    let bare = renderer::Slide {
        id: slide.id ^ 0x5eed,
        elements: slide
            .elements
            .iter()
            .filter(|e| !matches!(e, Element::Text { .. }))
            .cloned()
            .collect(),
    };
    let scene = Scene {
        slide: SlideState {
            current: Some(&bare),
            previous: None,
            progress: 1.0,
            transition: Transition::Cut,
        },
        ..f.scene()
    };
    r.render(out, &scene);
    Ok((slide, r.read_rgba(out, alpha(screen))))
}

/// `top` (straight alpha) keyed over `bottom` in gamma space, opaque.
fn over(top: &[u8], bottom: &[u8]) -> Vec<u8> {
    top.chunks(4)
        .zip(bottom.chunks(4))
        .flat_map(|(t, b)| {
            let a = t[3] as f32 / 255.0;
            let mix = |i: usize| (t[i] as f32 * a + b[i] as f32 * (1.0 - a)).round() as u8;
            [mix(0), mix(1), mix(2), 255]
        })
        .collect()
}

fn linear(c: u8) -> f32 {
    let c = c as f32 / 255.0;
    if c <= 0.04045 {
        c / 12.92
    } else {
        ((c + 0.055) / 1.055).powf(2.4)
    }
}

/// WCAG contrast of white text against what it sits on, over every pixel the text's fill covers by
/// half or more: 5th percentile, median, minimum, and the shares at 4.5:1 and 7:1 or better.
fn contrast(r: &mut Renderer, slide: &renderer::Slide, under: &[u8]) -> [f32; 5] {
    let cover = r.text_reference(slide, W, H);
    let mut c: Vec<f32> = cover
        .iter()
        .zip(under.chunks(4))
        .filter(|(k, _)| **k >= 0.5)
        .map(|(_, p)| {
            let l = 0.2126 * linear(p[0]) + 0.7152 * linear(p[1]) + 0.0722 * linear(p[2]);
            1.05 / (l + 0.05)
        })
        .collect();
    if c.is_empty() {
        return [0.0; 5];
    }
    c.sort_by(f32::total_cmp);
    let share = |x: f32| c.iter().filter(|v| **v >= x).count() as f32 / c.len() as f32;
    [
        c[c.len() / 20],
        c[c.len() / 2],
        c[0],
        share(4.5),
        share(7.0),
    ]
}

fn row(bg: &str, sample: usize, mode: &str, feed: &str, s: &[f32; 5]) -> String {
    let bg = bg.replace(['\r', '\n'], " ").replace('"', "\"\"");
    format!(
        "\"{bg}\",{sample},{mode},{feed},{:.2},{:.2},{:.2},{:.4},{:.4}\n",
        s[0], s[1], s[2], s[3], s[4]
    )
}

/// Per mode and feed over every background and sample: the worst 5th percentile, the median of the
/// medians, and how many backgrounds keep 95 % of the text pixels at 4.5:1 or better.
fn summary(csv: &str) {
    let rows: Vec<Vec<&str>> = csv
        .lines()
        .skip(1)
        .map(|l| {
            // Only the file name can contain commas.
            let mut parts: Vec<_> = l.rsplitn(9, ',').collect();
            parts.reverse();
            parts
        })
        .collect();
    for feed in ["led", "broadcast"] {
        for mode in ["box", "soften"] {
            let sel: Vec<&Vec<&str>> = rows
                .iter()
                .filter(|r| r[2] == mode && r[3] == feed)
                .collect();
            if sel.is_empty() {
                continue;
            }
            let num = |r: &Vec<&str>, i: usize| r[i].parse::<f32>().unwrap_or(0.0);
            let worst = sel.iter().map(|r| num(r, 4)).fold(f32::MAX, f32::min);
            let mut med: Vec<f32> = sel.iter().map(|r| num(r, 5)).collect();
            med.sort_by(f32::total_cmp);
            let ok = sel.iter().filter(|r| num(r, 4) >= 4.5).count();
            println!(
                "{feed} {mode}: {} frames, p5 contrast worst {worst:.2}, median of medians {:.2}, p5 >= 4.5:1 on {ok}",
                sel.len(),
                med[med.len() / 2],
            );
        }
    }
}

/// The text of the next slide coming in with the Rise entrance, every 40 ms, on the LED wall
/// with a softened backdrop, the top half of the frame stacked frame under frame.
fn entrance_strip(
    lib: &Library,
    samples: &[(&Presentation, usize)],
    main: &Screen,
    r: &mut Renderer,
    output: &mut Output,
    out: &Path,
) {
    let mut l = lib.clone();
    for look in &mut l.looks {
        look.text_backdrop = TextBackdrop::Soften;
        look.entrance = Entrance::Rise;
    }
    let Some(&(p, index)) = samples.iter().find(|(p, i)| {
        p.slides_in_order()
            .get(i + 1)
            .is_some_and(|s| s.enabled && kind(p, s) == Some(Kind::Lyrics))
    }) else {
        return;
    };
    let mut show = Show::new(&l, Arc::new(p.clone()), 0);
    show.set_look("Lirik");
    show.set_background(Some(format!("{}laut-tenang", background::PATH)));
    show.go(index, 0.0);
    show.go(index + 1, 10.0);
    let mut cache = Cache::default();
    let mut strip = Vec::new();
    let frames = 8;
    for k in 0..frames {
        let now = 10.0 + k as f64 * 0.04;
        let (s, _) = shot(&show, main, now, &mut cache, r, output);
        strip.extend_from_slice(&s[..(W * H / 2 * 4) as usize]);
    }
    save(
        &out.join("entrance rise every 40 ms.png"),
        &strip,
        W,
        H / 2 * frames,
    );
}

fn load_rgba(path: &str) -> Vec<u8> {
    let img = image::open(path).expect("background frame").into_rgba8();
    assert_eq!(img.dimensions(), (W, H), "{path} is not 1920x1080");
    img.into_raw()
}

fn save(path: &Path, px: &[u8], w: u32, h: u32) {
    image::save_buffer(path, px, w, h, image::ExtendedColorType::Rgba8).expect("png");
}

/// Two frames side by side at half size.
fn save_pair(path: &Path, a: &[u8], b: &[u8]) {
    let (hw, hh) = (W / 2, H / 2);
    let mut px = vec![0u8; (W * hh * 4) as usize];
    for (side, src) in [a, b].iter().enumerate() {
        for y in 0..hh {
            for x in 0..hw {
                for c in 0..4 {
                    let at = |dx: u32, dy: u32| {
                        src[(((2 * y + dy) * W + 2 * x + dx) * 4 + c) as usize] as u32
                    };
                    let v = (at(0, 0) + at(1, 0) + at(0, 1) + at(1, 1)) / 4;
                    px[((y * W + side as u32 * hw + x) * 4 + c) as usize] = v as u8;
                }
            }
        }
    }
    save(path, &px, W, hh);
}

#[test]
fn samples_follow_playable_lyrics_on_the_three_active_outputs() {
    let mut lib: Library =
        serde_json::from_str(include_str!("../../tests/data/church-autolook.json")).unwrap();
    core::presets::gkbj::prepare(&mut lib, &[]);
    assert_eq!(lib.screens.len(), 3);
    let sample = samples(&lib)[0];
    let id = sample.0.id.clone();
    let (g, s) = show::playing_order(sample.0, None, &[])[sample.1];
    lib.presentations
        .iter_mut()
        .find(|p| p.id == id)
        .unwrap()
        .groups[g]
        .slides[s]
        .enabled = false;
    let next = samples(&lib);
    assert_eq!(next.len(), 2);
    for (p, index) in next {
        let (g, s) = show::playing_order(p, None, &[])[index];
        let slide = &p.groups[g].slides[s];
        assert!(slide.enabled);
        assert_eq!(kind(p, slide), Some(Kind::Lyrics));
    }
}
