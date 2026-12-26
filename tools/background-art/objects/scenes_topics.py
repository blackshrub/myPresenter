"""General themes, Ascension, Trinity, ordinary Sundays"""
from kit import *
from scenes_good_friday import rope

# ---- helpers
CACHE = OUT + '/topics'; os.makedirs(CACHE, exist_ok=True)
def paint(o, tone):
    """A tone per vertex (n,3) or (n,), which toned() multiplies into the colour"""
    t = np.asarray(tone, np.float32); t = np.repeat(t[:, None], 3, 1) if t.ndim == 1 else t; a = o.data.attributes.new('tone', 'FLOAT_COLOR', 'POINT'); a.data.foreach_set('color', np.c_[t, np.ones(len(t), np.float32)].ravel().astype(np.float32)); return o
def toned(m):
    """Multiply the base colour of a material with the painted tone"""
    n, l = m.node_tree.nodes, m.node_tree.links; b = n['Principled BSDF']; at = n.new('ShaderNodeAttribute'); at.attribute_name = 'tone'; mx = n.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1
    s = b.inputs['Base Color']
    if s.is_linked: l.new(s.links[0].from_socket, mx.inputs[6])
    else: mx.inputs[6].default_value = s.default_value
    l.new(at.outputs['Color'], mx.inputs[7]); l.new(mx.outputs[2], s); return m
def thin(m, share=.4, gain=1.0, tint=(1, 1, 1)):
    """Let light shine through, for leaves, sails and petals"""
    n, l = m.node_tree.nodes, m.node_tree.links; b = n['Principled BSDF']; t = n.new('ShaderNodeBsdfTranslucent'); s = b.inputs['Base Color']; g = n.new('ShaderNodeMix'); g.data_type = 'RGBA'; g.blend_type = 'MULTIPLY'; g.inputs[0].default_value = 1; g.clamp_result = False; g.inputs[7].default_value = (*[gain * c for c in tint], 1)
    if s.is_linked: l.new(s.links[0].from_socket, g.inputs[6])
    else: g.inputs[6].default_value = s.default_value
    l.new(g.outputs[2], t.inputs[0]); mx = n.new('ShaderNodeMixShader'); mx.inputs[0].default_value = share; l.new(b.outputs[0], mx.inputs[1]); l.new(t.outputs[0], mx.inputs[2]); l.new(mx.outputs[0], n['Material Output'].inputs[0])
    if b.inputs['Normal'].is_linked: l.new(b.inputs['Normal'].links[0].from_socket, t.inputs['Normal'])
    return m
def unit(v): return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-9)
def copy_of(o, at, turn=(0, 0, 0), scale=1.0):
    """The same mesh again somewhere else. turn in degrees."""
    c = o.copy(); c.location = at; c.rotation_mode = 'XYZ'; c.rotation_euler = deg(*turn); c.scale = (scale,) * 3 if np.isscalar(scale) else scale; bpy.context.collection.objects.link(c); return c
def plank(P, A, B, w, d, seed=0, tile=.3, m=36, rough=.0016, e=.16, wave=1.0, height='rough_wood'):
    """A sawn piece of wood along P (n,3): width w along A, thickness d along B, worn edges. w and d may change along it."""
    P = np.asarray(P, float); n = len(P); T = unit(np.gradient(P, axis=0)); A = np.broadcast_to(np.asarray(A, float), P.shape); A = unit(A - T * (A * T).sum(-1, keepdims=True)); B = np.broadcast_to(np.asarray(B, float), P.shape); B = unit(B - T * (B * T).sum(-1, keepdims=True) - A * (A * B).sum(-1, keepdims=True)); w = np.broadcast_to(w, n); d = np.broadcast_to(d, n)
    a = np.linspace(0, 2 * np.pi, 721)[:-1] + np.pi / 2; X = np.sign(np.cos(a)) * np.abs(np.cos(a)) ** e; Y = np.sign(np.sin(a)) * np.abs(np.sin(a)) ** e; k = d.mean() / w.mean(); per = np.r_[0, np.cumsum(np.hypot(np.diff(np.r_[X, X[0]]), np.diff(np.r_[Y, Y[0]]) * k))]; q = np.linspace(0, per[-1], m, endpoint=False); X, Y = np.interp(q, per, np.r_[X, X[0]]), np.interp(q, per, np.r_[Y, Y[0]])
    nx = np.roll(Y, -1) * k - np.roll(Y, 1) * k; ny = -(np.roll(X, -1) - np.roll(X, 1)); s = np.sign((nx * X + ny * Y).sum()); ln = np.hypot(nx, ny) + 1e-9; nx, ny = s * nx / ln, s * ny / ln
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]; u = np.repeat((q * w.mean() / 2 / tile)[None], n, 0) + seed * .377 % 1; v = np.repeat((L / tile / 2.2)[:, None], m, 1) + seed * .619 % 1
    N = A[:, None] * nx[None, :, None] + B[:, None] * ny[None, :, None]; V = P[:, None] + A[:, None] * (X[None] * w[:, None] / 2)[..., None] + B[:, None] * (Y[None] * d[:, None] / 2)[..., None]
    S = seed * 7.3; bump = (sample(height_map(height, '2k'), u, v) - .5) * 4 * rough + (fbm(V * 9 + S, 3) - .5) * rough * 3 * wave; V = V + N * bump[..., None]
    end = lambda i, ks: [V[i].mean(0) + (V[i] - V[i].mean(0)) * k for k in ks]
    V = np.concatenate([np.stack(end(0, (.02, .5, .9))), V, np.stack(end(-1, (.9, .5, .02)))]); u = np.concatenate([u[:1]] * 3 + [u] + [u[-1:]] * 3); v = np.concatenate([v[:1] - .02 * i for i in (3, 2, 1)] + [v] + [v[-1:] + .02 * i for i in (1, 2, 3)])
    return V.reshape(-1, 3), grid_faces(len(V), m), np.stack([u, v], -1).reshape(-1, 2)
def along(*pts, n=60):
    """A smooth line through points"""
    p = np.asarray(pts, float)
    if len(p) == 2: return p[0] + (p[1] - p[0]) * np.linspace(0, 1, n)[:, None]
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]; h = np.diff(s); k = len(p); A = np.eye(k); r = np.zeros_like(p)
    for i in range(1, k - 1): A[i, i - 1:i + 2] = h[i - 1], 2 * (h[i - 1] + h[i]), h[i]; r[i] = 6 * ((p[i + 1] - p[i]) / h[i] - (p[i] - p[i - 1]) / h[i - 1])
    M = np.linalg.solve(A, r); x = np.linspace(0, s[-1], n); i = np.clip(np.searchsorted(s, x) - 1, 0, k - 2); a = ((s[i + 1] - x) / h[i])[:, None]; b = 1 - a; return a * p[i] + b * p[i + 1] + ((a ** 3 - a) * M[i] + (b ** 3 - b) * M[i + 1]) * (h[i] ** 2)[:, None] / 6
def blur(a, k):
    w = np.exp(-.5 * (np.arange(-3 * k, 3 * k + 1) / k) ** 2); w /= w.sum(); q = np.pad(a, ((3 * k, 3 * k), (0, 0)), 'edge'); return np.stack([np.convolve(q[:, i], w, 'valid') for i in range(a.shape[1])], -1)
def bake(parts, name, mat, tones=None):
    p = join(parts); o = mesh(name, p[0], p[1], mat, p[2])
    if tones is not None: paint(o, np.concatenate([np.broadcast_to(np.asarray(t, float), (len(q[0]),) + np.shape(t)[-1:]) if np.ndim(t) == 1 and len(t) == 3 else np.repeat(np.broadcast_to(np.asarray(t, float), len(q[0]))[:, None], 3, 1) for q, t in zip(parts, tones)]))
    return o
def asset(name, res='2k'):
    """A scanned model as loose objects: base at z 0, longest side 1. Kept as a .blend because the import is slow."""
    p = f'{CACHE}/{name}_{res}.blend'
    if not os.path.exists(p):
        e = model(name, res); bpy.context.view_layer.update(); objs = [o for o in e.children_recursive if o.type == 'MESH']; low = min((o.matrix_world @ Vector(c)).z for o in objs for c in o.bound_box); out = []
        for o in objs: m = o.matrix_world.copy(); d = o.data.copy(); d.transform(Matrix.Translation((0, 0, -low)) @ m); out.append(bpy.data.objects.new(o.name + '_t', d))
        bpy.data.libraries.write(p, set(out), path_remap='ABSOLUTE'); [bpy.data.objects.remove(o) for o in list(e.children_recursive) + [e] + out]
    with bpy.data.libraries.load(p) as (a, b): b.objects = [o for o in a.objects if o.endswith('_t') or '_t.' in o]
    return b.objects
def stamp(objs, at, scale=1.0, turn=(0, 0, 0)): return [copy_of(o, at, turn, scale) for o in objs]
def retint(objs, word, sat=1.0, bright=1.0, tint=(1, 1, 1), hue=.5):
    """Another colour for the materials of a scanned model whose name holds word"""
    for m in {s.material for o in objs for s in o.material_slots if s.material and word in s.material.name}:
        n, l = m.node_tree.nodes, m.node_tree.links
        for b in [x for x in n if x.type == 'BSDF_PRINCIPLED']:
            s = b.inputs['Base Color']
            if not s.is_linked: continue
            h = n.new('ShaderNodeHueSaturation'); h.inputs['Hue'].default_value = hue; h.inputs['Saturation'].default_value = sat; h.inputs['Value'].default_value = bright; g = n.new('ShaderNodeMix'); g.data_type = 'RGBA'; g.blend_type = 'MULTIPLY'; g.inputs[0].default_value = 1; g.inputs[7].default_value = (*tint, 1); src = s.links[0].from_socket; l.new(src, h.inputs['Color']); l.new(h.outputs[0], g.inputs[6]); l.new(g.outputs[2], s)
def terrain(f, x, y, nx, ny, mat, tile=1.0, tone=None):
    X, Y = np.meshgrid(np.linspace(*x, nx), np.linspace(*y, ny)); Z = f(X, Y); i, j = np.meshgrid(np.arange(ny - 1), np.arange(nx - 1), indexing='ij'); a = i * nx + j; V = np.stack([X, Y, Z], -1).reshape(-1, 3); o = mesh('earth', V, np.stack([a, a + 1, a + nx + 1, a + nx], -1).reshape(-1, 4), mat, V[:, :2] * tile)
    if tone is not None: paint(o, tone(X, Y, Z).reshape(len(V), -1).repeat(3, 1) if tone(X, Y, Z).ndim == 2 else tone(X, Y, Z).reshape(-1, 3))
    return o
def tuft(n, span, high, wide, seed, base=(.05, .08, .02), tip=(.22, .28, .08), dry=(.42, .34, .16), dryness=.2, mat=None, lean=.5):
    """A patch of grass blades around the origin"""
    g = np.random.default_rng(seed); L = 6; t = np.linspace(0, 1, L); az = g.uniform(0, 2 * np.pi, n); h = high * g.uniform(.45, 1.15, n); b = np.stack([*g.uniform(-span / 2, span / 2, (2, n)), np.zeros(n)], -1); d = np.stack([np.cos(az), np.sin(az), az * 0], -1); s = np.stack([-np.sin(az), np.cos(az), az * 0], -1); k = lean * g.uniform(.2, 1.5, n)
    P = b[:, None] + d[:, None] * (h[:, None] * k[:, None] * t ** 2)[..., None] + np.array([0, 0, 1]) * (h[:, None] * (t - .38 * k[:, None] * t ** 3))[..., None]; w = wide * g.uniform(.6, 1.3, n)[:, None] * (1 - t ** 1.6 * .96) / 2
    V = np.stack([P - s[:, None] * w[..., None], P + s[:, None] * w[..., None]], 2).reshape(-1, 3); q = np.arange(L - 1) * 2; f = np.stack([q, q + 1, q + 3, q + 2], -1); F = (f[None] + np.arange(n)[:, None, None] * L * 2).reshape(-1, 4)
    dr = (g.uniform(0, 1, n) < dryness)[:, None, None]; c = np.array(base) + (np.where(dr, np.array(dry), np.array(tip)) - base) * (t ** .8)[None, :, None]; c = c * g.uniform(.6, 1.3, n)[:, None, None]; o = mesh('grass', V, F, mat); paint(o, np.repeat(c, 2, 1).reshape(-1, 3)); bpy.context.collection.objects.unlink(o); return o
def grass_mat(share=.35): return thin(toned(plain('grass', (1, 1, 1), .55)), share, 1.1)
def scatter(kinds, pts, f, seed, scale=(.7, 1.3), sink=.01, tilt=6):
    g = np.random.default_rng(seed); z = f(pts[:, 0], pts[:, 1])
    for (x, y), h in zip(pts, z): copy_of(kinds[g.integers(len(kinds))], (x, y, h - sink), (g.uniform(-tilt, tilt), g.uniform(-tilt, tilt), g.uniform(0, 360)), g.uniform(*scale))
def cloth(name, V, F, pins, force=(0, 0, -9.8), frames=60, bigger=0.0, solid=(), stiff=15, bend=.5, mass=.3, thick=.006, again=False, self_hit=False, damp=5, smooth=1):
    """Real cloth simulation, kept in out/topics. pins: weight per vertex. solid: objects it falls on. bigger: how much larger the cloth is than its frame."""
    import hashlib
    h = hashlib.md5(repr((np.asarray(V).round(5).tobytes(), np.asarray(pins).tobytes(), force, frames, bigger, stiff, bend, mass, thick, self_hit, damp, [(o.name, len(o.data.vertices), tuple(np.round(o.matrix_world.translation, 4))) for o in solid])).encode()).hexdigest()[:10]; p = f'{CACHE}/{name}_{h}.npy'
    if os.path.exists(p) and not again: return np.load(p)
    t0 = time.time(); o = mesh(name + '_sim', V, F); g = o.vertex_groups.new(name='pin')
    for i in np.nonzero(np.asarray(pins) > 0)[0]: g.add([int(i)], float(pins[i]), 'REPLACE')
    sc = bpy.context.scene; old = tuple(sc.gravity); sc.gravity = force
    for s in solid: s.modifiers.new('hit', 'COLLISION'); s.collision.thickness_outer = thick; s.collision.cloth_friction = 15; s.collision.damping = .5
    md = o.modifiers.new('cloth', 'CLOTH'); c = md.settings; c.quality = 7; c.mass = mass; c.tension_stiffness = c.compression_stiffness = stiff; c.shear_stiffness = stiff * .5; c.bending_stiffness = bend; c.tension_damping = c.compression_damping = damp; c.air_damping = 1.5; c.shrink_min = -bigger
    if len(np.nonzero(pins)[0]): c.vertex_group_mass = 'pin'
    k = md.collision_settings; k.use_collision = bool(solid); k.distance_min = thick; k.use_self_collision = self_hit; k.self_distance_min = thick; k.collision_quality = 3
    md.point_cache.frame_start = 1; md.point_cache.frame_end = frames
    for f in range(1, frames + 1): sc.frame_set(f)
    dg = bpy.context.evaluated_depsgraph_get(); e = o.evaluated_get(dg); me = e.to_mesh(); r = np.empty(len(me.vertices) * 3, np.float32); me.vertices.foreach_get('co', r); e.to_mesh_clear()
    bpy.data.objects.remove(o); sc.gravity = old; sc.frame_set(1)
    for s in solid: s.modifiers.remove(s.modifiers['hit'])
    r = r.reshape(-1, 3); np.save(p, r); print(f'cloth {name} {time.time() - t0:.1f}s', flush=True); return r
def sheet(w, h, nx, ny):
    """Flat grid: x from -w/2 to w/2, z from 0 down to -h. Returns verts, faces, uv, and the grid (row, column) of each vertex."""
    x, z = np.meshgrid(np.linspace(-w / 2, w / 2, nx), np.linspace(0, -h, ny)); V = np.stack([x, x * 0, z], -1).reshape(-1, 3); i, j = np.meshgrid(np.arange(ny - 1), np.arange(nx - 1), indexing='ij'); a = i * nx + j
    F = np.stack([a, a + nx, a + nx + 1, a + 1], -1).reshape(-1, 4); return V, F, np.stack([x, z], -1).reshape(-1, 2)
def threads(name, V, F, r, mat):
    """Every edge of a mesh as a thread: a net"""
    o = mesh(name, V, F); me = o.data; bm = bpy.data.curves.new(name, 'CURVE'); bm.dimensions = '3D'; E = np.empty(len(me.edges) * 2, np.int32); me.edges.foreach_get('vertices', E); E = E.reshape(-1, 2); parts = []
    P = np.asarray(V)[E]; T = unit(P[:, 1] - P[:, 0]); N = unit(np.cross(T, [.31, .17, .93])); B = np.cross(T, N); a = np.arange(5) / 5 * 2 * np.pi; ring = N[:, None] * np.cos(a)[None, :, None] + B[:, None] * np.sin(a)[None, :, None]
    W = np.concatenate([P[:, :1] + ring * r, P[:, 1:] + ring * r], 1).reshape(-1, 3); k = np.arange(5); f = np.stack([k, (k + 1) % 5, (k + 1) % 5 + 5, k + 5], -1); G = (f[None] + np.arange(len(E))[:, None, None] * 10).reshape(-1, 4)
    bpy.data.objects.remove(o); return mesh(name, W, G, mat)

# ---- boats
def hull(u, v, L=1.0, beam_=.30, low=.0, high=.34, bow=.24, stern=.17, rake=.2, keel=.20):
    """A point of the hull: u -1 stern to 1 bow, v 0 keel to 1 rail (y > 0 side)"""
    u, v = np.broadcast_arrays(np.asarray(u, float), np.asarray(v, float)); f = np.where(u > 0, bow, stern); k = low + keel * np.abs(u) ** 5.5; s = high + f * np.abs(u) ** 2.4
    b = beam_ * np.clip(1 - np.abs(u) ** 2.7, 0, 1) ** .72; full = .62 + .5 * np.abs(u) ** 3
    return np.stack([L * u * (1 - rake + rake * np.clip(v, 0, 1.3) ** .6), b * np.clip(1 - (1 - np.clip(v, 0, 1)) ** 2.3, 0, 1) ** full * (1 + .0 * v), k + (s - k) * v ** 1.22], -1)
def hull_normal(u, v, **k):
    h = 1e-3; a = hull(u + h, v, **k) - hull(u - h, v, **k); b = hull(u, np.minimum(v + h, 1), **k) - hull(u, np.maximum(v - h, 0), **k); n = unit(np.cross(a, b)); n[..., 1] = np.abs(n[..., 1]); return n
def strakes(count=8, thick=.013, seed=1, joints=2, step=.9, n=230, **k):
    """The planks of both sides, each with its own tone"""
    g = np.random.default_rng(seed); parts, tones = [], []
    for side in (1, -1):
        for i in range(count):
            lo, hi = i / count, (i + 1) / count; cuts = np.sort(np.r_[-.992, g.uniform(-.75, .75, joints), .992]); cuts = cuts[np.r_[True, np.diff(cuts) > .25]]; cuts[-1] = .992
            for a, b in zip(cuts, cuts[1:]):
                if b - a < .12: continue
                u = np.linspace(a + .0015, b - .0015, max(24, int(n * (b - a) / 2 * 1.6))); vm = (lo + hi) / 2 + .003 * np.sin(u * 5 + i); P = hull(u, vm, **k); N = hull_normal(u, np.full_like(u, vm.mean()), **k); up = hull(u, np.full_like(u, hi), **k) - hull(u, np.full_like(u, lo), **k); w = np.linalg.norm(up, axis=-1) * .985
                P = P + N * g.uniform(-.001, .0016); m = np.array([1, side, 1]); p = plank(P * m, up * m, N * m, w, thick, g.integers(1, 999), tile=.26, m=30, rough=.0011); parts.append(p); t = g.uniform(.62, 1.12); q = p[0]
                parts[-1] = p; tones.append(np.full(len(q), t) * (.72 + .5 * fbm(q * [5, 5, 9] + side * 3, 4)) * (.45 + .6 * np.clip((q[:, 2] - .02) / .2, 0, 1)))
    return parts, np.concatenate(tones)
def ribs(at, w=.02, d=.018, **k):
    parts = []
    for i, u in enumerate(at):
        v = np.linspace(.02, .985, 30); P = hull(np.full(30, u), v, **k); N = hull_normal(np.full(30, u), v, **k); Q = P - N * .019; Q = np.concatenate([(Q * [1, -1, 1])[::-1], Q]); M = np.concatenate([(N * [1, -1, 1])[::-1], N]); parts.append(plank(Q, (1, 0, 0), M, w, d, i + 40, m=20, rough=.001))
    return parts
def sail(W, H, name, at, turn, mat, line, bigger=.12, push=(0, -7, -4), ties=11, foot=.0, frames=70):
    """A square sail on a yard, laced along its head, held at the lower corners, filled by wind"""
    nx, ny = 150, int(150 * H / W); V, F, uv = sheet(W, H, nx, ny); V[:, 0] *= 1 - foot * (V[:, 2] / H); pin = np.zeros(len(V)); top = np.arange(nx)
    for i in np.linspace(0, nx - 1, ties).round().astype(int): pin[i] = 1
    pin[-1] = pin[-nx] = 1; S = cloth(name, V, F, pin, force=push, frames=frames, bigger=bigger, bend=.8, stiff=25)
    o = mesh(name, S, F, mat, uv); G = S.reshape(ny, nx, 3); x = np.linspace(0, 1, nx); z = np.linspace(0, 1, ny)
    seams = np.minimum.reduce([np.abs(x * 6 - i) for i in range(7)]) / 6 * W; t = 1 - .22 * np.exp(-(seams / .004) ** 2); t = np.repeat(t[None], ny, 0); q = np.stack(np.meshgrid(x * 4, z * 4), -1); q = np.concatenate([q, q[..., :1] * 0], -1); t = t * (.45 + .95 * fbm(q * 1.7, 5)); t *= 1 - .3 * np.clip((z - .86) / .14, 0, 1)[:, None] * fbm(q * 5, 3)
    panel = (x * 6).astype(int); t = t * np.array([1, .95, 1.03, .97, 1.02, .94, 1, 1])[panel][None]
    for a, b, c, d in ((.27, .355, .52, .64), (.68, .80, .24, .33)): r = ((x > a) & (x < b))[None] * ((z > c) & (z < d))[:, None]; t = np.where(r, t * .86, t)
    paint(o, t.reshape(-1)); extra = [mesh('edge', *sweep(np.concatenate([G[0], G[1:, -1], G[-1, ::-1][1:], G[::-1, 0][1:]]), .0042, 8)[:2], line)]
    row = int(ny * .30) # reef points
    for j in range(8, nx, 11):
        c = G[row, j]; nn = unit(np.cross(G[row, min(j + 1, nx - 1)] - G[row, j - 1], G[row + 1, j] - G[row - 1, j])); nn = nn if nn[1] < 0 else -nn; e = .5 + .5 * math.sin(j * 3.1); extra.append(mesh('rope', *sweep(along(c + nn * .001, c + nn * .010 + [.002, 0, -.016], c + nn * .008 + [.008 * e, 0, -.075 - .03 * e], n=14), .0028, 6)[:2], line))
    from mathutils import Euler
    R = np.array(Euler(deg(*turn)).to_matrix()); M = Matrix.Translation(at) @ Euler(deg(*turn)).to_matrix().to_4x4()
    for x in [o] + extra: x.matrix_world = M
    return G @ R.T + np.array(at)
@scene('perahunyata', ratio=1.18, size=2.08, cam=(-.4, -7, 1.25), look=(-.02, 0, .785))
def _():
    from mathutils import Euler
    yaw = 24; R = np.array(Euler(deg(0, 0, yaw)).to_matrix()); wood = toned(pbr('rough_wood', '2k', sat=1.35, bright=.62, tint=(1, .74, .52), bump=1.3)); line = plain('rope', (.30, .21, .12), .95, noise_scale=90, color2=(.11, .07, .04), bump=.4)
    turn_ = lambda p: (p[0] @ R.T, p[1], p[2]); T = lambda q: np.asarray(q, float) @ R.T
    p, t = strakes(8, seed=4); extra = []
    # keel with both posts, rails, rubbing strake
    u = np.linspace(-1, 1, 160); c = hull(u, u * 0); st = hull(np.ones(40), np.linspace(0, 1.13, 40)); sn = hull(-np.ones(40), np.linspace(0, 1.16, 40)); back = np.concatenate([sn[::-1], c[2:-2], st]); back[:, 1] = 0; s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(back, axis=0), axis=1))]; back = np.stack([np.interp(np.linspace(0, s[-1], 300), s, back[:, i]) for i in range(3)], -1)
    back = blur(back, 5); extra.append(plank(back, (0, 1, 0), unit(np.cross(np.gradient(back, axis=0), [0, 1, 0])), .030, .052, 5, m=30, rough=.0014))
    for side in (1, -1):
        m = np.array([1, side, 1]); uu = np.linspace(-.985, .985, 200); P = hull(uu, np.ones(200)); N = hull_normal(uu, np.ones(200)); extra.append(plank((P + N * .002) * m + [0, 0, .006], N * m, (0, 0, 1), .046, .022, 11 + side, rough=.0014)); P = hull(uu, np.full(200, .80)); N = hull_normal(uu, np.full(200, .8)); extra.append(plank((P + N * .012) * m, N * m, hull_normal(uu, np.full(200, .8))[:, [2, 0, 1]], .018, .022, 14 + side, m=20, rough=.001))
    extra += ribs(np.linspace(-.66, .66, 11))
    for x in (-.55, -.1, .42): b = hull(np.array([x]), np.array([.78]))[0]; extra.append(plank(along((b[0], -b[1], b[2]), (b[0], b[1], b[2])), (1, 0, 0), (0, 0, 1), .085, .02, int(x * 50 + 60)))
    for i in range(5): y = (i - 2) * .06; extra.append(plank(along((-.7, y, .085), (.66, y, .085), n=120), (0, 1, 0), (0, 0, 1), .056, .012, 70 + i))
    # mast, yard, oars
    mx = .10; mast = along((mx, 0, .03), (mx + .012, .004, .85), (mx - .004, 0, 1.66), n=200); extra.append(sweep(mast, np.linspace(.027, .015, 200) * (1 + .06 * np.sin(np.linspace(0, 40, 200))), 28, .07, 3)); brace = 38
    q, tones = join(p + extra), np.r_[t, np.concatenate([np.full(len(e[0]), .85) * (.7 + .5 * fbm(e[0] * 8, 3)) for e in extra])]; o = mesh('boat', *turn_(q)[:2], wood, q[2]); paint(o, tones)
    canvas = thin(toned(pbr('rough_linen', '2k', tint=(1, .74, .47), sat=.35, bright=.50, bump=.9)), .34)
    top = np.array([mx - .004, -.045, 1.52]); a = math.radians(brace); d = np.array([math.cos(a), -math.sin(a), 0]); W = 1.18; yard = along(top - d * W * .56 + [0, 0, -.02], top, top + d * W * .56 + [0, 0, .0], n=150)
    y = sweep(yard, .017 * (1 - .45 * np.abs(np.linspace(-1, 1, 150)) ** 2), 24, .07, 9); y = (y[0], y[1], y[2]); paint(mesh('trestle', *turn_(y)[:2], wood, y[2]), np.full(len(y[0]), .8))
    G = sail(W * 1.04, .90, 'sail', T(top + np.array([0, 0, -.03]) + np.array([math.sin(a), math.cos(a), 0]) * -.012), (0, 0, yaw - brace), canvas, line, bigger=.20, push=(-1.2, -8, -4.5), frames=90)
    for i in np.linspace(0, G.shape[1] - 1, 11).round().astype(int): # lacing around the yard
        c = G[0, i]; th = np.linspace(0, 2 * np.pi, 24); dd = T(d); nn = np.cross(dd, [0, 0, 1.0]); extra_ = c + [0, 0, .028] + nn * np.cos(th)[:, None] * .021 + np.array([0, 0, 1]) * np.sin(th)[:, None] * .026 + dd * (th * .0016)[:, None]; mesh('tie', *sweep(extra_, .0035, 6)[:2], line)
    tip = T((mx - .004, 0, 1.62)); r = lambda *pts, w=.0045: rope(along(*pts, n=260), w, line)
    sag = lambda a, b, k: ((np.asarray(a) + b) / 2 + [0, 0, -k])
    for e, k in ((T((-.955, 0, .52)), .03),): r(tip, sag(tip, e, k), e)
    for side in (1, -1):
        for x in (-.08, .24): e = T(hull(np.array([x]), np.array([1.0]))[0] * [1, side, 1]); r(tip - [0, 0, .06], sag(tip, e, .008), e, w=.0036)
    # net over the rail, floats, steering oar
    for lay in range(2):
        nu, ns = 74, 40; U, Sg = np.meshgrid(np.linspace(-.70, -.22 + .05 * lay, nu), np.linspace(0, 1, ns)); f3 = np.stack([U * 9, Sg * 3, U * 0 + lay * 5], -1); U2 = U + .05 * (fbm(f3, 3) - .5) * (1 + Sg) + .012 * np.sin(U * 60 + lay * 2) * Sg; vv = 1 - .50 * np.clip((Sg - .42) / .58, 0, 1) * (.75 + .5 * noise(f3 * [1, 0, 1] + 8)); O_ = hull(U2, vv); Nn = hull_normal(U2, np.minimum(vv, .99)); ins = np.clip((.36 - Sg) / .36, 0, 1); out = np.clip((Sg - .30) / .14, 0, 1); lift = .034 * np.exp(-((Sg - .37) / .10) ** 2); Q = O_ + Nn * ((.020 + .016 * noise(f3 * 3) + .008 * lay) * out)[..., None]; Q[..., 1] -= ins * .17; Q[..., 2] += lift - ins * .05 + ins * .05 * noise(f3 * 2 + 3); i, j = np.nonzero(np.add.outer(np.arange(ns - 1), np.arange(nu - 1)) % 2 == 0); V = (Q * [1, -1, 1]).reshape(-1, 3); idx = lambda a, b: a * nu + b
        i, j = np.nonzero((np.add.outer(np.arange(ns), np.arange(nu)) % 2 == 0) & (np.add.outer(np.arange(ns), np.arange(nu)) >= 0)); k = (i + 2 < ns) & (j > 0) & (j + 1 < nu); i, j = i[k], j[k]; threads('net', T(V), np.stack([idx(i, j), idx(i + 1, j + 1), idx(i + 2, j), idx(i + 1, j - 1)], -1), .0013, line)
        if lay == 0:
            e = T(V.reshape(ns, nu, 3)[-2]); mesh('netedge', *sweep(e, .0036, 6)[:2], line); cork = plain('cork', (.30, .19, .10), .9, noise_scale=40, bump=.4)
            for c in e[3::7]: a = np.linspace(-1, 1, 12); mesh('cork', *sweep(np.stack([a * .012, a * 0, a * 0], -1) @ R.T + c + T([0, -.006, 0]), .0125 * np.sqrt(1 - (a * .97) ** 2), 14, .1)[:2], cork)
    oar = along((-.60, -.20, .70), (-.80, -.255, .33), (-1.0, -.31, -.04), n=120); t = np.linspace(0, 1, 120); bl = np.clip((t - .62) / .1, 0, 1) ** .7; q = plank(oar @ R.T, T((.8, 0, .45)), T((0, 1, 0)), .020 + .062 * bl * (1 - .25 * np.clip((t - .85) / .15, 0, 1)), .020 - .010 * bl, 77, m=26); paint(mesh('rudder', *q[:2], wood, q[2]), np.full(len(q[0]), 1.0)); c = T((-.735, -.24, .455)); th = np.linspace(0, 19, 160); mesh('tie', *sweep(c + T((1, 0, 0)) * (np.cos(th) * .019)[:, None] + T((0, 1, 0)) * (np.sin(th) * .017)[:, None] + np.array([0, 0, 1]) * (th * .0025)[:, None], .0036, 6)[:2], line)
    lee, luff = G[-1, -1], G[-1, 0]; e1, e2 = T(hull(np.array([.72]), np.array([1.0]))[0] * [1, -1, 1]), T(hull(np.array([-.72]), np.array([1.0]))[0] * [1, -1, 1]); r(lee, sag(lee, e1, .02), e1, w=.004); r(luff, sag(luff, e2, .04), e2, w=.004)

# ---- wheat
def ear(seed, mat, bend=.25, high=1.0, awn=.13):
    """A ripe ear of wheat on its stalk, a dry leaf beside it"""
    g = np.random.default_rng(seed); parts, tones = [], []; L = .125; S = along((0, 0, 0), (.02 * bend, 0, high * .5), (bend * .10, 0, high * .82), (bend * .24, .0, high), n=90); parts.append(sweep(S, np.linspace(.0036, .0021, 90), 6)); tones.append((.80, .62, .30))
    d = unit(S[-1] - S[-8]); dn = unit(d + np.array([bend * .6, 0, -.35 * abs(bend)])); ax = lambda t: S[-1] + (d * t + (dn - d) * t ** 2 * .5) * L; side0 = unit(np.cross(d, [math.sin(seed), math.cos(seed), 0])); k = 19
    for i in range(k):
        t = i / (k - 1); c = ax(t); T = unit(ax(t + .02) - c); s = unit(side0 - T * side0.dot(T)) * (1 if i % 2 else -1); b = np.cross(T, s); size = (.62 + .55 * math.sin(math.pi * min(1, .18 + t * .80))) * .0315
        for j, a in enumerate((-.95, 0, .95)):
            out = unit(s * math.cos(a) + b * math.sin(a)); dr = unit(T * 1.0 + out * (.34 if j != 1 else .46) * (1 - .45 * t) + g.normal(0, .06, 3)); p0 = c + out * .0035; q = np.linspace(0, 1, 9)[:, None]; P = p0 + dr * size * q + out * size * .16 * np.sin(q * np.pi); parts.append(sweep(P, size * .165 * np.sin(np.pi * np.clip(q[:, 0] ** .8 * .95 + .05, 0, 1)) ** .8 * g.uniform(.85, 1.15) + .0002, 8, .10, j)); v = g.uniform(.8, 1.15); tones.append((.95 * v, .66 * v, .28 * v))
            la = awn * g.uniform(.65, 1.1) * (.75 + .4 * (1 - t)); e = P[-1]; q = np.linspace(0, 1, 7)[:, None]; dd = unit(dr + T * 1.1 + g.normal(0, .06, 3)); parts.append(sweep(e - dr * .002 + dd * la * q + (out * .16 + [0, 0, -.05]) * la * q ** 2, .00062 * (1 - q[:, 0] * .8), 3)); tones.append((1.0, .80, .42))
    for m in range(g.integers(1, 3)):
        z = int(g.uniform(25, 60)); az = g.uniform(0, 6.28); o = np.array([math.cos(az), math.sin(az), 0]); q = np.linspace(0, 1, 18); w = .0065 * np.sin(np.pi * np.clip(q * .9 + .1, 0, 1)) ** .7; l = g.uniform(.18, .32); P = S[z] + o * (l * q)[:, None] * .7 + np.array([0, 0, 1]) * (l * (q * .75 - 1.3 * q ** 2.2))[:, None]; sd = np.cross(o, [0, 0, 1]); tw = q * g.uniform(-2, 2); w3 = sd * np.cos(tw)[:, None] + np.array([0, 0, 1]) * np.sin(tw)[:, None]; V = np.stack([P - w3 * w[:, None], P + [0, 0, -.002], P + w3 * w[:, None]], 1).reshape(-1, 3); parts.append((V, grid_faces(18, 3, False), np.zeros((54, 2)))); tones.append((.78, .60, .31))
    o = bake(parts, 'wheat', mat, tones); bpy.context.collection.objects.unlink(o); return o
@scene('gandum', ratio=16 / 9, high=720, size=1.14, cam=(0, -3.3, .85), look=(0, 0, 1.33))
def _():
    g = np.random.default_rng(5); mat = thin(toned(plain('wheat', (.80, .60, .36), .5, noise_scale=70, color2=(.52, .33, .16), bump=.15)), .3, 1.1); kinds = [ear(i, mat, bend=.25 + .75 * g.uniform(), high=1.0) for i in range(12)]
    for y0, y1, n, s0, s1 in ((-1.75, -1.35, 11, .90, .97), (-1.3, -.7, 60, .96, 1.05), (-.7, .3, 190, .94, 1.05), (.3, 2, 420, .92, 1.06), (2, 6, 900, .92, 1.08)):
        for i in range(n):
            y = g.uniform(y0, y1); half = (3.3 + y) * .335 + .12; x = (i + g.uniform(-.5, 1.5)) / n * 2 * half - half; w = noise(np.array([[x * 1.1, y * .8, 3]]))[0]; copy_of(kinds[g.integers(12)], (x, y, g.normal(0, .012)), (g.uniform(-7, 5), 4 + 9 * w + g.uniform(-5, 5), g.uniform(-50, 50)), g.uniform(s0, s1) * (.95 + .07 * abs(x) / half))

# ---- knot
@scene('simpultiga', ratio=1.0, size=4.5, cam=(-2.2, -13, 1.6), look=(0, 0, .28))
def _():
    n = 1200; x, y = np.meshgrid(np.linspace(-2.2, 2.2, n), np.linspace(-1.75, 2.45, n)); y = y - 0; rho = 3 ** .5; C = [(math.cos(a), math.sin(a)) for a in (np.pi / 2 + np.pi, np.pi / 6, np.pi * 5 / 6)]; w = .36; q3 = np.stack([x, y, x * 0], -1); wob = (fbm(q3 * 1.4, 3) - .5) * .05; low = -1.0; H = np.full((n, n), -9.0); G = np.zeros((n, n))
    def band(s, off, wide=w): # carved section: raised edges, hollow middle with a gilt bead
        a = np.abs(s) / (wide / 2); h = off + .20 * np.clip((1 - a) / .16, 0, 1) ** .5 - .075 * np.clip((.70 - a) / .14, 0, 1) ** .8 + .085 * np.sqrt(np.clip(1 - (a / .27) ** 2, 0, 1)); return np.where(a < 1, h, -9), np.clip((.62 - a) / .06, 0, 1)
    R = [np.hypot(x - c[0], y - c[1]) - rho + wob for c in C]; phi = [None] * 3; bump = lambda p, c, k: np.exp(-((p - c) / k) ** 2); top = .115
    for i, c in enumerate(C):
        ux, uy = x - c[0], y - c[1]; ix, iy = -c[0], -c[1]; ang = np.degrees(np.arctan2(ux * iy - uy * ix, ux * ix + uy * iy)) + 90 # 0 at one tip, 180 at the other
        off = top * (-bump(ang, 39, 9) + bump(ang, 61, 11) - bump(ang, 119, 11) + bump(ang, 141, 9)); j, k = [(1, 2), (2, 0), (0, 1)][i]
        d = np.where(ang < 25, np.maximum(R[i], np.minimum(R[j], R[k])), np.where(ang > 155, np.maximum(R[i], np.minimum(R[j], R[k])), R[i])); far = (ang > -12) & (ang < 192); h, m = band(d, off); h = np.where(far, h, -9); G = np.where(h > H, m, G); H = np.maximum(H, h)
        phi[i] = ang
    r = np.hypot(x, y); th = np.arctan2(y, x); off = 0
    for i, c in enumerate(C):
        for a, s in ((39, 1), (141, -1)): t = math.radians(a - 90); d0 = np.array([-c[0], -c[1]]); v = np.array([d0[0] * math.cos(t) + d0[1] * math.sin(t), d0[1] * math.cos(t) - d0[0] * math.sin(t)]); p = np.array(c) + rho * v; dth = np.angle(np.exp(1j * (th - math.atan2(p[1], p[0])))); off = off + s * top * np.exp(-(dth / .19) ** 2)
    h, m = band(r - 1.35 + wob, off, .30); G = np.where(h > H, m, G); H = np.maximum(H, h); on = H > -5
    q = np.stack([x, y, H * .5], -1); wear = fbm(q * 5, 5) - .5; chip = np.clip(fbm(q * 3.1 + 9, 4) - .60, 0, 1); H = H + wear * .035 - chip * .42 + (sample(height_map('rock_08', '2k'), x * .33, y * .33) - .5) * .05
    solid = on.copy(); d = (.42 + H.clip(-1, 1)); edge = on & ~(np.roll(on, 2, 0) & np.roll(on, -2, 0) & np.roll(on, 2, 1) & np.roll(on, -2, 1)); Z = np.where(edge, -.42, H); idx = np.full((n, n), -1); idx[on] = np.arange(on.sum()); i, j = np.nonzero(on[:-1, :-1] & on[1:, :-1] & on[:-1, 1:] & on[1:, 1:]); F = np.stack([idx[i, j], idx[i, j + 1], idx[i + 1, j + 1], idx[i + 1, j]], -1)
    V = np.stack([x[on], -Z[on], y[on]], -1); o = mesh('knot', V, F, None); stone = pbr('rock_08', '2k', tint=(.92, .84, .74), sat=.8, bright=1.25, box=.42, bump=.6); nt, l = stone.node_tree.nodes, stone.node_tree.links; b = nt['Principled BSDF']; o.data.materials.append(stone)
    gold = G * np.clip((fbm(q * 2.6 + 30, 6) - .40 + .10 * (1 - np.clip(chip * 6, 0, 1))) * 7, 0, .94); a = o.data.attributes.new('gold', 'FLOAT', 'POINT'); a.data.foreach_set('value', gold[on].astype(np.float32)); at = nt.new('ShaderNodeAttribute'); at.attribute_name = 'gold'; g2 = nt.new('ShaderNodeBsdfPrincipled'); g2.inputs['Base Color'].default_value = (.70, .43, .16, 1); g2.inputs['Metallic'].default_value = 1; g2.inputs['Roughness'].default_value = .46; l.new(b.inputs['Normal'].links[0].from_socket, g2.inputs['Normal']); mx = nt.new('ShaderNodeMixShader'); l.new(at.outputs['Fac'], mx.inputs[0]); l.new(b.outputs[0], mx.inputs[1]); l.new(g2.outputs[0], mx.inputs[2]); l.new(mx.outputs[0], nt['Material Output'].inputs[0])

# ---- rings
def ring(R, wide, thick, style, mat, turn, at):
    n, m = 3000, 110; th = np.arange(n) / n * 2 * np.pi; a = np.arange(m) / m * 2 * np.pi; e = .62; c, s = np.cos(a), np.sin(a); z = np.sign(s) * np.abs(s) ** e * wide / 2; r = np.where(c > 0, np.abs(c) ** .8 * thick * .62, -np.abs(c) ** .9 * thick * .38); u = z / (wide / 2); outer = np.clip(c * 3, 0, 1); T, U = np.meshgrid(th, u, indexing='ij'); d = 0
    if style:
        k = 26; f = (T * k / (2 * np.pi)) % 1 - .5; lob = np.abs(np.abs(U) - .36 * np.abs(np.cos(np.pi * f)) ** .8) # an engraved twist with a bead in every eye
        d = -.022 * np.exp(-(lob / .065) ** 2) - .012 * np.exp(-((np.abs(U) - .62) / .03) ** 2) + .012 * np.sqrt(np.clip(1 - ((f / .15) ** 2 + (U / .15) ** 2), 0, 1)) + .014 * np.exp(-((np.abs(U) - .80) / .07) ** 2) * np.abs(np.sin(T * 130)) ** .7
    X = R + r[None] + d * outer[None] + (fbm(np.stack([np.cos(T) * 3, np.sin(T) * 3, U], -1), 3) - .5) * .006; V = np.stack([X * np.cos(T), X * np.sin(T), np.repeat(z[None], n, 0)], -1).reshape(-1, 3); i, j = np.meshgrid(np.arange(n), np.arange(m), indexing='ij'); F = np.stack([i * m + j, (i + 1) % n * m + j, (i + 1) % n * m + (j + 1) % m, i * m + (j + 1) % m], -1).reshape(-1, 4); o = mesh('ring', V, F, mat); o.location = at; o.rotation_mode = 'XYZ'; o.rotation_euler = deg(*turn); return o
@scene('cincinnyata', ratio=1.62, size=1.84, cam=(-1.3, -8.2, 5.2), look=(.0, .0, .0))
def _():
    from scenes_king import metal, studio # the gold of the crowns: a sharp and a broad shine
    ring(.80, .25, .085, True, metal('gold', (1.0, .62, .22), mix=.5, scratch=.05), (11, 0, 0), (-.44, .02, .02)); ring(.74, .19, .075, False, metal('emas2', (1.0, .66, .28), sharp=.12, mix=.5, scratch=.04), (-11, 2, 40), (.46, .0, 0)); studio(1.2)

# ---- shell
@scene('kerangnyata', ratio=1.04, size=1.32, cam=(0, -8, .5), look=(.0, 0, .0))
def _():
    from mathutils import Euler
    nt, nr = 1500, 520; N = 21; s = np.linspace(-1, 1, nt); r = np.linspace(0, 1, nr) ** .8; Sx, Rr = np.meshgrid(s, r); A = Sx * math.radians(61) * (1 + .0 * Rr); ph = Sx * N / 2 * 2 * np.pi; rib = np.cos(ph); rib = np.sign(rib) * np.abs(rib) ** .75; fade = np.clip((1 - np.abs(Sx)) / .05, 0, 1); q = np.stack([Sx * 3, Rr * 4, Rr * 0], -1); edge = np.cos(A) ** .72 * (1 + .034 * rib * fade * Rr ** 3) + (fbm(q * 2, 3) - .5) * .02
    R = Rr * edge * 1.12; grow = np.sin((Rr + .015 * (fbm(q * 1.5, 2) - .5)) ** 1.5 * 150); dome = .44 * np.sin(np.pi * np.clip(Rr, 0, 1) ** .62) * (1 - .55 * Sx ** 2) + .10 * (1 - Rr)
    def surf(inner):
        amp = (.036 if inner else .046) * Rr ** .9 * fade * (np.clip((Rr - .12) / .5, 0, 1) if inner else 1); h = dome * (.955 if inner else 1.03) + amp * rib + (0 if inner else .0035 * grow * Rr) + (fbm(q * 9, 3) - .5) * (.004 if inner else .010); return np.stack([R * np.sin(A), h if True else h, -R * np.cos(A) + .55], -1)
    ou, inn = surf(False), surf(True); inn = inn - [0, .022, 0] * (1 - .4 * Rr[..., None] ** 8); fl = lambda f: f[:, ::-1]; f = grid_faces(nr, nt, False); turn = np.array(Euler(deg(12, 0, -20)).to_matrix()); put = lambda V: V.reshape(-1, 3) * [1, -1, -1] @ turn.T
    bandc = .5 + .5 * np.sin(Rr * 21 + 2.5 * fbm(q * [2, 1, 1], 3)); lay = fbm(q * [3, 5, 1] + 5, 4); base = np.array([.86, .70, .56]); pink = np.array([.62, .28, .20]); mixv = (np.clip(bandc * .7 + lay * .7 - .35, 0, 1) * .75 * np.clip(Rr * 1.6, .3, 1))[..., None]; co = base + (pink - base) * mixv; co = co * (.80 + .20 * (rib[..., None] + 1) / 2)
    outer = toned(plain('skin', (1, 1, 1), .42, coat=.25, sss=.1, noise_scale=30, noise_mix=.9, color2=(.82, .80, .78), bump=.2)); paint(mesh('skin', put(ou), f, outer), co.reshape(-1, 3))
    irid = np.stack([.5 + .5 * np.cos(6.28 * (Rr * 1.3 + Sx * .5 + lay * .9 + k)) for k in (0, .33, .67)], -1); pearl = np.array([.90, .82, .76]) + (irid - .5) * .14; pearl = pearl * (.86 + .14 * (rib[..., None] + 1) / 2); pearl = pearl + (np.array([.80, .52, .44]) - pearl) * (np.clip((Rr - .86) / .14, 0, 1)[..., None] * .55); nacre = toned(plain('pearl', (1, 1, 1), .22, coat=.8, sss=.15)); paint(mesh('pearl', put(inn), fl(f), nacre), pearl.reshape(-1, 3))
    # rim between both faces, ears at the hinge
    for a, b in ((ou[-1], inn[-1]), (ou[:, 0], inn[:, 0]), (ou[:, -1], inn[:, -1])): t = np.linspace(0, 1, 5)[:, None, None]; mid = a[None] * (1 - t) + b[None] * t; e = mesh('edge', put(mid), grid_faces(5, len(a), False), outer); paint(e, np.full((5 * len(a), 3), (.86, .66, .54)))
    for sd in (1, -1):
        u, v = np.meshgrid(np.linspace(0, 1, 160), np.linspace(0, 1, 120)); x = sd * u * (.36 + .05 * v); z = .57 - v * (.30 + .02 * np.sin(u * 3)) * (1 - .15 * u) - .02 * u; y = .06 + .07 * (1 - u) + .012 * np.sin(v * 34) * u + .05 * v; e = np.stack([x, y, z], -1); g = grid_faces(120, 160, False)
        for off, m, c in ((0, outer, (.80, .60, .48)), (-.03, nacre, (.88, .78, .70))): paint(mesh('ear', put(e + [0, off, 0]), g, m), np.full((len(e.reshape(-1, 3)), 3), c) * (.8 + .4 * fbm(e.reshape(-1, 3) * 14, 3))[:, None])

# ---- vine
def vine_leaf(seed, mat, size=.5):
    """A lobed vine leaf with raised blade between its veins. Stalk at the origin, tip along +x, face up."""
    g = np.random.default_rng(seed); nr, nt = 90, 720; th = np.linspace(-np.pi, np.pi, nt, endpoint=False); lob = [(0, 1.0, .50), (.98, .86, .46), (-.98, .84, .46), (2.02, .62, .46), (-2.02, .60, .46)]; lob = [(a + g.normal(0, .05), l * g.uniform(.93, 1.07), w) for a, l, w in lob]
    R = np.max([l * np.clip(1 - np.abs((th - a) / (w * 1.55)) ** 1.5 * .78, .30, 1) for a, l, w in lob], 0); R = np.convolve(np.r_[R[-9:], R, R[:9]], np.ones(19) / 19, 'valid') * np.clip(.12 + (np.pi - np.abs(th)) / .55, .1, 1) ** .7; saw = (th * 17 / np.pi + .3 * np.sin(th * 5)) % 1; R = R * (1 + .075 * (np.minimum(saw / .65, (1 - saw) / .35) - .5) + .035 * np.sin(th * 31))
    rr = np.linspace(0, 1, nr) ** .8; X = (rr[:, None] * R * np.cos(th)); Y = (rr[:, None] * R * np.sin(th)); r = np.hypot(X, Y); main, side = np.full(X.shape, 9.0), np.full(X.shape, 9.0)
    for a, l, w in lob:
        c, s = math.cos(a), math.sin(a); u, v = X * c + Y * s, -X * s + Y * c; v = v - .03 * np.sin(u * 5 + a); near = np.abs(np.angle(np.exp(1j * (np.arctan2(Y, X) - a)))) < w * 1.12; main = np.where(u > 0, np.minimum(main, np.abs(v) / (.35 + .65 * np.clip(1.1 - u / l, 0, 1))), main); k = (u - np.abs(v) * .80 - .25 * v * v + .02 * np.sin(v * 9 + a * 3 + seed)) / (.21 * l); f = np.abs(k - np.round(k)) * .21 * l * .75; side = np.where(near & (k > .4) & (np.round(k) > 0), np.minimum(side, f), side)
    fine = np.abs(fbm(np.stack([X * 16, Y * 16, X * 0 + seed], -1), 3) - .5); puff = np.minimum(np.minimum(main, side), .05) / .05; Z = .011 * puff ** .8 + .012 * (fbm(np.stack([X * 9, Y * 9, X * 0 + seed], -1), 3) - .5) - .010 * np.exp(-(main / .012) ** 2); Z = Z - g.uniform(.12, .42) * r ** 2 + g.uniform(.10, .20) * r ** 2 * np.sin(np.arctan2(Y, X) * 3 + g.uniform(0, 6)) + .05 * r ** 3 * np.sin(np.arctan2(Y, X) * 9 + seed)
    vein = np.clip(np.exp(-(main / .011) ** 2) + .7 * np.exp(-(side / .006) ** 2) + .25 * np.exp(-(fine / .02) ** 2), 0, 1)[..., None]; pat = fbm(np.stack([X * 3, Y * 3, X * 0 + seed * 3], -1), 4)[..., None]; rim = np.clip((rr[:, None, None] - .72) / .28 + pat - .62, 0, 1); green = np.array([.046, .085, .020]) * g.uniform(.8, 1.25) * (.65 + .7 * pat); age = g.uniform(.1, .9); col = green + (np.array([.34, .14, .025]) - green) * rim * age; col = col + (np.array([.20, .22, .08]) - col) * vein * .55
    V = np.stack([X, Y, Z], -1).reshape(-1, 3) * size; o = mesh('leaf', V, grid_faces(nr, nt), mat); paint(o, col.reshape(-1, 3)); bpy.context.collection.objects.unlink(o); return o
def bunch(top, seed, skin, stalk, long=1.0, wide=.34, r=.074, n=95):
    """Grapes that press against each other around a stalk"""
    g = np.random.default_rng(seed); t = g.uniform(0, 1, n) ** .8; a = g.uniform(0, 6.28, n); wd = lambda t: wide * (.55 + 1.3 * np.clip(t, 0, 1)) * (1.05 - np.clip(t, 0, 1.05)) ** .75; q = wd(t) * np.sqrt(g.uniform(.3, 1, n)); P = np.stack([q * np.cos(a), q * np.sin(a), -t * long], -1); rad = r * g.uniform(.84, 1.10, n)
    for _ in range(260):
        D = P[:, None] - P[None]; d = np.linalg.norm(D, axis=-1) + np.eye(n) * 9; o = np.clip((rad[:, None] + rad[None]) * .97 - d, 0, None); P = P + (D / d[..., None] * o[..., None]).sum(1) * .42; P[:, :2] *= .985; P[:, 2] = P[:, 2] * .9985
    a, b = np.meshgrid(np.linspace(0, np.pi, 34), np.arange(44) / 44 * 2 * np.pi, indexing='ij'); S = np.stack([np.sin(a) * np.cos(b), np.sin(a) * np.sin(b), np.cos(a) * 1.10], -1).reshape(-1, 3); S[:, 2] -= .035 * np.exp(-((np.pi - a.ravel()) / .10) ** 2) * -1; ball = mesh('grape', S, grid_faces(34, 44), skin); top = np.array(top)
    for i, (p, s) in enumerate(zip(P, rad)):
        out = unit(np.array([p[0], p[1], .001 - .28 * abs(p[2] + .3)])); e = unit(out * .9 + g.normal(0, .25, 3)); rot = Vector(-e).to_track_quat('Z', 'Y'); c = ball if i == 0 else ball.copy(); c.location = top + p; c.rotation_mode = 'QUATERNION'; c.rotation_quaternion = rot; c.scale = (s,) * 3
        if i: bpy.context.collection.objects.link(c)
    parts = [sweep(along((0, 0, .16), (.01, 0, -.2), (0, .01, -long * .9), n=40), np.linspace(.017, .008, 40), 8, .1)]
    for p, s in zip(P, rad): c = np.array([0, 0, min(.02, p[2] + .10)]); parts.append(sweep(along(c, (c + p) / 2 + [0, 0, .02], p, n=10), .0055, 6))
    mesh('grip', *[(q + top if k == 0 else q) for k, q in enumerate(join(parts)[:2])], stalk)
def grape_skin():
    m, n, l = new_mat('skin'); b = n['Principled BSDF']; o = n.new('ShaderNodeObjectInfo'); c = n.new('ShaderNodeValToRGB'); e = c.color_ramp.elements; e[0].color = (.035, .006, .028, 1); e[1].color = (.13, .018, .045, 1); x = c.color_ramp.elements.new(.6); x.color = (.055, .009, .036, 1); l.new(o.outputs['Random'], c.inputs[0]); co = n.new('ShaderNodeTexCoord'); v = n.new('ShaderNodeVectorMath'); v.operation = 'ADD'; r = n.new('ShaderNodeVectorMath'); r.operation = 'SCALE'; r.inputs[0].default_value = (13, 7, 5); l.new(o.outputs['Random'], r.inputs['Scale']); l.new(co.outputs['Object'], v.inputs[0]); l.new(r.outputs[0], v.inputs[1]); t = n.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value = 1.7; t.inputs['Detail'].default_value = 7; t.inputs['Roughness'].default_value = .62; l.new(v.outputs[0], t.inputs[0]); s = n.new('ShaderNodeMapRange'); s.inputs['From Min'].default_value = .42; s.inputs['From Max'].default_value = .66; s.inputs['To Max'].default_value = .62; l.new(t.outputs[0], s.inputs[0])
    mx = n.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.inputs[7].default_value = (.27, .22, .34, 1); l.new(s.outputs[0], mx.inputs[0]); l.new(c.outputs[0], mx.inputs[6]); l.new(mx.outputs[2], b.inputs['Base Color']); q = n.new('ShaderNodeMapRange'); q.inputs['To Min'].default_value = .16; q.inputs['To Max'].default_value = .62; q.inputs['From Max'].default_value = .62; l.new(s.outputs[0], q.inputs[0]); l.new(q.outputs[0], b.inputs['Roughness']); b.inputs['Subsurface Weight'].default_value = .55; b.inputs['Subsurface Radius'].default_value = (1.0, .18, .14); b.inputs['Subsurface Scale'].default_value = .05; return m
@scene('anggurnyata', ratio=1.42, size=2.36, cam=(.3, -8, .5), look=(0, 0, .27))
def _():
    g = np.random.default_rng(8); bark = toned(pbr('bark_willow_02', '2k', tint=(1, .80, .62), sat=.9, bright=.72, bump=1.4)); stalk = plain('stalk', (.20, .17, .06), .6, noise_scale=30, color2=(.13, .07, .03), bump=.3); lf = thin(toned(plain('leaf', (1, 1, 1), .55)), .36, 1.7, (1.0, 1.05, .6)); skin = grape_skin()
    W = along((-1.38, .10, .52), (-.85, .02, .78), (-.25, .06, .70), (.30, -.03, .84), (.85, .05, .70), (1.38, .0, .92), n=420); t = np.linspace(0, 1, 420); parts = []
    for i in range(3): a = t * (13 - 2 * i) + i * 2.1; parts.append(sweep(W + np.stack([a * 0, np.cos(a), np.sin(a)], -1) * .034 * (1.15 - .5 * t)[:, None], (.062 - .010 * i) * (1.15 - .55 * t) * (1 + .25 * np.exp(-((t - .37) / .02) ** 2) + .25 * np.exp(-((t - .70) / .02) ** 2)), 40, .30, i + 2))
    paint(mesh('bough', *(lambda j: (j[0], j[1], bark, j[2] * [2, .5]))(join(parts))), np.ones(sum(len(p[0]) for p in parts))); at = lambda s: W[int(s * 419)]
    for s, sd, L, w, n, k in ((.30, 3, 1.06, .33, 98, .22), (.66, 5, .98, .30, 86, .20), (.49, 7, .60, .22, 40, .16)): p = at(s) + [0, -.13 if n > 50 else .16, -k - .10]; bunch(p, sd, skin, stalk, L, w, n=n); mesh('stalk', *sweep(along(at(s) + [0, -.03, -.02], (at(s) + p) / 2 + [.02, -.06, .04], p + [0, 0, .15], n=24), np.linspace(.024, .016, 24), 10, .12)[:2], stalk)
    kinds = [vine_leaf(i, lf, 1.0) for i in range(6)]
    for i, (s, dx, dy, dz, size, tx, ty, tz) in enumerate(((.10, -.02, -.16, .16, .36, 52, 24, -140), (.20, -.10, -.26, -.06, .44, 80, -26, -70), (.43, .06, -.28, .02, .46, 60, 22, -115), (.52, .02, -.12, .24, .34, 40, -20, 60), (.60, .14, -.22, -.16, .33, 86, 26, -50), (.79, .08, -.24, -.02, .44, 72, -24, -80), (.92, .04, -.16, .10, .34, 50, 26, -20), (.15, .02, .18, .24, .32, 96, 18, 110), (.36, .0, .22, .22, .38, 70, -22, 75), (.86, .0, .18, .26, .34, 100, 14, 100), (.68, -.02, .20, .22, .36, 64, 24, 125), (.985, .06, -.05, .06, .22, 60, 20, 10))):
        p = at(s) + [dx, dy, dz]; from mathutils import Euler; e = Euler(deg(tx, ty, 0), 'XYZ').to_matrix() @ Matrix.Rotation(math.radians(tz), 3, 'Z'); c = kinds[i % 6].copy(); c.matrix_world = Matrix.Translation(p) @ e.to_4x4() @ Matrix.Scale(size, 4); bpy.context.collection.objects.link(c); q = at(s); mesh('stalk', *sweep(along(q, (q + p) / 2 + [0, -.02, .07], p, n=20), np.linspace(.011, .0085, 20), 8)[:2], stalk)
    for s, sg in ((.36, 1), (.80, -1)): a = np.linspace(0, 1, 170); q = at(s); th = a ** 1.6 * 17; rr = .075 * (1 - a * .7) * np.clip(a * 3, 0, 1); mesh('tendril', *sweep(np.stack([q[0] + sg * (.32 * a) + rr * np.cos(th), q[1] - .10 + rr * .6 * np.sin(th), q[2] + .26 * a ** .8 - .1 * a ** 3 + rr * np.sin(th)], -1), .0062 * (1 - .65 * a), 8)[:2], stalk)

# ---- church
def arch(cx, z0, hw, hs): # half width, height to the spring; the curve of a pointed arch
    R = hw * 1.6; a = np.linspace(0, math.acos((R - hw) / R), 14); right = np.stack([cx - (R - hw) + R * np.cos(a), z0 + hs + R * np.sin(a)], -1); left = np.stack([2 * cx - right[::-1, 0], right[::-1, 1]], -1); return np.concatenate([[[cx + hw, z0]], [[cx + hw, z0 + hs * .5]], right, left[1:], [[cx - hw, z0 + hs * .5]], [[cx - hw, z0]]])
def in_arch(x, z, cx, z0, hw, hs): R = hw * 1.6; return (z > z0) & (np.abs(x - cx) < hw) & ((z < z0 + hs) | ((np.abs(x - cx) + (R - hw)) ** 2 + (z - z0 - hs) ** 2 < R * R))
def wall(w, h, holes, at, yaw, mat, gable=0.0, d=.006, deep=.022, tile=.95, tx='old_stone_wall'):
    """A stone wall with real relief and arched openings. x along it, seen from -y before the turn. gable: extra height in the middle."""
    n, m = int(w / d), int((h + gable) / d); x, z = np.meshgrid(np.linspace(-w / 2, w / 2, n), np.linspace(0, h + gable, m)); u, v = x * tile, z * tile; y = -(sample(height_map(tx, '2k'), u + yaw * .013, v) - .5) * deep; keep = (z < h + gable * (1 - np.abs(x) / (w / 2)) + .004) if gable else np.ones_like(x, bool)
    for c in holes: keep &= ~in_arch(x, z, *c)
    i, j = np.nonzero(keep[:-1, :-1] & keep[1:, :-1] & keep[:-1, 1:] & keep[1:, 1:]); k = i * n + j; a = math.radians(yaw); R = np.array([[math.cos(a), -math.sin(a), 0], [math.sin(a), math.cos(a), 0], [0, 0, 1]]); V = np.stack([x, y, z], -1).reshape(-1, 3) @ R.T + np.array(at); o = mesh('wall', V, np.stack([k, k + 1, k + n + 1, k + n], -1), mat, np.stack([u + yaw * .013, v], -1).reshape(-1, 2)); paint(o, (.72 + .5 * fbm(np.stack([x, z, x * 0 + yaw], -1).reshape(-1, 3) * 2.2, 4)) * (.62 + .38 * np.clip(z.ravel() / .25, 0, 1))); return R, np.array(at)
def slates(p0, along_, up, w, h, rows, cols, mat, seed, sag=.0):
    """A roof of single slates. p0: lower corner; along_ and up are unit vectors."""
    g = np.random.default_rng(seed); A, U = np.array(along_, float), np.array(up, float); N = unit(np.cross(A, U)); N = N if N[2] > 0 else -N; parts, tones = [], []; box = np.array([[x, y, z] for z in (0, 1) for y in (0, 1) for x in (0, 1)], float); bf = np.array([[0, 2, 3, 1], [4, 5, 7, 6], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]); sw, sh = w / cols, h / rows
    for i in range(rows):
        for j in range(cols + 1):
            x0 = max(0, (j - .5 * (i % 2)) * sw); x1 = min(w, x0 + sw * g.uniform(.90, .985)) if not (j == 0 and i % 2) else sw * .47
            if x1 - x0 < .004 or x0 >= w: continue
            t = g.uniform(.008, .015); q = np.stack([x0 + (x1 - x0) * box[:, 0], i * sh + g.normal(0, sh * .05) + sh * 1.7 * box[:, 1], box[:, 2] * t + (1 - box[:, 1]) * .014 + g.normal(0, .0015)], -1); q[:, 0] += g.normal(0, .0015); dip = -sag * np.sin(np.pi * np.clip(q[:, 0] / w, 0, 1)); V = p0 + A * q[:, :1] + U * q[:, 1:2] + N * (q[:, 2:3]) + np.array([0, 0, 1]) * dip[:, None]; parts.append((V, bf, np.stack([q[:, 0] * .9 + g.uniform(), q[:, 1] * .9 + g.uniform()], -1))); c = g.uniform(.55, 1.25); tones.append((c, c * g.uniform(.95, 1.04), c * g.uniform(.92, 1.06)))
    o = bake(parts, 'roof', mat, tones); o.data.polygons.foreach_set('use_smooth', np.zeros(len(o.data.polygons), bool)); return o
def frame_stones(poly, R, at, mat, w=.030, seed=0): # cut stones around an opening
    g = np.random.default_rng(seed); L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(poly, axis=0), axis=1))]; k = max(8, int(L[-1] / .046)); parts, tones = [], []
    for i in range(k):
        s = np.linspace(L[-1] * i / k + .002, L[-1] * (i + 1) / k - .002, 6); p = np.stack([np.interp(s, L, poly[:, 0]), np.interp(s, L, poly[:, 1])], -1); T = unit(p[-1] - p[0]); nn = np.array([T[1], -T[0]]); wd = w * g.uniform(.85, 1.25); c = p + nn * wd * .42; parts.append(plank(np.stack([c[:, 0], c[:, 0] * 0 - .010, c[:, 1]], -1), (nn[0], 0, nn[1]), (0, 1, 0), wd, .05 * g.uniform(.9, 1.15), i, tile=.2, m=20, rough=.0016, height='rock_08')); tones.append(g.uniform(.8, 1.25))
    p = join(parts); o = mesh('sill', p[0] @ R.T + at, p[1], mat, p[2]); paint(o, np.concatenate([np.full(len(q[0]), t) for q, t in zip(parts, tones)]))
def hill(x, y): return .42 * np.exp(-((x - 1.35) / 2.3) ** 2 - ((y - .5) / 2.6) ** 2) + .13 * (fbm(np.stack([x * .5, y * .5, x * 0 + 3], -1), 3) - .5) + .02 * (fbm(np.stack([x * 3, y * 3, x * 0], -1), 3) - .5) - .035 * np.clip(-y - 2, 0, 9)
@scene('gerejanyata', ratio=16 / 9, high=900, size=3.3, cam=(-.3, -8.5, .62), look=(0, 0, 1.18))
def _():
    g = np.random.default_rng(2); stone = toned(pbr('old_stone_wall', '2k', tint=(1, .90, .78), sat=.8, bright=.72)); cut = toned(pbr('rock_08', '2k', tint=(.80, .72, .62), sat=.8, bright=.9)); slate = toned(pbr('rock_surface', '2k', tint=(.42, .43, .48), sat=.5, bright=.7)); wood = toned(pbr('rough_wood', '2k', tint=(.8, .55, .36), sat=1.2, bright=.45)); lit = glow('window', (1.0, .56, .20), 3.2); iron = plain('iron', (.03, .028, .026), .5, .8)
    yaw = -47; a = math.radians(yaw); Rz = np.array([[math.cos(a), -math.sin(a), 0], [math.sin(a), math.cos(a), 0], [0, 0, 1]]); O = np.array([1.38, .7, 0]); O[2] = hill(O[0], O[1]) - .05; P = lambda *p: np.array(p, float) @ Rz.T + O; D = lambda *p: np.array(p, float) @ Rz.T
    W, Ln, H, G = .86, 1.55, .66, .56 # width, length, wall height, gable height; the front faces -y
    def opening(c, R, at, s, bars=True):
        poly = arch(*c); frame_stones(poly, R, at, cut, seed=s); k = len(poly); V = np.c_[poly[:, 0], np.full(k, .032), poly[:, 1]]; V = np.concatenate([V, [[c[0], .032, c[1] + c[3] * .6]]]) @ R.T + at; mesh('glass', V, [[i, (i + 1) % k, k] for i in range(k)], lit if bars else wood)
        rv = np.stack([np.c_[poly[:, 0], np.full(k, y), poly[:, 1]] for y in (-.01, .036)]).reshape(-1, 3) @ R.T + at; o = mesh('side', rv, grid_faces(2, k), cut); paint(o, np.full(2 * k, .7))
        if bars:
            top = c[1] + c[3] + c[2] * 1.2; ln = [((c[0], c[1]), (c[0], top))] + [((c[0] - c[2], z), (c[0] + c[2], z)) for z in np.arange(c[1] + .05, c[1] + c[3] + .03, .055)] + [((c[0] + s_ * c[2] * .5, c[1]), (c[0] + s_ * c[2] * .5, c[1] + c[3] + c[2] * .7)) for s_ in (-1, 1)]
            mesh('lattice', *(lambda j: (j[0] @ R.T + at, j[1]))(join([sweep(along((p[0], .024, p[1]), (q[0], .024, q[1]), n=4), .0042, 6) for p, q in ln])), iron)
    TW, TH = .46, 1.32; side = [(x, .19, .070, .20) for x in (-.52, -.17, .18, .53)]; door = (0, .0, .085, .20); belfry = (0, .98, .055, .12); low = (0, .55, .042, .11)
    R, at = wall(Ln, H, side, P(-W / 2, 0, 0), yaw - 90, stone); [opening(c, R, at, i) for i, c in enumerate(side)]; R, at = wall(Ln, H, side, P(W / 2, 0, 0), yaw + 90, stone); wall(W, H, [], P(0, -Ln / 2, 0), yaw, stone, G)
    ty = -Ln / 2 - TW / 2 + .06
    for k, (dx, dy, dyaw, hs) in enumerate(((0, -TW / 2, 0, [door, low, belfry]), (-TW / 2, 0, -90, [low, belfry]), (TW / 2, 0, 90, [belfry]))): R, at = wall(TW, TH, hs, P(dx, ty + dy, 0), yaw + dyaw, stone); [opening(c, R, at, 20 + k * 5 + i, c is not door) for i, c in enumerate(hs)]
    parts, tones = [], [] # corner stones, cornice, buttresses
    for cx, cy, h in ((-TW / 2, ty - TW / 2, TH), (TW / 2, ty - TW / 2, TH), (-TW / 2, ty + TW / 2, TH), (-W / 2, -Ln / 2, H), (-W / 2, Ln / 2, H)):
        z = 0; i = 0
        while z < h - .02: s = g.uniform(.038, .055); lx, ly = (.075, .045) if i % 2 else (.045, .075); parts.append(plank(np.array([[0, 0, 0], [0, 0, .3], [0, 0, .7], [0, 0, 1]]) * (s - .004) + P(cx, cy, z), D(1, 0, 0), D(0, 1, 0), lx, ly, i, tile=.2, m=20, rough=.002, height='rock_08')); tones.append(g.uniform(.75, 1.25)); z += s; i += 1
    for z in (.86, TH): parts += [plank(along(P(-TW / 2 - .03, ty + s * TW / 2, z), P(TW / 2 + .03, ty + s * TW / 2, z), n=20), D(0, 1, 0), (0, 0, 1), .075, .035, 7, m=20, height='rock_08') for s in (-1, 1)] + [plank(along(P(s * TW / 2, ty - TW / 2 - .03, z), P(s * TW / 2, ty + TW / 2 + .03, z), n=20), D(1, 0, 0), (0, 0, 1), .075, .035, 9, m=20, height='rock_08') for s in (-1, 1)]; tones += [1.0] * 4
    for y in (-.345, .005, .355): parts.append(plank(np.stack([P(-W / 2 - .03, y, z) for z in np.linspace(0, .5, 30)]), D(1, 0, 0), D(0, 1, 0), np.linspace(.16, .06, 30), .075, 3, m=24, rough=.004, tile=.4, height='rock_08')); tones.append(.85)
    bake(parts, 'corner', cut, tones)
    rl = math.hypot(W / 2, G); ov = .07
    for s in (1, -1): slates(P(s * (W / 2 + ov * W / 2 / rl), -Ln / 2 - .05, H - ov * G / rl), D(0, 1, 0), D(-s * W / 2 / rl, 0, G / rl), Ln + .10, rl + ov, 26, 52, slate, 5 + s, .015)
    bake([plank(along(P(0, -Ln / 2 - .06, H + G + .012), P(0, 0, H + G - .004), P(0, Ln / 2 + .06, H + G + .012), n=80), D(1, 0, 0), (0, 0, 1), .06, .035, 4, rough=.003, height='rock_08')], 'ridgeline', cut, [.8])
    sp = .62; hw = TW / 2 + .05; apex = P(0, ty, TH + sp) # spire: four sides of slates, cut to triangles
    for k in range(4):
        an = a + k * np.pi / 2; A = np.array([math.cos(an), math.sin(an), 0]); N = np.array([math.sin(an), -math.cos(an), 0]); c = P(0, ty, TH + .015); U = unit(apex - (c + N * hw)); L = np.linalg.norm(apex - (c + N * hw)); o = slates(c + N * hw - A * hw, A, U, 2 * hw, L, 22, 14, slate, 30 + k); V = np.empty(len(o.data.vertices) * 3, np.float32); o.data.vertices.foreach_get('co', V); V = V.reshape(-1, 3); e = ((V - (c + N * hw)) @ U) / L; x = (V - c) @ A; lim = hw * np.clip(1 - e, .0, 1) + .004; V = V + A * (np.clip(x, -lim, lim) - x)[:, None]; o.data.vertices.foreach_set('co', V.ravel())
    cr = apex + [0, 0, -.02]; mesh('cross', *join([sweep(along(cr, cr + [0, 0, .30], n=12), .0105, 10), sweep(along(cr + D(-.075, 0, .205), cr + D(.075, 0, .205), n=12), .0095, 10), (lambda s: (s[0] + cr + [0, 0, .03], s[1], s[2]))(sweep(np.stack([np.zeros(12), np.zeros(12), .026 * np.linspace(-1, 1, 12)], -1), .026 * np.sqrt(1 - np.linspace(-.99, .99, 12) ** 2), 14))])[:2], plain('bronze', (.42, .28, .12), .38, 1.0))
    for i in range(3): bake([plank(along(P(-.16 - .03 * i, ty - TW / 2 - .05 - .06 * i, .05 - .035 * i), P(.16 + .03 * i, ty - TW / 2 - .05 - .06 * i, .05 - .035 * i), n=20), D(0, 1, 0), (0, 0, 1), .10, .05, i, rough=.004, height='rock_08')], 'stairs', cut, [.9])
    lamp(P(-W / 2 - .28, .1, .30), 5, .25, (1, .62, .28)); lamp(P(0, ty - TW / 2 - .16, .24), 2.5, .08, (1, .62, .28))
    # hill, path, grass, trees
    s0 = P(0, ty - TW / 2 - .15, 0); path = along(s0, (.35, -1.6, 0), (-.55, -3.0, 0), (-.35, -4.6, 0), (-1.1, -6.2, 0), n=200)[:, :2]
    def off(x, y): q = np.stack([np.ravel(x), np.ravel(y)], -1); return np.concatenate([np.min(np.linalg.norm(c[:, None] - path[None], axis=-1), 1) for c in np.array_split(q, 60)]).reshape(np.shape(x))
    f = lambda x, y: hill(x, y); soil = toned(pbr('grass_path_2', '2k', tint=(.9, .76, .58), bright=.6)); terrain(lambda x, y: hill(x, y) - .035 * np.exp(-(off(x, y) / .13) ** 2), (-6, 6), (-6.5, 5), 420, 380, soil, .8, lambda x, y, z: .5 + .7 * np.exp(-(off(x, y) / .14) ** 2) * (.7 + .6 * noise(np.stack([x * 30, y * 30, x * 0], -1))))
    gm = grass_mat(); kinds = [tuft(1900, .34, .058, .0034, i, mat=gm, dryness=.28) for i in range(5)] + [tuft(700, .30, .10, .004, 9, mat=gm, dryness=.75, tip=(.3, .3, .12))]
    pts = np.stack([g.uniform(-5.6, 5.6, 7000), g.uniform(-6.3, 4, 7000)], -1); near = np.abs(pts[:, 0]) < (pts[:, 1] + 8.5) * .36 + .3; pts = pts[near]; d = off(pts[:, 0], pts[:, 1]); loc = (pts - O[:2]) @ Rz[:2, :2]; ins = (np.abs(loc[:, 0]) < W / 2 - .02) & (loc[:, 1] > ty - TW / 2) & (loc[:, 1] < Ln / 2); scatter(kinds, pts[(d > .20) & ~ins][:4600], f, 3, (.6, 1.15))
    t1, t2 = asset('island_tree_02'), asset('island_tree_01')
    for o in (t1, t2): retint(o, 'leaves', .85, .75)
    for tr, x, y, s, r in ((t1, 2.75, 1.3, 1.65, 40), (t2, 3.1, -.3, 1.25, 200), (t1, -2.75, 1.2, 1.35, 120), (t2, -3.35, .2, 1.1, 10), (t1, -2.0, 3.2, 1.0, 250)): stamp(tr, (x, y, float(hill(np.array([x]), np.array([y]))[0]) - .04), s, (0, 0, r))

# ---- ark
@scene('bahteranyata', ratio=1.5, size=2.0, cam=(2.55, -3.5, -.05), look=(.06, 0, .52))
def _():
    k = dict(L=1.45, beam_=.40, high=.62, bow=.20, stern=.13, rake=.20, keel=.30); wood = toned(pbr('rough_wood', '2k', sat=1.3, bright=.58, tint=(1, .72, .50), bump=1.4)); g = np.random.default_rng(3); p, t = strakes(15, .016, 9, 5, n=420, **k); parts, tones = [], []
    def add(q, tone=.9): parts.append(q); tones.append(tone * g.uniform(.8, 1.15) * (.72 + .5 * fbm(q[0] * [4, 4, 7], 3)) * (.55 + .5 * np.clip(q[0][:, 2] / .25, 0, 1)))
    u = np.linspace(-1, 1, 200); st = hull(np.ones(40), np.linspace(0, 1.12, 40), **k); sn = hull(-np.ones(40), np.linspace(0, 1.12, 40), **k); back = np.concatenate([sn[::-1], hull(u, u * 0, **k)[3:-3], st]); back[:, 1] = 0; s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(back, axis=0), axis=1))]; back = blur(np.stack([np.interp(np.linspace(0, s[-1], 400), s, back[:, i]) for i in range(3)], -1), 6); add(plank(back, (0, 1, 0), unit(np.cross(np.gradient(back, axis=0), [0, 1, 0])), .05, .075, 5, m=30, rough=.003))
    for side in (1, -1):
        m = np.array([1, side, 1]); uu = np.linspace(-.985, .985, 260)
        for v, w, d in ((1.0, .060, .036), (.74, .030, .040), (.45, .028, .036)): uu = np.linspace(-1, 1, 260) * (.985 if v == 1 else .80); P = hull(uu, np.full(260, v), **k); N = hull_normal(uu, np.full(260, min(v, .99)), **k); add(plank((P + N * .014) * m, N * m, (0, 0, 1), w, d, int(v * 40 + side), rough=.002))
        for x in np.linspace(-.86, .86, 15): v = np.linspace(.46, 1.02, 20); P = hull(np.full(20, x), v, **k); N = hull_normal(np.full(20, x), np.minimum(v, .99), **k); add(plank((P + N * .020) * m, (1, 0, 0), N * m, .034, .026, int(x * 40 + 50), m=20, rough=.002)) # outer ribs
    # deck house: upright boards, windows under the eaves, roof of shingles
    hx, hy, z0, z1, rz = .92, .235, .60, .86, 1.03
    for side in (1, -1):
        x = -hx
        while x < hx: w = g.uniform(.045, .065); win = abs((x + hx) % .23 - .115) < .032; zt = z1 - .085 if win else z1; add(plank(along((x + w / 2, side * hy, z0 - .05), (x + w / 2, side * hy, zt), n=24), (1, 0, 0), (0, 1, 0), w * .95, .016, int(x * 70 + 90), m=20, rough=.002), .85); x += w
        for z in (z1 - .085, z1 - .008): add(plank(along((-hx, side * (hy + .010), z), (hx, side * (hy + .010), z), n=90), (0, 0, 1), (0, 1, 0), .022, .022, 31, m=20, rough=.002))
    for sx in (1, -1):
        for y in np.arange(-hy, hy, .055): zt = z1 + (rz - z1) * (1 - abs(y + .027) / hy); add(plank(along((sx * hx, y + .027, z0 - .05), (sx * hx, y + .027, zt), n=24), (0, 1, 0), (1, 0, 0), .052, .016, int(y * 90 + 40), m=20, rough=.002), .85)
    for i in range(9): y = (i - 4) * .075; e = 1.30 * (1 - ((abs(y) + .055) / .40) ** 1.39) ** (1 / 2.7); add(plank(along((-e, y, .625), (e, y, .625), n=90), (0, 1, 0), (0, 0, 1), .072, .014, i + 60, m=20, rough=.002))
    q, tt = join(p + parts), np.r_[t, np.concatenate(tones)]; paint(mesh('ark', q[0], q[1], wood, q[2]), tt); mesh('dark', np.array([[sx * (hx - .02), sy * (hy - .02), z] for z in (z0, z1 - .02) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]), [[0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]], plain('dark', (.004, .003, .002), 1), smooth=False)
    rl = math.hypot(hy + .06, (rz - z1) * (hy + .06) / hy); up = unit(np.array([0, hy, rz - z1])); sh = toned(pbr('rough_wood', '2k', sat=1.0, bright=.55, tint=(.92, .78, .64), bump=1.2))
    for s_ in (1, -1): slates(np.array([-hx - .07, -s_ * (hy + .06), rz - rl * up[2]]), (1, 0, 0), (0, s_ * up[1], up[2]), 2 * hx + .14, rl, 8, 52, sh, 8 + s_, .012)
    paint(mesh('ridge', *(lambda q: (q[0], q[1], wood, q[2]))(plank(along((-hx - .08, 0, rz + .018), (0, 0, rz + .008), (hx + .08, 0, rz + .018), n=90), (0, 1, 0), (0, 0, 1), .055, .03, 3, rough=.003))), np.full(96 * 36, .8))
    line = plain('rope', (.26, .18, .10), .95, noise_scale=90, color2=(.10, .065, .035), bump=.4) # mooring rope over the side and a coil
    b = hull(np.array([.74]), np.array([1.0]), **k)[0] * [1, -1, 1]; rope(along(b + [-.02, .06, .03], b + [0, -.03, .035], b + [.012, -.022, -.10], b + [.0, -.02, -.30], b + [.02, -.012, -.44], n=260), .0085, line)

# ---- mountain and olive hill
def ridged(x, y, s, n=7):
    r, a, w, f = 0, .5, 1, 1
    for i in range(n): v = 1 - np.abs(noise(np.stack([x * f + s, y * f + s * 1.7, x * 0 + i * 3.1], -1)) * 2 - 1); v = v * v; r = r + a * v * w; w = np.clip(v * 1.6, 0, 1); a *= .5; f *= 2.07
    return r
@scene('gunungawan', ratio=16 / 9, high=900, size=6.4, cam=(0, -16, 3.1), look=(0, 0, 2.05), back=1.3)
def _():
    m = toned(pbr('rock_face_03', '2k', tint=(.60, .56, .55), sat=.45, bright=.8, box=.55, bump=1.6)); n, l = m.node_tree.nodes, m.node_tree.links; b = n['Principled BSDF']; s = b.inputs['Base Color']; at = n.new('ShaderNodeAttribute'); at.attribute_name = 'snow'; mx = n.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.inputs[7].default_value = (.80, .83, .88, 1); l.new(s.links[0].from_socket, mx.inputs[6]); l.new(at.outputs['Fac'], mx.inputs[0]); l.new(mx.outputs[2], s)
    def mount(cx, cy, w, h, seed, res=900, sharp=1.0):
        a = np.linspace(-1, 1, res); X, Y = np.meshgrid(a, a); wx = X + .16 * (fbm(np.stack([X * 2.2, Y * 2.2, X * 0 + seed], -1), 3) - .5); wy = Y + .16 * (fbm(np.stack([X * 2.2, Y * 2.2, X * 0 + seed + 9], -1), 3) - .5); r = np.hypot(wx, wy); base = np.clip(1 - r, 0, 1) ** 1.12; R = ridged(wx * 2.3, wy * 2.3, seed); Z = h * (base * (.62 + .62 * R * sharp) + .10 * R * np.clip(base * 4, 0, 1)); x, y = cx + X * w, cy + Y * w; Z = Z + .05 * (sample(height_map('rock_face_03', '2k'), x * .28, (y + Z) * .28) - .5) * h * .5
        gy, gx = np.gradient(Z, 2 * w / res); up = 1 / np.sqrt(1 + gx ** 2 + gy ** 2); q = fbm(np.stack([x * 3, y * 3, Z * 3], -1), 4); sn = np.clip((up - .50 + .35 * (q - .5) + .22 * (Z / h - .55)) * 7, 0, 1) * np.clip((Z / h - .30) * 5, 0, 1); i, j = np.meshgrid(np.arange(res - 1), np.arange(res - 1), indexing='ij'); k = i * res + j; o = mesh('mountain', np.stack([x, y, Z], -1).reshape(-1, 3), np.stack([k, k + 1, k + res + 1, k + res], -1).reshape(-1, 4), m); paint(o, (.55 + .9 * q).ravel()); o.data.attributes.new('snow', 'FLOAT', 'POINT').data.foreach_set('value', sn.astype(np.float32).ravel())
    mount(-4.6, 1.0, 4.6, 4.0, 2.3, 800); mount(5.4, 3.5, 4.4, 3.5, 7.9, 700); mount(1.2, 11, 5.0, 3.5, 4.4, 500); mount(-9, 16, 6.5, 4.6, 11.3, 450); mount(12, 20, 7.5, 4.8, 15.1, 450); mount(-1.5, 34, 9, 4.8, 21.7, 400)
    # sea of cloud: many banks of billows, each soft at its upper edge
    v, n, l = new_mat('cloud'); b = n['Principled BSDF']; b.inputs['Base Color'].default_value = (.93, .94, .96, 1); b.inputs['Roughness'].default_value = 1; b.inputs['Specular IOR Level'].default_value = 0; thin(v, .45); out = n['Material Output']; src = out.inputs[0].links[0].from_socket; at = n.new('ShaderNodeAttribute'); at.attribute_name = 'thick'; tr = n.new('ShaderNodeBsdfTransparent'); mx = n.new('ShaderNodeMixShader'); l.new(at.outputs['Fac'], mx.inputs[0]); l.new(tr.outputs[0], mx.inputs[1]); l.new(src, mx.inputs[2]); l.new(mx.outputs[0], out.inputs[0]); bpy.context.scene.cycles.transparent_max_bounces = 40; g = np.random.default_rng(3)
    def billow(q, k=5):
        r, a = 0, .5
        for i in range(k): r = r + a * np.abs(noise(q) * 2 - 1) ** .8; q = q * 2.1 + 11.3; a *= .5
        return r
    for i, y in enumerate(np.r_[np.linspace(-6, 4, 11), np.linspace(5.5, 40, 13)]):
        half = (16 + y) * .40 + 1; nx, nz = 380, 110; top = .10 + .055 * (y + 6) + .20 * g.uniform(-1, 1); top = min(top, 1.35 + .012 * y); X, Zz = np.meshgrid(np.linspace(-half, half, nx), np.linspace(top - 2.6, top + .9, nz)); sc_ = .55 / (1 + max(y, 0) * .03); q = np.stack([X * sc_ + i * 5.3, Zz * sc_ * 1.5, X * 0 + i * 2.7], -1); B = billow(q); edge = top + 1.1 * (fbm(np.stack([X * .33 + i * 9, X * 0, X * 0], -1), 3) - .5) + .75 * (B - .32); al = np.clip((edge - Zz) / (.42 + .5 * noise(q * 2)), 0, 1); al = al * al * (3 - 2 * al); Y = y - 1.5 * B - .55 * np.clip(edge - Zz, 0, 3); o = mesh('cloud', np.stack([X, Y, Zz], -1).reshape(-1, 3), grid_faces(nz, nx, False), v); o.data.attributes.new('thick', 'FLOAT', 'POINT').data.foreach_set('value', al.astype(np.float32).ravel())
def olive_hill(x, y): return .30 * np.exp(-((np.abs(x) - 2.6) / 1.5) ** 2) * np.clip(1.2 - np.abs(y - .5) / 5, 0, 1) + .22 * np.exp(-((y - 4.5) / 2.2) ** 2) * (1 + .4 * np.sin(x * .8 + 1)) + .10 * (fbm(np.stack([x * .7, y * .7, x * 0 + 5], -1), 4) - .5) + .025 * (fbm(np.stack([x * 4, y * 4, x * 0], -1), 3) - .5)
@scene('bukitzaitun', ratio=16 / 9, high=700, size=3.0, cam=(0, -8, .72), look=(0, 0, 1.18))
def _():
    g = np.random.default_rng(6); soil = toned(pbr('rocky_terrain_02', '2k', tint=(1, .84, .62), sat=.5, bright=.8)); terrain(olive_hill, (-7, 7), (-6, 9), 520, 460, soil, .55, lambda x, y, z: .55 + .7 * fbm(np.stack([x * 3, y * 3, x * 0], -1), 3)); gm = grass_mat(); d = dict(mat=gm, tip=(.34, .32, .14), base=(.10, .09, .04), dry=(.50, .40, .20)); kinds = [tuft(700, .36, .075, .0042, i, dryness=.6, **d) for i in range(5)] + [tuft(320, .22, .16, .0045, 8, dryness=.9, **d)]
    pts = np.stack([g.uniform(-6.5, 6.5, 9000), g.uniform(-5.6, 6, 9000)], -1); pts = pts[(np.abs(pts[:, 0]) < (pts[:, 1] + 8) * .36 + .3)]; dens = fbm(np.c_[pts * .9, pts[:, 0] * 0], 3); path = np.abs(pts[:, 0] + .5 * np.sin(pts[:, 1] * .7)) < .16 + .02 * (8 - pts[:, 1]) * .5; pts = pts[(dens > .40) & ~path][:4200]; scatter(kinds, pts, olive_hill, 4, (.6, 1.2))
    a, b, r1, r2 = asset('island_tree_01'), asset('island_tree_02'), asset('namaqualand_boulder_02'), asset('rock_moss_set_02', '1k'); Z = lambda x, y: float(olive_hill(np.array([x]), np.array([y]))[0])
    for o in (a, b): retint(o, 'leaves', .42, 1.05, (.92, 1.0, .90))
    for o in (r1, r2): retint(o, '', .25, .75, (1, .94, .84))
    for tr, x, y, s, r in ((a, -2.2, -.4, 2.1, 25), (b, 2.25, -.2, 2.1, 160), (b, -1.75, 2.6, 1.7, 300), (a, 1.85, 3.0, 1.75, 110), (a, -4.4, 2.2, 2.1, 200), (b, 4.6, 2.4, 2.1, 40), (a, .55, 6.2, 1.2, 60), (b, -.75, 7.0, 1.2, 10)): stamp(tr, (x, y, Z(x, y) - .06), s, (0, 0, r))
    for tr, x, y, s, r in ((r1, -1.55, -1.7, .75, 20), (r1, 1.75, -2.0, .62, 200), (r2, -2.9, -2.4, 1.1, 10), (r2, 2.9, -2.6, 1.0, 100), (r1, .95, 1.6, .5, 80), (r2, -.9, .6, .9, 220)): stamp(tr, (x, y, Z(x, y) - .07 * s), s, (0, 0, r))

# ---- one great tree
@scene('pohonhidup', ratio=.92, size=1.94, cam=(0, -6, .55), look=(-.02, 0, .255), back=1.2)
def _():
    g = np.random.default_rng(11); a, b = asset('island_tree_01'), asset('island_tree_02'); [retint(o, 'leaves', 1.0, .62, (.95, 1, .70)) for o in (a, b)]; foot = lambda t: (lambda V: V[V[:, 2] < .02][:, :2].mean(0))(np.concatenate([(lambda v: (o.data.vertices.foreach_get('co', v), v.reshape(-1, 3))[1])(np.empty(len(o.data.vertices) * 3, np.float32)) for o in t]))
    def plant(t, k, turn, dx=0, dy=0): c = foot(t) * k; q = math.radians(turn); stamp(t, (dx - c[0] * math.cos(q) + c[1] * math.sin(q), dy - c[0] * math.sin(q) - c[1] * math.cos(q), -.012), k, (0, 0, turn))
    plant(a, 1.08, 20); plant(a, 1.0, 165, .015, .02); bark = toned(pbr('bark_willow_02', '2k', tint=(.80, .74, .68), sat=.5, bright=.32, bump=1.6)); parts = []
    def root(p, d, L, r, depth, sd): # grows down and out, forks
        n = 26 + 26 * (3 - depth); P = [np.array(p, float)]; d = unit(np.array(d, float))
        for i in range(n): f = (i / n); w = np.array([fbm(np.array([[f * 5, sd * 3.7, k * 9.0]]), 3)[0] - .5 for k in range(3)]); d = unit(d + w * .42 + np.array([0, 0, -.035 - .03 * f])); P.append(P[-1] + d * L / n)
        P = np.array(P); t = np.linspace(0, 1, len(P)); parts.append(sweep(P, r * (1 - .88 * t) ** .85 + .0007, 20 if depth == 3 else 12, .26, sd))
        if depth > 1:
            for k in range(4 if depth == 3 else 3): i = int(len(P) * g.uniform(.22, .85)); dd = unit(P[min(i + 1, len(P) - 1)] - P[i - 1]); root(P[i], dd + g.normal(0, .55, 3) * [1, .8, .7] + [0, 0, -.12], L * g.uniform(.38, .62), r * (1 - .8 * i / len(P)) * .62, depth - 1, sd * 7 + k + 1)
    for i in range(13): a_ = i / 13 * 2 * np.pi + g.uniform(-.2, .2); o = np.array([math.cos(a_), math.sin(a_), 0]); root(o * .030 + [0, 0, .045], o * 1.0 + [0, 0, -.35 - .55 * (i % 3) / 2], g.uniform(.34, .56), g.uniform(.020, .030), 3, i + 1)
    p = join(parts); paint(mesh('root', p[0], p[1], bark, p[2] * [1.5, .6]), .55 + .7 * fbm(p[0] * 26, 3))
