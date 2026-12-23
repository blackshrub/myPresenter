// Shared by the picture (scene.wgsl) and the lens (lens.wgsl).
struct Layer {
    a: vec4<f32>, // kind, blend, opacity, phase in seconds
    b: vec4<f32>, // three shape settings 0..1, distortion 0..1
    c: vec4<f32>, // scale, rotation, x, y
    d: vec4<f32>, // brightness, contrast 0..1, seed, share of the second colour 0..1
    low: vec4<f32>, // linear colour, area it shows in (0 all, 1 top, 2 bottom, 3 edges, 4 centre)
    high: vec4<f32>, // linear colour, size of the distortion 0..1
    peak: vec4<f32>, // linear colour, own picture: slot 0 or 1
    second: vec4<f32>, // linear colour, own picture: width / height
    e: vec4<f32>, // tilt back, tilt sideways (radians), repeats, 0
}
struct Recipe {
    view: vec4<f32>,  // width, height, clock, seconds since the last picture
    count: vec4<f32>, // layers, filters, lyric protection 0..1, 1 over a work
    post: vec4<f32>,  // brightness, grain, edge darkening, 0
    words: vec4<f32>, // lyric box: centre x, y, half width, half height (height 1, centre 0)
    ground: vec4<f32>, // linear colour under every layer
    layers: array<Layer, 8>,
    filters: array<vec4<f32>, 6>, // kind, amount, size, phase
    grade: vec4<f32>, // contrast 0..1, saturation 0..2, warmth -1..1, glow 0..1
    lens: vec4<f32>,  // glow size, blur, sharp part kept, trail left after this picture 0..1
    focus: vec4<f32>, // blur outside the centre, width of the sharp part, blur behind the words, its reach
    shine: vec4<f32>, // light streaks, their length, light shafts, height of their source
    drift: vec4<f32>, // blur along a line, its angle, colour split, where it starts
    haze: vec4<f32>,  // haze, its size, growth of the trail, 0
}
@group(0) @binding(0) var<uniform> u: Recipe;
@group(0) @binding(1) var smp: sampler;
@group(0) @binding(2) var tex_a: texture_2d<f32>;
@group(0) @binding(3) var tex_b: texture_2d<f32>;
@group(0) @binding(4) var tex_c: texture_2d<f32>;
@group(0) @binding(5) var tex_d: texture_2d<f32>; // the work under the layers

struct Out {
    @builtin(position) at: vec4<f32>,
    @location(0) uv: vec2<f32>,
}
@vertex
fn vs(@builtin(vertex_index) i: u32) -> Out {
    let p = vec2<f32>(f32(i & 1u), f32(i >> 1u)) * 4.0 - 1.0;
    return Out(vec4<f32>(p, 0.0, 1.0), vec2<f32>(0.5 + 0.5 * p.x, 0.5 - 0.5 * p.y));
}
const TAU: f32 = 6.2831853;
fn pcg(v: u32) -> u32 {
    let s = v * 747796405u + 2891336453u;
    let w = ((s >> ((s >> 28u) + 4u)) ^ s) * 277803737u;
    return (w >> 22u) ^ w;
}
fn hash(c: vec2<f32>, k: f32) -> f32 {
    let i = vec2<i32>(floor(c));
    let v = bitcast<u32>(i.x) * 0x8da6b343u ^ bitcast<u32>(i.y) * 0xd8163841u ^ u32(i32(k) + 4096) * 0xcb1ab31fu;
    return f32(pcg(v) >> 8u) / 16777216.0;
}
