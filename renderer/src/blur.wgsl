// One direction of a Gaussian blur, for text shadows and text backdrops. Premultiplied colour blurs
// correctly as is. Pixels outside the layer count as transparent, or with clamp_edges as the edge.

struct Params {
    dir: vec2<f32>, // (1, 0) or (0, 1)
    sigma: f32,
    clamp_edges: f32,
};
@group(0) @binding(0) var src: texture_2d<f32>;
@group(0) @binding(1) var<uniform> p: Params;

@vertex
fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4<f32> {
    let uv = vec2<f32>(f32((i << 1u) & 2u), f32(i & 2u));
    return vec4<f32>(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.0, 1.0);
}

@fragment
fn fs(@builtin(position) pos: vec4<f32>) -> @location(0) vec4<f32> {
    let size = vec2<i32>(textureDimensions(src));
    let c = vec2<i32>(pos.xy);
    let r = i32(ceil(p.sigma * 3.0));
    let step = vec2<i32>(p.dir);
    var sum = vec4<f32>(0.0);
    var total = 0.0;
    for (var k = -r; k <= r; k++) {
        let w = exp(-f32(k * k) / (2.0 * p.sigma * p.sigma));
        total += w;
        var q = c + step * k;
        if (p.clamp_edges > 0.5) {
            q = clamp(q, vec2<i32>(0), size - 1);
        }
        if (all(q >= vec2<i32>(0)) && all(q < size)) {
            sum += textureLoad(src, q, 0) * w;
        }
    }
    return sum / total;
}
