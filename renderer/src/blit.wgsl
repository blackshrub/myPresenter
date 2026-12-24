// Copies a finished output (linear, premultiplied) to a monitor's swapchain, scaled to its size.
// The swapchain view is sRGB, so the hardware encodes. It is blended over the colour that the pass
// clears to: black, or the key colour for a video switcher.

@group(0) @binding(0) var src: texture_2d<f32>;
@group(0) @binding(1) var samp: sampler;

struct V {
    @builtin(position) pos: vec4<f32>,
    @location(0) uv: vec2<f32>,
}

@vertex
fn vs(@builtin(vertex_index) i: u32) -> V {
    let uv = vec2<f32>(f32((i << 1u) & 2u), f32(i & 2u)); // one triangle covering the screen
    return V(vec4<f32>(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0, 0.0, 1.0), uv);
}

@fragment
fn fs(v: V) -> @location(0) vec4<f32> {
    return textureSample(src, samp, v.uv);
}
