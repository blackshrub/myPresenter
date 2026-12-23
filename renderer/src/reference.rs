//! Exact-area glyph rasterizer, the reference the GPU text is compared with. An outline in pixel
//! space is flattened to lines within 1/1000 px and each line's signed area is accumulated per
//! pixel (the font-rs method, in f64): the result is the box-filtered coverage of the true shape.

use kurbo::{BezPath, PathEl, Point, Shape};

const TOLERANCE: f64 = 0.001;

/// Draws `path` (pixel space, nonzero fill) over `image` (coverage 0..1, `w` x `h`).
pub fn composite(path: &BezPath, image: &mut [f32], w: usize, h: usize) {
    let b = path.bounding_box();
    let (x0, y0) = (
        b.x0.floor().max(0.0) as usize,
        b.y0.floor().max(0.0) as usize,
    );
    let (x1, y1) = (
        (b.x1.ceil() as usize + 1).min(w),
        (b.y1.ceil() as usize + 1).min(h),
    );
    if x0 >= x1 || y0 >= y1 {
        return;
    }
    // Local buffer with a spare column so the last pixel of a row never spills into the next.
    let (lw, lh) = (x1 - x0 + 2, y1 - y0);
    let mut acc = vec![0.0f64; lw * lh + 1];
    let (mut start, mut cur) = (Point::ZERO, Point::ZERO);
    let origin = Point::new(x0 as f64, y0 as f64);
    kurbo::flatten(path, TOLERANCE, |el| match el {
        PathEl::MoveTo(p) => {
            start = p;
            cur = p;
        }
        PathEl::LineTo(p) => {
            line(
                &mut acc,
                lw,
                lh,
                cur - origin.to_vec2(),
                p - origin.to_vec2(),
            );
            cur = p;
        }
        PathEl::ClosePath => {
            line(
                &mut acc,
                lw,
                lh,
                cur - origin.to_vec2(),
                start - origin.to_vec2(),
            );
            cur = start;
        }
        _ => unreachable!("flatten yields lines only"),
    });
    for y in 0..lh {
        let mut sum = 0.0;
        for x in 0..lw {
            sum += acc[y * lw + x];
            let (gx, gy) = (x0 + x, y0 + y);
            if gx < w {
                let c = sum.abs().min(1.0) as f32; // nonzero winding, as the GPU path
                let px = &mut image[gy * w + gx];
                *px += c * (1.0 - *px);
            }
        }
    }
}

/// Signed area of one line segment, accumulated per pixel of each row it crosses.
fn line(acc: &mut [f64], w: usize, h: usize, p0: Point, p1: Point) {
    if p0.y == p1.y {
        return;
    }
    let (dir, p0, p1) = if p0.y < p1.y {
        (1.0, p0, p1)
    } else {
        (-1.0, p1, p0)
    };
    let dxdy = (p1.x - p0.x) / (p1.y - p0.y);
    let mut x = p0.x;
    let ystart = p0.y.max(0.0) as usize;
    if p0.y < 0.0 {
        x -= p0.y * dxdy;
    }
    for y in ystart..h.min(p1.y.ceil() as usize) {
        let row = y * w;
        let dy = ((y + 1) as f64).min(p1.y) - (y as f64).max(p0.y);
        let xnext = x + dxdy * dy;
        let d = dy * dir;
        let (xa, xb) = if x < xnext { (x, xnext) } else { (xnext, x) };
        let (xaf, xbc) = (xa.floor(), xb.ceil());
        let (xai, xbi) = (xaf as usize, xbc as usize);
        if xbi <= xai + 1 {
            let xmf = 0.5 * (x + xnext) - xaf;
            acc[row + xai] += d - d * xmf;
            acc[row + xai + 1] += d * xmf;
        } else {
            let s = 1.0 / (xb - xa);
            let x0f = xa - xaf;
            let a0 = 0.5 * s * (1.0 - x0f) * (1.0 - x0f);
            let x1f = xb - xbc + 1.0;
            let am = 0.5 * s * x1f * x1f;
            acc[row + xai] += d * a0;
            if xbi == xai + 2 {
                acc[row + xai + 1] += d * (1.0 - a0 - am);
            } else {
                let a1 = s * (1.5 - x0f);
                acc[row + xai + 1] += d * (a1 - a0);
                for xi in xai + 2..xbi - 1 {
                    acc[row + xi] += d * s;
                }
                let a2 = a1 + (xbi - xai - 3) as f64 * s;
                acc[row + xbi - 1] += d * (1.0 - a2 - am);
            }
            acc[row + xbi] += d * am;
        }
        x = xnext;
    }
}

#[cfg(test)]
mod tests {
    // The reference must be exact, or the A/B measures its own error.
    #[test]
    fn half_covered_pixels_are_exactly_half() {
        let mut path = kurbo::BezPath::new();
        path.move_to((1.5, 1.0)); // a 3 x 2 rectangle starting mid-pixel
        path.line_to((4.5, 1.0));
        path.line_to((4.5, 3.0));
        path.line_to((1.5, 3.0));
        path.close_path();
        let mut img = vec![0.0f32; 6 * 4];
        super::composite(&path, &mut img, 6, 4);
        let row: Vec<f32> = img[6..12].to_vec();
        assert_eq!(row, vec![0.0, 0.5, 1.0, 1.0, 0.5, 0.0]);
        let tri = {
            let mut t = kurbo::BezPath::new(); // right triangle over exactly one pixel: area 0.5
            t.move_to((2.0, 0.0));
            t.line_to((3.0, 1.0));
            t.line_to((2.0, 1.0));
            t.close_path();
            t
        };
        let mut img = vec![0.0f32; 6 * 2];
        super::composite(&tri, &mut img, 6, 2);
        assert!((img[2] - 0.5).abs() < 1e-6, "{}", img[2]);
    }
}
