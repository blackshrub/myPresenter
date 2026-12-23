//! The small pictures of the background library (ui/assets/backgrounds): every ready background, pattern,
//! object and filter, and every style and symbol of the church year, drawn by the renderer itself.
//! tools/background-tiles.sh makes the WebP files.
//! Usage: background_tiles <out dir> [part of a name]
use background::{CATALOG, Filter, Layer, Recipe};
use renderer::{AlphaMode, Fill, Renderer, Scene, SlideState, Transition};
use std::{path::Path, sync::Arc};

const SIZE: (u32, u32) = (640, 360);
const SYMBOL: u32 = 96;

/// A symbol in light lines on a transparent ground. A cell of the sheet holds distances: to the
/// outline (red), the main lines (green) and the fine lines (blue), as `Sn` in umum.glsl reads them.
fn symbol(sheet: &image::RgbImage, at: u32) -> image::RgbaImage {
    let (cols, rows) = (CATALOG.art.cols as u32, CATALOG.art.rows as u32);
    let (w, h) = (sheet.width() / cols, sheet.height() / rows);
    let step = |a: f32, b: f32, v: f32| { let t = ((v - a) / (b - a)).clamp(0., 1.); t * t * (3. - 2. * t) };
    let cell = image::RgbaImage::from_fn(w, h, |x, y| {
        let [outline, main, fine] = sheet.get_pixel(at % cols * w + x, at / cols * h + y).0.map(|v| f32::from(v) / 255.);
        let line = |v: f32, half: f32| 1. - step(half - 0.003, half + 0.003, (1. - v) * 0.125);
        let ink = (0.16 * step(0.49, 0.51, outline)).max(line(main, 0.008)).max(0.6 * line(fine, 0.005));
        image::Rgba([255, 255, 255, (ink * 255.) as u8])
    });
    image::imageops::resize(&cell, SYMBOL, SYMBOL, image::imageops::FilterType::Triangle)
}

fn main() {
    let out = std::env::args().nth(1).expect("an output folder");
    let raw: serde_json::Value = serde_json::from_str(include_str!("../../ui/assets/backgrounds/catalog.json")).unwrap();
    let layer = |kind: &str| -> Layer {
        // A pattern starts with its own settings, an object with those of every object.
        let own = raw["patterns"].as_array().unwrap().iter().find(|p| p["key"] == kind);
        let look = serde_json::from_value(own.map_or(&raw["objectLook"], |p| &p["look"]).clone()).unwrap();
        Layer { kind: kind.into(), look, blend: own.map_or(0, |p| p["blend"].as_u64().unwrap() as u32), ..Default::default() }
    };
    let mut jobs: Vec<(String, Recipe)> = CATALOG.ready.iter().map(|b| (format!("ready/{}", b.id), b.recipe.clone())).collect();
    for style in &CATALOG.art.styles {
        let work = CATALOG.ready.iter().find(|b| b.recipe.art.as_ref().is_some_and(|a| a.style == style.key)).expect("a work in every style");
        jobs.push((format!("style/{}", style.key), work.recipe.clone()));
    }
    for p in &CATALOG.patterns {
        jobs.push((format!("pattern/{}", p.key), Recipe { layers: vec![layer(&p.key)], ..Default::default() }));
    }
    for o in &CATALOG.objects {
        let ground = Layer { look: [0.7, 0.3, 1.], opacity: 0.3, ..layer("pendar") };
        jobs.push((format!("pattern/{}", o.key), Recipe { palette: "emas".into(), layers: vec![ground, layer(&o.key)], main: 1, ..Default::default() }));
    }
    for f in raw["filters"].as_array().unwrap() {
        let key = f["key"].as_str().unwrap();
        let filter = Filter { kind: key.into(), amount: f["amount"].as_f64().unwrap(), size: f["size"].as_f64().unwrap(), ..Default::default() };
        // What shows the filter best: something with lines, with points or that leaves a trail.
        let under = match f["shader"].as_u64().unwrap() {
            32 => vec![layer("pusaran-partikel")],
            21..29 => vec![Layer { second: 0.7, ..layer("gradasi-mengalir") }, Layer { look: [0.3, 0.1, 0.4], opacity: 0.5, ..layer("kisi") }],
            29.. => vec![layer("laser"), Layer { look: [0.4, 0.4, 0.2], second: 0.8, ..layer("bulatan-cahaya") }],
            _ => vec![layer("berkas-cahaya")],
        };
        jobs.push((format!("filter/{key}"), Recipe { layers: under, filters: vec![filter], ..Default::default() }));
    }
    let only = std::env::args().nth(2).unwrap_or_default();
    let place = |name: &str| {
        let file = Path::new(&out).join(format!("{name}.png"));
        std::fs::create_dir_all(file.parent().unwrap()).unwrap();
        file
    };
    let sheet = image::load_from_memory(include_bytes!("../../assets/backgrounds/art/symbols.webp")).unwrap().into_rgb8();
    for (i, s) in CATALOG.art.symbols.iter().enumerate() {
        let name = format!("symbol/{}", s.key);
        if name.contains(&only) { symbol(&sheet, i as u32).save(place(&name)).unwrap(); }
    }
    let mut r = Renderer::new(include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec(), false);
    let mut target = r.offscreen_output(SIZE.0, SIZE.1);
    for (name, recipe) in jobs.into_iter().filter(|(n, _)| n.contains(&only)) {
        let made = r.add_made(Arc::new(recipe));
        r.finish_made(made);
        assert!(r.made_ready(made) || name == "pattern/gambar", "not drawn: {name}");
        // A trail needs its earlier pictures.
        for n in 0..40 {
            r.update(f64::from(n) / 20.);
            r.render(&mut target, &Scene { background: Some(Fill::Living(made, [0.; 2])), slide_media: &[], props: None, message: None,
                backdrop: None, column: &[], slide: SlideState { current: None, previous: None, progress: 1., transition: Transition::Cut } });
        }
        let px = r.read_rgba(&target, AlphaMode::Opaque);
        image::save_buffer(place(&name), &px, SIZE.0, SIZE.1, image::ColorType::Rgba8).unwrap();
        r.unload(made);
    }
}
