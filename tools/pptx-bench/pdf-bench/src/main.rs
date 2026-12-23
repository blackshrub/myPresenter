//! Renders every page of a PDF at 1920 px wide with hayro (pure Rust) and, when given its folder,
//! pdfium; times both and counts the text layer's characters per page, for docs/import/pptx.md.
//! Prints numbers only: without an out dir no picture is written, so a private deck can be
//! measured where it is. With an out dir and pdfium it is also the PDF import prototype: the
//! pictures plus `library.json`, one picture slide per page with its text in `source_text`.
//! Usage: pdf-bench <pdf> [out dir] [--pdfium <dir of the pdfium library>]
use engine::model::{Element, Group, Library, Presentation, Slide};
use hayro::hayro_interpret::InterpreterSettings;
use hayro::hayro_syntax::Pdf;
use hayro::vello_cpu::color::palette::css::WHITE;
use hayro::{PixmapSettings, RenderCache, RenderSettings, render};
use pdfium_render::prelude::*;
use std::time::{Duration, Instant};

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let lib = args
        .iter()
        .position(|a| a == "--pdfium")
        .and_then(|i| args.get(i + 1))
        .cloned();
    let pos: Vec<&String> = args
        .iter()
        .enumerate()
        .filter(|(i, a)| !a.starts_with("--") && (*i == 0 || args[i - 1] != "--pdfium"))
        .map(|(_, a)| a)
        .collect();
    let file = pos.first().expect("pdf");
    let out = pos.get(1).map(std::path::PathBuf::from);
    let bytes = std::fs::read(file).expect("read pdf");

    let t = Instant::now();
    let pdf = Pdf::new(bytes.clone()).expect("hayro: parse pdf");
    let open = t.elapsed();
    let (cache, settings) = (RenderCache::new(), InterpreterSettings::default());
    let mut total = Duration::ZERO;
    for (i, page) in pdf.pages().iter().enumerate() {
        let s = 1920.0 / page.render_dimensions().0;
        let t = Instant::now();
        let px = render(
            page,
            &cache,
            &settings,
            &RenderSettings::default(),
            &PixmapSettings {
                x_scale: s,
                y_scale: s,
                bg_color: WHITE,
            },
        );
        total += t.elapsed();
        if let Some(o) = &out {
            let dir = o.join("hayro");
            std::fs::create_dir_all(&dir).expect("out dir");
            std::fs::write(
                dir.join(format!("{:03}.png", i + 1)),
                px.into_png().expect("png"),
            )
            .expect("write png");
        }
    }
    let n = pdf.pages().len().max(1) as f64;
    println!(
        "hayro: {n} pages, open {:.1} ms, render {:.1} ms/page",
        ms(open),
        ms(total) / n
    );

    let Some(lib) = lib else { return };
    let pdfium = Pdfium::new(
        Pdfium::bind_to_library(Pdfium::pdfium_platform_library_name_at_path(&lib))
            .expect("load pdfium"),
    );
    let t = Instant::now();
    let doc = pdfium
        .load_pdf_from_byte_slice(&bytes, None)
        .expect("pdfium: open pdf");
    let open = t.elapsed();
    let (mut render_t, mut text_t, mut chars, mut empty) = (Duration::ZERO, Duration::ZERO, 0, 0);
    let mut slides = Vec::new();
    for (i, page) in doc.pages().iter().enumerate() {
        let t = Instant::now();
        let bmp = page
            .render_with_config(&PdfRenderConfig::new().set_target_width(1920))
            .expect("pdfium: render");
        render_t += t.elapsed();
        let t = Instant::now();
        let text = page.text().map(|t| t.all()).unwrap_or_default();
        text_t += t.elapsed();
        let c = text.chars().filter(|c| !c.is_whitespace()).count();
        chars += c;
        empty += usize::from(c == 0);
        if let Some(o) = &out {
            let dir = o.join("pdfium");
            std::fs::create_dir_all(&dir).expect("out dir");
            let picture = dir.join(format!("{:03}.png", i + 1));
            bmp.as_image()
                .expect("image")
                .into_rgb8()
                .save(&picture)
                .expect("write png");
            let size = [
                1920.0,
                1920.0 * bmp.height() as f32 / bmp.width().max(1) as f32,
            ];
            slides.push(Slide {
                id: format!("page{}", i + 1),
                label: format!("{}", i + 1),
                enabled: true,
                size,
                elements: vec![Element::Image {
                    name: "Page".into(),
                    rect: [0.0, 0.0, size[0], size[1]],
                    path: std::fs::canonicalize(&picture)
                        .expect("picture path")
                        .to_string_lossy()
                        .into_owned(),
                    opacity: 1.0,
                }],
                source_text: Some(engine::import::pdf::source_text(&text)),
                ..Default::default()
            });
        }
    }
    if let Some(o) = &out {
        let name = std::path::Path::new(file)
            .file_stem()
            .map_or("deck".into(), |s| s.to_string_lossy().into_owned());
        let lib = Library {
            presentations: vec![Presentation {
                id: name.clone(),
                name: name.clone(),
                library: "Import".into(),
                groups: vec![Group {
                    id: "g".into(),
                    name,
                    slides,
                    ..Default::default()
                }],
                ..Default::default()
            }],
            ..Default::default()
        };
        std::fs::write(
            o.join("library.json"),
            serde_json::to_vec_pretty(&lib).expect("json"),
        )
        .expect("write library");
    }
    let n = doc.pages().len().max(1) as f64;
    println!(
        "pdfium: {n} pages, open {:.1} ms, render {:.1} ms/page, text {:.1} ms/page, {chars} characters, {empty} pages without text",
        ms(open),
        ms(render_t) / n,
        ms(text_t) / n
    );
}

fn ms(d: Duration) -> f64 {
    d.as_secs_f64() * 1e3
}
