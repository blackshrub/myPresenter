// Compositor shaders. Every layer is premultiplied alpha in linear light; render targets are sRGB,
// so the hardware encodes on write and decodes on read.

struct Globals {
    screen: vec2<f32>, // size of the target being drawn into, in pixels
    _pad: vec2<f32>,
};

@group(0) @binding(0) var<uniform> g: Globals;
@group(0) @binding(2) var smp: sampler;

fn to_clip(px: vec2<f32>) -> vec4<f32> {
    return vec4<f32>(px.x / g.screen.x * 2.0 - 1.0, 1.0 - px.y / g.screen.y * 2.0, 0.0, 1.0);
}

fn corner(i: u32) -> vec2<f32> {
    return vec2<f32>(f32(i & 1u), f32(i >> 1u)); // triangle strip of 4 vertices
}

// ---- Textured quads: images, cached layers, solid colours (white texture times colour) ----

struct Quad {
    @location(0) rect: vec4<f32>,   // x, y, w, h in pixels
    @location(1) uv: vec4<f32>,     // u0, v0, u1, v1
    @location(2) color: vec4<f32>,  // multiplier, premultiplied (opacity folded in)
    @location(3) params: vec4<f32>, // x: texture holds straight alpha; for video: x BT.601, y full range
};

struct QuadOut {
    @builtin(position) clip: vec4<f32>,
    @location(0) uv: vec2<f32>,
    @location(1) color: vec4<f32>,
    @location(2) params: vec4<f32>,
};

@vertex
fn quad_vs(@builtin(vertex_index) i: u32, q: Quad) -> QuadOut {
    let c = corner(i);
    var out: QuadOut;
    out.clip = to_clip(q.rect.xy + c * q.rect.zw);
    // Quarter turns from a phone recording's display matrix, without a CPU frame copy.
    var uv = c;
    switch u32(q.params.w) {
        case 1u: { uv = vec2<f32>(c.y, 1.0 - c.x); }
        case 2u: { uv = 1.0 - c; }
        case 3u: { uv = vec2<f32>(1.0 - c.y, c.x); }
        default: {}
    }
    out.uv = mix(q.uv.xy, q.uv.zw, uv);
    out.color = q.color;
    out.params = q.params;
    return out;
}

@group(1) @binding(0) var tex0: texture_2d<f32>;
@group(1) @binding(1) var tex1: texture_2d<f32>;

@fragment
fn quad_fs(in: QuadOut) -> @location(0) vec4<f32> {
    let color = quad_color(in);
    // Solid rounded rectangle. Clip the premultiplied color at subpixel precision.
    if (in.params.z > 0.0) {
        let half_size = in.params.xy;
        let radius = in.params.z;
        let q = abs(in.uv * 2.0 - 1.0) * half_size - half_size + vec2<f32>(radius);
        let d = length(max(q, vec2<f32>(0.0))) + min(max(q.x, q.y), 0.0) - radius;
        return color * clamp(0.5 - d, 0.0, 1.0);
    }
    return color;
}

// The two compositor layers already have output resolution and premultiplied
// alpha. One sample per pixel, independent of the number of stripes or spokes.
@fragment
fn mask_fs(in: QuadOut) -> @location(0) vec4<f32> {
    let c = textureSampleLevel(tex0, smp, in.uv, 0.0);
    let kind = u32(in.params.x);
    if (kind == 0u) { // Iris uses a pixel radius.
        return c * clamp(in.params.y - distance(in.clip.xy, g.screen * 0.5) + 0.5, 0.0, 1.0);
    }
    let area = max(in.color.zw, vec2<f32>(0.00001));
    let uv = (in.uv - in.color.xy) / area;
    let centre = uv * 2.0 - 1.0;
    let d = abs(centre);
    var at = 0.0;
    switch kind { // renderer::Mask
        case 1u: { at = max(d.x, d.y); }
        case 2u: { at = (d.x + d.y) * 0.5; }
        case 3u: { at = min(d.x, d.y); }
        case 4u: { at = length(d * area * g.screen) / length(area * g.screen); }
        case 5u: { at = d.y; }
        case 6u: { at = d.x; }
        case 7u: { at = fract(uv.y * 6.0); }
        case 8u: { at = fract(uv.x * 6.0); }
        case 9u: { at = fract(uv.x * 4.0 + floor(uv.y * 8.0) * 0.5); }
        case 10u: { at = fract(uv.y * 4.0 + floor(uv.x * 8.0) * 0.5); }
        default: {
            let v = centre * area * g.screen;
            let angle = atan2(v.x, -v.y + 0.000001) / 6.2831853;
            at = select(fract(angle * in.params.z), abs(angle) * 2.0, kind == 11u);
        }
    }
    at = select(at, 1.0 - at, in.params.z < 0.0);
    let width = max(1.0, min(area.x * g.screen.x, area.y * g.screen.y));
    let p = in.params.y;
    return c * select(0.0, clamp((p - at) * width + 0.5, 0.0, 1.0), p > 0.0);
}

// A verse of a lyric carousel: a cached layer, moved and shrunk as a whole. `color` holds the rows
// of its first and last line and the opacity at each, `params` its window and how many rows it
// fades over at both ends, `beyond` how much still shows above and below the window.
struct VerseOut {
    @builtin(position) clip: vec4<f32>,
    @location(0) uv: vec2<f32>,
    @location(1) color: vec4<f32>,
    @location(2) params: vec4<f32>,
    @location(3) beyond: vec2<f32>,
};

@vertex
fn verse_vs(@builtin(vertex_index) i: u32, q: Quad) -> VerseOut {
    let c = corner(i);
    var out: VerseOut;
    out.beyond = q.uv.xy;
    out.clip = to_clip(q.rect.xy + c * q.rect.zw);
    out.uv = c;
    out.color = q.color;
    out.params = q.params;
    return out;
}

@fragment
fn verse_fs(in: VerseOut) -> @location(0) vec4<f32> {
    // At full size the four taps fall on one texel and the text stays as sharp as a still slide.
    // Shrunk, they spread to the pixel's footprint, so thin strokes do not shimmer on the way.
    let size = vec2<f32>(textureDimensions(tex0));
    let o = max(fwidth(in.uv) * size - 1.0, vec2<f32>(0.0)) * 0.5 / size;
    var c = textureSampleLevel(tex0, smp, in.uv - o, 0.0) + textureSampleLevel(tex0, smp, in.uv + o, 0.0);
    c += textureSampleLevel(tex0, smp, in.uv + vec2<f32>(o.x, -o.y), 0.0);
    c += textureSampleLevel(tex0, smp, in.uv + vec2<f32>(-o.x, o.y), 0.0);
    let row = in.clip.y;
    let at = clamp((row - in.color.x) / max(in.color.y - in.color.x, 1.0), 0.0, 1.0);
    let edge = vec2<f32>(row - in.params.x, in.params.y - row);
    let inside = mix(in.beyond, vec2<f32>(1.0), smoothstep(vec2<f32>(0.0), vec2<f32>(max(in.params.z, 0.01)), edge));
    return c * 0.25 * mix(in.color.z, in.color.w, at) * inside.x * inside.y;
}

// Perspective transitions: the four corners come in clip space (w carries the depth), so the GPU
// interpolates uv with perspective correction.
struct Warp {
    @location(0) c0: vec4<f32>,
    @location(1) c1: vec4<f32>,
    @location(2) c2: vec4<f32>,
    @location(3) c3: vec4<f32>,
    @location(4) uv: vec4<f32>,
    @location(5) color: vec4<f32>,
};

@vertex
fn warp_vs(@builtin(vertex_index) i: u32, q: Warp) -> QuadOut {
    var corners = array<vec4<f32>, 4>(q.c0, q.c1, q.c2, q.c3);
    var out: QuadOut;
    out.clip = corners[i];
    out.uv = mix(q.uv.xy, q.uv.zw, corner(i));
    out.color = q.color;
    out.params = vec4<f32>(0.0);
    return out;
}

fn quad_color(in: QuadOut) -> vec4<f32> {
    // Shrunk (an output in a stage preview, a slide picture): average bilinear taps spread over the
    // pixel's footprint, a box filter; one bilinear read sees 4 texels and loses thin strokes. Each
    // tap covers about 2 texels, so up to 8 x 8 taps handle 16x shrinking; 1:1 stays a single read.
    let d = fwidth(in.uv);
    let n = vec2<u32>(clamp(ceil(d * vec2<f32>(textureDimensions(tex0)) * 0.5), vec2<f32>(1.0), vec2<f32>(8.0)));
    var c = vec4<f32>(0.0);
    for (var y = 0u; y < n.y; y++) {
        for (var x = 0u; x < n.x; x++) {
            let o = (vec2<f32>(f32(x), f32(y)) + 0.5) / vec2<f32>(n) - 0.5;
            c += textureSampleLevel(tex0, smp, in.uv + o * d, 0.0);
        }
    }
    c /= f32(n.x * n.y);
    if (in.params.x > 0.5) {
        c = vec4<f32>(c.rgb * c.a, c.a); // straight alpha image: premultiply
    }
    return c * in.color;
}

// ---- Video: NV12 planes in tex0 (Y) and tex1 (UV), matrix and range from the file ----

fn srgb_to_linear(c: vec3<f32>) -> vec3<f32> {
    return select(pow((c + 0.055) / 1.055, vec3<f32>(2.4)), c / 12.92, c <= vec3<f32>(0.04045));
}

fn yuv_to_rgb(y_in: f32, c_in: vec2<f32>, bt601: bool, full: bool) -> vec3<f32> {
    var y = y_in;
    var c = c_in - vec2<f32>(128.0 / 255.0);
    if (!full) {
        y = (y - 16.0 / 255.0) * (255.0 / 219.0);
        c = c * (255.0 / 224.0);
    }
    if (bt601) {
        return vec3<f32>(y + 1.402 * c.y, y - 0.344136 * c.x - 0.714136 * c.y, y + 1.772 * c.x);
    }
    return vec3<f32>(y + 1.5748 * c.y, y - 0.1873 * c.x - 0.4681 * c.y, y + 1.8556 * c.x);
}

@fragment
fn nv12_fs(in: QuadOut) -> @location(0) vec4<f32> {
    let rgb = yuv_to_rgb(textureSample(tex0, smp, in.uv).r, textureSample(tex1, smp, in.uv).rg, in.params.x > 0.5, in.params.y > 0.5);
    return vec4<f32>(srgb_to_linear(clamp(rgb, vec3<f32>(0.0), vec3<f32>(1.0))), 1.0) * in.color;
}

