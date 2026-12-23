
// ---- Text backdrop: the background blurred and darkened behind the text lines, or a dark scrim ----
// Soften's shape is a smooth union of rounded boxes round each line's ink, so it hugs the text
// block (a short last line gets a narrower waist). The scrim is a band across the whole width at
// the lines' height (prepare_backdrop widens the lines), as broadcast lower thirds darken: a
// floating dark patch looks heavy over a camera picture. Glass is one hard-edged rounded box
// round the text, the background blurred and darkened under a tint, with a light hairline edge.

struct Backdrop {
    lines: array<vec4<f32>, 32>, // ink box x0, y0, x1, y1 of each line, in target pixels; glass: [0] current box, [1] previous
    info: array<vec4<f32>, 32>,  // x: text size in pixels, y: 0 current slide, 1 previous slide; glass: x radius, y 1 if the box is there
    head: vec4<f32>,             // x: line count, y: 0 soften, 1 scrim, 2 glass, z: progress to current, w: glass border width
    params: vec4<f32>,           // x: darkening of dark backgrounds, y: luminance ceiling, z: scrim opacity
    tint: vec4<f32>,             // rgb: the scrim's or the glass's colour, linear; a: the glass's opacity
};
@group(2) @binding(0) var<uniform> bd: Backdrop;

fn sd_round_box(p: vec2<f32>, lo: vec2<f32>, hi: vec2<f32>, r: f32) -> f32 {
    let q = abs(p - (lo + hi) * 0.5) - (hi - lo) * 0.5 + vec2<f32>(r);
    return length(max(q, vec2<f32>(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

// Polynomial smooth minimum: joins neighbouring shapes with a fillet of width k.
fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}

// 1 over the text lines and a margin round them, then a Gaussian fall-off over about 1.5 text
// sizes, like a shadow rather than a box; the old slide's shape fades into the new one's as the
// transition runs. Keep its reach in step with prepare_backdrop's.
fn backdrop_mask(p: vec2<f32>) -> f32 {
    // current slide in x, previous in y (no indexed local arrays: those spill on some GPUs)
    var d = vec2<f32>(1e9);
    var falloff = vec2<f32>(1.0);
    let n = u32(bd.head.x);
    for (var i = 0u; i < n; i++) {
        let s = bd.info[i].x;
        let old = bd.info[i].y > 0.5;
        let pad = vec2<f32>(0.6, 0.35) * s;
        let box = sd_round_box(p, bd.lines[i].xy - pad, bd.lines[i].zw + pad, 0.45 * s);
        let joined = smin(select(d.x, d.y, old), box, 0.9 * s);
        d = select(vec2<f32>(joined, d.y), vec2<f32>(d.x, joined), old);
        let reach = select(1.5, 2.2, bd.head.y > 0.5) * s; // the scrim's band fades over more
        falloff = select(vec2<f32>(reach, falloff.y), vec2<f32>(falloff.x, reach), old);
    }
    let x = max(d, vec2<f32>(0.0)) / falloff;
    let m = exp(-3.0 * x * x);
    return mix(m.y, m.x, bd.head.z);
}

// The soften shoulder: dark backgrounds lose params.x of their light, bright ones approach the
// ceiling and never pass it, so white text keeps its contrast without a flat grey patch.
fn shoulder(l: f32, ceiling: f32) -> f32 {
    return select(bd.params.x, ceiling * (1.0 - exp(-l * bd.params.x / ceiling)) / l, l > 1e-5);
}

// Glass: the box morphs from the previous slide's to the current's; a box with no other fades.
fn glass_fs(p: vec2<f32>, uv: vec2<f32>) -> vec4<f32> {
    let t = bd.head.z;
    let now = bd.info[0].y > 0.5;
    let before = bd.info[1].y > 0.5;
    var b = bd.lines[0];
    var r = bd.info[0].x;
    var a = 1.0;
    if (now && before) {
        b = mix(bd.lines[1], bd.lines[0], t);
        r = mix(bd.info[1].x, bd.info[0].x, t);
    } else if (before) {
        b = bd.lines[1];
        r = bd.info[1].x;
        a = 1.0 - t;
    } else {
        a = t;
    }
    let d = sd_round_box(p, b.xy, b.zw, r);
    let cover = clamp(0.5 - d, 0.0, 1.0) * a;
    if (cover < 0.002) {
        discard;
    }
    // tex0: the background at an eighth of the size, blurred (about 22 px at 1080p); premultiplied,
    // linear light. Glass frosts more, with eight taps round it, and is a little more saturated.
    let texel = 3.0 / vec2<f32>(textureDimensions(tex0));
    var c = textureSampleLevel(tex0, smp, uv, 0.0);
    for (var i = 0u; i < 8u; i++) {
        let angle = f32(i) * 0.7853982;
        c += textureSampleLevel(tex0, smp, uv + vec2<f32>(cos(angle), sin(angle)) * texel, 0.0);
    }
    c /= 9.0;
    let l = dot(c.rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
    let rich = max(mix(vec3<f32>(l), c.rgb, 1.3), vec3<f32>(0.0));
    var g = vec4<f32>(rich * shoulder(l, bd.params.y), c.a);
    g = vec4<f32>(bd.tint.rgb * bd.tint.a, bd.tint.a) + g * (1.0 - bd.tint.a);
    // a white hairline at 16 % just inside the edge
    let edge = 0.16 * (clamp(0.5 - d, 0.0, 1.0) - clamp(0.5 - d - bd.head.w, 0.0, 1.0));
    g = vec4<f32>(vec3<f32>(edge), edge) + g * (1.0 - edge);
    return g * cover;
}

@fragment
fn backdrop_fs(in: QuadOut) -> @location(0) vec4<f32> {
    if (bd.head.y > 1.5) {
        return glass_fs(in.clip.xy, in.uv);
    }
    let m = backdrop_mask(in.clip.xy);
    if (m < 0.002) {
        discard; // the far tail: no sample, no blend
    }
    if (bd.head.y > 0.5) {
        let a = bd.params.z * m;
        return vec4<f32>(bd.tint.rgb * a, a);
    }
    // tex0: the background at an eighth of the size, blurred; premultiplied, linear light
    let c = textureSampleLevel(tex0, smp, in.uv, 0.0);
    let l = dot(c.rgb, vec3<f32>(0.2126, 0.7152, 0.0722));
    return vec4<f32>(c.rgb * shoulder(l, bd.params.y), c.a) * m;
}
