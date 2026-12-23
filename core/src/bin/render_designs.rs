//! Renders the ready-made elements (ui/assets/designs.json) over a dark stage, as the booth draws them:
//! the editor's thumbnails and full-size pictures for review.
//! Usage: render_designs <designs.json> <out_dir> [--width 480]
//! Writes <out_dir>/<lang>/<id>.png for each sample language, or .jpg with --width (the editor's thumbnails:
//! render_designs ui/assets/designs.json ui/assets/designs --width 400).
//! --fix-rects writes back into designs.json the rect each text-following shape takes with the first
//! language's sample words, so the editor selects a plate where it shows.

use engine::model::{self, Element, ShapeStyle};

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let (src, out) = (args.first().expect("designs.json"), std::path::PathBuf::from(args.get(1).expect("out_dir")));
    let width: u32 = args.iter().position(|a| a == "--width").and_then(|i| args.get(i + 1)).and_then(|w| w.parse().ok()).unwrap_or(1920);
    let doc: serde_json::Value = serde_json::from_slice(&std::fs::read(src).expect("read designs")).expect("parse designs");
    let font = include_bytes!("../../../assets/fonts/NotoSans-Black.ttf").to_vec();
    let mut r = renderer::Renderer::new(font, false);
    let mut target = r.output(1920, 1080);
    let mut media = core::slides::Media::default();
    let mut doc = doc;
    if args.iter().any(|a| a == "--fix-rects") {
        fix_rects(&mut doc, &mut media);
        std::fs::write(src, serde_json::to_string_pretty(&doc).expect("json") + "\n").expect("write designs");
    }
    let mut draw = |r: &mut renderer::Renderer, slide: &model::Slide, key: u64, media: &mut core::slides::Media| {
        let (mut drawn, complete) = core::slides::render_slide(slide, key, 1920., 1080., media);
        if !complete {
            media.finish(r); // shapes are drawn on worker threads; a still waits for them
            drawn = core::slides::render_slide(slide, key, 1920., 1080., media).0;
        }
        r.render(&mut target, &renderer::Scene {
            slide_media: &[],
            background: Some(renderer::Fill::Color([0., 0., 0., 1.])),
            slide: renderer::SlideState { current: Some(&drawn), previous: None, progress: 1., transition: renderer::Transition::Cut },
            props: None,
            message: None,
            backdrop: None,
            column: &[],
        });
        image::RgbaImage::from_raw(1920, 1080, r.read_rgba(&target, renderer::AlphaMode::Opaque)).expect("pixels")
    };
    let bare = draw(&mut r, &model::Slide { size: [1920., 1080.], elements: stage(), ..Default::default() }, 999_999, &mut media);
    let samples = doc["samples"].as_object().expect("samples");
    for (id, (lang, words)) in samples.iter().enumerate() {
        std::fs::create_dir_all(out.join(lang)).expect("output dir");
        for (n, d) in doc["designs"].as_array().expect("designs").iter().enumerate() {
            let mut slide = model::Slide { size: [1920., 1080.], elements: stage(), ..Default::default() };
            slide.elements.extend(elements(d, words));
            let full = draw(&mut r, &slide, (id * 1000 + n) as u64 + 1, &mut media);
            // the crop leaves out full-width scrims and bars, which would otherwise fill the frame
            let mut probe = slide.clone();
            probe.elements.retain(|e| !matches!(e, Element::Shape { rect, .. } if rect[2] >= 1900. && rect[3] < 1080.));
            let probe = if width == 1920 { None } else { Some(draw(&mut r, &probe, (id * 1000 + n) as u64 + 500_001, &mut media)) };
            let name = d["id"].as_str().expect("id");
            if width == 1920 {
                full.save(out.join(lang).join(format!("{name}.png"))).expect("png");
            } else {
                // thumbnails are opaque, so a JPEG is a third of the PNG
                // a design can name its own crop, in slide pixels (tools/designs.py)
                let thumb = d["thumb"].as_array().map(|v| [0, 1, 2, 3].map(|i| v[i].as_u64().expect("thumb") as u32));
                let [x, y, w, h] = thumb.unwrap_or_else(|| frame(&bare, probe.as_ref().unwrap_or(&full)));
                let part = image::imageops::crop_imm(&full, x, y, w, h).to_image();
                let small = image::imageops::resize(&part, width, width * 9 / 16, image::imageops::FilterType::Lanczos3);
                let file = std::fs::File::create(out.join(lang).join(format!("{name}.jpg"))).expect("jpg");
                image::DynamicImage::ImageRgba8(small).to_rgb8()
                    .write_with_encoder(image::codecs::jpeg::JpegEncoder::new_with_quality(file, 88)).expect("jpg");
            }
        }
    }
}

/// A 16:9 crop around what the design adds to the stage, so a small name plate fills its thumbnail.
fn frame(bare: &image::RgbaImage, full: &image::RgbaImage) -> [u32; 4] {
    let (mut x0, mut y0, mut x1, mut y1) = (1920u32, 1080u32, 0u32, 0u32);
    for (x, y, p) in full.enumerate_pixels() {
        let q = bare.get_pixel(x, y);
        if (0..3).any(|c| p[c].abs_diff(q[c]) > 8) {
            (x0, y0, x1, y1) = (x0.min(x), y0.min(y), x1.max(x), y1.max(y));
        }
    }
    if x1 <= x0 || y1 <= y0 { return [0, 0, 1920, 1080]; }
    let (cx, cy) = ((x0 + x1) as f32 / 2., (y0 + y1) as f32 / 2.);
    let mut w = (x1 - x0) as f32 * 1.25 + 96.;
    let mut h = (y1 - y0) as f32 * 1.25 + 96.;
    if w / h < 16. / 9. { w = h * 16. / 9.; } else { h = w * 9. / 16.; }
    if w < 800. { (w, h) = (800., 450.); }
    if w > 1920. { (w, h) = (1920., 1080.); }
    let x = (cx - w / 2.).clamp(0., 1920. - w);
    let y = (cy - h / 2.).clamp(0., 1080. - h);
    [x as u32, y as u32, w as u32, h as u32]
}

/// A design's elements with the sample words of one language in place of {keys}. A Lines text shows
/// its first line, as the editor does, and an empty picture shows a made-up QR code.
fn elements(design: &serde_json::Value, words: &serde_json::Value) -> Vec<Element> {
    design["elements"].as_array().expect("elements").iter().map(|e| {
        let mut json = e.to_string();
        for (key, word) in words.as_object().expect("words") {
            let word = serde_json::to_string(word.as_str().expect("word")).expect("word");
            json = json.replace(&format!("{{{key}}}"), &word[1..word.len() - 1]);
        }
        let pb: api::pb::Element = serde_json::from_str(&json).expect("element");
        let mut e = api::convert::element_back(pb.kind.as_ref().expect("kind"));
        match &mut e {
            Element::Text(t) if t.field == model::TextField::Lines => t.text = t.text.lines().next().unwrap_or("").into(),
            Element::Image { path, .. } if path.is_empty() => *path = qr_sample(),
            _ => {}
        }
        e
    }).collect()
}

/// A picture that looks like a QR code and holds nothing: 29 modules with the three corner marks.
fn qr_sample() -> String {
    let file = std::env::temp_dir().join("design-qr-sample.png");
    if !file.exists() {
        let (n, px) = (29u32, 10u32);
        let mut seed = 0x2545_f491_u32;
        let mut dark = vec![false; (n * n) as usize];
        for d in &mut dark {
            seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5;
            *d = seed % 100 < 47;
        }
        for (cx, cy) in [(0, 0), (n - 7, 0), (0, n - 7)] {
            for y in 0..9i32 { for x in 0..9i32 {
                let (mx, my) = (cx as i32 + x - 1, cy as i32 + y - 1);
                if mx < 0 || my < 0 || mx >= n as i32 || my >= n as i32 { continue; }
                let ring = (x - 4).abs().max((y - 4).abs());
                dark[(my as u32 * n + mx as u32) as usize] = ring == 3 || ring <= 1;
            }}
        }
        let img = image::RgbaImage::from_fn(n * px, n * px, |x, y| {
            if dark[(y / px * n + x / px) as usize] { image::Rgba([20, 22, 27, 255]) } else { image::Rgba([255, 255, 255, 255]) }
        });
        img.save(&file).expect("qr sample");
    }
    file.to_string_lossy().into_owned()
}

fn fix_rects(doc: &mut serde_json::Value, media: &mut core::slides::Media) {
    let words = doc["samples"].as_object().expect("samples").values().next().expect("a language").clone();
    for d in doc["designs"].as_array_mut().expect("designs") {
        let slide = model::Slide { size: [1920., 1080.], elements: elements(d, &words), ..Default::default() };
        for (e, rect) in d["elements"].as_array_mut().expect("elements").iter_mut().zip(core::slides::hugged_rects(&slide, media)) {
            if let Some(r) = rect {
                e["shape"]["rect"] = serde_json::json!(r.map(|v| (f64::from(v) * 10.).round() / 10.));
            }
        }
    }
}

/// A dark stage lit warm from the top left, so plates, glass and shadows show as they would over a camera.
fn stage() -> Vec<Element> {
    vec![Element::Shape {
        name: String::new(),
        rect: [0., 0., 1920., 1080.],
        color: [0.24, 0.2, 0.17, 1.],
        style: Some(ShapeStyle {
            gradient: Some(model::Gradient { color: [0.035, 0.04, 0.06, 1.], angle: 60., radial: false }),
            ..Default::default()
        }),
    }]
}
