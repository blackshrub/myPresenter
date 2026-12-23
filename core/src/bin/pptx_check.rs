//! Reads a PowerPoint file as an import would and reports what the operator needs before the
//! service: the fonts each slide uses (installed, embedded in the file, or missing), builds, and
//! the text kept per slide. With --render it also draws the slides with our own renderer, for the
//! fidelity comparison in docs/import/pptx.md.
//! Usage: pptx_check <deck.pptx> <out_dir> [--system-fonts] [--render] [--pictures <dir>]

use engine::import::pptx;
use engine::model::{Element, Group, Library, Presentation, SourceText};
use std::collections::BTreeMap;
use std::time::Instant;

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let flag = |f: &str| args.iter().any(|a| a == f);
    let pos: Vec<&String> = args.iter().filter(|a| !a.starts_with("--")).collect();
    let (src, out) = (
        pos.first().expect("deck.pptx"),
        std::path::PathBuf::from(pos.get(1).map_or("out", |s| s.as_str())),
    );
    std::fs::create_dir_all(out.join("media")).expect("out dir");

    let t = Instant::now();
    let bytes = std::fs::read(src).expect("read deck");
    let mut deck = pptx::read(&bytes).unwrap_or_else(|e| panic!("{src}: {e}"));
    if flag("--rehearsal") {
        assert!((1..=250).contains(&deck.slides.len()), "slide limit");
        assert!(deck.slides.iter().map(|s| s.builds.len()+1).sum::<usize>() <= 750, "step limit");
        // Public uploads can refer only to images embedded in the package.
        for page in &deck.slides {
            for e in &page.slide.elements {
                if let Element::Image { path, .. } = e {
                    assert!(path.starts_with("pptx:") && !path.contains('\\'), "external image");
                }
            }
        }
    }
    let parse_ms = t.elapsed().as_secs_f64() * 1e3;

    let font = include_bytes!("../../../assets/fonts/NotoSans-Black.ttf").to_vec();
    let mut r = renderer::Renderer::new(font, flag("--system-fonts"));
    // what the machine has, before the deck's own fonts are added
    let mut used: BTreeMap<String, Vec<usize>> = BTreeMap::new();
    for (i, s) in deck.slides.iter().enumerate() {
        for f in &s.fonts {
            used.entry(f.clone()).or_default().push(i + 1);
        }
    }
    let installed: BTreeMap<String, bool> =
        used.keys().map(|f| (f.clone(), r.has_font(f))).collect();
    for f in &deck.embedded {
        if let Some(data) = &f.data {
            r.add_font(data.clone());
        }
    }
    let mut fonts = Vec::new();
    for (name, slides) in &used {
        let emb: Vec<&pptx::EmbeddedFont> = deck
            .embedded
            .iter()
            .filter(|e| e.typeface.eq_ignore_ascii_case(name))
            .collect();
        let status = if installed[name] {
            "installed"
        } else if emb.iter().any(|e| e.data.is_some()) {
            "embedded"
        } else if !emb.is_empty() {
            "embedded but not usable"
        } else {
            "missing"
        };
        if status != "installed" && status != "embedded" {
            println!(
                "Font {status}: {name}, slides {}. Text in it will reflow. Ask the speaker for a PDF of the deck, or to save it with \"Embed fonts in the file\".",
                ranges(slides)
            );
        }
        fonts.push(serde_json::json!({ "name": name, "status": status, "slides": slides, "fs_type": emb.first().map(|e| e.fs_type), "styles": emb.iter().map(|e| e.style.as_str()).collect::<Vec<_>>() }));
    }

    // pictures out to files, the model's Image paths pointing at them
    for (path, data) in &deck.media {
        std::fs::write(out.join("media").join(path.replace('/', "_")), data).expect("write media");
    }
    let media_dir = std::fs::canonicalize(out.join("media")).expect("media dir");
    if flag("--rehearsal") {
        core::import::check_pptx_clips(&mut deck.slides, &media_dir);
    }
    for s in &mut deck.slides {
        for e in &mut s.slide.elements {
            if let Element::Image { path, .. } = e
                && let Some(p) = path.strip_prefix("pptx:")
            {
                *path = media_dir
                    .join(p.replace('/', "_"))
                    .to_string_lossy()
                    .into_owned();
            }
        }
    }
    // Picture mode, the import this research recommends: each slide is the exact picture made by
    // PowerPoint or from the speaker's PDF (<dir>/001.png, ...), and its text, with the build click
    // of each paragraph, is kept in `source_text` for search and the stage.
    if let Some(dir) = args
        .iter()
        .position(|a| a == "--pictures")
        .and_then(|i| args.get(i + 1))
    {
        let dir = std::fs::canonicalize(dir).expect("pictures dir");
        // shortcut: a PDF holds only the slides that are not hidden, in order; a deck whose PDF was
        // saved with hidden slides included would pair them wrongly
        let mut page = 0;
        for s in deck.slides.iter_mut().filter(|s| !s.hidden) {
            page += 1;
            let size = s.slide.size;
            s.slide.elements = vec![Element::Image { group: String::new(),
                name: "Slide".into(),
                rect: [0.0, 0.0, size[0], size[1]],
                path: dir
                    .join(format!("{page:03}.png"))
                    .to_string_lossy()
                    .into_owned(),
                opacity: 1.0,
            }];
            s.slide.background = None;
            s.slide.source_text = Some(SourceText {
                paragraphs: s.paragraphs.clone(),
                clicks: if s.appear.iter().any(|&c| c > 0) {
                    s.appear.clone()
                } else {
                    Vec::new()
                },
            });
        }
    }
    let name = std::path::Path::new(src)
        .file_stem()
        .map_or("deck".into(), |s| s.to_string_lossy().into_owned());
    let lib = Library {
        presentations: vec![Presentation {
            id: name.clone(),
            name: name.clone(),
            library: "Import".into(),
            groups: vec![Group {
                id: "g".into(),
                name: name.clone(),
                slides: deck.slides.iter().map(|s| s.slide.clone()).collect(),
                ..Default::default()
            }],
            ..Default::default()
        }],
        ..Default::default()
    };
    std::fs::write(
        out.join("library.json"),
        serde_json::to_vec_pretty(&lib).expect("json"),
    )
    .expect("write library");

    let mut render_ms = Vec::new();
    if flag("--render") {
        std::fs::create_dir_all(out.join("own")).expect("own dir");
        let mut target = r.output(1920, 1080);
        let mut media = core::slides::Media::default();
        for (i, s) in deck.slides.iter().enumerate() {
            let t = Instant::now();
            let count = if flag("--rehearsal") { s.builds.len() } else { 0 };
            for step in 0..=count {
                let id = ((i as u64 + 1) << 16) | step as u64;
                let slide = if count > 0 || !s.rich.is_empty() || !s.gradients.is_empty() || s.background_gradient.is_some() {
                    core::import::rehearsal_step(s, step, id, &mut r, &mut media).expect("render step")
                } else {
                    let (slide, complete) =
                        core::slides::render_slide(&s.slide, id, 1920.0, 1080.0, &mut media);
                    if complete { slide } else {
                        media.finish(&mut r);
                        core::slides::render_slide(&s.slide, id, 1920.0, 1080.0, &mut media).0
                    }
                };
                let state = renderer::SlideState {
                    current: Some(&slide),
                    previous: None,
                    progress: 1.0,
                    transition: renderer::Transition::Cut,
                };
                r.render(
                    &mut target,
                    &renderer::Scene {
                        slide_media: &[],
                        background: Some(renderer::Fill::Color([0.0, 0.0, 0.0, 1.0])),
                        slide: state,
                        props: None,
                        message: None,
                        backdrop: None,
                        column: &[],
                    },
                );
                let px = r.read_rgba(&target, renderer::AlphaMode::Opaque);
                render_ms.push(t.elapsed().as_secs_f64() * 1e3);
                if flag("--rehearsal") {
                    let name = if step == count { format!("{:03}.jpg", i+1) }
                        else { format!("{:03}-{}.jpg", i+1, step+1) };
                    let full = image::RgbaImage::from_raw(1920, 1080, px.to_vec()).unwrap();
                    image::DynamicImage::ImageRgba8(full).thumbnail(800, 450).to_rgb8()
                        .save(out.join("own").join(name)).expect("save preview");
                    continue;
                }
                image::save_buffer(
                    out.join("own").join(format!("{:03}.png", i + 1)),
                    &px,
                    1920,
                    1080,
                    image::ExtendedColorType::Rgba8,
                )
                .expect("png");
            }
        }
    }

    // The final image alone cannot identify a change of audio, builds or timing.
    use sha2::{Digest, Sha256};
    let media_keys: BTreeMap<_, _> = deck.slides.iter().flat_map(|s| &s.clips)
        .map(|c| &c.file).collect::<std::collections::BTreeSet<_>>().into_iter()
        .filter_map(|k| deck.media.get(k).map(|data| (k, format!("{:x}", Sha256::digest(data))))).collect();
    let playback_key = |s: &pptx::DeckSlide| {
        let data = serde_json::json!([
            s.slide.transition, s.effect_edit, s.transition_edit, s.appear,
            s.clips.iter().map(|c| (c.audio, c.rect, c.start, media_keys.get(&c.file))).collect::<Vec<_>>(),
            s.effect_count, s.simplified_motion, s.fonts, s.opening.phases().collect::<Vec<_>>(),
            s.builds.iter().map(|b| b.phases().collect::<Vec<_>>()).collect::<Vec<_>>(),
        ]);
        format!("{:x}", Sha256::digest(data.to_string()))
    };
    let report = serde_json::json!({
        "file": src,
        "slides": deck.slides.len(),
        "size_emu": deck.size_emu,
        "parse_ms": parse_ms,
        "render_ms": render_ms,
        "fonts": fonts,
        "embedded": deck.embedded.iter().map(|e| serde_json::json!({ "typeface": e.typeface, "style": e.style, "fs_type": e.fs_type, "decoded": e.data.is_some() })).collect::<Vec<_>>(),
        "per_slide": deck.slides.iter().enumerate().map(|(i, s)| serde_json::json!({
            "n": i + 1, "title": s.title, "paragraphs": s.paragraphs, "notes": s.notes,
            "clicks": s.clicks, "builds": s.builds.len(), "hidden": s.hidden,
            "skipped": s.skipped, "fonts": s.fonts, "simplified": s.approximate,
            "playback_key": playback_key(s),
            "clips": s.clips.len(), "missing_media": s.missing_media,
            "audio_failed": s.clips.iter().any(|clip| clip.failed && clip.audio),
            "video_failed": s.clips.iter().any(|clip| clip.failed && !clip.audio),
        })).collect::<Vec<_>>(),
    });
    std::fs::write(
        out.join("report.json"),
        serde_json::to_vec_pretty(&report).expect("json"),
    )
    .expect("write report");
    println!(
        "{src}: {} slides, parsed in {parse_ms:.1} ms, {} fonts used, {} embedded faces, rendered {} slides in {:.0} ms",
        deck.slides.len(),
        used.len(),
        deck.embedded.len(),
        render_ms.len(),
        render_ms.iter().sum::<f64>()
    );
}

/// 1,2,3,5 -> "1-3, 5"
fn ranges(n: &[usize]) -> String {
    let mut out: Vec<String> = Vec::new();
    let mut i = 0;
    while i < n.len() {
        let mut j = i;
        while j + 1 < n.len() && n[j + 1] == n[j] + 1 {
            j += 1;
        }
        out.push(if i == j {
            n[i].to_string()
        } else {
            format!("{}-{}", n[i], n[j])
        });
        i = j + 1;
    }
    out.join(", ")
}
