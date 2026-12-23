//! Glyph data for Slug text rendering (Eric Lengyel, "GPU-Centered Font Rendering Directly from
//! Glyph Outlines", JCGT 2017; reference shaders MIT OR Apache-2.0 at github.com/EricLengyel/Slug,
//! patent dedicated to the public domain in 2026). A glyph is its quadratic Bézier curves plus
//! horizontal and vertical bands that list the curves crossing them, sorted for early exit. The pixel
//! shader computes coverage from the curves themselves: sharp at any size, no atlas, nothing to
//! rasterise when a new glyph appears.

use kurbo::{BezPath, CubicBez, PathEl, Point};

/// Bands overlap by this much (em) so a curve on a band edge is in both.
const BAND_EPS: f64 = 1.0 / 1024.0;
const MAX_BANDS: usize = 16;
/// Cubic-to-quadratic and stroke tolerance in em: 0.02 px at 200 px text.
pub const ACCURACY: f64 = 1.0 / 10000.0;

#[derive(Clone, Copy, Debug)]
pub struct Glyph {
    /// Index of the glyph's band headers in the band buffer.
    pub start: u32,
    /// Horizontal and vertical band counts.
    pub bands: [u32; 2],
    /// xmin, ymin, xmax, ymax in em, y up.
    pub bbox: [f32; 4],
    /// Em to band index: scale x, scale y, offset x, offset y.
    pub transform: [f32; 4],
}

/// Curve and band data of every glyph so far, as uploaded to the GPU.
#[derive(Default)]
pub struct Store {
    /// p1.xy p2.xy per curve; p3 is the next entry's xy (consecutive curves of a contour share it).
    pub curves: Vec<[f32; 4]>,
    /// Per glyph: (count, offset) for each horizontal then each vertical band, then the curve lists.
    pub bands: Vec<u32>,
    pub dirty: bool,
}

type Quad = [[f64; 2]; 3];

/// The outline as contours of quadratic curves: lines become {p1, p2, p2}, cubics are split.
pub fn quadratics(path: &BezPath) -> Vec<Vec<Quad>> {
    let mut contours: Vec<Vec<Quad>> = Vec::new();
    let (mut start, mut cur) = (Point::ZERO, Point::ZERO);
    let p = |q: Point| [q.x, q.y];
    let push = |contours: &mut Vec<Vec<Quad>>, q: Quad| {
        if q[0] != q[1] || q[1] != q[2] {
            contours.last_mut().expect("contour").push(q);
        }
    };
    for el in path.elements() {
        match *el {
            PathEl::MoveTo(a) => {
                contours.push(Vec::new());
                (start, cur) = (a, a);
            }
            PathEl::LineTo(a) => {
                push(&mut contours, [p(cur), p(a), p(a)]);
                cur = a;
            }
            PathEl::QuadTo(c, a) => {
                push(&mut contours, [p(cur), p(c), p(a)]);
                cur = a;
            }
            PathEl::CurveTo(c1, c2, a) => {
                for (_, _, q) in CubicBez::new(cur, c1, c2, a).to_quads(ACCURACY) {
                    push(&mut contours, [p(q.p0), p(q.p1), p(q.p2)]);
                }
                cur = a;
            }
            PathEl::ClosePath => {
                if cur != start {
                    push(&mut contours, [p(cur), p(start), p(start)]);
                }
                cur = start;
            }
        }
    }
    contours.retain(|c| !c.is_empty());
    contours
}

impl Store {
    /// Adds a glyph outline (em units, y up). None when it has no curves (a space).
    pub fn add(&mut self, path: &BezPath) -> Option<Glyph> {
        let contours = quadratics(path);
        if contours.is_empty() {
            return None;
        }
        let mut curves: Vec<(u32, Quad)> = Vec::new();
        for contour in &contours {
            let base = self.curves.len() as u32;
            for (j, q) in contour.iter().enumerate() {
                self.curves.push([
                    q[0][0] as f32,
                    q[0][1] as f32,
                    q[1][0] as f32,
                    q[1][1] as f32,
                ]);
                curves.push((base + j as u32, *q));
            }
            let end = contour.last().expect("curve")[2];
            self.curves.push([end[0] as f32, end[1] as f32, 0.0, 0.0]);
        }
        let mut bbox = [f64::MAX, f64::MAX, f64::MIN, f64::MIN];
        for (_, q) in &curves {
            for pt in q {
                bbox = [
                    bbox[0].min(pt[0]),
                    bbox[1].min(pt[1]),
                    bbox[2].max(pt[0]),
                    bbox[3].max(pt[1]),
                ];
            }
        }
        let h = bands(&curves, 1, bbox[1], bbox[3]); // horizontal bands split y, rays go along x
        let v = bands(&curves, 0, bbox[0], bbox[2]);
        let start = self.bands.len();
        self.bands.resize(start + 2 * (h.len() + v.len()), 0);
        for (i, list) in h.iter().chain(&v).enumerate() {
            let offset = (self.bands.len() - start) as u32;
            self.bands[start + 2 * i] = list.len() as u32;
            self.bands[start + 2 * i + 1] = offset;
            self.bands.extend(list);
        }
        self.dirty = true;
        let scale = |n: usize, lo: f64, hi: f64| if hi > lo { n as f64 / (hi - lo) } else { 0.0 };
        let (sx, sy) = (
            scale(v.len(), bbox[0], bbox[2]),
            scale(h.len(), bbox[1], bbox[3]),
        );
        Some(Glyph {
            start: start as u32,
            bands: [h.len() as u32, v.len() as u32],
            bbox: bbox.map(|b| b as f32),
            transform: [
                sx as f32,
                sy as f32,
                (-bbox[0] * sx) as f32,
                (-bbox[1] * sy) as f32,
            ],
        })
    }
}

/// Splits [lo, hi] along `axis` into the band count (1..=16) that keeps the fullest band smallest.
/// Each band lists its curves sorted by descending maximum on the other axis (the ray direction).
/// Straight lines parallel to the rays are left out: they never change the winding number.
fn bands(curves: &[(u32, Quad)], axis: usize, lo: f64, hi: f64) -> Vec<Vec<u32>> {
    let ray = 1 - axis;
    let usable: Vec<&(u32, Quad)> = curves
        .iter()
        .filter(|(_, q)| !(q[0][axis] == q[1][axis] && q[1][axis] == q[2][axis]))
        .collect();
    let range = |q: &Quad, a: usize| {
        (
            q[0][a].min(q[1][a]).min(q[2][a]),
            q[0][a].max(q[1][a]).max(q[2][a]),
        )
    };
    let split = |n: usize| -> Vec<Vec<u32>> {
        let size = (hi - lo) / n as f64;
        (0..n)
            .map(|i| {
                let (b0, b1) = (
                    lo + i as f64 * size - BAND_EPS,
                    lo + (i + 1) as f64 * size + BAND_EPS,
                );
                let mut list: Vec<&(u32, Quad)> = usable
                    .iter()
                    .copied()
                    .filter(|(_, q)| {
                        let (c0, c1) = range(q, axis);
                        c1 >= b0 && c0 <= b1
                    })
                    .collect();
                list.sort_by(|a, b| range(&b.1, ray).1.total_cmp(&range(&a.1, ray).1));
                list.into_iter().map(|(i, _)| *i).collect()
            })
            .collect()
    };
    let mut best = split(1);
    for n in 2..=MAX_BANDS {
        let try_n = split(n);
        if try_n.iter().map(Vec::len).max() < best.iter().map(Vec::len).max() {
            best = try_n;
        }
    }
    best
}

#[cfg(test)]
mod tests {
    use super::*;

    // Every curve must sit in a band of each direction covering it, or pixels there lose coverage.
    #[test]
    fn bands_cover_every_curve() {
        let mut path = BezPath::new();
        path.move_to((0.1, 0.0));
        path.line_to((0.6, 0.0));
        path.quad_to((0.7, 0.35), (0.6, 0.7));
        path.curve_to((0.4, 0.8), (0.2, 0.8), (0.1, 0.7));
        path.close_path();
        let mut s = Store::default();
        let g = s.add(&path).expect("glyph");
        let header = |i: usize| {
            (
                s.bands[g.start as usize + 2 * i],
                s.bands[g.start as usize + 2 * i + 1],
            )
        };
        let listed = |i: usize| {
            let (n, off) = header(i);
            s.bands[(g.start + off) as usize..(g.start + off + n) as usize].to_vec()
        };
        let (nh, nv) = (g.bands[0] as usize, g.bands[1] as usize);
        let h: std::collections::HashSet<u32> = (0..nh).flat_map(listed).collect();
        let v: std::collections::HashSet<u32> = (nh..nh + nv).flat_map(listed).collect();
        let total = quadratics(&path).iter().map(Vec::len).sum::<usize>();
        assert_eq!(
            h.len(),
            total - 1,
            "all but the flat bottom edge cross some horizontal band"
        );
        assert_eq!(
            v.len(),
            total - 1,
            "all but the upright closing edge cross some vertical band"
        );
        // contour sharing: curve i's end point is the next entry's start
        assert_eq!(s.curves.len(), total + 1);
    }
}
