//! Renders the slides of library presentations to PNG, as an output would show them over black.
//! Usage: render_song <library.json> <name filter> [out_dir] [--system-fonts] [--limit N]

use engine::model::Library;

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let flag = |f: &str| args.iter().any(|a| a == f);
    let limit: usize = args
        .iter()
        .position(|a| a == "--limit")
        .and_then(|i| args.get(i + 1))
        .and_then(|n| n.parse().ok())
        .unwrap_or(12);
    let positional: Vec<&String> = args
        .iter()
        .enumerate()
        .filter(|(i, a)| !a.starts_with("--") && (*i == 0 || args[i - 1] != "--limit"))
        .map(|(_, a)| a)
        .collect();
    let (lib_path, filter) = (
        positional.first().expect("library.json"),
        positional.get(1).expect("name filter").to_lowercase(),
    );
    let out = std::path::PathBuf::from(positional.get(2).map_or("out", |s| s.as_str()));
    let lib: Library = serde_json::from_slice(&std::fs::read(lib_path).expect("read library"))
        .expect("parse library");
    // Server-side preparation uses the same arrangement and planner as Live.
    if flag("--motion-brief") {
        let mut songs = lib.presentations.iter().filter(|p| {
            matches!(p.library.as_str(), "Song" | "SING") && p.name.to_lowercase() == filter
        });
        let song = songs.next().expect("song title not found");
        assert!(songs.next().is_none(), "ambiguous song title");
        let order = core::show::playing_order(song, None, &[]);
        let cues: Vec<_> = core::show::song_plan(song, &order, 0).iter()
            .filter(|c| c.energy > 0.)
            .map(|c| serde_json::json!({"theme":c.theme, "artwork":c.artwork, "section":c.section,
                "energy":c.energy, "profile":c.profile})).collect();
        println!("{}", serde_json::json!({"slug":core::song_scenes::slug(&song.name), "cues":cues}));
        return;
    }
    let font = include_bytes!("../../../assets/fonts/NotoSans-Black.ttf").to_vec();
    let mut r = renderer::Renderer::new(font, flag("--system-fonts"));
    let mut target = r.output(1920, 1080);
    let mut media = core::slides::Media::default();
    let mut id = 1u64;
    for p in lib
        .presentations
        .iter()
        .filter(|p| p.name.to_lowercase().contains(&filter))
        .take(3)
    {
        let dir = out.join(sanitize(&format!("{} - {}", p.library, p.name)));
        std::fs::create_dir_all(&dir).expect("output dir");
        let slides = p.slides_in_order();
        println!(
            "{} / {}: {} slides, arrangement {:?}",
            p.library,
            p.name,
            slides.len(),
            p.selected_arrangement
                .as_ref()
                .and_then(|a| p.arrangements.iter().find(|x| &x.id == a))
                .map(|a| &a.name)
        );
        for (i, s) in slides.iter().enumerate().take(limit) {
            let (mut slide, complete) =
                core::slides::render_slide(s, id, 1920.0, 1080.0, &mut media);
            if !complete {
                media.finish(&mut r); // images decode on worker threads; a still waits for them
                slide = core::slides::render_slide(s, id, 1920.0, 1080.0, &mut media).0;
            }
            id += 1;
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
            let group = p
                .groups
                .iter()
                .find(|g| g.slides.iter().any(|x| x.id == s.id))
                .map_or("", |g| g.name.as_str());
            image::save_buffer(
                dir.join(format!("{:02} {}.png", i + 1, sanitize(group))),
                &px,
                1920,
                1080,
                image::ExtendedColorType::Rgba8,
            )
            .expect("png");
        }
    }
}

fn sanitize(s: &str) -> String {
    s.chars()
        .map(|c| {
            if c.is_alphanumeric() || " -_".contains(c) {
                c
            } else {
                '_'
            }
        })
        .collect()
}
