// Slug glyph coverage. Port of Eric Lengyel's reference shaders (MIT OR Apache-2.0,
// https://github.com/EricLengyel/Slug; JCGT 2017 "GPU-Centered Font Rendering Directly from Glyph
// Outlines"; patent dedicated to the public domain). Storage buffers replace the curve and band
// textures; the root classification and coverage math are the reference's.
// The focus entrance adds room for a varying filter outside the usual one-pixel border.

struct Globals {
    screen: vec2<f32>,
    _pad: vec2<f32>,
};
@group(0) @binding(0) var<uniform> g: Globals;
@group(1) @binding(0) var<storage, read> curves: array<vec4<f32>>;
@group(1) @binding(1) var<storage, read> bands: array<u32>;

struct Inst {
    @location(0) pos: vec2<f32>,   // top left of the dilated quad, px
    @location(1) size: vec2<f32>,  // px
    @location(2) em: vec4<f32>,    // em coordinates at the top-left and bottom-right corners (y up)
    @location(3) band: vec4<f32>,  // em to band index: scale x, y, offset x, y
    @location(4) glyph: vec4<u32>, // band header, last horizontal and vertical band, CPU group index
    @location(5) color: vec4<f32>, // premultiplied, linear
    @location(6) motion: vec2<f32>,
};

struct Out {
    @builtin(position) clip: vec4<f32>,
    @location(0) em: vec2<f32>,
    @location(1) @interpolate(flat) band: vec4<f32>,
    @location(2) @interpolate(flat) glyph: vec4<u32>,
    @location(3) @interpolate(flat) color: vec4<f32>,
    @location(4) @interpolate(flat) blur: f32,
};

@vertex
fn slug_vs(@builtin(vertex_index) i: u32, v: Inst) -> Out {
    let c = vec2<f32>(f32(i & 1u), f32(i >> 1u));
    let pad = (2.0 * c - 1.0) * (2.0 * v.motion.x);
    var delta = c * v.size + pad;
    if (v.motion.y != 0.0) {
        let cs = cos(v.motion.y);
        let sn = sin(v.motion.y);
        delta = vec2<f32>(cs * delta.x - sn * delta.y, sn * delta.x + cs * delta.y);
    }
    let px = v.pos + delta;
    var o: Out;
    o.blur = v.motion.x;
    o.clip = vec4<f32>(px.x / g.screen.x * 2.0 - 1.0, 1.0 - px.y / g.screen.y * 2.0, 0.0, 1.0);
    o.em = mix(v.em.xy, v.em.zw, c) + pad * (v.em.zw - v.em.xy) / max(v.size, vec2<f32>(1.0));
    o.band = v.band;
    o.glyph = v.glyph;
    o.color = v.color;
    return o;
}

// Which roots of a sample-relative curve cross the ray, from the signs of its y coordinates.
fn root_code(y1: f32, y2: f32, y3: f32) -> u32 {
    let i1 = bitcast<u32>(y1) >> 31u;
    let i2 = bitcast<u32>(y2) >> 30u;
    let i3 = bitcast<u32>(y3) >> 29u;
    var shift = (i2 & 2u) | (i1 & ~2u);
    shift = (i3 & 4u) | (shift & ~4u);
    return (0x2E74u >> shift) & 0x0101u;
}

// x where the curve crosses y = 0 (both roots of a t^2 - 2b t + c).
fn solve_horiz(p12: vec4<f32>, p3: vec2<f32>) -> vec2<f32> {
    let a = p12.xy - p12.zw * 2.0 + p3;
    let b = p12.xy - p12.zw;
    let d = sqrt(max(b.y * b.y - a.y * p12.y, 0.0));
    var t1 = (b.y - d) / a.y;
    var t2 = (b.y + d) / a.y;
    if (abs(a.y) < 1.0 / 65536.0) {
        t1 = p12.y * 0.5 / b.y;
        t2 = t1;
    }
    return vec2<f32>((a.x * t1 - b.x * 2.0) * t1 + p12.x, (a.x * t2 - b.x * 2.0) * t2 + p12.x);
}

// y where the curve crosses x = 0.
fn solve_vert(p12: vec4<f32>, p3: vec2<f32>) -> vec2<f32> {
    let a = p12.xy - p12.zw * 2.0 + p3;
    let b = p12.xy - p12.zw;
    let d = sqrt(max(b.x * b.x - a.x * p12.x, 0.0));
    var t1 = (b.x - d) / a.x;
    var t2 = (b.x + d) / a.x;
    if (abs(a.x) < 1.0 / 65536.0) {
        t1 = p12.x * 0.5 / b.x;
        t2 = t1;
    }
    return vec2<f32>((a.y * t1 - b.y * 2.0) * t1 + p12.y, (a.y * t2 - b.y * 2.0) * t2 + p12.y);
}

// Coverage of a window 1/ppe em wide around rc (ppe: window size in pixels per em, x and y).
fn coverage(rc: vec2<f32>, ppe: vec2<f32>, band: vec4<f32>, glyph: vec4<u32>) -> f32 {
    let last = vec2<i32>(i32(glyph.z), i32(glyph.y)); // last vertical band, last horizontal band
    let bi = clamp(vec2<i32>(rc * band.xy + band.zw), vec2<i32>(0), last);
    let start = glyph.x;

    // Horizontal band: rays along +x.
    var xcov = 0.0;
    var xwgt = 0.0;
    let hh = start + 2u * u32(bi.y);
    let hoff = start + bands[hh + 1u];
    for (var k = 0u; k < bands[hh]; k++) {
        let ci = bands[hoff + k];
        let p12 = curves[ci] - vec4<f32>(rc, rc);
        let p3 = curves[ci + 1u].xy - rc;
        if (max(max(p12.x, p12.z), p3.x) * ppe.x < -0.5) {
            break; // sorted by max x: no later curve reaches this pixel
        }
        let code = root_code(p12.y, p12.w, p3.y);
        if (code != 0u) {
            let r = solve_horiz(p12, p3) * ppe.x;
            if ((code & 1u) != 0u) {
                xcov += saturate(r.x + 0.5);
                xwgt = max(xwgt, saturate(1.0 - abs(r.x) * 2.0));
            }
            if (code > 1u) {
                xcov -= saturate(r.y + 0.5);
                xwgt = max(xwgt, saturate(1.0 - abs(r.y) * 2.0));
            }
        }
    }

    // Vertical band: rays along +y.
    var ycov = 0.0;
    var ywgt = 0.0;
    let vh = start + 2u * (u32(last.y) + 1u + u32(bi.x));
    let voff = start + bands[vh + 1u];
    for (var k = 0u; k < bands[vh]; k++) {
        let ci = bands[voff + k];
        let p12 = curves[ci] - vec4<f32>(rc, rc);
        let p3 = curves[ci + 1u].xy - rc;
        if (max(max(p12.y, p12.w), p3.y) * ppe.y < -0.5) {
            break;
        }
        let code = root_code(p12.x, p12.z, p3.x);
        if (code != 0u) {
            let r = solve_vert(p12, p3) * ppe.y;
            if ((code & 1u) != 0u) {
                ycov -= saturate(r.x + 0.5);
                ywgt = max(ywgt, saturate(1.0 - abs(r.x) * 2.0));
            }
            if (code > 1u) {
                ycov += saturate(r.y + 0.5);
                ywgt = max(ywgt, saturate(1.0 - abs(r.y) * 2.0));
            }
        }
    }

    // Nonzero fill: blend both rays by how close each came to an edge.
    let cov = max(abs(xcov * xwgt + ycov * ywgt) / max(xwgt + ywgt, 1.0 / 65536.0), min(abs(xcov), abs(ycov)));
    return saturate(cov);
}

// Four quarter-pixel windows per pixel: the two-ray estimate is exact for an edge crossing the whole
// window but not for one clipping its corner, and smaller windows shrink that error. Measured against
// the exact-area reference (text_ab): mean error 0.94 -> 0.30 /255 at 60 px, 5.1 -> 1.3 at 14 px, at
// no measurable cost for a layer drawn once per slide.
@fragment
fn slug_fs(in: Out) -> @location(0) vec4<f32> {
    let epp = fwidth(in.em); // em per pixel
    let ppe = 1.0 / epp;
    // Filter just the entering ink, never its background. Each tap integrates a
    // window one step wide. The binomial kernel converges to the normal 2x2 grid.
    let blur = in.blur;
    if (blur > 0.01) {
        let step_px = max(0.5, blur * 0.66667);
        let edge = min(1.0, blur) / 32.0;
        let mid = 0.5 - 6.0 * edge;
        let w = array<f32, 6>(edge, 5.0 * edge, mid, mid, 5.0 * edge, edge);
        var sum = 0.0;
        for (var y = 0; y < 6; y++) {
            for (var x = 0; x < 6; x++) {
                let offset = vec2<f32>(f32(x) - 2.5, f32(y) - 2.5) * step_px * epp;
                sum += w[x] * w[y] * coverage(in.em + offset, ppe / step_px, in.band, in.glyph);
            }
        }
        return in.color * sum;
    }
    // 2 x 2 quarter-pixel windows; em y runs opposite to pixel y, the offsets are symmetric anyway
    let q = epp * 0.25;
    var c = 0.0;
    c += coverage(in.em + vec2<f32>(-q.x, -q.y), ppe * 2.0, in.band, in.glyph);
    c += coverage(in.em + vec2<f32>(q.x, -q.y), ppe * 2.0, in.band, in.glyph);
    c += coverage(in.em + vec2<f32>(-q.x, q.y), ppe * 2.0, in.band, in.glyph);
    c += coverage(in.em + vec2<f32>(q.x, q.y), ppe * 2.0, in.band, in.glyph);
    return in.color * (c * 0.25);
}
