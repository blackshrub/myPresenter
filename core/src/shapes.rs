//! Styled shapes (decorations in looks and slides) drawn to a picture on the image decoders.
//! ui/lib/editors/shape_paint.dart draws the same geometry for the editors: change both together.

use engine::model::{Dash, ShapeForm, ShapeStyle};
use tiny_skia::{
    Color, FillRule, GradientStop, LinearGradient, Paint, Path, PathBuilder, Pixmap, Point, RadialGradient, Rect,
    Shader, SpreadMode, Stroke, StrokeDash, Transform,
};

/// Longest side of a shape's picture; a larger one is drawn smaller and stretched.
const MAX_SIDE: f32 = 4096.0;

/// A shape at its size on one output: lengths in the style are already in output pixels.
#[derive(Clone, Debug)]
pub struct Job {
    pub size: [f32; 2],
    pub color: [f32; 4],
    pub style: ShapeStyle,
}

impl Job {
    /// The style's lengths in slide pixels scaled to the output.
    pub fn new(size: [f32; 2], color: [f32; 4], style: &ShapeStyle, scale: f32) -> Self {
        let mut style = style.clone();
        style.radius *= scale;
        style.blur *= scale;
        if let Some(o) = &mut style.outline { o.width *= scale; }
        if let Some(s) = &mut style.shadow {
            s.blur *= scale;
            s.offset = s.offset.map(|v| v * scale);
        }
        Self { size, color, style }
    }

    /// The cache key: the same shape at the same size draws the same picture.
    pub fn key(&self) -> String {
        format!("\0shape:{:?}", (self.size.map(f32::to_bits), self.color.map(f32::to_bits), &self.style))
    }
}

/// Where a shape's picture goes, and how its outline maps onto the picture.
struct Frame {
    path: Option<Path>,
    /// From the shape's box to the picture's pixels.
    ts: Transform,
    k: f32,
    pixels: (u32, u32),
    /// The picture's place from the shape's top-left corner, in output pixels.
    at: [f32; 4],
}

/// The outline's width: a line is all outline, as wide as its box is high.
fn stroke_width(job: &Job) -> Option<f32> {
    let s = &job.style;
    if s.form == ShapeForm::Line { Some(job.size[1].max(1.0)) } else { s.outline.as_ref().map(|o| o.width).filter(|w| *w > 0.0) }
}

fn frame(job: &Job) -> Frame {
    let [w, h] = job.size.map(|v| v.max(1.0));
    let s = &job.style;
    let path = outline_path(s, w, h);
    let place = Transform::from_translate(-w / 2.0, -h / 2.0)
        .post_scale(if s.flip_x { -1.0 } else { 1.0 }, if s.flip_y { -1.0 } else { 1.0 })
        .post_rotate(s.rotation)
        .post_translate(w / 2.0, h / 2.0);
    // the box the shape reaches, before its shadow; a miter can reach twice the width
    let bounds = path.as_ref().and_then(|p| p.clone().transform(place)).map(|p| p.bounds());
    let reach = stroke_width(job).map_or(0.0, |width| if s.form == ShapeForm::Line { width / 2.0 } else { width * 2.0 }) + s.blur * 3.0;
    let mut area = bounds.map_or([0.0, 0.0, w, h], |b| [b.left() - reach, b.top() - reach, b.right() + reach, b.bottom() + reach]);
    if let Some(d) = &s.shadow {
        let spread = d.blur * 1.5;
        area = [
            area[0].min(area[0] + d.offset[0] - spread), area[1].min(area[1] + d.offset[1] - spread),
            area[2].max(area[2] + d.offset[0] + spread), area[3].max(area[3] + d.offset[1] + spread),
        ];
    }
    let [x0, y0] = [area[0].floor(), area[1].floor()];
    let (cw, ch) = ((area[2].ceil() - x0).max(1.0), (area[3].ceil() - y0).max(1.0));
    let k = (MAX_SIDE / cw.max(ch)).min(1.0);
    let (pw, ph) = ((cw * k).ceil() as u32, (ch * k).ceil() as u32);
    Frame {
        path,
        ts: place.post_concat(Transform::from_translate(-x0, -y0).post_scale(k, k)),
        k,
        pixels: (pw, ph),
        at: [x0, y0, pw as f32 / k, ph as f32 / k],
    }
}

/// The picture's place from the shape's top-left corner, without drawing it.
pub fn place(job: &Job) -> [f32; 4] {
    frame(job).at
}

/// The picture, and its place from the shape's top-left corner: shadows, outlines and rotation
/// can reach outside the shape's box.
pub fn draw(job: &Job) -> (image::RgbaImage, [f32; 4]) {
    let [w, h] = job.size.map(|v| v.max(1.0));
    let s = &job.style;
    let Frame { path, ts, k, pixels: (pw, ph), at } = frame(job);
    // Group and text fitting affect placement only. A full-pixel solid rectangle
    // needs the rasterizer's colour rounding just once, including for translucent fills.
    if w == pw as f32 && h == ph as f32
        && *s == (ShapeStyle { group: s.group.clone(), hug: s.hug, ..Default::default() })
    {
        let c = color(job.color).premultiply().to_color_u8().demultiply();
        return (image::RgbaImage::from_pixel(pw, ph, image::Rgba([c.red(), c.green(), c.blue(), c.alpha()])), at);
    }
    let line = s.form == ShapeForm::Line;
    let stroke = stroke_width(job).map(|width| match &s.outline {
        Some(o) if !line => (width, (o.color, None)),
        _ => (width, (job.color, s.gradient.as_ref())),
    });
    let Some(mut pixmap) = Pixmap::new(pw, ph) else {
        return (image::RgbaImage::new(1, 1), at);
    };
    let Some(path) = path else {
        return (picture(&pixmap), at);
    };
    let dash = |width: f32| match s.dash {
        Dash::Solid => None,
        Dash::Dashed => StrokeDash::new(vec![width * 3.0, width * 2.0], 0.0),
        Dash::Dotted => StrokeDash::new(vec![0.0, width * 2.0], 0.0),
    };
    let pen = |width: f32| Stroke {
        width,
        line_cap: if s.dash == Dash::Dotted { tiny_skia::LineCap::Round } else { tiny_skia::LineCap::Butt },
        dash: dash(width),
        ..Stroke::default()
    };
    let fill = !s.no_fill && !line;
    if let Some(d) = &s.shadow {
        let mut shade = Pixmap::new(pw, ph).expect("same size");
        let paint = solid(d.color);
        let moved = ts.post_concat(Transform::from_translate(d.offset[0] * k, d.offset[1] * k));
        if fill { shade.fill_path(&path, &paint, FillRule::Winding, moved, None); }
        if let Some((width, _)) = stroke { shade.stroke_path(&path, &paint, &pen(width), moved, None); }
        blur(&mut shade, d.blur * k / 2.0);
        pixmap.draw_pixmap(0, 0, shade.as_ref(), &tiny_skia::PixmapPaint::default(), Transform::identity(), None);
    }
    if fill {
        pixmap.fill_path(&path, &paint(job.color, s.gradient.as_ref(), w, h), FillRule::Winding, ts, None);
    }
    if let Some((width, (color, gradient))) = stroke {
        pixmap.stroke_path(&path, &paint(color, gradient, w, h), &pen(width), ts, None);
    }
    blur(&mut pixmap, s.blur * k);
    if let Some(o) = s.opacity.filter(|o| *o < 1.0) {
        let o = o.clamp(0.0, 1.0);
        for b in pixmap.data_mut() { *b = (f32::from(*b) * o).round() as u8; }
    }
    (picture(&pixmap), at)
}

/// The form's outline in a `w` by `h` box; a line runs across its middle.
fn outline_path(s: &ShapeStyle, w: f32, h: f32) -> Option<Path> {
    let mut pb = PathBuilder::new();
    let poly = |pb: &mut PathBuilder, points: &[(f32, f32)]| {
        pb.move_to(points[0].0 * w, points[0].1 * h);
        for p in &points[1..] { pb.line_to(p.0 * w, p.1 * h); }
        pb.close();
    };
    let (cx, cy) = (w / 2.0, h / 2.0);
    let ring = |pb: &mut PathBuilder, n: u32, inner: Option<f32>| {
        let steps = if inner.is_some() { n * 2 } else { n };
        for i in 0..steps {
            let a = (i as f32 / steps as f32) * std::f32::consts::TAU - std::f32::consts::FRAC_PI_2;
            let r = if i % 2 == 1 { inner.unwrap_or(1.0) } else { 1.0 };
            let (x, y) = (cx + cx * r * a.cos(), cy + cy * r * a.sin());
            if i == 0 { pb.move_to(x, y) } else { pb.line_to(x, y) }
        }
        pb.close();
    };
    match s.form {
        ShapeForm::Rectangle => rounded(&mut pb, w, h, h, s.radius),
        ShapeForm::Ellipse => return PathBuilder::from_oval(Rect::from_xywh(0.0, 0.0, w, h)?),
        ShapeForm::Triangle => poly(&mut pb, &[(0.5, 0.0), (1.0, 1.0), (0.0, 1.0)]),
        ShapeForm::RightTriangle => poly(&mut pb, &[(0.0, 0.0), (1.0, 1.0), (0.0, 1.0)]),
        ShapeForm::Diamond => poly(&mut pb, &[(0.5, 0.0), (1.0, 0.5), (0.5, 1.0), (0.0, 0.5)]),
        ShapeForm::Polygon => ring(&mut pb, sides(s.points, 6), None),
        ShapeForm::Star => ring(&mut pb, sides(s.points, 5), Some(if s.inner > 0.0 { s.inner.clamp(0.05, 1.0) } else { 0.45 })),
        ShapeForm::Arrow => {
            let head = (0.45 * w).min(h) / w;
            poly(&mut pb, &[(0.0, 0.25), (1.0 - head, 0.25), (1.0 - head, 0.0), (1.0, 0.5),
                (1.0 - head, 1.0), (1.0 - head, 0.75), (0.0, 0.75)]);
        }
        ShapeForm::DoubleArrow => {
            let head = (0.3 * w).min(h) / w;
            poly(&mut pb, &[(0.0, 0.5), (head, 0.0), (head, 0.25), (1.0 - head, 0.25), (1.0 - head, 0.0), (1.0, 0.5),
                (1.0 - head, 1.0), (1.0 - head, 0.75), (head, 0.75), (head, 1.0)]);
        }
        ShapeForm::Chevron => {
            let d = (0.4 * w).min(0.5 * h) / w;
            poly(&mut pb, &[(0.0, 0.0), (1.0 - d, 0.0), (1.0, 0.5), (1.0 - d, 1.0), (0.0, 1.0), (d, 0.5)]);
        }
        ShapeForm::Cross => {
            let t = w.min(h) / 6.0;
            let (a, b, c, d) = ((cx - t) / w, (cx + t) / w, (cy - t) / h, (cy + t) / h);
            poly(&mut pb, &[(a, 0.0), (b, 0.0), (b, c), (1.0, c), (1.0, d), (b, d), (b, 1.0), (a, 1.0), (a, d),
                (0.0, d), (0.0, c), (a, c)]);
        }
        ShapeForm::Heart => {
            let p = |x: f32, y: f32| (x * w, y * h);
            let curves = [
                [(0.15, 0.75), (0.0, 0.55), (0.0, 0.3)], [(0.0, 0.1), (0.15, 0.0), (0.27, 0.0)],
                [(0.4, 0.0), (0.5, 0.1), (0.5, 0.2)], [(0.5, 0.1), (0.6, 0.0), (0.73, 0.0)],
                [(0.85, 0.0), (1.0, 0.1), (1.0, 0.3)], [(1.0, 0.55), (0.85, 0.75), (0.5, 1.0)],
            ];
            let (x, y) = p(0.5, 1.0);
            pb.move_to(x, y);
            for [a, b, c] in curves {
                let (a, b, c) = (p(a.0, a.1), p(b.0, b.1), p(c.0, c.1));
                pb.cubic_to(a.0, a.1, b.0, b.1, c.0, c.1);
            }
            pb.close();
        }
        ShapeForm::Bubble => rounded(&mut pb, w, h, h * 0.8, s.radius),
        ShapeForm::Line => {
            pb.move_to(0.0, cy);
            pb.line_to(w, cy);
        }
    }
    pb.finish()
}

fn sides(points: u32, default: u32) -> u32 {
    if points == 0 { default } else { points.clamp(3, 12) }
}

/// A rectangle `body` high with corners of `radius`; a taller box gets a speech bubble's tail
/// below its bottom edge, at the left.
fn rounded(pb: &mut PathBuilder, w: f32, h: f32, body: f32, radius: f32) {
    let tail = body < h;
    let r = radius.max(0.0).min(w / 2.0).min(body / 2.0).min(if tail { w * 0.2 } else { f32::MAX });
    let k = r * 0.447_715; // 1 - 0.552285: a quarter circle as one cubic
    pb.move_to(r, 0.0);
    pb.line_to(w - r, 0.0);
    pb.cubic_to(w - k, 0.0, w, k, w, r);
    pb.line_to(w, body - r);
    pb.cubic_to(w, body - k, w - k, body, w - r, body);
    if tail {
        pb.line_to(w * 0.35, body);
        pb.line_to(w * 0.12, h);
        pb.line_to(w * 0.2, body);
    }
    pb.line_to(r, body);
    pb.cubic_to(k, body, 0.0, body - k, 0.0, body - r);
    pb.line_to(0.0, r);
    pb.cubic_to(0.0, k, k, 0.0, r, 0.0);
    pb.close();
}

fn color(c: [f32; 4]) -> Color {
    Color::from_rgba(c[0].clamp(0.0, 1.0), c[1].clamp(0.0, 1.0), c[2].clamp(0.0, 1.0), c[3].clamp(0.0, 1.0))
        .unwrap_or(Color::BLACK)
}

fn solid(c: [f32; 4]) -> Paint<'static> {
    let mut paint = Paint::default();
    paint.set_color(color(c));
    paint
}

/// The shape's colour, or a gradient across its `w` by `h` box: through the centre along the
/// angle and long enough to reach the corners, or from the centre to the box's edge.
fn paint(c: [f32; 4], gradient: Option<&engine::model::Gradient>, w: f32, h: f32) -> Paint<'static> {
    let Some(g) = gradient else { return solid(c) };
    let stops = vec![GradientStop::new(0.0, color(c)), GradientStop::new(1.0, color(g.color))];
    let shader = if g.radial {
        RadialGradient::new(Point::from_xy(0.0, 0.0), 0.0, Point::from_xy(0.0, 0.0), 1.0, stops, SpreadMode::Pad,
            Transform::from_scale(w / 2.0, h / 2.0).post_translate(w / 2.0, h / 2.0))
    } else {
        let a = g.angle.to_radians();
        let (dx, dy) = (a.cos(), a.sin());
        let half = (w * dx.abs() + h * dy.abs()) / 2.0;
        LinearGradient::new(Point::from_xy(w / 2.0 - dx * half, h / 2.0 - dy * half),
            Point::from_xy(w / 2.0 + dx * half, h / 2.0 + dy * half), stops, SpreadMode::Pad, Transform::identity())
    };
    let mut paint = Paint::default();
    paint.shader = shader.unwrap_or(Shader::SolidColor(color(c)));
    paint
}

/// A Gaussian blur of standard deviation `sigma` pixels, as three box blurs each way.
fn blur(pixmap: &mut Pixmap, sigma: f32) {
    if sigma < 0.5 { return; }
    let (w, h) = (pixmap.width() as usize, pixmap.height() as usize);
    // box widths whose three passes give `sigma` (Kovesi)
    let ideal = (12.0 * sigma * sigma / 3.0 + 1.0).sqrt();
    let mut lo = ideal.floor() as usize;
    if lo % 2 == 0 { lo -= 1; }
    let m = ((12.0 * sigma * sigma - 3.0 * (lo * lo) as f32 - 12.0 * lo as f32 - 9.0) / (-4.0 * lo as f32 - 4.0)).round() as usize;
    let data = pixmap.data_mut();
    let mut line = Vec::new();
    for pass in 0..3 {
        let r = if pass < m { lo / 2 } else { lo / 2 + 1 };
        for (count, stride, step) in [(h, w * 4, 4), (w, 4, w * 4)] {
            let len = if step == 4 { w } else { h };
            for i in 0..count {
                let start = i * stride;
                line.clear();
                line.extend((0..len).map(|j| { let o = start + j * step; [data[o], data[o + 1], data[o + 2], data[o + 3]] }));
                box_line(&line, r, |j, px| { let o = start + j * step; data[o..o + 4].copy_from_slice(&px); });
            }
        }
    }
}

/// Each pixel becomes the mean of the `2r + 1` around it; pixels past the ends are clear.
fn box_line(line: &[[u8; 4]], r: usize, mut put: impl FnMut(usize, [u8; 4])) {
    let n = line.len();
    let width = (2 * r + 1) as u32;
    let mut sum = [0u32; 4];
    for px in line.iter().take(r.min(n)) { for c in 0..4 { sum[c] += u32::from(px[c]); } }
    for j in 0..n {
        if j + r < n { for c in 0..4 { sum[c] += u32::from(line[j + r][c]); } }
        if j > r { for c in 0..4 { sum[c] -= u32::from(line[j - r - 1][c]); } }
        put(j, sum.map(|v| ((v + width / 2) / width) as u8));
    }
}

fn picture(pixmap: &Pixmap) -> image::RgbaImage {
    let mut out = image::RgbaImage::new(pixmap.width(), pixmap.height());
    for (d, p) in out.pixels_mut().zip(pixmap.pixels()) {
        let c = p.demultiply();
        *d = image::Rgba([c.red(), c.green(), c.blue(), c.alpha()]);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use engine::model::{Gradient, Shadow, Stroke as Line};

    fn at(img: &image::RgbaImage, x: u32, y: u32) -> [u8; 4] { img.get_pixel(x, y).0 }

    #[test]
    fn solid_plates_keep_the_rasterized_colour_and_fractional_edge_coverage() {
        let style = ShapeStyle { group: "a".into(), hug: Some(Default::default()), ..Default::default() };
        for (color, rgba) in [
            ([0.024, 0.027, 0.043, 0.72], [6, 7, 11, 184]),
            ([0., 0.5, 1., 0.], [0; 4]),
            ([0.3, 0.5, 1., 1.], [77, 128, 255, 255]),
            ([0.924, 0.041, 0.146, 0.08], [242, 13, 38, 20]),
        ] {
            let (img, rect) = draw(&Job::new([17., 13.], color, &style, 1.));
            assert_eq!(rect, [0., 0., 17., 13.]);
            assert!(img.pixels().all(|p| p.0 == rgba));
        }
        let (img, _) = draw(&Job::new([17.5, 13.5], [1.; 4], &style, 1.));
        assert_eq!(at(&img, 17, 13)[3], 64);
    }

    #[test]
    fn forms_fill_their_box_and_leave_the_rest_clear() {
        let job = |form| Job::new([200.0, 100.0], [1.0, 0.0, 0.0, 1.0], &ShapeStyle { form, ..Default::default() }, 1.0);
        let (img, place) = draw(&job(ShapeForm::Ellipse));
        assert_eq!((img.dimensions(), place), ((200, 100), [0.0, 0.0, 200.0, 100.0]));
        assert_eq!(at(&img, 100, 50), [255, 0, 0, 255]);
        assert_eq!(at(&img, 2, 2)[3], 0, "outside the ellipse");
        let (img, _) = draw(&job(ShapeForm::Star));
        assert_eq!(at(&img, 100, 50)[3], 255);
        let (img, _) = draw(&job(ShapeForm::Triangle));
        assert_eq!((at(&img, 100, 90)[3], at(&img, 5, 5)[3]), (255, 0));
        for form in [ShapeForm::RightTriangle, ShapeForm::Diamond, ShapeForm::Polygon, ShapeForm::Arrow,
            ShapeForm::DoubleArrow, ShapeForm::Chevron, ShapeForm::Cross, ShapeForm::Heart, ShapeForm::Bubble, ShapeForm::Line] {
            let (img, _) = draw(&job(form));
            assert!(img.pixels().any(|p| p.0[3] == 255), "{form:?} drew nothing");
            let dotted = Job::new([200.0, 10.0], [1.0; 4], &ShapeStyle { form, dash: Dash::Dotted, no_fill: true,
                outline: Some(Line { width: 2.0, color: [1.0; 4] }), ..Default::default() }, 1.0);
            assert!(draw(&dotted).0.pixels().any(|p| p.0[3] > 0), "{form:?} dotted drew nothing");
        }
    }

    #[test]
    fn outline_shadow_and_rotation_widen_the_picture() {
        let style = ShapeStyle {
            outline: Some(Line { width: 10.0, color: [1.0; 4] }),
            shadow: Some(Shadow { color: [0.0, 0.0, 0.0, 0.5], offset: [8.0, 8.0], blur: 4.0 }),
            ..Default::default()
        };
        let (img, [x, y, w, h]) = draw(&Job::new([100.0, 50.0], [0.0, 0.0, 1.0, 1.0], &style, 2.0));
        assert!(x <= -20.0 && y <= -20.0 && w >= 200.0 && h >= 150.0, "{:?}", [x, y, w, h]);
        assert_eq!((img.width() as f32, img.height() as f32), (w, h));
        let (_, [.., w, h]) = draw(&Job::new([100.0, 10.0], [1.0; 4], &ShapeStyle { rotation: 90.0, ..Default::default() }, 1.0));
        assert!(w < 20.0 && h >= 100.0, "a quarter turn stands the bar up");
    }

    #[test]
    fn gradients_run_from_the_colour_to_the_second_one() {
        let style = ShapeStyle { gradient: Some(Gradient { color: [0.0, 0.0, 1.0, 1.0], angle: 0.0, radial: false }), ..Default::default() };
        let (img, _) = draw(&Job::new([100.0, 10.0], [1.0, 0.0, 0.0, 1.0], &style, 1.0));
        assert!(at(&img, 1, 5)[0] > 240 && at(&img, 98, 5)[2] > 240);
        let style = ShapeStyle { opacity: Some(0.5), no_fill: true, outline: Some(Line { width: 4.0, color: [1.0; 4] }), ..Default::default() };
        let (img, place) = draw(&Job::new([100.0, 100.0], [1.0; 4], &style, 1.0));
        let edge = (-place[1]) as u32; // the box's top edge in the picture
        assert_eq!(at(&img, 50, 50)[3], 0, "no fill");
        assert!((120..=135).contains(&at(&img, 50, edge)[3]), "half-transparent outline: {:?}", at(&img, 50, edge));
    }
}
