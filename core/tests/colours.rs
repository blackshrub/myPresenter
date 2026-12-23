//! Model colours are sRGB, as ProPresenter, PowerPoint and the operator UI store them; the renderer
//! composites in linear light. Drawn through the core, a stored colour must come out as stored: on a
//! slide background, a shape, and text fill, outline and shadow. Needs a GPU (the server's or the PC's).

use engine::model::{Element, Shadow, Slide, Stroke, TextBox};

const W: u32 = 960;
const H: u32 = 540;
/// Colours from the church's ProPresenter library, then pure black and white.
const COLOURS: [[u8; 3]; 6] = [
    [128, 128, 128],
    [16, 24, 32],
    [83, 37, 4],
    [244, 164, 96],
    [0, 0, 0],
    [255, 255, 255],
];

fn draw(
    r: &mut renderer::Renderer,
    target: &mut renderer::Output,
    slide: &Slide,
    id: u64,
) -> Vec<u8> {
    let mut media = core::slides::Media::default();
    let (slide, _) = core::slides::render_slide(slide, id, W as f32, H as f32, &mut media);
    let state = renderer::SlideState {
        current: Some(&slide),
        previous: None,
        progress: 1.0,
        transition: renderer::Transition::Cut,
    };
    r.render(
        target,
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
    r.read_rgba(target, renderer::AlphaMode::Opaque)
}

/// The colour most pixels have, other than `ground`: the inside of the strokes, past their edges.
fn mode(px: &[u8], ground: [u8; 3]) -> [u8; 3] {
    let mut counts = std::collections::HashMap::new();
    for p in px.chunks(4) {
        let c = [p[0], p[1], p[2]];
        if c != ground {
            *counts.entry(c).or_insert(0usize) += 1;
        }
    }
    counts
        .into_iter()
        .max_by_key(|(_, n)| *n)
        .map_or(ground, |(c, _)| c)
}

#[test]
fn stored_colours_come_out_as_stored() {
    let font = include_bytes!("../../assets/fonts/NotoSans-Black.ttf").to_vec();
    let mut r = renderer::Renderer::new(font, false);
    let mut target = r.output(W, H);
    let float = |c: [u8; 3]| {
        [
            c[0] as f32 / 255.0,
            c[1] as f32 / 255.0,
            c[2] as f32 / 255.0,
            1.0,
        ]
    };
    let mut id = 1;
    for c in COLOURS {
        // a ground the strokes stand out from
        let ground = if c.iter().map(|&v| v as u32).sum::<u32>() > 384 {
            [0; 3]
        } else {
            [255; 3]
        };
        let base = |elements: Vec<Element>| Slide {
            enabled: true,
            size: [1920.0, 1080.0],
            background: Some(float(ground)),
            elements,
            ..Default::default()
        };
        let text = |fill: [f32; 4], stroke: Option<Stroke>, shadow: Option<Shadow>| {
            Element::Text(TextBox {
                text: "HI".into(),
                rect: [200.0, 100.0, 1520.0, 880.0],
                size: 700.0,
                color: fill,
                stroke,
                shadow,
                ..Default::default()
            })
        };
        let clear = [0.0; 4];
        let cases = [
            (
                "background",
                Slide {
                    background: Some(float(c)),
                    ..base(Vec::new())
                },
            ),
            (
                "shape",
                base(vec![Element::Shape {
                    name: String::new(),
                    rect: [100.0, 100.0, 1720.0, 880.0],
                    color: float(c),
                    style: None,
                }]),
            ),
            ("text", base(vec![text(float(c), None, None)])),
            (
                "outline",
                base(vec![text(
                    clear,
                    Some(Stroke {
                        width: 40.0,
                        color: float(c),
                    }),
                    None,
                )]),
            ),
            (
                "shadow",
                base(vec![text(
                    clear,
                    None,
                    Some(Shadow {
                        color: float(c),
                        offset: [0.0, 0.0],
                        blur: 1.0,
                    }),
                )]),
            ),
        ];
        for (what, slide) in cases {
            let px = draw(&mut r, &mut target, &slide, id);
            id += 1;
            let got = if what == "background" {
                [px[0], px[1], px[2]]
            } else {
                mode(&px, ground)
            };
            assert_eq!(got, c, "{what} stored as {c:?} came out {got:?}");
        }
    }
}
