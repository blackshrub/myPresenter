//! A/B check of GPU text against the exact-area reference (Renderer::text_reference): white text on
//! transparent at sizes from 14 to 200 px, the GPU coverage (alpha) compared pixel by pixel, both
//! quantised to 8 bits as they reach an output. Also times cold glyph preparation and a full lyric
//! layer, and reports the GPU glyph data size. Zoomed crops (reference | GPU | error x4) go to <out>.
//!
//! Usage: text_ab <out dir>
//! The SDF atlas this replaced measured 9.8-11.7/255 mean error at these sizes (commit message).

use renderer::{
    AlphaMode, Element, Fill, HAlign, Output, Renderer, Scene, Slide, SlideState, Style,
    Transition, VAlign,
};
use std::time::Instant;

const SIZES: [f32; 8] = [14.0, 20.0, 28.0, 40.0, 60.0, 90.0, 140.0, 200.0];
const TEXT: &str = "Gita sorga bergema, Lahir Raja mulia! Damai dan sejahtera turun dalam dunia. Kasih & anugerah 0123456789 ÉÀÇ?@ Wq";
const W: u32 = 1920;
const H: u32 = 1080;

fn style(outline: f32, glow: bool) -> Style {
    Style {
        min_scale: 0.,
        fill: [1.0; 4],
        outline: [0.0, 0.0, 0.0, 1.0],
        outline_width: outline,
        shadow: if glow {
            [1.0, 0.98, 0.8, 1.0]
        } else {
            [0.0; 4]
        },
        shadow_offset: [4.95, 4.95],
        shadow_blur: 20.0,
        band: [0.0; 4],
        band_shape: None,
        band_mode: Default::default(),
        stage_entry: None,
        lyric: None,
    }
}

fn text(id: u64, size: f32, body: &str, align: HAlign, rect: [f32; 4], style: Style) -> Slide {
    Slide {
        id,
        elements: vec![Element::Text {
            text: body.into(),
            font: "Noto Sans".into(),
            bold: false,
            italic: false,
            wrap: true,
            shrink: false,
            align,
            valign: VAlign::Top,
            rect,
            max_size: size,
            style,
        }],
    }
}

fn render(r: &mut Renderer, out: &mut Output, slide: &Slide, background: Option<Fill>) {
    let scene = Scene {
        slide_media: &[],
        background,
        slide: SlideState {
            current: Some(slide),
            previous: None,
            progress: 1.0,
            transition: Transition::Cut,
        },
        props: None,
        message: None,
        backdrop: None,
        column: &[],
    };
    r.render(out, &scene);
    r.wait();
}

fn main() {
    let dir = std::path::PathBuf::from(std::env::args().nth(1).expect("usage: text_ab <out dir>"));
    std::fs::create_dir_all(&dir).expect("out dir");
    let engine = "slug";
    let font = include_bytes!("../../../assets/fonts/NotoSans-Black.ttf").to_vec();
    let mut r = Renderer::new(font, false);
    let mut out = r.output(W, H);
    println!("engine {engine} on {}", r.adapter());

    // Cold glyph preparation: every distinct glyph of TEXT, as when a presentation loads.
    let distinct = TEXT
        .chars()
        .filter(|c| !c.is_whitespace())
        .collect::<std::collections::HashSet<_>>()
        .len();
    let t = Instant::now();
    r.warm_glyphs(&text(
        1,
        60.0,
        TEXT,
        HAlign::Left,
        [24.0, 16.0, 1872.0, 1048.0],
        style(0.0, false),
    ));
    r.wait();
    let ms = t.elapsed().as_secs_f64() * 1e3;
    println!(
        "glyph preparation (cold): {ms:.1} ms for {distinct} glyphs, {:.0} us each; glyph data on the GPU: {} KiB",
        ms * 1e3 / distinct as f64,
        r.text_data_bytes() / 1024
    );

    println!(
        "size px | mean err | p99 err | max err | pixels off by > 8/255 (errors in 1/255 of full coverage, over pixels with any ink)"
    );
    for (i, &size) in SIZES.iter().enumerate() {
        let slide = text(
            100 + i as u64,
            size,
            TEXT,
            HAlign::Left,
            [24.0, 16.0, 1872.0, 1048.0],
            style(0.0, false),
        );
        render(&mut r, &mut out, &slide, None);
        let gpu: Vec<u8> = r
            .read_rgba(&out, AlphaMode::Premultiplied)
            .chunks(4)
            .map(|p| p[3])
            .collect();
        let exact: Vec<u8> = r
            .text_reference(&slide, W, H)
            .iter()
            .map(|c| (c * 255.0).round() as u8)
            .collect();
        let mut errs: Vec<u32> = gpu
            .iter()
            .zip(&exact)
            .filter(|(g, e)| **g > 0 || **e > 0)
            .map(|(g, e)| g.abs_diff(*e) as u32)
            .collect();
        errs.sort_unstable();
        let n = errs.len().max(1);
        let mean = errs.iter().sum::<u32>() as f64 / n as f64;
        let p99 = errs.get((n as f64 * 0.99) as usize).copied().unwrap_or(0);
        let max = errs.last().copied().unwrap_or(0);
        let off = errs.iter().filter(|e| **e > 8).count() as f64 * 100.0 / n as f64;
        println!("{size:>7} | {mean:>8.2} | {p99:>7} | {max:>7} | {off:>6.2} %");
        if [14.0, 20.0, 60.0].contains(&size) {
            let (cw, ch, zoom) = (
                if size < 30.0 { 220 } else { 520 },
                (size * 1.5) as u32 + 18,
                if size < 30.0 { 6 } else { 2 },
            );
            let mut img = image::RgbImage::new(cw * zoom, ch * zoom * 3);
            for y in 0..ch * zoom {
                for x in 0..cw * zoom {
                    let k = ((y / zoom + 8) * W + x / zoom + 16) as usize;
                    let e = exact[k];
                    let g = gpu[k];
                    let d = (g.abs_diff(e) as u32 * 4).min(255) as u8;
                    img.put_pixel(x, y, image::Rgb([e, e, e]));
                    img.put_pixel(x, y + ch * zoom, image::Rgb([g, g, g]));
                    img.put_pixel(
                        x,
                        y + 2 * ch * zoom,
                        if g > e {
                            image::Rgb([d, 0, 0])
                        } else {
                            image::Rgb([0, d / 2, d])
                        },
                    );
                }
            }
            img.save(dir.join(format!("{engine}-{size}px.png")))
                .expect("save crop");
        }
    }

    // A lyric layer as the church uses them: four centred lines at 60 px with a 4 px black outline.
    let lyric =
        "Gita sorga bergema\n\"Lahir Raja mulia!\nDamai dan sejahtera\nturun dalam dunia.\"";
    let slide = |id| {
        text(
            id,
            60.0,
            lyric,
            HAlign::Center,
            [96.0, 300.0, 1728.0, 480.0],
            style(4.0, false),
        )
    };
    r.preload(&out, &slide(5000));
    r.wait();
    let t = Instant::now();
    for k in 0..40 {
        r.preload(&out, &slide(5001 + k));
        r.wait();
    }
    println!(
        "lyric layer (layout + draw, 1080p, 4 lines at 60 px, outline): {:.2} ms",
        t.elapsed().as_secs_f64() * 1e3 / 40.0
    );

    // Styles on a coloured background, to look at: outline, and the church's warm glow shadow.
    let styled = Slide {
        id: 9000,
        elements: vec![
            text(
                0,
                90.0,
                "Kasih & damai",
                HAlign::Left,
                [40.0, 40.0, 1800.0, 200.0],
                style(4.0, false),
            )
            .elements
            .remove(0),
            text(
                0,
                90.0,
                "Ya Allah, Bapa",
                HAlign::Left,
                [40.0, 220.0, 1800.0, 200.0],
                style(0.0, true),
            )
            .elements
            .remove(0),
        ],
    };
    render(
        &mut r,
        &mut out,
        &styled,
        Some(Fill::Color([0.18, 0.3, 0.45, 1.0])),
    );
    let px = r.read_rgba(&out, AlphaMode::Opaque);
    let crop = image::RgbaImage::from_fn(900, 400, |x, y| {
        let k = ((y * W + x) * 4) as usize;
        image::Rgba([px[k], px[k + 1], px[k + 2], 255])
    });
    crop.save(dir.join(format!("{engine}-styles.png")))
        .expect("save styles");
}
