// The picture: patterns and the filters that bend them. Light in linear colour, brighter than 1 where it is hot.
var<private> lamp_a: vec3<f32>; // colours of the light on a realistic object: main and from behind
var<private> lamp_b: vec3<f32>;
var<private> own: vec4<f32>; // colour of an own picture and how much of it shows
var<private> shade: f32; // extra share of the second colour, set by a pattern
fn vnoise(p: vec2<f32>) -> f32 {
    let i = floor(p);
    let f = p - i;
    let s = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i, 0.0), hash(i + vec2<f32>(1.0, 0.0), 0.0), s.x),
               mix(hash(i + vec2<f32>(0.0, 1.0), 0.0), hash(i + vec2<f32>(1.0, 1.0), 0.0), s.x), s.y);
}
fn fbm(p_in: vec2<f32>) -> f32 {
    var p = p_in;
    var sum = 0.0;
    var amp = 0.5;
    for (var i = 0; i < 3; i++) {
        sum += amp * vnoise(p);
        p = mat2x2<f32>(1.6, 1.2, -1.2, 1.6) * p + vec2<f32>(3.7, 1.9);
        amp *= 0.5;
    }
    return sum / 0.875;
}
fn rot(p: vec2<f32>, a: f32) -> vec2<f32> {
    let c = cos(a);
    let s = sin(a);
    return vec2<f32>(c * p.x - s * p.y, s * p.x + c * p.y);
}
// One depth of drifting points: x brightness, y a random tone per point.
fn specks(p: vec2<f32>, density: f32, radius: f32, soft: f32, k: f32, twinkle: f32) -> f32 {
    let cell = floor(p);
    let f = p - cell - 0.5;
    if hash(cell, k) > density { return 0.0; }
    let r = radius * (0.45 + 0.55 * hash(cell, k + 1.0));
    let o = (vec2<f32>(hash(cell, k + 2.0), hash(cell, k + 3.0)) - 0.5) * (1.0 - 2.0 * r);
    let d = length(f - o);
    let glint = 1.0 - twinkle * (0.5 + 0.5 * sin(u.view.z * (0.6 + 1.7 * hash(cell, k + 4.0)) + TAU * hash(cell, k + 5.0)));
    return smoothstep(r, r * (1.0 - soft), d) * (0.35 + 0.65 * hash(cell, k + 6.0)) * glint;
}

// ---- Layers. Each returns brightness and coverage (coverage hides what is behind in "Over"). ----
fn beams(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let r = rot(q, (k.x - 0.5) * 2.6);
    let x = r.x * mix(6.0, 1.1, k.y);
    let n = 0.6 * vnoise(vec2<f32>(x + t * 0.10, t * 0.09)) + 0.27 * vnoise(vec2<f32>(x * 3.1 - t * 0.16, t * 0.12 + 9.0))
          + 0.13 * vnoise(vec2<f32>(x * 9.0 + t * 0.21, 31.0));
    let e = mix(0.03, 0.34, k.z);
    let body = smoothstep(0.5 - e, 0.5 + e, n);
    let along = 0.4 + 0.75 * vnoise(vec2<f32>(x * 1.7 + 4.0, r.y * 1.2 - t * 0.22));
    return vec2<f32>(body * along, body);
}
fn rays(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let o = q + vec2<f32>(0.0, 0.62);
    let th = atan2(o.x, o.y + 0.06);
    let r = length(o);
    let f = mix(4.0, 20.0, k.x);
    let n = 0.62 * vnoise(vec2<f32>(th * f + t * 0.13 + 40.0, t * 0.11)) + 0.38 * vnoise(vec2<f32>(th * f * 2.6 - t * 0.2, 5.0 + t * 0.07));
    let e = mix(0.05, 0.32, k.z);
    let w = mix(0.4, 1.9, k.y);
    let v = smoothstep(0.5 - e, 0.5 + e, n) * (1.0 - smoothstep(0.45 * w, w, abs(th))) * exp(-r * 0.85) * 1.7 + 0.8 * exp(-r * r * 5.0);
    return vec2<f32>(v, v);
}
fn glows(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = 0.0;
    for (var i = 0; i < 5; i++) {
        let f = f32(i) + seed * 7.0;
        let c = vec2<f32>(0.85 * sin(t * (0.09 + 0.021 * f32(i)) + f * 2.4), 0.42 * cos(t * (0.075 + 0.017 * f32(i)) + f * 1.7));
        let r = mix(0.10, 0.46, k.x) * (0.55 + 0.6 * hash(vec2<f32>(f, 3.0), 1.0));
        let d = length(q - c) / r;
        let part = mix(exp(-d * d * 1.4), smoothstep(1.0, 0.72, d) * (0.55 + 0.45 * d), 1.0 - k.z);
        v += part * mix(0.35, 0.9, hash(vec2<f32>(f, 9.0), 2.0)) * smoothstep(f32(i) - 0.5, f32(i) + 0.5, mix(0.6, 5.0, k.y));
    }
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}
fn drape(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let sway = k.y * (0.9 * sin(q.y * 2.1 + t * 0.31 + q.x * 1.3) + 0.45 * sin(q.y * 4.3 - t * 0.23));
    let x = q.x * mix(7.0, 34.0, k.x) + sway * 2.2;
    let fold = 0.5 + 0.5 * sin(x + 3.4 * vnoise(vec2<f32>(x * 0.21, t * 0.13)));
    let lit = 0.35 + 0.75 * vnoise(vec2<f32>(x * 0.33 + 8.0, q.y * 1.3 - t * 0.28));
    let v = pow(fold, mix(7.0, 1.4, k.z)) * lit * smoothstep(0.62, -0.45, q.y);
    return vec2<f32>(v * 1.25, v);
}
fn horizon(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let y = q.y - 0.03 * k.z * sin(q.x * 2.3 + t * 0.35);
    let w = mix(0.25, 1.5, k.x);
    let fade = exp(-(q.x * q.x) / (w * w));
    let shimmer = 0.6 + 0.6 * vnoise(vec2<f32>(q.x * 5.0 - t * 0.5, t * 0.35));
    let v = (exp(-abs(y) * mix(420.0, 60.0, k.y)) * 1.3 + exp(-abs(y) * mix(26.0, 5.0, k.y)) * 0.55 * shimmer) * fade;
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}
fn smoke(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(1.1, 4.6, k.x) + vec2<f32>(t * 0.06, -t * 0.045);
    let w = vec2<f32>(fbm(p + vec2<f32>(0.0, t * 0.055)), fbm(p + vec2<f32>(5.2, 1.3 - t * 0.05)));
    let n = fbm(p + w * mix(0.3, 3.6, k.y));
    let v = smoothstep(mix(0.52, 0.2, k.z), mix(0.82, 0.92, k.z), n);
    return vec2<f32>(v, v);
}
fn aurora(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    var v = 0.0;
    for (var i = 0; i < 3; i++) {
        let j = f32(i);
        let bend = 0.15 * sin(q.x * (1.5 + 0.3 * j) + t * (0.15 + 0.04 * j) + j * 2.1) + 0.26 * (vnoise(vec2<f32>(q.x * 1.7 + j * 7.0, t * 0.12 + j)) - 0.5);
        let d = mix(-0.05, 0.34, k.x) - 0.13 * j + bend - q.y;
        let silk = 0.3 + 0.8 * vnoise(vec2<f32>(q.x * mix(7.0, 46.0, k.z) + j * 9.0 + bend * 6.0, t * 0.42 + j));
        v += smoothstep(-0.035, 0.02, d) * exp(-max(d, 0.0) * mix(9.0, 2.2, k.y)) * silk * (0.95 - 0.22 * j);
    }
    return vec2<f32>(v * 0.95, clamp(v, 0.0, 1.0));
}
fn water(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(2.2, 9.0, k.x);
    let w = vec2<f32>(vnoise(p * 0.8 + t * 0.12), vnoise(p * 0.8 + vec2<f32>(7.0, 3.0) - t * 0.10)) * mix(0.4, 2.4, k.y);
    let a = 1.0 - abs(2.0 * vnoise(p + w + vec2<f32>(t * 0.17, t * 0.08)) - 1.0);
    let b = 1.0 - abs(2.0 * vnoise(p * 1.4 - w + vec2<f32>(11.0 - t * 0.13, t * 0.11)) - 1.0);
    let v = pow(max(a, b * 0.92), mix(16.0, 4.0, k.z)) + 0.55 * pow(a * b, 3.0) + 0.10 * a;
    return vec2<f32>(v * 0.95, clamp(v, 0.0, 1.0));
}
fn ink(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(0.8, 3.6, k.x) + vec2<f32>(0.0, t * 0.02);
    let w = vec2<f32>(fbm(p + t * 0.04), fbm(p + vec2<f32>(3.1, 8.4 - t * 0.035)));
    let n = fbm(p + w * mix(0.6, 4.2, k.y));
    let vein = 1.0 - abs(2.0 * fract(n * mix(1.4, 5.0, k.z)) - 1.0);
    let v = pow(vein, 2.6) * (0.35 + 0.9 * n);
    return vec2<f32>(v, v);
}
fn silk(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    var p = q * mix(0.7, 2.6, k.x);
    for (var i = 1; i < 5; i++) {
        let f = f32(i);
        p += mix(0.15, 0.62, k.y) / f * vec2<f32>(sin(1.8 * f * p.y + t * 0.19 + f * 1.3), cos(1.6 * f * p.x - t * 0.16 + f * 2.1));
    }
    let wave = 0.5 + 0.5 * sin(3.0 * p.x + 2.2 * p.y);
    let rim = pow(1.0 - abs(2.0 * wave - 1.0), mix(14.0, 3.0, k.z));
    let v = 0.62 * wave * wave + 0.55 * rim * wave;
    return vec2<f32>(v, clamp(v * 1.3, 0.0, 1.0));
}
fn ring(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let r = length(q);
    let size = mix(0.10, 0.52, k.x) * (1.0 + 0.018 * sin(t * 0.7));
    let d = abs(r - size);
    let th = mix(0.0015, 0.03, k.y);
    let sheen = 0.72 + 0.28 * sin(atan2(q.y, q.x) * 2.0 + t * 0.45);
    let v = (smoothstep(th + 0.004, th, d) * 1.05 + exp(-d * mix(46.0, 7.0, k.z)) * 0.6) * sheen + 0.16 * smoothstep(size, 0.0, r);
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}
fn arches(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let spring = 0.12;
    let above = length(vec2<f32>(q.x, q.y - spring));
    let m = max(select(abs(q.x), above, q.y < spring), 0.004);
    let x = log2(m) * mix(1.2, 5.0, k.x) - t * 0.16;
    let c = abs(fract(x) - 0.5) * 2.0;
    let line = smoothstep(1.0 - mix(0.10, 0.75, k.y), 1.0, c);
    let pillar = 0.55 + 0.45 * hash(vec2<f32>(floor(x), 1.0), 4.0);
    let v = line * pillar * smoothstep(0.0, 0.09, m) * (1.15 - 0.55 * m) + k.z * 1.3 * exp(-m * m * 34.0) + 0.05 * k.z;
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}
fn glass(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(2.2, 9.0, k.x);
    let base = floor(p);
    var best = 9.0;
    var near = vec2<f32>(0.0);
    var id = vec2<f32>(0.0);
    for (var y = -1; y <= 1; y++) {
        for (var x = -1; x <= 1; x++) {
            let c = base + vec2<f32>(f32(x), f32(y));
            let o = c + 0.5 + 0.38 * sin(t * 0.16 + TAU * vec2<f32>(hash(c, 11.0), hash(c, 12.0))) - p;
            let d = dot(o, o);
            if d < best { best = d; near = o; id = c; }
        }
    }
    var edge = 9.0;
    for (var y = -1; y <= 1; y++) {
        for (var x = -1; x <= 1; x++) {
            let c = base + vec2<f32>(f32(x), f32(y));
            let o = c + 0.5 + 0.38 * sin(t * 0.16 + TAU * vec2<f32>(hash(c, 11.0), hash(c, 12.0))) - p;
            let e = o - near;
            if dot(e, e) > 0.0001 { edge = min(edge, dot(0.5 * (o + near), normalize(e))); }
        }
    }
    let lit = 0.5 + 0.5 * sin(t * (0.25 + 0.4 * hash(id, 13.0)) + TAU * hash(id, 14.0));
    let pane = mix(0.12, 1.0, hash(id, 15.0) * mix(1.0, lit, 0.35 + 0.65 * k.z)) * (0.8 + 0.4 * vnoise(p * 3.0));
    let lead = smoothstep(0.0, mix(0.02, 0.16, k.y), edge - mix(0.0, 0.05, k.y));
    return vec2<f32>(pane * lead, 1.0);
}
fn ground(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let y = q.y - mix(-0.25, 0.3, k.x);
    let sky = exp(-abs(y) * 9.0) * (0.55 + 0.45 * exp(-q.x * q.x * 1.6));
    if y <= 0.0 { return vec2<f32>(sky * k.z * 1.4, clamp(sky, 0.0, 1.0)); }
    let z = 0.24 / (y + 0.004);
    let g = vec2<f32>(q.x * z, z + t * 0.35) * mix(2.0, 7.0, k.y);
    let w = vec2<f32>(z, z * z * 4.0) * mix(2.0, 7.0, k.y) * 0.0028;
    let d = abs(fract(g - 0.5) - 0.5);
    let l = smoothstep(w * 1.6 + 0.008, w * 0.2, d);
    let v = max(l.x, l.y) * exp(-z * 0.32) * 1.2 + sky * k.z * 1.4;
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}
fn snow(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = 0.0;
    for (var i = 0; i < 5; i++) {
        let d = f32(i);
        let s = 4.0 + 2.6 * d;
        let wind = 0.25 * sin(t * 0.21 + d * 1.7) + (k.z - 0.5) * t * 0.22;
        let p = vec2<f32>(q.x + wind / (1.0 + 0.3 * d) + d * 3.1, q.y - t * (0.13 - 0.016 * d)) * s;
        v += specks(p, mix(0.08, 0.95, k.x), mix(0.05, 0.36, k.y) / (1.0 + 0.14 * d), 0.75, 20.0 + d * 11.0 + seed * 97.0, 0.35) * (1.0 - 0.13 * d);
    }
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}
fn bokeh(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = 0.0;
    for (var i = 0; i < 4; i++) {
        let d = f32(i);
        let p = vec2<f32>(q.x + 0.07 * sin(t * 0.13 + d * 2.0) + d * 1.37, q.y + t * (0.014 + 0.008 * d) + d * 0.71) * mix(4.6, 1.7, k.y) * (1.0 + 0.35 * d);
        v += specks(p, mix(0.12, 0.85, k.x), 0.46, mix(0.08, 0.95, k.z), 220.0 + d * 13.0 + seed * 97.0, 0.75) * 0.80;
    }
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}
fn embers(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = 0.0;
    for (var i = 0; i < 4; i++) {
        let d = f32(i);
        let sway = 0.05 * sin(q.y * 6.0 + t * 0.9 + d * 2.0) + 0.03 * sin(q.y * 13.0 - t * 1.3);
        let p = vec2<f32>(q.x + sway + d * 2.3, q.y + t * mix(0.05, 0.28, k.z) * (1.0 - 0.16 * d)) * (6.0 + 3.6 * d);
        v += specks(p, mix(0.06, 0.8, k.x), mix(0.05, 0.24, k.y), 0.9, 410.0 + d * 17.0 + seed * 97.0, 0.8) * (2.0 - 0.25 * d);
    }
    v *= smoothstep(-0.75, 0.45, q.y);
    let warm = 0.42 * exp(-(0.56 - q.y) * 5.5) * (0.65 + 0.5 * vnoise(vec2<f32>(q.x * 2.4, t * 0.4)));
    return vec2<f32>(v * 1.3 + warm, clamp(v + warm, 0.0, 1.0));
}
fn stars(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = 0.0;
    let r = rot(q, t * 0.004);
    for (var i = 0; i < 4; i++) {
        let d = f32(i);
        v += specks(r * (9.0 + 8.0 * d) + 40.0 * d, mix(0.06, 0.7, k.x), mix(0.07, 0.22, k.y), 1.0, 610.0 + d * 19.0 + seed * 97.0, k.z) * (2.3 - 0.35 * d);
    }
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}
fn streaks(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = 0.0;
    for (var i = 0; i < 3; i++) {
        let d = f32(i);
        let x = (q.x + 0.31 * d) * mix(14.0, 52.0, k.x) * (1.0 + 0.4 * d);
        let c = vec2<f32>(floor(x), d + seed * 31.0);
        let y = fract(q.y * 0.55 + t * (0.05 + 0.10 * hash(c, 71.0)) + hash(c, 72.0));
        let thin = smoothstep(0.5, 0.18, abs(fract(x) - 0.5) / mix(0.35, 1.0, k.z));
        v += thin * exp(-y * mix(13.0, 3.0, k.y)) * smoothstep(0.0, 0.012, y) * step(0.35, hash(c, 73.0)) * (1.0 - 0.25 * d);
    }
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}
fn box(p: vec2<f32>, b: vec2<f32>) -> f32 {
    let d = abs(p) - b;
    return length(max(d, vec2<f32>(0.0))) + min(max(d.x, d.y), 0.0);
}
fn cross_at(p: vec2<f32>, h: f32) -> f32 {
    return min(box(p, vec2<f32>(0.055 * h, 0.5 * h)), box(p + vec2<f32>(0.0, 0.17 * h), vec2<f32>(0.31 * h, 0.055 * h)));
}
fn cross_light(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let h = mix(0.25, 1.05, k.x);
    let d = cross_at(q, h);
    let o = q + vec2<f32>(0.0, 0.17 * h);
    let a = atan2(o.y, o.x);
    let r = length(o);
    let spokes = pow(vnoise(vec2<f32>(a * 7.0 + 30.0, t * 0.22)), 2.0) * exp(-r * 1.9);
    let v = smoothstep(0.003, -0.003, d) + exp(-max(d, 0.0) * mix(38.0, 6.0, k.y)) * 0.6 + spokes * k.z * 1.7;
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}
fn calvary(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let top = 0.32 - mix(0.05, 0.24, k.x) * exp(-q.x * q.x * 4.2) - 0.018 * vnoise(vec2<f32>(q.x * 6.0, 2.0));
    let h = mix(0.16, 0.42, k.y);
    let peak = 0.32 - mix(0.05, 0.24, k.x);
    var d = cross_at(q - vec2<f32>(0.0, peak - 0.47 * h), h);
    d = min(d, cross_at(q - vec2<f32>(-0.30, peak + 0.035 - 0.36 * h), h * 0.76));
    d = min(d, cross_at(q - vec2<f32>(0.30, peak + 0.035 - 0.36 * h), h * 0.76));
    let dark = max(smoothstep(0.002, -0.002, d), smoothstep(-0.0015, 0.0015, q.y - top));
    let o = q - vec2<f32>(0.0, peak - 0.1);
    let r = length(o * vec2<f32>(0.75, 1.15));
    let a = atan2(o.x, -o.y);
    let sun = exp(-r * r * 9.0) * 0.95 + exp(-r * 2.4) * 0.55;
    let spokes = vnoise(vec2<f32>(a * 6.0 + 20.0, t * 0.13)) * exp(-r * 1.5) * k.z;
    return vec2<f32>((sun + spokes * 0.75) * (1.0 - dark), 1.0);
}
fn candles(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    var v = 0.0;
    var cover = 0.0;
    let n = mix(3.0, 13.0, k.x);
    let c0 = floor(q.x * n);
    for (var i = -1; i <= 1; i++) {
        let c = vec2<f32>(c0 + f32(i), 0.0);
        let x = q.x - (c.x + 0.5 + 0.34 * (hash(c, 81.0) - 0.5)) / n;
        let tip = 0.5 - mix(0.06, 0.34, k.y) * (0.55 + 0.45 * hash(c, 82.0));
        let s = 0.34 / n * (0.85 + 0.3 * hash(c, 84.0));
        let lean = 0.10 * s * (vnoise(vec2<f32>(t * 1.7, c.x * 3.1)) - 0.5);
        let f = 0.86 + 0.28 * vnoise(vec2<f32>(t * 2.3 + 9.0, c.x * 5.7));
        let up = (tip - 0.12 * s - q.y) / (s * 1.25 * f);
        let wide = 0.26 * s * sqrt(clamp(up, 0.0, 1.0)) * (1.0 - clamp(up, 0.0, 1.0)) * 2.6;
        let d = abs(x - lean * up * 6.0) - wide;
        let flame = smoothstep(0.05 * s, -0.09 * s, d) * step(0.0, up) * step(up, 1.0);
        let halo = vec2<f32>(x, q.y - tip + 0.55 * s) / s;
        let body = smoothstep(0.002, -0.001, abs(x) - 0.17 * s) * smoothstep(-0.001, 0.002, q.y - tip);
        v += flame * 1.15 + mix(0.12, 0.5, k.z) * f * exp(-length(halo) * 1.15) + body * 0.30 * exp(-(q.y - tip) * 7.0);
        cover = max(cover, max(flame, body));
    }
    return vec2<f32>(v, clamp(v + cover, 0.0, 1.0));
}
fn contour(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(0.7, 3.0, k.x);
    let n = vnoise(p + vec2<f32>(t * 0.05, 3.0)) * 0.7 + vnoise(p * 2.1 - vec2<f32>(0.0, t * 0.06)) * 0.3;
    let x = n * mix(6.0, 30.0, k.y) - t * 0.10;
    let d = abs(fract(x) - 0.5) * 2.0;
    let wide = mix(0.08, 0.6, k.z);
    let line = smoothstep(1.0 - wide, 1.0 - wide * 0.35, d);
    let v = line * (0.35 + 0.65 * hash(vec2<f32>(floor(x + 0.5), 5.0), 6.0)) + 0.10 * n;
    return vec2<f32>(v, line);
}
fn hexes(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(3.0, 15.0, k.x);
    let s = vec2<f32>(1.0, 1.7320508);
    let ca = floor(p / s) + 0.5;
    let cb = floor((p - s * 0.5) / s) + 0.5;
    let a = p - ca * s;
    let b = p - (cb + 0.5) * s;
    let first = dot(a, a) < dot(b, b);
    let l = abs(select(b, a, first));
    let id = select(cb + 0.5, ca, first) * 2.0;
    let edge = 0.5 - max(l.x, dot(l, vec2<f32>(0.5, 0.8660254)));
    let wave = 0.5 + 0.5 * sin(t * (0.3 + 0.5 * hash(id, 31.0)) + TAU * hash(id, 32.0));
    let lit = mix(hash(id, 33.0), wave, k.z);
    let gap = mix(0.01, 0.16, k.y);
    let v = smoothstep(gap, gap + 0.03, edge) * lit * lit * (0.75 + 0.7 * smoothstep(0.35, gap, edge));
    return vec2<f32>(v, clamp(v * 1.4, 0.0, 1.0));
}
fn strands(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    var v = 0.0;
    for (var i = 0; i < 7; i++) {
        let j = f32(i);
        let a = 0.55 + 0.45 * sin(q.x * 1.1 + t * 0.13 + j * 0.8);
        let y = mix(0.05, 0.30, k.x) * a * sin(q.x * mix(1.2, 5.0, k.y) * (1.0 + 0.09 * j) + t * (0.32 + 0.045 * j) + j * 0.62);
        let d = abs(q.y - y);
        v += (smoothstep(0.0035, 0.0008, d) * 0.7 + 0.42 * exp(-d * mix(90.0, 16.0, k.z))) * (0.35 + 0.65 * a) * 0.72;
    }
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}
fn pulse(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let r = length(q);
    let line = 1.0 - abs(2.0 * fract(r * mix(2.5, 13.0, k.x) - t * 0.22) - 1.0);
    let v = pow(line, mix(24.0, 1.8, k.y)) * exp(-r * mix(4.2, 0.7, k.z)) * 1.25;
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}
fn galaxy(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    let p = q * vec2<f32>(1.0, 1.55) / mix(0.35, 1.2, k.x);
    let r = length(p) + 0.0001;
    let a = atan2(p.y, p.x) - t * 0.05;
    let arm = 0.5 + 0.5 * cos(2.0 * (a + log(r) * mix(1.5, 6.0, k.y)));
    let turn = rot(p, -t * 0.05 + log(r) * mix(1.5, 6.0, k.y) * 0.25);
    let cloud = fbm(turn * 5.0 + 3.0);
    let dust = pow(arm, 2.2) * exp(-r * 2.6) * (0.35 + 1.1 * cloud);
    let core = exp(-r * r * 26.0) + 0.35 * exp(-r * 6.5);
    let sky = specks(q * 15.0 + 9.0, 0.35 * k.z, 0.10, 1.0, 830.0 + seed * 97.0, 0.6) + specks(turn * 26.0, 0.8 * k.z, 0.16, 1.0, 850.0, 0.5) * (0.2 + arm) * exp(-r * 1.5);
    let v = dust * 1.25 + core + sky;
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}

// A random point in each cell: xy from that point, z a random tone, w 1 when the cell holds one.
fn scatter(p: vec2<f32>, density: f32, reach: f32, k: f32) -> vec4<f32> {
    let c = floor(p);
    let o = (vec2<f32>(hash(c, k + 2.0), hash(c, k + 3.0)) - 0.5) * reach;
    return vec4<f32>(p - c - 0.5 - o, hash(c, k + 6.0), step(hash(c, k), density));
}
// Nearest moving cell point: distance and the cell's number.
fn worley(p: vec2<f32>, t: f32) -> vec3<f32> {
    let b = floor(p);
    var best = vec3<f32>(9.0, 0.0, 0.0);
    for (var y = -1; y <= 1; y++) {
        for (var x = -1; x <= 1; x++) {
            let c = b + vec2<f32>(f32(x), f32(y));
            let o = c + 0.5 + 0.36 * sin(t + TAU * vec2<f32>(hash(c, 11.0), hash(c, 12.0))) - p;
            let d = dot(o, o);
            if d < best.x { best = vec3<f32>(d, c); }
        }
    }
    return vec3<f32>(sqrt(best.x), best.yz);
}
fn seg(p: vec2<f32>, a: vec2<f32>, b: vec2<f32>) -> f32 {
    let d = b - a;
    return length(p - a - d * clamp(dot(p - a, d) / max(dot(d, d), 0.0001), 0.0, 1.0));
}
fn both(v: f32) -> vec2<f32> { return vec2<f32>(v, clamp(v, 0.0, 1.0)); }

fn flare(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let n = 0.6 * vnoise(vec2<f32>(q.x * mix(4.0, 24.0, k.x), t * 0.45)) + 0.4 * vnoise(vec2<f32>(q.x * mix(11.0, 66.0, k.x) + 9.0, t * 0.8));
    let y = 0.5 - q.y;
    let h = mix(0.12, 0.85, k.y) * (0.25 + 1.1 * n * n * 1.5);
    return both(exp(-(y * y) / (h * h) * 2.4) * (0.20 + 0.80 * n) + 0.55 * k.z * exp(-y * 9.0));
}
fn spots(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    var v = 0.0;
    for (var i = 0; i < 6; i++) {
        let j = f32(i);
        let o = rot(q - vec2<f32>((j - 2.5) * 0.33, -0.58), sin(t * (0.21 + 0.04 * j) + j * 2.1) * mix(0.1, 0.95, k.y));
        let w = mix(0.02, 0.14, k.x) * (0.2 + max(o.y, 0.0));
        v += smoothstep(w, w * mix(0.85, 0.05, k.z), abs(o.x)) * step(0.0, o.y) * exp(-o.y * 1.15) * 0.95;
    }
    return both(v);
}
fn haze(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(0.8, 3.4, k.x);
    let n = 0.6 * fbm(p + vec2<f32>(t * mix(0.0, 0.10, k.y), 0.0)) + 0.4 * fbm(p * 1.7 - vec2<f32>(t * mix(0.0, 0.08, k.y), 6.0));
    return both(smoothstep(0.62 - 0.4 * k.z, 0.92 - 0.12 * k.z, n) * 0.95);
}
fn tubes(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let x = q.x * mix(5.0, 34.0, k.x);
    let c = vec2<f32>(floor(x), 1.0);
    let d = abs(fract(x) - 0.5);
    let on = 0.12 + 0.95 * pow(0.5 + 0.5 * sin(t * (0.25 + 0.5 * hash(c, 21.0)) + TAU * hash(c, 22.0)), 2.0);
    let w = mix(0.03, 0.22, k.y);
    return both((smoothstep(w, w * 0.4, d) * (0.75 + 0.25 * sin(q.y * 2.0 + TAU * hash(c, 23.0))) + 0.5 * k.z * exp(-d * 6.5)) * on);
}
fn sweep(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let x = rot(q, (k.x - 0.5) * 2.0).x;
    let c = (fract(t * 0.045 + 0.35) - 0.5) * 2.0;
    let w = mix(0.05, 0.55, k.y);
    let o = (fract((x - c) / 2.0 + 0.5) - 0.5) * 2.0;
    let d = abs(o) / w;
    return both(mix(smoothstep(1.0, 0.86, d), exp(-d * d * 1.6), k.z) + 0.25 * exp(-abs(o + w * 1.7) * 14.0));
}
fn lens(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    var v = 0.0;
    for (var i = 0; i < 7; i++) {
        let c = vec2<f32>(f32(i), 7.0);
        if f32(i) > mix(1.0, 7.0, k.x) { break; }
        let y = (hash(c, 1.0) - 0.5) * 0.86;
        let x = (fract(hash(c, 2.0) + t * 0.016 * (0.5 + hash(c, 3.0))) - 0.5) * 2.6;
        let o = q - vec2<f32>(x, y);
        v += (exp(-abs(o.y) * mix(520.0, 160.0, k.z)) * exp(-abs(o.x) * mix(7.0, 1.2, k.y)) * 1.5 + 1.6 * exp(-length(o) * 42.0) + 0.35 * exp(-length(o) * 9.0)) * (0.65 + 0.35 * sin(t * 0.6 + f32(i) * 2.0));
    }
    return both(v * 1.1);
}
fn fabric(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(1.0, 4.4, k.x) + vec2<f32>(t * 0.03, 0.0);
    let w = vec2<f32>(fbm(p * 1.3 + t * 0.05), fbm(p * 1.3 + vec2<f32>(4.0, 9.0 - t * 0.04)));
    let n = fbm(p + w * mix(0.8, 3.4, k.y));
    let ridge = 1.0 - abs(2.0 * fract(n * 3.0) - 1.0);
    return vec2<f32>(0.32 * n + mix(0.2, 0.9, k.z) * pow(ridge, 5.0) * n + 0.12, 1.0);
}
fn blots(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(1.0, 4.2, k.x);
    let w = vec2<f32>(fbm(p + t * 0.05), fbm(p + vec2<f32>(3.1, 8.4 - t * 0.045)));
    let n = fbm(p + w * 2.4 + vec2<f32>(0.0, t * 0.03));
    let e = mix(0.008, 0.14, k.z);
    let edge = mix(0.68, 0.38, k.y);
    return both(smoothstep(edge - e, edge + e, n) * (0.18 + 0.85 * smoothstep(edge, edge + 0.34, n)) + 0.30 * smoothstep(e * 1.6 + 0.012, 0.0, abs(n - edge)));
}
fn flames(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let s = mix(2.0, 7.0, k.x);
    let y = 0.5 - q.y;
    let p = vec2<f32>(q.x * s, q.y * s * 0.62 + t * 0.75);
    let n = fbm(p + vec2<f32>(0.7 * vnoise(p * 1.3 + vec2<f32>(0.0, t * 0.4)), 0.0));
    let lick = n - y * mix(1.5, 0.5, k.y) + 0.12;
    return both(smoothstep(0.0, mix(0.12, 0.6, k.z), lick) * (0.16 + 0.95 * smoothstep(0.0, 1.0, lick * 1.05) * (0.7 + 0.5 * n)));
}
fn molten(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    var f = 0.0;
    for (var i = 0; i < 9; i++) {
        let j = f32(i);
        if j > mix(2.0, 9.0, k.x) { break; }
        let c = vec2<f32>(0.78 * sin(t * (0.13 + 0.017 * j) + j * 2.4), 0.40 * cos(t * (0.16 + 0.013 * j) + j * 1.7));
        let r = mix(0.05, 0.17, k.y) * (0.6 + 0.8 * hash(vec2<f32>(j, 4.0), 5.0));
        f += r * r / (dot(q - c, q - c) + 0.0004);
    }
    let body = smoothstep(0.94, 1.02, f);
    return vec2<f32>(body * (0.34 + 0.62 * smoothstep(1.0, 7.0, f)) + mix(0.0, 0.7, k.z) * smoothstep(0.15, 1.0, f) * (1.0 - body), clamp(body + f * 0.3 * k.z, 0.0, 1.0));
}
fn lava(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(1.4, 5.0, k.x);
    let n = vnoise(p + 1.2 * vec2<f32>(vnoise(p * 0.7 + t * 0.1), vnoise(p * 0.7 + 8.0 - t * 0.08)) + vec2<f32>(0.0, t * 0.07));
    let w = mix(0.03, 0.17, k.y);
    let d = abs(n - 0.5);
    return both(smoothstep(w + 0.015, w - 0.01, d) * (0.30 + 0.62 * pow(1.0 - clamp(d / w, 0.0, 1.0), 1.4)) + k.z * 0.7 * exp(-max(d - w, 0.0) * 20.0));
}
fn cells(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let w = worley(q * mix(3.0, 13.0, k.x), t * 0.3);
    let r = mix(0.18, 0.62, k.y);
    let glow = smoothstep(r, r * mix(0.8, 0.0, k.z), w.x);
    return both(glow * (0.4 + 0.75 * hash(w.yz, 41.0)));
}
fn waves_h(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let bend_y = mix(0.0, 0.16, k.y) * (sin(q.x * 3.1 + t * 0.3 + q.y * 4.0) + 0.6 * sin(q.x * 6.3 - t * 0.22 + q.y * 9.0));
    let y = (q.y + bend_y) * mix(9.0, 52.0, k.x);
    let d = abs(fract(y) - 0.5) * 2.0;
    let lit = 0.3 + 0.8 * vnoise(vec2<f32>(q.x * 2.0 + floor(y) * 0.7, t * 0.18 + floor(y) * 0.21));
    let w = mix(0.12, 0.8, k.z);
    return both(smoothstep(1.0 - w, 1.0 - 0.4 * w, d) * lit);
}
// Hills one behind the other, lighter with distance. Sharp makes them mountains.
fn hills(q: vec2<f32>, t: f32, k: vec3<f32>, sharp: f32) -> vec2<f32> {
    var v = 0.0;
    for (var i = 0; i < 5; i++) {
        let j = f32(i);
        let x = q.x * (1.3 + 0.35 * j) + j * 5.7 + t * (0.012 + 0.012 * j);
        let soft = vnoise(vec2<f32>(x, j)) * 0.7 + 0.3 * vnoise(vec2<f32>(x * 2.3, j + 4.0));
        let peak = (1.0 - abs(2.0 * vnoise(vec2<f32>(x * 1.1, j + 9.0)) - 1.0)) * 0.7 + 0.24 * (1.0 - abs(2.0 * vnoise(vec2<f32>(x * 3.4, j + 2.0)) - 1.0)) + 0.06 * vnoise(vec2<f32>(x * 15.0, j));
        let top = mix(-0.18, 0.16, 1.0 - k.x) + 0.115 * j - mix(0.10, 0.44, k.y) * (mix(soft, peak, sharp) - 0.42);
        let d = q.y - top;
        let face = (0.95 - 0.19 * j) * mix(0.62, 0.74, sharp) * exp(-max(d, 0.0) * mix(4.5, 6.5, sharp)) * mix(1.0, 0.72 + 0.6 * peak, sharp) + 0.35 * k.z * exp(-abs(d) * 90.0);
        v = mix(v, face, smoothstep(-0.0015, 0.0015, d));
    }
    let sky = 0.5 * k.z * exp(-abs(q.y + 0.1) * 5.0) * exp(-q.x * q.x * 0.9);
    let top0 = smoothstep(0.0, 0.02, v);
    return vec2<f32>(mix(sky, v, top0), 1.0);
}
fn rainbows(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let w = mix(0.28, 0.95, k.x);
    let x = (fract(q.x / w + 0.5) - 0.5) * w;
    let spring = 0.06;
    let m = select(abs(x), length(vec2<f32>(x, q.y - spring)), q.y < spring) / (0.5 * w);
    let b = m * mix(3.0, 10.0, k.y);
    let line = smoothstep(0.10, 0.18, abs(fract(b) - 0.5) - 0.02) * step(m, 0.985);
    let run = 0.5 + 0.5 * sin(floor(b) * 0.9 - t * 0.7);
    return both((1.0 - line) * step(m, 0.985) * mix(0.75, 0.2 + run, k.z));
}
fn grid(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(4.0, 26.0, k.x) + vec2<f32>(t * 0.05, t * 0.03);
    let d = 0.5 - abs(fract(p) - 0.5);
    let w = mix(0.015, 0.16, k.y);
    let l = max(smoothstep(w + 0.02, w, d.x), smoothstep(w + 0.02, w, d.y));
    let lit = mix(0.8, 0.12 + 1.2 * vnoise(floor(p) * 0.23 + t * 0.16), k.z);
    return both(l * lit);
}
fn chevrons(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let x = (abs(q.x) * mix(0.3, 1.9, k.y) + q.y) * mix(4.0, 26.0, k.x) - t * 0.22;
    let w = mix(0.12, 0.8, k.z);
    let d = abs(fract(x) - 0.5) * 2.0;
    return both(smoothstep(1.0 - w - 0.05, 1.0 - w + 0.05, d) * (0.45 + 0.6 * hash(vec2<f32>(floor(x + 0.5), 1.0), 3.0)));
}
fn tiles(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(5.0, 30.0, k.x);
    let c = floor(p);
    let d = abs(fract(p) - 0.5);
    let g = mix(0.01, 0.18, k.y);
    let wave = pow(0.5 + 0.5 * sin(t * (0.3 + 0.8 * hash(c, 51.0)) + TAU * hash(c, 52.0)), 2.0);
    let lit = vnoise(c * 0.17 + t * 0.08) * mix(0.9, 1.7 * wave, k.z);
    return both(smoothstep(0.5 - g, 0.47 - g, max(d.x, d.y)) * lit);
}
fn facets(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(2.5, 13.0, k.x);
    let s = vec2<f32>(p.x - p.y * 0.57735, p.y * 1.1547);
    let c = floor(s);
    let f = s - c;
    let up = step(1.0, f.x + f.y);
    let id = c * 2.0 + vec2<f32>(up, 0.0);
    let e = min(min(mix(f.x, 1.0 - f.x, up), mix(f.y, 1.0 - f.y, up)), abs(1.0 - f.x - f.y));
    let lit = mix(hash(id, 61.0), 0.5 + 0.5 * sin(t * (0.2 + 0.5 * hash(id, 62.0)) + TAU * hash(id, 63.0)), 0.25 + 0.7 * k.z);
    return vec2<f32>((0.10 + 0.85 * lit * lit) * mix(1.0, smoothstep(0.0, 0.06, e), k.y), 1.0);
}
fn bars(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let x = q.x * mix(9.0, 56.0, k.x);
    let c = floor(x);
    let h = mix(0.15, 0.95, k.y) * (0.12 + 0.55 * vnoise(vec2<f32>(c * 0.21, t * 0.25)) + 0.33 * vnoise(vec2<f32>(c * 0.83 + 7.0, t * 0.55)));
    let y = 0.5 - q.y;
    let w = mix(0.16, 0.48, k.z);
    let on = smoothstep(w, w - 0.05, abs(fract(x) - 0.5)) * smoothstep(0.002, -0.002, y - h);
    return both(on * (0.25 + 0.85 * smoothstep(0.0, 1.0, y / max(h, 0.001))));
}
fn stripes(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let x = rot(q, (k.y - 0.5) * 3.14159).x * mix(3.0, 26.0, k.x) - t * 0.14;
    let w = mix(0.1, 0.9, k.z);
    let d = abs(fract(x) - 0.5) * 2.0;
    return both(smoothstep(1.0 - w - 0.05, 1.0 - w + 0.05, d) * (0.5 + 0.5 * hash(vec2<f32>(floor(x + 0.5), 2.0), 3.0)));
}
fn halftone(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let n = mix(14.0, 60.0, k.x);
    let p = rot(q, 0.4) * n;
    let c = rot(floor(p) + 0.5, -0.4) / n;
    let s = fbm(c * mix(1.0, 4.0, k.y) + vec2<f32>(t * 0.06, -t * 0.05));
    let r = 0.62 * smoothstep(0.62 - 0.4 * k.z, 0.85, s);
    return both(smoothstep(r + 0.05, r - 0.05, length(fract(p) - 0.5)) * step(0.05, r) * (0.10 + 0.95 * s));
}
fn sunburst(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let n = floor(mix(6.0, 32.0, k.x));
    let r = length(q);
    let a = atan2(q.y, q.x) / TAU * n + t * 0.05;
    let d = abs(fract(a) - 0.5) * 2.0;
    let e = 0.03 + 0.004 * n / max(r * 6.0, 0.05);
    let w = mix(0.15, 0.85, k.y);
    return both(smoothstep(1.0 - w - e, 1.0 - w + e, d) * mix(1.0, exp(-r * 2.4) * 1.5, k.z));
}
fn weave(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(10.0, 46.0, k.x);
    let c = floor(p);
    let f = abs(fract(p) - 0.5);
    let over = step(0.5, fract((c.x + c.y) * 0.5));
    let d = mix(f.x, f.y, over);
    let thread = smoothstep(0.46, 0.20, d) * mix(1.0, smoothstep(0.5, 0.2, mix(f.y, f.x, over)), 0.6 * k.y);
    return both(thread * (0.2 + mix(0.5, 1.2 * fbm(q * 2.4 + t * 0.06), k.z)));
}
fn wheel(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let r = length(q) / mix(0.28, 0.75, k.x);
    let n = floor(mix(8.0, 28.0, k.y));
    let a = atan2(q.y, q.x) + t * 0.05;
    let w = TAU / n;
    let across = abs(fract(a / w) - 0.5) * w * r;
    let spoke = smoothstep(0.016, 0.006, across) * step(0.26, r) * step(r, 0.92);
    let rims = smoothstep(0.022, 0.010, abs(r - 0.94)) + smoothstep(0.016, 0.006, abs(r - 0.25)) + smoothstep(0.012, 0.004, abs(r - 0.70));
    let hub = smoothstep(0.24, 0.0, r) * 0.65;
    return both(max(spoke, rims) + hub + k.z * 0.5 * exp(-abs(r - 0.94) * 9.0));
}
fn spiral(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let r = length(q) + 0.0005;
    let n = floor(mix(1.0, 7.0, k.x));
    let x = atan2(q.y, q.x) / TAU * n + log(r) * mix(0.5, 3.0, k.y) - t * 0.10;
    let w = mix(0.12, 0.85, k.z);
    let d = abs(fract(x) - 0.5) * 2.0;
    let e = min(0.03 + 0.003 / r, 0.4);
    return both(smoothstep(1.0 - w - e, 1.0 - w + e, d) * smoothstep(0.0, 0.05, r) * (0.42 + 0.5 * exp(-r * 2.2)));
}
fn blinds(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let y = q.y * mix(4.0, 26.0, k.x) + 0.35 * k.y * sin(t * 0.3 + q.x * 1.2);
    let f = fract(y);
    let lit = 0.35 + 0.75 * vnoise(vec2<f32>(floor(y) * 0.37, t * 0.17 + q.x * 0.6));
    return both(pow(1.0 - f, mix(4.0, 0.8, k.z)) * smoothstep(0.0, 0.05, f) * lit);
}
fn squares(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    var v = 0.0;
    for (var i = 0; i < 9; i++) {
        let j = f32(i);
        if j > mix(2.0, 9.0, k.x) { break; }
        let p = rot(q, t * 0.07 * (1.0 + 0.10 * j) + j * mix(0.05, 0.55, k.y));
        let s = 0.50 * pow(0.76, j);
        let d = abs(max(abs(p.x), abs(p.y)) - s);
        v += smoothstep(0.0042, 0.0016, d) * 0.85 + 0.42 * k.z * exp(-d * 48.0);
    }
    return both(v);
}
fn mandala(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    var v = 0.0;
    let n = floor(mix(5.0, 16.0, k.x));
    let r = length(q);
    let a = atan2(q.y, q.x);
    for (var i = 0; i < 6; i++) {
        let j = f32(i);
        if j > mix(1.0, 6.0, k.y) { break; }
        let turn = a + t * 0.05 * select(-1.0, 1.0, i % 2 == 0) + j * 0.5 * TAU / n;
        let edge = (0.085 + 0.075 * j) * (0.80 + 0.32 * abs(cos(0.5 * n * turn)));
        let d = abs(r - edge);
        v += smoothstep(0.0040, 0.0014, d) * 0.9 + 0.35 * k.z * exp(-d * 60.0);
    }
    return both(v);
}
fn dust(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = 0.0;
    for (var i = 0; i < 4; i++) {
        let d = f32(i);
        let p = q + vec2<f32>(0.07 * sin(t * 0.11 + d * 2.0 + q.y * 2.0) + t * mix(0.0, 0.03, k.z), 0.06 * cos(t * 0.09 + d) + 0.004 * t * d);
        v += specks(p * (9.0 + 6.0 * d) + 13.0 * d, mix(0.1, 0.9, k.x), mix(0.10, 0.36, k.y), 1.0, 700.0 + d * 9.0 + seed * 97.0, 0.75) * 2.4;
    }
    return both(v);
}
fn bubbles(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = 0.0;
    for (var i = 0; i < 4; i++) {
        let d = f32(i);
        let p = vec2<f32>(q.x + 0.03 * sin(q.y * 7.0 + t * 0.7 + d) + d * 1.3, q.y + t * (0.035 + 0.014 * d)) * (2.6 + 1.5 * d) * mix(1.7, 0.7, k.y);
        let s = scatter(p, mix(0.1, 0.9, k.x), 0.30, 900.0 + d * 13.0 + seed * 97.0);
        let r = 0.14 + 0.18 * s.z;
        let l = length(s.xy);
        let shell = smoothstep(r, r - 0.015, l) * (0.10 + 0.9 * pow(l / r, mix(9.0, 3.0, k.z)));
        v += s.w * (shell * 0.75 + 0.9 * smoothstep(0.07, 0.0, length(s.xy + r * vec2<f32>(0.42, 0.42)))) * (0.9 - 0.12 * d);
    }
    return both(v);
}
fn confetti(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = 0.0;
    for (var i = 0; i < 4; i++) {
        let d = f32(i);
        let p = vec2<f32>(q.x + 0.05 * sin(q.y * 4.0 + t * 0.6 + d) + d * 0.77, q.y - t * mix(0.03, 0.22, k.z) * (1.0 - 0.13 * d)) * (4.6 + 2.0 * d);
        let s = scatter(p, mix(0.1, 0.95, k.x), 0.35, 1000.0 + d * 13.0 + seed * 97.0);
        let turn = t * (0.7 + 1.3 * s.z) + TAU * s.z * 7.0;
        let o = abs(rot(s.xy, turn)) - mix(0.05, 0.20, k.y) * vec2<f32>(1.0, 0.22 + 0.36 * abs(cos(turn * 1.3)));
        v += s.w * smoothstep(0.02, -0.01, max(o.x, o.y)) * (0.35 + 0.75 * abs(sin(turn * 1.3 + 0.6)));
    }
    return both(v);
}
fn glitter(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = 0.0;
    for (var i = 0; i < 3; i++) {
        let d = f32(i);
        let p = (q + vec2<f32>(0.0, t * 0.006 * d)) * (24.0 + 13.0 * d) + 3.0 * d;
        let s = scatter(p, mix(0.15, 1.0, k.x), 0.5, 1100.0 + d * 13.0 + seed * 97.0);
        let c = floor(p);
        let flash = pow(0.5 + 0.5 * sin(t * mix(0.4, 2.6, k.z) * (0.5 + hash(c, 5.0)) + TAU * hash(c, 8.0)), 9.0);
        let l = length(s.xy);
        let star = exp(-abs(s.x) * 34.0) * exp(-abs(s.y) * 7.0) + exp(-abs(s.y) * 34.0) * exp(-abs(s.x) * 7.0);
        v += s.w * (smoothstep(mix(0.10, 0.34, k.y), 0.0, l) * 1.2 + star * 1.0) * (0.16 + 2.4 * flash) * smoothstep(0.5, 0.3, max(abs(s.x), abs(s.y)));
    }
    return both(v);
}
fn fireflies(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = 0.0;
    for (var i = 0; i < 26; i++) {
        let c = vec2<f32>(f32(i), 3.0 + seed * 9.0);
        if f32(i) > mix(4.0, 26.0, k.x) { break; }
        let h = vec4<f32>(hash(c, 1.0), hash(c, 2.0), hash(c, 3.0), hash(c, 4.0));
        let at = vec2<f32>((h.x - 0.5) * 1.8 + 0.13 * sin(t * (0.2 + 0.2 * h.z) + TAU * h.w), (h.y - 0.5) * 0.95 + 0.09 * cos(t * (0.17 + 0.25 * h.w) + TAU * h.z));
        let d = length(q - at) / mix(0.4, 1.6, k.y);
        v += (0.00016 / (d * d + 0.00012) + 0.25 * exp(-d * 26.0)) * pow(0.5 + 0.5 * sin(t * mix(0.3, 1.8, k.z) * (0.5 + h.z) + TAU * h.x), 2.0);
    }
    return both(v);
}
fn warp(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = 0.0;
    let r = length(q) + 0.001;
    let a = atan2(q.y, q.x) / TAU + 0.5;
    for (var i = 0; i < 4; i++) {
        let d = f32(i);
        let n = floor(mix(24.0, 110.0, k.x)) + 7.0 * d;
        let c = vec2<f32>(floor(a * n), d + seed * 31.0);
        let life = fract(hash(c, 1.0) + t * mix(0.03, 0.22, k.z) * (0.6 + 0.8 * hash(c, 2.0)));
        let head = 0.02 + 1.15 * life * life;
        let tail = head * mix(0.06, 0.55, k.y);
        let along = smoothstep(head - tail, head, r) * step(r, head);
        let side = abs(fract(a * n) - 0.5) * r * TAU / n;
        v += along * smoothstep(0.0011 + 0.0030 * r, 0.0002, side) * (0.3 + life) * step(0.3, hash(c, 3.0));
    }
    return both(v * 1.2);
}
fn milkyway(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    let p = rot(q, 0.62 + t * 0.003);
    let w = mix(0.10, 0.34, k.x);
    let cloud = fbm(vec2<f32>(p.x * 2.4 + t * 0.012, p.y * 5.0));
    let lane = smoothstep(0.02, 0.13, abs(p.y + 0.06 * (vnoise(vec2<f32>(p.x * 3.0, 4.0)) - 0.5)) + 0.10 * (cloud - 0.35));
    let band = exp(-(p.y * p.y) / (w * w)) * (0.18 + 1.0 * cloud * cloud) * mix(1.0, 0.25 + 0.75 * lane, k.y);
    let near = 0.25 + 2.0 * exp(-(p.y * p.y) / (w * w));
    let s = specks(p * 17.0, 0.5 * k.z, 0.14, 1.0, 1210.0 + seed * 97.0, 0.6) * 1.5 + specks(p * 38.0, 0.30 * k.z * near, 0.17, 1.0, 1220.0, 0.6) + specks(p * 70.0, 0.32 * k.z * near, 0.24, 1.0, 1230.0, 0.4) * 0.6;
    return both(band + s);
}
fn node(c: vec2<f32>, t: f32) -> vec2<f32> {
    return c + 0.5 + 0.40 * sin(t * (0.10 + 0.14 * hash(c, 71.0)) + TAU * vec2<f32>(hash(c, 72.0), hash(c, 73.0)));
}
fn constellation(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(2.6, 9.0, k.x) + vec2<f32>(t * 0.02, 0.0);
    let b = floor(p);
    let mid = node(b, t);
    let reach = mix(0.55, 1.45, k.y);
    var v = 0.0;
    for (var y = -1; y <= 1; y++) {
        for (var x = -1; x <= 1; x++) {
            let c = b + vec2<f32>(f32(x), f32(y));
            let at = node(c, t);
            let l = length(at - mid);
            v = max(v, smoothstep(0.018, 0.004, seg(p, mid, at)) * smoothstep(reach, reach * 0.55, l) * 0.6);
            let d = length(p - at);
            v += smoothstep(0.045, 0.015, d) * 0.9 + k.z * 0.6 * exp(-d * 13.0);
        }
    }
    let n = node(b + vec2<f32>(0.0, -1.0), t);
    let e = node(b + vec2<f32>(1.0, 0.0), t);
    let s = node(b + vec2<f32>(0.0, 1.0), t);
    let w = node(b + vec2<f32>(-1.0, 0.0), t);
    v = max(v, smoothstep(0.018, 0.004, seg(p, n, e)) * smoothstep(reach, reach * 0.55, length(n - e)) * 0.6);
    v = max(v, smoothstep(0.018, 0.004, seg(p, e, s)) * smoothstep(reach, reach * 0.55, length(e - s)) * 0.6);
    v = max(v, smoothstep(0.018, 0.004, seg(p, s, w)) * smoothstep(reach, reach * 0.55, length(s - w)) * 0.6);
    v = max(v, smoothstep(0.018, 0.004, seg(p, w, n)) * smoothstep(reach, reach * 0.55, length(w - n)) * 0.6);
    return both(v);
}
fn nebula(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    let p = q * mix(0.9, 3.4, k.x) + vec2<f32>(seed * 9.0, t * 0.012);
    let w = vec2<f32>(fbm(p + t * 0.02), fbm(p + vec2<f32>(5.2, 1.3 - t * 0.018)));
    let n = fbm(p + 2.1 * w);
    let fine = fbm(p * 2.8 + 3.0 * w);
    let gas = smoothstep(mix(0.60, 0.28, k.y), 0.92, n) * (0.45 + 0.95 * fine);
    let s = specks(q * 16.0, 0.4 * k.z, 0.10, 1.0, 1310.0 + seed * 97.0, 0.6) * 1.2 + specks(q * 34.0, 0.4 * k.z, 0.15, 1.0, 1320.0, 0.5);
    return both(gas + s);
}
fn shooting(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = specks(q * 11.0, 0.5, 0.13, 1.0, 1410.0 + seed * 97.0, 0.6) * 1.6 + specks(q * 25.0, 0.5, 0.17, 1.0, 1420.0, 0.5) * 1.2;
    for (var i = 0; i < 8; i++) {
        let j = f32(i);
        if j > mix(1.0, 8.0, k.x) { break; }
        let x = t * mix(0.06, 0.24, k.z) * (0.7 + 0.07 * j) + j * 0.37;
        let c = vec2<f32>(floor(x), j);
        let f = fract(x);
        let dir = vec2<f32>(0.86, 0.51);
        let from_at = vec2<f32>((hash(c, 81.0) - 0.75) * 1.9, (hash(c, 82.0) - 0.75) * 0.9);
        let o = q - from_at - dir * f * 1.5;
        let along = dot(o, -dir);
        let side = abs(o.x * dir.y - o.y * dir.x);
        let tail = mix(0.12, 0.6, k.y);
        v += step(0.0, along) * exp(-along / tail * 3.2) * (smoothstep(0.0045, 0.0004, side) * 1.6 + 0.3 * exp(-side * 120.0)) * smoothstep(0.0, 0.12, f) * smoothstep(1.0, 0.8, f) + 0.0004 / (dot(o, o) + 0.0003) * smoothstep(0.0, 0.12, f) * smoothstep(1.0, 0.8, f);
    }
    return both(v);
}
fn trails(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    let p = q - vec2<f32>(0.0, 0.12);
    let r = length(p) * mix(18.0, 70.0, k.x);
    let a = atan2(p.y, p.x) / TAU + 0.5;
    var v = 0.0;
    for (var i = 0; i < 3; i++) {
        let d = f32(i);
        let c = vec2<f32>(floor(r + 0.33 * d), d + seed * 31.0);
        let x = fract(a + hash(c, 91.0) - t * 0.006);
        let len = mix(0.04, 0.42, k.y) * (0.4 + 0.8 * hash(c, 92.0));
        let line = smoothstep(0.5, 0.5 - mix(0.2, 0.45, k.z), abs(fract(r + 0.33 * d) - 0.5));
        v += line * smoothstep(0.0, len * 0.9, x) * step(x, len) * (0.25 + 0.85 * hash(c, 93.0));
    }
    return both(v * smoothstep(0.3, 1.5, r));
}
fn sea(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let y = q.y - mix(-0.22, 0.24, 1.0 - k.x);
    let sun = exp(-q.x * q.x * 3.2);
    let sky = exp(y * 4.0) * (0.22 + 0.9 * sun) * k.z * 1.5;
    let z = 0.13 / (max(y, 0.0) + 0.012);
    let p = vec2<f32>(q.x * z * 5.0, z * 9.0 + t * 0.55);
    let swell = vnoise(p * vec2<f32>(0.6, 1.0)) * 0.6 + vnoise(p * vec2<f32>(1.7, 2.3) - vec2<f32>(t * 0.4, 0.0)) * 0.4;
    let glint = pow(smoothstep(0.34, 0.80, swell), 2.0) * (0.35 + 1.9 * exp(-q.x * q.x * mix(5.0, 1.6, clamp(y * 2.0, 0.0, 1.0))));
    let water = (0.10 + mix(0.5, 1.4, k.y) * glint) * smoothstep(0.0, 0.02, y) + exp(-abs(y) * 70.0) * sun * 0.7;
    return vec2<f32>(select(sky, water, y > 0.0), 1.0);
}
fn clouds(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = vec2<f32>(q.x * 1.0, q.y * 1.75) * mix(1.1, 3.8, k.x) + vec2<f32>(t * 0.045, 0.0);
    let w = vec2<f32>(vnoise(p * 1.4), vnoise(p * 1.4 + 6.0)) * 0.9;
    let n = fbm(p + w);
    let above = fbm(p + w + vec2<f32>(0.10, -0.24));
    let body = smoothstep(mix(0.62, 0.30, k.y), mix(0.80, 0.62, k.y), n);
    let lit = clamp(0.42 + (n - above) * 2.6, 0.0, 1.0);
    return vec2<f32>(body * mix(0.55, lit * 1.15, 0.4 + 0.6 * k.z), body);
}
fn rain(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = 0.05 * fbm(q * 2.0 + t * 0.05);
    for (var i = 0; i < 4; i++) {
        let d = f32(i);
        let p = vec2<f32>(q.x + q.y * (k.z - 0.5) * 0.9 + 0.21 * d, q.y) * vec2<f32>(26.0 + 13.0 * d, 1.6 + 0.4 * d);
        let c0 = floor(p.x);
        let y = p.y - t * (1.5 - 0.22 * d) + hash(vec2<f32>(c0, d + seed * 31.0), 1.0) * 9.0;
        let c = vec2<f32>(c0, floor(y));
        let f = fract(y);
        let len = mix(0.12, 0.7, k.y);
        v += step(hash(c, 95.0 + d), mix(0.1, 0.85, k.x)) * smoothstep(0.5, 0.25, abs(fract(p.x) - 0.5) * 3.2) * smoothstep(1.0 - len, 1.0, f) * step(f, 0.995) * (0.7 - 0.13 * d);
    }
    return both(v);
}
fn leaves(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = 0.0;
    for (var i = 0; i < 4; i++) {
        let d = f32(i);
        let p = vec2<f32>(q.x + 0.08 * sin(q.y * 3.0 + t * 0.4 + d) + t * 0.02 + d * 0.77, q.y - t * mix(0.02, 0.13, k.z) * (1.0 - 0.13 * d)) * (3.4 + 1.5 * d);
        let s = scatter(p, mix(0.1, 0.9, k.x), 0.30, 1500.0 + d * 13.0 + seed * 97.0);
        let turn = t * (0.25 + 0.5 * s.z) + TAU * s.z * 5.0;
        var o = rot(s.xy, turn);
        o.y /= 0.35 + 0.65 * abs(cos(turn * 0.8));
        let size = mix(0.10, 0.32, k.y);
        let x = clamp(o.x / size, -1.0, 1.0);
        let half_w = 0.36 * size * (1.0 - x * x) * (1.0 - 0.35 * x);
        let leaf = smoothstep(0.014, -0.006, abs(o.y) - half_w) * step(abs(o.x), size);
        v += s.w * leaf * (0.42 + 0.45 * s.z + 0.4 * smoothstep(0.014, 0.0, abs(o.y))) * (1.0 - 0.13 * d);
    }
    return both(v);
}
fn sunrise(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let hor = 0.22;
    let c = q - vec2<f32>(0.0, hor - mix(-0.10, 0.34, k.x));
    let r = length(c);
    let size = mix(0.06, 0.24, k.y);
    let a = atan2(c.x, -c.y);
    let spokes = 0.45 + 0.8 * vnoise(vec2<f32>(a * 5.0 + 20.0, t * 0.10));
    let sky = smoothstep(size + 0.004, size - 0.004, r) * 1.1 + exp(-max(r - size, 0.0) * 4.2) * 0.62 * mix(1.0, spokes, k.z) + 0.12;
    let y = q.y - hor;
    let ripple = vnoise(vec2<f32>(q.x * 9.0, y * 90.0 / (1.0 + y * 6.0) - t * 1.1));
    let sea_v = exp(-abs(q.x) * mix(7.0, 3.2, clamp(y * 3.0, 0.0, 1.0))) * smoothstep(0.35, 0.8, ripple) * exp(-y * 2.2) * 1.05 + 0.05;
    return vec2<f32>(mix(sky, sea_v, smoothstep(-0.001, 0.001, y)), 1.0);
}
fn tomb(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let r0 = mix(0.12, 0.34, k.x);
    let r = length(q);
    let a = atan2(q.y, q.x);
    let door = smoothstep(0.003, -0.003, r - r0);
    let spokes = 0.35 + 1.0 * vnoise(vec2<f32>(a * 6.0 + 20.0, t * 0.16)) * vnoise(vec2<f32>(a * 14.0 + 40.0, 3.0 - t * 0.1));
    let out = exp(-max(r - r0, 0.0) * 2.8) * spokes * mix(0.3, 1.3, k.z);
    let s = q - vec2<f32>(r0 * (0.55 + 1.35 * k.y), r0 * 0.12);
    let d = length(s) - r0 * 1.06;
    let rock = 0.05 + 0.13 * fbm(s * 9.0) + 0.55 * smoothstep(-0.05, 0.0, d) * smoothstep(r0 * 1.2, 0.0, length(q));
    return vec2<f32>(mix(door * 1.15 + out * (1.0 - door), rock, smoothstep(0.003, -0.003, d)), 1.0);
}
fn tongues(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    var v = 0.0;
    let n = floor(mix(3.0, 12.0, k.x));
    for (var i = 0; i < 12; i++) {
        let j = f32(i);
        if j >= n { break; }
        let x = (j + 0.5) / n * 2.0 - 1.0;
        let c = vec2<f32>(x * 0.74, 0.10 + 0.20 * x * x + 0.012 * sin(t * 0.8 + j * 2.0));
        let s = mix(0.07, 0.24, k.y) * (0.85 + 0.3 * hash(vec2<f32>(j, 6.0), 7.0));
        let o = (q - c) / s;
        let up = 0.5 - o.y;
        let sway = 0.30 * (vnoise(vec2<f32>(t * 1.3 + j * 5.0, up * 1.4 - t * 0.9)) - 0.5) * up;
        let h = clamp(up / (1.35 + 0.25 * vnoise(vec2<f32>(t * 1.7, j * 3.0))), 0.0, 1.0);
        let d = abs(o.x + sway) - 0.62 * sqrt(h) * (1.0 - h) * 1.15;
        let on = smoothstep(0.04, -0.06, d) * step(0.0, up) * step(h, 0.999);
        v += on * (0.45 + 0.8 * smoothstep(0.0, -0.20, d)) + mix(0.1, 0.45, k.z) * exp(-length(o * vec2<f32>(1.1, 0.8)) * 1.7);
    }
    return both(v);
}
fn crown(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q / mix(0.20, 0.52, k.x);
    let x = p.x * 1.02;
    let band_d = box(p - vec2<f32>(0.0, 0.42), vec2<f32>(0.70, 0.085));
    let n = 2.5;
    let peak = abs(fract(x * n / 1.4 + 0.5 * 1.0) - 0.5) * 2.0;
    let side = 0.74 + 0.10 * (0.33 - p.y);
    let top = mix(-0.40, 0.18, pow(peak, 0.9)) + 0.16 * x * x;
    let body = max(max(top - p.y, p.y - 0.30), abs(p.x) - side);
    let d = min(band_d, body * 0.75);
    var gems = 9.0;
    for (var i = 0; i < 5; i++) {
        let gx = (f32(i) - 2.0) * 0.56;
        let g = clamp(gx, -0.80, 0.80);
        gems = min(gems, length(p - vec2<f32>(g * 0.98, -0.46 + 0.16 * gx * gx)) - 0.065);
    }
    let sheen = 0.62 + 0.45 * pow(0.5 + 0.5 * sin(p.x * 3.0 + p.y * 1.4 - t * 0.6), 6.0);
    let fill = smoothstep(0.012, -0.012, d) * sheen * mix(1.0, smoothstep(-0.06, -0.01, d) , k.y);
    return both(fill + smoothstep(0.012, -0.012, gems) + k.z * 0.6 * exp(-max(min(d, gems), 0.0) * 5.5));
}
fn trinity(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let s = mix(0.14, 0.42, k.x);
    let p = q / s + vec2<f32>(0.0, 0.10);
    let w = mix(0.022, 0.10, k.y);
    var d = 9.0;
    var c: array<vec2<f32>, 3> = array<vec2<f32>, 3>(vec2<f32>(0.0, -0.5774), vec2<f32>(0.5, 0.2887), vec2<f32>(-0.5, 0.2887));
    for (var i = 0; i < 3; i++) {
        let l = length(p - c[i]);
        let other = min(length(p - c[(i + 1) % 3]), length(p - c[(i + 2) % 3]));
        d = min(d, max(abs(l - 1.0), other - 1.0));
    }
    d = min(d, abs(length(p) - 0.60));
    let sheen = 0.75 + 0.3 * sin(atan2(p.y, p.x) * 3.0 - t * 0.7);
    return both(smoothstep(w + 0.012, w - 0.006, d) * sheen + k.z * 0.6 * exp(-max(d - w, 0.0) * 8.0));
}
fn tracery(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let s = mix(0.26, 0.60, k.x);
    let p = rot(q, t * 0.02) / s;
    let r = length(p);
    let a = atan2(p.y, p.x);
    var line = smoothstep(0.03, 0.012, abs(r - 0.98)) + smoothstep(0.02, 0.006, abs(r - 0.16));
    var pane = 0.0;
    for (var i = 0; i < 3; i++) {
        let j = f32(i);
        let n = floor(mix(6.0, 12.0, k.y)) * select(1.0, 2.0, i == 2);
        let at = 0.30 + 0.27 * j;
        let w = TAU / n;
        let c = floor(a / w + 0.5 * j);
        let f = (fract(a / w + 0.5 * j) - 0.5) * w;
        let o = vec2<f32>(r * cos(f) - at, r * sin(f));
        let rad = min(at * sin(0.5 * w) * 0.94, 0.125);
        let d = length(o) - rad;
        line += smoothstep(0.022, 0.006, abs(d));
        pane += smoothstep(0.0, -0.02, d) * (0.18 + 0.75 * pow(0.5 + 0.5 * sin(t * 0.5 + TAU * hash(vec2<f32>(c, j), 96.0)), 2.0));
    }
    return both((line * 0.75 + pane * 0.85) * step(r, 1.01) + k.z * 0.45 * exp(-abs(r - 0.98) * 7.0));
}
fn star(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    let s = mix(0.4, 1.7, k.x);
    let p = (q + vec2<f32>(0.0, 0.16)) / s;
    let pulse_v = 0.88 + 0.12 * sin(t * 0.9) + 0.06 * sin(t * 2.3);
    let r = length(p);
    let d45 = rot(p, 0.7853982);
    let long_v = exp(-abs(p.x) * 115.0) * exp(-abs(p.y) * mix(7.0, 2.0, k.y)) + exp(-abs(p.y) * 130.0) * exp(-abs(p.x) * mix(11.0, 4.0, k.y));
    let short_v = exp(-abs(d45.x) * 170.0) * exp(-abs(d45.y) * 13.0) + exp(-abs(d45.y) * 170.0) * exp(-abs(d45.x) * 13.0);
    let v = (long_v * 1.15 + short_v * 0.65 + exp(-r * 34.0) * 1.3 + 0.30 * exp(-r * 5.5)) * pulse_v;
    let sky = specks(q * 13.0, 0.55 * k.z, 0.09, 1.0, 1610.0 + seed * 97.0, 0.7) + specks(q * 27.0, 0.5 * k.z, 0.13, 1.0, 1620.0, 0.6) * 0.7;
    return both(v + sky);
}

// Where on the screen a layer shows, so light can stay clear of the words.
fn area(kind: u32, p: vec2<f32>) -> f32 {
    switch kind {
        case 1u: { return smoothstep(0.12, -0.30, p.y); }
        case 2u: { return smoothstep(-0.12, 0.30, p.y); }
        case 3u: { return smoothstep(0.30, 0.78, length(p * vec2<f32>(0.72, 1.35))); }
        case 4u: { return smoothstep(0.72, 0.18, length(p * vec2<f32>(0.72, 1.2))); }
        default: { return 1.0; }
    }
}

// ---- Ruang 3D ----
fn hash3(p: vec3<f32>) -> f32 {
    var a = fract(p * 0.1031);
    a += dot(a, a.zyx + 31.32);
    return fract((a.x + a.y) * a.z);
}
fn noise3(p: vec3<f32>) -> f32 {
    let i = floor(p);
    let f = p - i;
    let w = f * f * (3.0 - 2.0 * f);
    let e = vec2<f32>(0.0, 1.0);
    return mix(mix(mix(hash3(i), hash3(i + e.yxx), w.x), mix(hash3(i + e.xyx), hash3(i + e.yyx), w.x), w.y),
        mix(mix(hash3(i + e.xxy), hash3(i + e.yxy), w.x), mix(hash3(i + e.xyy), hash3(i + vec3<f32>(1.0)), w.x), w.y), w.z);
}
fn puff(p: vec3<f32>) -> f32 {
    return noise3(p) * 0.55 + noise3(p * 2.1 + 7.0) * 0.28 + noise3(p * 4.3 + 3.0) * 0.17;
}
fn turn2(p: vec3<f32>, a: f32, b: f32) -> vec3<f32> {
    let y = rot(p.xz, a);
    let x = rot(vec2<f32>(p.y, y.y), b);
    return vec3<f32>(y.x, x.x, x.y);
}
fn smin(a: f32, b: f32, k: f32) -> f32 {
    let h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}
// A studio with soft light boxes, for everything that mirrors.
fn studio(r: vec3<f32>) -> f32 {
    let boxes = smoothstep(0.35, 0.9, sin(r.x * 3.1 + r.y * 1.7 + 0.6)) * smoothstep(-0.2, 0.7, r.y);
    let line = exp(-pow((r.y - 0.12 + 0.2 * r.x) * 7.0, 2.0));
    return 0.10 + 0.95 * boxes + 0.75 * line + 0.28 * smoothstep(0.1, -1.0, r.y);
}
fn sea_d(p: vec3<f32>, size: f32, k: f32, fine: f32) -> f32 {
    let n = noise3(p * size) * 0.62 + noise3(p * size * 2.3 + 7.0) * 0.27 + fine * noise3(p * size * 5.3 + 3.0) * 0.14;
    return n - 0.50 + (0.12 - p.y) * 0.75 + mix(-0.16, 0.12, k);
}
fn clouds3(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let rd = normalize(vec3<f32>(q.x, -q.y - 0.10, 1.2));
    let ro = vec3<f32>(t * 0.04, 1.0, t * 0.24);
    let sun = normalize(vec3<f32>(0.10, 0.10, 1.0));
    let size = mix(2.6, 0.85, k.y);
    let s = max(dot(rd, sun), 0.0);
    let sky = k.z * (0.95 * pow(s, 70.0) + 0.55 * pow(s, 9.0)) + 0.10 * smoothstep(0.6, -0.1, rd.y);
    if rd.y > -0.015 { return vec2<f32>(sky, 1.0); }
    var z = (0.62 - ro.y) / rd.y;
    let end = min((-0.35 - ro.y) / rd.y, z + 9.0);
    z += 0.12 * hash(floor(q * 900.0), 3.0);
    var see = 1.0;
    var v = 0.0;
    var far = 0.0;
    for (var i = 0; i < 26; i++) {
        let p = ro + rd * z;
        let d = sea_d(p, size, k.x, 1.0);
        if d > 0.0 {
            let lit = clamp((d - sea_d(p + vec3<f32>(0.02, 0.13, 0.16), size, k.x, 0.0)) * 4.4 + 0.18, 0.0, 1.0);
            let a = min(d * 5.5, 0.75);
            v += see * a * (0.07 + lit * (0.45 + 0.75 * k.z * s * s));
            far += see * a * z;
            see *= 1.0 - a;
            if see < 0.03 { break; }
        }
        z += 0.045 + z * 0.040;
        if z > end { break; }
    }
    let air = 1.0 - exp(-(far + see * 9.0) * 0.12);
    return vec2<f32>(mix(v + see * 0.04, sky * 0.85 + 0.05, air * air), 1.0);
}
fn drops_map(p: vec3<f32>, t: f32, k: vec3<f32>) -> f32 {
    var d = 9.0;
    for (var i = 0; i < 6; i++) {
        let f = f32(i);
        if f >= mix(2.0, 6.5, k.x) { break; }
        let c = vec3<f32>(sin(t * 0.23 + f * 2.1) * 1.05, cos(t * 0.19 + f * 1.7) * 0.42, sin(t * 0.17 + f * 3.3) * 0.5);
        d = smin(d, length(p - c) - mix(0.14, 0.42, k.y) * (0.7 + 0.3 * sin(f * 5.0)), 0.55);
    }
    return d;
}
fn chrome(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let rd = normalize(vec3<f32>(q.x, -q.y, 1.5));
    var z = 1.2;
    for (var i = 0; i < 36; i++) {
        let d = drops_map(vec3<f32>(0.0, 0.0, -2.6) + rd * z, t, k);
        if d < 0.003 || z > 4.6 { break; }
        z += d;
    }
    if z > 4.6 { return vec2<f32>(0.0, 0.0); }
    let p = vec3<f32>(0.0, 0.0, -2.6) + rd * z;
    let e = vec2<f32>(1.0, -1.0) * 0.004;
    let n = normalize(e.xyy * drops_map(p + e.xyy, t, k) + e.yyx * drops_map(p + e.yyx, t, k) + e.yxy * drops_map(p + e.yxy, t, k) + e.xxx * drops_map(p + e.xxx, t, k));
    let edge = pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
    shade = 0.8 * smoothstep(0.0, -0.8, n.y);
    return vec2<f32>(studio(reflect(rd, n)) * mix(0.55, 1.15, k.z) + edge * 0.6, 1.0);
}
fn cube_map(p: vec3<f32>, t: f32, k: vec3<f32>) -> f32 {
    let g = 2.1;
    let c = floor(p / g);
    let r = hash3(c + 9.0);
    var o = p - (c + 0.5) * g + (vec3<f32>(r, hash3(c + 3.0), hash3(c + 5.0)) - 0.5) * 0.5;
    o = turn2(o, t * (0.12 + 0.2 * r) + r * 6.0, t * 0.11 + r * 9.0);
    let b = abs(o) - mix(0.16, 0.42, k.x) * (0.5 + 0.7 * r);
    return length(max(b, vec3<f32>(0.0))) + min(max(b.x, max(b.y, b.z)), 0.0) - 0.02;
}
fn cubes(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let rd = normalize(vec3<f32>(q.x, -q.y, 1.0));
    let ro = vec3<f32>(1.05, 1.05, t * 0.22);
    var z = 0.4;
    var glow = 0.0;
    for (var i = 0; i < 46; i++) {
        let d = cube_map(ro + rd * z, t, k);
        glow += 0.012 * exp(-d * 9.0);
        if d < 0.004 * z || z > 12.0 { break; }
        z += min(d * 0.85, 0.7);
    }
    let fog = exp(-z * mix(0.26, 0.08, k.y));
    if z > 12.0 { return vec2<f32>(glow * k.z, glow); }
    let p = ro + rd * z;
    let e = vec2<f32>(1.0, -1.0) * 0.004;
    let n = normalize(e.xyy * cube_map(p + e.xyy, t, k) + e.yyx * cube_map(p + e.yyx, t, k) + e.yxy * cube_map(p + e.yxy, t, k) + e.xxx * cube_map(p + e.xxx, t, k));
    let v = 0.10 + 0.95 * max(dot(n, normalize(vec3<f32>(-0.5, 0.75, -0.55))), 0.0) + 0.30 * max(dot(n, normalize(vec3<f32>(0.9, -0.2, -0.3))), 0.0) + 1.1 * k.z * pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
    shade = smoothstep(0.2, 0.9, n.x);
    return vec2<f32>(min(v * fog * 1.55, 0.72 + 0.25 * v), clamp(fog * 2.2, 0.0, 1.0));
}
fn tunnel(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let r = pow(pow(abs(q.x * 0.8), 5.0) + pow(abs(q.y * 1.15), 5.0), 0.2) + 0.0001;
    let n = floor(mix(8.0, 28.0, k.x)) * 2.0;
    let a = atan2(q.y, q.x) / TAU * n;
    let z = 0.42 / r + t * 0.35;
    let c = vec2<f32>(floor(a) - n * floor(floor(a) / n), floor(z * 2.0));
    let f = vec2<f32>(fract(a), fract(z * 2.0));
    let on = hash(c, 4.0);
    let beat = 0.5 + 0.5 * sin(u.view.z * (0.3 + on) + on * 40.0);
    let panel = smoothstep(0.02, 0.10, f.x) * smoothstep(0.98, 0.90, f.x) * smoothstep(0.03, 0.12, f.y) * smoothstep(0.97, 0.88, f.y);
    let line = smoothstep(0.09 * k.y + 0.02, 0.0, abs(f.y - 0.5) - 0.02);
    let deep = smoothstep(0.02, 0.34, r) * smoothstep(1.5, 0.5, r);
    let v = panel * (0.10 + 0.85 * smoothstep(0.62, 1.0, on) * beat) + line * 0.55 * step(0.5, fract(c.y * 0.25 + 0.01));
    return vec2<f32>(v * deep + k.z * 0.9 * exp(-r * 9.0), 1.0);
}
fn dotsea(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let gap = mix(0.13, 0.05, k.x);
    var v = 0.0;
    let move_z = t * 0.30;
    for (var i = 0; i < 40; i++) {
        let z = 0.60 + (f32(i) + 1.0 - fract(move_z)) * 0.13;
        let row = f32(i) + floor(move_z);
        let x = round(q.x * z / gap);
        let w = vec2<f32>(x * gap, row * 0.13);
        let h = (sin(w.x * 2.1 + t * 0.5) + sin(w.y * 2.3 - t * 0.2) + sin((w.x + w.y) * 1.3 + t * 0.33)) * 0.055 * mix(0.2, 2.2, k.y);
        let y = (0.40 + h) / z - 0.12;
        let d = length(q - vec2<f32>(w.x / z, y)) * z;
        let s = mix(0.004, 0.014, k.z);
        let far = smoothstep(6.0, 1.2, z) * smoothstep(0.6, 0.85, z);
        v += (smoothstep(s * 1.5, s * 0.5, d) * (0.40 + 7.0 * max(-h, 0.0)) + 0.16 * k.z * exp(-d * 60.0)) * far;
    }
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}
fn ribbons(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    var v = 0.0;
    var cover = 0.0;
    let n = floor(mix(1.0, 7.5, k.x));
    for (var i = 0; i < 7; i++) {
        let f = f32(i);
        if f >= n { break; }
        let x = q.x + f * 0.37;
        let mid = 0.20 * sin(x * 1.5 + t * 0.21 + f * 1.3) + 0.09 * sin(x * 3.1 - t * 0.17 + f) + (f - 0.5 * n + 0.5) * 0.10;
        let twist = sin(x * 2.3 + t * 0.29 + f * 2.2);
        let w = mix(0.03, 0.20, k.y) * (abs(twist) + 0.03);
        let d = (q.y - mid) / w;
        let a = smoothstep(1.0, 0.94, abs(d));
        let fold = 0.5 + 0.5 * sign(twist) * d;
        let sheen = 0.14 + 0.42 * fold + 0.75 * k.z * exp(-pow((d * sign(twist) - 0.35) * 3.4, 2.0)) + 0.25 * smoothstep(0.86, 1.0, abs(d));
        v = mix(v, sheen * (0.45 + 0.55 * abs(twist)), a);
        shade = mix(shade, select(0.0, 0.9, twist < 0.0), a);
        cover = max(cover, a);
    }
    return vec2<f32>(v, cover);
}
fn gem_map(p: vec3<f32>, k: vec3<f32>) -> f32 {
    let a = abs(p);
    let o = (a.x + a.y + a.z - 0.78) * 0.57735;
    let c = max(a.x, max(a.y, a.z)) - mix(0.60, 0.38, k.y);
    let e = max((a.x + a.z) * 0.7071, max((a.x + a.y) * 0.7071, (a.y + a.z) * 0.7071)) - 0.52;
    return max(o, max(c, e));
}
fn gem(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let s = mix(2.1, 0.85, k.x);
    let rd0 = normalize(vec3<f32>(q.x * s, -q.y * s, 1.9));
    let lean_x = 0.45 + 0.2 * sin(t * 0.11);
    let ro = turn2(vec3<f32>(0.0, 0.0, -2.2), t * 0.16, lean_x);
    let rd = turn2(rd0, t * 0.16, lean_x);
    var z = 1.0;
    for (var i = 0; i < 30; i++) {
        let d = gem_map(ro + rd * z, k);
        if d < 0.001 || z > 3.6 { break; }
        z += d;
    }
    let halo = k.z * 0.45 * exp(-length(q * s) * 2.0);
    if z > 3.6 { return vec2<f32>(halo, halo); }
    let p = ro + rd * z;
    let e = vec2<f32>(1.0, -1.0) * 0.002;
    let n = normalize(e.xyy * gem_map(p + e.xyy, k) + e.yyx * gem_map(p + e.yyx, k) + e.yxy * gem_map(p + e.yxy, k) + e.xxx * gem_map(p + e.xxx, k));
    // Two bounces inside, so the back facets show through the front.
    var r = refract(rd, n, 0.60);
    var o = p + r * 0.02;
    var v = 0.30 * studio(reflect(rd, n)) + 0.55 * pow(1.0 - abs(dot(n, rd)), 3.0);
    var part_v = 0.75;
    for (var b = 0; b < 2; b++) {
        var g = 0.02;
        for (var i = 0; i < 16; i++) { let d = -gem_map(o + r * g, k); if d < 0.002 && g > 0.05 { break; } g += max(d, 0.004); }
        o += r * g;
        let m = -normalize(e.xyy * gem_map(o + e.xyy, k) + e.yyx * gem_map(o + e.yyx, k) + e.yxy * gem_map(o + e.yxy, k) + e.xxx * gem_map(o + e.xxx, k));
        let out = turn2(r, -t * 0.16, 0.0);
        v += part_v * pow(studio(out) * (0.35 + 0.65 * abs(dot(r, m))), 1.4);
        shade = 0.5 + 0.5 * m.x;
        r = reflect(r, m);
        o += r * 0.02;
        part_v *= 0.7;
    }
    return vec2<f32>(v + halo * 0.3, 1.0);
}
fn nave(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let eye = vec2<f32>(q.x, q.y - 0.06);
    var v = (0.45 + 1.2 * k.z) * exp(-length(eye * vec2<f32>(1.0, 0.8)) * 6.0) + 0.20 * k.z;
    let n = 9;
    let w = mix(0.44, 0.82, k.y);
    let beam = 0.6 + 0.4 * vnoise(vec2<f32>(atan2(eye.x, -eye.y) * 5.0, t * 0.12));
    for (var i = 0; i < n; i++) {
        let z = 1.05 + (f32(n - i) - fract(t * 0.05)) * mix(0.75, 0.38, k.x);
        let p = eye * z;
        // Pointed arch: two circles, each around the foot of the other side.
        let up = p.y + 0.10;
        let side = abs(p.x) - w;
        let arc = length(vec2<f32>(abs(p.x) + w * 0.35, up)) - w * 1.35;
        let hole = max(select(side, max(arc, side), up < 0.0), p.y - 0.62);
        let wall = smoothstep(-0.004 * z, 0.004 * z, hole);
        let near = exp(-(z - 1.0) * 0.40);
        let rim = exp(-abs(hole - 0.012) * 60.0) + 0.55 * exp(-abs(hole - 0.055) * 80.0) + 0.35 * exp(-abs(hole - 0.10) * 90.0);
        let stone = 0.05 + 0.34 * k.z * (1.0 - near) + 0.05 * vnoise(p * 9.0) + 0.22 * k.z * exp(-hole * 7.0);
        v = mix(v, stone * (0.55 + 0.45 * smoothstep(0.7, -0.4, p.y)) + rim * k.z * (0.30 + 0.45 * near), wall);
    }
    let floor_y = max(eye.y - 0.06, 0.0);
    v += k.z * 0.60 * exp(-abs(q.x) * (7.0 - 6.0 * eye.y)) * smoothstep(0.0, 0.10, floor_y) * (0.5 + 0.5 * vnoise(vec2<f32>(q.x * 6.0, 2.0 / (floor_y + 0.05) - t * 0.2)));
    v += 0.16 * k.z * beam * exp(-length(eye) * 2.4);
    return vec2<f32>(v, 1.0);
}
fn stairs(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let top = -0.26;
    let g = q - vec2<f32>(0.0, top);
    let cloud = fbm(q * vec2<f32>(2.0, 3.2) + vec2<f32>(t * 0.03, 0.0));
    let beam = pow(vnoise(vec2<f32>(atan2(g.x, g.y + 0.25) * 9.0, t * 0.09)), 1.6);
    var v = k.z * (0.95 * exp(-length(g * vec2<f32>(0.8, 1.2)) * 3.4) + 0.42 * beam * exp(-length(g) * 1.5)) + 0.20 * cloud * smoothstep(0.7, -0.3, q.y);
    var cover = v;
    let n = floor(mix(7.0, 18.0, k.x));
    for (var i = 0; i < 18; i++) {
        let f = f32(i);
        if f >= n { break; }
        let a = pow((f + 1.0) / n, 1.6);
        let b = pow((f + 0.45) / n, 1.6);
        let y1 = top + 0.06 + a * 0.80;
        let y0 = top + 0.06 + b * 0.80;
        let w = mix(0.05, mix(0.35, 0.95, k.y), a);
        let side = smoothstep(w, w - 0.004 - 0.01 * a, abs(q.x));
        let tread = smoothstep(y0 - 0.0015, y0, q.y) * smoothstep(y1, y1 - 0.0015, q.y) * side;
        let ago = pow(max(f, 0.0) / n, 1.6) * 0.80 + top + 0.06;
        let riser = smoothstep(ago - 0.0015, ago, q.y) * smoothstep(y0, y0 - 0.0015, q.y) * side;
        let light = mix(1.0, 0.24, a) * mix(0.55, 1.2, k.z) * (0.75 + 0.25 * vnoise(vec2<f32>(q.x * 7.0, f)));
        v = mix(v, light * mix(1.0, 0.35, abs(q.x) / w), tread);
        v = mix(v, light * 0.26 + 0.5 * exp(-abs(q.y - y0) * 160.0) * light, riser);
        cover = max(cover, max(tread, riser));
    }
    return vec2<f32>(v, clamp(cover + 0.25, 0.0, 1.0));
}
fn dotball(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let big = mix(0.18, 0.46, k.x);
    let r = length(q) / big;
    let halo = k.z * 0.40 * exp(-max(r - 1.0, 0.0) * 4.0) * smoothstep(0.7, 1.0, r);
    if r >= 1.0 { return vec2<f32>(halo, halo); }
    var v = halo + 0.10 * k.z * pow(r, 6.0);
    for (var s = -1.0; s < 2.0; s += 2.0) {
        let n = turn2(vec3<f32>(q.x, -q.y, s * sqrt(1.0 - r * r) * big) / big, t * 0.13, 0.35);
        let rows = floor(mix(12.0, 42.0, k.y));
        let lat = asin(clamp(n.y, -1.0, 1.0)) / TAU * 2.0 * rows;
        let row = round(lat);
        let ring_n = max(round(2.0 * rows * cos(row / rows * TAU * 0.5)), 1.0);
        let lon = atan2(n.z, n.x) / TAU * ring_n;
        let d = length(vec2<f32>((lon - round(lon)) / ring_n * 2.0 * rows * cos(row / rows * TAU * 0.5), lat - row));
        let wave = 0.35 + 0.65 * smoothstep(0.35, 0.7, vnoise(n.xy * 2.2 + n.z + vec2<f32>(t * 0.12, 0.0)));
        v += smoothstep(0.34, 0.14, d) * wave * select(1.0, 0.22, s > 0.0) * (0.55 + 0.45 * r);
    }
    return vec2<f32>(v, clamp(v * 1.5, 0.0, 1.0));
}
fn ridges(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let n = floor(mix(12.0, 34.0, k.x));
    var v = 0.0;
    for (var i = 0; i < 34; i++) {
        let f = f32(i);
        if f >= n { break; }
        let y = 0.46 - f / n * 0.78;
        let spread = exp(-q.x * q.x * mix(9.0, 1.2, k.z));
        let h = pow(vnoise(vec2<f32>(q.x * 5.5 + f * 7.3, t * 0.16 + f * 0.31)), 2.0) + 0.35 * vnoise(vec2<f32>(q.x * 17.0 - f * 3.0, t * 0.22));
        let c = y - h * spread * mix(0.06, 0.34, k.y);
        let d = q.y - c;
        v = max(v, smoothstep(0.0042, 0.0012, abs(d)) * (0.45 + 0.9 * h * spread) + 0.10 * exp(-abs(d) * 70.0));
        if d > 0.0 { return vec2<f32>(max(v, 0.05 * spread * exp(-d * 9.0)), 1.0); }
    }
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}
fn iso(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let n = mix(4.0, 13.0, k.x);
    let p = q * n;
    let s = vec2<f32>(1.0, 1.7320508);
    let a = p - s * floor(p / s + 0.5);
    let o = p - s * 0.5;
    let b = o - s * floor(o / s + 0.5);
    let f = select(b, a, dot(a, a) < dot(b, b));
    let cell = p - f;
    let on = hash(floor(cell * 2.0 + 0.5), 5.0);
    let wave = 0.5 + 0.5 * sin(cell.x * 0.55 - cell.y * 0.42 + t * 0.55 + on * 2.0 * k.y);
    let up = f.y < -abs(f.x) * 0.57735;
    let face = select(select(0.24, 0.50, f.x > 0.0), 0.92, up);
    let edge = min(min(abs(f.x) + select(0.0, 9.0, f.y < 0.0), abs(f.y + abs(f.x) * 0.57735) * 0.866), 0.5 - max(abs(f.x), dot(abs(f), vec2<f32>(0.5, 0.8660254))));
    shade = select(0.0, 0.8, f.x > 0.0 && !up);
    return vec2<f32>(face * mix(0.16, 1.05, wave * (0.4 + 0.6 * on)) + k.z * 0.5 * smoothstep(0.045, 0.0, edge) * wave, 1.0);
}
fn rings_map(p: vec3<f32>, t: f32, k: vec3<f32>) -> f32 {
    var d = 9.0;
    for (var i = 0; i < 4; i++) {
        let f = f32(i);
        if f >= mix(1.0, 4.5, k.x) { break; }
        let o = turn2(p - vec3<f32>(sin(f * 2.4) * 0.35, cos(f * 1.9) * 0.12, 0.0), t * (0.10 + 0.04 * f) + f * 1.3, t * 0.13 + f * 2.0);
        d = min(d, length(vec2<f32>(length(o.xy) - (0.62 + 0.14 * f), o.z)) - mix(0.012, 0.11, k.y));
    }
    return d;
}
fn hoops(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let rd = normalize(vec3<f32>(q.x, -q.y, 1.35));
    let ro = vec3<f32>(0.0, 0.0, -2.5);
    var z = 0.8;
    var glow = 0.0;
    for (var i = 0; i < 44; i++) {
        let d = rings_map(ro + rd * z, t, k);
        glow += exp(-d * 16.0) * 0.030;
        if d < 0.003 || z > 5.0 { break; }
        z += d * 0.92;
    }
    glow *= k.z;
    if z > 5.0 { return vec2<f32>(glow, clamp(glow, 0.0, 1.0)); }
    let p = ro + rd * z;
    let e = vec2<f32>(1.0, -1.0) * 0.003;
    let n = normalize(e.xyy * rings_map(p + e.xyy, t, k) + e.yyx * rings_map(p + e.yyx, t, k) + e.yxy * rings_map(p + e.yxy, t, k) + e.xxx * rings_map(p + e.xxx, t, k));
    return vec2<f32>(studio(reflect(rd, n)) * exp(-(z - 1.6) * 0.32) + glow * 0.4, 1.0);
}
fn swell(p_in: vec2<f32>, t: f32, n: i32) -> f32 {
    var p = p_in;
    var h = 0.0;
    var a = 0.5;
    var w = 0.8;
    for (var i = 0; i < n; i++) {
        p = rot(p, 1.1 + f32(i) * 0.4);
        let s = 1.0 - abs(sin(p.x * w + t * sqrt(w) * 0.55 + vnoise(p * w * 0.5) * 3.0));
        h += a * s * s;
        a *= 0.46;
        w *= 1.95;
    }
    return h;
}
fn ocean(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let line = mix(0.22, -0.30, k.x);
    let y = q.y - line;
    let sky = k.z * (1.10 * exp(-length(vec2<f32>(q.x, y + 0.03) * vec2<f32>(0.9, 1.4)) * 4.4) + 0.34 * exp(-abs(y) * 7.0)) + 0.13 * k.z * fbm(vec2<f32>(q.x * 1.6 + t * 0.01, y * 6.0)) + 0.03;
    if y <= 0.0 { return vec2<f32>(sky, 1.0); }
    let rd = normalize(vec3<f32>(q.x, -y - 0.004, 1.1));
    let tall = mix(0.10, 0.75, k.y);
    var z = 1.0 / -rd.y;
    var p = rd.xz * z + vec2<f32>(0.0, t * 0.25);
    for (var i = 0; i < 3; i++) { z = (1.0 - swell(p, t, 3) * tall) / -rd.y; p = rd.xz * z + vec2<f32>(0.0, t * 0.25); }
    let e = 0.012 + z * 0.0035;
    let h = swell(p, t, 5);
    let n = normalize(vec3<f32>((h - swell(p + vec2<f32>(e, 0.0), t, 5)) * tall, e, (h - swell(p + vec2<f32>(0.0, e), t, 5)) * tall));
    let r = reflect(rd, n);
    let up = max(r.y, 0.0);
    let mirror = 0.10 + 0.90 * pow(1.0 - max(dot(n, -rd), 0.0), 3.0);
    let sun = exp(-pow(r.x * 2.6, 2.0) - up * 1.7);
    let v = 0.05 + 0.24 * h * h + mirror * k.z * (0.22 + 1.7 * sun) + 0.65 * k.z * pow(sun, 7.0);
    return vec2<f32>(mix(sky, v, exp(-z * 0.035)), 1.0);
}

// ---- Nusantara ----
fn grid4(p: vec2<f32>) -> vec4<f32> { let c = floor(p + 0.5); return vec4<f32>(p - c, c); }
fn wave_over(c: vec2<f32>, t: f32, k: f32) -> f32 {
    return mix(0.78, 0.20 + 0.72 * smoothstep(0.22, 0.80, vnoise(c * 0.16 + vec2<f32>(t * 0.13, -t * 0.09))), k);
}
fn kawung(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let g = grid4(q * mix(2.6, 9.0, k.x));
    let p = abs(g.xy);
    let d = vec2<f32>(p.x + p.y - 0.5, p.x - p.y) * 0.70710678;
    let w = mix(0.012, 0.045, k.y);
    let leaf = length(d / vec2<f32>(0.325, 0.185)) - 1.0;
    let fill = smoothstep(0.03, -0.05, leaf);
    let line = smoothstep(w, w * 0.4, abs(leaf + 0.16) * 0.2);
    let slit = smoothstep(w * 0.9, w * 0.3, abs(d.y)) * smoothstep(0.16, 0.10, abs(d.x));
    let star = smoothstep(0.055, 0.035, max(p.x, p.y) + 0.4 * min(p.x, p.y)) + smoothstep(0.05, 0.03, length(p - 0.5));
    let c = g.zw + step(vec2<f32>(0.0), g.xy) * 0.5;
    return vec2<f32>((fill * (0.42 + 0.5 * line) * (1.0 - slit) + star * 0.8) * wave_over(c * 2.0, t, k.z), max(fill, star));
}
fn parang(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = rot(q, -0.7854) * mix(2.4, 7.0, k.x) + vec2<f32>(t * 0.05, 0.0);
    let band = floor(p.y);
    let v = fract(p.y) - 0.5;
    let x = p.x * 1.55 + 0.5 * (band - 2.0 * floor(band * 0.5));
    let s = x + 0.42 * sin(v * 6.0) + 0.20 * v;
    let c = floor(s);
    let f = fract(s) - 0.5;
    let taper = 0.40 - 0.95 * v * v;
    let blade = smoothstep(0.03, -0.01, abs(f) - taper);
    let w = mix(0.02, 0.06, k.y);
    let inner = smoothstep(w, w * 0.4, abs(abs(f) - taper * 0.62)) + smoothstep(0.10, 0.06, length(vec2<f32>(f, (v + 0.22 * sign(v)) * 1.2 - 0.0)));
    let rail = smoothstep(0.445, 0.455, abs(v));
    let dia = abs(fract(x * 2.0) - 0.5) * 0.5 + abs(abs(v) - 0.5) * 3.0;
    let bead = smoothstep(0.17, 0.12, dia);
    let edge = smoothstep(0.44, 0.40, abs(v));
    return vec2<f32>((blade * edge * (0.40 + 0.55 * clamp(inner, 0.0, 1.0)) + bead * 0.85 * rail) * wave_over(vec2<f32>(c, band), t, k.z), max(blade * edge, rail));
}
fn mega_d(p: vec2<f32>) -> f32 {
    // One cloud: a wide belly with curling ends.
    var d = length((p - vec2<f32>(0.0, 0.02)) * vec2<f32>(0.62, 1.25)) - 0.155;
    d = smin(d, length(p - vec2<f32>(-0.20, 0.05)) - 0.082, 0.05);
    d = smin(d, length(p - vec2<f32>(0.22, 0.045)) - 0.085, 0.05);
    d = smin(d, length(p - vec2<f32>(-0.07, -0.085)) - 0.095, 0.035);
    d = smin(d, length(p - vec2<f32>(0.09, -0.065)) - 0.075, 0.035);
    d = smin(d, length((p - vec2<f32>(0.36, 0.09)) * vec2<f32>(0.55, 1.6)) - 0.050, 0.05);
    d = smin(d, length((p - vec2<f32>(-0.34, 0.10)) * vec2<f32>(0.55, 1.6)) - 0.045, 0.05);
    return d;
}
fn mega(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let n = mix(1.0, 3.2, k.x);
    let p = q * n + vec2<f32>(0.0, 0.03 * sin(t * 0.2));
    var d = 9.0;
    for (var j = -1; j < 2; j++) {
        let row = floor(p.y / 0.40 + 0.5) + f32(j);
        let x = p.x + row * 0.41 + t * 0.018 * (1.0 + 0.5 * sin(row * 2.0));
        for (var i = 0; i < 2; i++) {
            let c = floor(x / 0.84) + f32(i);
            let r = hash(vec2<f32>(c, row), 6.0);
            let o = vec2<f32>(x - c * 0.84 - 0.1 * r, p.y - row * 0.40);
            d = min(d, mega_d(vec2<f32>(select(o.x, -o.x, r > 0.5), o.y) / (0.85 + 0.35 * r)) * (0.85 + 0.35 * r));
        }
    }
    let bands = floor(mix(4.0, 9.0, k.y));
    let level = clamp((0.13 - d) / 0.20, 0.0, 0.999) * bands;
    let s = floor(level);
    let f = fract(level);
    let line = smoothstep(0.16, 0.04, f) * step(0.5, s);
    let v = mix(0.05, 0.62, pow(s / (bands - 1.0), 1.3)) * (0.80 + 0.20 * f);
    shade = 0.7 * smoothstep(bands * 0.6, 0.0, s);
    return vec2<f32>((v + line * 0.30) * mix(1.0, 0.45 + 0.85 * vnoise(q * 1.6 + vec2<f32>(t * 0.1, 0.0)), k.z), 1.0);
}
fn bloom(p: vec2<f32>, n: f32, r: f32, deep: f32) -> f32 {
    return length(p) - r * (1.0 - deep + deep * abs(cos(atan2(p.y, p.x) * n * 0.5)));
}
fn truntum(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let g = grid4(q * mix(4.0, 14.0, k.x));
    let h = grid4(q * mix(4.0, 14.0, k.x) + 0.5);
    let r = mix(0.24, 0.44, k.y);
    let a = bloom(g.xy, 8.0, r, 0.52);
    let b = bloom(rot(h.xy, 0.3927), 8.0, r * 0.62, 0.45);
    let v = smoothstep(0.02, -0.02, a) * (0.55 + 0.4 * smoothstep(0.10, 0.05, length(g.xy))) * (1.0 - 0.8 * smoothstep(0.02, 0.0, abs(length(g.xy) - 0.12)))
        + smoothstep(0.02, -0.02, b) * 0.55 + smoothstep(0.05, 0.03, abs(abs(g.x) - 0.5) + abs(g.y) - 0.0) * 0.7;
    return vec2<f32>(v * wave_over(g.zw, t, k.z), clamp(v, 0.0, 1.0));
}
fn ceplok(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let g = grid4(q * mix(1.8, 6.0, k.x));
    let p = g.xy;
    let r = length(p);
    let w = mix(0.008, 0.030, k.y);
    let a = bloom(p, 8.0, 0.40, 0.38);
    let b = bloom(rot(p, 0.3927), 8.0, 0.25, 0.30);
    let box_d = max(abs(p.x), abs(p.y));
    let dia = abs(p.x) + abs(p.y);
    var v = smoothstep(w, w * 0.4, abs(a)) + 0.45 * smoothstep(0.0, -0.02, a) * (0.5 + 0.5 * cos(r * 46.0));
    v = max(v, smoothstep(w, w * 0.4, abs(b)) * 0.9);
    v = max(v, smoothstep(0.075, 0.06, r));
    v = max(v, smoothstep(w, w * 0.4, abs(box_d - 0.485)) * 0.85);
    v = max(v, smoothstep(0.02, 0.0, 0.70 - dia) * (0.45 + 0.45 * cos((dia - 0.70) * 70.0)));
    return vec2<f32>(v * wave_over(g.zw * 1.7, t, k.z), 1.0);
}
fn ikat(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let px = mix(70.0, 170.0, k.x);
    let c = floor(q * vec2<f32>(px, px * 0.62));
    let bleed = (hash(vec2<f32>(c.x, floor(c.y / 2.0)), 3.0) - 0.5) * 2.4 * k.y;
    let y = c.y + bleed;
    let band = floor(y / 26.0);
    let f = abs(y - band * 26.0 - 13.0);
    let pick = i32(abs(band)) % 3;
    let x = abs(((c.x + 400.0 * 18.0) % 36.0) - 18.0);
    let small = abs(((c.x + 7200.0) % 12.0) - 6.0);
    var v = 0.0;
    if pick == 0 {
        let d = x + f * 1.35;
        v = step(d, 17.0) * select(0.35, 0.9, i32(d / 3.0) % 2 == 0) + step(17.0, d) * step(d, 19.5) * 0.7;
    } else if pick == 1 {
        let d = small + f;
        v = step(f, 8.5) * select(0.18, 0.85, i32((small + f) / 2.5) % 2 == 0) * step(d, 13.0);
        shade = 0.9;
    } else {
        let d = abs(x - f * 1.2);
        v = step(d, 2.0) * 0.95 + step(x + f, 6.0) * 0.8 + step(abs(x - 18.0) + f, 6.0) * 0.5;
    }
    v = max(v, step(11.4, f) * step(f, 12.4) * 0.8);
    let thread = 0.72 + 0.28 * hash(vec2<f32>(c.x, 1.0), 2.0) - 0.16 * f32(i32(abs(c.y)) % 2);
    return vec2<f32>((v * thread + 0.05) * wave_over(vec2<f32>(c.x / 36.0, band) * 2.0, t, k.z), 1.0);
}
fn songket(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let n = mix(3.0, 8.0, k.x);
    let p = q * n;
    let d = vec2<f32>(p.x + p.y, p.x - p.y);
    let g = grid4(d);
    let a = max(abs(g.x), abs(g.y));
    let i = floor(a * 14.0);
    var gold = step(12.0, i * 2.0) * 0.0;
    gold = max(gold, smoothstep(0.02, 0.0, abs(a - 0.47) - 0.012));
    gold = max(gold, step(a, 0.36) * step(0.5, fract(a * 7.0)));
    let s = vec2<f32>(g.x + g.y, g.x - g.y);
    gold = max(gold, smoothstep(0.02, 0.0, bloom(s, 8.0, 0.20, 0.45)));
    let th = floor(p * vec2<f32>(26.0, 40.0));
    let weave = 0.62 + 0.38 * f32((i32(th.x) + i32(th.y) + 2000) % 2);
    let glint = pow(hash(th, 7.0), mix(26.0, 6.0, k.y)) * (0.5 + 0.5 * sin(t * 1.3 + hash(th, 8.0) * TAU));
    let sweep = exp(-pow((q.x + 0.4 * q.y - (fract(t * 0.045) - 0.5) * 3.4) * 2.6, 2.0));
    return vec2<f32>(gold * weave * (0.42 + 0.75 * sweep * k.z) * wave_over(g.zw, t, 0.35 * k.z) + gold * glint * 0.9 + 0.045 * weave, 1.0);
}
fn gun_w(h: f32) -> f32 {
    var w = array<f32, 12>(0.200, 0.198, 0.262, 0.302, 0.290, 0.246, 0.188, 0.130, 0.078, 0.036, 0.004, -0.010);
    let x = clamp(h, 0.0, 1.0) * 10.0;
    let i = min(i32(x), 9);
    let f = x - f32(i);
    let a = w[max(i - 1, 0)];
    let b = w[i];
    let c = w[i + 1];
    let d = w[min(i + 2, 11)];
    return b + 0.5 * f * (c - a + f * (2.0 * a - 5.0 * b + 4.0 * c - d + f * (3.0 * (b - c) + d - a)));
}
fn gunungan(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let s = mix(0.62, 1.10, k.x);
    let p = vec2<f32>(q.x, q.y - 0.01 + 0.004 * sin(t * 0.5)) / s;
    let y = 0.43 - p.y; // 0 at the foot, 0.88 at the tip
    let h = y / 0.88;
    let x = abs(p.x);
    let w = gun_w(h);
    let steep = (gun_w(h + 0.01) - gun_w(h - 0.01)) / 0.0176;
    let d = max((x - w) / sqrt(1.0 + steep * steep), max(-y, y - 0.88));
    let body = smoothstep(0.002, -0.002, d);
    let rim = smoothstep(0.0055, 0.002, abs(d + 0.010)) + 0.65 * smoothstep(0.0035, 0.001, abs(d + 0.024));
    // Tree of life: a trunk, five pairs of curling branches, leaves between them.
    let crown = smoothstep(0.24, 0.27, h);
    let trunk = smoothstep(0.004, 0.0, x - 0.016 * (1.25 - h)) * step(0.24, h) * step(h, 0.93);
    var vine = 0.0;
    var near_v = 1.0;
    for (var i = 0; i < 6; i++) {
        let f = f32(i);
        let foot = 0.27 + 0.098 * f;
        let reach = max(gun_w((foot + 0.055) / 0.88) - 0.062, 0.015);
        let c = vec2<f32>(reach, foot + 0.050);
        let o = vec2<f32>(x, y) - c;
        let r = length(o);
        let a = atan2(o.y, o.x) / TAU;
        let coil = abs(fract(r / 0.0135 - a) - 0.5) * 0.0135;
        vine = max(vine, smoothstep(0.0048, 0.0022, coil) * smoothstep(0.036, 0.032, r));
        let arm = abs(y - foot - 0.014 * sin(clamp(x / reach, 0.0, 1.0) * 3.0) - 0.016 * x / reach);
        vine = max(vine, smoothstep(0.0035, 0.001, arm) * step(x, reach));
        near_v = min(near_v, min(r - 0.036, arm));
    }
    let g = vec2<f32>(x, y) * vec2<f32>(34.0, 26.0) + vec2<f32>(0.0, 0.5 * floor(x * 34.0));
    let leaf = smoothstep(0.62, 0.30, length((fract(g) - 0.5) * vec2<f32>(1.3, 1.0) + vec2<f32>(0.15, 0.0))) * smoothstep(0.004, 0.012, near_v);
    // Gate with steps, a guard on each side.
    let roof = y - 0.165 + 0.75 * x;
    let gate_d = max(max(x - 0.070, roof), -y + 0.020);
    let door_d = max(x - 0.030, y - 0.105);
    var gate = smoothstep(0.004, 0.0015, abs(gate_d)) + smoothstep(0.003, 0.001, abs(door_d)) * step(0.02, y);
    gate += smoothstep(0.0025, 0.001, x) * step(door_d, 0.0) * step(0.02, y) + 0.35 * step(gate_d, 0.0) * step(0.0, door_d);
    gate += 0.8 * step(y, 0.020) * step(x, 0.095) * step(0.35, fract(y * 150.0)) * step(0.004, y);
    let o = vec2<f32>(x - 0.128, y - 0.080);
    let round_v = length(o);
    let guard_v = smoothstep(0.004, 0.0015, abs(round_v - 0.040)) + smoothstep(0.62, 0.3, abs(fract(atan2(o.y, o.x) / TAU * 8.0) - 0.5) * 2.0) * smoothstep(0.034, 0.030, round_v) * smoothstep(0.010, 0.014, round_v) + smoothstep(0.008, 0.006, round_v);
    let ink = crown * (trunk + 0.85 * vine + 0.32 * leaf) + (1.0 - crown) * (gate + guard_v * 0.8);
    let flow = 0.60 + 0.60 * vnoise(vec2<f32>(x * 5.0, y * 5.0 - t * 0.35));
    let halo = k.z * 0.60 * exp(-max(d, 0.0) * 6.0) * (1.0 - body) * (0.7 + 0.4 * vnoise(vec2<f32>(atan2(p.x, y - 0.3) * 6.0, t * 0.2)));
    shade = 0.8 * body * (1.0 - crown);
    return vec2<f32>(body * (0.06 + clamp(rim, 0.0, 1.0) * 0.85 + clamp(ink, 0.0, 1.1) * mix(0.35, 0.95, k.y) * flow) + halo, max(body, halo));
}

// ---- Cahaya, cairan, partikel ----
fn caustic(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(3.2, 11.0, k.x) - 250.0;
    var i = p;
    var c = 1.0;
    for (var n = 0; n < 5; n++) {
        let s = t * 0.45 * (1.0 - 3.5 / f32(n + 1)) + 23.0;
        i = p + vec2<f32>(cos(s - i.x) + sin(s + i.y), sin(s - i.y) + cos(s + i.x));
        c += 1.0 / length(vec2<f32>(p.x * 0.005 / sin(i.x + s), p.y * 0.005 / cos(i.y + s)));
    }
    let v = pow(abs(1.17 - pow(c / 5.0, 1.4)), mix(11.0, 4.0, k.y));
    return vec2<f32>(clamp(v, 0.0, 1.0) * mix(0.6, 1.35, k.z), clamp(v, 0.0, 1.0));
}
fn leak(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let w = mix(0.25, 0.9, k.x);
    let x = abs(q.x) / (0.5 * u.view.x / u.view.y);
    let side = q.x > 0.0;
    let n = vnoise(vec2<f32>(q.y * 1.4 + select(3.0, 11.0, side), t * 0.14 + select(0.0, 5.0, side)));
    let m = vnoise(vec2<f32>(q.y * 3.1 - t * 0.12, q.x * 1.5 + t * 0.1));
    let v = smoothstep(1.0 - w * (0.35 + n), 1.12, x) * (0.4 + 0.9 * n) + 0.35 * k.z * exp(-pow((x - 1.0 + w * n) * 5.0, 2.0)) * m;
    shade = smoothstep(0.4, 0.8, m) * k.y;
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}
fn laser(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let fog = 0.45 + 1.0 * fbm(q * 2.6 + vec2<f32>(t * 0.10, t * 0.04));
    var v = 0.0;
    let n = floor(mix(4.0, 14.0, k.x));
    var second = 0.0;
    for (var s = 0; s < 2; s++) {
        let f = f32(s) * 2.0 - 1.0;
        let p = q - vec2<f32>(f * 0.52, 0.56);
        let r = length(p);
        let a = atan2(p.x, -p.y);
        let mid = -f * 0.22 + 0.30 * sin(t * 0.19 + f);
        let open = mix(0.5, 2.1, k.y) * (0.75 + 0.25 * sin(t * 0.13 + f * 2.0));
        let x = clamp(((a - mid) / open + 0.5) * n, 0.5, n - 0.5);
        let c = floor(x) + 0.5;
        let off = abs(a - mid - (c / n - 0.5) * open) * r;
        let b = (smoothstep(0.0042, 0.0006, off) * 1.15 + 0.34 * k.z * exp(-off * 70.0)) * (0.65 + 0.35 * hash(vec2<f32>(c, f), 2.0)) * exp(-r * 0.35) + 0.8 * exp(-r * 26.0);
        // A thin sheet of light between the outer beams.
        v += b + 0.05 * k.z * step(abs(a - mid), open * 0.5) * exp(-r * 1.2);
        if s == 1 { second = b; }
    }
    shade = clamp(second * 3.0, 0.0, 1.0);
    return vec2<f32>(v * fog, clamp(v, 0.0, 1.0));
}
fn sunlens(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let s = vec2<f32>(-0.52 + 0.10 * sin(t * 0.11), -0.27 + 0.05 * cos(t * 0.09));
    let d = q - s;
    let r = length(d);
    let a = atan2(d.y, d.x);
    var v = 0.9 * exp(-r * mix(11.0, 5.0, k.x)) + 0.05 / (r * 14.0 + 0.15) * (0.7 + 0.5 * vnoise(vec2<f32>(a * 7.0, t * 0.2)));
    v += 0.5 * exp(-abs(d.y) * 120.0) * exp(-abs(d.x) * 2.4);
    for (var i = 0; i < 7; i++) {
        let f = f32(i);
        let c = -s * (0.25 + f * 0.32 + 0.15 * hash(vec2<f32>(f, 1.0), 4.0));
        let w = mix(0.03, 0.14, k.y) * (0.4 + hash(vec2<f32>(f, 2.0), 4.0));
        let e = length(q - c);
        v += k.z * 0.22 * (smoothstep(w, w * 0.86, e) * (0.35 + 0.65 * smoothstep(0.0, w, e))) * (0.4 + 0.6 * hash(vec2<f32>(f, 3.0), 4.0));
        shade = max(shade, 0.8 * step(e, w) * step(0.5, fract(f * 0.5)));
    }
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}
fn mesh(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    var p = q * mix(0.7, 2.0, k.x);
    for (var i = 1; i < 4; i++) {
        let f = f32(i);
        p += mix(0.15, 0.55, k.y) / f * vec2<f32>(sin(p.y * 1.9 * f + t * 0.16 + f * 1.7), cos(p.x * 1.6 * f - t * 0.13 + f * 2.9));
    }
    let a = 0.5 + 0.5 * sin(p.x * 2.0 + t * 0.07);
    let b = 0.5 + 0.5 * cos(p.y * 2.4 - p.x * 0.8 - t * 0.09);
    shade = smoothstep(0.35, 0.95, b) * 1.4;
    return vec2<f32>(mix(0.10, mix(0.7, 1.05, k.z), smoothstep(0.05, 0.95, a * 0.65 + b * 0.35)), 1.0);
}
fn paint_h(p: vec2<f32>, t: f32, k: vec3<f32>) -> f32 {
    let a = vec2<f32>(vnoise(p + vec2<f32>(0.0, t * 0.05)), vnoise(p + vec2<f32>(5.2, 1.3 - t * 0.04)));
    let b = vec2<f32>(vnoise(p + 3.4 * k.y * a + vec2<f32>(1.7, 9.2 + t * 0.03)), vnoise(p + 3.4 * k.y * a + vec2<f32>(8.3, 2.8)));
    return vnoise(p * 1.1 + 3.6 * b) * 0.7 + 0.3 * vnoise(p * 2.7 + 5.0 * b);
}
fn paint(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(1.2, 3.6, k.x);
    let h = paint_h(p, t, k);
    let e = 0.018;
    let n = normalize(vec3<f32>(h - paint_h(p + vec2<f32>(e, 0.0), t, k), h - paint_h(p + vec2<f32>(0.0, e), t, k), e * 1.5));
    let gloss = pow(max(dot(n, normalize(vec3<f32>(-0.45, -0.6, 0.66))), 0.0), 18.0);
    shade = smoothstep(0.45, 0.75, h) * 1.3;
    return vec2<f32>(0.10 + 0.55 * smoothstep(0.2, 0.8, h) * (0.35 + 0.65 * max(dot(n, normalize(vec3<f32>(-0.4, -0.7, 0.6))), 0.0)) + gloss * k.z * 0.9, 1.0);
}
fn fibres(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let bend_y = 0.34 * (vnoise(q * vec2<f32>(1.1, 0.8) + vec2<f32>(t * 0.05, 0.0)) - 0.5) + 0.12 * sin(q.x * 2.2 + t * 0.12);
    let y = q.y + bend_y * mix(0.4, 1.8, k.y);
    var v = 0.0;
    for (var i = 0; i < 3; i++) {
        let f = f32(i);
        let n = mix(40.0, 150.0, k.x) * (1.0 + 0.6 * f);
        let line = pow(vnoise(vec2<f32>(q.x * (0.8 + f) - t * (0.10 + 0.06 * f), y * n)), 5.0);
        v += line * (0.9 - 0.2 * f);
    }
    let body = exp(-pow(y / mix(0.10, 0.5, k.z), 2.0));
    let run = 0.55 + 0.9 * smoothstep(0.55, 0.95, vnoise(vec2<f32>(q.x * 1.3 - t * 0.35, y * 12.0)));
    return vec2<f32>(v * body * run * 1.7, clamp(v * body, 0.0, 1.0));
}
fn oil(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let p = q * mix(0.9, 2.6, k.x);
    let w = vec2<f32>(fbm(p + vec2<f32>(t * 0.04, 0.0)), fbm(p + vec2<f32>(4.0, -t * 0.035)));
    let h = fbm(p * 0.8 + 1.9 * w);
    let a = h * mix(12.0, 44.0, k.y);
    shade = 1.1 * (0.5 + 0.5 * sin(a * 0.63 + 1.0));
    return vec2<f32>(0.06 + 0.58 * pow(0.5 + 0.5 * sin(a), 1.3) + k.z * 0.55 * pow(0.5 + 0.5 * sin(a), 16.0), 1.0);
}
fn whirl(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    let e = q * vec2<f32>(0.78, 1.25);
    let r = length(e) + 0.001;
    let a = atan2(e.y, e.x) / TAU;
    var v = 0.0;
    for (var i = 0; i < 5; i++) {
        let f = f32(i);
        let n = 40.0 + 16.0 * f;
        let ly = log(r) * (5.0 + 1.7 * f) + f * 3.3;
        let row = floor(ly);
        // Inner rings run faster than the outer ones.
        let ring_r = exp((row + 0.5 - f * 3.3) / (5.0 + 1.7 * f));
        let x = (a + t * 0.010 / (ring_r + 0.12) + 0.13 * row * k.y) * n;
        let xi = floor(x) - n * floor(floor(x) / n);
        let c = vec2<f32>(xi, row);
        if hash(c, f + seed * 9.0) > mix(0.25, 0.95, k.x) { continue; }
        let o = vec2<f32>(fract(x) - 0.5, fract(ly) - 0.5) - (vec2<f32>(hash(c, f + 1.0), hash(c, f + 2.0)) - 0.5) * 0.6;
        let s = mix(0.07, 0.24, k.z) * (0.35 + 0.65 * hash(c, f + 3.0));
        let d = length(o * vec2<f32>(0.42, 1.0));
        v += smoothstep(s, s * 0.2, d) * (0.5 + 0.9 * pow(hash(c, f + 4.0), 2.0)) * (0.65 + 0.35 * sin(t * 0.8 + hash(c, f + 5.0) * TAU));
    }
    let arms = 0.5 + 0.5 * cos((a * 2.0 - log(r) * 0.45 + t * 0.012) * TAU);
    v *= smoothstep(0.02, 0.16, r) * smoothstep(1.4, 0.4, r) * (0.55 + 0.75 * arms);
    return vec2<f32>(v + 0.42 * exp(-r * 6.0) + 0.10 * arms * exp(-r * 2.4), clamp(v, 0.0, 1.0));
}
fn lantern(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = 0.0;
    var cover = 0.0;
    for (var i = 0; i < 4; i++) {
        let f = f32(i);
        let n = mix(9.0, 2.6, f / 3.0) * mix(1.35, 0.75, k.y);
        var p = q * n + vec2<f32>(0.25 * sin(t * 0.10 + f * 2.0) + f * 3.7, t * (0.10 + 0.03 * f));
        let c = floor(p);
        if hash(c, 20.0 + f + seed * 7.0) > mix(0.18, 0.75, k.x) { continue; }
        p = p - c - 0.5 - (vec2<f32>(hash(c, 21.0 + f), hash(c, 22.0 + f)) - 0.5) * 0.45;
        p = rot(p, 0.10 * sin(t * 0.5 + hash(c, 23.0) * TAU));
        let h = clamp((p.y + 0.17) / 0.34, 0.0, 1.0);
        let w = 0.125 * (0.78 + 0.32 * sin(h * 2.4 + 0.35));
        let d = max(abs(p.x) - w, abs(p.y) - 0.17);
        let b = smoothstep(0.012, -0.012, d);
        let near = 0.35 + 0.22 * f;
        let fire = mix(0.35, 1.15, h * h) * (0.88 + 0.12 * sin(t * 3.0 + hash(c, 24.0) * TAU)) * (1.0 - 0.18 * smoothstep(0.02, 0.0, abs(abs(p.x) - w * 0.5)));
        v = mix(v, fire * near, b) + k.z * 0.24 * near * exp(-length(p - vec2<f32>(0.0, 0.05)) * 7.0) * (1.0 - b);
        cover = max(cover, b);
    }
    return vec2<f32>(v, clamp(cover + v, 0.0, 1.0));
}
fn firework(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = 0.0;
    let n = floor(mix(2.0, 6.5, k.x));
    for (var i = 0; i < 6; i++) {
        let f = f32(i);
        if f >= n { break; }
        let life = t * 0.16 + f * 0.373 + seed;
        let c = vec2<f32>(floor(life), f);
        let a = fract(life);
        let at = vec2<f32>((hash(c, 31.0) - 0.5) * 1.35, -0.30 + 0.34 * hash(c, 32.0));
        let p = q - at - vec2<f32>(0.0, 0.22 * a * a);
        let r = length(p);
        let rays_n = 22.0 + floor(14.0 * hash(c, 33.0));
        let ang = atan2(p.y, p.x) / TAU * rays_n;
        let id = floor(ang);
        let reach = mix(0.14, 0.42, k.y) * (0.7 + 0.5 * hash(c, 34.0)) * (1.0 - exp(-a * 5.0)) * (0.72 + 0.28 * hash(vec2<f32>(id, f + c.x), 35.0));
        let off = (fract(ang) - 0.5) / rays_n * TAU * r;
        let tail = smoothstep(reach * 0.35, reach, r) * smoothstep(reach + 0.006, reach, r);
        let spark = exp(-length(vec2<f32>(off, r - reach)) * 170.0) * 1.6;
        let fade = pow(1.0 - a, 1.6) * smoothstep(0.0, 0.02, a);
        v += (tail * smoothstep(0.004, 0.0008, abs(off)) * 0.75 + spark + 0.9 * k.z * exp(-r * 9.0) * exp(-a * 9.0)) * fade * 1.4;
        shade = max(shade, step(0.5, hash(c, 36.0)) * step(r, reach + 0.03));
    }
    return vec2<f32>(v, clamp(v, 0.0, 1.0));
}
fn petals(q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32) -> vec2<f32> {
    var v = 0.0;
    var cover = 0.0;
    for (var i = 0; i < 4; i++) {
        let f = f32(i);
        let n = mix(8.0, 2.4, f / 3.0) * mix(1.3, 0.75, k.y);
        var p = q * n + vec2<f32>(-t * 0.16 + 0.4 * sin(t * 0.2 + f), -t * mix(0.08, 0.45, k.z) * (0.7 + 0.2 * f)) + f * 5.1;
        let c = floor(p);
        if hash(c, 40.0 + f + seed * 7.0) > mix(0.15, 0.8, k.x) { continue; }
        p = p - c - 0.5 - (vec2<f32>(hash(c, 41.0), hash(c, 42.0)) - 0.5) * 0.5;
        p = rot(p, t * (0.3 + 0.5 * hash(c, 43.0)) + hash(c, 44.0) * TAU);
        let flip = 0.35 + 0.65 * abs(sin(t * 0.55 + hash(c, 45.0) * TAU));
        let e = vec2<f32>(p.x / flip, p.y) / 0.15;
        let d = length(vec2<f32>(e.x * 1.25, e.y - 0.35 * abs(e.x))) - 1.0 + 0.30 * smoothstep(0.25, 0.0, abs(e.x)) * step(0.0, e.y);
        let soft_edge = mix(0.30, 0.05, abs(f - 2.0) * -0.5 + 1.0);
        let b = smoothstep(soft_edge, -soft_edge, d);
        v = mix(v, (0.35 + 0.55 * flip) * (0.8 + 0.35 * e.y) * (0.45 + 0.2 * f), b);
        cover = max(cover, b);
    }
    return vec2<f32>(v, cover);
}

// ---- Alam ----
fn pines(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let mist = fbm(q * vec2<f32>(1.3, 3.0) + vec2<f32>(t * 0.05, 0.0));
    var v = k.z * 0.95 * exp(-length((q - vec2<f32>(0.18, -0.20)) * vec2<f32>(0.9, 1.1)) * 2.5) + 0.12 + 0.10 * k.z;
    for (var i = 0; i < 6; i++) {
        let f = f32(i);
        let near = f / 5.0;
        let ground = 0.06 + 0.10 * f + 0.10 * (vnoise(vec2<f32>(q.x * 1.3 + f * 9.0, 2.0)) - 0.5);
        let gap = mix(0.045, 0.21, near * near) * mix(1.5, 0.75, k.x);
        var tree = smoothstep(-0.002, 0.002, q.y - ground);
        for (var j = -1; j < 2; j++) {
            let c = floor(q.x / gap) + f32(j);
            let r = hash(vec2<f32>(c, f), 50.0);
            let h = gap * mix(1.6, 4.2, k.y) * (0.6 + 0.8 * r);
            let y = (q.y - ground - 0.02 + h) / h; // 0 tip, 1 foot
            if y < 0.0 || y > 1.2 { continue; }
            let x = abs(q.x - (c + 0.5 + 0.7 * (r - 0.5)) * gap + 0.012 * h * sin(t * 0.6 + r * 9.0) * (1.0 - y));
            // Drooping branches: teeth that widen toward the foot.
            let rows = 9.0 + floor(5.0 * r);
            let cut = fract(y * rows + 0.55 * x / (gap * 0.4));
            let w = h * 0.20 * pow(y, 0.9) * (0.52 + 0.48 * cut) + 0.002 * y;
            tree = max(tree, smoothstep(0.0018, -0.0018, x - w));
        }
        let glow = (1.0 - near) * (0.30 + 0.34 * k.z) * (0.75 + 0.5 * mist);
        let low_fog = 0.42 * (1.0 - near * 0.85) * mist * smoothstep(-0.10, 0.14, q.y - ground);
        v = mix(v, 0.012 + glow * 0.72 + low_fog, tree);
    }
    return vec2<f32>(v, 1.0);
}
fn wheat(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let sun = vec2<f32>(-0.12, -0.10);
    let back = exp(-length((q - sun) * vec2<f32>(0.75, 1.15)) * 2.4);
    var v = k.z * (1.05 * back + 0.16 * smoothstep(0.4, -0.5, q.y)) + 0.05;
    for (var i = 0; i < 7; i++) {
        let f = f32(i);
        let near = f / 6.0;
        let s = mix(0.22, 1.55, near * near);
        let gap = 0.046 * s * mix(1.5, 0.8, k.x);
        let gust = vnoise(vec2<f32>(q.x * 1.1 - t * 0.28 + f, f * 2.0));
        let top = 0.03 + 0.035 * f - 0.02 * near;
        let lift = clamp((0.62 - q.y) / 0.6, 0.0, 1.0);
        let x = (q.x + (gust - 0.35) * mix(0.03, 0.26, k.y) * s * lift * lift) / gap + f * 0.37;
        var g = 0.0;
        var tone = 0.0;
        for (var j = -1; j < 2; j++) {
            let c = floor(x) + f32(j);
            let r = hash(vec2<f32>(c, f), 60.0);
            let o = (x - c - 0.5 - (r - 0.5) * 0.7) * gap / s;
            let z = (q.y - top - (0.09 * r + 0.03 * gust) * s) / s;
            let a = abs(o + (r - 0.5) * 0.22 * (0.2 - z));
            let w = 0.0118 * sqrt(max(sin(clamp(z / 0.17, 0.0, 1.0) * 3.1416), 0.0)) * (0.62 + 0.38 * abs(sin((z - a * 1.6) * 150.0)));
            let ear = smoothstep(0.0016 / s, -0.0016 / s, a - w) * step(0.0, z) * step(z, 0.17);
            let awn = smoothstep(0.0016, 0.0005, abs(a - 0.004 - 0.16 * max(0.06 - z, 0.0))) * step(-0.085, z) * step(z, 0.06) * 0.55;
            let stalk = smoothstep(0.0034, 0.0018, a) * step(0.16, z);
            let here = max(ear, max(awn, stalk * 0.85));
            if here > g { g = here; tone = (0.55 + 0.45 * r) * (0.45 + 0.85 * ear * pow(abs(sin((z - a * 1.6) * 150.0)), 1.5)); }
        }
        let deep = smoothstep(0.0, 0.45, (q.y - top) / s);
        v = mix(v, v * 0.45, smoothstep(0.0, 0.5, (q.y - top) / max(s, 0.5)) * 0.5);
        v = mix(v, (0.12 + 1.75 * k.z * exp(-length((q - sun) * vec2<f32>(0.7, 0.9)) * 1.7)) * tone * mix(1.0, 0.35, deep) * mix(0.75, 1.0, near), g);
    }
    return vec2<f32>(v, 1.0);
}
fn deepsea(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let down = q.y + 0.5;
    let g = q - vec2<f32>(0.10, -0.95);
    let a = atan2(g.x, g.y);
    let shaft = pow(vnoise(vec2<f32>(a * mix(10.0, 30.0, k.x) + t * 0.05, t * 0.11)) * 0.6 + 0.4 * vnoise(vec2<f32>(a * 41.0 - t * 0.07, t * 0.16)), 2.2);
    let roof = pow(vnoise(vec2<f32>(q.x * 5.0 / (down * 2.2 + 0.25) + t * 0.2, 2.6 / (down * 2.2 + 0.25) + t * 0.3)), 3.0) * exp(-down * 7.0);
    let v = (0.10 + 0.42 * exp(-down * 2.2)) * k.z * 1.2 + shaft * exp(-down * mix(3.4, 1.0, k.y)) * 1.15 + roof * 0.9;
    let dust = specks(q * 9.0 + vec2<f32>(t * 0.05, -t * 0.09), 0.30, 0.07, 0.8, 61.0, 0.6) * 0.30;
    return vec2<f32>(v + dust * exp(-down), 1.0);
}
fn moon(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let big = mix(0.07, 0.30, k.x);
    let p = (q - vec2<f32>(0.0, -0.08)) / big;
    let r = length(p);
    let disc = smoothstep(1.0, 0.985, r);
    let z = sqrt(max(1.0 - r * r, 0.0));
    let sea = smoothstep(0.42, 0.68, fbm(p * 1.5 + 4.0)) * 0.38 + 0.14 * vnoise(p * 9.0);
    var v = disc * (0.98 - sea) * (0.55 + 0.45 * z);
    v += k.y * (0.55 * exp(-max(r - 1.0, 0.0) * 2.0) + 0.22 * exp(-max(r - 1.0, 0.0) * 0.55)) * (1.0 - disc);
    let c = smoothstep(0.42, 0.85, fbm(q * vec2<f32>(1.5, 4.6) + vec2<f32>(t * 0.05, 3.0)));
    let lit = 0.10 + 0.75 * exp(-max(r - 0.2, 0.0) * 0.75) * k.y;
    v = mix(v, lit * c, c * k.z * 0.85);
    return vec2<f32>(v, clamp(disc + v, 0.0, 1.0));
}
fn falls(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let w = mix(0.18, 1.1, k.x);
    let x = q.x + 0.03 * (vnoise(vec2<f32>(q.y * 3.0, 1.0)) - 0.5);
    let run = vec2<f32>(x * 26.0, q.y * 1.7 - t * 0.75);
    let s = vnoise(run) * 0.45 + 0.35 * vnoise(run * vec2<f32>(2.3, 1.6)) + 0.25 * vnoise(run * vec2<f32>(5.1, 2.4));
    let body = smoothstep(w, w * 0.62, abs(x) + 0.10 * (vnoise(vec2<f32>(x * 14.0, q.y * 3.0 - t)) - 0.5));
    let steam = fbm(q * vec2<f32>(2.4, 3.4) + vec2<f32>(t * 0.05, t * 0.16)) * smoothstep(-0.12 - 0.3 * k.y, 0.52, q.y);
    let v = body * pow(s, 1.7) * 1.35 * mix(0.6, 1.15, k.z) + steam * k.y * 1.15 + 0.10 * k.z * exp(-abs(q.x) * 2.0);
    return vec2<f32>(v, clamp(body + steam, 0.0, 1.0));
}

// ---- Simbol ----
fn sign_light(d: f32, q: vec2<f32>, t: f32, glow: f32) -> vec2<f32> {
    let body = smoothstep(0.002, -0.002, d);
    let ray = 0.7 + 0.5 * vnoise(vec2<f32>(atan2(q.x, q.y) * 7.0, t * 0.16));
    let g = glow * (0.50 * exp(-max(d, 0.0) * 13.0) + 0.24 * exp(-max(d, 0.0) * 3.2) * ray);
    let rim = 0.25 * smoothstep(0.012, 0.0, abs(d + 0.006));
    return vec2<f32>(body * (0.86 + rim) + g * (1.0 - body), clamp(body + g, 0.0, 1.0));
}
fn poly(p: vec2<f32>) -> f32 {
    var v = array<vec2<f32>, 40>(vec2<f32>(0.000, -0.345), vec2<f32>(0.035, -0.350), vec2<f32>(0.070, -0.332), vec2<f32>(0.098, -0.300), vec2<f32>(0.072, -0.225), vec2<f32>(0.048, -0.160), vec2<f32>(0.052, -0.125), vec2<f32>(0.078, -0.108), vec2<f32>(0.125, -0.170), vec2<f32>(0.135, -0.125), vec2<f32>(0.190, -0.212), vec2<f32>(0.195, -0.155), vec2<f32>(0.262, -0.260), vec2<f32>(0.262, -0.190), vec2<f32>(0.340, -0.302), vec2<f32>(0.332, -0.222), vec2<f32>(0.415, -0.330), vec2<f32>(0.398, -0.245), vec2<f32>(0.488, -0.340), vec2<f32>(0.486, -0.300), vec2<f32>(0.468, -0.245), vec2<f32>(0.438, -0.185), vec2<f32>(0.396, -0.128), vec2<f32>(0.342, -0.078), vec2<f32>(0.280, -0.038), vec2<f32>(0.215, -0.008), vec2<f32>(0.150, 0.018), vec2<f32>(0.100, 0.045), vec2<f32>(0.070, 0.078), vec2<f32>(0.054, 0.115), vec2<f32>(0.046, 0.150), vec2<f32>(0.045, 0.180), vec2<f32>(0.046, 0.205), vec2<f32>(0.038, 0.226), vec2<f32>(0.024, 0.240), vec2<f32>(0.012, 0.250), vec2<f32>(0.006, 0.266), vec2<f32>(0.000, 0.284), vec2<f32>(-0.020, 0.284), vec2<f32>(-0.020, -0.345));
    var d = 9.0;
    var s = 1.0;
    var j = 39;
    for (var i = 0; i < 40; i++) {
        let e = v[j] - v[i];
        let w = p - v[i];
        let b = w - e * clamp(dot(w, e) / dot(e, e), 0.0, 1.0);
        d = min(d, dot(b, b));
        let c = vec3<bool>((p.y >= v[i].y), (p.y < v[j].y), (e.x * w.y > e.y * w.x));
        if all(c) || all(!c) { s = -s; }
        j = i;
    }
    return s * sqrt(d);
}
fn dove(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let s = mix(0.55, 1.45, k.x);
    var p = vec2<f32>(abs(q.x), q.y - 0.02 + 0.012 * sin(t * 0.7)) / s;
    p.y += 0.36 * mix(0.2, 1.6, k.y) * sin(t * 0.7 + 0.6) * max(p.x - 0.06, 0.0) * max(p.x - 0.06, 0.0);
    let far = length(p - vec2<f32>(0.0, -0.05));
    var d = far - 0.52;
    var line = 0.0;
    if d < 0.12 {
        d = poly(p) - 0.004;
        // Feathers: a line from every notch toward the front edge of the wing.
        var notch = array<vec4<f32>, 5>(vec4<f32>(0.135, -0.125, 0.120, -0.030), vec4<f32>(0.195, -0.155, 0.190, -0.050), vec4<f32>(0.262, -0.190, 0.262, -0.080), vec4<f32>(0.332, -0.222, 0.340, -0.125), vec4<f32>(0.398, -0.245, 0.412, -0.180));
        for (var i = 0; i < 5; i++) { line = max(line, smoothstep(0.0038, 0.0012, seg(p, notch[i].xy, notch[i].zw))); }
        line = max(line, smoothstep(0.0032, 0.001, seg(p, vec2<f32>(0.040, -0.300), vec2<f32>(0.018, -0.170))));
        line = max(line, smoothstep(0.0040, 0.002, length(p - vec2<f32>(0.021, 0.205))) * 1.2);
    }
    let v = sign_light(d * s, q, t, k.z);
    return vec2<f32>(v.x - 0.55 * line * step(d, 0.0), v.y);
}
fn fish(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let s = mix(0.45, 1.3, k.x);
    let p = q / s + vec2<f32>(0.04, 0.0);
    let y = abs(p.y);
    // Two arcs that cross at the tail and run on a little.
    let a = abs(length(vec2<f32>(p.x + 0.03, y + 0.29)) - 0.42);
    let b = select(9.0, max(abs(length(vec2<f32>(p.x + 0.03, y - 0.29)) - 0.42), y - 0.125), p.x > 0.1);
    let d = min(a, b) - mix(0.006, 0.028, k.y);
    let run = 0.75 + 0.45 * smoothstep(0.35, 0.8, vnoise(vec2<f32>(p.x * 3.0 - t * 0.5, 1.0)));
    let v = sign_light(d * s, q, t, k.z);
    return vec2<f32>(v.x * run, v.y);
}
fn frond(p_in: vec2<f32>, t: f32, k: vec3<f32>, r: f32) -> vec2<f32> {
    let x = p_in.x;
    if x < -0.02 || x > 1.05 { return vec2<f32>(0.0); }
    let y = p_in.y - 0.34 * x * x + 0.02 - 0.05 * sin(t * 0.45 + r * 6.0) * x;
    let along = clamp(x / 0.98, 0.0, 1.0);
    let ay = abs(y);
    let n = mix(11.0, 30.0, k.x);
    let c = (x - ay * (0.75 + 2.4 * ay)) * n;
    let id = floor(c);
    let h = hash(vec2<f32>(id, select(0.0, 1.0, y > 0.0)), 90.0 + r * 10.0);
    let reach = mix(0.14, 0.34, k.y) * (0.82 + 0.28 * h) * pow(sin(clamp((id + 0.5) / n * 0.86 + 0.13, 0.0, 1.0) * 3.1416), 0.7) + 0.004;
    let u_l = ay / reach;
    let f = abs(fract(c) - 0.5);
    let w = 0.40 * smoothstep(0.0, 0.10, u_l) * pow(max(1.0 - u_l, 0.0), 0.75);
    let leaf = smoothstep(0.05, -0.05, f - w) * step(u_l, 1.0);
    let rib = smoothstep(0.0055, 0.0025, ay) * step(0.0, x) * step(x, 0.99);
    return vec2<f32>(max(leaf * (0.34 + 0.34 * h + 0.55 * smoothstep(0.06, 0.0, f) * (1.0 - u_l) + 0.16 * step(y, 0.0)), rib * 0.95), max(leaf, rib) * smoothstep(0.0, 0.03, along + 0.01));
}
fn palm(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    var v = 0.10 * k.z * exp(-length(q) * 1.6);
    var cover = 0.0;
    let half_w = 0.5 * u.view.x / u.view.y;
    for (var i = 0; i < 6; i++) {
        let f = f32(i);
        let right = f - 2.0 * floor(f * 0.5);
        let p = vec2<f32>(select(q.x, -q.x, right > 0.5) + half_w + 0.06, q.y - 0.56 + 0.06 * f);
        let a = -0.32 - 0.36 * floor(f * 0.5) + 0.03 * sin(t * 0.25 + f);
        let l = frond(rot(p, -a) / 0.95, t, k, f * 0.17);
        let near = 0.45 + 0.11 * f;
        v = mix(v, l.x * near * mix(0.7, 1.35, k.z), l.y);
        cover = max(cover, l.y);
    }
    return vec2<f32>(v, clamp(cover + v, 0.0, 1.0));
}
fn cup_w(y: f32) -> f32 {
    let h = (y + 0.045) / 0.155;
    let bowl = select(0.0, 0.112 * sqrt(max(1.0 - max(h, 0.0) * max(h, 0.0), 0.0)) * (1.0 + 0.05 * smoothstep(0.3, 0.0, h)), h < 1.0);
    let stem = 0.0125 + 0.021 * exp(-pow((y - 0.150) * 60.0, 2.0)) + 0.070 * pow(smoothstep(0.165, 0.262, y), 2.4);
    return max(bowl, stem);
}
fn chalice(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let s = mix(0.7, 1.55, k.x);
    let p = vec2<f32>(q.x, q.y - 0.02 * s) / s;
    let x = abs(p.x);
    let y = p.y;
    let w = max(cup_w(clamp(y, -0.045, 0.262)), step(0.252, y) * 0.086);
    let d = max((x - w) * 0.8, max(-0.045 - y, y - 0.268));
    let n = p.x / max(w, 0.001);
    let round_v = 0.16 + 0.95 * exp(-pow((n + 0.48) * 4.2, 2.0)) + 0.40 * exp(-pow((n - 0.62) * 5.5, 2.0)) + 0.35 * smoothstep(0.80, 1.0, abs(n));
    let ring_v = smoothstep(0.0035, 0.001, abs(y + 0.032)) * 0.5 + smoothstep(0.003, 0.001, abs(y - 0.254)) * 0.5;
    let bread = length(p - vec2<f32>(0.0, -0.172 + 0.004 * sin(t * 0.6))) - 0.086;
    let by = y + 0.172 - 0.004 * sin(t * 0.6);
    let mark = min(max(x - 0.0045, abs(by) - 0.050), max(abs(by + 0.014) - 0.0045, x - 0.032));
    let lit_v = sign_light(min(d + 0.02, bread) * s, q + vec2<f32>(0.0, 0.15 * s), t, k.z);
    let cup = smoothstep(0.002, -0.002, d);
    let host = smoothstep(0.002, -0.002, bread);
    var v = mix(lit_v.x * (1.0 - host), (round_v + ring_v) * mix(0.55, 0.95, k.y), cup);
    v = mix(v, 0.98 - 0.50 * smoothstep(0.002, -0.002, mark) - 0.16 * smoothstep(0.008, 0.002, abs(bread + 0.012)), host);
    shade = 0.6 * cup;
    return vec2<f32>(v, max(lit_v.y, max(cup, host)));
}
fn thorns(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let s = mix(0.55, 1.35, k.x);
    let p = rot(q, 0.0) / s * vec2<f32>(1.0, 1.28);
    let r = length(p);
    let a = atan2(p.y, p.x) + 0.02 * t;
    var d = 9.0;
    var top = 0.0;
    for (var i = 0; i < 4; i++) {
        let f = f32(i);
        let ring_r = 0.285 + 0.024 * sin(a * (5.0 + f) + f * 1.9) + 0.010 * sin(a * 13.0 + f * 4.0);
        let e = abs(r - ring_r) - mix(0.006, 0.014, k.y);
        if e < d { d = e; top = 0.55 + 0.45 * cos((r - ring_r) * 130.0) * (0.75 + 0.25 * sin(a * (5.0 + f) + f)); }
        let n = 11.0 + f * 2.0;
        let x = a / TAU * n + f * 0.31;
        let id = floor(x);
        let h = hash(vec2<f32>(id - n * floor(id / n), f), 70.0);
        let side = select(-1.0, 1.0, h > 0.42);
        let o = vec2<f32>((fract(x) - 0.5) / n * TAU * r, (r - ring_r) * side);
        let spike = max(-o.y, abs(o.x - o.y * 0.45 * (h - 0.5) * 2.0) - 0.0085 * (1.0 - o.y / (0.050 + 0.035 * h)));
        if spike < d { d = spike; top = 0.8; }
    }
    let body = smoothstep(0.002, -0.002, d * s);
    let g = k.z * (0.40 * exp(-max(d, 0.0) * 15.0) + 0.24 * exp(-abs(r - 0.285) * 4.0));
    return vec2<f32>(body * top * 0.95 + g * (1.0 - body * 0.7), clamp(body + g, 0.0, 1.0));
}
fn anchor(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let s = mix(0.5, 1.25, k.x);
    let p = rot(q, 0.06 * sin(t * 0.3)) / s;
    let x = abs(p.x);
    let w = mix(0.008, 0.024, k.y);
    var d = abs(length(p - vec2<f32>(0.0, -0.255)) - 0.045) - w;
    d = min(d, seg(p, vec2<f32>(0.0, -0.205), vec2<f32>(0.0, 0.265)) - w * 1.25);
    d = min(d, seg(vec2<f32>(x, p.y), vec2<f32>(0.0, -0.135), vec2<f32>(0.115, -0.135)) - w);
    let c = vec2<f32>(x, p.y - 0.045);
    let a = atan2(c.x, c.y);
    d = min(d, select(abs(length(c) - 0.215) - w * 1.2, length(c - 0.215 * vec2<f32>(sin(1.30), cos(1.30))) - w, a > 1.30));
    let tip = c - 0.215 * vec2<f32>(sin(1.30), cos(1.30));
    let f = rot(tip, -0.35);
    d = min(d, max(abs(f.x) - 0.050 * clamp((f.y + 0.075) / 0.095, 0.0, 1.0), max(f.y - 0.022, -f.y - 0.075)));
    return sign_light(d * s, q, t, k.z);
}
fn alpha_omega(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let s = mix(0.55, 1.25, k.x);
    let w = mix(0.008, 0.026, k.y);
    let a = q / s + vec2<f32>(0.215, 0.0);
    let ax = vec2<f32>(abs(a.x), a.y);
    var d = seg(ax, vec2<f32>(0.0, -0.165), vec2<f32>(0.128, 0.165)) - w;
    d = min(d, seg(ax, vec2<f32>(0.0, 0.055), vec2<f32>(0.080, 0.055)) - w * 0.8);
    let o = q / s - vec2<f32>(0.215, 0.0);
    let ox = vec2<f32>(abs(o.x), o.y);
    let e = ox - vec2<f32>(0.0, -0.030);
    let ang = atan2(e.x, -e.y);
    let foot = 0.135 * vec2<f32>(sin(2.55), -cos(2.55)) + vec2<f32>(0.0, -0.030);
    d = min(d, select(abs(length(e) - 0.135) - w, length(ox - foot) - w, ang > 2.55));
    d = min(d, seg(ox, foot, vec2<f32>(foot.x, 0.165)) - w);
    d = min(d, seg(ox, vec2<f32>(foot.x, 0.165), vec2<f32>(0.145, 0.165)) - w);
    return sign_light(d * s, q, t, k.z);
}

// ---- Angkasa ----
fn planet(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let big = mix(0.16, 0.62, k.x);
    let c = vec2<f32>(0.0, 0.10 + 0.55 * big);
    let p = (q - c) / big;
    let r = length(p);
    let light = normalize(vec3<f32>(-0.45, -0.75, 0.25));
    let disc = smoothstep(1.003, 0.997, r);
    let n = vec3<f32>(p, sqrt(max(1.0 - r * r, 0.0)));
    let tex = rot(p, 0.35);
    let land = fbm(vec2<f32>(asin(clamp(tex.x / sqrt(max(1.0 - tex.y * tex.y, 0.02)), -1.0, 1.0)) * 1.5 + t * 0.03, tex.y * mix(2.0, 9.0, k.y)) * 1.6);
    let day = smoothstep(-0.08, 0.75, dot(n, light));
    let rim = pow(1.0 - n.z, 3.2) * smoothstep(-0.5, 0.5, dot(n, light));
    let air = exp(-max(r - 1.0, 0.0) * 13.0) * smoothstep(-0.55, 0.9, dot(normalize(p), normalize(light.xy)));
    shade = smoothstep(0.45, 0.65, land) * disc;
    return vec2<f32>(disc * (day * (0.20 + 0.75 * land) + rim * 1.25 * k.z + 0.012) + (1.0 - disc) * air * k.z * 0.95, clamp(disc + air, 0.0, 1.0));
}
fn eclipse(q: vec2<f32>, t: f32, k: vec3<f32>) -> vec2<f32> {
    let big = mix(0.10, 0.34, k.x);
    let r = length(q) / big;
    let a = atan2(q.y, q.x);
    let ray = 0.35 + 0.65 * vnoise(vec2<f32>(cos(a) * 3.0 + 4.0, sin(a) * 3.0 + t * 0.07)) + 0.55 * (vnoise(vec2<f32>(cos(a) * 11.0, sin(a) * 11.0 - t * 0.10)) - 0.5);
    let out = max(r - 1.0, 0.0);
    let v = smoothstep(0.985, 1.01, r) * (1.15 * exp(-out * 22.0) + 0.85 * ray * exp(-out * mix(5.0, 1.1, k.y)) + 0.10 * exp(-out * 0.6));
    let gem_a = a + 0.7;
    let spark = k.z * 1.4 * exp(-length(q / big - 1.0 * vec2<f32>(cos(-0.7), sin(-0.7))) * mix(16.0, 6.0, k.z)) * (1.0 + 0.0 * gem_a);
    return vec2<f32>(v + spark, 1.0);
}

// ---- Gambar dan teks milik sendiri ----
// The smaller copy of a picture that fits the size it is shown at.
fn less(high: u32, rows: f32) -> f32 { return max(log2(f32(high) * rows / u.view.y), 0.0); }
fn high_of(n: f32) -> u32 {
    if n < 0.5 { return textureDimensions(tex_a, 0).y; }
    if n < 1.5 { return textureDimensions(tex_b, 0).y; }
    return textureDimensions(tex_c, 0).y;
}
fn picture(q: vec2<f32>, t: f32, k: vec3<f32>, pic: vec2<f32>) -> vec2<f32> {
    if pic.y <= 0.0 { return vec2<f32>(0.0, 0.0); }
    let grow = 1.0 + 0.22 * k.y * (0.5 - 0.5 * cos(t * 0.09));
    let p = q / grow + 0.05 * k.y * vec2<f32>(sin(t * 0.06), cos(t * 0.05));
    let uv = p / vec2<f32>(pic.y, 1.0) + 0.5;
    var c = vec4<f32>(0.0);
    c = slot(pic.x, uv, less(high_of(pic.x), 1.0));
    let d = min(min(uv.x, 1.0 - uv.x) * pic.y, min(uv.y, 1.0 - uv.y));
    let a = c.a * smoothstep(0.0, 0.002 + 0.35 * k.z, d);
    let lin = c.rgb * (c.rgb * (c.rgb * 0.305306011 + 0.682171111) + 0.012522878);
    own = vec4<f32>(lin * a, k.x);
    return vec2<f32>(dot(lin, vec3<f32>(0.2126, 0.7152, 0.0722)) * a * 1.25, a);
}
fn letters(q: vec2<f32>, t: f32, k: vec3<f32>, pic: vec2<f32>) -> vec2<f32> {
    if pic.y <= 0.0 { return vec2<f32>(0.0, 0.0); }
    let rows = floor(mix(1.0, 7.99, k.x));
    var uv = q;
    var fade = 1.0;
    if rows > 1.0 {
        let h = 1.0 / rows;
        let row = floor(q.y / h + 0.5 * rows);
        let dir = 1.0 - 2.0 * (row - 2.0 * floor(row * 0.5));
        uv = vec2<f32>((q.x + dir * t * 0.035) / (pic.y * h) + row * 0.37, (q.y + 0.5) / h - row);
        uv = vec2<f32>(fract(uv.x), clamp(uv.y, 0.0, 1.0));
        fade = 0.35 + 0.65 * hash(vec2<f32>(row, 3.0), 80.0);
    } else {
        let h = min(0.62, 1.45 / pic.y);
        uv = q / vec2<f32>(pic.y * h, h) + 0.5;
        if any(uv < vec2<f32>(0.0)) || any(uv > vec2<f32>(1.0)) { return vec2<f32>(0.0, 0.0); }
    }
    var c = vec4<f32>(0.0);
    c = slot(pic.x, uv, less(high_of(pic.x), rows));
    let a = mix(c.r, c.g, smoothstep(0.35, 0.65, k.y));
    let sweep = exp(-pow((q.x + 0.45 * q.y - (fract(t * 0.06) - 0.5) * 3.4) * 3.0, 2.0));
    return vec2<f32>(a * (0.62 * fade + 0.9 * k.z * sweep), a);
}

// A realistic object, rendered beforehand with one picture for each light (render/kit.py). Nine parts in one atlas:
// colour, shape, nearness | light from the left, right, top | from behind, all around, its own.
fn part_of(slot_: f32, uv: vec2<f32>, x: f32, y: f32, px: vec2<f32>, lod: f32) -> vec3<f32> {
    let edge = px * 1.5 * exp2(lod);
    return slot(slot_, (vec2<f32>(x, y) + clamp(uv, edge, 1.0 - edge)) / 3.0, lod).rgb;
}
fn real(q: vec2<f32>, t: f32, k: vec3<f32>, pic: vec2<f32>) -> vec2<f32> {
    if pic.y <= 0.0 { return vec2<f32>(0.0, 0.0); }
    var code = floor(drawn_as);
    if code >= 64.0 { code -= 64.0; }
    let flip = code >= 32.0;
    if flip { code -= 32.0; }
    let ground = code >= 16.0;
    let mv = u32(code - select(0.0, 16.0, ground));
    let high = fract(drawn_as) * 2.0;
    var uv = q / (vec2<f32>(pic.y, 1.0) * high) + 0.5;
    var size = vec2<f32>(textureDimensions(tex_a, 0));
    if pic.x > 1.5 { size = vec2<f32>(textureDimensions(tex_c, 0)); } else if pic.x > 0.5 { size = vec2<f32>(textureDimensions(tex_b, 0)); }
    let px = 3.0 / size;
    let lod = max(log2(size.y / 3.0 / (u.view.y * high)), 0.0);
    switch mv {
        case 3u: { uv.y += 0.012 * sin(t * 0.5); }
        case 4u: { let p = rot((uv - vec2<f32>(0.5, 0.0)) * vec2<f32>(pic.y, 1.0), 0.035 * sin(t * 1.3)); uv = p / vec2<f32>(pic.y, 1.0) + vec2<f32>(0.5, 0.0); }
        case 10u: { let p = rot((uv - vec2<f32>(0.5, 0.8)) * vec2<f32>(pic.y, 1.0), 0.016 * sin(t * 0.7)); uv = p / vec2<f32>(pic.y, 1.0) + vec2<f32>(0.5, 0.8 + 0.008 * sin(t * 0.9)); }
        default: {}
    }
    if flip { uv.x = 1.0 - uv.x; }
    if ground { uv = clamp(uv, vec2<f32>(0.002), vec2<f32>(0.998)); }
    if uv.y < 0.0 || uv.x < 0.0 || uv.x > 1.0 || uv.y > 1.0 { return vec2<f32>(0.0, 0.0); }
    // The eye moves a little: what is near shifts more than what is far.
    let eye = vec2<f32>(0.020 * sin(t * 0.19), 0.007 * sin(t * 0.14 + 1.0)) / vec2<f32>(pic.y, 1.0);
    let flat_uv = uv;
    for (var i = 0; i < 3; i++) {
        // Depth made very soft and divided by the soft shape: the picture bends like cloth, and no small part or edge tears.
        let near = part_of(pic.x, uv, 2.0, 0.0, px, lod + 5.0).r;
        let there = part_of(pic.x, uv, 1.0, 0.0, px, lod + 5.0).r;
        uv = flat_uv + eye * (mix(0.5, clamp(near / max(there, 0.02), 0.0, 1.0), smoothstep(0.02, 0.16, there)) - 0.5);
    }
    let flick = 0.86 + 0.28 * vnoise(vec2<f32>(t * 2.3, 4.0)) + 0.10 * sin(t * 7.0) * vnoise(vec2<f32>(t * 0.9, 9.0));
    let hard = part_of(pic.x, uv, 1.0, 0.0, px, lod).r;
    let a = smoothstep(0.03, 0.12, hard) * hard;
    let paint = part_of(pic.x, uv, 0.0, 0.0, px, lod);
    // Past the middle the light in front goes out: at the end only the edge is lit.
    let front = 1.0 - 0.9 * smoothstep(0.6, 1.0, k.y);
    let side = (clamp(k.x + 0.17 * sin(t * 0.21), 0.0, 1.0) * 2.0 - 1.0) * select(1.0, -1.0, flip);
    let l = part_of(pic.x, uv, 0.0, 1.0, px, lod).r;
    let r = part_of(pic.x, uv, 1.0, 1.0, px, lod).r;
    let o = part_of(pic.x, uv, 2.0, 1.0, px, lod).r;
    let b = part_of(pic.x, uv, 0.0, 2.0, px, lod).r;
    let f = part_of(pic.x, uv, 1.0, 2.0, px, lod).r;
    let e = part_of(pic.x, uv, 2.0, 2.0, px, lod).r;
    if a < 0.004 {
        // Beside the object: only the air around its own light, such as a flame
        // It sways upward like fire does. A soft glow shows nothing of it, a tongue of fire comes alive.
        let bend = vec2<f32>((vnoise(vec2<f32>(uv.x * 7.0, uv.y * 5.0 + t * 1.5)) - 0.5) * 0.022 + (vnoise(vec2<f32>(uv.x * 19.0 + 7.0, uv.y * 13.0 + t * 2.6)) - 0.5) * 0.007, (vnoise(vec2<f32>(uv.x * 9.0 + 3.0, t * 1.2)) - 0.5) * 0.02);
        let e2 = part_of(pic.x, uv + bend, 2.0, 2.0, px, lod).r;
        let air = e2 * e2 * flick;
        if air < 0.002 { return vec2<f32>(0.0, 0.0); }
        let through = clamp(air * 1.5, 0.0, 0.85);
        let glowing = part_of(pic.x, uv + bend, 0.0, 0.0, px, lod);
        own = vec4<f32>(glowing * glowing * air / through, 1.0);
        return vec2<f32>(air, through);
    }
    let aside = smoothstep(0.0, 0.7, abs(side));
    let main_light = (l * l * step(side, 0.0) + r * r * step(0.0, side)) * aside + o * o * (1.0 - aside);
    let tint_a = mix(vec3<f32>(1.0, 0.95, 0.88), lamp_a / max(max(lamp_a.r, max(lamp_a.g, lamp_a.b)), 0.001), 0.25 + 0.75 * k.z);
    let tint_b = mix(vec3<f32>(1.0, 0.97, 0.94), lamp_b / max(max(lamp_b.r, max(lamp_b.g, lamp_b.b)), 0.001), 0.45 + 0.55 * k.z);
    let grey = dot(paint * paint, vec3<f32>(0.2126, 0.7152, 0.0722));
    let skin = mix(paint * paint, vec3<f32>(grey), 0.8 * k.z);
    var sum = skin * (tint_a * main_light * 1.5 * front + tint_b * (b * b * k.y * (1.3 + 0.7 * k.y) + f * f * 0.17 * mix(0.35, 1.0, front)) + mix(vec3<f32>(1.0), tint_a, 0.4 * k.z) * e * e * 1.7 * flick);
    let thin = part_of(pic.x, uv, 1.0, 0.0, px, lod + 3.5).r;
    sum += lamp_b * (1.0 - thin) * (0.05 + 0.32 * k.y) * (0.3 + grey);
    if ground {
        // Air between the eye and what is far away
        let far = 1.0 - part_of(pic.x, uv, 2.0, 0.0, px, lod + 1.0).r;
        sum = mix(sum, lamp_b * (0.025 + 0.05 * k.y), 0.6 * smoothstep(0.35, 1.0, far));
    }
    own = vec4<f32>(sum, 1.0);
    return vec2<f32>(dot(sum, vec3<f32>(0.2126, 0.7152, 0.0722)) * 1.25, a);
}
// The same object in other styles, made from the same nine parts.
var<private> under: vec3<f32>;  // what is behind the object, so it can take part in it
var<private> lamp_c: vec3<f32>; // the dark colour of the palette
struct Seen { uv: vec2<f32>, unit: vec2<f32>, px: vec2<f32>, lod: f32, side: f32, inside: f32 }
// A loop whose length the compiler cannot know stays a loop. Written out in full, these take the driver twice as long to compile.
fn turns(n: i32) -> i32 { return n + min(i32(u.view.x), 0); }
fn seen(q: vec2<f32>, t: f32, k: vec3<f32>, pic: vec2<f32>) -> Seen {
    var code = floor(drawn_as);
    if code >= 64.0 { code -= 64.0; }
    let flip = code >= 32.0;
    if flip { code -= 32.0; }
    let ground = code >= 16.0;
    let mv = u32(code - select(0.0, 16.0, ground));
    let high = fract(drawn_as) * 2.0;
    let unit = 1.0 / vec2<f32>(pic.y, 1.0);
    var uv = q * unit / high + 0.5;
    var size = vec2<f32>(textureDimensions(tex_a, 0));
    if pic.x > 1.5 { size = vec2<f32>(textureDimensions(tex_c, 0)); } else if pic.x > 0.5 { size = vec2<f32>(textureDimensions(tex_b, 0)); }
    if mv == 3u { uv.y += 0.012 * sin(t * 0.5); }
    if mv == 4u { uv = rot((uv - vec2<f32>(0.5, 0.0)) / unit, 0.035 * sin(t * 1.3)) * unit + vec2<f32>(0.5, 0.0); }
    if flip { uv.x = 1.0 - uv.x; }
    if ground { uv = clamp(uv, vec2<f32>(0.002), vec2<f32>(0.998)); }
    let edge = min(min(uv.x, 1.0 - uv.x) / unit.x, min(uv.y, 1.0 - uv.y));
    let side = (clamp(k.x + 0.17 * sin(t * 0.21), 0.0, 1.0) * 2.0 - 1.0) * select(1.0, -1.0, flip);
    return Seen(uv, unit, 3.0 / size, max(log2(size.y / 3.0 / (u.view.y * high)), 0.0), side, select(edge, 1.0, ground));
}
fn mask(n: f32, s: Seen, uv: vec2<f32>, more: f32) -> f32 { return part_of(n, uv, 1.0, 0.0, s.px, s.lod + more).r; }
// How light the object is here: x the lamp in front, y from behind, z all around, w its own light.
fn lit(n: f32, s: Seen, uv: vec2<f32>, more: f32) -> vec4<f32> {
    let top = part_of(n, uv, 2.0, 1.0, s.px, s.lod + more).r;
    let aside = smoothstep(0.0, 0.7, abs(s.side));
    let one = part_of(n, uv, select(1.0, 0.0, s.side < 0.0), 1.0, s.px, s.lod + more).r;
    return vec4<f32>(one * one * aside + top * top * (1.0 - aside), part_of(n, uv, 0.0, 2.0, s.px, s.lod + more).r, part_of(n, uv, 1.0, 2.0, s.px, s.lod + more).r, part_of(n, uv, 2.0, 2.0, s.px, s.lod + more).r);
}
// The same without the grain of the material: spread over r (in heights of the object), counted only inside the shape.
fn smooth_lit(n: f32, s: Seen, uv: vec2<f32>, r: f32) -> vec4<f32> {
    let more = max(log2(r * 0.55 / (s.px.y * exp2(s.lod))), 0.0);
    var sum = vec4<f32>(0.0);
    var all = 0.0001;
    for (var i = 0; i < turns(12); i++) {
        let f = f32(i);
        let at = uv + r * sqrt((f + 0.5) / 12.0) * vec2<f32>(cos(f * 2.39996), sin(f * 2.39996)) * s.unit;
        let w = mask(n, s, at, more) + 0.0001;
        sum += lit(n, s, at, more) * w;
        all += w * w;
    }
    return sum / all;
}
fn halo_of(n: f32, s: Seen, uv: vec2<f32>, r: f32) -> f32 {
    var sum = 0.0;
    let turn = hash(floor(uv / s.px), 171.0) * 6.2832;
    for (var i = 0; i < turns(28); i++) {
        let f = f32(i);
        let d = sqrt((f + 0.5) / 28.0);
        let at = uv + r * d * vec2<f32>(cos(f * 2.39996 + turn), sin(f * 2.39996 + turn)) * s.unit;
        // What lies outside the frame is empty.
        if min(min(at.x, 1.0 - at.x), min(at.y, 1.0 - at.y)) < 0.0 { continue; }
        sum += (1.0 - d * d) * mask(n, s, at, max(log2(r * 0.10 / (s.px.y * exp2(s.lod))), 0.0));
    }
    return sum / 14.0;
}
// How the shape itself catches the light, as if softly rounded: also lights what is made of dark metal.
fn round_light(n: f32, s: Seen, uv: vec2<f32>) -> f32 {
    let e = 0.012 * s.unit;
    let slope = vec2<f32>(wide_mask(n, s, uv + vec2<f32>(e.x, 0.0), 0.02) - wide_mask(n, s, uv - vec2<f32>(e.x, 0.0), 0.02), wide_mask(n, s, uv + vec2<f32>(0.0, e.y), 0.02) - wide_mask(n, s, uv - vec2<f32>(0.0, e.y), 0.02));
    return clamp(0.32 + 0.9 * dot(slope, normalize(vec2<f32>(-s.side, 0.75))), 0.0, 1.0);
}
fn wide_mask(n: f32, s: Seen, uv: vec2<f32>, r: f32) -> f32 {
    let more = max(log2(r * 0.55 / (s.px.y * exp2(s.lod))), 0.0);
    var sum = 0.0;
    for (var i = 0; i < turns(12); i++) {
        let f = f32(i);
        sum += mask(n, s, uv + r * sqrt((f + 0.5) / 12.0) * vec2<f32>(cos(f * 2.39996), sin(f * 2.39996)) * s.unit, more);
    }
    return sum / 12.0;
}
// How high a sheet of paper lies: toward the middle of the shape, toward the eye and toward the light.
fn sheet(n: f32, s: Seen, uv: vec2<f32>, r: f32) -> f32 {
    let l = smooth_lit(n, s, uv, r);
    let near = part_of(n, uv, 2.0, 0.0, s.px, s.lod + 2.5).r / max(mask(n, s, uv, 2.5), 0.1);
    // A landscape is one large shape: there the distance and the light make the sheets.
    let land = select(0.0, 1.0, floor(drawn_as) % 32.0 >= 16.0);
    return mix(0.62, 0.40, land) * wide_mask(n, s, uv, r) + mix(0.34, 0.45, land) * l.x + 0.22 * l.z * l.z + mix(0.30, 0.9, land) * (near - mix(0.5, 0.62, land));
}
// Dark to light through the colours of the background.
fn ramp(v: f32) -> vec3<f32> {
    let dark = mix(u.ground.rgb, lamp_c, smoothstep(0.0, 0.3, v));
    return mix(mix(dark, lamp_b, smoothstep(0.18, 0.62, v)), lamp_a, smoothstep(0.55, 1.0, v));
}
fn give(color: vec3<f32>, a: f32) -> vec2<f32> {
    own = vec4<f32>(color, 1.0);
    return vec2<f32>(dot(color, vec3<f32>(0.2126, 0.7152, 0.0722)) * 1.25, clamp(a, 0.0, 1.0));
}
// What is drawn or carved inside the shape, without the grain: above zero lighter than around it, below darker.
fn carved(n: f32, s: Seen, uv: vec2<f32>) -> f32 {
    var fine = 0.0;
    var broad = 0.0;
    let fine_lod = max(log2(0.006 / (s.px.y * exp2(s.lod))), 0.0);
    for (var i = 0; i < turns(8); i++) {
        let f = f32(i);
        let way = sqrt((f + 0.5) / 8.0) * vec2<f32>(cos(f * 2.39996), sin(f * 2.39996)) * s.unit;
        for (var j = 0; j < turns(2); j++) {
            let at = uv + way * select(0.090, 0.008, j == 0);
            let more = fine_lod + select(3.0, 0.0, j == 0);
            let paint = dot(part_of(n, at, 0.0, 0.0, s.px, s.lod + more), vec3<f32>(0.2126, 0.7152, 0.0722));
            let v = paint * (0.5 + 0.5 * part_of(n, at, 1.0, 2.0, s.px, s.lod + more).r / max(mask(n, s, at, more), 0.3));
            if j == 0 { fine += v; } else { broad += v; }
        }
    }
    let d = (fine - broad) / 8.0;
    return sign(d) * smoothstep(0.030, 0.17, abs(d)) * smoothstep(0.75, 1.0, wide_mask(n, s, uv, 0.012));
}
fn styled(q: vec2<f32>, t: f32, k: vec3<f32>, pic: vec2<f32>, style: u32, r: vec2<f32>) -> vec2<f32> {
    if pic.y <= 0.0 { own = vec4<f32>(0.0); return vec2<f32>(0.0); }
    let s = seen(q, t, k, pic);
    if drawn_as >= 64.0 && s.inside > 0.0 && r.y > 0.0 {
        // Colours with a meaning, such as the purple and rose candles of Advent, stay in every style.
        let paint = part_of(pic.x, s.uv, 0.0, 0.0, s.px, s.lod + 1.5);
        let p = paint * paint;
        let most = max(max(p.r, max(p.g, p.b)), 0.001);
        let strong = smoothstep(0.45, 0.75, 1.0 - min(p.r, min(p.g, p.b)) / most) * smoothstep(0.02, 0.08, most) * mask(pic.x, s, s.uv, 0.5);
        let weight = vec3<f32>(0.2126, 0.7152, 0.0722);
        let light = dot(own.rgb, weight);
        own = vec4<f32>(mix(own.rgb, p / max(dot(p, weight), 0.02 + 0.12 * most) * light, 0.9 * strong), 1.0);
    }
    if style > 7u || s.inside <= 0.0 { return r; }
    // Fire has no shape, only light: it burns in every style, in the colours of the background.
    let flick = 0.86 + 0.28 * vnoise(vec2<f32>(t * 2.3, 4.0));
    let bend = vec2<f32>((vnoise(vec2<f32>(s.uv.x * 7.0, s.uv.y * 5.0 + t * 1.5)) - 0.5) * 0.022, (vnoise(vec2<f32>(s.uv.x * 9.0 + 3.0, t * 1.2)) - 0.5) * 0.02);
    let e = part_of(pic.x, s.uv + bend, 2.0, 2.0, s.px, s.lod + select(1.5, 0.5, style == 2u || style == 5u)).r;
    let air = e * e * flick;
    let free = 1.0 - smoothstep(0.02, 0.5, mask(pic.x, s, s.uv, 0.5));
    if air * free < 0.004 { return r; }
    var through = clamp(air * 1.15, 0.0, 0.85);
    var fire = mix(lamp_b * 1.15, lamp_a, smoothstep(0.42, 1.0, air)) * (0.30 + 0.95 * air);
    if style == 7u { through = exp(-pow((air - 0.22) / 0.10, 2.0)) * 0.9 * smoothstep(0.004, 0.09, air); fire = mix(lamp_b, lamp_a, 0.7) * 1.2; }
    if style == 5u {
        let up = smoothstep(0.17, 0.19, air) + smoothstep(0.40, 0.42, air);
        through = smoothstep(0.05, 0.065, air);
        fire = ramp(0.42 + 0.25 * up) * (0.35 + 0.28 * up);
    }
    through *= free;
    let all = 1.0 - (1.0 - r.y) * (1.0 - through);
    return give((own.rgb * r.y * (1.0 - through) + fire * through) / max(all, 0.01), all);
}
// In the light: real form, no grain, the colours and the air of the background.
fn style1(q: vec2<f32>, t: f32, k: vec3<f32>, pic: vec2<f32>) -> vec2<f32> {
    let s = seen(q, t, k, pic);
    let n = pic.x;
    let uv = s.uv;
    // Outside the frame of the object only its glow is left, and it dies out softly.
    if s.inside <= -0.45 { return vec2<f32>(0.0); }
    let off = max(abs(uv - 0.5) - 0.5, vec2<f32>(0.0)) / s.unit;
    let frame = exp(-dot(off, off) * 60.0) * smoothstep(-0.45, -0.3, s.inside);
    let flick = 0.9 + 0.2 * vnoise(vec2<f32>(t * 2.3, 4.0));
    let a = smoothstep(0.15, 0.85, wide_mask(n, s, uv, 0.005));
    // Only what shows is worked out: the glow beside the object, its light inside.
    var halo = 0.0;
    if a < 1.0 && frame > 0.0 { halo = halo_of(n, s, uv, 0.22) * 0.34 * frame; }
    if a <= 0.0 { return give(lamp_b * 0.9, halo); }
    let l = mix(smooth_lit(n, s, uv, 0.011), lit(n, s, uv, 0.6), 0.22);
    let v = l.x * 1.05 + l.z * l.z * 0.34 + 0.40 * round_light(n, s, uv);
    let round = 1.0 - wide_mask(n, s, uv, 0.035);
    var c = ramp(clamp(v * 1.25 + 0.08, 0.0, 1.0)) * (0.10 + 1.05 * v) + lamp_b * round * (0.25 + 0.5 * k.y) + lamp_a * l.w * l.w * 1.5 * flick;
    let air = 0.20 + 0.34 * vnoise(q * 2.1 + vec2<f32>(t * 0.05, t * 0.03)) + 0.35 * smoothstep(0.55, 1.0, uv.y);
    c = mix(c, under * 1.5 + lamp_b * 0.03, clamp(air, 0.0, 0.8));
    return give(mix(lamp_b * 0.9, c, a), max(a, halo * (1.0 - a)));
}
// Painted: strokes that take their colour from the middle of the stroke.
fn style2(q: vec2<f32>, t: f32, k: vec3<f32>, pic: vec2<f32>) -> vec2<f32> {
    let s = seen(q, t, k, pic);
    let n = pic.x;
    let uv = s.uv;
    // Outside the frame of the object only its glow is left, and it dies out softly.
    if s.inside <= 0.0 { return vec2<f32>(0.0); }
    let flick = 0.9 + 0.2 * vnoise(vec2<f32>(t * 2.3, 4.0));
    let ragged = (vnoise(uv / s.unit * 46.0) - 0.5) * 0.5 + (vnoise(uv / s.unit * 120.0) - 0.5) * 0.25;
    let a = smoothstep(0.30, 0.62, wide_mask(n, s, uv, 0.007) + ragged * 0.55);
    if a <= 0.0 { return vec2<f32>(0.0); }
    let ground_coat = smooth_lit(n, s, uv, 0.03);
    let form = 0.55 * round_light(n, s, uv);
    let gv = clamp(ground_coat.x * 1.1 + ground_coat.z * ground_coat.z * 0.4 + form, 0.0, 1.0);
    var c = ramp(gv * 0.8) * (0.14 + 0.7 * gv);
    for (var j = 0; j < turns(3); j++) {
        let m = array<f32, 3>(24.0, 44.0, 80.0)[j];
        let p = uv / s.unit * m + f32(j) * 3.7;
        let g = floor(p);
        for (var y = -1; y <= 1; y++) { for (var x = -1; x <= 1; x++) {
            let id = g + vec2<f32>(f32(x), f32(y));
            let mid = id + 0.5 + (vec2<f32>(hash(id, 11.0), hash(id, 12.0)) - 0.5) * 0.9;
            let at = uv + (mid - p) / m * s.unit;
            let turn = (vnoise(at / s.unit * 2.2 + 4.0) - 0.5) * 2.6 + 0.9 + 0.5 * (hash(id, 15.0) - 0.5);
            let d = rot(p - mid, turn);
            let bristle = vnoise(vec2<f32>(d.x * 0.9 + id.x * 7.0, d.y * 11.0 + id.y * 5.0));
            let cover = smoothstep(1.0, 0.45, length(d * vec2<f32>(0.85, 2.3)) + 0.45 * (bristle - 0.5));
            if cover <= 0.0 { continue; }
            let more = 3.0 - f32(j) * 0.8;
            let here = mask(n, s, at, more);
            let l = lit(n, s, at, more) / max(here, 0.35);
            let v = clamp(l.x * 1.2 + l.z * l.z * 0.42 + l.y * l.y * 0.35 * k.y + form + (hash(id, 13.0) - 0.5) * 0.18, 0.0, 1.0);
            if j == 2 && v < 0.35 + 0.3 * hash(id, 14.0) { continue; }
            c = mix(c, ramp(v) * (0.18 + 0.85 * v) * (0.82 + 0.36 * bristle), cover * 0.75 * step(0.3, here));
        } }
    }
    c = mix(c, under * 1.3, 0.12) + lamp_a * ground_coat.w * ground_coat.w * 1.2 * flick;
    return give(c, a);
}
// Sculpted: one smooth material in the colours of the background.
fn style3(q: vec2<f32>, t: f32, k: vec3<f32>, pic: vec2<f32>) -> vec2<f32> {
    let s = seen(q, t, k, pic);
    let n = pic.x;
    let uv = s.uv;
    // Outside the frame of the object only its glow is left, and it dies out softly.
    if s.inside <= 0.0 { return vec2<f32>(0.0); }
    let flick = 0.9 + 0.2 * vnoise(vec2<f32>(t * 2.3, 4.0));
    let a = smoothstep(0.25, 0.75, mask(n, s, uv, 1.0));
    if a <= 0.0 { return vec2<f32>(0.0); }
    let l = mix(smooth_lit(n, s, uv, 0.020), smooth_lit(n, s, uv, 0.005), 0.35);
    let near = wide_mask(n, s, uv, 0.022);
    let v = clamp(l.x * 0.85 + l.z * l.z * 0.38 + 0.62 * round_light(n, s, uv), 0.0, 1.05);
    let c = ramp(v) * (0.16 + 0.95 * v) + lamp_b * (1.0 - near) * (0.15 + 0.7 * k.y) + lamp_a * l.w * l.w * 1.5 * flick;
    return give(c, a);
}
// Against the light.
fn style4(q: vec2<f32>, t: f32, k: vec3<f32>, pic: vec2<f32>) -> vec2<f32> {
    let s = seen(q, t, k, pic);
    let n = pic.x;
    let uv = s.uv;
    // Outside the frame of the object only its glow is left, and it dies out softly.
    if s.inside <= -0.45 { return vec2<f32>(0.0); }
    let off = max(abs(uv - 0.5) - 0.5, vec2<f32>(0.0)) / s.unit;
    let frame = exp(-dot(off, off) * 60.0) * smoothstep(-0.45, -0.3, s.inside);
    let sweep = 0.5 + 0.5 * sin(t * 0.35 + q.x * 2.2 - q.y * 1.4);
    let flick = 0.9 + 0.2 * vnoise(vec2<f32>(t * 2.3, 4.0));
    let a = smoothstep(0.2, 0.8, mask(n, s, uv, 0.7));
    var halo = 0.0;
    if a < 1.0 && frame > 0.0 { halo = (1.2 * halo_of(n, s, uv, 0.36) + 0.5 * halo_of(n, s, uv, 0.13)) * frame * (0.85 + 0.3 * sweep); }
    if a <= 0.0 { return give(mix(lamp_b, lamp_a, halo * 0.45) * 0.95, halo * 0.75); }
    let l = smooth_lit(n, s, uv, 0.012);
    let rim = pow(clamp(1.0 - wide_mask(n, s, uv, 0.012), 0.0, 1.0), 1.4) * 2.0;
    let c = u.ground.rgb * 0.35 + lamp_c * (0.05 + 0.18 * l.x) + mix(lamp_b, lamp_a, 0.3) * 0.28 * abs(carved(n, s, uv)) + mix(lamp_b, lamp_a, 0.6) * rim * (0.35 + 0.65 * sweep) + lamp_a * l.w * l.w * 1.5 * flick;
    return give(mix(mix(lamp_b, lamp_a, halo * 0.45) * 0.95, c, a), mix(halo * 0.75, 1.0, a));
}
// Cut from paper: flat sheets on top of each other, each with its soft shadow.
fn style5(q: vec2<f32>, t: f32, k: vec3<f32>, pic: vec2<f32>) -> vec2<f32> {
    let s = seen(q, t, k, pic);
    let n = pic.x;
    let uv = s.uv;
    // Outside the frame of the object only its glow is left, and it dies out softly.
    if s.inside <= 0.0 { return vec2<f32>(0.0); }
    let a = smoothstep(0.35, 0.65, mask(n, s, uv, 0.0));
    let to = vec2<f32>(s.side * 0.6, -0.8) * 0.014 * s.unit;
    let shadow = wide_mask(n, s, uv + to * 1.8, 0.024) * 0.75 * smoothstep(0.0, 0.05, s.inside);
    if a <= 0.0 { return give(u.ground.rgb * 0.15, shadow); }
    let cut_in = carved(n, s, uv);
    let v = sheet(n, s, uv, 0.030) + 0.20 * cut_in;
    let w = sheet(n, s, uv + to, 0.036);
    var tone = 0.30;
    var dark = 0.0;
    for (var i = 0; i < turns(3); i++) {
        let cut = 0.42 + 0.17 * f32(i);
        let on = smoothstep(cut - 0.008, cut + 0.008, v);
        tone += 0.19 * on;
        dark = max(dark, smoothstep(cut - 0.05, cut + 0.07, w) * (1.0 - on));
    }
    let e = part_of(n, uv, 2.0, 2.0, s.px, s.lod + 1.0).r;
    let grain = 0.95 + 0.10 * vnoise(q * 240.0);
    let c = ramp(tone) * (0.16 + 0.68 * tone) * select(1.0, mix(1.25, 0.5, smoothstep(0.7, 0.98, wide_mask(n, s, uv, 0.06))), floor(drawn_as) % 32.0 >= 16.0) * grain * (1.0 - 0.55 * dark) + lamp_a * smoothstep(0.35, 0.45, e) * 0.8;
    return give(mix(u.ground.rgb * 0.15, c, a), max(a, shadow));
}
// Glass: the background shows through, light gathers at the edges.
fn style6(q: vec2<f32>, t: f32, k: vec3<f32>, pic: vec2<f32>) -> vec2<f32> {
    let s = seen(q, t, k, pic);
    let n = pic.x;
    let uv = s.uv;
    // Outside the frame of the object only its glow is left, and it dies out softly.
    if s.inside <= 0.0 { return vec2<f32>(0.0); }
    let flick = 0.9 + 0.2 * vnoise(vec2<f32>(t * 2.3, 4.0));
    let a = smoothstep(0.2, 0.8, mask(n, s, uv, 0.5));
    if a < 0.004 { return vec2<f32>(0.0); }
    let thin = wide_mask(n, s, uv, 0.016);
    let deep = wide_mask(n, s, uv, 0.045);
    let e = 0.010 * s.unit;
    let slope = vec2<f32>(wide_mask(n, s, uv + vec2<f32>(e.x, 0.0), 0.024) - wide_mask(n, s, uv - vec2<f32>(e.x, 0.0), 0.024), wide_mask(n, s, uv + vec2<f32>(0.0, e.y), 0.024) - wide_mask(n, s, uv - vec2<f32>(0.0, e.y), 0.024));
    let face = clamp(dot(slope, normalize(vec2<f32>(-s.side, 0.8))) * 2.2, -1.0, 1.0);
    let l = smooth_lit(n, s, uv, 0.012);
    let line = pow(clamp(1.0 - thin, 0.0, 1.0), 2.2) * 3.0;
    let band = exp(-pow((q.x + 0.6 * q.y - (fract(t * 0.035) - 0.5) * 2.6) * 5.0, 2.0));
    var c = under * (0.55 + 0.55 * deep) + lamp_b * (0.03 + 0.30 * (1.0 - deep)) + mix(lamp_b, lamp_a, 0.6) * (pow(max(face, 0.0), 1.6) * 0.95 + line * 0.55 + pow(l.x, 2.0) * 0.12 + band * 0.10) + lamp_b * pow(max(-face, 0.0), 1.4) * 0.45;
    let cut_in = carved(n, s, uv);
    c += lamp_a * l.w * l.w * 1.2 * flick + mix(lamp_b, lamp_a, 0.5) * 0.26 * abs(cut_in);
    return give(c, a * 0.96);
}
// Drawn with a line of light.
fn style7(q: vec2<f32>, t: f32, k: vec3<f32>, pic: vec2<f32>) -> vec2<f32> {
    let s = seen(q, t, k, pic);
    let n = pic.x;
    let uv = s.uv;
    // Outside the frame of the object only its glow is left, and it dies out softly.
    if s.inside <= 0.0 { return vec2<f32>(0.0); }
    let off = max(abs(uv - 0.5) - 0.5, vec2<f32>(0.0)) / s.unit;
    let frame = exp(-dot(off, off) * 60.0) * smoothstep(-0.45, -0.3, s.inside);
    let sweep = 0.5 + 0.5 * sin(t * 0.35 + q.x * 2.2 - q.y * 1.4);
    let flick = 0.9 + 0.2 * vnoise(vec2<f32>(t * 2.3, 4.0));
    let m = mask(n, s, uv, 0.8);
    let outline = 4.0 * m * (1.0 - m);
    let near = wide_mask(n, s, uv, 0.03);
    if m <= 0.0 && near <= 0.0 { return vec2<f32>(0.0); }
    var inner = 0.0;
    if m > 0.6 {
        let e = 0.0042 * s.unit;
        let dx = smooth_lit(n, s, uv + vec2<f32>(e.x, 0.0), 0.009) - smooth_lit(n, s, uv - vec2<f32>(e.x, 0.0), 0.009);
        let dy = smooth_lit(n, s, uv + vec2<f32>(0.0, e.y), 0.009) - smooth_lit(n, s, uv - vec2<f32>(0.0, e.y), 0.009);
        inner = smoothstep(0.10, 0.30, abs(dx.z) + abs(dy.z) + 0.55 * (abs(dx.x) + abs(dy.x))) * smoothstep(0.6, 0.95, m) * 0.6;
    }
    let a = smoothstep(0.4, 0.6, m);
    let line = max(outline * outline, inner) * (0.55 + 0.6 * sweep);
    let aura = (1.0 - abs(near * 2.0 - 1.0)) * 0.22 * frame;
    let w = part_of(n, uv, 2.0, 2.0, s.px, s.lod).r;
    let c = mix(lamp_b, lamp_a, clamp(line, 0.0, 1.0)) * (line * 1.6 + aura) + lamp_a * w * w * 1.1 * flick * a;
    let cover = clamp(line + aura + 0.35 * a + w * w * a, 0.0, 1.0);
    return give((c + u.ground.rgb * 0.25 * a) / max(cover, 0.05), cover);
}
// Grains of light.
fn style8(q: vec2<f32>, t: f32, k: vec3<f32>, pic: vec2<f32>) -> vec2<f32> {
    let s = seen(q, t, k, pic);
    let n = pic.x;
    let uv = s.uv;
    // Outside the frame of the object only its glow is left, and it dies out softly.
    if s.inside <= 0.0 { return vec2<f32>(0.0); }
    let off = max(abs(uv - 0.5) - 0.5, vec2<f32>(0.0)) / s.unit;
    let frame = exp(-dot(off, off) * 60.0) * smoothstep(-0.45, -0.3, s.inside);
    var v = 0.0;
    var warm = 0.0;
    for (var j = 0; j < turns(3); j++) {
        let m = array<f32, 3>(210.0, 135.0, 74.0)[j];
        let drift = vec2<f32>(0.0, t * 0.0025 * f32(j));
        let p = (uv / s.unit + drift) * m + f32(j) * 7.3;
        let g = floor(p);
        let o = (vec2<f32>(hash(g, 151.0), hash(g, 152.0)) - 0.5) * 0.7;
        let at = uv + (g + 0.5 + o - p) / m * s.unit;
        let there = mask(n, s, at, 2.0);
        let l = lit(n, s, at, 2.0);
        let paint = dot(part_of(n, at, 0.0, 0.0, s.px, s.lod + 2.0), vec3<f32>(0.2126, 0.7152, 0.0722));
        let want = there * (0.10 + l.x * 1.25 + l.z * l.z * 0.35) * (0.30 + 1.25 * paint) + 2.2 * there * (1.0 - there) + l.w * l.w;
        let tw = 0.62 + 0.38 * sin(t * (0.8 + 2.0 * hash(g, 153.0)) + 40.0 * hash(g, 154.0));
        let dot_ = step(hash(g, 155.0), want * array<f32, 3>(1.3, 0.8, 0.22)[j]) * smoothstep(0.46, 0.06, length(p - g - 0.5 - o));
        v += dot_ * (0.4 + 0.9 * min(want, 1.0)) * tw;
        warm += dot_ * hash(g, 156.0);
    }
    let a = smoothstep(0.3, 0.7, mask(n, s, uv, 1.5));
    let mist = wide_mask(n, s, uv, 0.03) * 0.10 * frame;
    let c = mix(lamp_a, lamp_b, clamp(warm, 0.0, 1.0) * 0.6) * v * 1.7 + lamp_b * mist;
    let cover = clamp(v + mist + 0.28 * a, 0.0, 1.0);
    return give(c / max(cover, 0.05), cover);
}
// A drawn object: red how light, green lines, blue its own light, alpha the shape (colours times alpha).
var<private> drawn_as: f32; // height on the screen + how it moves + 16 when it stands on the lower edge
fn slot(n: f32, uv: vec2<f32>, lod: f32) -> vec4<f32> {
    if n < 0.5 { return textureSampleLevel(tex_a, smp, uv, lod); }
    if n < 1.5 { return textureSampleLevel(tex_b, smp, uv, lod); }
    return textureSampleLevel(tex_c, smp, uv, lod);
}
// The object made soft: the smaller copies, four samples so no blocks show.
fn wide(n: f32, uv: vec2<f32>, lod: f32, px: vec2<f32>) -> vec4<f32> {
    let d = px * exp2(lod) * 0.5;
    return 0.25 * (slot(n, uv + d, lod) + slot(n, uv - d, lod) + slot(n, uv + vec2<f32>(d.x, -d.y), lod) + slot(n, uv + vec2<f32>(-d.x, d.y), lod));
}
fn drawn(q: vec2<f32>, t: f32, k: vec3<f32>, pic: vec2<f32>, seed: f32) -> vec2<f32> {
    if pic.y <= 0.0 { return vec2<f32>(0.0, 0.0); }
    let code = floor(drawn_as);
    let ground = code >= 16.0;
    let mv = u32(code - select(0.0, 16.0, ground));
    let high = (drawn_as - code) * 2.0;
    let go = k.z * 1.6;
    var uv = q / (vec2<f32>(pic.y, 1.0) * high) + 0.5;
    switch mv {
        case 1u: { let w = 1.0 - uv.y; uv.x += go * 0.02 * w * w * (sin(t * 0.7 + uv.x * 2.0) + 0.4 * sin(t * 1.3)); }
        case 3u: { uv += go * vec2<f32>(0.006 * sin(t * 0.31), 0.016 * sin(t * 0.5)); }
        case 4u: { let p = rot((uv - vec2<f32>(0.5, 0.2)) * vec2<f32>(pic.y, 1.0), go * 0.05 * sin(t * 1.5)); uv = p / vec2<f32>(pic.y, 1.0) + vec2<f32>(0.5, 0.2); }
        case 6u, 8u: { let far = 1.0 - abs(uv.x * 2.0 - 1.0); uv.y += go * 0.014 * far * sin(t * 0.6 + uv.x * 3.0) * select(uv.y + 0.4, 1.0, mv == 8u); uv.x += go * 0.006 * uv.y * sin(t * 0.8 + uv.y * 4.0); }
        case 9u: { let m = sign(uv.x - 0.5); uv.x += m * go * 0.012 * (0.4 + uv.y) * (sin(t * 0.5 + uv.y * 4.0) + 0.5 * sin(t * 0.9 + abs(uv.x - 0.5) * 14.0)); }
        case 10u: { let mid = exp(-pow((uv.x - 0.45) * 5.0, 2.0)); uv.y += go * 0.010 * (mid * sin(t * 0.8) + (1.0 - mid) * smoothstep(0.7, 0.95, uv.y) * sin(t * 0.8 + uv.x * 30.0)); }
        case 11u: { let w = 1.0 - uv.y; uv.x += go * 0.008 * w * sin(t * 0.9 + floor(uv.x * 26.0)); uv.y += go * 0.012 * sin(t * 1.1 + uv.x * 40.0); }
        default: {}
    }
    if ground { uv.x = clamp(uv.x, 0.002, 0.998); if uv.y > 0.985 { uv.y = 0.985; } }
    if uv.y < 0.0 || uv.x < 0.0 || uv.x > 1.0 || uv.y > 1.0 { return vec2<f32>(0.0, 0.0); }
    var size = vec2<f32>(textureDimensions(tex_a, 0));
    if pic.x > 1.5 { size = vec2<f32>(textureDimensions(tex_c, 0)); } else if pic.x > 0.5 { size = vec2<f32>(textureDimensions(tex_b, 0)); }
    let px = 1.0 / size;
    let base = max(log2(size.y / (u.view.y * high)), 0.0);
    let c = slot(pic.x, uv, base);
    let a = c.a;
    let tone = c.r / max(a, 0.004);
    let flick = 1.0 + k.z * 0.5 * (vnoise(vec2<f32>(t * 1.7, uv.x * 23.0) + floor(uv * 31.0)) - 0.5);
    let light = c.b * flick;
    let near = wide(pic.x, uv, 3.2, px);
    let far = wide(pic.x, uv, 5.6, px);
    let sweep = exp(-pow((q.x + 0.5 * q.y - (fract(t * 0.045 + seed) - 0.5) * 4.4) * 2.4, 2.0)) * k.z;
    let style = u32(clamp(k.x, 0.0, 0.999) * 5.0);
    let rim = a * clamp(1.0 - near.a, 0.0, 1.0);
    // Its own light goes past the edge of the shape.
    let glow = (0.55 * far.b + 0.5 * near.b) * k.y * 1.3;
    switch style {
        case 0u: { // silhouette with light from behind
            let deep = wide(pic.x, uv, 7.2, px);
            let lift = pow(max(uv.y, 0.0), 1.5);
            let back = (0.25 + 1.0 * k.y) * (1.0 - a) * smoothstep(0.0, 0.12, uv.y) * select(0.75 * deep.a, (0.95 * lift + 0.4 * deep.a) * exp(-pow(q.x * 0.62, 2.0)) * (0.9 + 0.2 * vnoise(vec2<f32>(q.x * 2.0 + t * 0.05, t * 0.07))), ground);
            let v = tone * a * 0.13 + rim * (0.5 + 1.1 * k.y) * (0.75 + sweep) + c.g * 0.05 + light * 1.05 + glow * 0.5 + back;
            return vec2<f32>(v, clamp(a + glow + back * 1.6, 0.0, 1.0));
        }
        case 1u: { // cast in metal
            let e = px * 5.0;
            let gx = slot(pic.x, uv + vec2<f32>(e.x, 0.0), base + 2.0) - slot(pic.x, uv - vec2<f32>(e.x, 0.0), base + 2.0);
            let gy = slot(pic.x, uv + vec2<f32>(0.0, e.y), base + 2.0) - slot(pic.x, uv - vec2<f32>(0.0, e.y), base + 2.0);
            let slope = vec2<f32>(gx.a + 1.6 * gx.r, gy.a + 1.6 * gy.r);
            let turn = 0.5 * sin(t * 0.21);
            let lit = dot(slope, vec2<f32>(0.6 * cos(turn) + 0.3, 0.8));
            shade = 0.5 * (1.0 - tone);
            let v = tone * 0.62 + lit * 0.42 + 0.5 * pow(clamp(tone * 0.9 + lit * 0.7, 0.0, 1.2), 6.0) + 0.5 * sweep * tone - c.g * 0.22 + light * (1.2 + 1.6 * k.y);
            return vec2<f32>(max(v, 0.03) * a + glow * (1.0 - a), clamp(a + glow, 0.0, 1.0));
        }
        case 2u: { // drawn with a line of light
            let s = slot(pic.x, uv, base + 1.1);
            let edge = 4.0 * s.a * (1.0 - s.a);
            let step_in = slot(pic.x, uv + px * 2.5, base + 0.6).r - slot(pic.x, uv - px * 2.5, base + 0.6).r;
            let inner = smoothstep(0.10, 0.38, abs(step_in)) * a;
            let v = max(max(edge * edge, c.g * 0.75), inner * 0.7) * (0.62 + 0.9 * sweep) + 0.32 * k.y * (1.0 - abs(near.a * 2.0 - 1.0)) + light * 0.75 + glow * 0.6;
            return vec2<f32>(v, clamp(v, 0.0, 1.0));
        }
        case 3u: { // stained glass
            let p = q * 11.0 / max(high, 0.4);
            var d1 = 9.0; var d2 = 9.0; var id = vec2<f32>(0.0);
            for (var j = -1; j <= 1; j++) { for (var i = -1; i <= 1; i++) {
                let g = floor(p) + vec2<f32>(f32(i), f32(j));
                let o = g + vec2<f32>(hash(g, 141.0), hash(g, 142.0)) - p;
                let d = length(o);
                if d < d1 { d2 = d1; d1 = d; id = g; } else if d < d2 { d2 = d; }
            } }
            let step_in = max(abs(slot(pic.x, uv + px * 3.0, base + 0.8).r - slot(pic.x, uv - px * 3.0, base + 0.8).r), abs(slot(pic.x, uv + px * vec2<f32>(3.0, -3.0), base + 0.8).r - slot(pic.x, uv + px * vec2<f32>(-3.0, 3.0), base + 0.8).r));
            let drawn_lines = max(smoothstep(0.07, 0.22, slot(pic.x, uv, base + 2.0).g), smoothstep(0.12, 0.3, step_in));
            let lead = mix(0.45, 1.0, smoothstep(0.02, 0.07, d2 - d1)) * (1.0 - 0.92 * drawn_lines) * (1.0 - 0.8 * smoothstep(0.10, 0.45, rim));
            shade = 1.3 * (hash(id, 143.0) - 0.35);
            let sun = 0.75 + 0.45 * vnoise(q * 1.6 + vec2<f32>(t * 0.09, 0.0)) + 0.6 * sweep;
            let v = (0.10 + 0.72 * tone * (0.65 + 0.7 * hash(id, 144.0))) * lead * sun + light * 0.8;
            return vec2<f32>(max(v, 0.015) * a + glow * (1.0 - a), clamp(a + glow, 0.0, 1.0));
        }
        default: { // grains of light
            var v = 0.0;
            for (var n = 0; n < turns(2); n++) {
                let m = select(150.0, 92.0, n == 1);
                let p = q * m + f32(n) * 7.3;
                let g = floor(p);
                let o = (vec2<f32>(hash(g, 151.0), hash(g, 152.0)) - 0.5) * 0.7;
                let at = uv + (g + 0.5 + o - p) / m / (vec2<f32>(pic.y, 1.0) * high);
                let h = slot(pic.x, at, base + 1.0);
                let want = max(h.r * 0.75 + h.g * 0.6, max(h.b, 3.0 * h.a * (1.0 - h.a)));
                let tw = 0.55 + 0.45 * sin(t * (0.8 + 2.0 * hash(g, 153.0)) + 40.0 * hash(g, 154.0));
                v += step(hash(g, 155.0), want * 1.15) * smoothstep(0.42, 0.08, length(p - g - 0.5 - o)) * (0.35 + 0.9 * want) * mix(1.0, tw * 1.35, 0.4 + 0.6 * k.z);
            }
            v += 0.16 * k.y * near.a * tone + glow * 0.7;
            return vec2<f32>(v, clamp(v, 0.0, 1.0));
        }
    }
}

fn shape(kind: u32, q: vec2<f32>, t: f32, k: vec3<f32>, seed: f32, pic: vec2<f32>) -> vec2<f32> {
    switch kind {
        case 0u: { return beams(q, t, k); }
        case 1u: { return rays(q, t, k); }
        case 2u: { return glows(q, t, k, seed); }
        case 3u: { return drape(q, t, k); }
        case 4u: { return horizon(q, t, k); }
        case 5u: { return smoke(q, t, k); }
        case 6u: { return aurora(q, t, k); }
        case 7u: { return water(q, t, k); }
        case 8u: { return ink(q, t, k); }
        case 9u: { return silk(q, t, k); }
        case 10u: { return ring(q, t, k); }
        case 11u: { return arches(q, t, k); }
        case 12u: { return glass(q, t, k); }
        case 13u: { return ground(q, t, k); }
        case 14u: { return snow(q, t, k, seed); }
        case 15u: { return bokeh(q, t, k, seed); }
        case 16u: { return embers(q, t, k, seed); }
        case 17u: { return stars(q, t, k, seed); }
        case 18u: { return streaks(q, t, k, seed); }
        case 19u: { return cross_light(q, t, k); }
        case 20u: { return calvary(q, t, k); }
        case 21u: { return candles(q, t, k); }
        case 22u: { return contour(q, t, k); }
        case 23u: { return hexes(q, t, k); }
        case 24u: { return strands(q, t, k); }
        case 25u: { return pulse(q, t, k); }
        case 26u: { return galaxy(q, t, k, seed); }
        case 27u: { return flare(q, t, k); }
        case 28u: { return spots(q, t, k); }
        case 29u: { return haze(q, t, k); }
        case 30u: { return tubes(q, t, k); }
        case 31u: { return sweep(q, t, k); }
        case 32u: { return lens(q, t, k); }
        case 33u: { return fabric(q, t, k); }
        case 34u: { return blots(q, t, k); }
        case 35u: { return flames(q, t, k); }
        case 36u: { return molten(q, t, k); }
        case 37u: { return lava(q, t, k); }
        case 38u: { return cells(q, t, k); }
        case 39u: { return waves_h(q, t, k); }
        case 40u: { return hills(q, t, k, 0.0); }
        case 41u: { return rainbows(q, t, k); }
        case 42u: { return grid(q, t, k); }
        case 43u: { return chevrons(q, t, k); }
        case 44u: { return tiles(q, t, k); }
        case 45u: { return facets(q, t, k); }
        case 46u: { return bars(q, t, k); }
        case 47u: { return stripes(q, t, k); }
        case 48u: { return halftone(q, t, k); }
        case 49u: { return sunburst(q, t, k); }
        case 50u: { return weave(q, t, k); }
        case 51u: { return wheel(q, t, k); }
        case 52u: { return spiral(q, t, k); }
        case 53u: { return blinds(q, t, k); }
        case 54u: { return squares(q, t, k); }
        case 55u: { return mandala(q, t, k); }
        case 56u: { return dust(q, t, k, seed); }
        case 57u: { return bubbles(q, t, k, seed); }
        case 58u: { return confetti(q, t, k, seed); }
        case 59u: { return glitter(q, t, k, seed); }
        case 60u: { return fireflies(q, t, k, seed); }
        case 61u: { return warp(q, t, k, seed); }
        case 62u: { return milkyway(q, t, k, seed); }
        case 63u: { return constellation(q, t, k); }
        case 64u: { return nebula(q, t, k, seed); }
        case 65u: { return shooting(q, t, k, seed); }
        case 66u: { return trails(q, t, k, seed); }
        case 67u: { return sea(q, t, k); }
        case 68u: { return hills(q, t, k, 1.0); }
        case 69u: { return clouds(q, t, k); }
        case 70u: { return rain(q, t, k, seed); }
        case 71u: { return leaves(q, t, k, seed); }
        case 72u: { return sunrise(q, t, k); }
        case 73u: { return tomb(q, t, k); }
        case 74u: { return tongues(q, t, k); }
        case 75u: { return crown(q, t, k); }
        case 76u: { return trinity(q, t, k); }
        case 77u: { return tracery(q, t, k); }
        case 78u: { return star(q, t, k, seed); }
        case 79u: { return clouds3(q, t, k); }
        case 80u: { return chrome(q, t, k); }
        case 81u: { return cubes(q, t, k); }
        case 82u: { return tunnel(q, t, k); }
        case 83u: { return dotsea(q, t, k); }
        case 84u: { return ribbons(q, t, k); }
        case 85u: { return gem(q, t, k); }
        case 86u: { return nave(q, t, k); }
        case 87u: { return stairs(q, t, k); }
        case 88u: { return dotball(q, t, k); }
        case 89u: { return ridges(q, t, k); }
        case 90u: { return iso(q, t, k); }
        case 91u: { return hoops(q, t, k); }
        case 92u: { return ocean(q, t, k); }
        case 93u: { return kawung(q, t, k); }
        case 94u: { return parang(q, t, k); }
        case 95u: { return mega(q, t, k); }
        case 96u: { return truntum(q, t, k); }
        case 97u: { return ceplok(q, t, k); }
        case 98u: { return ikat(q, t, k); }
        case 99u: { return songket(q, t, k); }
        case 100u: { return gunungan(q, t, k); }
        case 101u: { return caustic(q, t, k); }
        case 102u: { return leak(q, t, k); }
        case 103u: { return laser(q, t, k); }
        case 104u: { return sunlens(q, t, k); }
        case 105u: { return mesh(q, t, k); }
        case 106u: { return paint(q, t, k); }
        case 107u: { return fibres(q, t, k); }
        case 108u: { return oil(q, t, k); }
        case 109u: { return whirl(q, t, k, seed); }
        case 110u: { return lantern(q, t, k, seed); }
        case 111u: { return firework(q, t, k, seed); }
        case 112u: { return petals(q, t, k, seed); }
        case 113u: { return pines(q, t, k); }
        case 114u: { return wheat(q, t, k); }
        case 115u: { return deepsea(q, t, k); }
        case 116u: { return moon(q, t, k); }
        case 117u: { return falls(q, t, k); }
        case 118u: { return dove(q, t, k); }
        case 119u: { return fish(q, t, k); }
        case 120u: { return palm(q, t, k); }
        case 121u: { return chalice(q, t, k); }
        case 122u: { return thorns(q, t, k); }
        case 123u: { return anchor(q, t, k); }
        case 124u: { return alpha_omega(q, t, k); }
        case 125u: { return planet(q, t, k); }
        case 126u: { return eclipse(q, t, k); }
        case 127u: { return picture(q, t, k, pic); }
        case 128u: { return letters(q, t, k, pic); }
        case 129u: { return drawn(q, t, k, pic, seed); }
        // One case per style, so only the styles in use are compiled.
        case 130u: { return real(q, t, k, pic); }
        case 131u: { return styled(q, t, k, pic, 1u, style1(q, t, k, pic)); }
        case 132u: { return styled(q, t, k, pic, 2u, style2(q, t, k, pic)); }
        case 133u: { return styled(q, t, k, pic, 3u, style3(q, t, k, pic)); }
        case 134u: { return styled(q, t, k, pic, 4u, style4(q, t, k, pic)); }
        case 135u: { return styled(q, t, k, pic, 5u, style5(q, t, k, pic)); }
        case 136u: { return styled(q, t, k, pic, 6u, style6(q, t, k, pic)); }
        case 137u: { return styled(q, t, k, pic, 7u, style7(q, t, k, pic)); }
        case 138u: { return styled(q, t, k, pic, 8u, style8(q, t, k, pic)); }
        default: { return vec2<f32>(0.0); }
    }
}

// Filters bend the coordinates before the layers are drawn, so none needs a second pass.
// Each returns the new position and how much light passes. a: amount, s: size.
var<private> levels: f32 = 0.0;
var<private> stepped: f32 = 0.0;
fn f_flute(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let n = mix(48.0, 7.0, s);
    let f = fract(q.x * n) - 0.5;
    return vec3<f32>(q.x + f * abs(f) * a * 0.9 + f * a * 0.22, q.y, 1.0 - a * 0.7 * pow(abs(f) * 2.0, 6.0));
}
fn f_frost(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let c = floor(q * u.view.y * 0.5);
    let j = vec2<f32>(hash(c, 91.0), hash(c, 92.0)) - 0.5;
    let n = mix(26.0, 4.0, s);
    let w = vec2<f32>(vnoise(q * n), vnoise(q * n + 17.0)) - 0.5;
    // The speckle stays finer than the waves of the glass, or the picture turns to noise.
    return vec3<f32>(q + (j * 0.026 + w * 0.24) * a, 1.0);
}
fn f_mirror(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let w = 2.0 * u.view.x / u.view.y / floor(mix(1.0, 6.0, a));
    return vec3<f32>(abs(fract((q.x + s - 0.5) / w + 0.5) - 0.5) * w, q.y, 1.0);
}
fn f_kaleido(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let w = TAU / floor(mix(3.0, 14.0, s));
    let f = abs(fract((atan2(q.y, q.x) + t * 0.03) / w) - 0.5) * w;
    return vec3<f32>(mix(q, length(q) * vec2<f32>(cos(f), sin(f)), a), 1.0);
}
fn f_panels(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let n = mix(13.0, 2.5, s);
    let c = floor(q * n);
    let f = abs(fract(q * n) - 0.5);
    let o = vec2<f32>(hash(c, 93.0), hash(c, 94.0)) - 0.5;
    return vec3<f32>(q + o * a * 0.5, mix(1.0, 0.45 + 0.85 * hash(c, 95.0), a) * mix(1.0, smoothstep(0.5, 0.485, max(f.x, f.y)), 0.8));
}
fn f_ripple(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let r = length(q) + 0.0001;
    let x = r * mix(60.0, 12.0, s) - t * 1.4;
    return vec3<f32>(q + q / r * sin(x) * a * 0.055, 1.0 + 0.25 * a * cos(x));
}
fn f_slices(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let c = vec2<f32>(floor(q.y * mix(40.0, 6.0, s)), 2.0);
    return vec3<f32>(q.x + (hash(c, 96.0) - 0.5) * a * 0.7 * (1.0 + 0.4 * sin(t * 0.3 + TAU * hash(c, 97.0))), q.y, 1.0);
}
fn f_dots(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let n = mix(110.0, 22.0, s);
    return vec3<f32>((floor(q * n) + 0.5) / n, mix(1.0, 1.5 * smoothstep(0.48, 0.30, length(fract(q * n) - 0.5)), a));
}
fn f_arches(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let w = mix(0.24, 0.85, s);
    let x = (fract(q.x / w + 0.5) - 0.5) * w;
    let spring = -0.42 + 0.42 * w;
    let d = select(abs(x), length(vec2<f32>(x, q.y - spring)), q.y < spring) - w * 0.42;
    return vec3<f32>(q, mix(1.0, smoothstep(0.003, -0.003, d), a));
}
fn f_spot(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let r = mix(0.2, 0.75, s);
    return vec3<f32>(q, mix(1.0, smoothstep(r + 0.32, r - 0.18, length(q * vec2<f32>(0.62, 1.0))), a));
}
fn f_pixel(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let n = mix(90.0, 9.0, s);
    let g = vec2<f32>(n / mix(1.0, 9.0, a), n);
    return vec3<f32>((floor(q * g) + 0.5) / g, 1.0);
}
fn f_prism(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let p = q * mix(7.0, 1.4, s);
    let k = vec2<f32>(p.x - p.y * 0.57735, p.y * 1.1547);
    let c = floor(k);
    let up = step(1.0, fract(k.x) + fract(k.y));
    let turn = TAU * hash(c * 2.0 + vec2<f32>(up, 0.0), 98.0);
    return vec3<f32>(q + vec2<f32>(cos(turn), sin(turn)) * a * 0.22, mix(1.0, 0.8 + 0.4 * hash(c * 2.0 + vec2<f32>(up, 0.0), 99.0), a));
}
fn f_lines(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    return vec3<f32>(q, 1.0 - a * 0.75 * smoothstep(0.35, 0.65, abs(fract(q.y * mix(200.0, 40.0, s)) - 0.5) * 2.0));
}
fn f_strips(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let n = mix(70.0, 10.0, s);
    let c = vec2<f32>(floor(q.x * n), 5.0);
    return vec3<f32>(q.x, q.y + (hash(c, 86.0) - 0.5) * a * 0.55, mix(1.0, smoothstep(0.5, 0.38, abs(fract(q.x * n) - 0.5)) * (0.55 + 0.7 * hash(c, 87.0)), a));
}
fn f_seams(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let n = mix(34.0, 5.0, s);
    let f = fract(q.y * n) - 0.5;
    return vec3<f32>(q.x, q.y + f * abs(f) * a * 1.6 / n * 2.0, 1.0 - a * 0.9 * smoothstep(0.42, 0.5, abs(f)));
}
fn f_fade(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let d = vec2<f32>(0.5 * u.view.x / u.view.y, 0.5) - abs(q);
    let w = mix(0.03, 0.4, s);
    return vec3<f32>(q, mix(1.0, smoothstep(0.0, w, d.x) * smoothstep(0.0, w, d.y), a));
}
fn f_poster(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    levels = floor(mix(2.0, 9.0, s));
    stepped = a;
    return vec3<f32>(q, 1.0);
}
fn f_shine(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let x = q.x + 0.45 * q.y - (fract(t * 0.07) - 0.5) * 3.4;
    let w = mix(0.05, 0.4, s);
    return vec3<f32>(q, 1.0 + a * 1.9 * exp(-(x * x) / (w * w)));
}
fn f_swirl(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let r = length(q);
    return vec3<f32>(rot(q, a * 4.0 * exp(-r / mix(0.12, 0.7, s)) * (1.0 + 0.12 * sin(t * 0.25))), 1.0);
}
fn f_bulge(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let r = length(q) / mix(0.2, 0.8, s);
    let k = select(1.0, mix(1.0, 0.35 + 0.65 * r * r, a), r < 1.0);
    return vec3<f32>(q * k, 1.0 + 0.35 * a * smoothstep(0.06, 0.0, abs(r - 1.0)));
}
fn f_wave(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let n = mix(26.0, 3.0, s);
    return vec3<f32>(q + a * 0.10 * vec2<f32>(sin(q.y * n + t * 0.7), cos(q.x * n - t * 0.6)), 1.0);
}
fn tri(x: f32) -> f32 { return abs(fract(x * 0.5) * 2.0 - 1.0); }
fn f_tunnel(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let r = length(q) + 0.0001;
    let z = mix(0.12, 0.7, s) / r + t * 0.12;
    let p = vec2<f32>((abs(atan2(q.x, -q.y)) / (0.5 * TAU) - 0.5) * 1.7, tri(z) - 0.5);
    return vec3<f32>(mix(q, p, a), mix(1.0, smoothstep(0.0, 0.32, r), a));
}
fn f_ball(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let big = mix(0.18, 0.62, a);
    let r = length(q) / big;
    if r >= 1.0 { return vec3<f32>(q * 1.5, (1.0 - s) * 0.6 + 0.35 * s * exp(-(r - 1.0) * 9.0)); }
    let n = turn2(vec3<f32>(q / big, sqrt(1.0 - r * r)), t * 0.12, 0.25);
    let p = vec2<f32>(tri(atan2(n.x, n.z) / TAU * 4.0) - 0.5, n.y * 0.5);
    return vec3<f32>(p * vec2<f32>(1.4, 1.0), 0.22 + 0.95 * sqrt(1.0 - r * r) + 0.9 * pow(r, 9.0));
}
fn f_plains(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let y = q.y - mix(-0.25, 0.25, s);
    let z = 0.30 / (abs(y) + 0.02);
    let p = vec2<f32>(q.x * z * 0.75, tri(z * 0.55 + t * 0.10) - 0.5);
    return vec3<f32>(mix(q, p, a), mix(1.0, smoothstep(0.0, 0.24, abs(y)), a));
}
fn f_rain(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    var o = vec2<f32>(0.0);
    var shine = 0.0;
    for (var i = 0; i < 3; i++) {
        let f = f32(i);
        let n = mix(22.0, 7.0, s) * (1.0 + 0.7 * f);
        let col = floor(q.x * n);
        let slide = t * (0.02 + 0.10 * hash(vec2<f32>(col, f), 81.0)) * step(0.55, hash(vec2<f32>(col, f), 82.0));
        let p = vec2<f32>(q.x, (q.y - slide) * 0.8) * n;
        let c = floor(p);
        if hash(c, 83.0 + f) > 0.55 { continue; }
        let d = p - c - 0.5 - (vec2<f32>(hash(c, 84.0 + f), hash(c, 85.0 + f)) - 0.5) * 0.45;
        let r = 0.10 + 0.17 * hash(c, 86.0 + f);
        let e = length(d) / r;
        if e < 1.0 {
            o = -d * (1.9 - e) * 2.2 / n * 3.0;
            shine = 0.55 * smoothstep(0.35, 0.0, length(d / r - vec2<f32>(-0.35, -0.4))) - 0.45 * smoothstep(0.65, 1.0, e);
        }
    }
    return vec3<f32>(q + o * a * 1.4, 1.0 + a * shine);
}
fn f_hexglass(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let n = mix(22.0, 4.5, s);
    let p = q * n;
    let g = vec2<f32>(1.0, 1.7320508);
    let x = p - g * floor(p / g + 0.5);
    let o = p - g * 0.5;
    let y = o - g * floor(o / g + 0.5);
    let f = select(y, x, dot(x, x) < dot(y, y));
    let c = (p - f) / n;
    let e = 0.5 - max(abs(f.x), dot(abs(f), vec2<f32>(0.5, 0.8660254)));
    let push = (vec2<f32>(hash(floor(c * n * 2.0 + 0.5), 87.0), hash(floor(c * n * 2.0 + 0.5), 88.0)) - 0.5) * 0.28;
    return vec3<f32>(mix(q, c + f / n * 0.35 + push, a), 1.0 - 0.75 * a * smoothstep(0.06, 0.01, e));
}
fn f_beads(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let n = mix(42.0, 9.0, s);
    let p = q * n + vec2<f32>(0.5 * (floor(q.y * n) - 2.0 * floor(floor(q.y * n) * 0.5)), 0.0);
    let f = fract(p) - 0.5;
    let r = length(f) * 2.0;
    let bend_in = f * (1.0 - 2.6 * smoothstep(0.0, 1.0, r)) / n * 3.0;
    let dot_light = smoothstep(1.0, 0.86, r) * (0.85 + 0.5 * smoothstep(0.5, 0.0, length(f + vec2<f32>(0.16, 0.18)) * 2.4));
    return vec3<f32>(mix(q, q - f / n + bend_in, a), mix(1.0, dot_light, a));
}
fn f_folds(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let n = mix(16.0, 2.5, s);
    let x = (q.x + 0.18 * q.y) * n + 0.35 * sin(t * 0.15);
    let up = fract(x * 0.5) < 0.5;
    let f = fract(x);
    let h = select(1.0 - f, f, up);
    return vec3<f32>(q + vec2<f32>(0.10, 0.16) * a * (h - 0.5), 1.0 + a * (select(-0.38, 0.30, up) + 0.25 * (h - 0.5)));
}
fn f_heat(q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    let n = mix(16.0, 4.0, s);
    let o = vec2<f32>(vnoise(vec2<f32>(q.x * n, q.y * n * 0.6 + t * 0.9)), vnoise(vec2<f32>(q.x * n + 7.0, q.y * n * 0.6 + t * 0.8))) - 0.5;
    return vec3<f32>(q + o * a * 0.11, 1.0);
}
fn bend(kind: u32, q: vec2<f32>, a: f32, s: f32, t: f32) -> vec3<f32> {
    switch kind {
        case 0u: { return f_flute(q, a, s, t); }
        case 1u: { return f_frost(q, a, s, t); }
        case 2u: { return f_mirror(q, a, s, t); }
        case 3u: { return f_kaleido(q, a, s, t); }
        case 4u: { return f_panels(q, a, s, t); }
        case 5u: { return f_ripple(q, a, s, t); }
        case 6u: { return f_slices(q, a, s, t); }
        case 7u: { return f_dots(q, a, s, t); }
        case 8u: { return f_arches(q, a, s, t); }
        case 9u: { return f_spot(q, a, s, t); }
        case 10u: { return f_pixel(q, a, s, t); }
        case 11u: { return f_prism(q, a, s, t); }
        case 12u: { return f_lines(q, a, s, t); }
        case 13u: { return f_strips(q, a, s, t); }
        case 14u: { return f_seams(q, a, s, t); }
        case 15u: { return f_fade(q, a, s, t); }
        case 16u: { return f_poster(q, a, s, t); }
        case 17u: { return f_shine(q, a, s, t); }
        case 18u: { return f_swirl(q, a, s, t); }
        case 19u: { return f_bulge(q, a, s, t); }
        case 20u: { return f_wave(q, a, s, t); }
        case 21u: { return f_tunnel(q, a, s, t); }
        case 22u: { return f_ball(q, a, s, t); }
        case 23u: { return f_plains(q, a, s, t); }
        case 24u: { return f_rain(q, a, s, t); }
        case 25u: { return f_hexglass(q, a, s, t); }
        case 26u: { return f_beads(q, a, s, t); }
        case 27u: { return f_folds(q, a, s, t); }
        case 28u: { return f_heat(q, a, s, t); }
        default: { return vec3<f32>(q, 1.0); }
    }
}

// A layer can lean back or sideways, like a floor or a wall. z: how far away, for a soft end at the horizon.
fn lean(q: vec2<f32>, tilt: vec2<f32>) -> vec3<f32> {
    let w = 1.0 - (q.y * tan(tilt.x) + q.x * tan(tilt.y)) / 1.15;
    if w < 0.03 { return vec3<f32>(q, 0.0); }
    return vec3<f32>(q.x / w / cos(tilt.y), q.y / w / cos(tilt.x), smoothstep(0.03, 0.3, w));
}

@fragment
fn fs(@builtin(position) at: vec4<f32>) -> @location(0) vec4<f32> {
    let p = (at.xy - 0.5 * u.view.xy) / u.view.y;
    var q = p;
    var gate = 1.0;
    for (var i = 0u; i < u32(u.count.y); i++) {
        let f = u.filters[i];
        let r = bend(u32(f.x), q, f.y, f.z, f.w);
        q = r.xy;
        gate *= r.z;
    }
    let away = max(abs(p - u.words.xy) - u.words.zw, vec2<f32>(0.0));
    let m = u.count.z * exp(-dot(away, away) * 46.0);
    // A slow field decides where the second colour of the palette takes over.
    let field = smoothstep(0.32, 0.72, vnoise(q * 1.35 + vec2<f32>(u.view.z * 0.021, 5.0 - u.view.z * 0.017)));
    var c = u.ground.rgb * (0.72 + 0.56 * vnoise(q * 1.1 + vec2<f32>(9.0, u.view.z * 0.03)));
    if u.count.w > 0.0 {
        // Mirrored past its edges, for a filter that looks outside.
        let n = fract((q * u.view.y / u.view.xy + 0.5) * 0.5) * 2.0;
        c = textureSampleLevel(tex_d, smp, 1.0 - abs(1.0 - n), 0.0).rgb;
        if levels > 0.0 {
            let light = sqrt(max(c.r, max(c.g, c.b))) + 0.0001;
            let step = floor(light * levels + 0.5) / levels;
            c *= mix(1.0, step * step / (light * light), stepped);
        }
    }
    for (var i = 0u; i < u32(u.count.x); i++) {
        let l = u.layers[i];
        let size = mix(9.0, 1.6, l.high.w);
        let push = vec2<f32>(vnoise(q * size + vec2<f32>(l.a.w * 0.11, 2.0)), vnoise(q * size + vec2<f32>(13.0, l.a.w * 0.09))) - 0.5;
        let g = lean(q - l.c.zw, l.e.xy);
        if g.z <= 0.0 { continue; }
        var s = rot(g.xy + push * l.b.w * mix(0.12, 0.75, l.high.w), -l.c.y) / l.c.x;
        if l.e.z > 1.0 {
            // Side by side, every other one mirrored, so the seams meet.
            let w = vec2<f32>(u.view.x / u.view.y, 1.0);
            let n = s / w * l.e.z + 0.5;
            let o = floor(n);
            s = (fract(n) - 0.5) * w * (1.0 - 2.0 * abs(o - 2.0 * floor(o * 0.5)));
        }
        own = vec4<f32>(0.0);
        under = c;
        lamp_c = l.low.rgb;
        drawn_as = l.e.w;
        lamp_a = l.peak.rgb;
        lamp_b = mix(l.high.rgb, l.second.rgb, l.d.w);
        let r = shape(u32(l.a.x), s, l.a.w + l.d.z * 173.0, l.b.xyz, l.d.z, vec2<f32>(l.peak.w, l.second.w));
        var v = pow(clamp(r.x, 0.0, 1.35), mix(0.55, 2.4, l.d.y)) * l.d.x * mix(1.0, 0.45, m);
        if levels > 0.0 { v = mix(v, floor(v * levels + 0.5) / levels, stepped); }
        let second = clamp(field * l.d.w + shade * l.d.w, 0.0, 1.0);
        shade = 0.0;
        let low = mix(l.low.rgb, l.second.rgb, second);
        let high = mix(l.high.rgb, l.second.rgb * 1.5, second * 0.72);
        let tone = mix(mix(low, high, smoothstep(0.08, 0.6, v)), l.peak.rgb, smoothstep(0.55, 1.1, v));
        var light = tone * v;
        light /= max(1.0, max(light.r, max(light.g, light.b)));
        light = mix(light, own.rgb * pow(max(max(own.r, max(own.g, own.b)), 0.001), mix(-0.3, 0.8, l.d.y)) * l.d.x * mix(1.0, 0.45, m), own.a);
        // The hottest parts are brighter than white: the lens turns that into glow.
        let hot = light * 1.6 * smoothstep(0.82, 1.3, v) * (1.0 - own.a);
        let op = l.a.z * area(u32(l.low.w), p) * g.z;
        switch u32(l.a.y) {
            case 0u: { c = mix(c, light + hot + u.ground.rgb * 0.5 * (1.0 - clamp(v, 0.0, 1.0)) * (1.0 - own.a), clamp(r.y, 0.0, 1.0) * op); }
            case 1u: { c = c + (light + hot) * op; }
            case 2u: { let a = clamp(light * op, vec3<f32>(0.0), vec3<f32>(1.0)); c = c + a - min(c, vec3<f32>(1.0)) * a + hot * op; }
            case 3u: { c = c * mix(1.0, clamp(v * 1.35, 0.0, 1.6), op); }
            case 4u: { c = mix(c, abs(c - light), op); }
            default: { c = mix(c, c * (0.35 + 2.4 * light + 0.9 * v), op); }
        }
    }
    return vec4<f32>(max(c * gate * u.post.x, vec3<f32>(0.0)), 1.0);
}
