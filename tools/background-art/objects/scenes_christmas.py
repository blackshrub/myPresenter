"""Advent, Christmas, Epiphany"""
from kit import *
from scenes_good_friday import place, rope
from mathutils import Euler


# ---- small helpers
def unit(v): v = np.asarray(v, float); return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-12)
def smooth(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def frame(d, up=(0, 0, 1), roll=0.0):
    """Rotation whose z runs along d and whose x turns with roll."""
    z = unit(d); u = np.asarray(up, float); x = np.cross(u, z); x = x if np.linalg.norm(x) > 1e-3 else np.cross([1.0, 0, 0], z); x = unit(x); y = np.cross(z, x); c, s = math.cos(roll), math.sin(roll); return np.stack([x * c + y * s, y * c - x * s, z], 1)
def put(me, at, rot=np.eye(3), s=1.0, name='inst'):
    """One more copy of a mesh that is stored once."""
    o = bpy.data.objects.new(name, me); m = np.eye(4); m[:3, :3] = np.asarray(rot) * s; m[:3, 3] = at; o.matrix_world = Matrix(m); bpy.context.collection.objects.link(o); return o
def data(name, part, mat, smooth=True):
    """A mesh for put(): the first object is removed again."""
    o = mesh(name, *part[:2], mat, part[2] if len(part) > 2 else None, smooth); me = o.data; bpy.data.objects.remove(o); return me
def lathe(prof, m=160, wob=0.0, seed=0, close=True):
    """Turned shape. prof (n,2): radius and height."""
    p = np.asarray(prof, float); a = np.arange(m) / m * 2 * np.pi; r = p[:, :1] * np.ones(m); z = p[:, 1:] * np.ones(m); V = np.stack([r * np.cos(a), r * np.sin(a), z], -1)
    if wob: V[..., :2] *= 1 + wob * (fbm(V * 5 / max(p[:, 0].max(), 1e-6) * .4 + seed * 7.7, 3)[..., None] - .5) * 2
    s = np.r_[0, np.cumsum(np.hypot(*np.diff(p, axis=0).T))]; uv = np.stack([np.repeat(np.arange(m)[None] / m, len(p), 0), np.repeat(s[:, None], m, 1)], -1); return V.reshape(-1, 3), grid_faces(len(p), m), uv.reshape(-1, 2)
def curve(pts, n=200):
    """Smooth line through points (Catmull-Rom)."""
    P = np.asarray(pts, float); P = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]]); k = len(P) - 3; t = np.linspace(0, k - 1e-9, n); i = t.astype(int); f = (t - i)[:, None]; a, b, c, d = P[i], P[i + 1], P[i + 2], P[i + 3]
    return .5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f ** 2 + (3 * b - a - 3 * c + d) * f ** 3)
def node(n, l, kind, *ins, op=None, **props):
    """A shader node with its inputs: a value or an output."""
    x = n.new('ShaderNode' + kind)
    if op: x.operation = op
    for a, v in props.items(): setattr(x, a, v)
    for i, v in enumerate(ins):
        if v is None: continue
        if hasattr(v, 'links'): l.new(v, x.inputs[i])
        else: x.inputs[i].default_value = v
    return x
def ramp(n, l, fac, stops):
    r = n.new('ShaderNodeValToRGB'); e = r.color_ramp.elements
    while len(e) < len(stops): e.new(.5)
    for x, (p, c) in zip(e, stops): x.position = p; x.color = (*c, 1)
    l.new(fac, r.inputs[0]); return r.outputs[0]
def hidden(o, *what):
    """Seen by the camera, but left out of the given kinds of light path"""
    for w in what: setattr(o, 'visible_' + w, False)
    return o

# ---- fir, cones, berries
def needle_mat(tone=(1, 1, 1), name='needle'):
    m, n, l = new_mat(name); b = n['Principled BSDF']; uv = n.new('ShaderNodeUVMap'); s = node(n, l, 'SeparateXYZ', uv.outputs[0]); oi = n.new('ShaderNodeObjectInfo'); f = node(n, l, 'Math', s.outputs[0], .72, op='MULTIPLY'); f = node(n, l, 'Math', f.outputs[0], node(n, l, 'Math', oi.outputs['Random'], .28, op='MULTIPLY').outputs[0], op='ADD')
    c = ramp(n, l, f.outputs[0], [(0, (.010, .030, .012)), (.4, (.018, .062, .024)), (.75, (.040, .105, .040)), (.93, (.085, .150, .050)), (1, (.16, .15, .05))])
    tip = node(n, l, 'MapRange', s.outputs[1], 0, 1, .55, 1.5); mx = node(n, l, 'VectorMath', c, op='SCALE'); l.new(tip.outputs[0], mx.inputs['Scale']); t = node(n, l, 'VectorMath', mx.outputs[0], tone, op='MULTIPLY')
    l.new(t.outputs[0], b.inputs['Base Color']); b.inputs['Roughness'].default_value = .42; b.inputs['Specular IOR Level'].default_value = .45; b.inputs['Sheen Weight'].default_value = .08; return m
def needles(P, T, N, length, width, g, dens, spread=(35, 75), flat=.0, up=.0):
    """Needles around a twig with points P, directions T and a normal N per point."""
    n = dens; k = np.sort(g.uniform(0, 1, n)) * (len(P) - 1.001); i = k.astype(int); f = (k - i)[:, None]; p = P[i] * (1 - f) + P[i + 1] * f; t = T[i]; a = np.arange(n) * 2.399963 + g.normal(0, .35, n)
    a = a - flat * np.sin(2 * a) * .5; b = np.cross(t, N[i]); out = N[i] * np.sin(a)[:, None] + b * np.cos(a)[:, None]; x = k / (len(P) - 1); ang = np.radians(spread[1] + (spread[0] - spread[1]) * x ** 1.5 + g.normal(0, 7, n)); d = unit(t * np.cos(ang)[:, None] + out * np.sin(ang)[:, None] + np.array([0, 0, up]))
    L = length * g.uniform(.72, 1.1, n) * (.55 + .45 * np.clip(x * 9, 0, 1)) * (1 - .45 * smooth(.8, 1, x)); q = np.array([0, .12, .5, .85, 1.0]); w = np.array([.45, .85, 1.0, .7, .08]) * width; bend = unit(t - d * (t * d).sum(-1, keepdims=True)) * (g.uniform(.02, .16, n) * L)[:, None]
    c = p[:, None] + d[:, None] * (L[:, None] * q)[..., None] + bend[:, None] * (q ** 2)[None, :, None]; side = unit(np.cross(d, out)); nor = np.cross(side, d); r = np.stack([side * 1.0, nor * .42, -side * 1.0, -nor * .3], 1)
    V = (c[:, :, None] + r[:, None] * w[None, :, None, None]).reshape(-1, 3); F = grid_faces(5, 4)[None] + (np.arange(n) * 20)[:, None, None]; u = np.stack([np.repeat(g.uniform(0, 1, n), 20), np.tile(np.repeat(q, 4), n)], -1); return V, F.reshape(-1, 4), u
def twig(P, r0, r1, g):
    P = np.asarray(P); T = unit(np.gradient(P, axis=0)); v = np.array([0, 0, 1.0]); N = unit(v - T * (T @ v)[:, None]); return T, N, sweep(P, np.linspace(r0, r1, len(P)), 8, .1, int(g.integers(99)))
def sprig(seed, side=5, needle=.15, width=.0085, dens=230, droop=.10, flat=.35, spread=(28, 68)):
    """A fir tip of length 1 along z, spread out in the x-z plane, upper side +y. Returns needles and wood."""
    g = np.random.default_rng(seed); t = np.linspace(0, 1, 30); wob = g.normal(0, .04, 2); main = np.stack([wob[0] * np.sin(t * 3) + g.normal(0, .06) * t ** 2, -droop * t ** 2 + wob[1] * .5 * np.sin(t * 4), t], -1); up = np.array([0, 1.0, 0]); ne, wo = [], []
    def one(P, d, r):
        T = unit(np.gradient(P, axis=0)); N = unit(up - T * (T @ up)[:, None]); ne.append(needles(P, T, N, needle, width, g, d, spread, flat)); wo.append(sweep(P, np.linspace(r, r * .45, len(P)), 7, .12, int(g.integers(99))))
    one(main, dens, .013)
    for i in range(side):
        x = .16 + .56 * (i + g.uniform(-.2, .2)) / max(side - 1, 1); s = 1 if i % 2 else -1; L = (.62 - .42 * x) * g.uniform(.8, 1.2); a = math.radians(g.uniform(36, 52)); c = main[int(x * 29)]; u = np.linspace(0, 1, 16)[:, None]; d = np.array([s * math.sin(a), g.uniform(-.12, .1), math.cos(a)]); one(c + d * L * u + np.array([-s * .10, -droop * .6, .08]) * L * u ** 2, int(dens * L * 1.25), .009)
    return join(ne), join(wo)
def fir(seeds=6, tone=(1, 1, 1), **k):
    """Meshes of different fir tips, each with needles and wood in one."""
    leaf = needle_mat(tone); wood = plain('twig', (.10, .055, .028), .85, noise_scale=30, bump=.4); out = []
    for i in range(seeds):
        a, b = sprig(100 + i, **k); V, F, U = join([a, b]); me = data('fir', (V, F, U), leaf); me.materials.append(wood); ix = np.zeros(len(me.polygons), np.int32); ix[len(a[1]):] = 1; me.polygons.foreach_set('material_index', ix); out.append(me)
    return out
def cone_data(seed=0, scales=95, long=1.0, wide=.36):
    """A pine cone of length 1 along z, tip up, scales open."""
    g = np.random.default_rng(seed); parts = []
    for i in range(scales):
        x = (i + .5) / scales; z = .04 + .93 * x ** .92; a = i * 2.399963 + g.normal(0, .05); R = wide * (np.sin(np.pi * (x * .86 + .10)) ** .75); core = R * .42; L = (R - core) * 1.38 + .05; W = .105 * (.55 + .75 * np.sin(np.pi * np.clip(x + .12, 0, 1)) ** .8); lift = math.radians(4 + 62 * x ** 1.1 + g.normal(0, 3))
        u, v = np.meshgrid(np.linspace(0, 1, 9), np.linspace(-1, 1, 9), indexing='ij'); w = W * (.42 + .75 * u ** .7) * np.sqrt(np.clip(1 - np.clip((u - .62) / .40, 0, 1) ** 2.2, .02, 1)); ex = u * L; hump = .022 * (1 - v ** 2) * smooth(.45, .9, u); curl = .055 * u ** 3
        top = np.stack([ex, v * w, curl + hump - .035 * v ** 2 * u + .012], -1); bot = top - np.stack([0 * u, 0 * u, .014 + .024 * smooth(.5, .92, u) * (1 - v ** 2)], -1); spike = np.exp(-((u - .86) / .07) ** 2 - (v / .3) ** 2) * .022; top[..., 2] += spike; top[..., 0] += spike * .4
        P = np.concatenate([top.reshape(-1, 3), bot.reshape(-1, 3)]); c, s = math.cos(lift), math.sin(lift); P = np.stack([P[:, 0] * c - P[:, 2] * s, P[:, 1], P[:, 0] * s + P[:, 2] * c], -1) + [core, 0, z * long - .02]; c, s = math.cos(a), math.sin(a); P = np.stack([P[:, 0] * c - P[:, 1] * s, P[:, 0] * s + P[:, 1] * c, P[:, 2]], -1)
        f = grid_faces(9, 9, False); e = [(j, j + 1, j + 82, j + 81) for j in range(72, 80)] + [(j * 9 + 9, j * 9, j * 9 + 81, j * 9 + 90) for j in range(8)] + [(j * 9 + 8, j * 9 + 17, j * 9 + 98, j * 9 + 89) for j in range(8)]; F = np.concatenate([f, f[:, ::-1] + 81, np.array(e)[:, ::-1]]); uv = np.stack([np.tile(u.ravel(), 2), np.full(162, g.uniform())], -1); parts.append((P, F, uv))
    zc = np.linspace(0, 1, 20); parts.append(lathe(np.stack([wide * .45 * np.sin(np.pi * (zc * .86 + .10)) ** .75, zc * .97], -1), 24)); return join(parts)
def cone_mat():
    m, n, l = new_mat('cone'); b = n['Principled BSDF']; uv = n.new('ShaderNodeUVMap'); s = node(n, l, 'SeparateXYZ', uv.outputs[0]); co = n.new('ShaderNodeTexCoord'); t = node(n, l, 'TexNoise', co.outputs['Object']); t.inputs['Scale'].default_value = 22; t.inputs['Detail'].default_value = 6
    f = node(n, l, 'Math', s.outputs[0], node(n, l, 'MapRange', t.outputs[0], .3, .7, -.16, .16).outputs[0], op='ADD'); c = ramp(n, l, f.outputs[0], [(0, (.018, .008, .004)), (.5, (.062, .027, .012)), (.8, (.17, .083, .036)), (.92, (.30, .175, .088)), (1, (.22, .12, .06))]); l.new(c, b.inputs['Base Color']); b.inputs['Roughness'].default_value = .6; bm = node(n, l, 'Bump', .5, .012); l.new(t.outputs[0], bm.inputs['Height']); l.new(bm.outputs[0], b.inputs['Normal']); return m
def berry_data(m=36):
    a = np.linspace(-np.pi / 2, np.pi / 2, 26); r = np.cos(a); z = np.sin(a) * .96; z = z - .16 * np.exp(-(r / .16) ** 2) * (z > 0); return lathe(np.stack([np.maximum(r, .003), z], -1), m)
def berry_mat(c=(.42, .012, .012)):
    m = plain('berry', c, .22, noise_scale=1.3, noise_mix=.8, color2=(c[0] * .4, c[1] * .4, c[2] * .5), coat=.6, sss=.12); return m
def berries(at, d, me, stem, g, n=5, r=.014, spread=.045):
    """A cluster on thin stems"""
    d = unit(d); q = frame(d)
    for i in range(n):
        a = i * 2.4 + g.uniform(0, 1); k = spread * math.sqrt((i + .4) / n); e = np.array(at) + q @ np.array([math.cos(a) * k, math.sin(a) * k, r * g.uniform(1.4, 3.2)]); put(me, e, frame(unit(e - np.array(at)) + g.normal(0, .3, 3)), r * g.uniform(.82, 1.12)); s = curve([np.array(at) - d * .02, (np.array(at) + e) / 2 + d * .004, e], 8); mesh('stalk', *sweep(s, r * .11, 6)[:2], stem)

# ---- candles
def flame_mat(power, fire=False):
    m, n, l = new_mat('fire'); uv = n.new('ShaderNodeUVMap'); s = node(n, l, 'SeparateXYZ', uv.outputs[0]); lw = n.new('ShaderNodeLayerWeight'); lw.inputs[0].default_value = .5; face = lw.outputs['Facing']
    body = ramp(n, l, s.outputs[1], [(0, (.05, .10, .55)), (.10, (.30, .20, .30)), (.22, (1, .50, .14)), (.45, (1, .74, .34)), (.72, (1, .68, .26)), (1, (1, .42, .08))] if not fire else [(0, (1, .60, .20)), (.4, (1, .55, .16)), (.75, (1, .36, .07)), (1, (.9, .20, .03))]); edge = node(n, l, 'Mix', node(n, l, 'MapRange', face, .25, .9, 0, 1).outputs[0], data_type='RGBA'); l.new(body, edge.inputs[6]); edge.inputs[7].default_value = (1, .33, .05, 1)
    hot = ramp(n, l, s.outputs[1], [(0, (.10,) * 3), (.12, (.22,) * 3), (.32, (.85,) * 3), (.5, (1,) * 3), (.85, (.8,) * 3), (1, (.35,) * 3)] if not fire else [(0, (1,) * 3), (.5, (.7,) * 3), (1, (.22,) * 3)]); pw = node(n, l, 'Math', hot, power, op='MULTIPLY'); GLOW.append((pw.inputs[1], power)); e = node(n, l, 'Emission', edge.outputs[2], pw.outputs[0])
    seen = node(n, l, 'MapRange', face, .45, .98, 1, 0); low = node(n, l, 'MapRange', s.outputs[1], 0, .16, .25, 1); al = node(n, l, 'Math', seen.outputs[0], low.outputs[0], op='MULTIPLY'); mx = node(n, l, 'MixShader', al.outputs[0], n.new('ShaderNodeBsdfTransparent').outputs[0], e.outputs[0]); l.new(mx.outputs[0], n['Material Output'].inputs[0]); return m
def flame(at, h=.10, seed=0, power=6.0, light=2.0, width=.135, fire=False, bend=1.0):
    """A candle flame with its foot at `at`: its shape and its light."""
    g = np.random.default_rng(seed); t = np.linspace(0, 1, 48); r = np.sqrt(t) * (1 - t) ** .85; r = r / r.max() * width * h; r[0] = r[-1] = h * .002; V, F, U = lathe(np.stack([r, t * h], -1), 36); k = np.clip(V[:, 2] / h, 0, 1); lean = g.uniform(-.10, .10, 2) * bend; V[:, 0] += (lean[0] * k ** 2 + .025 * bend * np.sin(k * 5 + seed)) * h * k; V[:, 1] += lean[1] * k ** 2 * h; U = np.stack([U[:, 0], k], -1)
    hidden(mesh('fire', V + np.array(at), F, flame_mat(power, fire), U), 'shadow', 'diffuse'); lamp((at[0], at[1], at[2] + h * .45), light, h * .16, (1, .62, .30))
def wax_mat(color, top, shine=.10, warm=(1, .42, .12), reach=.05, power=1.2, deep=.03, name='candle', rough=.42):
    """Wax: light goes into it, and near the flame it glows from within."""
    m, n, l = new_mat(name); b = n['Principled BSDF']; co = n.new('ShaderNodeTexCoord'); t = node(n, l, 'TexNoise', co.outputs['Object']); t.inputs['Scale'].default_value = 26; t.inputs['Detail'].default_value = 6; c = ramp(n, l, t.outputs[0], [(.3, tuple(x * .88 for x in color)), (.7, tuple(min(1, x * 1.12) for x in color))]); l.new(c, b.inputs['Base Color'])
    b.inputs['Roughness'].default_value = rough; b.inputs['Coat Weight'].default_value = .25; b.inputs['Coat Roughness'].default_value = .25; b.inputs['Subsurface Weight'].default_value = .85; b.inputs['Subsurface Scale'].default_value = deep; b.inputs['Subsurface Radius'].default_value = (1, .45, .28); bm = node(n, l, 'Bump', .25, .004); l.new(t.outputs[0], bm.inputs['Height']); l.new(bm.outputs[0], b.inputs['Normal'])
    s = node(n, l, 'SeparateXYZ', n.new('ShaderNodeNewGeometry').outputs['Position']); f = node(n, l, 'Math', node(n, l, 'Math', node(n, l, 'Math', s.outputs[2], top, op='SUBTRACT').outputs[0], reach, op='DIVIDE').outputs[0], op='EXPONENT', use_clamp=True); st = node(n, l, 'Math', f.outputs[0], power, op='MULTIPLY'); GLOW.append((st.inputs[1], power)); mix = [min(1, .35 * w + .65 * w * (x * 1.6 + .15)) for w, x in zip(warm, color)]; b.inputs['Emission Color'].default_value = (*mix, 1); l.new(st.outputs[0], b.inputs['Emission Strength']); return m
def candle(at, r, h, color, seed=0, runs=7, fh=None, light=2.0, sink=.022, dip=.012, power=1.2, fpower=6.0, reach=None, m=260, lit=True):
    """A thick candle that has burned for a while: uneven edge, pool, wax runs, wick and flame."""
    g = np.random.default_rng(seed); a = np.arange(m) / m * 2 * np.pi; ring = np.stack([np.cos(a), np.sin(a), 0 * a], -1); low = np.zeros(m); drips = []
    for i in range(runs): c = g.uniform(0, 2 * np.pi); drips.append((c, g.uniform(.07, .17), g.uniform(.12, .80) * h * g.uniform(.5, 1), g.uniform(.05, .13) * r, g.uniform(0, 9))); low += np.exp(-((np.angle(np.exp(1j * (a - c)))) / .22) ** 2) * dip * .6
    top = h - low - dip * 1.3 * (fbm(ring * 1.6 + seed * 3.3, 3) - .45); n = 230; t = np.linspace(0, 1, n)[:, None]; Z = t * (top - r * .06)[None]; q = np.stack([np.cos(a) * np.ones_like(Z), np.sin(a) * np.ones_like(Z), Z / r], -1); R = r * (1 + .022 * (fbm(q * 1.1 + seed, 3) - .5) + .012 * (noise(q * [3, 3, 7] + seed) - .5)); D = np.zeros_like(R)
    for c, w, L, amp, s in drips:
        zz = top[None] - Z; wig = .10 * (noise(np.stack([zz / r * 1.6, 0 * zz + s, 0 * zz], -1)) - .5) * np.clip(zz / r, 0, 1); da = np.angle(np.exp(1j * (a[None] - c - wig))); u = zz / L; wide = w * (.80 + .35 * np.exp(-((u - .97) / .10) ** 2) + .5 * np.exp(-u * 9)); body = np.sqrt(np.clip(1 - (da / wide / 1.5) ** 2, 0, 1)); end = np.sqrt(np.clip(1 - np.clip((u - .93) / .09, 0, 1) ** 2, 0, 1)); D = np.maximum(D, amp * body * end * (.62 + .10 * np.sin(u * 7 + s) + .55 * np.exp(-((u - .95) / .06) ** 2)))
    # drops that have set at the foot
    foot = np.exp(-(Z / (r * .10)) ** 2) * r * (.05 + .16 * np.clip(fbm(ring * 2.2 + seed * 5, 3) - .38, 0, 1) * 2); R = R + D + foot; V = [np.stack([R * np.cos(a), R * np.sin(a), Z], -1)]
    rim = []; pool = top.min() - sink
    for u in np.linspace(.12, 1, 9): x = u * np.pi / 2; rr = R[-1] - r * .075 * (1 - math.cos(x)) * 1.6; zz = Z[-1] + r * .06 * math.sin(x); rim.append(np.stack([rr * np.cos(a), rr * np.sin(a), zz], -1))
    edge = np.hypot(rim[-1][:, 0], rim[-1][:, 1])
    for u in np.linspace(.06, 1, 26): rr = edge * (1 - u) + r * .03 * u; k = smooth(0, .42, u); zz = (Z[-1] + r * .06) * (1 - k) + pool * k + r * .02 * noise(np.stack([rr * np.cos(a) / r * 3, rr * np.sin(a) / r * 3, 0 * a + seed], -1)) * (k < .98); rim.append(np.stack([rr * np.cos(a), rr * np.sin(a), zz], -1))
    V = np.concatenate([V[0], np.stack(rim)]); mat = wax_mat(color, at[2] + h - dip * .5, reach=reach or r * .85, power=power, deep=r * .45); mesh('candle', V.reshape(-1, 3) + np.array(at), grid_faces(len(V), m), mat)
    wl = r * .42 if fh is None else fh * .24; w = curve([(0, 0, pool - .01), (.0, 0, pool + wl * .5), (wl * .10, -.02 * wl, pool + wl * .85), (wl * .30, -.05 * wl, pool + wl)], 24); mesh('wick', *sweep(w + np.array(at), r * .045, 10, .35, seed)[:2], plain('wick', (.012, .009, .008), .9)); f = fh or r * 1.5
    if lit: flame((at[0] + wl * .08, at[1], at[2] + pool + wl * .38), f, seed, fpower, light)

# ---- scenes
CAM_W = (0, -4.6, 2.35)
def wreath(burning):
    """The Advent wreath with the candles of this week burning: purple, purple, rose, purple"""
    g = np.random.default_rng(5); tips = fir(6); R, tube = .415, .066
    th = np.linspace(0, 2 * np.pi, 400, endpoint=False); core = np.stack([R * np.cos(th), R * np.sin(th), .05 + 0 * th], -1); mesh('core', *sweep(core, tube * .62, 20, .3, 3, True)[:2], plain('core', (.014, .02, .010), .95))
    for i in range(430):
        a = i * 2.399963 + g.normal(0, .1); ph = g.uniform(-.35, np.pi + .35); rad = np.array([math.cos(a), math.sin(a), 0]); tan = np.array([-math.sin(a), math.cos(a), 0]); out = rad * math.cos(ph) + np.array([0, 0, 1]) * math.sin(ph); p = rad * R + np.array([0, 0, .05]) + out * tube * g.uniform(.25, .8)
        d = tan * g.uniform(.75, 1.1) + out * g.uniform(.22, .75) + np.array([0, 0, -.05]) + g.normal(0, .12, 3); put(tips[i % 6], p, frame(d, out, g.uniform(-.5, .5) + np.pi), g.uniform(.13, .20))
    cones = data('cone', cone_data(1), cone_mat()); bm = data('berry', berry_data(), berry_mat()); stem = plain('stalk', (.06, .05, .02), .8)
    for i, c in enumerate([(.115, .018, .20), (.115, .018, .20), (.62, .16, .22), (.115, .018, .20)]):
        a = math.radians([214, 322, 38, 142][i]); on = i < burning; candle((R * math.cos(a), R * math.sin(a), .055), .058, [.245, .30, .335, .275][i] if on or burning == 4 else .335, c, 11 + i, 7 if on else 0, .088, light=.55, fpower=5, power=.8 if on else 0, lit=on)
    for a, k, s in ((268, .13, .115), (281, .02, .10), (352, .09, .11), (178, .10, .115), (92, .06, .10), (236, .02, .085)):
        x = math.radians(a); rad = np.array([math.cos(x), math.sin(x), 0]); d = rad * g.uniform(.3, .9) + np.array([0, 0, g.uniform(.25, .8)]) + g.normal(0, .3, 3); put(cones, rad * (R + k * .5) + np.array([0, 0, .105]) - unit(d) * s * .3, frame(d, roll=g.uniform(0, 6)), s)
    for a, k in ((250, .02), (257, -.03), (292, .03), (300, -.02), (340, .01), (8, .02), (196, .02), (165, -.01), (120, 0), (70, .01), (20, -.02), (274, -.05)):
        x = math.radians(a); rad = np.array([math.cos(x), math.sin(x), 0]); berries(rad * (R + k) + np.array([0, 0, .118]), rad * g.uniform(-.1, .6) + np.array([0, -.2, 1]), bm, stem, g, int(g.integers(3, 7)), .0135, .034)

def metal(name, color, dirt, rough=.28, scale=5, amount=.5, cavity=1.0, bump=.15, coat=0.0):
    """Old metal: bright where it is touched, dark and dull in the hollows."""
    m, n, l = new_mat(name); b = n['Principled BSDF']; co = n.new('ShaderNodeTexCoord'); t = node(n, l, 'TexNoise', co.outputs['Object']); t.inputs['Scale'].default_value = scale; t.inputs['Detail'].default_value = 9; t.inputs['Roughness'].default_value = .62; ge = n.new('ShaderNodeNewGeometry')
    hol = node(n, l, 'MapRange', ge.outputs['Pointiness'], .40, .515, cavity, 0); spot = node(n, l, 'MapRange', t.outputs[0], .5, .74, 0, amount); f = node(n, l, 'Math', hol.outputs[0], spot.outputs[0], op='ADD', use_clamp=True); mx = node(n, l, 'Mix', f.outputs[0], data_type='RGBA'); mx.inputs[6].default_value = (*color, 1); mx.inputs[7].default_value = (*dirt, 1); l.new(mx.outputs[2], b.inputs['Base Color'])
    l.new(node(n, l, 'MapRange', f.outputs[0], 0, 1, 1, .35).outputs[0], b.inputs['Metallic']); fine = node(n, l, 'TexNoise', co.outputs['Object']); fine.inputs['Scale'].default_value = scale * 9; fine.inputs['Detail'].default_value = 5; r = node(n, l, 'Math', node(n, l, 'MapRange', f.outputs[0], 0, 1, rough, .72).outputs[0], node(n, l, 'MapRange', fine.outputs[0], .3, .7, -.07, .10).outputs[0], op='ADD'); l.new(r.outputs[0], b.inputs['Roughness'])
    bm = node(n, l, 'Bump', bump, .004); l.new(fine.outputs[0], bm.inputs['Height']); l.new(bm.outputs[0], b.inputs['Normal']); b.inputs['Coat Weight'].default_value = coat; b.inputs['Coat Roughness'].default_value = .06; return m
def velvet(name, c):
    m = plain(name, c, .78, noise_scale=90, noise_mix=.9, color2=tuple(x * .55 for x in c), bump=.12); b = m.node_tree.nodes['Principled BSDF']; b.inputs['Sheen Weight'].default_value = 1; b.inputs['Sheen Roughness'].default_value = .35; b.inputs['Sheen Tint'].default_value = (1, .45, .42, 1); b.inputs['Specular IOR Level'].default_value = .25; return m
def strip(path, wide, across, mat, fold=0.0, folds=3, gather=None, cut=False, seed=0, thick=.0035, m=33):
    """Ribbon along path (n,3) with its width along `across` (n,3). gather (n): 0 free, 1 pulled together in folds."""
    P = np.asarray(path, float); n = len(P); T = unit(np.gradient(P, axis=0)); A = np.broadcast_to(np.asarray(across, float), P.shape); A = unit(A - T * (A * T).sum(-1, keepdims=True)); N = np.cross(T, A); w = np.linspace(-1, 1, m); G = np.zeros(n) if gather is None else np.asarray(gather); s = np.linspace(0, 1, n)
    W = np.broadcast_to(wide, n) * (1 - .62 * G); x = w[None] * W[:, None] / 2; y = (fold * (.10 + G)[:, None] * np.sin(w[None] * np.pi * folds + seed + 1.2 * np.sin(s * 5)[:, None]) + .10 * W[:, None] * (fbm(np.stack([s[:, None] * 5 + 0 * w, w[None] * 1.1 + 0 * s[:, None], 0 * x + seed], -1), 2) - .5)); Q = P[:, None] + A[:, None] * x[..., None] + N[:, None] * y[..., None]
    if cut: e = smooth(.72, 1, s)[:, None] * (np.abs(w)[None] - .5) * W[:, None] * .9; Q = Q + T[:, None] * e[..., None]
    o = mesh('ribbon', Q.reshape(-1, 3), grid_faces(n, m, False), mat); so = o.modifiers.new('thick', 'SOLIDIFY'); so.thickness = thick; so.offset = 0; return o
def bow(at, s, mat, seed=0, tails=(.95, .80), tilt=30):
    """A ribbon bow, s wide from the knot to the end of a loop."""
    c, si = math.cos(math.radians(tilt)), math.sin(math.radians(tilt)); back = np.array([0, c, si]); across = np.array([0, -si, c]); at = np.asarray(at, float); g = np.random.default_rng(seed)
    for sgn in (1, -1):
        k = g.uniform(.92, 1.08); p = curve([(0, -.03, 0), (.30, -.20, .10), (.72, -.235, .13), (1.0, -.10, .03), (1.0, .10, -.02), (.70, .20, .06), (.30, .15, .06), (0, .03, 0)], 150) * k; path = at + s * (p[:, :1] * [[sgn, 0, 0]] + p[:, 1:2] * back + p[:, 2:] * [[0, 0, 1]]); u = np.linspace(0, 1, 150); strip(path, s * .47, across + np.array([sgn * .12, 0, 0]), mat, s * .085, 2.4, np.exp(-(u / .13) ** 2) + np.exp(-((1 - u) / .13) ** 2), seed=seed + sgn)
        L = tails[(sgn + 1) // 2]; q = curve([(0, 0, 0), (.10, -.05, -.16), (.23, -.08, -.42), (.24, -.02, -.70), (.36, -.07, -1.0)], 130); q = at + s * (q[:, :1] * [[sgn, 0, 0]] + q[:, 1:2] * [[0, 1, 0]] + q[:, 2:] * [[0, 0, L]]); strip(q, s * .40, np.stack([np.ones(130), .55 * np.sin(np.linspace(0, 5, 130) + sgn), np.zeros(130)], -1), mat, s * .05, 2.2, np.exp(-(u[:130] / .12) ** 2), True, seed + 5 * sgn)
    v = np.linspace(-1, 1, 40); a = np.linspace(0, 2 * np.pi, 90, endpoint=False); rr = s * .115 * (1 + .10 * v ** 2)[:, None] * (1 + .07 * np.sin(5 * v * np.pi)[:, None] * np.ones(90)); K = np.stack([rr * np.cos(a) * 1.0, rr * np.sin(a) * .82, v[:, None] * s * .135 + 0 * a], -1).reshape(-1, 3); mesh('knot', K @ np.array([[1, 0, 0], [0, c, si], [0, -si, c]]) + at - np.array([0, s * .03, 0]), grid_faces(40, 90), mat)
for n, key in ((1, 'adven1'), (2, 'adven2'), (3, 'adven3'), (4, 'lingkaranadven')):
    scene(key, ratio=1.42, size=.98, cam=CAM_W, look=(0, 0, .085), high=1080)(lambda n=n: wreath(n))

@scene('lilinadven', ratio=.86, size=1.12, cam=(0, -4.6, 1.15), look=(0, 0, .385), high=1080)
def _():
    g = np.random.default_rng(3); tips = fir(6); brass = metal('plate', (.42, .25, .10), (.045, .030, .018), .34, 4, .7)
    p = [(.003, -.036), (.26, -.036), (.33, -.030), (.385, -.012), (.415, .012), (.424, .014), (.424, .006), (.39, -.022), (.33, -.046), (.003, -.052)]; V, F, U = lathe(curve([(*q, 0) for q in p], 90)[:, :2], 200, .008, 2); mesh('plate', V, F, brass, U)
    ivory = (.70, .54, .34); candle((.02, .10, -.036), .105, .72, ivory, 4, 8, .15, light=1.0, power=.8); candle((-.215, -.04, -.036), .10, .47, ivory, 9, 9, .14, light=1.0, power=.8); candle((.20, -.12, -.036), .108, .30, ivory, 21, 6, .135, light=1.0, power=.8)
    for i in range(46):
        a = g.uniform(np.pi * .98, np.pi * 2.05); r = g.uniform(.24, .35); rad = np.array([math.cos(a), math.sin(a), 0]); d = np.array([-rad[1], rad[0], 0]) * g.choice([-1, 1]) + rad * g.uniform(-.1, .5) + np.array([0, 0, g.uniform(.05, .45)]); put(tips[i % 6], rad * r + np.array([0, 0, -.02]), frame(d, roll=np.pi + g.uniform(-.5, .5)), g.uniform(.13, .19))
    cones = data('cone', cone_data(1), cone_mat()); bm = data('berry', berry_data(), berry_mat()); stem = plain('stalk', (.06, .05, .02), .8)
    for at, d, s in (((-.03, -.33, .02), (-.7, -.5, .35), .15), ((.06, -.30, .015), (.6, -.6, .5), .13)): put(cones, np.array(at), frame(d, roll=g.uniform(0, 6)), s)
    for at in ((-.24, -.27, .05), (.14, -.34, .045), (.33, -.13, .03), (-.10, -.36, .035)): berries(at, (0, -.4, 1), bm, stem, g, 5, .0155, .036)
@scene('lentera', ratio=.62, size=1.08, cam=(.9, -4.6, .75), look=(0, 0, 0), high=1080)
def _():
    e = model('Lantern_01', '4k', scale=1.0, turn=(0, 0, 14)); m, n, l = new_mat('glass'); fr = node(n, l, 'Fresnel', 1.5); mx = node(n, l, 'MixShader', node(n, l, 'Math', fr.outputs[0], .9, op='MULTIPLY').outputs[0], node(n, l, 'BsdfTransparent', (.93, .90, .84, 1)).outputs[0], node(n, l, 'BsdfAnisotropic', (1, 1, 1, 1), .06).outputs[0]); l.new(mx.outputs[0], n['Material Output'].inputs[0])
    for o in e.children_recursive:
        if 'glass' in o.name: hidden(o, 'shadow', 'diffuse'); o.data.materials[0] = m
    flame((0, 0, -.262), .125, 4, 7, 2.4, .19); lamp((0, 0, -.10), 1.2, .05, (1, .62, .3)); mesh('wick', *lathe([(.002, -.30), (.012, -.30), (.012, -.252), (.002, -.25)], 20)[:2], plain('wick', (.02, .014, .01), .9))
def bauble(at, r, mat, gold, top, thread=.0022, relief=None, seed=0):
    """A ball with cap, ring and thread up to height `top`"""
    at = np.asarray(at, float); a = np.linspace(-np.pi / 2, np.pi / 2 - .13, 260); m = 520; V, F, U = lathe(np.stack([np.maximum(np.cos(a), .002) * r, np.sin(a) * r], -1), m)
    if relief: V = V + unit(V) * (relief(np.arctan2(V[:, 1], V[:, 0]), np.arcsin(np.clip(V[:, 2] / r, -1, 1))) * r)[:, None]
    mesh('ball', V + at, F, mat, U); th = np.arange(240) / 240 * 2 * np.pi; rib = 1 + .05 * np.sign(np.sin(th * 20)) * np.abs(np.sin(th * 20)) ** .5; prof = np.array([(.20, .965), (.215, .955), (.20, 1.0), (.195, 1.10), (.18, 1.135), (.10, 1.145), (.004, 1.15)]) * r; V, F, U = lathe(curve([(*q, 0) for q in prof], 60)[:, :2], 240); V = V.reshape(60, 240, 3); V[..., :2] *= 1 + (rib[None, :, None] - 1) * (smooth(0, .3, np.linspace(0, 1, 60)) * (1 - smooth(.6, .8, np.linspace(0, 1, 60))))[:, None, None]; mesh('hat', V.reshape(-1, 3) + at, F, gold)
    t = np.linspace(0, 2 * np.pi, 60, endpoint=False); mesh('ring', *sweep(np.stack([np.cos(t) * r * .085, .2 * np.cos(t) * r * .085, np.sin(t) * r * .085 + r * 1.21], -1) + at, r * .014, 10, closed=True)[:2], gold)
    z = np.linspace(at[2] + r * 1.28, top, 60); u = (z - z[0]) / (top - z[0]); rope(np.stack([at[0] + .004 * np.sin(u * 3 + seed), at[1] + 0 * u, z], -1), thread, gold, 'thread')
def dome_relief(th, la):
    """Bands of leaves and beads around the middle"""
    v = la / .42; band = np.clip(1 - np.abs(v), 0, 1) > 0; k = th * 14 / (2 * np.pi); f = np.abs((k + .5 * (np.abs(v) % 1)) % 1 - .5) * 2; leaf = np.clip(1 - (f / np.clip(1.02 * np.sin(np.pi * np.clip(np.abs(v), 0, 1)) ** .8, .01, 1)) ** 2, 0, 1) ** .5 * band * .022; rib = np.exp(-(f / .10) ** 2) * leaf * .5
    line = sum(np.exp(-((np.abs(la) - c) / .012) ** 2) for c in (.44, .56)) * .016; q = (th * 64 / (2 * np.pi)) % 1 - .5; bead = np.sqrt(np.clip(1 - (q / .42) ** 2 - ((np.abs(la) - .50) / .040) ** 2, 0, 1)) * .020; mid = np.exp(-(v / .035) ** 2) * .012; flute = np.where(np.abs(la) > .60, .010 * np.abs(np.sin(th * 16)) ** .6 * smooth(.60, .68, np.abs(la)), 0); return leaf + rib + line + bead + mid - flute
def hang_fir(tips, g, n, x0, x1, z, sag=.0, y=0.0, s=(.16, .26), up=.35, deep=.05):
    for i in range(n):
        u = (i + g.uniform(0, 1)) / n; x = x0 + (x1 - x0) * u; ph = g.uniform(0, 2 * np.pi); out = np.array([0, math.cos(ph), math.sin(ph)]); d = np.array([g.choice([-1, 1]) * g.uniform(.3, 1), 0, 0]) + out * g.uniform(.3, .9) + np.array([0, -.1, -.25 + up * g.uniform(-1, 1)]); put(tips[i % len(tips)], np.array([x, y, z - sag * (1 - (2 * u - 1) ** 2)]) + out * deep * g.uniform(0, 1), frame(d, roll=np.pi + g.uniform(-.7, .7)), g.uniform(*s))
@scene('hiasanatal', ratio=.98, size=1.12, cam=(0, -5, .25), look=(0, 0, 0), high=1080)
def _():
    g = np.random.default_rng(8); gold = metal('gold', (.80, .47, .16), (.10, .045, .015), .20, 4, .25, .9); old = metal('old gold', (.72, .40, .13), (.07, .03, .010), .26, 5, .35, 1.0, .1); red = metal('red glass', (.42, .006, .010), (.16, .002, .004), .085, 3, .5, 0, .02, 1.0); wine = metal('dark red', (.20, .006, .020), (.05, .002, .006), .30, 6, .4, .9, .1, .35)
    bauble((-.215, -.02, -.015), .165, red, gold, .60, seed=1); bauble((.075, -.10, -.315), .185, old, gold, .60, relief=dome_relief, seed=2); bauble((.325, .04, .10), .135, wine, gold, .60, relief=lambda th, la: .012 * np.exp(-((la - .32 * np.sin(th * 6)) / .035) ** 2) + .012 * np.exp(-((la + .32 * np.sin(th * 6)) / .035) ** 2), seed=3)
    tips = fir(6); hang_fir(tips, g, 120, -.30, .33, .47, -.02, .03, (.14, .22)); cones = data('cone', cone_data(1), cone_mat()); bm = data('berry', berry_data(), berry_mat()); stem = plain('stalk', (.06, .05, .02), .8)
    for at, d, s in (((-.02, -.10, .44), (.2, -.6, -.6), .15), ((-.10, -.10, .45), (-.6, -.5, -.5), .13)): put(cones, np.array(at), frame(d, roll=1), s)
    for x in (.16, -.27, .33, .06): berries((x, -.12, .43), (0, -1, -.2), bm, stem, g, 5, .014, .034)
def bell(at, s, mat, turn, seed=0):
    """A bell of height s, hung at `at` (its crown)."""
    pr = curve([(.006, 0, 0), (.10, -.004, 0), (.20, -.030, 0), (.262, -.085, 0), (.290, -.18, 0), (.305, -.34, 0), (.335, -.52, 0), (.392, -.70, 0), (.475, -.845, 0), (.520, -.905, 0), (.527, -.935, 0), (.505, -.955, 0), (.470, -.93, 0), (.42, -.84, 0), (.345, -.66, 0), (.29, -.48, 0), (.26, -.2, 0), (.20, -.09, 0), (.004, -.06, 0)], 620)[:, :2]; m = 640; V, F, U = lathe(pr, m); V = V.reshape(len(pr), m, 3); z = pr[:, 1][:, None]; a = (np.arange(m) / m * 2 * np.pi)[None]; out = (np.arange(len(pr)) < 345)[:, None]
    d = sum(np.exp(-((z - c) / w) ** 2) * h for c, w, h in ((-.135, .008, .010), (-.165, .005, .006), (-.335, .005, .006), (-.362, .009, .011), (-.655, .006, .007), (-.685, .010, .012), (-.80, .006, .006), (-.865, .008, .008))); q = (a * 44 / (2 * np.pi)) % 1 - .5; d = d + .011 * np.sqrt(np.clip(1 - (q / .40) ** 2 - ((z + .748) / .022) ** 2, 0, 1))
    k = (a * 12 / (2 * np.pi)) % 1 - .5; v = (z + .25) / .075; d = d + .013 * np.clip(1 - (np.abs(k) / (.40 * np.sqrt(np.clip(1 - v ** 2, .001, 1)) * (.62 + .38 * np.cos(v * 2.2)))) ** 2, 0, 1) ** .5 * (np.abs(v) < 1) * (1 - .45 * np.exp(-(np.abs(k) / .035) ** 2)); wv = .035 * np.sin(a * 9); d = d + .009 * np.exp(-((z + .51 - wv) / .010) ** 2) + .009 * np.exp(-((z + .51 + wv) / .010) ** 2) + .010 * np.exp(-((np.abs(((a * 9 / np.pi) % 1) - .5) / .10) ** 2 + ((z + .51) / .018) ** 2))
    V = V + np.stack([np.cos(a), np.sin(a), 0 * a], -1) * (d * out)[..., None]; V[..., :2] *= 1 + .010 * (fbm(V * 2.2 + seed, 3)[..., None] - .5); q = np.array(Euler(deg(*turn)).to_matrix()); mesh('bell', V.reshape(-1, 3) @ q.T * s + np.array(at), F, mat)
    t = np.linspace(0, 2 * np.pi, 80, endpoint=False); mesh('lobe', *place(sweep(np.stack([np.cos(t) * .075, 0 * t, np.sin(t) * .075 + .05], -1) * s, .020 * s, 14, .06, 1, True), turn, at)[:2], mat); c = curve([(.010, 0, 0), (.016, -.10, 0), (.018, -.80, 0), (.045, -.86, 0), (.085, -.93, 0), (.088, -.985, 0), (.05, -1.035, 0), (.022, -1.06, 0), (.018, -1.10, 0), (.003, -1.105, 0)], 90)[:, :2]; q2 = np.array(Euler(deg(turn[0] * .5, turn[1] * .55, 0)).to_matrix()); mesh('child', lathe(c, 60)[0] @ q2.T * s + np.array(at), grid_faces(90, 60), mat)
@scene('loncengnyata', ratio=1.10, size=1.17, cam=(0, -5, -.35), look=(0, 0, .015), high=1080)
def _():
    g = np.random.default_rng(12); br = metal('bronze', (.62, .335, .110), (.030, .034, .022), .17, 3.2, .95, 1.4, .2); red = velvet('velvet', (.20, .006, .012)); bell((-.10, .02, .16), .58, br, (6, 21, 20), 1); bell((.11, -.10, .15), .55, br, (-4, -20, 0), 2); bow((0, -.17, .245), .31, red, 3, tilt=42)
    z = np.linspace(.24, .60, 80); rope(np.stack([.004 * np.sin(z * 9), -.03 + 0 * z, z], -1), .010, plain('rope', (.30, .16, .05), .6, noise_scale=60, bump=.3)); tips = fir(6)
    for i in range(70): a = g.uniform(-.25, np.pi + .25); d = np.array([math.cos(a), g.uniform(-.55, .25), math.sin(a) * .62 - .10]); put(tips[i % 6], np.array([.05 * math.cos(a), -.02 + g.uniform(-.05, .05), .235 + .03 * math.sin(a)]), frame(d, (0, -1, .5), g.uniform(-.6, .6)), g.uniform(.20, .36) * (1 - .25 * abs(math.sin(a))))
    bm = data('berry', berry_data(), berry_mat()); stem = plain('stalk', (.06, .05, .02), .8)
    for at in ((-.10, -.19, .34), (.12, -.19, .33), (.02, -.20, .37)): berries(at, (0, -1, .4), bm, stem, g, 5, .0155, .036)
@scene('cemaranyata', ratio=5.16, size=.62, cam=(0, -7, .0), look=(0, 0, .2), high=400)
def _():
    g = np.random.default_rng(6); tips = fir(8, (.95, .86, .72)); cones = data('cone', cone_data(1), cone_mat()); c2 = data('cone', cone_data(4, 80, 1, .40), cone_mat()); bm = data('berry', berry_data(), berry_mat()); stem = plain('stalk', (.06, .05, .02), .8); t = np.linspace(0, 1, 500)
    line = curve([(-1.75, 0, .10), (-1.50, 0, .30), (-1.0, 0, .30), (-.45, 0, .345), (0, 0, .385), (.45, 0, .345), (1.0, 0, .30), (1.50, 0, .30), (1.75, 0, .10)], 500); T = unit(np.gradient(line, axis=0)); mesh('stem', *sweep(line, .035, 14, .3, 2)[:2], plain('core', (.016, .02, .010), .95))
    at = lambda u: line[int(np.clip(u, 0, 1) * 499)]; di = lambda u: T[int(np.clip(u, 0, 1) * 499)]
    for i in range(780):
        u = (i + g.uniform(0, 1)) / 780; k = 1 if u < .5 else -1; side = abs(u - .5) * 2; ph = g.uniform(0, 2 * np.pi); out = np.array([0, math.cos(ph), math.sin(ph)]); d = di(u) * -k * g.uniform(.35, 1) + out * g.uniform(.25, .9) + np.array([0, -.1, -.30]); put(tips[i % 8], at(u) + out * .035 * g.uniform(0, 1), frame(d, roll=np.pi + g.uniform(-.7, .7)), g.uniform(.15, .25) * (1 + .22 * side))
    for i in range(90): a = g.uniform(-np.pi, 0); put(tips[i % 8], at(.5) + np.array([.05 * math.cos(a), g.uniform(-.07, .02), .02]), frame((math.cos(a) * 1.2, g.uniform(-.7, .1), math.sin(a) * .8 + .15), (0, -1, .4), g.uniform(-.6, .6)), g.uniform(.15, .23))
    for i, u in enumerate((.045, .13, .145, .27, .385, .50, .515, .63, .745, .86, .872, .96)): d = np.array([g.uniform(-.7, .7), -.7, g.uniform(-.8, -.1)]); put((cones, c2)[i % 2], at(u) + np.array([0, -.10, -.02 + g.uniform(-.04, .03)]), frame(d, roll=g.uniform(0, 6)), g.uniform(.12, .165))
    for u in (.02, .075, .10, .175, .215, .31, .345, .42, .465, .54, .575, .665, .70, .78, .82, .90, .93, .98): berries(at(u) + np.array([0, -.13, g.uniform(-.06, .03)]), (g.uniform(-.4, .4), -1, -.2), bm, stem, g, int(g.integers(3, 7)), .0135, .034)
    wire = plain('cable', (.012, .03, .014), .5); U = np.linspace(.004, .996, 1200); w = np.stack([np.interp(U, t, line[:, i]) for i in range(3)], -1) + np.stack([0 * U, -.11 - .03 * np.cos(U * 90), -.02 + .075 * np.sin(U * 90)], -1); mesh('cable', *sweep(w, .0028, 6)[:2], wire); bulb = glow('lamp', (1, .60, .24), 5)
    for i in range(30): p = w[int((i + .5) / 30 * 1199)] + np.array([0, -.02, g.uniform(-.02, .01)]); V, F, _u = lathe(np.array([(.001, .030), (.007, .024), (.0115, .012), (.012, 0), (.009, -.010), (.007, -.016)]), 20); q = frame((g.uniform(-.6, .6), -.7, g.uniform(-.8, .4))); hidden(mesh('lamp', V @ q.T + p, F, bulb), 'shadow'); mesh('seat', lathe([(.0085, -.012), (.0085, -.034), (.003, -.036)], 16)[0] @ q.T + p, grid_faces(3, 16), wire); lamp(p + q[:, 2] * .03 + np.array([0, -.02, 0]), .055, .015, (1, .60, .28))

# ---- wood, straw, cloth, people, land
def timbers(k=4, mat=None, seed=30, step=2):
    """Hewn beams of length 1 (.11 x .09 thick) for log(), stored once"""
    from scenes_good_friday import beam
    out = []
    for i in range(k):
        P, F, uv = beam(1.0, .11, .09, seed + i); P = P.reshape(-1, 360, 3)[::step, ::step]; u = uv.reshape(-1, 360, 2)[::step, ::step]; out.append(data('beam', (P.reshape(-1, 3), grid_faces(P.shape[0], P.shape[1]), u.reshape(-1, 2)), mat))
    return out
def log(me, a, b, w, d, roll=0.0, up=(0, 0, 1)):
    a, b = np.asarray(a, float), np.asarray(b, float); L = np.linalg.norm(b - a); return put(me, (a + b) / 2, frame(b - a, up, roll) @ np.diag([w / .11, d / .09, L]))
def straw_mat(name='straw', bright=1.0):
    m, n, l = new_mat(name); b = n['Principled BSDF']; oi = n.new('ShaderNodeObjectInfo'); uv = n.new('ShaderNodeUVMap'); s = node(n, l, 'SeparateXYZ', uv.outputs[0]); f = node(n, l, 'Math', node(n, l, 'Math', oi.outputs['Random'], .5, op='MULTIPLY').outputs[0], node(n, l, 'Math', s.outputs[0], .5, op='MULTIPLY').outputs[0], op='ADD')
    k = bright; c = ramp(n, l, f.outputs[0], [(0, (.13 * k, .065 * k, .022 * k)), (.35, (.34 * k, .20 * k, .075 * k)), (.7, (.52 * k, .35 * k, .14 * k)), (1, (.62 * k, .47 * k, .22 * k))]); l.new(c, b.inputs['Base Color']); b.inputs['Roughness'].default_value = .46; b.inputs['Subsurface Weight'].default_value = .15; b.inputs['Subsurface Scale'].default_value = .004; return m
def straws(n, long, r, g, spread=(0, 0, 0), aim=.0, m=6):
    """n stalks along z in one mesh, some bent; aim: how far they lean away from z"""
    parts = []
    for i in range(n):
        L = long * g.uniform(.55, 1.1); d = unit(np.array([g.normal(0, aim), g.normal(0, aim), 1])); t = np.linspace(-.5, .5, 9)[:, None]; b = g.normal(0, .07, 3); k = g.uniform(-.3, .3); P = d * t * L + b * L * (t ** 2) * 2 + (np.abs(t - k) * g.normal(0, .10, 3) * L if g.uniform() < .4 else 0) + np.array(spread) * g.uniform(-1, 1, 3); V, F, U = sweep(P, r * g.uniform(.6, 1.2) * np.array([.9, 1, 1, 1.02, 1.22, 1.0, .95, .85, .6]), m); U[:, 0] = g.uniform(); parts.append((V, F, U))
    return join(parts)
def heap(x, y):
    """Top of the straw in the manger, with a hollow in the middle"""
    e = (np.abs(x) / .46) ** 4; return .150 - .10 * np.clip(e, 0, 1.2) * .5 + .055 * np.exp(-((np.abs(y) - .17) / .07) ** 2) - .085 * np.exp(-(x / .27) ** 2 - (y / .115) ** 2) + .03 * (fbm(np.stack([x * 5, y * 5, 0 * x], -1), 2) - .5)
@scene('palungannyata', ratio=1.2, size=1.13, cam=(.62, -4.2, 1.85), look=(0, 0, -.15), high=1080)
def _():
    g = np.random.default_rng(21); wood = pbr('rough_wood', '4k', sat=1.1, bright=.62, tint=(1, .80, .60), bump=1.1); T = timbers(5, wood)
    for x in (-.43, .43):
        for s in (1, -1): log(T[int(g.integers(5))], (x + s * .024, -s * .31, -.52), (x + s * .024, s * .335, .235), .072, .05, up=(1, 0, 0), roll=g.normal(0, .03))
    log(T[0], (-.49, 0, -.155), (.49, 0, -.155), .07, .07)
    for s in (-1, 1):
        for i, (y, z) in enumerate(((.075, -.095), (.165, .012), (.255, .118))): x = .545 + g.uniform(-.025, .03); n = np.array([0, -s * .76, .65]); log(T[(i * 2 + s) % 5], (-x, s * (y + .028), z + g.normal(0, .006)), (x + g.uniform(-.03, .03), s * (y + .028), z + g.normal(0, .006)), .118, .034, up=n, roll=np.pi / 2 + g.normal(0, .03))
        for y0, y1, z in ((-.10, .10, -.075), (-.17, .17, .015), (-.25, .25, .105)): log(T[int(g.integers(5))], (s * .395, y0 - .02, z), (s * .395, y1 + .02, z), .095, .028, up=(1, 0, 0))
    st = straw_mat(); single = [data('straw', straws(1, .30, .0030, g, m=7), st) for _ in range(22)]; tuft = [data('straw', straws(16, .26, .0028, g, (.05, .035, .03), .22), st) for _ in range(10)]
    def lay(me, x, y, z, tilt, s=1.0, a=None): a = g.uniform(0, 2 * np.pi) if a is None else a; put(me, (x, y, z), frame((math.cos(a), math.sin(a), g.normal(0, tilt)), roll=g.uniform(0, 6)), s)
    for i in range(900): x, y = g.uniform(-.44, .44), g.uniform(-.25, .25); h = heap(np.array([x]), np.array([y]))[0]; low = -.13 + abs(y) * 1.0; z = max(h - abs(g.normal(0, .035)) - .012, low + .03); lay(tuft[i % 10], x * .92, y * .92, z, .12, g.uniform(.6, 1.0), g.normal(0, .8) + (np.pi if g.uniform() < .5 else 0))
    for i in range(1500): x, y = g.uniform(-.47, .47), g.choice([-1, 1]) * g.uniform(.10, .29) if g.uniform() < .8 else g.uniform(-.25, .25); h = heap(np.array([x]), np.array([y]))[0]; lay(single[i % 22], x, y, h + g.uniform(-.015, .022), .22, g.uniform(.5, 1.0))
    for i in range(210): x = g.uniform(-.46, .46); s = -1 if g.uniform() < .75 else 1; put(single[i % 22], (x, s * g.uniform(.27, .33), g.uniform(.10, .19)), frame((g.normal(0, .7), s * g.uniform(.3, 1), g.uniform(-1.1, .25))), g.uniform(.4, .9))
    for i in range(120): x = g.choice([-1, 1]) * g.uniform(.42, .52); put(single[i % 22], (x, g.uniform(-.24, .24), g.uniform(.09, .18)), frame((np.sign(x), g.normal(0, .6), g.uniform(-.7, .3))), g.uniform(.4, .8))
    for i in range(90): s = g.choice([-1, 1]); k = g.integers(2); put(single[i % 22], (g.uniform(-.42, .42), s * (.145, .24)[k], (-.03, .075)[k]), frame((g.normal(0, .8), s * .8, g.uniform(-1.2, .1))), g.uniform(.3, .6))
    lamp((0, .01, .235), 3.2, .07, (1, .66, .34)); lamp((0, 0, .03), 1.6, .05, (1, .56, .24))

def land(f, x, y, nx, ny, mat, name='earth'):
    X, Y = np.meshgrid(np.linspace(*x, nx), np.linspace(*y, ny), indexing='ij'); return mesh(name, np.stack([X, Y, f(X, Y)], -1).reshape(-1, 3), grid_faces(nx, ny, False), mat)
def grass(k, g, blades=46, h=.30, mat=None):
    """Tufts of dry grass"""
    out = []
    for i in range(k):
        parts = []
        for j in range(blades): a = g.uniform(0, 2 * np.pi); r = g.uniform(0, .10) * h / .3; L = h * g.uniform(.45, 1.15); t = np.linspace(0, 1, 6); b = g.uniform(.10, .75); d = np.array([math.cos(a), math.sin(a)]); c = np.stack([d[0] * (r + b * L * t ** 2), d[1] * (r + b * L * t ** 2), L * t * (1 - .30 * b * t ** 2)], -1); s = np.array([-d[1], d[0], 0]) * .0042 * h / .3 * 2; w = np.array([1, 1, .9, .7, .42, .04])[:, None]; V = np.stack([c + s * w, c + np.array([d[0], d[1], 0]) * .002, c - s * w], 1).reshape(-1, 3); parts.append((V, grid_faces(6, 3, False), np.stack([np.full(18, g.uniform()), np.repeat(t, 3)], -1)))
        out.append(data('grass', join(parts), mat))
    return out
def grass_mat(stops):
    m, n, l = new_mat('grass'); b = n['Principled BSDF']; uv = n.new('ShaderNodeUVMap'); s = node(n, l, 'SeparateXYZ', uv.outputs[0]); oi = n.new('ShaderNodeObjectInfo'); f = node(n, l, 'Math', node(n, l, 'Math', s.outputs[0], .55, op='MULTIPLY').outputs[0], node(n, l, 'Math', oi.outputs['Random'], .45, op='MULTIPLY').outputs[0], op='ADD'); c = ramp(n, l, f.outputs[0], stops); mx = node(n, l, 'VectorMath', c, op='SCALE'); l.new(node(n, l, 'MapRange', s.outputs[1], 0, 1, .45, 1.25).outputs[0], mx.inputs['Scale']); l.new(mx.outputs[0], b.inputs['Base Color']); b.inputs['Roughness'].default_value = .55; b.inputs['Transmission Weight'].default_value = 0; return m
DRY = [(0, (.040, .027, .011)), (.4, (.105, .072, .029)), (.75, (.21, .15, .064)), (1, (.075, .080, .030))]
def stones(name, n, spots, g, sizes, f, sink=.25):
    """Copies of the scanned rocks in one Poly Haven set, on the land f"""
    e = model(name, '1k', scale=1.0); bpy.context.view_layer.update(); src = [o for o in e.children_recursive if o.type == 'MESH']; meshes = []
    for o in src: c = np.array([o.matrix_world @ Vector(v) for v in o.bound_box]); meshes.append((o.data, np.array(o.matrix_world)[:3, :3] / (c.max(0) - c.min(0)).max(), (c.min(0) + c.max(0)) / 2, np.array(o.matrix_world)[:3, 3], (c.max(0) - c.min(0)).max()))
    for o in [e, *e.children_recursive]: bpy.data.objects.remove(o)
    for i in range(n):
        d, R, mid, org, big = meshes[int(g.integers(len(meshes)))]; x, y = spots(); s = g.uniform(*sizes) * g.uniform(.6, 1); q = frame((g.normal(0, .15), g.normal(0, .15), 1), (1, 0, 0), g.uniform(0, 6)); put(d, np.array([x, y, float(f(np.array([x]), np.array([y]))[0]) + s * (.5 - sink) * .6]) + q @ ((org - mid) / big) * s, q @ R, s)
def robed(at, h=1.7, turn=0.0, kneel=False, seed=0, mat=None, skin=None, veil=None, staff=None, lean=.06, arms='down', cloak=None):
    """A person in a long robe, seen from afar; cloak: a man with a mantle and a head band. Looks along -y before turn (degrees)."""
    m = 190; a = np.arange(m) / m * 2 * np.pi; k = h / 1.7; cloth, body = [], []; band = plain('tie', (.025, .016, .012), .8)
    if kneel: Z = [0, .05, .22, .36, .50, .66, .82, .93, .99, 1.02]; RX = [.32, .315, .28, .235, .19, .18, .215, .185, .10, .062]; RY = [.44, .43, .33, .235, .165, .145, .15, .13, .085, .06]; CY = [.12, .12, .08, .02, -.02, -.05, -.08, -.10, -.11, -.12]; hx, hy, hz = 0, -.165, 1.13
    else: Z = [0, .04, .35, .75, 1.02, 1.22, 1.38, 1.47, 1.52, 1.55]; RX = [.245, .24, .215, .20, .172, .205, .235, .185, .095, .062]; RY = [.22, .215, .185, .165, .138, .155, .15, .12, .08, .06]; CY = [0, 0, 0, 0, 0, -lean * .4, -lean * .8, -lean, -lean * 1.1, -lean * 1.2]; hx, hy, hz = 0, -lean * 1.7, 1.655
    s = np.linspace(0, 1, 200); zz = np.interp(s, np.linspace(0, 1, len(Z)), Z); ker = np.ones(11) / 11; rx, ry, cy = (np.convolve(np.pad(np.interp(zz, Z, x), 5, 'edge'), ker, 'valid') for x in (RX, RY, CY)); fold = (1 - zz / Z[-1])[:, None] ** .6; around = lambda f, s2, z2: fbm(np.stack([np.cos(a)[None] * f + 0 * z2, np.sin(a)[None] * f + 0 * z2, z2 + 0 * a[None] + s2], -1), 3) - .5; y = zz[:, None]
    ph = around(1.4, seed, y * .5); w = .20 * fold * (np.abs(np.sin(a[None] * 5.5 + ph * 7)) ** .6 - .6) + .09 * fold * np.sin(a[None] * 2 + seed + y * 2.4 + ph * 4) + .13 * around(2.6, seed + 3, y * 3.4); V = np.stack([rx[:, None] * (1 + w) * np.cos(a), ry[:, None] * (1 + w) * np.sin(a) + cy[:, None], y + .03 * np.sin(a * 3 + seed)[None] * (y < .1)], -1); cloth.append((V.reshape(-1, 3), grid_faces(200, m), None))
    t = np.linspace(-np.pi / 2, np.pi / 2, 24); V, F, U = lathe(np.stack([np.maximum(np.cos(t), .02) * .088, np.sin(t) * .122], -1), 40); body.append((V * [1, 1.08, 1] + [hx, hy, hz], F, None)); body.append((*sweep([(0, hy + .02, hz - .20), (0, hy + .01, hz - .05)], .052, 16)[:2], None)); q = np.array(Euler(deg(0, 0, turn)).to_matrix()); go = lambda p: (p[0] * k @ q.T + np.array(at), p[1], None)
    def sheet(P, mt, name): o = mesh(name, *go((P.reshape(-1, 3), grid_faces(P.shape[0], P.shape[1], False)))[:2], mt); so = o.modifiers.new('thick', 'SOLIDIFY'); so.thickness = .014 * k
    u = np.linspace(0, 1, 70)[:, None]; b = np.linspace(-1, 1, 110)[None]; long = (.27 if cloak else .62 if not kneel else .50); th = np.pi / 2 + b * (2.1 + .2 * u); drop = np.clip((u - .40) / .60, 0, 1); wig = .5 * fbm(np.stack([b * 4 + 0 * u, u * 2 + 0 * b, 0 * u * b + seed], -1), 3); r = np.where(u < .40, .116 * np.sin(np.clip(u / .40, .02, 1) * np.pi / 2), .116 + (.075 if cloak else .125) * np.sin(drop * np.pi * .5) ** .9 + drop * .055 * np.sin(b * 13 + seed + wig * 9)); z = np.where(u < .40, .145 * np.cos(np.clip(u / .40, 0, 1) * np.pi / 2), -long * drop * (1 - .25 * np.abs(b) ** 2)) + hz + .01; sheet(np.stack([r * np.cos(th) + hx, r * np.sin(th) * 1.05 + hy + .012 + .06 * drop, z + 0 * b], -1), veil or mat, 'veil')
    if cloak:
        c = np.linspace(0, 2 * np.pi, 50, endpoint=False); body2 = sweep(np.stack([.122 * np.cos(c), .128 * np.sin(c) + hy + .012, hz + .055 + .012 * np.sin(c)], -1), .013, 10, closed=True); mesh('tie', *go(body2)[:2], band); top, low = (1.46, .42) if not kneel else (.94, .10); u = np.linspace(0, 1, 120)[:, None]; b = np.linspace(-1, 1, 130)[None]; z = top + (low - top) * u; R = lambda x: np.interp(z, zz, x); th = np.pi / 2 + b * (1.95 - .55 * u) + .12 * u; f = .16 * u ** .5 * (np.abs(np.sin(b * 9 + seed + wig[:1].mean() * 5 + 1.4 * np.sin(u * 2.5))) ** .6 - .4) + .12 * (fbm(np.stack([b * 3 + 0 * u, u * 3 + 0 * b, 0 * u * b + seed + 7], -1), 3) - .5); g2 = 1.13 + .10 * u + f; sheet(np.stack([(R(rx) * g2 + .012) * np.cos(th), (R(ry) * g2 + .012 + .05 * u) * np.sin(th) + R(cy), z + .05 * u * np.sin(b * 2.2 + seed)], -1), cloak, 'cloak')
    sh, sy = (1.40, cy[-34]) if not kneel else (.88, cy[-34])
    for sx in (-1, 1):
        if arms == 'pray': P = [(sx * .17, sy, sh), (sx * .235, sy - .06, sh - .24), (sx * .13, sy - .24, sh - .24), (sx * .02, sy - .30, sh - .10)]
        elif arms == 'staff' and sx > 0: P = [(sx * .17, sy, sh), (sx * .27, sy - .05, sh - .22), (sx * .30, sy - .22, sh - .20), (sx * .31, sy - .30, sh - .08)]
        elif arms == 'down': P = [(sx * .17, sy, sh), (sx * .245, sy + .02, sh - .27), (sx * .20, sy - .15, sh - .46), (sx * .10, sy - .24, sh - .42)]
        else: P = [(sx * .17, sy, sh), (sx * .235, sy + .01, sh - .28), (sx * .225, sy - .05, sh - .50), (sx * .215, sy - .08, sh - .60)]
        P = curve(P, 40); cloth.append((*sweep(P, np.interp(np.linspace(0, 1, 40), [0, .1, .5, .92, 1], [.05, .075, .066, .088, .076]), 26, .34, seed + sx)[:2], None)); e = P[-1] + (P[-1] - P[-4]) * 1.2; body.append((*sweep(np.linspace(P[-3], e, 8), [.030, .030, .030, .032, .034, .030, .022, .006], 12)[:2], None))
    mesh('robe', *go(join(cloth))[:2], mat); mesh('body', *go(join(body))[:2], skin)
    if staff: x = np.linspace(0, 1, 60); S = np.stack([.315 + .012 * np.sin(x * 7), sy - .33 + .012 * np.sin(x * 5 + 1), x * staff], -1); c = np.linspace(0, 1.25 * np.pi, 26)[1:]; S = np.vstack([S, S[-1] + np.stack([.075 * (np.cos(c) - 1), 0 * c, .075 * np.sin(c)], -1)]); mesh('staff', *go(sweep(S, .015, 12, .2, seed))[:2], plain('staff', (.11, .06, .03), .75, noise_scale=20, bump=.4))

def mover(at, turn):
    q = np.array(Euler(deg(0, 0, turn)).to_matrix()); return lambda p: np.asarray(p, float) @ q.T + np.array(at, float)
def cells(p):
    """Distance to the nearest of scattered points: curls of wool"""
    i = np.floor(p).astype(np.int64); f = p - i; best = np.full(len(p), 9.0)
    for a in (-1, 0, 1):
        for b in (-1, 0, 1):
            for c in (-1, 0, 1): x, y, z = i[:, 0] + a, i[:, 1] + b, i[:, 2] + c; d = (a + _h(x, y, z) - f[:, 0]) ** 2 + (b + _h(x + 57, y, z) - f[:, 1]) ** 2 + (c + _h(x, y + 91, z) - f[:, 2]) ** 2; best = np.minimum(best, d)
    return np.sqrt(best)
from kit import _h
def stable_hill(x, y):
    x, y = np.asarray(x, float), np.asarray(y, float); h = 1.05 * smooth(-3.6, 2.2, x) * smooth(-7.5, -1.2, y) - .35 - .10 * smooth(4.5, 7, x); h = h + .30 * (fbm(np.stack([x * .35, y * .35, 0 * x], -1), 3) - .5) * (1 - smooth(1.2, 0, np.hypot((x - 2.35) / 2.2, (y - .4) / 1.9) - .6)) + .07 * (fbm(np.stack([x * 1.7, y * 1.7, 0 * x + 4], -1), 3) - .5); return h - .22 * np.clip(y - 3.0, 0, 9) ** 1.4
@scene('kandangnyata', ratio=16 / 9, size=5.7, cam=(-1.2, -17, 1.75), look=(.35, 0, 1.92), high=760)
def _():
    g = np.random.default_rng(31); land(stable_hill, (-9, 9), (-9, 7), 620, 520, pbr('withered_grass', '2k', bright=.55, tint=(1, .86, .66), box=.42, bump=1.6)); wood = pbr('rough_wood', '4k', sat=1.2, bright=.30, tint=(1, .76, .54), bump=1.1); T = timbers(4, wood); fl = float(stable_hill(np.array([2.35]), np.array([.2]))[0]); go = mover((2.40, .75, fl - .04), 17); rnd = lambda: T[int(g.integers(4))]
    def B(a, b, w=.13, d=.12, roll=0, up=(0, 0, 1)): j = lambda: g.normal(0, .012, 3); log(rnd(), go(np.array(a) + j()), go(np.array(b) + j()), w, d, roll + g.normal(0, .06), go(np.array(up)) - go(np.zeros(3)))
    X, Y, E, H = 1.75, 1.25, 2.14, 3.28; sl = (H - E) / (Y + .28)
    for x in (-X, X):
        for y in (-Y, Y): B((x, y, -.3), (x, y, E + .22), .17, .16)
        B((x, -Y - .25, E + .14), (x, Y + .25, E + .14), .14, .13); B((x, 0, E + .1), (x, 0, H - .05), .13, .13); B((x, -Y, E - .55), (x, -Y + .55, E + .12), .09, .08)
        B((x * .97, -Y, E - .50), (x * .97 - np.sign(x) * .52, -Y, E + .12), .09, .08)
    for y in (-Y, Y): B((-X - .32, y, E + .16), (X + .32, y, E + .16), .16, .15)
    B((-X - .38, 0, H), (X + .38, 0, H), .15, .15); B((.05, Y, -.2), (.05, Y, E + .2), .13, .12)
    for x in np.linspace(-X - .26, X + .26, 9):
        for s in (-1, 1): B((x, 0, H + .05), (x, s * (Y + .42), H + .05 - sl * (Y + .42)), .075, .075)
    for i, x in enumerate(np.linspace(-X + .06, X - .06, 19)): h = E + .12 - (g.uniform(.05, .5) if g.uniform() < .2 else 0); B((x, Y + .07, -.15), (x + g.normal(0, .015), Y + .07, h), .165, .035, 0, (0, 1, 0))
    for z in np.arange(.10, 2.1, .185): B((X + .07, -Y + .02, z), (X + .07, Y, z + g.normal(0, .02)), .165, .035, np.pi / 2, (1, 0, 0))
    for z in (.42, .82): B((-X, -Y * .1, z), (-X, Y, z + .03), .10, .06)
    st = straw_mat(bright=.62); tuft = [data('straw', straws(70, .82, .0062, g, (.13, .10, .035), .07, 5), st) for _ in range(9)]; q = np.array(Euler(deg(0, 0, 17)).to_matrix())
    for s in (-1, 1):
        d = unit(np.array([0, s * 1.0, -sl])); n = np.array([0, s * sl, 1.0]) / math.hypot(1, sl); L = (Y + .55) * math.hypot(1, sl); a = np.array([[-X - .42, 0, H + .10], [X + .42, 0, H + .10]]); quad = np.vstack([a, a[::-1] + d * L * .97]); mesh('base', go(quad), [(0, 1, 2, 3)], st, np.full((4, 2), .1))
        for r in range(11):
            for c in range(34): x = -X - .40 + (2 * X + .80) * (c + g.uniform(0, 1)) / 34; k = (.05 + .93 * (r + g.uniform(-.3, .3)) / 10) * L * .93; p = np.array([x, 0, H + .10]) + d * k + n * (.055 + g.uniform(0, .05)); put(tuft[int(g.integers(9))], go(p), q @ frame(d + np.array([g.normal(0, .07), 0, 0]) + n * g.normal(.03, .05), n, g.uniform(-.5, .5)), g.uniform(.72, 1.1))
    for i in range(80): x = -X - .4 + (2 * X + .8) * i / 79; put(tuft[i % 9], go((x, g.normal(0, .05), H + .20)), q @ frame((g.normal(0, .5), g.choice([-1, 1]), g.uniform(-.55, -.2))), g.uniform(.5, .8))
    loose = [data('straw', straws(26, .5, .0045, g, (.16, .16, .015), 3.0, 5), st) for _ in range(6)]
    for i in range(260): x, y = g.uniform(-X - .3, X), g.uniform(-Y - .7, Y); put(loose[i % 6], go((x, y, .075 + g.uniform(-.02, .02))), q @ np.array(Euler((0, 0, g.uniform(0, 6))).to_matrix()), g.uniform(.6, 1))
    # manger, Mary and Joseph
    M = np.array([.05, .05, 0]); robe = lambda c: plain('robe', c, .95, noise_scale=14, noise_mix=.8, bump=.25); skin = plain('skin', (.10, .055, .035), .7)
    for x in (-.33, .33):
        for s in (1, -1): B(M + (x, -s * .24, .02), M + (x, s * .26, .60), .06, .045)
    for s in (-1, 1):
        for y, z in ((.07, .34), (.14, .44), (.21, .54)): B(M + (-.42, s * y, z), M + (.42, s * y, z), .10, .03, np.pi / 2, (0, -s * .7, .7))
    for i in range(46): put(loose[i % 6], go(M + (g.uniform(-.32, .32), g.uniform(-.17, .17), g.uniform(.50, .60))), q @ frame((g.normal(), g.normal(), g.normal(0, .25))), g.uniform(.35, .7))
    p = go((-.72, .10, .05)); robed(p, 1.62, 17 + 78, True, 4, robe((.026, .028, .042)), skin, robe((.040, .046, .068)), arms='pray'); p = go((.86, -.02, .05)); robed(p, 1.74, 17 - 74, False, 9, robe((.090, .050, .028)), skin, robe((.115, .078, .044)), 1.78, .11, 'staff', robe((.050, .027, .016)))
    lamp(go(M + (0, .05, .84)), 22, .12, (1, .66, .34)); lamp(go((-.35, -.35, 1.95)), 24, .16, (1, .60, .28))
    ok = lambda x, y: not (abs(((x - 2.40) * math.cos(.297) + (y - .75) * math.sin(.297))) < X + .25 and abs(-(x - 2.40) * math.sin(.297) + (y - .75) * math.cos(.297)) < Y + .35)
    def spot():
        while True:
            x, y = g.uniform(-8, 8), g.uniform(-7, 3.5)
            if ok(x, y): return x, y
    stones('namaqualand_boulders_01', 46, spot, g, (.20, 1.0), stable_hill); gm = grass_mat(DRY); G = grass(9, g, 60, .30, gm); n = 0
    XY = np.array([spot() for _ in range(9000)]); keep = fbm(np.stack([XY[:, 0] * .8, XY[:, 1] * .8, 0 * XY[:, 0] + 9], -1), 3) + g.uniform(-.20, .20, 9000) > .545; XY = XY[keep]; Z = stable_hill(XY[:, 0], XY[:, 1])
    for (x, y), z in zip(XY, Z): put(G[int(g.integers(9))], (x, y, z - .015), frame((g.normal(0, .12), g.normal(0, .12), 1), (1, 0, 0), g.uniform(0, 6)), g.uniform(.45, 1.25))

def grime(m, scale=.35, low=.42, near=1.2):
    """Old walls: stains in large patches and dark corners"""
    n, l = m.node_tree.nodes, m.node_tree.links; b = n['Principled BSDF']; old = b.inputs['Base Color'].links[0].from_socket; co = n.new('ShaderNodeTexCoord'); t = node(n, l, 'TexNoise', co.outputs['Object']); t.inputs['Scale'].default_value = scale; t.inputs['Detail'].default_value = 8; ao = n.new('ShaderNodeAmbientOcclusion'); ao.samples = 4; ao.inputs['Distance'].default_value = near
    f = node(n, l, 'Math', node(n, l, 'MapRange', t.outputs[0], .35, .65, low, 1.12).outputs[0], node(n, l, 'MapRange', ao.outputs['AO'], .25, .95, .30, 1).outputs[0], op='MULTIPLY'); x = node(n, l, 'VectorMath', old, op='SCALE'); l.new(f.outputs[0], x.inputs['Scale']); l.new(x.outputs[0], b.inputs['Base Color']); return m
def house_part(w, d, h, g, para=.45, m=72):
    a = (np.arange(m) + .5) / m * 2 * np.pi; e = .10; X = np.sign(np.cos(a)) * np.abs(np.cos(a)) ** e; Y = np.sign(np.sin(a)) * np.abs(np.sin(a)) ** e; per = np.r_[0, np.cumsum(np.hypot(np.diff(np.r_[X, X[0]]), np.diff(np.r_[Y, Y[0]])))]; q = np.linspace(0, per[-1], m, endpoint=False); X, Y = np.interp(q, per, np.r_[X, X[0]]) * w / 2, np.interp(q, per, np.r_[Y, Y[0]]) * d / 2; Z = np.r_[np.linspace(-3, 0, 4)[:-1], np.linspace(0, h, 14)]; rows = []; S = g.uniform(0, 90)
    for z in Z: k = 1 - .012 * z; rows.append(np.stack([X * k, Y * k, 0 * X + z], -1))
    t = 1 - .012 * h; c = lambda v, k: np.sign(v) * np.maximum(np.abs(v) - k, 0)
    for k, z in ((.05, h + .05), (.24, h + .05), (.30, h), (.32, h - para), (.32 + min(w, d) * .3, h - para), (9, h - para)): rows.append(np.stack([c(X * t, k), c(Y * t, k), 0 * X + z], -1))
    V = np.stack(rows); f = fbm(V * .55 + S, 3) - .5; V[..., :2] *= 1 + f[..., None] * .05; V[..., 2] += (V[..., 2] > h * .9) * (fbm(V * .7 + S + 9, 3) - .5) * .28; return V.reshape(-1, 3), grid_faces(len(V), m), None
def box(lo, hi): x, y, z = zip(lo, hi); V = np.array([(x[i], y[j], z[k]) for i in (0, 1) for j in (0, 1) for k in (0, 1)], float); return V, np.array([(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]), None
def palm_data(g, h=7.0, fronds=26):
    b = g.uniform(-.5, .5); t = np.linspace(0, 1, 90); P = np.stack([b * 1.8 * t ** 2 * h / 7, .3 * np.sin(t * 2), t * h], -1); r = .17 * (1.25 - .45 * t) * (1 + .10 * ((t * 38) % 1)) * h / 7; trunk = sweep(P, r, 14, .10, 3); parts = []; top = P[-1]
    for i in range(fronds):
        a = i * 2.399963; e = 1.15 - 1.75 * (i / fronds) ** .9; L = h * .36 * g.uniform(.85, 1.1); u = np.linspace(0, 1, 24); d = np.array([math.cos(a), math.sin(a), 0]); el = e - 1.35 * u ** 1.4; q = np.cumsum(np.stack([d[0] * np.cos(el), d[1] * np.cos(el), np.sin(el)], -1) * L / 24, 0) + top; parts.append(sweep(q, .022 * h / 7 * (1.2 - u), 5)); T = unit(np.gradient(q, axis=0)); S = np.array([-d[1], d[0], 0]); N = np.cross(T, S)
        for s in (-1, 1):
            k = np.linspace(.10, .995, 46); c = np.stack([np.interp(k, u, q[:, j]) for j in range(3)], -1); tt = np.stack([np.interp(k, u, T[:, j]) for j in range(3)], -1); nn = np.stack([np.interp(k, u, N[:, j]) for j in range(3)], -1); l = L * .27 * np.sin(np.pi * np.clip(k * .86 + .10, 0, 1)) ** .7 * g.uniform(.85, 1.1, 46); out = unit(s * S + tt * .75 - np.sign(nn[:, 2:]) * nn * .25 + g.normal(0, .06, (46, 3))); w = tt * .018 * h / 7; mid = c + out * l[:, None] * .5; end = c + out * l[:, None] - np.array([0, 0, 1]) * l[:, None] * .28; V = np.stack([c - w, c + w, mid - w * 1.3, mid + w * 1.3, end - w * .15, end + w * .15], 1).reshape(-1, 3); F = (np.array([(0, 1, 3, 2), (2, 3, 5, 4)])[None] + (np.arange(46) * 6)[:, None, None]).reshape(-1, 4); parts.append((V, F, None))
    return trunk, join(parts)
def town_hill(x, y):
    x, y = np.asarray(x, float), np.asarray(y, float); u = np.clip((y + 34) / 76, 0, 1); side = .30 + .95 * smooth(4, 34, np.abs(x + 2)) * np.where(x < 0, 1.0, .82); return -8.5 + 17.5 * u ** .9 * side + 3.0 * u + 1.2 * (fbm(np.stack([x * .06, y * .06, 0 * x], -1), 3) - .5) + .35 * (fbm(np.stack([x * .5, y * .5, 0 * x + 5], -1), 3) - .5) - .02 * np.clip(y - 40, 0, 99) ** 1.6
@scene('betlehemnyata', ratio=16 / 9, size=40, cam=(0, -125, 9), look=(0, 0, 12.5), high=900)
def _():
    g = np.random.default_rng(47); land(town_hill, (-62, 62), (-52, 60), 560, 460, pbr('rocky_terrain_02', '2k', sat=.6, bright=.34, tint=(1, .84, .64), box=.07, bump=2.5)); M = [grime(pbr(a, '2k', sat=s, bright=b * .85, tint=t, box=k * 1.15, bump=2.2)) for a, s, b, t, k in (('white_sandstone_blocks_02', .9, .62, (1, .86, .66), .24), ('sandstone_blocks_04', .8, .66, (1, .90, .74), .16), ('white_sandstone_blocks_02', .8, .50, (1, .82, .62), .20), ('sandstone_blocks_05', .8, .55, (1, .86, .68), .20), ('clay_plaster', .8, .50, (1, .80, .60), .22), ('sandstone_blocks_04', .9, .42, (1, .78, .56), .16))]; trim = plain('sill', (.30, .21, .13), .9, noise_scale=2, bump=.4); dark = plain('dark', (.010, .008, .007), .9); wood = plain('door', (.075, .042, .022), .8, noise_scale=6, bump=.3); lit = [glow('window', (1, c, d), p) for c, d, p in ((.62, .26, 3.2), (.52, .18, 2.2), (.70, .36, 4.2))]
    far = pbr('rocky_terrain_02', '2k', sat=.35, bright=.24, tint=(.95, .92, 1), box=.022, bump=3.0); pale = pbr('rocky_terrain_02', '2k', sat=.25, bright=.42, tint=(.90, .92, 1.05), box=.014, bump=3.0)
    for i, (y, h, m) in enumerate(((95, 9, far), (165, 17, far), (260, 27, pale))): ridge = lambda x, yy, y=y, h=h, i=i: h * (.25 + .55 * fbm(np.stack([x * .012 + i * 7, 0 * x + i * 3.1, 0 * x], -1), 5) + .65 * (1 - np.abs(2 * fbm(np.stack([x * .018 + i * 5, yy * .010, 0 * x + i], -1), 5) - 1)) ** 2) - (y > 200) * 2 + 3.0 * (fbm(np.stack([x * .05, yy * .05, 0 * x + i], -1), 5) - .5) - .16 * np.abs(yy - y) ** 1.25; land(ridge, (-200, 200), (y - 44, y + 8), 800, 110, m, 'hill')
    spots = []
    for row, y in enumerate((-20, -13, -6.5, 0, 6.5, 13, 20, 27, 34)):
        x = -46 + g.uniform(0, 4)
        while x < 46:
            w = g.uniform(3.9, 7.2); gap = g.uniform(.1, 2.2) + (g.uniform(3, 9) if g.uniform() < .22 else 0); c = x + w / 2; x += w + gap; mid = smooth(4, 17, abs(c + 2))
            if g.uniform() < .30 * (1 - mid) + .05 or (row < 2 and abs(c + 2) < 9) or (row == 0 and g.uniform() < .45): continue
            spots.append((c, y + g.uniform(-2.2, 2.2), w))
    def window(go, x, y, z, w, h, mat, out=1):
        t = np.linspace(0, np.pi, 9); V = [(x + w / 2, y - .05, z), *[(x + w / 2 * np.cos(a), y - .05, z + h - w / 2 + w / 2 * np.sin(a)) for a in t], (x - w / 2, y - .05, z)]; V = np.array(V); n = len(V); mesh('opening', go(np.vstack([V, V.mean(0)])), [(i, (i + 1) % n, n) for i in range(n)], mat, smooth=False)
        A = np.array([(x + w / 2, z - .02), *[(x + w / 2 * np.cos(a), z + h - w / 2 + w / 2 * np.sin(a)) for a in t], (x - w / 2, z - .02)]); fr = sweep(np.stack([A[:, 0], 0 * A[:, 0] + y - .03, A[:, 1]], -1), .13, 6); mesh('frame', go(fr[0]), fr[1], trim, smooth=False); b = box((x - w / 2 - .2, y - .26, z - .2), (x + w / 2 + .2, y + .1, z - .02)); mesh('sill', go(b[0]), b[1], trim, smooth=False)
    lamps = 0
    for c, y, w in spots:
        d = g.uniform(4.2, 6.5); h = g.uniform(2.9, 5.7); z = float(town_hill(np.array([c]), np.array([y - d / 2]))[0]) - .1; go = mover((c, y, z), g.normal(0, 13)); V, F, _u = house_part(w, d, h, g); m = M[int(g.integers(6))]; mesh('house', go(V), F, m); fy = -d / 2 * (1 - .006 * h) - .06; n = int(w // 2.1); door = int(g.integers(n))
        for i in range(n):
            x = -w / 2 + w * (i + .5) / n + g.normal(0, .12)
            for f in range(1 + (h > 4.4)):
                on = g.uniform() < .40
                if f == 0 and i == door: window(go, x, fy, .02, 1.05, 2.0, wood if g.uniform() < .8 else lit[1]); continue
                if g.uniform() < .22: continue
                window(go, x, fy, 1.15 + f * 2.0, .62, 1.0, lit[int(g.integers(3))] if on else dark)
                if on and lamps < 60: lamp(go((x, fy - .75, 1.5 + f * 2.0)), 9, .25, (1, .62, .30)); lamps += 1
        if g.uniform() < .42: w2, d2, h2 = w * g.uniform(.4, .62), d * .6, g.uniform(2.3, 2.9); x2 = g.choice([-1, 1]) * (w - w2) * .45; V, F, _u = house_part(w2, d2, h2, g, .35, 48); V[:, 2] = np.maximum(V[:, 2], -.6); go2 = lambda p, a=go, x2=x2, h=h, d=d, d2=d2: a(np.asarray(p, float) + np.array([x2, (d - d2) * .4, h - .45])); mesh('house', go2(V), F, m); window(go2, 0, -d2 / 2 - .04, .9, .62, 1.0, lit[int(g.integers(3))] if g.uniform() < .5 else dark)
        elif g.uniform() < .20: a = np.linspace(0, np.pi / 2, 14); r = min(w, d) * .30; V, F, _u = lathe(np.stack([np.maximum(np.cos(a) * r, .02), np.sin(a) * r * .8], -1), 40, .02); mesh('dome', go(V + [0, 0, h - .5]), F, m)
        if g.uniform() < .30:
            s = g.choice([-1, 1])
            for k in range(9): b = box((s * (w / 2 + .05) - .55 + s * .5, -d / 2 + k * .42, -2), (s * (w / 2 + .05) + .55 + s * .5, -d / 2 + (k + 1) * .42 + .02, (k + 1) * h / 9.5)); mesh('stairs', go(b[0]), b[1], m, smooth=False)
        if g.uniform() < .45:
            for i in range(int(w // .8)): x = -w / 2 + .5 + i * .8 + g.normal(0, .04); e = sweep([(x, fy + .4, h - .62), (x, fy - g.uniform(.25, .5), h - .64)], .085, 7); mesh('beam', go(e[0]), e[1], wood)
        if g.uniform() < .16: x = g.uniform(-w / 4, w / 4); u, v = np.meshgrid(np.linspace(-1.2, 1.2, 24), np.linspace(0, 1, 12), indexing='ij'); V = np.stack([x + u, fy - v * 1.7, 2.75 - v * .55 - .10 * np.sin(np.pi * v) + .05 * np.sin(u * 5 + v * 2) * v], -1).reshape(-1, 3); mesh('tent', go(V), grid_faces(24, 12, False), plain('tent', [(.13, .045, .028), (.20, .15, .09), (.06, .055, .06)][int(g.integers(3))], .95, noise_scale=3)); [mesh('post', *(lambda e: (go(e[0]), e[1]))(sweep([(x + q, fy - 1.68, -.4), (x + q, fy - 1.68, 2.22)], .05, 6)), wood) for q in (-1.15, 1.15)]
    for i in range(12): x = g.uniform(-44, 44); y = g.uniform(-24, 14); L = g.uniform(6, 14); t = np.linspace(-.5, .5, 40); z = town_hill(x + t * L, y + 0 * t); V = np.stack([np.stack([x + t * L, y + a + .3 * np.sin(t * 3 + i), z + b + .12 * noise(np.stack([t * 30, 0 * t + i, 0 * t], -1))], -1) for a, b in ((-.3, -.5), (-.27, .85), (.27, .85), (.3, -.5))], 1); mesh('fence', V.reshape(-1, 3), grid_faces(40, 4, False), M[3], smooth=False)
    bark = plain('palm trunk', (.13, .085, .05), .95, noise_scale=5, bump=.6); leaf = plain('palm leaf', (.028, .048, .018), .5, noise_scale=1.5, color2=(.065, .070, .026)); pal = [palm_data(g, 7.0) for _ in range(3)]; pal = [(data('b', a, bark), data('d', b, leaf)) for a, b in pal]
    for x, y, s in ((-31, -25, 1.25), (-28, -24, .95), (27, -26, 1.2), (31.5, -24, .9), (-12, -14, .85), (13, -15, .95), (-20, 1, .9), (21, 3, .85), (2, 8, .8), (36, 10, .9), (-37, 9, .85), (5, -21, .72)):
        z = float(town_hill(np.array([x]), np.array([y]))[0]) - .2; k = int(g.integers(3)); q = frame((g.normal(0, .05), g.normal(0, .05), 1), (1, 0, 0), g.uniform(0, 6)); [put(me, (x, y, z), q, s) for me in pal[k]]
    stones('namaqualand_boulders_01', 70, lambda: (g.uniform(-45, 45), g.uniform(-34, -16)), g, (.6, 2.6), town_hill); G = grass(6, g, 40, 1.0, grass_mat(DRY))
    for i in range(1500): x, y = g.uniform(-48, 48), g.uniform(-38, -14); put(G[i % 6], (x, y, float(town_hill(np.array([x]), np.array([y]))[0]) - .05), frame((0, 0, 1), (1, 0, 0), g.uniform(0, 6)), g.uniform(.4, 1.1))

def sheep_data(g, pose, wool, skin):
    """A sheep of about .85 long looking along +x, wool and bare parts in one mesh"""
    W, S = [], []; lie = pose == 'lie'; bz = .27 if lie else .53
    def blob(c, r, n=90, m=120, turn=0.0, curl=.045, f=19):
        a = np.linspace(-np.pi / 2, np.pi / 2, n); V, F, U = lathe(np.stack([np.maximum(np.cos(a), .01), np.sin(a)], -1), m); V = V[:, [2, 0, 1]]; sgn = np.sign(V); V = sgn * np.abs(V) ** .92; N = unit(V); V = V * r; k = V * f + g.uniform(0, 50); d = curl * (.62 - cells(k + .5 * (noise(k * .7)[:, None] - .5))) + curl * .7 * (fbm(V * 7 + 3, 3) - .5); V = V + N * d[:, None]; c0, s0 = math.cos(turn), math.sin(turn); V = np.stack([V[:, 0] * c0 - V[:, 2] * s0, V[:, 1], V[:, 0] * s0 + V[:, 2] * c0], -1); return V + np.array(c), F, U
    W.append(blob((0, 0, bz), np.array([.40, .235, .245]))); up = pose != 'graze'; nk = (.36, 0, bz + (.16 if up else -.02)); W.append(blob(nk, np.array([.20, .13, .14]), 60, 80, .95 if up else -.55)); hd = np.array([.50, 0, bz + .33]) if up else np.array([.56, 0, bz - .26]); tilt = -.55 if up else -1.15; W.append(blob(hd + (-.045, 0, .055), np.array([.085, .075, .065]), 40, 50, 0, .03)); W.append(blob((-.40, 0, bz + .02), np.array([.06, .05, .13]), 40, 40, 0, .03))
    t = np.linspace(0, 1, 18); c, s = math.cos(tilt), math.sin(tilt); P = hd + np.stack([c * (t * .235 - .06), 0 * t, s * (t * .235 - .06)], -1); S.append(sweep(P, np.interp(t, [0, .06, .35, .75, .93, 1], [.02, .062, .072, .050, .042, .012]), 20))
    for y in (-1, 1): e = np.array([[0, .05, .02], [-.02, .10, .025], [-.035, .15, -.005], [-.04, .175, -.03]]) * [1, y, 1] + hd + [-.02, 0, .02]; S.append(sweep(curve(e, 14), np.interp(np.linspace(0, 1, 14), [0, .5, 1], [.014, .026, .004]), 10))
    if not lie:
        for x in (-.26, .25):
            for y in (-.11, .11): o = g.normal(0, .035); S.append(sweep(curve([(x, y, bz - .12), (x + o * .4 - .01, y, .25), (x + o, y, .05), (x + o + .012, y, -.03)], 20), np.interp(np.linspace(0, 1, 20), [0, .3, .75, .85, 1], [.055, .036, .024, .032, .034]), 10))
    a, b = join(W), join(S); V, F, U = join([a, b]); me = data('sheep', (V, F, U), wool); me.materials.append(skin); ix = np.zeros(len(me.polygons), np.int32); ix[len(a[1]):] = 1; me.polygons.foreach_set('material_index', ix); return me
def field(x, y):
    x, y = np.asarray(x, float), np.asarray(y, float); h = 1.35 * smooth(1.5, -5.5, x) * smooth(-9, -1, y) + .55 * smooth(3, 7.5, x) * smooth(-8, 1, y) - .55; return h + .35 * (fbm(np.stack([x * .3, y * .3, 0 * x + 2], -1), 3) - .5) + .07 * (fbm(np.stack([x * 1.6, y * 1.6, 0 * x + 8], -1), 3) - .5) - .16 * np.clip(y - 3.5, 0, 9) ** 1.5
def tongue(at, h, g, power, width=.20):
    t = np.linspace(0, 1, 60); r = np.sqrt(t) * (1 - t) ** .95; r = r / r.max() * width * h; r[0] = r[-1] = h * .003; V, F, U = lathe(np.stack([r, t * h], -1), 40); k = np.clip(V[:, 2] / h, 0, 1); s = g.uniform(0, 50); a = g.uniform(0, 7); V[:, 0] += h * k * (.34 * (noise(np.stack([k * 4.0, 0 * k + s, 0 * k], -1)) - .5) * 2 + .10 * math.cos(a)); V[:, 1] += h * k * .2 * (noise(np.stack([k * 3.2, 0 * k + s + 9, 0 * k], -1)) - .5); V[:, :2] *= (1 + .5 * (fbm(V * 5 / h * .35 + s, 2) - .5))[:, None]; hidden(mesh('fire', V + np.array(at), F, flame_mat(power, True), np.stack([U[:, 0], k], -1)), 'shadow', 'diffuse')
@scene('gembalanyata', ratio=16 / 9, size=6.6, cam=(0, -20, 1.9), look=(0, 0, 2.35), high=900)
def _():
    g = np.random.default_rng(61); z = lambda x, y: float(field(np.array([x]), np.array([y]))[0]); land(field, (-9.5, 9.5), (-11, 9), 620, 560, pbr('sparse_grass', '2k', sat=.7, bright=.55, tint=(1, .92, .7), box=.4, bump=1.6)); robe = lambda c: plain('robe', c, .95, noise_scale=14, noise_mix=.8, bump=.25); skin = plain('skin', (.10, .055, .035), .7)
    fx, fy = -3.35, -.6; fz = z(fx, fy)
    ring = iter([(fx + .42 * math.cos(a), fy + .36 * math.sin(a)) for a in np.arange(12) / 12 * 2 * np.pi + .3]); stones('namaqualand_boulders_01', 12, lambda: next(ring), g, (.17, .26), field, .2); T = timbers(3, pbr('bark_brown_02', '2k', bright=.45, bump=1.5), step=4)
    for i in range(7): a = i * .9 + .3; e = np.array([math.cos(a), math.sin(a) * .8, 0]); log(T[i % 3], np.array([fx, fy, fz + .02]) + e * .34, np.array([fx, fy, fz + .34]) - e * .06, .065, .06)
    for i in range(30): a, r = g.uniform(0, 7), .20 * g.uniform(0, 1) ** .6; tongue((fx + r * math.cos(a), fy + r * math.sin(a) * .8, fz + g.uniform(.0, .20)), g.uniform(.32, 1.0) * (1 - r * 2.6), g, 3.2, g.uniform(.09, .15))
    lamp((fx, fy, fz + .42), 60, .16, (1, .58, .26)); lamp((fx, fy - .5, fz + .30), 14, .16, (1, .55, .24))
    robed((-4.55, -.15, z(-4.55, -.15)), 1.74, 72, False, 3, robe((.085, .052, .032)), skin, robe((.120, .088, .055)), 1.82, .08, 'staff', robe((.036, .022, .014))); robed((-2.28, -.25, z(-2.28, -.25) - .02), 1.70, -82, True, 14, robe((.090, .064, .040)), skin, robe((.070, .040, .026)), arms='down', cloak=robe((.052, .034, .022))); robed((-1.05, .8, z(-1.05, .8)), 1.78, 112, False, 22, robe((.110, .082, .052)), skin, robe((.055, .034, .024)), 1.90, .05, 'staff', robe((.062, .043, .028)))
    wool = plain('wol', (.50, .42, .31), .95, noise_scale=9, noise_mix=.8, color2=(.30, .235, .16), bump=.3, sheen=.4); bare = plain('sheep face', (.11, .078, .056), .8, noise_scale=20, bump=.2); S = [sheep_data(g, p, wool, bare) for p in ('stand', 'graze', 'lie', 'stand', 'graze', 'lie')]
    for x, y, k, turn, s in ((.55, -1.1, 1, 200, 1), (1.6, .3, 0, 170, 1.02), (2.35, -1.7, 2, 25, 1), (3.1, -.2, 1, 340, .98), (3.95, .9, 3, 190, 1), (4.35, -1.4, 4, 160, 1.03), (5.2, .1, 5, 200, 1), (5.75, -1.9, 0, 205, 1), (2.6, 1.8, 4, 15, .95), (4.9, 2.2, 0, 10, .95), (1.35, -2.4, 5, 150, .98), (3.35, -2.7, 3, 172, .62), (-.15, 1.9, 4, 185, .95), (3.75, -2.55, 0, 185, 1.0), (-1.55, -1.9, 2, 160, .66)):
        put(S[k], (x, y, z(x, y) - (.03 if k in (2, 5) else 0)), np.array(Euler(deg(0, 0, turn)).to_matrix()), s)
    stones('namaqualand_boulders_01', 24, lambda: (g.uniform(-8, 8), g.uniform(-8, 3)), g, (.15, .7), field); G = grass(9, g, 60, .26, grass_mat([(0, (.030, .038, .012)), (.45, (.085, .092, .030)), (.8, (.19, .17, .065)), (1, (.27, .22, .10))])); XY = np.stack([g.uniform(-8.5, 8.5, 11000), g.uniform(-9, 4, 11000)], -1); keep = (fbm(np.stack([XY[:, 0] * .7, XY[:, 1] * .7, 0 * XY[:, 0]], -1), 3) + g.uniform(-.25, .25, 11000) > .44) & (np.hypot(XY[:, 0] - fx, XY[:, 1] - fy) > .62); XY = XY[keep]; Z = field(XY[:, 0], XY[:, 1])
    for (x, y), h in zip(XY, Z): put(G[int(g.integers(9))], (x, y, h - .015), frame((g.normal(0, .12), g.normal(0, .12), 1), (1, 0, 0), g.uniform(0, 6)), g.uniform(.4, 1.15))
