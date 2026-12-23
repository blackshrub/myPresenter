// The lens: trail, glow, blur, light shafts, colour and the protection of the lyrics. tex_a is the pyramid of the
// picture (alpha: light over the glow threshold), tex_b the picture itself, tex_c the glow or the last trail.
fn enc(c: vec3<f32>) -> vec3<f32> {
    return select(1.055 * pow(c, vec3<f32>(1.0 / 2.4)) - 0.055, c * 12.92, c <= vec3<f32>(0.0031308));
}

// Levels are meant for a pyramid of 512 lines; a small preview has a smaller one.
fn fit(lod: f32) -> f32 { return max(lod + log2(f32(textureDimensions(tex_a, 0).y) / 512.0), 0.0); }

// A smooth blur from one level of the pyramid (cubic weights in four samples).
fn soft(uv: vec2<f32>, level: f32) -> vec4<f32> {
    let lod = fit(level);
    let size = vec2<f32>(textureDimensions(tex_a, 0)) / exp2(lod);
    let st = uv * size - 0.5;
    let i = floor(st);
    let f = st - i;
    let g = 1.0 - f;
    let w0 = g * g * g / 6.0;
    let w1 = (4.0 - 6.0 * f * f + 3.0 * f * f * f) / 6.0;
    let w3 = f * f * f / 6.0;
    let w2 = 1.0 - w0 - w1 - w3;
    let g0 = w0 + w1;
    let g1 = w2 + w3;
    let a = (i - 0.5 + w1 / g0) / size;
    let b = (i + 1.5 + w3 / g1) / size;
    return (textureSampleLevel(tex_a, smp, vec2<f32>(a.x, a.y), lod) * g0.x + textureSampleLevel(tex_a, smp, vec2<f32>(b.x, a.y), lod) * g1.x) * g0.y
        + (textureSampleLevel(tex_a, smp, vec2<f32>(a.x, b.y), lod) * g0.x + textureSampleLevel(tex_a, smp, vec2<f32>(b.x, b.y), lod) * g1.x) * g1.y;
}
// Light that spreads keeps the hue of the picture and leans to the light colour of the main layer.
fn lit(s: vec4<f32>) -> vec3<f32> {
    let h = pow(s.rgb / max(max(s.r, max(s.g, s.b)), 0.001), vec3<f32>(1.5));
    let tint = u.layers[0].high.rgb;
    return mix(h, tint / max(max(tint.r, max(tint.g, tint.b)), 0.001), select(0.45, 0.0, u.layers[0].a.x == 127.0)) * s.a;
}
fn aspect() -> f32 { return u.view.x / u.view.y; }

@fragment
fn fs_trail(o: Out) -> @location(0) vec4<f32> {
    let now = textureSampleLevel(tex_b, smp, o.uv, 0.0).rgb;
    let old = textureSampleLevel(tex_c, smp, (o.uv - 0.5) * (1.0 - u.haze.z * 0.9 * u.view.w) + 0.5, 0.0).rgb;
    return vec4<f32>(max(now, old * u.lens.w - 0.0004), 1.0);
}

@fragment
fn fs_down(o: Out) -> @location(0) vec4<f32> {
    let e = 0.5 / vec2<f32>(textureDimensions(tex_b, 0));
    let c = (textureSampleLevel(tex_b, smp, o.uv + e, 0.0).rgb + textureSampleLevel(tex_b, smp, o.uv - e, 0.0).rgb
        + textureSampleLevel(tex_b, smp, o.uv + vec2<f32>(e.x, -e.y), 0.0).rgb + textureSampleLevel(tex_b, smp, o.uv + vec2<f32>(-e.x, e.y), 0.0).rgb) * 0.25;
    let v = max(c.r, max(c.g, c.b));
    return vec4<f32>(c, v * smoothstep(0.28, 1.1, v));
}

@fragment
fn fs_mip(o: Out) -> @location(0) vec4<f32> {
    return textureSampleLevel(tex_a, smp, o.uv, 0.0);
}

@fragment
fn fs_glow(o: Out) -> @location(0) vec4<f32> {
    var c = vec3<f32>(0.0);
    if u.grade.w > 0.0 {
        let fall = mix(0.5, 1.02, u.lens.x);
        var w = 1.0;
        var sum = 0.0;
        for (var i = 1; i < 7; i++) {
            c += lit(soft(o.uv, f32(i))) * w;
            sum += w;
            w *= fall;
        }
        c *= u.grade.w * 2.6 / sum;
    }
    if u.shine.x > 0.0 {
        var s = vec3<f32>(0.0);
        for (var i = -20; i <= 20; i++) {
            let a = f32(i) / 20.0;
            let x = a * abs(a) * mix(0.08, 0.6, u.shine.y);
            s += lit(textureSampleLevel(tex_a, smp, o.uv + vec2<f32>(x, 0.0), fit(clamp(log2(abs(a) * mix(0.08, 0.6, u.shine.y) * 0.1 * 512.0 * aspect()), 1.0, 6.0)))) * exp(-3.2 * abs(a)) * (0.3 + abs(a));
        }
        c += s * u.shine.x * 0.30;
    }
    if u.shine.z > 0.0 {
        let source = vec2<f32>(0.5, mix(1.25, -0.25, u.shine.w));
        let lod = clamp(log2(length((source - o.uv) * vec2<f32>(aspect(), 1.0)) * 0.85 / 40.0 * 640.0), 1.4, 5.0);
        let fitted = fit(lod);
        var s = vec3<f32>(0.0);
        for (var i = 0; i < 40; i++) {
            let a = f32(i) / 40.0;
            s += lit(textureSampleLevel(tex_a, smp, mix(o.uv, source, a * 0.85), fitted)) * (1.0 - a) * (1.0 - a);
        }
        c += s * u.shine.z * 0.20;
    }
    return vec4<f32>(c, 1.0);
}

@fragment
fn fs_final(o: Out) -> @location(0) vec4<f32> {
    let uv = o.uv;
    let p = (uv - 0.5) * vec2<f32>(aspect(), 1.0);
    let away = max(abs(p - u.words.xy) - u.words.zw, vec2<f32>(0.0));
    let near = dot(away, away);
    var c = textureSampleLevel(tex_b, smp, uv, 0.0).rgb;
    let sharp = c;
    if u.drift.x > 0.0 {
        let d = vec2<f32>(cos(u.drift.y), sin(u.drift.y)) / vec2<f32>(aspect(), 1.0) * u.drift.x * 0.32;
        var s = vec3<f32>(0.0);
        for (var i = 0; i < 24; i++) { s += textureSampleLevel(tex_a, smp, uv + d * (f32(i) / 23.0 - 0.5), fit(clamp(log2(u.drift.x * 0.32 / 23.0 * 640.0), 0.0, 5.0))).rgb; }
        c = mix(c, s / 24.0, smoothstep(0.0, 0.08, u.drift.x));
    }
    var b = 7.6 * pow(u.lens.y, 0.8);
    b = max(b, u.focus.x * 7.0 * smoothstep(0.0, 0.42, length(p * vec2<f32>(0.62, 1.0)) - mix(0.05, 0.5, u.focus.y)));
    if u.words.z > 0.0 { b = max(b, u.focus.z * 7.0 * exp(-near * mix(90.0, 9.0, u.focus.w))); }
    if b > 0.01 { c = mix(c, soft(uv, max(b - 1.0, 0.0)).rgb, clamp(b, 0.0, 1.0)); }
    c = mix(c, max(c, sharp), u.lens.z * step(0.001, u.lens.y));
    if u.drift.z > 0.0 {
        let k = u.drift.z * 0.035 * smoothstep(u.drift.w * 0.8, 1.1, length(p) * 1.15) ;
        let lod = fit(max(b - 1.0, 0.0));
        let r = textureSampleLevel(tex_a, smp, 0.5 + (uv - 0.5) * (1.0 - k), lod).r - textureSampleLevel(tex_a, smp, uv, lod).r;
        let l = textureSampleLevel(tex_a, smp, 0.5 + (uv - 0.5) * (1.0 + k), lod).b - textureSampleLevel(tex_a, smp, uv, lod).b;
        c += vec3<f32>(r, 0.0, l);
    }
    if u.haze.x > 0.0 {
        let h = soft(uv, mix(2.6, 6.2, u.haze.y)).rgb;
        c = mix(c, c * 0.62 + h * 0.75, u.haze.x);
    }
    c += textureSampleLevel(tex_c, smp, uv, 0.0).rgb;
    c = max(c, vec3<f32>(0.0));
    // Colour of the whole picture.
    c *= vec3<f32>(1.0 + 0.28 * u.grade.z, 1.0, 1.0 - 0.28 * u.grade.z);
    var luma = dot(c, vec3<f32>(0.2126, 0.7152, 0.0722)) + 0.00001;
    c = max(mix(vec3<f32>(luma), c, u.grade.y), vec3<f32>(0.0));
    let k = mix(0.55, 1.45, u.grade.x);
    c *= pow(luma / 0.18, k - 1.0);
    c *= mix(1.0, smoothstep(1.25, 0.25, length(p * vec2<f32>(0.72, 1.1))), u.post.z);
    // Light over 1 rolls off to white and keeps its hue on the way.
    let top = max(c.r, max(c.g, c.b)) + 0.00001;
    // A work has done this itself: it keeps its brightest parts.
    let rest = mix(0.25, 0.001, u.count.w);
    let held = select(top, 1.0 - rest * exp((1.0 - rest - top) / rest), top > 1.0 - rest);
    c = mix(c * held / top, vec3<f32>(held), 0.7 * smoothstep(1.0, 3.6, top));
    // Behind the words light is rolled off to 0.087 plus grain, which keeps white text at 7:1 or better.
    // It fades out slowly: a short edge would show as a dark box on a bright picture.
    let m = u.count.z * exp(-near * 18.0);
    luma = dot(c, vec3<f32>(0.2126, 0.7152, 0.0722)) + 0.00001;
    // A work has its own shade there, so only what is still too bright changes.
    let dark = 0.06 * u.count.w;
    let dim = select((dark + (0.087 - dark) * (1.0 - exp(mix(-0.75, -1.0, u.count.w) * (luma - dark) / (0.087 - dark)))) / luma, 1.0, luma < dark);
    // Yellow made dark turns olive to the eye. The dimmed colour gets richer at the same light, so gold stays gold.
    let rich = pow(c / (max(c.r, max(c.g, c.b)) + 0.00001), vec3<f32>(1.0 + 1.1 * m * (1.0 - dim)));
    c = rich * luma / (dot(rich, vec3<f32>(0.2126, 0.7152, 0.0722)) + 0.00001) * mix(1.0, dim, m);
    let grain = (hash(o.at.xy, floor(u.view.z * 12.0) % 997.0) - 0.5) * u.post.y * 0.10;
    let n = fract(52.9829189 * fract(dot(o.at.xy, vec2<f32>(0.06711056, 0.00583715)))) - 0.5;
    return vec4<f32>(clamp(enc(clamp(c, vec3<f32>(0.0), vec3<f32>(1.0))) + grain + n / 255.0, vec3<f32>(0.0), vec3<f32>(1.0)), 1.0);
}
