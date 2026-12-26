"""Ash Wednesday, Palm Sunday, Good Friday and Easter: the realistic set"""
from kit import *
from scenes_good_friday import beam, place

# ---- shared helpers
def wrap(name, part, mat, period=1.0):
    """A mesh whose texture runs round a tube without a smear at the seam"""
    V, F, U = part; o = mesh(name, V, F, None); F = np.asarray(F); q = np.asarray(U, np.float32)[F].copy(); u = q[..., 0]; jump = (u.max(1) - u.min(1)) > period * .5; u[jump] = np.where(u[jump] < period * .5, u[jump] + period, u[jump])
    o.data.uv_layers.new(name='uv').data.foreach_set('uv', q.ravel()); o.data.materials.append(mat); return o
def nodes(m): t = m.node_tree; return t.nodes, t.links
def shade(m, height=None, res='2k', deep=(.10, .055, .03), lo=.30, hi=.52, stain=0, stain_scale=3.0, stain_low=.35, box=None):
    """Darken the low parts of a scan (cracks, joints) and add broad stains, on top of the colour of a material from pbr()"""
    n, l = nodes(m); b = n['Principled BSDF']; src = b.inputs['Base Color'].links[0].from_socket
    if height:
        t = n.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(tex(height, 'Displacement', res), check_existing=True); t.image.colorspace_settings.name = 'Non-Color'; co = n.new('ShaderNodeTexCoord'); mp = n.new('ShaderNodeMapping'); l.new(co.outputs['Object' if box else 'UV'], mp.inputs[0]); l.new(mp.outputs[0], t.inputs[0])
        if box: mp.inputs['Scale'].default_value = (box,) * 3; t.projection = 'BOX'; t.projection_blend = .25
        r = n.new('ShaderNodeMapRange'); r.inputs['From Min'].default_value = lo; r.inputs['From Max'].default_value = hi; r.interpolation_type = 'SMOOTHSTEP'; l.new(t.outputs[0], r.inputs[0]); mx = n.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1
        c = n.new('ShaderNodeMix'); c.data_type = 'RGBA'; c.inputs[6].default_value = (*deep, 1); c.inputs[7].default_value = (1, 1, 1, 1); l.new(r.outputs[0], c.inputs[0]); l.new(src, mx.inputs[6]); l.new(c.outputs[2], mx.inputs[7]); src = mx.outputs[2]
    if stain:
        co = n.new('ShaderNodeTexCoord'); t = n.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value = stain_scale; t.inputs['Detail'].default_value = 6; l.new(co.outputs['Object'], t.inputs['Vector']); r = n.new('ShaderNodeMapRange'); r.inputs['From Min'].default_value = .38; r.inputs['From Max'].default_value = .62; r.inputs['To Min'].default_value = 1 - stain * (1 - stain_low); r.inputs['To Max'].default_value = 1; l.new(t.outputs[0], r.inputs[0])
        mx = n.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1; l.new(src, mx.inputs[6]); l.new(r.outputs[0], mx.inputs[7]); src = mx.outputs[2]
    l.new(src, b.inputs['Base Color']); return m
def oldwood(bright=.72, tint=(1, .72, .48)): m = shade(pbr('rough_wood', '4k', sat=1.25, bright=bright, tint=tint, rough=1.05, bump=1.3), 'rough_wood', '4k', lo=.28, hi=.56, deep=(.05, .026, .014), stain=.85, stain_scale=5); m.node_tree.nodes['Principled BSDF'].inputs['Specular IOR Level'].default_value = .25; return m
def frame(P):
    """Two directions square to a path"""
    T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True) + 1e-9; N = np.zeros_like(P); v = np.cross(T[0], [.13, .21, .97]); v /= np.linalg.norm(v)
    for i in range(len(P)): v = v - T[i] * v.dot(T[i]); v /= np.linalg.norm(v) + 1e-9; N[i] = v
    return T, N, np.cross(T, N)
def even(P, step):
    """The same path with points at an even distance"""
    P = np.asarray(P, float); s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]; q = np.linspace(0, s[-1], max(8, int(s[-1] / step))); return np.stack([np.interp(q, s, P[:, i]) for i in range(3)], -1)
def hemp(): return plain('flax', (.20, .118, .056), .95, noise_scale=45, noise_mix=.6, color2=(.045, .023, .011), bump=.4)
def cord(path, r, mat, seed=0, hairs=60, strands=3, m=30):
    """A hero rope: laid strands of visible fibres, with loose hairs"""
    g = np.random.default_rng(seed); P = even(path, r * .22); T, N, B = frame(P); s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]; parts = []
    for i in range(strands):
        a = s / r / 7.5 * 2 * np.pi + i * 2 * np.pi / strands; C = P + (N * np.cos(a)[:, None] + B * np.sin(a)[:, None]) * r * .5; V, F, U = sweep(C, r * .58 * (1 + .08 * (noise(np.stack([s / r / 3, s * 0 + i, s * 0 + seed], -1)) - .5)), m, 0, i); u = U[:, 0] * 2 * np.pi; v = U[:, 1]; cen = np.repeat(C, m, 0)
        k = np.sin(9 * u - v * 2.6 * 2 * np.pi + 3 * noise(np.stack([v * 2, u * 0 + i, u * 0], -1))) * .5 + .5; k2 = noise(np.stack([np.cos(u) * 5 + v * 3, np.sin(u) * 5, v * 1.2 + i * 9], -1)); parts.append((cen + (V - cen) * (.93 + .09 * k ** .6 + .08 * k2)[:, None], F, U))
    for _ in range(int(hairs)):
        j = g.integers(2, len(P) - 2); a = g.uniform(0, 7); d = N[j] * np.cos(a) + B[j] * np.sin(a); L = r * g.uniform(.5, 2.2); t = np.linspace(0, 1, 7)[:, None]; w = T[j] * g.choice([-1, 1]) * g.uniform(.5, 1.6) + g.normal(0, .4, 3); parts.append(sweep(P[j] + d * r * .85 + (d * t * .8 + w * t + g.normal(0, .5, 3) * t ** 2) * L, r * .035 * (1 - t[:, 0] * .8), 5))
    return mesh('rope', *join(parts)[:2], mat)
def ikat(w, front, back, z, mat, r=.0085, n=4, seed=0, hairs=60):
    """Rope crosswise over the joint of two beams, round to the back"""
    for sgn in (1, -1):
        for i in range(n):
            o = (i - (n - 1) / 2) * r * 2.15; t = np.linspace(-1, 1, 200); half = w * .5 + r * .9; x = np.clip(t * 1.5, -1, 1) * half; over = np.clip(np.abs(t) * 1.5 - 1, 0, .5) * 2; lift = r * (.95 + (1.9 if sgn > 0 else 0)) * (1 - .5 * over); y = front - lift + over * (back - front) - r * .5 * np.cos(np.clip(x / half, -1, 1) * np.pi / 2)
            cord(np.stack([x + o * .72 * sgn, y, z + sgn * x * 1.02 - o * .72], -1), r, mat, seed + i + (20 if sgn > 0 else 0), hairs)

def branch(P, rad, seed, m=22, bark=.2): return sweep(P, rad, m, bark, seed)
def prickle(R=.36, tube=.045, seed=3, vines=11, thick=.0075, thorns=26, long=.13, shoots=9, flat=1.0, out=.25):
    """Thin thorny branches wound into a ring in the x-y plane: bark, thorns"""
    g = np.random.default_rng(seed); n = 1300; th = np.linspace(0, 2 * np.pi, n); wood, spikes = [], []
    def thorn(c, d, tan, L, r):
        t = np.linspace(0, 1, 22); bend = np.cross(d, tan) * g.uniform(-.14, .14) + tan * g.uniform(-.16, .16); rad = r * (.62 * (1 - t) ** .85 + .75 * np.exp(-t * 16)) + .00025; V, F, U = sweep(c - d * r * .4 + d * L * t[:, None] + bend * L * t[:, None] ** 2, rad, 12, .05, g.uniform(0, 50)); U = U.copy(); U[:, 1] = np.repeat(t, 12); spikes.append((V, F, U))
    def grow(P, rad, spots, centre):
        T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True); k = np.arange(len(P))
        for j in spots: rad = rad * (1 + .5 * np.exp(-((k - j) / 5.) ** 2))
        wood.append(branch(P, rad, seed + len(wood)))
        for j in spots:
            o = P[j] - centre(j); o = o - T[j] * o.dot(T[j]); o /= np.linalg.norm(o) + 1e-9; s = np.cross(T[j], o); a = g.normal(0, .8); d = o * np.cos(a) + s * np.sin(a) + T[j] * g.uniform(-.55, .55); d /= np.linalg.norm(d); L = long * (g.uniform(.25, .7) if g.random() < .45 else g.uniform(.7, 1.25)); thorn(P[j], d, T[j], L, max(rad[j], thick * .6))
            if g.random() < .35: d2 = d - 2 * s * s.dot(d) * g.uniform(.5, 1) + T[j] * g.uniform(-.5, .5); d2 /= np.linalg.norm(d2); thorn(P[j], d2, T[j], L * g.uniform(.4, .8), max(rad[j], thick * .6))
    for i in range(vines):
        turns = [2, 3, -2, 4, -3, 2, 5, -4, 3, -2, 1, -5][i % 12]; ph = g.uniform(0, 7); wob = lambda f, s: (fbm(np.stack([np.cos(th) * f, np.sin(th) * f, th * 0 + s + seed * 3.3], -1), 3) - .5)
        rho = tube * (.55 + 1.3 * wob(2.2, i * 3.1) + .35 * (i % 3 == 0)); a = turns * th + ph + 2.4 * wob(1.5, i * 5.3 + 1); r = R * (1 + .11 * wob(1.1, i * 1.7)) + rho * np.cos(a); C = np.stack([R * np.cos(th), R * np.sin(th), th * 0], -1)
        P = np.stack([r * np.cos(th), r * np.sin(th), (rho * np.sin(a) * 1.05 + .03 * wob(1.3, i + 40)) * flat], -1) + .010 * np.stack([wob(9, i + 60), wob(9, i + 70), wob(9, i + 80)], -1); rad = thick * g.uniform(.6, 1.35) * (1 + .5 * wob(6, i * 2.3)); grow(P, rad, np.sort(g.integers(4, n - 5, thorns)), lambda j, C=C: C[j])
    for i in range(shoots): # loose ends that leave the ring
        a0 = g.uniform(0, 2 * np.pi); L = g.uniform(.5, 1.1); k = 200; t = np.linspace(0, 1, k); sg = g.choice([-1, 1]); a = a0 + sg * t * L; r = R + tube * g.uniform(-.4, .7) + out * R * t ** 2.4 * g.uniform(.3, 1); q = g.uniform(0, 90); P = np.stack([r * np.cos(a), r * np.sin(a), flat * (tube * g.uniform(-.8, .8) + t ** 2 * g.uniform(-.12, .12) * R)], -1) + .035 * R * np.stack([fbm(np.stack([t * 5, t * 0 + q + e, t * 0], -1), 3) - .5 for e in (0, 7, 14)], -1)
        grow(P, thick * .85 * (1 - .8 * t ** 1.5), np.sort(g.integers(10, k - 4, 7)), lambda j: np.zeros(3))
    return join(wood), join(spikes)
def bark(bright=.8, tint=(1, .74, .55)): m = pbr('bark_willow', '2k', sat=.9, bright=bright, tint=tint, bump=1.8); n, l = nodes(m); [setattr(x.inputs['Scale'], 'default_value', (1, .55, 1)) for x in n if x.type == 'MAPPING']; return shade(m, stain=.55, stain_scale=14)
def horn():
    """Thorns: bark brown at the foot, pale in the middle, dark at the sharp end"""
    m, n, l = new_mat('thorn'); b = n['Principled BSDF']; uv = n.new('ShaderNodeTexCoord'); sp = n.new('ShaderNodeSeparateXYZ'); r = n.new('ShaderNodeValToRGB'); l.new(uv.outputs['UV'], sp.inputs[0]); l.new(sp.outputs[1], r.inputs[0]); e = r.color_ramp.elements; e[0].position = 0; e[0].color = (.075, .040, .022, 1); e[1].position = 1; e[1].color = (.018, .008, .005, 1)
    for p, c in ((.12, (.13, .070, .036)), (.45, (.20, .110, .056)), (.75, (.085, .036, .018))): x = e.new(p); x.color = (*c, 1)
    t = n.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value = 90; t.inputs['Detail'].default_value = 5; l.new(uv.outputs['Object'], t.inputs['Vector']); mx = n.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = .7; l.new(r.outputs[0], mx.inputs[6]); l.new(t.outputs[0], mx.inputs[7]); l.new(mx.outputs[2], b.inputs['Base Color']); bm = n.new('ShaderNodeBump'); bm.inputs['Strength'].default_value = .35; bm.inputs['Distance'].default_value = .004; l.new(t.outputs[0], bm.inputs['Height']); l.new(bm.outputs[0], b.inputs['Normal']); b.inputs['Roughness'].default_value = .5; return m
def prickle_at(at, turn, **k):
    a, b = prickle(**k); c, d = bark(), horn(); wrap('twig', place(a, turn, at), c); wrap('thorn', place(b, turn, at), d)

# ---- Good Friday
def cross_shape(high=1.0, w=.105, arm=.62, seed=1, joint=.27, wood=None, at=(0, 0, 0), over=.42):
    wood = wood or oldwood(); d = w * .86; z = high * (.5 - joint); a = place(beam(high, w, d, seed), at=at); b = place(beam(arm, w * .94, d * .8, seed + 1), (0, 90, 0), np.array(at) + (0, -d * over, z)); mesh('post', *a[:2], wood, a[2]); mesh('bar', *b[:2], wood, b[2]); return at[2] + z, at[1] - d * over - d * .4, at[1] + d / 2

@scene('salibduri', ratio=.8, size=1.12, cam=(1.35, -5, -.35), look=(0, 0, 0))
def _():
    z, front, back = cross_shape(w=.118, arm=.68, seed=5); n = nail(.16, .021, 9); iron = wrought(); V, F, U = place(n, (100, 0, 0), (0, front - .058, z + .148)); mesh('nail', V, F, iron)
    prickle_at((.004, front - .044, z - .018), (80, 3, 0), R=.176, tube=.021, seed=8, vines=11, thick=.0046, thorns=15, long=.070, shoots=7, out=.35)

@scene('mahkotadepan', ratio=1.0, size=1.17, cam=(-.9, -4.6, .75), look=(0, 0, 0))
def _(): prickle_at((0, 0, 0), (82, 0, 12), R=.355, tube=.045, seed=21, vines=13, thick=.0066, thorns=26, long=.135, shoots=10)

@scene('uratkayu', ratio=16 / 9, size=.42, cam=(-.42, -.92, -.42), look=(.0, 0, .015), high=1080, back=1.6)
def _():
    wood = oldwood(.62); w = .135; d = w * .86; a = beam(1.0, w, d, 11); b = place(beam(1.12, w * .92, d * .8, 15, ends=.004), (0, 90, 0), (.06, -d * .42, 0)); mesh('post', *a[:2], wood, a[2]); mesh('bar', *b[:2], wood, b[2]); ikat(w, -d * .82, d * .5, 0, hemp(), r=.0098, n=4, hairs=90)

def wrought():
    """Forged iron: dark scale, bare worn edges, light rust"""
    m, n, l = new_mat('iron'); b = n['Principled BSDF']; co = n.new('ShaderNodeTexCoord'); geo = n.new('ShaderNodeNewGeometry')
    def ns(sc, de=8, ro=.6): t = n.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value = sc; t.inputs['Detail'].default_value = de; t.inputs['Roughness'].default_value = ro; l.new(co.outputs['Object'], t.inputs['Vector']); return t.outputs[0]
    def rng_(s, a, z, c=0, d=1): r = n.new('ShaderNodeMapRange'); r.inputs['From Min'].default_value = a; r.inputs['From Max'].default_value = z; r.inputs['To Min'].default_value = c; r.inputs['To Max'].default_value = d; l.new(s, r.inputs[0]); return r.outputs[0]
    def mix(f, a, z):
        x = n.new('ShaderNodeMix'); x.data_type = 'RGBA'; l.new(f, x.inputs[0])
        for i, v in ((6, a), (7, z)):
            if isinstance(v, tuple): x.inputs[i].default_value = (*v, 1)
            else: l.new(v, x.inputs[i])
        return x.outputs[2]
    rust = rng_(ns(7, 10, .68), .50, .60); fine = ns(60, 6, .7); edge = rng_(geo.outputs['Pointiness'], .52, .60); iron = mix(edge, mix(rng_(fine, .35, .65), (.055, .052, .052), (.13, .12, .115)), (.36, .33, .30)); red = mix(rng_(fine, .3, .7), (.075, .024, .010), (.17, .058, .020)); l.new(mix(rust, iron, red), b.inputs['Base Color'])
    me = rng_(rust, 0, 1, .92, .0); l.new(me, b.inputs['Metallic']); ro = n.new('ShaderNodeMath'); ro.operation = 'ADD'; l.new(rng_(rust, 0, 1, .30, .75), ro.inputs[0]); l.new(rng_(fine, .3, .7, 0, .22), ro.inputs[1]); l.new(ro.outputs[0], b.inputs['Roughness'])
    h = n.new('ShaderNodeMath'); h.operation = 'ADD'; l.new(fine, h.inputs[0]); l.new(rust, h.inputs[1]); bm = n.new('ShaderNodeBump'); bm.inputs['Strength'].default_value = .5; bm.inputs['Distance'].default_value = .0035; l.new(h.outputs[0], bm.inputs['Height']); l.new(bm.outputs[0], b.inputs['Normal']); return m
def dents(P, C, R, h):
    """Hammer marks: overlapping shallow bowls around the points C"""
    r = np.zeros(len(P))
    for c, q in zip(C, R): d2 = ((P - c) ** 2).sum(1) / q ** 2; r = np.maximum(r, h * q * (1 - d2))
    return r
def nail(L=1.0, w=.074, seed=0):
    """A forged nail along z, head up at z = 0"""
    g = np.random.default_rng(seed); n, m = 700, 128; t = np.linspace(0, 1, n); a = (np.arange(m) + .5) / m * 2 * np.pi; e = .30; sq = np.stack([np.sign(np.cos(a)) * np.abs(np.cos(a)) ** e, np.sign(np.sin(a)) * np.abs(np.sin(a)) ** e], -1); half = w / 2 * (np.clip(1 - t, 0, 1) ** .62 * .93 + .07) * (1 + .10 * np.exp(-t * 30)); tw = .22 * (fbm(np.stack([t * 2, t * 0 + seed * 3.1, t * 0], -1), 2) - .5)
    X = sq[None, :, 0] * half[:, None]; Y = sq[None, :, 1] * half[:, None] * (.86 + .1 * noise(np.stack([t * 6, t * 0 + seed, t * 0], -1)))[:, None]; V = np.stack([X * np.cos(tw)[:, None] - Y * np.sin(tw)[:, None], X * np.sin(tw)[:, None] + Y * np.cos(tw)[:, None], np.repeat(-t[:, None] * L, m, 1)], -1).reshape(-1, 3); N = V * [1, 1, 0]; N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9
    k = 150; z = g.uniform(0, 1, k) ** 1.1; side = g.integers(0, 4, k); q = w / 2 * (1 - z) ** .62; c = np.stack([np.cos(side * np.pi / 2) * q + g.normal(0, .3, k) * q * np.abs(np.sin(side * np.pi / 2)), np.sin(side * np.pi / 2) * q + g.normal(0, .3, k) * q * np.abs(np.cos(side * np.pi / 2)), -z * L], -1); dep = dents(V, c, w * g.uniform(.35, .75, k) * (.45 + .55 * (1 - z)), .10)
    V = V - N * (dep + (fbm(V * 22 + seed * 7, 4) - .5) * w * .07)[:, None]; V[:, 0] += np.repeat((fbm(np.stack([t * 2.4, t * 0 + seed * 5.7, t * 0], -1), 2) - .5) * .06 * t, m); V[:, 1] += np.repeat((fbm(np.stack([t * 2.4, t * 0 + seed * 9.1, t * 0], -1), 2) - .5) * .05 * t, m); shaft = (V, grid_faces(n, m), None)
    # the head: beaten flat over the shaft, with an uneven split edge
    m = 180; a = np.arange(m) / m * 2 * np.pi; prof = np.array([(.30, -.42), (.55, -.36), (.80, -.26), (.96, -.12), (1.02, .02), (1.0, .14), (.93, .24), (.80, .33), (.62, .40), (.42, .45), (.22, .48), (.02, .49)]); s = np.linspace(0, 1, 60); ps = np.linspace(0, 1, len(prof)); pr, pz = np.interp(s, ps, prof[:, 0]), np.interp(s, ps, prof[:, 1]); rr = w * 1.14 * (.86 + .34 * (fbm(np.stack([np.cos(a) * 1.3, np.sin(a) * 1.3, a * 0 + seed * 4], -1), 3)) + .035 * np.cos(4 * a))
    split = 1 - .10 * np.exp(-((np.angle(np.exp(1j * (a - g.uniform(0, 6))))) / .05) ** 2) - .07 * np.exp(-((np.angle(np.exp(1j * (a - g.uniform(0, 6))))) / .04) ** 2); H = np.stack([pr[:, None] * (rr * split)[None] * np.cos(a)[None], pr[:, None] * (rr * split)[None] * np.sin(a)[None], np.repeat(pz[:, None], m, 1) * w * .62], -1).reshape(-1, 3)
    k = 16; ang = g.uniform(0, 7, k); q = np.sqrt(g.uniform(0, 1, k)) * w * 1.0; c = np.stack([np.cos(ang) * q, np.sin(ang) * q, np.full(k, w * .30)], -1); top = np.clip(H[:, 2] / (w * .1), 0, 1); H[:, 2] -= dents(H, c, w * g.uniform(.5, .85, k), .22) * top; H += (np.stack([fbm(H * 26 + seed * 3 + j * 9, 3) for j in range(3)], -1) - .5) * w * .10; tilt = np.array(Matrix.Rotation(g.uniform(-.12, .12), 3, 'X') @ Matrix.Rotation(g.uniform(-.12, .12), 3, 'Y')); return join([shaft, (H @ tilt.T, grid_faces(60, m), None)])

@scene('pakutempa', ratio=.86, size=1.2, cam=(.5, -4.5, 1.3), look=(0, 0, .05))
def _():
    iron = wrought(); w = .078; zc = -.17
    for i, (a, y) in enumerate(((24, .0), (-25, -w * .74), (-1, w * .70))):
        p = nail(1.0, w, 3 + i); V, F, U = place((p[0] + [0, 0, .56], p[1], p[2]), (0, 0, 20 * i)); R = np.array(Matrix.Rotation(math.radians(a), 3, 'Y')); V = (V - [0, 0, zc]) @ R.T + [0, y, zc]; mesh('nail', V, F, iron)
    rope = hemp()
    for sg in (1, -1):
        for i in range(4):
            t = np.linspace(0, 2 * np.pi, 160); r = .0098; tilt = sg * (.42 + .05 * i); z = zc + (i - 1.5) * r * 2.1; hx, hy = .062, .108; c, s = np.cos(t), np.sin(t); x = np.sign(c) * np.abs(c) ** .75 * hx; y = np.sign(s) * np.abs(s) ** .75 * (hy + (.012 if sg > 0 else 0)); cord(np.stack([x, y - .002, z + tilt * x * 1.5 + .02 * s * sg * .3], -1), r, rope, i, 30)

# ---- cloth
def fabric(key, V, n, m, boxes, seconds=2.6, dt=1 / 900, bend=.02, mu=.55, g=4.0, thick=.004, damp=1.2, own=True, floor=None):
    """Cloth that falls on boxes [(low, high, round)] until it rests: V is a grid of n x m points, its first shape is the cloth at rest. Kept in tex/, so the scene builds fast."""
    import hashlib
    f = f'{TEX}/kain_{key}_{hashlib.md5(np.round(np.r_[np.ravel(V), np.ravel([np.r_[a, b, c] for a, b, c in boxes]), [seconds, dt, bend, mu, g, thick, damp, own, floor or 0]], 5).tobytes()).hexdigest()[:8]}.npy'
    if os.path.exists(f): return np.load(f)
    P = np.asarray(V, float).reshape(n, m, 3).copy(); pairs = []
    def add(di, dj, soft):
        I, J = np.meshgrid(np.arange(max(0, -di), n - max(di, 0)), np.arange(max(0, -dj), m - max(dj, 0)), indexing='ij'); st = max(abs(di), abs(dj)); col = (I // st) % 2 if di else (J // st) % 2
        for c in (0, 1): k = col == c; a = (I[k] * m + J[k]); b = ((I[k] + di) * m + J[k] + dj); pairs.append((a, b, np.linalg.norm(P.reshape(-1, 3)[a] - P.reshape(-1, 3)[b], axis=1)[:, None], soft))
    for d in ((1, 0, 1.), (0, 1, 1.), (1, 1, .35), (1, -1, .35), (2, 0, bend), (0, 2, bend), (4, 0, bend * .6), (0, 4, bend * .6)): add(*d)
    X = P.reshape(-1, 3); old = X.copy(); vel = X * 0; ld = np.linalg.norm(X.reshape(n, m, 3)[1:] - X.reshape(n, m, 3)[:-1], axis=-1).mean()
    def apart(X): # keep the layers of the cloth from passing through each other
        d = min(ld * .95, thick * 2.2); c = np.floor(X / d).astype(np.int64) + 4096; key_ = c[:, 0] * 67108864 + c[:, 1] * 8192 + c[:, 2]; o = np.argsort(key_); ks = key_[o]
        for ox in (-1, 0, 1):
            for oy in (-1, 0, 1):
                for oz in (-1, 0, 1):
                    q = key_ + ox * 67108864 + oy * 8192 + oz; i = np.searchsorted(ks, q); ok = i < len(ks); i2 = np.minimum(i, len(ks) - 1); ok &= ks[i2] == q; a = np.nonzero(ok)[0]; b = o[i2[a]]; far = (np.abs(a // m - b // m) > 2) | (np.abs(a % m - b % m) > 2); a, b = a[far], b[far]; w = X[a] - X[b]; L = np.linalg.norm(w, axis=1, keepdims=True) + 1e-9; k = (L < d)[:, 0]; np.add.at(X, a[k], w[k] / L[k] * (d - L[k]) * .35)
    for it in range(int(seconds / dt)):
        vel[:, 2] -= g * dt; vel *= 1 - damp * dt; old = X.copy(); X = X + vel * dt
        for _ in range(2):
            for a, b, r, soft in pairs: w = X[b] - X[a]; L = np.sqrt((w * w).sum(1, keepdims=True)) + 1e-12; w *= .5 * soft * (1 - r / L); X[a] += w; X[b] -= w
        if own and it % 6 == 0: apart(X)
        for lo, hi, r in boxes:
            c, h = (np.array(lo) + hi) / 2, (np.array(hi) - lo) / 2; q = X - c; near = np.nonzero((np.abs(q) < h + thick).all(1))[0]
            if not len(near): continue
            q = q[near]; e = np.abs(q) - h + r; o = np.maximum(e, 0); lo_ = np.linalg.norm(o, axis=1); big = e.max(1); d = lo_ + np.minimum(big, 0) - r; k = d < thick; near, q, e, o, lo_, big, d = near[k], q[k], e[k], o[k], lo_[k], big[k], d[k]
            nr = np.where((big > 0)[:, None], o / (lo_[:, None] + 1e-9), (e == e.max(1, keepdims=True)) * 1.0) * np.sign(q); push = (thick - d)[:, None]; X[near] += nr * push; mv = X[near] - old[near]; tg = mv - nr * (mv * nr).sum(1, keepdims=True); tl = np.linalg.norm(tg, axis=1, keepdims=True) + 1e-12; X[near] -= tg * np.minimum(1, mu * push / tl + .02)
        if floor is not None: k = X[:, 2] < floor + thick; X[k, 2] = floor + thick; X[k, :2] = old[k, :2] + (X[k, :2] - old[k, :2]) * .3
        vel = (X - old) / dt; sp = np.linalg.norm(vel, axis=1, keepdims=True); vel *= np.minimum(1, 3 / (sp + 1e-9))
    np.save(f, X); return X
def joist(lo, hi, r=.012):
    """A box with round edges"""
    b = bpy.data.meshes.new('b'); import bmesh; q = bmesh.new(); bmesh.ops.create_cube(q, size=1); lo, hi = np.array(lo), np.array(hi)
    for v in q.verts: v.co = Vector(tuple((lo + hi) / 2 + np.array(v.co) * (hi - lo)))
    bmesh.ops.bevel(q, geom=q.edges[:], offset=r, segments=3, affect='EDGES'); bmesh.ops.triangulate(q, faces=q.faces[:]); q.to_mesh(b); q.free(); return np.array([v.co[:] for v in b.vertices]), np.array([p.vertices[:] for p in b.polygons])
def thin_sheet(name, V, n, m, mat, thick=.004, sub=1):
    """Cloth with thickness and hem, smoothed"""
    U = np.stack(np.meshgrid(np.arange(n), np.arange(m), indexing='ij'), -1).reshape(-1, 2) / m; o = mesh(name, V, grid_faces(n, m, False), mat, U); a = o.modifiers.new('s', 'SUBSURF'); a.levels = a.render_levels = sub; b = o.modifiers.new('t', 'SOLIDIFY'); b.thickness = thick; b.offset = 0; return o
def linen(color=(.80, .74, .64), tile=5, low=(.45, .36, .26)):
    """Woven linen with light through it. Colour follows broad stains."""
    m = pbr('rough_linen', '2k', sat=0, bright=1.6, tint=color, rough=1.1, bump=.8); n, l = nodes(m); [setattr(x.inputs['Scale'], 'default_value', (tile,) * 3) for x in n if x.type == 'MAPPING']; shade(m, stain=.35, stain_scale=4); b = n['Principled BSDF']; b.inputs['Sheen Weight'].default_value = .25; b.inputs['Specular IOR Level'].default_value = .15
    t = n.new('ShaderNodeBsdfTranslucent'); t.inputs[0].default_value = (*[c * .9 for c in color], 1); x = n.new('ShaderNodeMixShader'); x.inputs[0].default_value = .22; out = n['Material Output']; l.new(b.outputs[0], x.inputs[1]); l.new(t.outputs[0], x.inputs[2]); l.new(x.outputs[0], out.inputs[0]); return m

def shroud():
    """A long linen: behind the post, over both arms, the ends in front, cut on the slant"""
    n, m = 250, 74; w = .105; d = w * .86; z = .23 + w * .47 + .02; cx = .222; W = .150; ry = .27; yb = d / 2 + .03; A, B, C = .60 + yb, .78, .42 + yb; i, t = np.meshgrid(np.linspace(0, 1, n), np.linspace(-.5, .5, m), indexing='ij')
    q = -.16 * (t + .5) * (1 - i) ** 2 + i * (A + B + C) + .13 * (t + .5) * i ** 2; f = np.clip((q - A) / B, 0, 1) * np.pi; back = np.clip(q - A - B, 0, None); front = np.clip(A - q, 0, None); wd = np.interp(f, [0, np.pi / 2, np.pi], [1, .75, 1]); X = -(cx - t * W * wd) * np.cos(f); Y = yb + (ry - t * W * wd) * np.sin(f) - front - back
    ph = t * 2 * np.pi * 5 + 2.2 * fbm(np.stack([q * 2.4, t * 2, q * 0 + 3], -1), 2); amp = .017 * (.6 + .8 * noise(np.stack([q * 4, t * 3, q * 0], -1))); V = np.stack([X, Y, z + .035 + amp * np.sin(ph) + .012 * noise(np.stack([q * 6, t * 6, q * 0 + 9], -1))], -1).reshape(-1, 3)
    return n, m, fabric('shroud', V, n, m, [((-.058, -d / 2 - .012, -.5), (.058, d / 2 + .006, .5), .012), ((-.33, -d * .82 - .006, .23 - w * .5 - .004), (.33, -d * .02 + .006, .23 + w * .5 + .004), .014)], seconds=2.6, dt=1 / 700)
@scene('salibkafan', ratio=.8, size=1.12, cam=(-1.7, -4.7, -.25), look=(0, 0, 0))
def _(): cross_shape(seed=3, arm=.66, wood=oldwood(.62)); n, m, V = shroud(); thin_sheet('cloth', V, n, m, linen(), .0035, 1)

# ---- ground, rocks and plants
def tone(top, tint=(1, 1, 1), sat=1.0):
    """Change the colour of a scanned model: top is the empty that model() returns"""
    done = set()
    for o in top.children_recursive:
        for sl in (o.material_slots if o.type == 'MESH' else ()):
            m = sl.material
            if m is None or m.name in done: continue
            done.add(m.name); n, l = nodes(m); b = next((x for x in n if x.type == 'BSDF_PRINCIPLED'), None)
            if b is None or not b.inputs['Base Color'].links: continue
            src = b.inputs['Base Color'].links[0].from_socket; h = n.new('ShaderNodeHueSaturation'); h.inputs['Saturation'].default_value = sat; x = n.new('ShaderNodeMix'); x.data_type = 'RGBA'; x.blend_type = 'MULTIPLY'; x.inputs[0].default_value = 1; x.inputs[7].default_value = (*tint, 1); l.new(src, h.inputs['Color']); l.new(h.outputs[0], x.inputs[6]); l.new(x.outputs[2], b.inputs['Base Color'])
    return top
def pieces(name, tint=(1, 1, 1), sat=1.0, res='1k'):
    """The separate parts of a scanned set, each centred with its foot at 0 and one unit in its longest side"""
    top = tone(model(name, res), tint, sat); bpy.context.view_layer.update(); out = []
    for o in list(top.children_recursive):
        if o.type != 'MESH': continue
        k = len(o.data.vertices); v = np.empty(k * 3, np.float32); o.data.vertices.foreach_get('co', v); M = np.array(o.matrix_world); v = v.reshape(-1, 3) @ M[:3, :3].T; lo, hi = v.min(0), v.max(0); v = (v - [(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]]) / (hi - lo).max(); me = o.data.copy(); me.vertices.foreach_set('co', v.astype(np.float32).ravel()); me.update(); out.append(me)
    for o in list(top.children_recursive) + [top]: bpy.data.objects.remove(o)
    return out
def put(me, at, scale, turn=(0, 0, 0)): o = bpy.data.objects.new('b', me); o.location = at; o.scale = (scale,) * 3 if np.isscalar(scale) else scale; o.rotation_euler = deg(*turn); bpy.context.collection.objects.link(o); return o
def earth(x, y, nx, ny, f, name, tile, deep, res='2k', far=1.0, **k):
    """Ground: height f(x, y) plus the relief of a scan, finer near the camera"""
    X, Y = np.meshgrid(np.linspace(*x, nx), y[0] + (y[1] - y[0]) * np.linspace(0, 1, ny) ** far, indexing='ij'); Z = f(X, Y) + (sample(height_map(name, res), X * tile, Y * tile) - .5) * deep; m = pbr(name, res, **k)
    return mesh('earth', np.stack([X, Y, Z], -1).reshape(-1, 3), grid_faces(nx, ny, False)[:, ::-1], m, np.stack([X, Y], -1).reshape(-1, 2) * tile), m
def xy(X, Y, s=0.0): return np.stack([X, Y, X * 0 + s], -1)
def slim(part, m=360, k=2):
    V, F, U = part; n = len(V) // m; V = V.reshape(n, m, 3)[::k, ::k]; U = U.reshape(n, m, 2)[::k, ::k]; return V.reshape(-1, 3), grid_faces(*V.shape[:2]), U.reshape(-1, 2)

@scene('golgota', ratio=16 / 9, high=900, size=4, cam=(-.6, -9, .42), look=(0, 0, 1.72), back=1.7)
def _():
    g = np.random.default_rng(4); top = lambda X, Y: 1.12 * np.exp(-((X - 1.15) / 1.75) ** 2 - ((Y - .1) / 2.2) ** 2) + .05
    def f(X, Y): r = 1 - np.abs(fbm(xy(X * .9, Y * .9, 3), 5) * 2 - 1); a = np.clip((3.55 - np.abs(X)) / .5, .15, 1); return top(X, Y) + ((r - .78) * .75 + (fbm(xy(X * 3, Y * 3, 8), 4) - .5) * .22) * a - .28 * np.clip((-Y - 2.4) / 3, 0, 1)
    _, m = earth((-5.2, 5.2), (-6.2, 3.2), 1200, 760, f, 'rocky_trail_02', .42, .10, sat=.75, bright=.75, tint=(.86, .74, .62)); shade(m, 'rocky_trail_02', lo=.25, hi=.6, deep=(.18, .14, .11), stain=.6, stain_scale=1.2); hi = lambda x, y: float(f(np.array([x]), np.array([y]))[0])
    wood = oldwood(.6); wood.node_tree.nodes['Principled BSDF'].inputs['Roughness']
    for x, y, h, yaw, lean, sd in ((1.15, .1, 2.72, -10, .8, 5), (-.32, .75, 1.95, 16, -2.6, 7), (2.52, .65, 1.98, -24, 2.4, 13)):
        w = .083 if h > 2.5 else .078; d = w * .86
        if sd != 13: a = slim(beam(1.0, w, d, sd)); b = slim(place(beam(.60, w * .94, d * .8, sd + 1), (0, 90, 0), (0, -d * .42, .25)))
        else: a, b = [(q[0] * [-1, 1, 1], q[1][:, ::-1], q[2]) for q in (a, b)]
        R = (0, lean, yaw); z0 = hi(x, y) - .16
        for q in (a, b): V, F, U = place((q[0] * h, q[1], q[2]), R, (x, y, z0 + h / 2)); mesh('wood', V, F, wood, U)
        rp = hemp(); q0 = [o for o in bpy.data.objects]; ikat(w, -d * .82, d * .5, .25, rp, r=.0062, n=3, hairs=0)
        for o in bpy.data.objects:
            if o not in q0: k = len(o.data.vertices); v = np.empty(k * 3, np.float32); o.data.vertices.foreach_get('co', v); v = place((v.reshape(-1, 3) * h, 0, 0), R, (x, y, z0 + h / 2))[0]; o.data.vertices.foreach_set('co', v.astype(np.float32).ravel()); o.data.update()
    dark = dict(tint=(.62, .54, .47), sat=.55); big = [p for nm in ('namaqualand_boulder_03', 'namaqualand_boulder_05', 'namaqualand_boulder_06', 'boulder_01', 'rock_09') for p in pieces(nm, res='2k', **dark)]; small = pieces('rock_moss_set_01', (.6, .52, .45), .4) + pieces('namaqualand_boulders_01', **dark)
    for i, (x, y, s) in enumerate(((.62, -.35, .62), (1.75, -.25, .55), (1.42, -.5, .34), (-.85, .35, .5), (2.95, .2, .62), (-1.6, -.9, .8), (.05, -1.5, .75), (2.3, -1.7, .85), (-2.7, .1, .55), (-.35, -2.9, .6), (1.3, -2.6, .55), (3.15, -1.2, .4), (-2.2, -2.4, .5), (.9, .35, .3))): put(big[i % len(big)], (x, y, hi(x, y) - s * .20), s * g.uniform(.9, 1.1), (g.uniform(-14, 14), g.uniform(-14, 14), g.uniform(0, 360)))
    for _ in range(420):
        x, y = g.uniform(-3.4, 3.4), g.uniform(-4.8, 1.2); s = .05 + .20 * g.random() ** 3; put(small[g.integers(len(small))], (x, y, hi(x, y) - s * .15), s, (g.uniform(-20, 20), g.uniform(-20, 20), g.uniform(0, 360)))
    grass = pieces('grass_medium_02', (1.0, .82, .55), .8)
    for _ in range(330):
        x, y = g.uniform(-3.4, 3.4), g.uniform(-4.4, 1.0)
        if noise(np.array([[x * 1.6, y * 1.6, 2.]]))[0] < .46: continue
        s = g.uniform(.16, .40) * (.75 if y < -2.5 else 1); put(grass[g.integers(len(grass))], (x, y, hi(x, y) - .03), (s, s, s * g.uniform(.9, 1.5)), (g.uniform(-10, 10), g.uniform(-10, 10), g.uniform(0, 360)))

def grave_cloth():
    """Grave linen left on the step: a long gathered cloth, one end over the edge on to the ground"""
    n, m = 190, 74; s, t = np.meshgrid(np.linspace(0, 1.15, n), np.linspace(-.5, .5, m), indexing='ij'); s2 = s + .14 * (t + .5) * s; ph = t * 2 * np.pi * 5 + 2.4 * fbm(np.stack([s * 2, t * 2, s * 0], -1), 2)
    V = np.stack([t * .40 * (1 - .25 * np.sin(s * 2.4)) + .10 * np.sin(s * 2.6), .42 - s2 * .95, .25 + .022 * np.sin(ph) + .012 * noise(np.stack([s * 7, t * 7, s * 0], -1))], -1).reshape(-1, 3); return n, m, fabric('tomb', V, n, m, [((-1, -.22, -.1), (1, .7, .20), .03)], g=5., thick=.005, floor=0., seconds=1.9, dt=1 / 700)
@scene('kuburkosong', ratio=16 / 9, high=900, size=4, cam=(-.5, -9, 1.5), look=(0, 0, 1.68), back=1.4)
def _():
    g = np.random.default_rng(12); cx, hw, hz = 1.38, .54, 1.52; nx, nz = 1240, 640; X, Z = np.meshgrid(np.linspace(-4.3, 4.3, nx), np.linspace(-.3, 4.0, nz), indexing='ij'); p = np.stack([X, X * 0, Z], -1); nm = 'rock_face_03'; T = .15
    # the opening: a hewn door with a round head
    zz = np.clip(Z - (hz - hw * .75), 0, None) / .75; wob = (fbm(p * 5 + 3, 3) - .5) * .07; dist = np.where(zz > 0, np.hypot(X - cx, zz), np.abs(X - cx)) - hw + wob; hewn = np.exp(-np.clip(np.maximum(np.abs(X - cx - .25) - 1.35, Z - 2.15), 0, None) ** 2 / .09)
    bed = Z + .22 * X + .5 * (fbm(p * .8, 3) - .5); step = bed * 2.3; ledge = np.floor(step) + np.clip((step % 1) / .22, 0, 1) - step; big = (fbm(p * [.55, 1, .7] + 5, 5) - .5) * 1.7 + .16 * ledge + (fbm(p * [1.6, 1, 3.5] + 9, 4) - .5) * .30
    chis = (np.abs(fbm(p * [5, 1, 9] + [0, 0, 40], 3) * 2 - 1) - .3) * .035; Y = -(big * (1 - hewn) + hewn * (.10 + chis)) + .10 + (.55 - .13 * np.clip(Z, 0, 4)) * -.35 - (sample(height_map(nm), X * T, Z * T) - .5) * (.42 - .30 * hewn)
    blk = noise(np.stack([np.floor(X * 2.6 + .8 * fbm(p * 3, 2)), X * 0 + 5, X * 0], -1) * 7.3); crest = 2.95 + .55 * (fbm(np.stack([X * .8, X * 0 + 2, X * 0], -1), 4) - .5) * 2 + .07 * X + .20 * blk + .10 * (fbm(np.stack([X * 6, X * 0 + 9, X * 0], -1), 3) - .5); over = np.clip((Z - crest) / .25, 0, None); rough = fbm(p * 4 + 30, 4) - .5; Y = Y + .9 * over ** 1.25 + 1.1 * rough * np.clip(over, 0, 1)
    inn = np.clip(-dist / .05, 0, 1); inn = inn * inn * (3 - 2 * inn); depth = .85 * inn; sx = np.sign(X - cx) * (Z < hz - .2); V = np.stack([X, Y + depth, np.minimum(Z, crest + .35 * (1 - np.exp(-over * .8)))], -1); uv = np.stack([X - depth * sx, Z + depth * (Z >= hz - .2)], -1) * T
    F = grid_faces(nx, nz, False); keep = ~((dist.reshape(-1)[F] < -.052).all(1)) & ~((over.reshape(-1)[F] > 3).all(1)); rock = pbr(nm, '2k', sat=.8, bright=.46, tint=(1, .82, .68), rough=1.1, bump=1.2); shade(rock, nm, lo=.22, hi=.55, deep=(.12, .085, .06), stain=.7, stain_scale=1.1); mesh('wall', V.reshape(-1, 3), F[keep], rock, uv.reshape(-1, 2))
    # the room behind it, lit from inside
    inside = pbr(nm, '2k', box=.5, sat=.9, bright=.8, tint=(1, .86, .70), bump=1)
    k = 160; a = np.linspace(0, 1, k); A, B = np.meshgrid(a, a, indexing='ij')
    for o, u, v in (((-.2, 2.6, -.1), (3.2, 0, 0), (0, 0, 2.3)), ((-.2, .55, -.1), (0, 2.05, 0), (0, 0, 2.3)), ((3.0, .55, -.1), (0, 2.05, 0), (0, 0, 2.3)), ((-.2, .55, 2.0), (3.2, 0, 0), (0, 2.05, 0)), ((-.2, .3, .0), (3.2, 0, 0), (0, 2.3, 0))):
        P = np.array(o) + A[..., None] * np.array(u) + B[..., None] * np.array(v); nn = np.cross(u, v); nn = nn / np.linalg.norm(nn); P = P + nn * ((fbm(P * 2.5, 5) - .5) * .28 + (np.abs(fbm(P * [7, 7, 12], 3) - .5) * .06))[..., None]; mesh('room', P.reshape(-1, 3), grid_faces(k, k, False), inside)
    V, F = joist((.6, 1.75, 0), (2.4, 2.6, .55), .03); o = mesh('bench', V, F, inside)
    lamp((.45, .95, .95), 120, .16, (1, .70, .40)); lamp((2.35, 2.0, .9), 14, .2, (1, .62, .30))
    # the round stone, rolled aside
    n, m = 150, 900; s = np.linspace(0, 1, n); a = np.arange(m) / m * 2 * np.pi; R = .80; W = .27; prof = np.array([(0, -.5), (.55, -.53), (.86, -.49), (.965, -.40), (1, -.2), (1, .2), (.96, .42), (.8, .5), (0, .5)]); q = np.r_[0, np.cumsum(np.hypot(*np.diff(prof * [R, W], axis=0).T))]; q /= q[-1]; pr = np.interp(s, q, prof[:, 0]) * R + 1e-4; py = np.interp(s, q, prof[:, 1]) * W; rim = 1 + .05 * (fbm(np.stack([np.cos(a) * 1.6, np.sin(a) * 1.6, a * 0 + 4], -1), 4) - .5) * 2
    P = np.stack([pr[:, None] * rim * np.cos(a), np.repeat(py[:, None], m, 1), pr[:, None] * rim * np.sin(a)], -1); face = np.stack([P[..., 0], P[..., 2]], -1) * .5; nrm = np.stack([pr[:, None] / R * np.cos(a) * .5, np.repeat(np.sign(py)[:, None], m, 1) * np.clip(1.2 - pr[:, None] / R, 0, 1), pr[:, None] / R * np.sin(a) * .5], -1); nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True) + 1e-9
    P = P + nrm * ((sample(height_map('rock_boulder_dry'), face[..., 0] + .2, face[..., 1] + .4 + P[..., 1] * .5) - .5) * .075 + (fbm(P * 5, 5) - .5) * .06 - np.clip(fbm(P * 3 + 8, 4) - .62, 0, 1) * .5)[..., None]; st = pbr('rock_boulder_dry', '2k', sat=.8, bright=.55, tint=(1, .82, .66), rough=1.1, bump=1.3); shade(st, 'rock_boulder_dry', lo=.25, hi=.6, deep=(.16, .11, .08), stain=.6, stain_scale=2)
    Q, F, U = place((P.reshape(-1, 3), grid_faces(n, m), None), (-5, 7, -7), (2.50, -.62, .80)); mesh('stone', Q, F, st, np.stack([face[..., 0] + .2, face[..., 1] + .4 + P[..., 1] * .5], -1).reshape(-1, 2))
    # ground, step, linen, plants
    f = lambda X, Y: -.03 + .10 * (fbm(xy(X * 1.1, Y * 1.1, 6), 4) - .5) + .12 * np.exp(-((Y + .1) / .25) ** 2) * (np.abs(X - cx) > .9) - .06 * np.exp(-((Y + .66) / .17) ** 2) * (X > .3); hi = lambda x, y: float(f(np.array([x]), np.array([y]))[0])
    _, m = earth((-5, 5), (-4, .9), 1300, 640, f, 'dry_ground_rocks', .55, .07, sat=.8, bright=.6, tint=(1, .84, .68)); V, F = joist((-.72, -.24, -.1), (.72, .62, .19), .03); o = mesh('sill', V + [cx, -.12, 0], F, st); a = o.modifiers.new('s', 'SUBSURF'); a.subdivision_type = 'SIMPLE'; a.levels = a.render_levels = 5; tx = bpy.data.textures.new('r', 'CLOUDS'); tx.noise_scale = .12; dm = o.modifiers.new('d', 'DISPLACE'); dm.texture = tx; dm.strength = .035; st2 = pbr('rock_boulder_dry', '2k', box=.8, sat=.8, bright=.6, tint=(1, .82, .66)); o.data.materials.clear(); o.data.materials.append(st2)
    n, m, V = grave_cloth(); thin_sheet('cloth', V + [cx - .12, -.12, 0], n, m, linen((.56, .49, .40), 4), .006, 1)
    stones = pieces('rock_moss_set_01', (.75, .62, .5), .45) + pieces('namaqualand_boulders_01', (.7, .58, .48), .5); big = pieces('namaqualand_boulder_05', (.6, .5, .42), .5, '2k') + pieces('namaqualand_boulder_03', (.6, .5, .42), .5, '2k')
    for x, y, s in ((-3.0, -.55, 1.0), (-2.1, -.75, .55), (-1.2, -.35, .42), (3.35, -1.1, .5), (-3.3, -1.3, .5)): put(big[g.integers(2)], (x, y, hi(x, y) - s * .14), s, (g.uniform(-9, 9), g.uniform(-9, 9), g.uniform(0, 360)))
    line = lambda x: float(np.interp(x, X[:, 0], crest.max(1)))
    for x in np.arange(-3.9, 4.0, .34): c = g.uniform(.30, .75); x = x + g.normal(0, .1); put(big[g.integers(len(big))], (x, .30 + .25 * g.random(), line(x) - c * .34), c, (g.uniform(-15, 15), g.uniform(-15, 15), g.uniform(0, 360)))
    for _ in range(190):
        x, y = g.uniform(-3.5, 3.5), g.choice([-.35, -1.2]) + g.normal(0, .3); s = .03 + .16 * g.random() ** 3
        if abs(x - cx) > .8 or y < -.7: put(stones[g.integers(len(stones))], (x, y, hi(x, y) - s * .12), s, (g.uniform(-20, 20), g.uniform(-20, 20), g.uniform(0, 360)))
    grass = pieces('grass_medium_02', (.95, .95, .6), 1) + pieces('grass_medium_01', (.75, .8, .55), .9); shr = pieces('shrub_04', (.7, .8, .6), .9) + pieces('wild_rooibos_bush', (.9, .95, .7), 1)
    for _ in range(150):
        x = g.uniform(-3.5, 3.5); y = -.30 + g.normal(0, .16) if g.random() < .7 else g.uniform(-1.9, -.7)
        if abs(x - cx) > .95 and not (1.7 < x < 3.45 and y > -1): s = g.uniform(.12, .34); put(grass[g.integers(len(grass))], (x, y, hi(x, y) - .02), s, (0, 0, g.uniform(0, 360)))
    for _ in range(70): x = g.uniform(-3.8, 3.8); put(grass[g.integers(len(grass))], (x, g.uniform(-.05, .3), line(x) - .06), g.uniform(.14, .34), (g.uniform(-12, 12), 0, g.uniform(0, 360)))
    for x, y, s in ((.36, -.42, .5), (-.6, -.3, .55), (-2.6, -.95, .6), (3.4, -.6, .6), (-1.75, -.35, .7)): put(shr[g.integers(len(shr))], (x, y, hi(x, y) - .03), s, (0, 0, g.uniform(0, 360)))

# ---- lilies
def petal(L, W, seed, flare=1.0, n=90, m=41):
    """One petal of a trumpet lily, opened along x, the flower's axis is z"""
    g = np.random.default_rng(seed); t = np.linspace(0, 1, n); q = np.linspace(-1, 1, m); K = np.array([(.030, 0), (.055, .16), (.085, .34), (.135, .54), (.23, .72), (.38, .845), (.53, .86), (.63, .79)]); K[4:, 0] = K[3, 0] + (K[4:, 0] - K[3, 0]) * flare
    bz = []
    P0 = np.vstack([2 * K[0] - K[1], K, 2 * K[-1] - K[-2]])
    for i in range(1, len(P0) - 2):
        u = np.linspace(0, 1, 40, endpoint=False)[:, None]; a, b, c, d = P0[i - 1:i + 3]; bz.append(.5 * (2 * b + (c - a) * u + (2 * a - 5 * b + 4 * c - d) * u ** 2 + (3 * b - a - 3 * c + d) * u ** 3))
    C = np.vstack(bz); s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(C, axis=0), axis=1))]; C = np.stack([np.interp(t * s[-1], s, C[:, i]) for i in (0, 1)], -1); d = np.gradient(C, axis=0); d /= np.linalg.norm(d, axis=1, keepdims=True); nr = np.stack([d[:, 1], -d[:, 0]], -1) # outward
    w = W * np.interp(t, [0, .12, .3, .5, .66, .8, .9, .96, 1], [.16, .22, .38, .72, .98, .86, .54, .27, .012]); w = np.convolve(np.pad(w, 4, 'edge'), np.ones(9) / 9, 'valid'); w[-3:] = [w[-3] * .75, w[-3] * .42, w[-3] * .03]
    T, Q = np.meshgrid(t, q, indexing='ij'); off = Q * w[:, None]; r = np.maximum(C[:, 0], .03)[:, None]; tube = np.clip((.80 - T) / .35, 0, 1) ** .8; ang = off / (r * 1.08); wrapx = r * np.cos(ang) - r; wrapy = r * np.sin(ang); flat = -off ** 2 * 1.0 * np.clip((T - .45) * 2, 0, 1)
    ruf = (.030 * np.sin(T * 21 + 6 * g.random() + 2 * Q) + .055 * (fbm(np.stack([T * 5, Q * 1.2, T * 0 + seed * 3.7], -1), 3) - .5)) * np.abs(Q) ** 2.2 * np.clip((T - .35) * 1.8, 0, 1); mid = -.012 * np.exp(-(Q / .10) ** 2) * np.clip(T * 6, 0, 1) * (1 - T) ** .3 + .008 * np.exp(-((np.abs(Q) - .20) / .10) ** 2) * (1 - T); bow = -.05 * (1 - Q ** 2) * np.sin(np.pi * np.clip((T - .5) * 2, 0, 1))
    h = ruf + mid + bow + (1 - tube) * flat; x = C[:, :1] + tube * wrapx * np.abs(nr[:, :1]) + h * nr[:, :1]; z = C[:, 1:] + h * nr[:, 1:] + tube * wrapx * nr[:, 1:] * .3; y = tube * wrapy + (1 - tube) * off * (1 - .12 * Q ** 2); y = y + .05 * (g.random() - .5) * T ** 2
    V = np.stack([x, y, z], -1).reshape(-1, 3) * [1, 1, 1] * L; return V, grid_faces(n, m, False), np.stack([Q * .5 + .5, T], -1).reshape(-1, 2)
def spin(p, a): c, s = np.cos(a), np.sin(a); return p[0] @ np.array([[c, s, 0], [-s, c, 0], [0, 0, 1]]), p[1], p[2]
def lily(seed, flare=1.0):
    """A flower: petals, stamens, pollen, pistil, each as one part"""
    g = np.random.default_rng(seed); P = [spin(petal(1, .125, seed * 10 + i, flare * g.uniform(.86, 1.12)), i * 2 * np.pi / 3 + g.normal(0, .05)) for i in range(3)]; P2 = [spin(petal(1.0, .185, seed * 10 + i + 5, flare * g.uniform(.82, 1.08)), i * 2 * np.pi / 3 + np.pi / 3 + g.normal(0, .05)) for i in range(3)]; P = [(v * [1.06, 1.06, 1] + [0, 0, -.004], f, u) for v, f, u in P] + P2; fil, pol, pis = [], [], []
    t = np.linspace(0, 1, 30)
    for i in range(6):
        a = i * np.pi / 3 + g.normal(0, .12); r = .02 + .15 * t ** 1.7 * g.uniform(.75, 1.2); C = np.stack([r * np.cos(a), r * np.sin(a), .05 + t * g.uniform(.76, .84)], -1); fil.append(sweep(C, .0065 * (1 - .45 * t), 10)); e = C[-1]; tl = np.array([-np.sin(a), np.cos(a), g.normal(0, .5)]) + np.array([np.cos(a), np.sin(a), 0]) * g.normal(0, .4); tl /= np.linalg.norm(tl); u = np.linspace(-1, 1, 40); A = e + tl * u[:, None] * .062 + np.array([0, 0, 1]) * (-.016 * u[:, None] ** 2 + .004); v, f, x = sweep(A, .0165 * np.sqrt(np.clip(1 - np.abs(u) ** 3, .002, 1)), 22); v = v + (np.stack([noise(v * 160 + j * 7 + seed) for j in range(3)], -1) - .5) * .009; pol.append((v, f, x))
    C = np.stack([.03 * t ** 2, .02 * t ** 2, .05 + .90 * t], -1); pis.append(sweep(C, .0095 * (1 - .25 * t) + .006 * np.exp(-((t - 1) / .06) ** 2), 14)); a = np.linspace(0, 2 * np.pi, 24, endpoint=False); s = np.linspace(0, 1, 12); q = np.sin(s * np.pi) ** .7 * (.028 * (1 + .22 * np.cos(3 * a))[:, None]) + .0005; pis.append((np.stack([.03 + q.T * np.cos(a), .02 + q.T * np.sin(a), np.repeat(.945 + .022 * -np.cos(s * np.pi)[:, None], 24, 1)], -1).reshape(-1, 3), grid_faces(12, 24), np.zeros((288, 2)))); return join(P), join(fil), join(pol), join(pis)
def bud(L, seed):
    """A closed bud: six ribs, pointed end"""
    n, m = 120, 72; t = np.linspace(0, 1, n); a = np.arange(m) / m * 2 * np.pi; r = np.interp(t, [0, .06, .2, .45, .68, .85, .95, 1], [.028, .042, .062, .088, .112, .092, .045, .004]); r = np.convolve(np.pad(r, 5, 'edge'), np.ones(11) / 11, 'valid'); r[-2:] = [.018, .002]; rib = 1 + .055 * np.cos(6 * a)[None] * np.sin(np.pi * t)[:, None] + .06 * np.cos(3 * a)[None] * (t * 1.0)[:, None]; b = .09 * t ** 2; P = np.stack([r[:, None] * rib * np.cos(a) + b[:, None], r[:, None] * rib * np.sin(a), np.repeat(t[:, None], m, 1)], -1) * L; return P.reshape(-1, 3), grid_faces(n, m), np.stack([np.repeat(a[None] / (2 * np.pi), n, 0), np.repeat(t[:, None], m, 1)], -1).reshape(-1, 2)
def strand(C, W, up, seed, m=11, fold=.25, wave=.02, tip=1.0):
    """A leaf along the path C (n,3) with half width W per point; up: direction its face looks to"""
    n = len(C); t = np.linspace(0, 1, n); T = np.gradient(C, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True) + 1e-9; S = np.cross(T, up); S /= np.linalg.norm(S, axis=1, keepdims=True) + 1e-9; N = np.cross(S, T); q = np.linspace(-1, 1, m); w = np.broadcast_to(W, n); h = fold * np.abs(q)[None] * w[:, None] + wave * np.sin(t * 17 + seed)[:, None] * (np.abs(q) ** 2)[None] * w[:, None] * 3 * np.sign(q)[None]
    V = C[:, None] + S[:, None] * (q[None, :, None] * w[:, None, None]) + N[:, None] * h[..., None]; return V.reshape(-1, 3), grid_faces(n, m, False), np.stack([np.repeat(q[None] * .5 + .5, n, 0) * .98 + .01 + (seed % 97), np.repeat(t[:, None], m, 1)], -1).reshape(-1, 2)
def leafmat(name, ramp, veins=26, rough=.42, trans=.3, vary=.35, coat=.15, bump=.4, dry=None):
    """A thin living leaf. UV x: across the leaf plus a whole number per leaf, y: along it."""
    m, n, l = new_mat(name); b = n['Principled BSDF']; uv = n.new('ShaderNodeTexCoord'); sp = n.new('ShaderNodeSeparateXYZ'); l.new(uv.outputs['UV'], sp.inputs[0]); r = n.new('ShaderNodeValToRGB'); l.new(sp.outputs[1], r.inputs[0]); e = r.color_ramp.elements
    for i, (p, c) in enumerate(ramp): x = e[0] if i == 0 else e[1] if i == len(ramp) - 1 else e.new(p); x.position = p; x.color = (*c, 1)
    def math_(op, a, c): x = n.new('ShaderNodeMath'); x.operation = op; l.new(a, x.inputs[0]); x.inputs[1].default_value = c; return x.outputs[0]
    wv = math_('SINE', math_('MULTIPLY', sp.outputs[0], veins * 2 * math.pi), 0); fl = math_('FLOOR', sp.outputs[0], 0); wn = n.new('ShaderNodeTexWhiteNoise'); wn.noise_dimensions = '1D'; l.new(fl, wn.inputs['W']); ns = n.new('ShaderNodeTexNoise'); ns.inputs['Scale'].default_value = 9; ns.inputs['Detail'].default_value = 5; l.new(uv.outputs['Object'], ns.inputs['Vector'])
    h = n.new('ShaderNodeHueSaturation'); v = n.new('ShaderNodeMapRange'); v.inputs['To Min'].default_value = 1 - vary; v.inputs['To Max'].default_value = 1 + vary; l.new(wn.outputs[0], v.inputs[0]); l.new(v.outputs[0], h.inputs['Value']); hu = n.new('ShaderNodeMapRange'); hu.inputs['To Min'].default_value = .5 - vary * .05; hu.inputs['To Max'].default_value = .5 + vary * .04; l.new(wn.outputs[1], hu.inputs[0]); l.new(hu.outputs[0], h.inputs['Hue']); l.new(r.outputs[0], h.inputs['Color'])
    mx = n.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = .45; g = n.new('ShaderNodeMapRange'); g.inputs['From Min'].default_value = .3; g.inputs['From Max'].default_value = .65; g.inputs['To Min'].default_value = .35; l.new(ns.outputs[0], g.inputs[0]); l.new(h.outputs[0], mx.inputs[6]); l.new(g.outputs[0], mx.inputs[7]); col = mx.outputs[2]
    l.new(col, b.inputs['Base Color']); b.inputs['Roughness'].default_value = rough; b.inputs['Coat Weight'].default_value = coat; b.inputs['Coat Roughness'].default_value = .3; bm = n.new('ShaderNodeBump'); bm.inputs['Strength'].default_value = bump; bm.inputs['Distance'].default_value = .002; l.new(wv, bm.inputs['Height']); l.new(bm.outputs[0], b.inputs['Normal'])
    t = n.new('ShaderNodeBsdfTranslucent'); l.new(col, t.inputs[0]); x = n.new('ShaderNodeMixShader'); x.inputs[0].default_value = trans; l.new(b.outputs[0], x.inputs[1]); l.new(t.outputs[0], x.inputs[2]); l.new(x.outputs[0], n['Material Output'].inputs[0]); return m

@scene('lilinyata', ratio=1.12, size=2.36, cam=(.3, -9, .7), look=(0, 0, 1.27))
def _():
    g = np.random.default_rng(5); white = leafmat('petal', ((0, (.34, .42, .14)), (.16, (.62, .66, .40)), (.42, (.86, .86, .78)), (1, (.92, .91, .87))), 9, .42, .30, .03, 0, .35); white.node_tree.nodes['Principled BSDF'].inputs['Subsurface Weight'].default_value = .25; white.node_tree.nodes['Principled BSDF'].inputs['Subsurface Radius'].default_value = (.03, .03, .02); [setattr(x.inputs[0], 'default_value', .10) for x in white.node_tree.nodes if x.type == 'MIX' and x.blend_type == 'MULTIPLY']
    budm = leafmat('bud', ((0, (.16, .25, .055)), (.45, (.42, .50, .20)), (1, (.72, .74, .52))), 6, .45, .1, .06, 0, .25); green = leafmat('leaf', ((0, (.05, .105, .022)), (.5, (.036, .092, .020)), (1, (.06, .11, .025))), 7, .38, .28, .30, .25, .5); stem = plain('stem', (.075, .13, .03), .5, noise_scale=20, color2=(.04, .075, .02), bump=.15); fila = plain('stamen', (.62, .68, .42), .5, sss=.2); poll = plain('pollen', (.52, .22, .025), .95, noise_scale=70, color2=(.30, .10, .012), bump=.6); pist = plain('pistil', (.42, .55, .20), .4, sss=.2)
    def aim(p, at, d, size, roll): z = np.array(d, float); z /= np.linalg.norm(z); x = np.cross([0, 0, 1.0], z); x /= np.linalg.norm(x) + 1e-9; y = np.cross(z, x); R = np.stack([x, y, z], -1) @ np.array(Matrix.Rotation(roll, 3, 'Z')); return p[0] * size @ R.T + at, p[1], p[2]
    def flower(at, d, size, seed, flare=1.0):
        a, b, c, e = lily(seed, flare); r = g.uniform(0, 6)
        for p, m, th in ((a, white, .007), (b, fila, 0), (c, poll, 0), (e, pist, 0)):
            q = aim(p, at, d, size, r); o = mesh('lili', *q[:2], m, q[2])
            if th: s = o.modifiers.new('t', 'SOLIDIFY'); s.thickness = th; s.offset = 0; u = o.modifiers.new('s', 'SUBSURF'); u.levels = u.render_levels = 1
    def stalk(a, b, bend, r0, r1, n=60): t = np.linspace(0, 1, n)[:, None]; C = np.array(a) * (1 - t) + np.array(b) * t + np.array(bend) * 4 * t * (1 - t); v = sweep(C, r0 + (r1 - r0) * t[:, 0], 16, .06, 1); mesh('stem', *v[:2], stem, v[2]); return C
    def plant(base, tip, bend, flowers, buds, leaves, seed):
        C = stalk(base, tip, bend, .030, .017, 120); e = C[-1]
        for d, size, off, fl in flowers: d = np.array(d, float); d /= np.linalg.norm(d); a = C[int(119 - off)]; f = a + d * .16 + [0, 0, .10]; t = np.linspace(0, 1, 30)[:, None]; P = a * (1 - t) ** 2 + 2 * t * (1 - t) * (a + [0, 0, .12] + d * .03) + t ** 2 * f; v = sweep(P, .0135, 12); mesh('stalk', *v[:2], stem); flower(f - d * .01, d, size, int(g.integers(999)), fl)
        for d, L, off in buds: d = np.array(d, float); d /= np.linalg.norm(d); a = C[int(119 - off)]; f = a + d * .12 + [0, 0, .10]; t = np.linspace(0, 1, 30)[:, None]; P = a * (1 - t) ** 2 + 2 * t * (1 - t) * (a + [0, 0, .10]) + t ** 2 * f; v = sweep(P, .011, 12); mesh('stalk', *v[:2], stem); q = aim(bud(L, 1), f - d * .01, d, 1, g.uniform(0, 6)); mesh('bud', *q[:2], budm, q[2])
        for i in range(leaves):
            k = int(8 + (100 - 8) * (i + g.random() * .6) / leaves); a = i * 2.4 + seed; L = g.uniform(.58, .92) * (1 - .40 * k / 119); d = np.array([np.cos(a), np.sin(a), 0]); t = np.linspace(0, 1, 40); dr = g.uniform(.25, .8); P = C[k] + d * (L * (t - .12 * t ** 3))[:, None] + np.array([0, 0, 1]) * (L * (g.uniform(.45, .95) * t - dr * t ** 2.2))[:, None]; W = .062 * np.interp(t, [0, .1, .35, .7, .92, 1], [.45, .75, 1, .72, .25, .01]); o = strand(P, W, np.array([0, 0, 1.0]) - d * .3, seed * 31 + i, 11, -.35, .05); o = mesh('leaf', *o[:2], green, o[2]); s = o.modifiers.new('s', 'SUBSURF'); s.levels = s.render_levels = 1
    plant((.02, .05, -.25), (.02, 0, 1.52), (.05, 0, 0), [((.15, -.95, .10), .74, 0, 1.0), ((-.95, -.45, .22), .68, 8, .85), ((.92, -.35, .30), .68, 5, .9), ((-.25, -.4, .95), .60, 0, .75)], [((.45, .1, 1), .44, 1), ((-.5, .3, .9), .36, 2)], 24, 1)
    plant((-.16, -.05, -.25), (-.50, -.12, 1.02), (-.06, 0, 0), [((-.42, -.88, .12), .68, 0, .95), ((.35, -.9, -.05), .62, 9, 1.0)], [((-.7, .1, .75), .42, 1), ((-.1, -.3, 1), .30, 0)], 18, 5)
    plant((.20, -.02, -.25), (.52, -.10, .92), (.07, 0, 0), [((.48, -.82, .15), .68, 0, .9), ((-.3, -.95, .0), .60, 12, 1.0)], [((.8, .1, .7), .40, 1), ((.25, -.1, 1), .33, 0)], 18, 9)

# ---- palms
def palm_frond(C, L, seed, up, pairs=95, half=.0085, dry=0.0):
    """A date palm frond along the path C: rib and split leaflets. Returns rib, leaves"""
    g = np.random.default_rng(seed); C = even(C, .004); n = len(C); T, _, _ = frame(C); up = np.array(up, float); S = np.cross(T, up); S /= np.linalg.norm(S, axis=1, keepdims=True); N = np.cross(S, T); t = np.linspace(0, 1, n); rib = sweep(C, .0125 * (1 - t) ** .75 + .0016, 14, .08, seed); out = []
    for i in range(pairs):
        for sd in (-1, 1):
            q = .12 + .875 * (max(0, i + g.uniform(-.22, .22) + .25 * (sd > 0)) / pairs) ** .93; q = min(max(q, .1), .998); k = int(q * (n - 1)); ang = np.interp(q, [.1, .4, .8, 1], [62, 50, 34, 8]) + g.normal(0, 4.5); ang = math.radians(ang); lift = math.radians(g.normal(26, 13)); l = L * np.interp(q, [.1, .2, .45, .75, 1], [.45, .85, 1, .72, .30]) * g.uniform(.88, 1.10); d = T[k] * np.cos(ang) + (S[k] * sd * np.cos(lift) + N[k] * np.sin(lift)) * np.sin(ang); u = np.linspace(0, 1, 22); sag = l * g.uniform(.05, .22) * (1.4 if g.random() < .1 else 1)
            P = C[k] + d * (l * u)[:, None] - np.array([0, 0, 1]) * (sag * u ** 2.1)[:, None] + T[k] * (l * g.normal(.02, .04) * u ** 2)[:, None]; W = half * np.interp(u, [0, .06, .25, .6, .88, 1], [.35, .7, 1, .85, .36, .02]) * g.uniform(.85, 1.2); face = N[k] * .8 + g.normal(0, .28, 3) + S[k] * -sd * .5; out.append(strand(P, W, face, int(g.integers(9999)) + seed * 100, 5, .55, .0))
    return rib, join(out)
@scene('palmanyata', ratio=16 / 9, high=1000, size=1, cam=(0, -4, .12), look=(0, 0, 0))
def _():
    g = np.random.default_rng(3); leaf = leafmat('palm', ((0, (.080, .125, .030)), (.3, (.022, .078, .018)), (.86, (.030, .090, .020)), (1, (.15, .11, .04))), 4, .34, .30, .38, .3, .5); rib = plain('bone', (.20, .23, .06), .45, noise_scale=12, color2=(.13, .11, .04), bump=.2)
    for sd, rows in ((-1, ((12, 1.02, .13, .00), (31, 1.02, .16, .07), (50, .96, .12, .03), (70, .98, .08, -.05), (88, .86, .05, .09), (-4, .84, .08, -.10))), (1, ((9, .98, .12, .04), (27, 1.05, .15, -.06), (45, .98, .14, .06), (64, .99, .09, 0), (83, .90, .05, -.08), (-6, .86, .07, .10)))):
        for i, (a, L, arch, y) in enumerate(rows):
            a = math.radians(a + g.normal(0, 2)); t = np.linspace(0, 1, 80)[:, None]; o = np.array([sd * (1.00 - .015 * i), y, -.60 + .012 * i]); d = np.array([-sd * math.cos(a), -.10 + g.normal(0, .06), math.sin(a)]); side = np.array([-sd * math.sin(a), 0, -math.cos(a)]); C = o + d * L * t + side * (arch * 4 * (t * .25 + t ** 2 * .35 - t * .25)) * L + np.array([0, -1, 0]) * .05 * np.sin(t * 3); up = np.array([.0, -1.0, .35]) + np.array([g.normal(0, .3), 0, g.normal(0, .2)]); r, l = palm_frond(C, .27, i + (10 if sd > 0 else 1), up); wrap('bone', r, rib); mesh('palm', *l[:2], leaf, l[2])

# ---- Ash Wednesday
def abu():
    """Fine ash; UV x holds how deep the finger went: the dark bowl shows through"""
    m, n, l = new_mat('ash'); b = n['Principled BSDF']; co = n.new('ShaderNodeTexCoord'); sp = n.new('ShaderNodeSeparateXYZ'); l.new(co.outputs['UV'], sp.inputs[0])
    def ns(sc, de=6, ro=.65): t = n.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value = sc; t.inputs['Detail'].default_value = de; t.inputs['Roughness'].default_value = ro; l.new(co.outputs['Object'], t.inputs['Vector']); return t.outputs[0]
    def mix(f, a, z, mode='MIX'):
        x = n.new('ShaderNodeMix'); x.data_type = 'RGBA'; x.blend_type = mode; l.new(f, x.inputs[0]) if not isinstance(f, float) else setattr(x.inputs[0], 'default_value', f)
        for i, v in ((6, a), (7, z)): x.inputs[i].default_value = (*v, 1) if isinstance(v, tuple) else x.inputs[i].default_value; None if isinstance(v, tuple) else l.new(v, x.inputs[i])
        return x.outputs[2]
    def rr(s, a, z): r = n.new('ShaderNodeMapRange'); r.inputs['From Min'].default_value = a; r.inputs['From Max'].default_value = z; l.new(s, r.inputs[0]); return r.outputs[0]
    ash = mix(rr(ns(5), .35, .65), (.150, .142, .136), (.075, .070, .068)); ash = mix(rr(ns(110, 3, .8), .55, .72), ash, (.026, .024, .024)); ash = mix(rr(ns(80, 3, .8), .60, .74), ash, (.34, .33, .32)); deep = mix(rr(ns(40), .4, .62), (.010, .008, .007), (.030, .026, .024)); add = n.new('ShaderNodeMath'); add.operation = 'ADD'; l.new(sp.outputs[0], add.inputs[0]); jit = n.new('ShaderNodeMath'); jit.operation = 'MULTIPLY_ADD'; l.new(ns(28, 6, .7), jit.inputs[0]); jit.inputs[1].default_value = .7; jit.inputs[2].default_value = -.35; l.new(jit.outputs[0], add.inputs[1]); l.new(mix(rr(add.outputs[0], .30, .62), ash, deep), b.inputs['Base Color']); b.inputs['Roughness'].default_value = 1; b.inputs['Specular IOR Level'].default_value = .1
    bm = n.new('ShaderNodeBump'); bm.inputs['Strength'].default_value = .7; bm.inputs['Distance'].default_value = .006; l.new(ns(120, 5, .8), bm.inputs['Height']); l.new(bm.outputs[0], b.inputs['Normal']); return m
@scene('abunyata', ratio=1.12, size=2.1, cam=(-.5, -3.6, 5.2), look=(0, 0, .05), gain=.36)
def _():
    g = np.random.default_rng(8); n, m = 170, 720; a = np.arange(m) / m * 2 * np.pi; prof = np.array([(.0, -.005), (.40, -.0), (.70, .05), (.90, .16), (.985, .27), (1.0, .305), (.985, .318), (.955, .300), (.87, .19), (.68, .085), (.4, .04), (0, .035)]); q = np.r_[0, np.cumsum(np.hypot(*np.diff(prof, axis=0).T))]; q /= q[-1]; s = np.linspace(0, 1, n); smooth = lambda v: np.convolve(np.pad(v, 4, 'edge'), np.ones(9) / 9, 'valid'); r, z = smooth(np.interp(s, q, prof[:, 0])), smooth(np.interp(s, q, prof[:, 1])); wob = 1 + .010 * (fbm(np.stack([np.cos(a) * 1.1, np.sin(a) * 1.1, a * 0 + 2], -1), 3) - .5) * 2; lip = (fbm(np.stack([np.cos(a) * 2, np.sin(a) * 2, a * 0 + 7], -1), 4) - .5) * .014
    P = np.stack([r[:, None] * wob * np.cos(a), r[:, None] * wob * np.sin(a), z[:, None] + lip * (np.clip(r, 0, 1) ** 6)[:, None]], -1); P = P * (1 + (.006 * np.sin(r * 95 + 3 * noise(np.stack([r * 4, r * 0, r * 0], -1))))[:, None, None] * [1, 1, .6]) + (np.stack([fbm(P * 9 + 5 * j, 4) for j in range(3)], -1) - .5) * .007; chip = np.exp(-((np.angle(np.exp(1j * (a - .75)))) / .07) ** 2) * .012; P[..., 2] -= chip * (np.clip(r - .9, 0, .1) * 10)[:, None]
    clay = pbr('clay_plaster', '2k', box=.7, sat=.25, bright=.16, tint=(1, .86, .74), rough=.55, bump=.35); shade(clay, stain=.8, stain_scale=3); mesh('bowl', P.reshape(-1, 3), grid_faces(n, m)[:, ::-1], clay)
    k = 1000; X, Y = np.meshgrid(np.linspace(-.9, .9, k), np.linspace(-.9, .9, k), indexing='ij'); R = np.hypot(X, Y); jx, jy = (.022 * (fbm(xy(X * 5, Y * 5, 1), 3) - .5) * 2, .022 * (fbm(xy(X * 5, Y * 5, 6), 3) - .5) * 2); groove = np.zeros_like(X); berm = np.zeros_like(X)
    def stroke(x0, y0, x1, y1, w): L = np.hypot(x1 - x0, y1 - y0); ux, uy = (x1 - x0) / L, (y1 - y0) / L; p = (X + jx - x0) * ux + (Y + jy - y0) * uy; c = -(X + jx - x0) * uy + (Y + jy - y0) * ux + .018 * np.sin(p * 4); ww = w * (1 + .16 * np.sin(p * 9 + 1) * .6 - .15 * p / L); e = np.hypot(np.clip(-p, 0, None) + np.clip(p - L, 0, None), c) / ww; return np.clip(1 - e ** 2.6, 0, 1), np.exp(-((e - 1.22) / .24) ** 2) * (1 + .9 * np.clip(p / L, 0, 1.2) ** 4)
    for a_ in ((.015, .60, -.01, -.60, .078), (-.41, .20, .42, .185, .072)): d, b_ = stroke(*a_); berm = np.maximum(berm * (1 - d), b_ * (1 - groove)); groove = np.maximum(groove, d)
    clump = np.clip(noise(xy(X * 34, Y * 34, 3)) - .72, 0, 1) * .035 + np.clip(noise(xy(X * 75, Y * 75, 9)) - .66, 0, 1) * .022; Z = .162 + .055 * (fbm(xy(X * 2.4, Y * 2.4, 4), 4) - .5) + .016 * (fbm(xy(X * 10, Y * 10, 2), 5) - .5) + clump * (1 - groove) + .034 * berm * (.7 + .6 * noise(xy(X * 16, Y * 16, 5))) - .078 * groove + .05 * np.clip(R - .55, 0, 1) ** 1.5; hid = np.interp(R, r[n // 2:][::-1], z[n // 2:][::-1]); F = grid_faces(k, k, False); keep = ((Z - hid).reshape(-1)[F] > -.03).any(1) & (R.reshape(-1)[F] < .89).all(1); ash = abu(); mesh('ash', np.stack([X, Y, Z], -1).reshape(-1, 3), F[keep], ash, np.stack([groove, R], -1).reshape(-1, 2)); hi = lambda x, y: float(Z[int((x + .9) / 1.8 * (k - 1)), int((y + .9) / 1.8 * (k - 1))])
    # burnt pieces of the palm leaves
    char = leafmat('charcoal', ((0, (.020, .015, .012)), (.6, (.030, .022, .018)), (.9, (.10, .085, .075)), (1, (.30, .28, .26))), 5, .75, 0, .5, .0, 1.0); parts = []
    for i in range(34):
        big = i < 11; ang = g.uniform(0, 7); rr_ = g.uniform(.50, .76) if big else g.uniform(.25, .8); x, y = rr_ * np.cos(ang), rr_ * np.sin(ang)
        if not big and (abs(x) < .16 or abs(y - .19) < .16): continue
        L = g.uniform(.20, .42) if big else g.uniform(.04, .12); b = ang + np.pi / 2 + g.normal(0, .5); u = np.linspace(-.5, .5, 40); C = np.stack([x + np.cos(b) * u * L + np.cos(b + 1.57) * L * .25 * g.normal(0, .5) * (u * 2) ** 2, y + np.sin(b) * u * L + np.sin(b + 1.57) * L * .25 * g.normal(0, .5) * (u * 2) ** 2, u * 0], -1); C[:, 2] = [hi(np.clip(p[0], -.8, .8), np.clip(p[1], -.8, .8)) for p in C]; C[:, 2] = np.convolve(np.pad(C[:, 2], 6, 'edge'), np.ones(13) / 13, 'valid') + .014 + .10 * L * (u * 2) ** 2 * g.random(); W = (.016 if big else .010) * np.interp(u, [-.5, -.42, 0, .4, .5], [.5, .9, 1, .6, .05]) * (1 + .5 * (noise(np.stack([u * 40, u * 0 + i, u * 0], -1)) - .5)); parts.append(strand(C, W, g.normal(0, .3, 3) + [0, 0, 1], i, 7, .5, .1))
    q = join(parts); o = mesh('charcoal', *q[:2], char, q[2]); o.modifiers.new('t', 'SOLIDIFY').thickness = .003

def bush(seed, at, high, stems=7, spread=.55, r0=.017):
    """A bare thorny bush: stems from one foot, each forks again and again"""
    g = np.random.default_rng(seed); out = []
    def grow(p, d, L, r, k):
        n = max(10, int(L / .009)); t = np.linspace(0, 1, n); q = g.uniform(0, 900); w = np.stack([fbm(np.stack([t * L * 9, t * 0 + q + e, t * 0], -1), 3) - .5 for e in (0, 31, 67)], -1); w = w - w[0]; kink = np.cumsum(np.where(g.random(n) < .035, 1, 0)[:, None] * g.normal(0, .5, (n, 3)), 0) * .10; D = d + w * 1.5 + kink + np.array([0, 0, .25 if k < 2 else .05]) * t[:, None]; D /= np.linalg.norm(D, axis=1, keepdims=True); P = p + np.cumsum(D, 0) * L / n; rad = r * (1 - .62 * t) * (1 if L > .05 else (1 - .5 * t)); cut = np.nonzero(np.abs(P[:, 0]) > .862)[0]
        if len(cut):
            n = int(cut[0])
            if n < 8: return
            P, D, rad = P[:n], D[:n], rad[:n] * (1 - .85 * np.linspace(0, 1, n) ** 2)
        out.append(sweep(P, np.maximum(rad, .0007), 14 if k < 2 else 8 if k < 4 else 5, .28 if k < 3 else 0, len(out)))
        if k >= 5 or r < .0011: return
        for _ in range(int(g.integers(3, 6)) if k else int(g.integers(4, 7))):
            i = int(n * g.uniform(.25 if k else .3, .97)); a = math.radians(g.uniform(24, 62)); x = np.cross(D[i], g.normal(0, 1, 3)); x /= np.linalg.norm(x); grow(P[i], D[i] * math.cos(a) + x * math.sin(a), L * g.uniform(.38, .68), max(rad[i] * g.uniform(.45, .72), .0009), k + 1)
    for i in range(stems): a = 2 * np.pi * i / stems + g.normal(0, .3); d = np.array([np.cos(a) * spread, np.sin(a) * spread * .7, 1]) * [g.uniform(.4, 1.3), 1, 1]; d /= np.linalg.norm(d); grow(np.array(at) + [np.cos(a) * .02, np.sin(a) * .02, -.02], d, high * g.uniform(.42, .72), r0 * g.uniform(.6, 1.1), 0)
    return join(out)
@scene('rantingkering', ratio=16 / 9, high=900, size=1, cam=(0, -3, .16), look=(0, 0, .42), back=1.3)
def _():
    f = lambda X, Y: .035 * (fbm(xy(X * 2.2, Y * 2.2, 2), 4) - .5) * np.clip((.93 - np.abs(X)) * 8, .1, 1) - .012; _, m = earth((-1.6, 1.6), (-1.25, .75), 1500, 940, f, 'mud_cracked_dry_riverbed_002', .85, .038, sat=.8, bright=.30, tint=(1, .80, .64)); shade(m, 'mud_cracked_dry_riverbed_002', lo=.32, hi=.66, deep=(.06, .04, .03), stain=.6, stain_scale=3)
    b = pbr('bark_willow', '2k', sat=.8, bright=1.0, tint=(1, .80, .62), bump=1.5); shade(b, stain=.5, stain_scale=20)
    for sd, x, y, h, st, sp in ((3, -.61, .05, .90, 8, .50), (8, .63, .02, .84, 8, .55), (15, -.42, -.30, .30, 5, .8), (21, .45, .28, .36, 5, .7), (27, .30, -.42, .16, 4, .9)): p = bush(sd, (x, y, float(f(np.array([x]), np.array([y]))[0])), h, st, sp, .0165 * h ** .7); wrap('bush', p, b)
    g = np.random.default_rng(2); gr = pieces('grass_medium_02', (.9, .72, .5), .7); st = pieces('namaqualand_boulders_01', (.42, .34, .28), .6)
    for i in range(90):
        x = g.choice([-.62, .62, -.42, .45]) + g.normal(0, .10); y = g.normal(-.05, .2); z = float(f(np.array([x]), np.array([y]))[0]) - .004
        if abs(x) < .84: put(gr[g.integers(len(gr))] if i % 3 else st[g.integers(len(st))], (x, y, z), g.uniform(.03, .10) if i % 3 else .012 + .05 * g.random() ** 3, (0, 0, g.uniform(0, 360)))
