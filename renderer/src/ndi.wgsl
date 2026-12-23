// Output frame -> NDI UYVA (UYVY 4:2:2 BT.709 limited range, then a full-resolution alpha plane),
// the format NDI encodes without converting. Each invocation handles four horizontal pixels.

struct Params {
    width: u32,
    height: u32,
    premultiplied: u32, // 1: colour times alpha in gamma space, as ProPresenter's "premultiplied" NDI mode
    alpha: u32,         // 1: write the alpha plane (UYVA), 0: UYVY only
};

@group(0) @binding(0) var src: texture_2d<f32>; // sRGB target: loads return linear, premultiplied
@group(0) @binding(1) var<storage, read_write> uyvy: array<u32>;
@group(0) @binding(2) var<storage, read_write> alpha_plane: array<u32>;
@group(0) @binding(3) var<uniform> p: Params;
// Set when any pixel of the frame is not fully opaque: an opaque frame can go out as UYVY.
@group(0) @binding(4) var<storage, read_write> translucent: atomic<u32>;
var<workgroup> wg_translucent: atomic<u32>;

fn linear_to_srgb(c: vec3<f32>) -> vec3<f32> {
    return select(1.055 * pow(c, vec3<f32>(1.0 / 2.4)) - 0.055, c * 12.92, c <= vec3<f32>(0.0031308));
}

// Straight colour in gamma space (premultiplied in gamma space when asked) and alpha.
fn pixel(x: u32, y: u32) -> vec4<f32> {
    let v = textureLoad(src, vec2<i32>(i32(x), i32(y)), 0);
    var rgb = vec3<f32>(0.0);
    if (v.a > 0.0) {
        rgb = linear_to_srgb(clamp(v.rgb / v.a, vec3<f32>(0.0), vec3<f32>(1.0)));
    }
    if (p.premultiplied == 1u) {
        rgb = rgb * v.a;
    }
    return vec4<f32>(rgb, v.a);
}

fn yuv(c: vec3<f32>) -> vec3<f32> {
    let y = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b;
    return vec3<f32>(16.0 + 219.0 * y, 128.0 + 224.0 * (c.b - y) / 1.8556, 128.0 + 224.0 * (c.r - y) / 1.5748);
}

fn byte(v: f32) -> u32 {
    return u32(round(clamp(v, 0.0, 255.0)));
}

@compute @workgroup_size(64)
fn to_uyva(@builtin(global_invocation_id) id: vec3<u32>, @builtin(local_invocation_index) li: u32) {
    let quads = p.width / 4u;
    if (id.x < quads * p.height) {
        convert(id.x, quads);
    }
    // one global atomic per workgroup, not per pixel quad
    workgroupBarrier();
    if (li == 0u && atomicLoad(&wg_translucent) != 0u) {
        atomicOr(&translucent, 1u);
    }
}

fn convert(i: u32, quads: u32) {
    let id = vec3<u32>(i, 0u, 0u);
    let y = id.x / quads;
    let x0 = (id.x % quads) * 4u;
    var a_word = 0u;
    for (var k = 0u; k < 2u; k++) {
        let pa = pixel(x0 + 2u * k, y);
        let pb = pixel(x0 + 2u * k + 1u, y);
        let ya = yuv(pa.rgb);
        let yb = yuv(pb.rgb);
        // memory order U Y0 V Y1; little-endian word
        uyvy[id.x * 2u + k] = byte((ya.y + yb.y) * 0.5) | (byte(ya.x) << 8u) | (byte((ya.z + yb.z) * 0.5) << 16u) | (byte(yb.x) << 24u);
        a_word |= (byte(pa.a * 255.0) << (16u * k)) | (byte(pb.a * 255.0) << (16u * k + 8u));
    }
    if (p.alpha == 1u) {
        alpha_plane[id.x] = a_word;
        if (a_word != 0xffffffffu) {
            atomicStore(&wg_translucent, 1u);
        }
    }
}
