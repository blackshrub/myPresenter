use crate::slides;
use engine::{
    import::pptx::Gradient,
    model::{Align, TextBox, VAlign},
};
use renderer::{Element, Renderer};

pub(super) fn gradient(g: &Gradient, rect: [f32; 4], r: &mut Renderer) -> Element {
    let (w, h) = if !g.radial && g.angle.sin().abs() < 0.0001 {
        (256, 1)
    } else if !g.radial && g.angle.cos().abs() < 0.0001 {
        (1, 256)
    } else {
        (128, 128)
    };
    let mut data = Vec::with_capacity((w * h * 4) as usize);
    for y in 0..h {
        for x in 0..w {
            data.extend(g.sample(
                x as f32 / (w - 1).max(1) as f32,
                y as f32 / (h - 1).max(1) as f32,
            ));
        }
    }
    Element::Image {
        media: r.upload_image(w, h, &data),
        rect,
    }
}

struct Line {
    paragraph: usize,
    chunks: Vec<(TextBox, f32)>,
    width: f32,
    height: f32,
}

impl Line {
    fn empty(paragraph: usize) -> Self {
        Self {
            paragraph,
            chunks: vec![],
            width: 0.,
            height: 0.,
        }
    }
}

/// Lay out mixed runs before hiding any paragraphs. Consecutive words with
/// the same style form one draw so shaping and kerning stay intact.
pub(super) fn rich(
    r: &mut Renderer,
    base: &TextBox,
    runs: &[Vec<TextBox>],
    visible: Option<&[bool]>,
    sx: f32,
    sy: f32,
) -> Option<Vec<Element>> {
    let [x, y, w, h] = base.rect;
    if w <= 0. || h <= 0. || runs.len() > 256 || visible.is_some_and(|v| v.len() != runs.len()) {
        return None;
    }
    if runs
        .iter()
        .map(|line| line.iter().map(|t| t.text.len()).sum::<usize>())
        .sum::<usize>()
        > 8192
    {
        return None;
    }
    let mut lines = Vec::new();
    for (i, paragraph) in runs.iter().enumerate() {
        let mut line = Line::empty(i);
        for run in paragraph {
            let mut t = run.clone();
            t.rect = [0., 0., 32768., 4096.];
            let mut chunk = String::new();
            let mut advance = 0.;
            for word in t.text.split_inclusive(char::is_whitespace) {
                let width = r.deck_run_width(&slides::text(&t, word, 1., 1.));
                if line.width > 0. && line.width + width > w + 0.5 {
                    if !chunk.is_empty() {
                        line.chunks.push((
                            TextBox {
                                text: std::mem::take(&mut chunk),
                                ..t.clone()
                            },
                            advance,
                        ));
                        advance = 0.;
                    }
                    lines.push(line);
                    line = Line::empty(i);
                }
                chunk.push_str(word);
                line.width += width;
                line.height = line.height.max(run.size * 1.2);
                advance += width;
            }
            if !chunk.is_empty() {
                line.chunks.push((TextBox { text: chunk, ..t }, advance));
            }
        }
        if line.height <= 0. {
            line.height = base.size * 1.2;
        }
        lines.push(line);
    }
    let height = lines.iter().map(|l| l.height).sum::<f32>();
    let factor = (h / height.max(1.))
        .min(w / lines.iter().map(|l| l.width).fold(1., f32::max))
        .min(1.);
    let mut top = y
        + (h - height * factor)
            * match base.valign {
                VAlign::Top => 0.,
                VAlign::Middle => 0.5,
                VAlign::Bottom => 1.,
            };
    let mut result = Vec::new();
    for line in lines {
        let mut left = x
            + (w - line.width * factor)
                * match base.align {
                    Align::Center => 0.5,
                    Align::Right => 1.,
                    _ => 0.,
                };
        if visible.is_none_or(|v| v[line.paragraph]) {
            for (mut t, width) in line.chunks {
                t.size *= factor;
                t.rect = [
                    left,
                    top + (line.height * factor - t.size * 1.2) * 0.8,
                    width * factor + 2.,
                    t.size * 1.2,
                ];
                t.shadow = base.shadow.clone();
                let mut e = slides::text(&t, &t.text, sx, sy);
                if let Element::Text { wrap, .. } = &mut e {
                    *wrap = false;
                }
                result.push(e);
                left += width * factor;
            }
        }
        top += line.height * factor;
    }
    Some(result)
}
