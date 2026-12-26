"""Maundy Thursday, Reformation, Christ the King, Pentecost"""
from kit import *
TAU = 2 * np.pi

# ---- shapes from distance fields: f < 0 is inside, f is near a real distance around the surface
def nets(F, lo, step):
    """Surface nets: a smooth quad mesh of F = 0. F (nx,ny,nz) on a grid from lo."""
    S = F < 0; cnt = np.zeros(np.array(F.shape) - 1, np.int8); sl = (slice(None, -1), slice(1, None)); C = [(a, b, c) for a in (0, 1) for b in (0, 1) for c in (0, 1)]
    for a, b, c in C: cnt += S[sl[a], sl[b], sl[c]]
    act = (cnt > 0) & (cnt < 8); ix = np.argwhere(act); no = np.full(act.shape, -1, np.int32); no[act] = np.arange(len(ix)); val = {c: F[ix[:, 0] + c[0], ix[:, 1] + c[1], ix[:, 2] + c[2]] for c in C}; acc = np.zeros((len(ix), 3)); n = np.zeros(len(ix))
    for a in C:
        for b in C:
            if sum(b) - sum(a) == 1 and all(y >= x for x, y in zip(a, b)): x = (val[a] < 0) != (val[b] < 0); t = np.where(x, val[a] / np.where(x, val[a] - val[b], 1), 0); acc += (np.array(a) + t[:, None] * (np.array(b) - np.array(a))) * x[:, None]; n += x
    V = np.asarray(lo) + step * (ix + acc / n[:, None]); Q = []
    for ax in range(3):
        o, p = [(1, 2), (2, 0), (0, 1)][ax]; d = np.moveaxis(S, (ax, o, p), (0, 1, 2)); e = np.argwhere(d[:-1, 1:-1, 1:-1] != d[1:, 1:-1, 1:-1]); flip = d[e[:, 0], e[:, 1] + 1, e[:, 2] + 1]; idm = np.moveaxis(no, (ax, o, p), (0, 1, 2)); i, j, k = e.T
        q = np.stack([idm[i, j, k], idm[i, j + 1, k], idm[i, j + 1, k + 1], idm[i, j, k + 1]], -1); q[~flip] = q[~flip][:, ::-1]; Q.append(q)
    return V, np.concatenate(Q)
def box_grid(lo, hi, step):
    ax = [np.arange(a, b + step, step, dtype=np.float32) for a, b in zip(lo, hi)]; return np.meshgrid(*ax, indexing='ij')
def smin(a, b, k): h = np.clip(.5 + .5 * (b - a) / k, 0, 1); return b + (a - b) * h - k * h * (1 - h)
def stroke(X, Y, Z, pts, r, sy=1.0):
    """Tube through pts with radius r per point. sy > 1 makes it flatter in y."""
    pts = np.asarray(pts, float); r = np.broadcast_to(r, len(pts)); out = np.full(X.shape, 9.0, np.float32)
    for a, b, ra, rb in zip(pts[:-1], pts[1:], r[:-1], r[1:]):
        d = b - a; t = np.clip(((X - a[0]) * d[0] + (Y - a[1]) * d[1] + (Z - a[2]) * d[2]) / (d @ d + 1e-12), 0, 1); np.minimum(out, np.sqrt((X - a[0] - t * d[0]) ** 2 + ((Y - a[1] - t * d[1]) * sy) ** 2 + (Z - a[2] - t * d[2]) ** 2) - (ra + (rb - ra) * t), out=out)
    return out
def curve(pts, n=40, closed=False):
    """Catmull-Rom through pts"""
    P = np.asarray(pts, float); P = np.concatenate([P[-1:], P, P[:2]]) if closed else np.concatenate([2 * P[:1] - P[1:2], P, 2 * P[-1:] - P[-2:-1]]); k = len(P) - 3; t = np.linspace(0, k, n, endpoint=not closed); i = np.minimum(t.astype(int), k - 1); f = (t - i)[:, None]; a, b, c, d = P[i], P[i + 1], P[i + 2], P[i + 3]
    return .5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f ** 2 + (3 * b - a - 3 * c + d) * f ** 3)
def poly(X, Z, pts):
    """Signed distance to a closed polygon in x, z"""
    P = np.asarray(pts, float); d = np.full(X.shape, 1e9, np.float32); s = np.zeros(X.shape, bool)
    for a, b in zip(P, np.roll(P, -1, 0)):
        e = b - a; wx, wz = X - a[0], Z - a[1]; t = np.clip((wx * e[0] + wz * e[1]) / (e @ e + 1e-12), 0, 1); np.minimum(d, (wx - t * e[0]) ** 2 + (wz - t * e[1]) ** 2, out=d); c = (a[1] <= Z) != (b[1] <= Z); s ^= c & (wx < e[0] * wz / (e[1] if e[1] else 1e-9))
    return np.sqrt(d) * np.where(s, -1, 1)
def slab(d, Y, half, r):
    """A plate of outline d with rounded edges. half may vary over the plate."""
    q, w = d + r, np.abs(Y) - (half - r); return np.hypot(np.maximum(q, 0), np.maximum(w, 0)) + np.minimum(np.maximum(q, w), 0) - r
def lathe(prof, n=256, wob=0.0, seed=0, uvs=(4, 1)):
    """prof (k,2): radius, height"""
    p = np.asarray(prof, float); a = np.arange(n) / n * TAU; k = len(p); s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]; r = np.repeat(p[:, :1], n, 1); z = np.repeat(p[:, 1:], n, 1)
    if wob: w = fbm(np.stack([np.cos(a)[None] * 1.3 + 0 * r, np.sin(a)[None] * 1.3 + 0 * r, z * 3 + seed * 7.7], -1), 3) - .5; r = r * (1 + wob * w)
    return np.stack([r * np.cos(a), r * np.sin(a), z], -1).reshape(-1, 3), grid_faces(k, n), np.stack([np.repeat(a[None] / TAU * uvs[0], k, 0), np.repeat(s[:, None] * uvs[1], n, 1)], -1).reshape(-1, 2)
def balls(at, r, n=20):
    """Many small spheres in one mesh"""
    at = np.atleast_2d(at); r = np.broadcast_to(r, len(at)); t = np.linspace(.02, np.pi - .02, n // 2 + 2); a = np.arange(n) / n * TAU; u = np.stack([np.sin(t)[:, None] * np.cos(a), np.sin(t)[:, None] * np.sin(a), np.repeat(np.cos(t)[:, None], n, 1)], -1).reshape(-1, 3); F = grid_faces(len(t), n)[:, ::-1]
    return (at[:, None] + u[None] * r[:, None, None]).reshape(-1, 3), (F[None] + (np.arange(len(at)) * len(u))[:, None, None]).reshape(-1, 4), np.zeros((len(at) * len(u), 2))

# ---- materials
def ao_dark(m, n, l, color_in, dark, dist, power=1.6):
    """Dirt or patina in the deep places"""
    a = n.new('ShaderNodeAmbientOcclusion'); a.inputs['Distance'].default_value = dist; a.samples = 8; p = n.new('ShaderNodeMath'); p.operation = 'POWER'; p.inputs[1].default_value = power; l.new(a.outputs['AO'], p.inputs[0]); mx = n.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.inputs[6].default_value = (*dark, 1); l.new(p.outputs[0], mx.inputs[0])
    if isinstance(color_in, tuple): mx.inputs[7].default_value = (*color_in, 1)
    else: l.new(color_in, mx.inputs[7])
    return mx.outputs[2], p.outputs[0]
def metal(name, color=(1.0, .62, .22), dark=(.10, .035, .008), sharp=.15, broad=.42, mix=.42, ao=.03, scratch=.12, scale=14, power=1.6):
    """Worn metal: a sharp and a broad shine, dark in the deep places, fine scratches"""
    m, n, l = new_mat(name); b = n['Principled BSDF']; b2 = n.new('ShaderNodeBsdfPrincipled'); col, occ = ao_dark(m, n, l, color, dark, ao, power); co = n.new('ShaderNodeTexCoord'); t = n.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value = scale; t.inputs['Detail'].default_value = 9; t.inputs['Roughness'].default_value = .7; l.new(co.outputs['Object'], t.inputs[0])
    f = n.new('ShaderNodeTexNoise'); f.inputs['Scale'].default_value = scale * 9; f.inputs['Detail'].default_value = 6; l.new(co.outputs['Object'], f.inputs[0]); bm = n.new('ShaderNodeBump'); bm.inputs['Strength'].default_value = scratch; bm.inputs['Distance'].default_value = .01; l.new(f.outputs[0], bm.inputs['Height'])
    for s, r in ((b, sharp), (b2, broad)):
        s.inputs['Metallic'].default_value = 1; l.new(col, s.inputs['Base Color']); l.new(bm.outputs[0], s.inputs['Normal']); g = n.new('ShaderNodeMapRange'); g.inputs['From Min'].default_value = .3; g.inputs['From Max'].default_value = .7; g.inputs['To Min'].default_value = r * .7; g.inputs['To Max'].default_value = r * 1.45; l.new(t.outputs[0], g.inputs[0]); l.new(g.outputs[0], s.inputs['Roughness'])
    x = n.new('ShaderNodeMixShader'); x.inputs[0].default_value = mix; l.new(b.outputs[0], x.inputs[1]); l.new(b2.outputs[0], x.inputs[2]); l.new(x.outputs[0], n['Material Output'].inputs[0]); return m
def stone(name, color, ior=1.72):
    """A cut gem"""
    m, n, l = new_mat(name); b = n['Principled BSDF']; b.inputs['Base Color'].default_value = (*color, 1); b.inputs['Roughness'].default_value = .02; b.inputs['Transmission Weight'].default_value = 1; b.inputs['IOR'].default_value = ior; return m
def pearl_mat():
    m, n, l = new_mat('pearl'); b = n['Principled BSDF']; b.inputs['Base Color'].default_value = (.86, .76, .64, 1); b.inputs['Roughness'].default_value = .34; b.inputs['Coat Weight'].default_value = .8; b.inputs['Coat Roughness'].default_value = .08; b.inputs['Subsurface Weight'].default_value = .3; b.inputs['Subsurface Radius'].default_value = (.012, .008, .006); b.inputs['Sheen Weight'].default_value = .3; return m
def velvet(color, name='velvet', scale=5.0, bump=.5):
    m, n, l = new_mat(name); b = n['Principled BSDF']; b.inputs['Roughness'].default_value = .85; b.inputs['Sheen Weight'].default_value = 1; b.inputs['Sheen Roughness'].default_value = .28; b.inputs['Sheen Tint'].default_value = (*[min(1, c * 3.2 + .10) for c in color], 1); b.inputs['Specular IOR Level'].default_value = .15
    co = n.new('ShaderNodeTexCoord'); t = n.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value = scale; t.inputs['Detail'].default_value = 7; l.new(co.outputs['Object'], t.inputs[0]); mx = n.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.inputs[6].default_value = (*[c * .55 for c in color], 1); mx.inputs[7].default_value = (*[c * 1.35 for c in color], 1); l.new(t.outputs[0], mx.inputs[0]); l.new(mx.outputs[2], b.inputs['Base Color'])
    f = n.new('ShaderNodeTexNoise'); f.inputs['Scale'].default_value = scale * 60; f.inputs['Detail'].default_value = 3; l.new(co.outputs['Object'], f.inputs[0]); bm = n.new('ShaderNodeBump'); bm.inputs['Strength'].default_value = bump; bm.inputs['Distance'].default_value = .004; l.new(f.outputs[0], bm.inputs['Height']); l.new(bm.outputs[0], b.inputs['Normal']); return m
def studio(k, z=0, behind=True, above=True):
    """What polished metal reflects: pale panels with dark gaps, lit by the lights of the kit. The camera does not see them."""
    m = plain('panel', (.92, .92, .92), 1.0); a = np.linspace(0, TAU, 9)[:-1]
    for i, t in enumerate(a):
        if not behind and np.sin(t) > .1: continue
        w, h, r = (.62, 1.5, 3.4) if i % 2 else (.42, 1.9, 3.4); c = np.array([np.cos(t), np.sin(t), 0]) * r * k; s = np.array([-np.sin(t), np.cos(t), 0]) * w * k; u = np.array([0, 0, h * k]); c[2] = z + .3 * k
        o = mesh('panel', np.array([c - s - u, c + s - u, c + s + u, c - s + u]), [[0, 1, 2, 3]], m, smooth=False); o.visible_camera = False; o.visible_shadow = False
    for zz, s in ((3.4 * k, 1.5 * k), (-2.6 * k, 2.0 * k))[0 if above else 1:]: o = mesh('panel', np.array([[-s, -s, zz], [s, -s, zz], [s, s, zz], [-s, s, zz]]) + [0, 0, z], [[0, 1, 2, 3]], m, smooth=False); o.visible_camera = False; o.visible_shadow = False

# ---- goldsmith's parts, all built flat (x right, y towards the back, z up) and then placed
def frame(at, out, up=(0, 0, 1)):
    """Matrix that turns a flat part so that its front (-y) looks along `out`"""
    o = np.asarray(out, float); o = o / np.linalg.norm(o); u = np.asarray(up, float); u = u - o * (u @ o); u /= np.linalg.norm(u); return np.stack([np.cross(u, o), -o, u], 1), np.asarray(at, float)
def put(part, fr, s=1.0): R, t = fr; return part[0] * s @ R.T + t, part[1], part[2] if len(part) > 2 else None
def cut_gem(a, b, h=.55, n=16):
    """Brilliant cut, half axes a and b, towards -y. Flat faces."""
    t = np.arange(n) / n * TAU; ring = lambda s, y, o=0: np.stack([np.cos(t + o) * a * s, np.full(n, y * min(a, b)), np.sin(t + o) * b * s], -1); st = np.pi / n
    V = np.concatenate([ring(.02, -h * .92), ring(.56, -h * .9), ring(.82, -h * .55, st), ring(1, -.05), ring(1, .05), ring(.62, .42, st), ring(.02, .8)]); F = grid_faces(7, n); F = np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]]); return V, F[:, ::-1], None
def cabochon(a, b, h=.7, n=40):
    t = np.arange(n) / n * TAU; p = np.linspace(.02, np.pi / 2, 14); V = np.concatenate([np.stack([np.cos(t) * a * np.sin(q), np.full(n, -np.cos(q) * h * min(a, b)), np.sin(t) * b * np.sin(q)], -1) for q in p] + [np.stack([np.cos(t) * a * .02, np.full(n, .2 * min(a, b)), np.sin(t) * b * .02], -1)]); return V, grid_faces(15, n)[:, ::-1], None
def bezel(a, b, r, claws=8, beads=0):
    """Gold setting around a stone: a rope of beads, a collar and claws"""
    t = np.arange(97) / 96 * TAU; out = [sweep(np.stack([np.cos(t) * (a + r * .5), np.full(97, .1 * min(a, b)), np.sin(t) * (b + r * .5)], -1), r, 12)]; c = [(np.cos(x), np.sin(x)) for x in np.arange(claws) / max(claws, 1) * TAU + .39]
    for x, z in c: q = np.linspace(0, 1, 7)[:, None]; out.append(sweep(np.array([x * (a + r * .6), 0, z * (b + r * .6)]) * (1 - q) + np.array([x * a * .84, -.40 * min(a, b), z * b * .84]) * q, r * np.array([.8, .75, .7, .68, .66, .6, .3]), 8))
    if beads: x = np.arange(beads) / beads * TAU; out.append(balls(np.stack([np.cos(x) * (a + r * 2.1), np.full(beads, .06 * min(a, b)), np.sin(x) * (b + r * 2.1)], -1), r * .72, 12))
    return join(out)
def foil(a, b): t = np.arange(24) / 24 * TAU; return np.concatenate([np.stack([np.cos(t) * a * s, np.full(24, y), np.sin(t) * b * s], -1) for s, y in ((1, .0), (.8, .7 * min(a, b)), (.01, .86 * min(a, b)))]), grid_faces(3, 24)[:, ::-1], None
class Smith:
    """Collects gold, pearls and stones, and makes one mesh of each"""
    def __init__(s, gold): s.m = dict(gold=gold, pearl=pearl_mat(), ruby=stone('ruby', (.62, .004, .012)), blue=stone('sapphire', (.01, .045, .55)), green=stone('emerald', (.004, .30, .09)), white=stone('diamond', (.95, .97, 1), 2.2), violet=stone('amethyst', (.24, .03, .5))); s.p = {}; s.f = {}
    def add(s, kind, part): s.p.setdefault(kind, []).append(part)
    def gem(s, kind, fr, a, b, r=.006, cab=False, claws=8, beads=0): s.add(kind, put(cabochon(a, b) if cab else cut_gem(a, b), fr)); s.add('gold', put(bezel(a, b, r, 0 if cab else claws, beads), fr)); s.f.setdefault(kind, []).append(put(foil(a, b), fr))
    def done(s):
        for k, p in s.p.items(): q = join(p); mesh(k, *q[:2], s.m[k], smooth=k not in ('ruby', 'blue', 'green', 'white', 'violet') or getattr(s, 'cab', False))
        for k, p in s.f.items(): q = join(p); c = s.m[k].node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value; mesh('base', *q[:2], plain('alas ' + k, [min(1, x ** .4 * 1.0 + .06) for x in c[:3]], .3, .7))
def scroll_tile(nu=360, nv=150, seed=0):
    """One repeat of a running scroll of leaves, 0..1. u 0..2.4, v -.5...5"""
    u, v = np.meshgrid(np.linspace(0, 2.4, nu, endpoint=False), np.linspace(-.5, .5, nv)); d = np.full(u.shape, 9.0); L = 2.4
    def dots(P, r):
        nonlocal d
        for (x, z), q in zip(P, np.broadcast_to(r, len(P))): dx = (u - x + L / 2) % L - L / 2; d = np.minimum(d, np.hypot(dx, v - z) - q)
    x = np.linspace(0, L, 130); dots(np.stack([x, .30 * np.sin(x / L * TAU)], -1), .028)
    for sg, c in ((1, .6), (-1, 1.8)):
        t = np.linspace(0, 1, 90); a = -np.pi * .15 + t * TAU * 1.35; r = .33 * (1 - t) ** .8 + .03; cx, cz = c, -.09 * sg; P = np.stack([cx - np.cos(a) * r * 1.15, cz + sg * -np.sin(a) * r], -1); dots(P, .026 * (1 - .5 * t)); dots(P[-1:], .055)
        for i in (12, 26, 40, 55): # small leaves on the outside of the curl
            w = P[i]; o = w - [cx, cz]; o = o / np.linalg.norm(o); tn = np.array([-o[1], o[0]]) * sg; s = np.linspace(0, 1, 9); dots(w + np.outer(s, o * .10 - tn * .10), .03 * np.sin(np.pi * np.clip(s + .12, 0, 1)) + .006)
        for k in range(5): b = k / 5 * TAU; dots([[cx + np.cos(b) * .07, cz + np.sin(b) * .07]], .026)
    return np.clip(.5 - d / .035, 0, 1)
def band_mesh(R, z0, z1, prof, tile, reps, amp, n=2400, m=150, inner=.02):
    """A ring with moulded profile prof(t) -> offset, engraved with a scroll between t .2 and .8"""
    a = np.arange(n) / n * TAU; t = np.linspace(0, 1, m); T, A = np.meshgrid(t, a, indexing='ij'); h = sample(tile, A / TAU * reps + .5 / tile.shape[1], np.clip((T - .18) / .64, .002, .995) * (1 - 1 / tile.shape[0])); on = ((T > .18) & (T < .82)); r = R + prof(T) + amp * (h - .3) * on; V = np.stack([r * np.cos(A), r * np.sin(A), z0 + (z1 - z0) * T], -1)
    inn = lambda q: np.stack([(R - inner) * np.cos(a), (R - inner) * np.sin(a), np.full(n, q)], -1)[None]; V = np.concatenate([inn(z0), V, inn(z1), inn(z0)]); return V.reshape(-1, 3), grid_faces(len(V), n), None
def bend(part, R, ang, lean=0.0, z0=0.0):
    """Flat part on the ring: x runs around it, -y is out"""
    V = part[0]; a = V[:, 0] / R + ang; r = R - V[:, 1] + lean * np.maximum(V[:, 2] - z0, 0); return np.stack([r * np.cos(a), r * np.sin(a), V[:, 2]], -1), part[1], None
def pattee(w, narrow=.26, arm=.98):
    """Cross with arms that widen: its outline, half width w"""
    P = []; t = np.linspace(0, 1, 14)
    for q in range(4):
        c, s = np.cos(q * np.pi / 2), np.sin(q * np.pi / 2); x = narrow * .5 + (.40) * t ** 2.2; y = narrow * .5 + (arm - narrow * .5) * t; pts = np.concatenate([np.stack([y, -x], -1), [[arm * 1.06, 0]], np.stack([y, x], -1)[::-1]]); P.append(pts @ np.array([[c, s], [-s, c]]))
    return np.concatenate(P) * w
def plate(outline, half, r, step, rim=.012, groove=.004, puff=0.0, lo=None, hi=None, tile=None, tsize=.2, amp=0.0):
    """A cast plate from an outline, with a raised rim and a sunk, engraved field"""
    o = np.asarray(outline); lo = np.r_[o.min(0) - 3 * step]; hi = np.r_[o.max(0) + 3 * step]; x = np.arange(lo[0], hi[0], step); z = np.arange(lo[1], hi[1], step); X, Z = np.meshgrid(x, z, indexing='ij'); d = poly(X, Z, o); h = half + puff * (1 - np.exp(np.minimum(d, 0) / (rim * 2.2))); h = h - groove * np.clip((-d - rim) / (step * 1.5), 0, 1)
    if tile is not None: h = h + amp * sample(tile, X / tsize, Z / tsize) * np.clip((-d - rim * 1.5) / (step * 2), 0, 1)
    y = np.arange(-h.max() - 3 * step, h.max() + 3 * step, step); F = slab(d[:, None, :], y[None, :, None], h[:, None, :], r); V, Q = nets(F, (lo[0], y[0], lo[1]), step); return V, Q, None
def lily(h, step=.004):
    """Fleur-de-lis, h high, foot at z 0"""
    X, Y, Z = box_grid((-.44 * h, -.13 * h, -.03 * h), (.44 * h, .13 * h, 1.04 * h), step); x, y, z = X / h, Y / h, Z / h; ax = np.abs(x)
    leaf = curve([(0, .30), (.05, .40), (.125, .60), (.10, .76), (.035, .92), (0, 1.0), (-.035, .92), (-.10, .76), (-.125, .60), (-.05, .40)], 60, True); d = poly(x[:, 0, :], z[:, 0, :], leaf)[:, None, :]; mid = slab(d, y, .035 + .055 * (1 - np.exp(np.minimum(d, 0) / .05)) - .012 * np.exp(-(ax / .012) ** 2), .03)
    side = curve([(.03, 0, .30), (.09, 0, .44), (.19, 0, .60), (.30, 0, .62), (.355, 0, .53), (.33, 0, .43), (.27, 0, .43)], 22); rr = np.interp(np.linspace(0, 1, 22), [0, .3, .55, .8, 1], [.032, .055, .062, .043, .030]); s = stroke(ax, y, z, side, rr, 1.15)
    vein = stroke(ax, y * 0, z, side[2:17], np.full(15, .004)); s = s + .010 * np.exp(-(np.maximum(vein, 0) / .010) ** 2)
    tail = curve([(.02, 0, .27), (.06, 0, .15), (.14, 0, .06), (.21, 0, .07), (.22, 0, .13)], 14); s2 = stroke(ax, y, z, tail, np.interp(np.linspace(0, 1, 14), [0, .5, 1], [.03, .04, .022]), 1.15); foot = stroke(x, y, z, [(0, 0, -.02), (0, 0, .12), (0, 0, .30)], [.075, .045, .03], 1.1)
    bar = stroke(x, y, z, [(-.115, 0, .285), (.115, 0, .285)], .042, .62); bar = np.minimum(bar, np.minimum(stroke(x, y, z, [(-.12, 0, .245), (.12, 0, .245)], .014, .5), stroke(x, y, z, [(-.12, 0, .325), (.12, 0, .325)], .014, .5)))
    f = np.minimum(np.minimum(smin(np.minimum(mid, s), s2, .02), foot), smin(bar, bar, .01)); V, Q = nets(f, (X[0, 0, 0], Y[0, 0, 0], Z[0, 0, 0]), step / 1.0) if False else nets(f, (-.44 * h, -.13 * h, -.03 * h), step); return V, Q, None

@scene('mahkotaemas', ratio=.96, size=1.42, cam=(0, -6, -.55), look=(0, 0, .09))
def _():
    studio(1.4); R = .47; s = Smith(metal('gold')); tile = scroll_tile(); turn = -np.pi / 2 + .20; z0, z1 = -.50, -.27; out = lambda a, up=0: np.array([np.cos(a), np.sin(a), up]); on = lambda a, r, z: np.array([r * np.cos(a), r * np.sin(a), z])
    prof = lambda t: .020 * np.exp(-((t - .045) / .045) ** 4) + .020 * np.exp(-((t - .955) / .045) ** 4) + .010 * (np.exp(-((t - .14) / .022) ** 2) + np.exp(-((t - .86) / .022) ** 2))
    s.add('gold', band_mesh(R, z0, z1, prof, tile, 12, .007)); g = np.random.default_rng(4)
    for z in (z0 - .004, z1 + .012): n = 84; a = np.arange(n) / n * TAU; s.add('pearl', balls(np.stack([np.cos(a) * (R + .006), np.sin(a) * (R + .006), np.full(n, z)], -1) + g.normal(0, .0008, (n, 3)), .0155 * g.uniform(.93, 1.06, n), 18))
    kinds = ['ruby', 'blue', 'ruby', 'green']; cr = plate(pattee(.135), .016, .008, .0035, .010, .004, .008, tile=tile, tsize=.13, amp=.004); li = lily(.27, .0036)
    for i in range(8):
        a = turn + i * TAU / 8; zc = (z0 + z1) / 2
        if i % 2 == 0:
            s.gem(kinds[i // 2 % 2], frame(on(a, R + .022, zc), out(a)), .052, .060, .007, beads=26); s.add('gold', bend((cr[0] + [0, 0, z1 + .175], cr[1]), R, a, .10, z1)); q = R + .016; s.gem(kinds[(i // 2 + 1) % 2], frame(on(a, q + .10 * .175 + .012, z1 + .175), out(a, -.1)), .034, .034, .005, beads=18)
            for dx, dz in ((-.098, 0), (.098, 0), (0, -.098)): b = a + dx / R; s.add('pearl', balls(on(b, R + .10 * (.175 + dz) + .022, z1 + .175 + dz), .019))
            s.add('gold', bend(join([sweep(np.array([[0, 0, z1], [0, 0, z1 + .02], [0, 0, z1 + .06]]), np.array([.045, .032, .024]), 20)]), R, a))
        else:
            s.gem('green', frame(on(a, R + .020, zc), out(a)), .036, .046, .006, beads=20); s.add('gold', bend((li[0] + [0, 0, z1 + .015], li[1]), R, a, .10, z1)); s.gem('ruby', frame(on(a, R + .055, z1 + .185), out(a, -.1)), .017, .026, .004, claws=6)
        b = a + TAU / 16
        for dx, dz in ((-.026, 0), (.026, 0), (0, -.030), (0, .030)): s.add('pearl', balls(on(b + dx / R, R + .020, zc + dz), .0175))
        s.gem('white', frame(on(b, R + .024, zc), out(b)), .011, .011, .003, claws=4)
    # four arches that meet under the globe
    top = .335; path = curve([(R + .012, z1 + .16), (R + .035, z1 + .32), (R - .02, z1 + .50), (R - .17, z1 + .635), (.13, top - .005), (.035, top - .035), (0, top - .035)], 150); d = np.gradient(path, axis=0); d /= np.linalg.norm(d, axis=1, keepdims=True); nn = np.stack([d[:, 1], -d[:, 0]], -1); L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]
    sec = np.array([(-1, -.6), (-1, .5), (-.93, .95), (-.80, 1.0), (-.70, .75), (-.62, .25), (-.3, .2), (.3, .2), (.62, .25), (.70, .75), (.80, 1.0), (.93, .95), (1, .5), (1, -.6)]); wide = np.interp(np.linspace(0, 1, 150), [0, .5, 1], [.044, .038, .026])
    for i in range(4):
        a = turn + i * TAU / 4; e, tn = out(a), np.array([-np.sin(a), np.cos(a), 0]); V = np.stack([path[:, None, 0:1] * e + [0, 0, 1] * path[:, None, 1:2] + (nn[:, None, 0:1] * e + [0, 0, 1] * nn[:, None, 1:2]) * sec[None, :, 1:2] * .014 + tn * sec[None, :, 0:1] * wide[:, None, None]], 0)[0]; s.add('gold', (V.reshape(-1, 3), grid_faces(150, len(sec))[:, ::-1], None))
        p = np.interp(np.arange(.10, L[-1] - .05, .0385), L, np.arange(150)); c = lambda j: np.interp(p, np.arange(150), j); w = c(wide); s.add('pearl', balls((c(path[:, 0]) + c(nn[:, 0]) * .013)[:, None] * e + (c(path[:, 1]) + c(nn[:, 1]) * .013)[:, None] * [0, 0, 1], w * .47))
        p = np.interp(np.arange(.10, L[-1] - .05, .016), L, np.arange(150)); c = lambda j: np.interp(p, np.arange(150), j)
        for sg in (-1, 1): s.add('gold', balls((c(path[:, 0]) + c(nn[:, 0]) * .008)[:, None] * e + (c(path[:, 1]) + c(nn[:, 1]) * .008)[:, None] * [0, 0, 1] + sg * tn * (c(wide) + .003)[:, None], .0062, 10))
    # globe and cross
    zg = top + .045; t = np.linspace(.02, np.pi - .02, 60); s.add('gold', lathe(np.stack([.082 * np.sin(t), zg - .082 * np.cos(t)], -1), 96)); s.add('gold', lathe([(.080, zg - .013), (.090, zg - .012), (.092, zg - .008), (.088, zg - .004), (.088, zg + .004), (.092, zg + .008), (.090, zg + .012), (.080, zg + .013)], 96)); a = np.linspace(0, np.pi, 40)
    for q in (0, np.pi / 2): s.add('gold', sweep(np.stack([np.cos(a) * .083 * np.cos(q + turn), np.cos(a) * .083 * np.sin(q + turn), zg + np.sin(a) * .083], -1), .0085, 12))
    a = np.arange(22) / 22 * TAU; s.add('pearl', balls(np.stack([np.cos(a) * .089, np.sin(a) * .089, np.full(22, zg)], -1), .0085, 14)); s.add('gold', lathe([(.001, zg + .07), (.030, zg + .074), (.034, zg + .082), (.022, zg + .092), (.016, zg + .102), (.022, zg + .11), (.001, zg + .118)], 48))
    c = plate(pattee(.105), .014, .008, .003, .008, .003, .007); fr = frame((0, 0, zg + .205), out(turn)); s.add('gold', put(c, fr)); s.gem('blue', frame((0, 0, zg + .205) + out(turn) * .020, out(turn)), .025, .025, .0045, beads=14); s.gem('blue', frame((0, 0, zg + .205) - out(turn) * .020, -out(turn)), .025, .025, .0045)
    for dx, dz in ((-.108, 0), (.108, 0), (0, .108)): s.add('pearl', balls(np.array([-np.sin(turn) * dx, np.cos(turn) * dx, zg + .205 + dz]), .0185))
    s.done()
    # velvet cap, four soft puffs between the arches
    n, m = 720, 260; a = np.arange(n) / n * TAU; t = np.linspace(0, 1, m); T, A = np.meshgrid(t, a, indexing='ij'); puff = np.abs(np.sin((A - turn) * 2)) ** .7; r = (R - .012) * np.cos(T * np.pi / 2) ** .62; z = z1 - .03 + (.50 + .035 * puff) * np.sin(T * np.pi / 2) ** 1.1 - .10 * np.exp(-(r / .09) ** 2); bulge = np.sin(T * np.pi) ** .8
    r = r * (1 + (.035 * puff - .02) * bulge); fold = fbm(np.stack([np.cos(A) * 9, np.sin(A) * 9, T * 1.1], -1), 3) - .5; soft = fbm(np.stack([r * np.cos(A) * 5, r * np.sin(A) * 5, z * 5], -1), 2) - .5; e = .040 * fold * (.35 + np.exp(-T * 7) + np.exp(-(1 - T) * 6) * .4) + .025 * soft; V = np.stack([(r + e * bulge ** .3) * np.cos(A), (r + e * bulge ** .3) * np.sin(A), z + e * T], -1); mesh('hat', V.reshape(-1, 3), grid_faces(m, n), velvet((.20, .004, .014)))

# ---- king's sceptre and orb
def spin(part, turn, at=(0, 0, 0)):
    from mathutils import Euler
    R = np.array(Euler(deg(*turn)).to_matrix()); return part[0] @ R.T + np.array(at), part[1], None
@scene('tongkatraja', ratio=.95, size=1.46, cam=(0, -6, .5), look=(.03, 0, .02))
def _():
    studio(1.4); s = Smith(metal('gold', ao=.025)); tile = scroll_tile(); R = .275; c = np.array([-.20, -.05, -.25]); t = np.linspace(.02, np.pi - .02, 160); G = np.random.default_rng(2)
    ball = lathe(np.stack([R * np.sin(t), -R * np.cos(t)], -1), 320); V = ball[0]; V = V * (1 + .006 * (fbm(V * 9, 3) - .5) + .0015 * (noise(V * 60) - .5))[:, None]; s.add('gold', (V + c, ball[1], None))
    prof = lambda t: .012 + .010 * np.exp(-((t - .06) / .06) ** 4) + .010 * np.exp(-((t - .94) / .06) ** 4); eq = band_mesh(R - .004, -.042, .042, prof, tile, 9, .006, 1800, 90); tilt = (9, 0, 0)
    s.add('gold', spin(eq, tilt, c)); half = spin(eq, (0, 90, 20)); keep = (half[0][half[1]][:, :, 2] > -.02).all(1); s.add('gold', spin((half[0], half[1][keep]), tilt, c))
    M = spin((np.eye(3), None), tilt)[0].T
    for i in range(16):
        a = i / 16 * TAU + .12; o = np.array([np.cos(a), np.sin(a), 0]); s.gem(['ruby', 'blue', 'green', 'blue'][i % 4], frame(M @ (o * (R + .014)) + c, M @ o, M @ [0, 0, 1]), .021 + .005 * (i % 2), .021, .004, claws=6, beads=14)
    for i in range(7):
        a = (i + 1) / 8 * np.pi; o = np.array([np.sin(np.pi * 20 / 180) * np.cos(a) , 0, 0]) * 0 + np.array([np.cos(a) * np.sin(np.radians(-20)) * -1, np.cos(a) * np.cos(np.radians(20)), np.sin(a)]); o = np.array([-np.cos(a) * np.sin(np.radians(20)), np.cos(a) * np.cos(np.radians(20)), np.sin(a)])
        if i != 3: s.gem(['green', 'ruby', 'blue'][i % 3], frame(M @ (o * (R + .014)) + c, M @ o, M @ [1, 0, .1]), .021, .021, .004, claws=6, beads=14)
    for zz in (-.051, .051): a = np.arange(96) / 96 * TAU; q = np.stack([np.cos(a) * (R + .002), np.sin(a) * (R + .002), np.full(96, zz)], -1); s.add('pearl', balls(q @ M.T + c, .0072, 14))
    top = c + M @ [0, 0, R + .012]; foot = lathe([(.001, -.02), (.060, -.012), (.064, 0), (.050, .012), (.030, .022), (.024, .036), (.036, .044), (.036, .054), (.022, .062), (.001, .066)], 64); s.add('gold', spin(foot, tilt, top)); pc = top + M @ [0, 0, .195]; fr = frame(pc, M @ [.10, -1, 0], M @ [0, 0, 1])
    s.add('gold', put(plate(pattee(.135), .016, .008, .003, .010, .004, .008, tile=tile, tsize=.12, amp=.004), fr)); s.gem('violet', frame(pc + fr[0] @ [0, -.024, 0], M @ [.10, -1, 0]), .036, .036, .005, beads=18)
    for x, z in ((-.139, 0), (.139, 0), (0, .139)): s.add('pearl', balls(pc + fr[0] @ [x, 0, z], .020))
    for q in range(4): a = q * np.pi / 2; s.gem('white', frame(pc + fr[0] @ [np.cos(a) * .088, -.021, np.sin(a) * .088], M @ [.10, -1, 0]), .011, .011, .003, claws=4)
    # the sceptre, built upright and then laid back
    k = Smith(s.m['gold']); k.m = s.m; T = (0, 39.5, 0); at = np.array([.02, .20, .0]); knob = lambda z, r, h: [(r * .62, z - h), (r * .9, z - h * .7), (r, z - h * .25), (r, z + h * .25), (r * .9, z + h * .7), (r * .62, z + h)]
    T_ = 1.22; rod = [(.001, -.86), (.030, -.855), (.044, -.83), (.044, -.81), (.030, -.785), (.018, -.775)] + knob(-.755, .030, .014) + [(.0175, -.735), (.0185, -.46)] + knob(-.44, .032, .016) + knob(-.40, .026, .010) + [(.0175, -.385), (.0175, .02)] + knob(.04, .026, .010) + knob(.08, .034, .018) + [(.0175, .105), (.0165, .37)] + knob(.39, .028, .010) + [(.024, .41), (.05, .44), (.056, .452), (.05, .462), (.02, .466), (.001, .468)]
    dense = np.concatenate([np.linspace(a, b, 6, endpoint=False) for a, b in zip(rod[:-1], rod[1:])] + [np.array(rod[-1:])]); v, f, _u = lathe(dense, 120); zz = v[:, 2]; tw = np.clip(np.minimum((zz + .73) / .02, (-.465 - zz) / .02), 0, 1) + np.clip(np.minimum((zz + .38) / .02, (.02 - zz) / .02), 0, 1) + np.clip(np.minimum((zz - .11) / .02, (.36 - zz) / .02), 0, 1); an = np.arctan2(v[:, 1], v[:, 0]); v[:, :2] *= (1 + .20 * tw * np.abs(np.sin(an * 3 + zz * 30)) - .03 * tw)[:, None]; v[:, :2] *= T_; k.add('gold', (v, f, None))
    for z, r in ((-.44, .041), (.08, .043)): a = np.arange(9) / 9 * TAU; k.add('pearl', balls(np.stack([np.cos(a) * r, np.sin(a) * r, np.full(9, z)], -1), .0085, 14))
    v = cabochon(.062, .080, 1.0); v2 = (v[0] * [1, -1, 1], v[1][:, ::-1], None); egg = np.array([0, 0, .56]); fl = np.array([np.sin(np.radians(-12)), -np.cos(np.radians(12)), 0]); fg = frame(egg, fl); k.add('ruby', put(join([cut_gem(.066, .086, .75, 16), (cut_gem(.066, .086, .75, 16)[0] * [1, -1, 1], cut_gem(.066, .086, .75, 16)[1][:, ::-1], None)]), fg)); 
    for q in range(6): a = q / 6 * TAU + .5; z = np.linspace(0, np.pi, 24); e = np.stack([np.cos(a) * np.sin(z) ** .8 * .078, np.sin(a) * np.sin(z) ** .8 * .078, -np.cos(z) * .096], -1); k.add('gold', sweep(e + egg, .0052 + .003 * np.cos(z) ** 2, 10)); k.add('pearl', balls(egg + [np.cos(a) * .086, np.sin(a) * .086, 0], .0085, 14))
    a = np.linspace(0, TAU, 80); k.add('gold', sweep(np.stack([np.cos(a) * .079, np.sin(a) * .079, 0 * a + .56], -1), .005, 10)); t = np.linspace(.05, np.pi - .05, 40); k.add('gold', lathe(np.stack([.036 * np.sin(t), .69 - .036 * np.cos(t)], -1), 64)); k.add('gold', lathe([(.034, .684), (.040, .686), (.040, .694), (.034, .696)], 64)); k.add('gold', lathe([(.001, .645), (.03, .650), (.034, .657), (.02, .664), (.001, .667)], 48))
    fr = frame((0, 0, .80), fl); k.add('gold', put(plate(pattee(.078), .011, .006, .0024, .006, .0025, .005), fr)); k.gem('blue', frame(np.array([0, 0, .80]) + fl * .015, fl), .020, .020, .0036, beads=12)
    for x, z in ((-.082, 0), (.082, 0), (0, .082)): k.add('pearl', balls(np.array([0, 0, .80]) + fr[0] @ [x, 0, z], .0125))
    for d, e in ((k.p, s.p), (k.f, s.f)):
        for key, p in d.items(): e.setdefault(key, []).extend(spin(q, T, at) for q in p)
    s.done()

# ---- cast bronze
def bronze(name='bronze', color=(.50, .23, .075), green=(.10, .22, .17), amount=.5, ao=.05):
    """Old bronze: brown-gold where hands touched it, green in the deep places"""
    m = metal(name, color, (.035, .018, .010), .26, .52, .6, ao, .35, 9, 1.8); n, l = m.node_tree.nodes, m.node_tree.links; out = n['Material Output'].inputs[0]; old = out.links[0].from_socket; d = n.new('ShaderNodeBsdfPrincipled'); d.inputs['Roughness'].default_value = .82; co = n.new('ShaderNodeTexCoord'); t = n.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value = 7; t.inputs['Detail'].default_value = 10; t.inputs['Roughness'].default_value = .68; l.new(co.outputs['Object'], t.inputs[0])
    mx = n.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.inputs[6].default_value = (*green, 1); mx.inputs[7].default_value = (*[c * .32 for c in green], 1); l.new(t.outputs[0], mx.inputs[0]); l.new(mx.outputs[2], d.inputs['Base Color']); a = n.new('ShaderNodeAmbientOcclusion'); a.inputs['Distance'].default_value = ao; x = n.new('ShaderNodeMath'); x.operation = 'MULTIPLY_ADD'; x.inputs[1].default_value = -1.7; l.new(a.outputs['AO'], x.inputs[0]); y = n.new('ShaderNodeMath'); y.operation = 'MULTIPLY_ADD'; y.inputs[1].default_value = 2.4; y.inputs[2].default_value = -.35 + amount * .6; l.new(t.outputs[0], y.inputs[0]); l.new(y.outputs[0], x.inputs[2]); x.use_clamp = True
    s = n.new('ShaderNodeMixShader'); l.new(x.outputs[0], s.inputs[0]); l.new(old, s.inputs[1]); l.new(d.outputs[0], s.inputs[2]); l.new(s.outputs[0], out); return m
def bar(X, Z, a, b, w, flare=1.5, end=.22):
    """A letter stroke from a to b whose ends widen"""
    a, b = np.asarray(a, float), np.asarray(b, float); d = b - a; L = np.hypot(*d); d /= L; t = np.linspace(0, L, 40); e = np.minimum(t, L - t) / end; ww = w * (1 + (flare - 1) * np.clip(1 - e, 0, 1) ** 2.2); nn = np.array([-d[1], d[0]]); return poly(X, Z, np.concatenate([a + t[:, None] * d + nn * ww[:, None], (a + t[:, None] * d - nn * ww[:, None])[::-1]]))
@scene('khirhoemas', ratio=1.0, size=1.42, cam=(-1.5, -5.6, .4), look=(0, 0, 0))
def _():
    studio(1.4); st = .005; X, Y, Z = box_grid((-.66, -.13, -.66), (.66, .11, .66), st); x, z = X[:, 0, :], Z[:, 0, :]; rr = np.hypot(x, z); an = np.arctan2(z, x); wear = (fbm(np.stack([x * 14, z * 14, 0 * x], -1), 4) - .5); fine = fbm(np.stack([x * 60, z * 60, 0 * x + 3], -1), 3) - .5
    d = np.minimum(bar(x, z, (-.335, -.415), (.415, .335), .044), bar(x, z, (-.415, .335), (.335, -.415), .044)); P = bar(x, z, (0, -.56), (0, .50), .050, 1.35); q = np.hypot((x - .060) / 1.14, z - .352); loop = np.maximum(np.abs(q - .106) - (.034 + .010 * np.clip(x / .2, -1, 1)), -(x + .02)); P = np.minimum(P, loop)
    zk = z; z = z + .085; A = np.minimum(np.minimum(bar(x, z, (-.455, -.145), (-.36, .125), .021, 1.0), bar(x, z, (-.36, .125), (-.265, -.145), .030, 1.0)), np.minimum(bar(x, z, (-.415, -.035), (-.36, -.085), .014, 1), bar(x, z, (-.36, -.085), (-.305, -.035), .014, 1))); A = np.minimum(A, np.minimum(bar(x, z, (-.497, -.145), (-.415, -.145), .013, 1), bar(x, z, (-.312, -.145), (-.218, -.145), .013, 1)))
    qx, qz = x - .36, z - .02; r2 = np.hypot(qx, qz * .92); O = np.maximum(np.abs(r2 - .092) - (.019 + .010 * np.abs(qx) / .092), -(qz + .085 - 0 * qx) * 1.0); O = np.minimum(O, np.minimum(bar(x, z, (.262, -.135), (.338, -.135), .017, 1), bar(x, z, (.382, -.135), (.458, -.135), .017, 1))); O = np.minimum(O, np.minimum(bar(x, z, (.318, -.135), (.312, -.055), .018, 1), bar(x, z, (.402, -.135), (.408, -.055), .018, 1)))
    # small bridges hold the two letters to the ring, as in a real casting
    H = lambda d, base, puff, w: base + puff * (1 - np.exp(np.minimum(d, 0) / w)) + .004 * wear + .0016 * fine; f = slab((d + .008 * wear)[:, None, :], Y, H(d, .030, .030, .030)[:, None, :], .010); f = smin(f, slab((P + .008 * wear)[:, None, :], Y + .012, H(P, .036, .034, .032)[:, None, :], .010), .010); f = np.minimum(f, slab((np.minimum(A, O) + .006 * wear)[:, None, :], Y, H(np.minimum(A, O), .024, .022, .018)[:, None, :], .008))
    pins = np.minimum(bar(x, z, (-.60, -.01), (-.385, -.01), .010, 1), np.minimum(bar(x, z, (.448, .02), (.60, .02), .010, 1), np.minimum(bar(x, z, (-.33, .02), (-.02, .02), .010, 1), bar(x, z, (.02, .02), (.275, .02), .010, 1)))); f = smin(f, slab(pins[:, None, :], Y - .012, .011, .008), .012)
    z = zk; ring = np.abs(rr - .572) - .062; bay = np.full(x.shape, 9.0) # laurel leaves on the ring, from the foot up on both sides
    side = np.sign(x + 1e-9); th = np.abs(np.arctan2(x, -z)); step = np.pi / 17
    for row, off in ((-.024, 0), (.024, .5)):
        k = np.round(th / step - off); u = (th - (k + off) * step) * .572; v = rr - .572 - row; c, s = np.cos(.42 * np.sign(row)), np.sin(.42 * np.sign(row)); uu, vv = u * c + v * s, -u * s + v * c; e = np.hypot(uu / .062, vv / (.021 * np.clip(1.25 - uu / .10, .5, 1.4))) - 1; bay = np.minimum(bay, e + .55 * np.exp(-(vv / .0045) ** 2) * (e < 0) * .5)
    h = .030 + .024 * np.sqrt(np.clip(-bay, 0, 1)) + .014 * np.exp(-((np.abs(rr - .572) - .054) / .007) ** 2) + .003 * wear + .0014 * fine; f = smin(f, slab((ring + .003 * wear)[:, None, :], Y, h[:, None, :], .008), .008)
    V, Q = nets(f, (-.66, -.13, -.66), st); mesh('chirho', V, Q, bronze(color=(.34, .165, .058), amount=.72, ao=.075))

# ---- Luther's rose
def enamel(name, color, dark, rough=.28, ao=.05, crack=.25, coat=.5, scale=9, chip=None):
    m, n, l = new_mat(name); b = n['Principled BSDF']; co = n.new('ShaderNodeTexCoord'); t = n.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value = scale; t.inputs['Detail'].default_value = 10; t.inputs['Roughness'].default_value = .65; l.new(co.outputs['Object'], t.inputs[0]); mx = n.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.inputs[6].default_value = (*[c * .62 for c in color], 1); mx.inputs[7].default_value = (*[min(1, c * 1.18) for c in color], 1); l.new(t.outputs[0], mx.inputs[0])
    c, _o = ao_dark(m, n, l, mx.outputs[2], dark, ao, 1.5); l.new(c, b.inputs['Base Color']); g = n.new('ShaderNodeMapRange'); g.inputs['From Min'].default_value = .3; g.inputs['From Max'].default_value = .7; g.inputs['To Min'].default_value = rough * .7; g.inputs['To Max'].default_value = min(1, rough * 1.7); l.new(t.outputs[0], g.inputs[0]); l.new(g.outputs[0], b.inputs['Roughness']); b.inputs['Coat Weight'].default_value = coat; b.inputs['Coat Roughness'].default_value = .12
    f = n.new('ShaderNodeTexNoise'); f.inputs['Scale'].default_value = scale * 5; f.inputs['Detail'].default_value = 8; l.new(co.outputs['Object'], f.inputs[0]); bm = n.new('ShaderNodeBump'); bm.inputs['Strength'].default_value = crack; bm.inputs['Distance'].default_value = .008; l.new(f.outputs[0], bm.inputs['Height']); l.new(bm.outputs[0], b.inputs['Normal']); return m
@scene('mawarluther', ratio=1.0, size=1.34, cam=(-1.1, -5.6, .55), look=(0, 0, 0))
def _():
    studio(1.4); st = .0042; gold = metal('gold', ao=.03); X, Y, Z = box_grid((-.60, -.20, -.60), (.60, .06, .60), st); lo = (-.60, -.20, -.60); x, z = X[:, 0, :], Z[:, 0, :]; rr = np.hypot(x, z); wear = fbm(np.stack([x * 12, z * 12, 0 * x], -1), 4) - .5; carve = fbm(np.stack([x * 45, z * 45, 0 * x + 3], -1), 3) - .5; make = lambda n, f, m: mesh(n, *nets(f, lo, st), m)
    # front surface as a height above the plate: f = max(outline, front, back)
    def relief(d, h, back, r=.010): top = -Y - h[:, None, :]; q, w = d[:, None, :] + r, np.maximum(top, Y - back) + r; return np.hypot(np.maximum(q, 0), np.maximum(w, 0)) + np.minimum(np.maximum(q, w), 0) - r
    make('blue', relief(rr - .505, .000 + .010 * np.cos(rr * 3) + .004 * wear + .002 * carve, .045), enamel('blue', (.012, .055, .235), (.004, .010, .035), .30, .06, .3, .6))
    a = np.arctan2(x, z); P5 = TAU / 5; k = np.round(a / P5); ph = a - k * P5; u, v = rr * np.sin(ph), rr * np.cos(ph) # one petal points up
    tt = curve([(0, .06), (.085, .16), (.185, .30), (.200, .385), (.135, .445), (.055, .447), (0, .418), (-.055, .447), (-.135, .445), (-.200, .385), (-.185, .30), (-.085, .16)], 90, True); d = poly(u, v, tt); edge = np.exp(np.minimum(d, 0) / .020); veins = np.cos(ph * 34 + 2.0 * np.sin(v * 11)) * np.clip((v - .20) / .1, 0, 1) * np.clip(-d / .03, 0, 1)
    h = .050 + .046 * np.exp(-((-d - .026) / .020) ** 2) * np.clip((v - .22) / .08, 0, 1) + .034 * np.exp(-(u / .035) ** 2) * np.clip((.42 - v) / .12, 0, 1) * np.clip((v - .24) / .08, 0, 1) - .034 * np.clip((.31 - v) / .09, 0, 1) - .012 * edge + .0035 * veins + .004 * wear + .0012 * carve + .010 * np.sin(k * 2.1); make('rose', relief(d, h, 0), enamel('ivory', (.80, .74, .62), (.16, .085, .035), .42, .07, .35, .25))
    # an inner row of five, half a turn further
    kk = np.round((a - P5 / 2) / P5); p2 = a - P5 / 2 - kk * P5; u2, v2 = rr * np.sin(p2), rr * np.cos(p2); leaf = curve([(0, .30), (.036, .40), (.030, .452), (0, .497), (-.030, .452), (-.036, .40)], 40, True); dl = poly(u2, v2, leaf); make('leaf', relief(dl, .038 + .022 * (1 - np.exp(np.minimum(dl, 0) / .012)) - .012 * np.exp(-(u2 / .004) ** 2) + .003 * wear, 0, .006), enamel('green', (.030, .115, .040), (.006, .020, .008), .34, .05, .3, .5))
    t = np.linspace(0, TAU, 120, endpoint=False); heart = np.stack([16 * np.sin(t) ** 3, 13 * np.cos(t) - 5 * np.cos(2 * t) - 2 * np.cos(3 * t) - np.cos(4 * t)], -1) / 17 * .205 + [0, .012]; dh = poly(x, z, heart); body = .085 + .075 * (1 - np.exp(np.minimum(dh, 0) / .075)) + .003 * wear + .0012 * carve
    make('heart', relief(dh, body, 0, .016), enamel('red', (.36, .010, .014), (.05, .002, .004), .24, .05, .22, .8)); rim = np.abs(dh - .010) - .0085; make('edge', relief(rim, .098 + .006 * wear, 0, .007), gold)
    smooth = .085 + .075 * (1 - np.exp(np.minimum(dh, 0) / .075)); c = np.minimum(bar(x, z, (0, -.128), (0, .140), .0195, 1.4, .06), bar(x, z, (-.092, .050), (.092, .050), .0195, 1.4, .05)); make('cross', relief(c, smooth + .022 + .010 * (1 - np.exp(np.minimum(c, 0) / .008)), 0, .005), metal('iron', (.030, .028, .028), (.004, .004, .004), .30, .5, .5, .02, .5, 20))
    s = Smith(gold); ring = lathe([(.500, .05), (.500, -.020), (.508, -.034), (.518, -.036), (.526, -.024), (.530, -.018), (.572, -.030), (.578, -.040), (.588, -.044), (.598, -.036), (.602, -.018), (.602, .05), (.500, .05)], 480); tl = scroll_tile(); dense = np.concatenate([np.linspace(p, q, 14, endpoint=False) for p, q in zip([(.530, -.018), (.572, -.030)][:1], [(.572, -.030)])]); a2 = np.arange(3000) / 3000 * TAU; T = np.linspace(0, 1, 70); TT, AA = np.meshgrid(T, a2, indexing='ij'); hh = sample(tl, AA / TAU * 22, np.clip(TT, .003, .99)); r = .529 + .044 * TT; yy = -.020 - .012 * TT - .0075 * hh
    flat = lambda p: (p[0][:, [0, 2, 1]] * [1, 1, 1], p[1], None); s.add('gold', flat(ring)); s.add('gold', (np.stack([r * np.cos(AA), yy, r * np.sin(AA)], -1).reshape(-1, 3), grid_faces(70, 3000), None)); q = np.arange(150) / 150 * TAU; s.add('gold', balls(np.stack([np.cos(q) * .511, np.full(150, -.036), np.sin(q) * .511], -1), .0095, 14)); s.done()

# ---- cloth, bread, cups
def drape(tag, V, F, uv, mat, solid, nx, ny, steps=(150, 60), thick=.006, grip=.55, bend=.25, slack=1.015, wave=.010, seed=0, gather=1.0, pleats=0):
    """Cloth that falls on a shape: solid(P) is the distance to it. Position based, first coarse, then fine. Kept in out/, so it runs once."""
    path = f'{OUT}/king_{tag}.npy'
    if os.path.exists(path): P = np.load(path)
    else:
        full = np.asarray(V, float).reshape(ny, nx, 3); w0 = np.linalg.norm(full[0, 1] - full[0, 0]) * slack; l0 = np.linalg.norm(full[1, 0] - full[0, 0]) * slack; mid = full.mean((0, 1)); side = full[0, -1] - full[0, 0]; q = np.linspace(-.5, .5, nx)[None, :, None]; full = full - side * q * (1 - gather); flat = np.stack([full[..., 0], full[..., 1], 0 * full[..., 0] + seed], -1); full = full + [0, 0, 1] * ((fbm(flat * 5, 3) - .5) * 2 * wave)[..., None] + [0, 0, 1] * (np.sin(q * pleats * TAU + 2.2 * np.linspace(0, 1, ny)[:, None, None] + 1.5 * np.sin(q * 7)) * (.16 * np.linalg.norm(side) * np.sqrt(max(0, 1 - gather ** 2)) / max(pleats, 1) * 2 if pleats else 0))
        def run(x, n, w, l, its, damp):
            old = x.copy(); D = np.hypot(w, l); S = [((0, 1), w, 1.0), ((1, 0), l, 1.0), ((1, 1), D, .5), ((1, -1), D, .5), ((0, 2), 2 * w, bend), ((2, 0), 2 * l, bend)]; H, W = x.shape[:2]
            for k in range(n):
                v = (x - old) * damp; m = np.linalg.norm(v, axis=-1, keepdims=True); v *= np.minimum(1, .02 / (m + 1e-9)); old = x.copy(); x = x + v - [0, 0, .0022]
                for it in range(its):
                    for (di, dj), L, st in S:
                        ax = 0 if di else 1; per = 2 * max(di, abs(dj))
                        for ph in (0, 1):
                            size = max(di, abs(dj)); idx = np.arange((H if ax == 0 else W) - size); idx = idx[(idx // size) % 2 == ph]
                            if ax == 0: ca = slice(max(0, -dj), W - max(0, dj)); cb = slice(max(0, dj), W - max(0, -dj)); A, B = np.ix_(idx, np.arange(W)[ca]), np.ix_(idx + di, np.arange(W)[cb])
                            else: A, B = np.ix_(np.arange(H), idx), np.ix_(np.arange(H), idx + dj)
                            a, b = x[A], x[B]; d = b - a; q = np.linalg.norm(d, axis=-1, keepdims=True) + 1e-9; c = d * (.5 * st * (1 - L / q)); x[A] = a + c; x[B] = b - c
                    if it % 3 == 2 or it == its - 1:
                        d = solid(x) - thick; hit = d < 0
                        if hit.any(): p = x[hit]; e = 1e-3; g = np.stack([solid(p + np.eye(3)[i] * e) - solid(p - np.eye(3)[i] * e) for i in range(3)], -1); g /= np.linalg.norm(g, axis=-1, keepdims=True) + 1e-9; p = p - g * d[hit][:, None]; mv = p - old[hit]; tn = mv - g * (mv * g).sum(-1, keepdims=True); x[hit] = p - tn * grip
            return x
        half = run(full[::2, ::2].copy(), steps[0], 2 * w0, 2 * l0, 24, .985); hy, hx = half.shape[:2]; yy, xx = np.meshgrid(np.minimum(np.arange(ny) / 2, hy - 1.001), np.minimum(np.arange(nx) / 2, hx - 1.001), indexing='ij'); i, j = yy.astype(int), xx.astype(int); fy, fx = (yy - i)[..., None], (xx - j)[..., None]
        P = run((half[i, j] * (1 - fx) + half[i, j + 1] * fx) * (1 - fy) + (half[i + 1, j] * (1 - fx) + half[i + 1, j + 1] * fx) * fy, steps[1], w0, l0, 20, .95).reshape(-1, 3); np.save(path, P)
    o = mesh('cloth', P, F, mat, uv); d = o.modifiers.new('t', 'SOLIDIFY'); d.thickness = thick; d.offset = 1; u = o.modifiers.new('s', 'SUBSURF'); u.levels = u.render_levels = 1; return o, P
def slab_shape(lo, hi, r=.012):
    c, h = (np.array(lo) + hi) / 2, (np.array(hi) - lo) / 2 - r
    def f(P): q = np.abs(P - c) - h; return np.linalg.norm(np.maximum(q, 0), axis=-1) + np.minimum(q.max(-1), 0) - r
    return f
def sheet(w, l, nx, ny, at, tile=3.0, turn=0):
    x, y = np.meshgrid(np.linspace(-w / 2, w / 2, nx), np.linspace(-l / 2, l / 2, ny)); c, s = np.cos(np.radians(turn)), np.sin(np.radians(turn)); V = np.stack([x * c - y * s, x * s + y * c, 0 * x + .0015 * rng.normal(size=x.shape)], -1).reshape(-1, 3) + at; return V, grid_faces(ny, nx, False), np.stack([x * tile, y * tile], -1).reshape(-1, 2)
def box(lo, hi, r=.0):
    x0, y0, z0 = lo; x1, y1, z1 = hi; V = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0), (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]; o = mesh('beam', V, [[0, 3, 2, 1], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]], smooth=False)
    if r: b = o.modifiers.new('b', 'BEVEL'); b.width = r; b.segments = 4; bpy.context.view_layer.objects.active = o; bpy.ops.object.modifier_apply(modifier='b')
    return o
def linen(bright=1.0, tint=(1, .90, .76), stripes=(), color=(.30, .05, .035)):
    """Unbleached linen. stripes: woven bands (from, to) along the cloth, in tiles"""
    m = pbr('rough_linen', '2k', sat=0, bright=bright, tint=tint, bump=2.2); n, l = m.node_tree.nodes, m.node_tree.links; b = n['Principled BSDF']; b.inputs['Sheen Weight'].default_value = .3; b.inputs['Specular IOR Level'].default_value = .2; b.inputs['Subsurface Weight'].default_value = .0; old = b.inputs['Base Color'].links[0].from_socket
    if stripes:
        co = n.new('ShaderNodeTexCoord'); sp = n.new('ShaderNodeSeparateXYZ'); l.new(co.outputs['UV'], sp.inputs[0]); tot = None
        for a, z in stripes: c = n.new('ShaderNodeMath'); c.operation = 'COMPARE'; c.inputs[1].default_value = (a + z) / 2; c.inputs[2].default_value = (z - a) / 2; l.new(sp.outputs[1], c.inputs[0]); q = c.outputs[0]; ad = n.new('ShaderNodeMath'); ad.operation = 'ADD'; ad.inputs[1].default_value = 0; l.new(q, ad.inputs[0]); (l.new(tot, ad.inputs[1]) if tot else None); tot = ad.outputs[0]
        x = n.new('ShaderNodeMix'); x.data_type = 'RGBA'; x.blend_type = 'MULTIPLY'; x.inputs[7].default_value = (*color, 1); l.new(tot, x.inputs[0]); l.new(old, x.inputs[6]); l.new(x.outputs[2], b.inputs['Base Color'])
    return m
def dark_wood(bright=.62): return pbr('rough_wood', '4k', sat=1.25, bright=bright, tint=(1, .74, .52), rough=.9)
def thin(part):
    """A beam with a quarter of its faces, for things further away"""
    V, u = part[0].reshape(-1, 360, 3)[::2, ::2], part[2].reshape(-1, 360, 2)[::2, ::2]; return V.reshape(-1, 3), grid_faces(V.shape[0], 180), u.reshape(-1, 2)
def planks(length, ys, w, thick, z, mat, seed=3):
    from scenes_good_friday import beam, place
    for i, y in enumerate(ys): p = place(thin(beam(length * (1 + .012 * ((i * 7) % 3 - 1)), thick, w * .985, seed + i)), (0, 90, 0), (.01 * ((i * 5) % 3 - 1), y, z - thick / 2)); mesh('plank', *p[:2], mat, p[2])
def vcol(o, C, rough=.82, sss=.05, bump=.55, scale=90):
    a = o.data.color_attributes.new('col', 'FLOAT_COLOR', 'POINT'); a.data.foreach_set('color', np.c_[C, np.ones(len(C))].astype(np.float32).ravel()); m, n, l = new_mat('shade'); b = n['Principled BSDF']; t = n.new('ShaderNodeAttribute'); t.attribute_name = 'col'; l.new(t.outputs[0], b.inputs['Base Color']); b.inputs['Roughness'].default_value = rough; b.inputs['Subsurface Weight'].default_value = sss; b.inputs['Subsurface Radius'].default_value = (.02, .011, .005)
    co = n.new('ShaderNodeTexCoord'); f = n.new('ShaderNodeTexNoise'); f.inputs['Scale'].default_value = scale; f.inputs['Detail'].default_value = 6; l.new(co.outputs['Object'], f.inputs[0]); bm = n.new('ShaderNodeBump'); bm.inputs['Strength'].default_value = bump; bm.inputs['Distance'].default_value = .004; l.new(f.outputs[0], bm.inputs['Height']); l.new(bm.outputs[0], b.inputs['Normal']); o.data.materials.append(m); return o
def soft_noise(ax, f, S, n=2, by=4):
    """Slow noise on a coarse grid, blown up again"""
    q = [np.linspace(a[0], a[-1], max(2, len(a) // by + 1)) for a in ax]; N = fbm(np.stack(np.meshgrid(*q, indexing='ij'), -1) * f + S, n)
    for i, a in enumerate(ax): t = np.interp(a, q[i], np.arange(len(q[i]))); j = np.minimum(t.astype(int), len(q[i]) - 2); w = (t - j).reshape([-1 if k == i else 1 for k in range(3)]); N = np.take(N, j, i) * (1 - w) + np.take(N, j + 1, i) * w
    return N
def loaf(**k):
    path = OUT + '/king_bread3_' + '_'.join(f'{a}{b}' for a, b in sorted(k.items())).replace(' ', '') + '.npz'
    if not os.path.exists(path):
        q = k.pop('grain', k.get('rx', .22) / .22); k = {a: (b / q if a in ('rx', 'ry', 'rz', 'step') else b) for a, b in k.items()}
        if k.get('torn'): k['torn'] = (*k['torn'][:2], k['torn'][2] / q)
        V, Q, C = bake(**k); V = V * q; np.savez(path, V=V.astype(np.float32), Q=Q.astype(np.int32), C=C.astype(np.float32))
    d = np.load(path); return d['V'], d['Q'], d['C']
def bake(rx=.22, ry=.20, rz=.125, seed=1, torn=None, step=.0036, slash=3):
    """Round country bread. torn: direction of the broken side, (nx, ny, offset). Returns verts, faces, colours."""
    g = np.random.default_rng(seed); X, Y, Z = box_grid((-rx * 1.12, -ry * 1.12, -rz * .75), (rx * 1.12, ry * 1.12, rz * 1.25), step); sh = X.shape; ax = (X[:, 0, 0], Y[0, :, 0], Z[0, 0, :]); S = seed * 11.3; low = soft_noise(ax, 7, S, 2, 8) - .5; mid = soft_noise(ax, 22, S, 3, 3) - .5; fine = np.zeros(sh)
    k = np.sqrt((X / rx) ** 2 + (Y / ry) ** 2 + (Z / rz) ** 2) + 1e-6; body = (k - 1) * np.minimum(rx, rz) * .95 + .045 * low; body = -smin(-body, Z + rz * .62 + .02 * low, .05); crackd = np.full(sh, 9.0, np.float32); a = g.uniform(-.5, .5)
    for i in range(slash): o = (i - (slash - 1) / 2) * rx * .55; u = X * np.cos(a) + Y * np.sin(a) - o + .16 * Y * Y / ry + .05 * low; crackd = np.minimum(crackd, np.abs(u) + np.maximum(np.abs(-X * np.sin(a) + Y * np.cos(a)) - ry * .72, 0))
    up = np.clip(Z / rz * 2.2, 0, 1) if slash else 0 * Z; groove = np.exp(-(crackd / (.013 + .010 * mid)) ** 2) * up; ear = np.exp(-((crackd - .024) / .008) ** 2) * up; near = np.abs(body) < .03; fine[near] = fbm(np.stack([X[near], Y[near], Z[near]], -1) * 55 + S, 3) - .5; f = body + .0095 * groove - .0028 * ear + .007 * mid + .0052 * fine; depth = -body
    if torn:
        nx, ny, off = torn; cut = X * nx + Y * ny - off + .055 * (soft_noise(ax, 9, S + 5, 3, 5) - .5) + .030 * mid; hit = np.abs(cut) < .02; cut[hit] += .0075 * (fbm(np.stack([X[hit], Y[hit], Z[hit]], -1) * 75 + S, 3) - .5); f = -smin(-f, -cut, .006); n = 9000; q = np.stack([g.uniform(-rx, rx, n), g.uniform(-ry, ry, n), g.uniform(-rz, rz, n)], -1); near = np.abs(q[:, 0] * nx + q[:, 1] * ny - off) < .036; q = q[near]; lo = np.array([X[0, 0, 0], Y[0, 0, 0], Z[0, 0, 0]])
        for c in q:
            r = .0016 + .0135 * g.random() ** 5.5; i0 = np.maximum(((c - r * 1.7 - lo) / step).astype(int), 0); i1 = ((c + r * 1.7 - lo) / step).astype(int) + 2; s = tuple(slice(a, b) for a, b in zip(i0, i1))
            if min(f[s].shape) == 0: continue
            d = np.sqrt(((X[s] - c[0]) / 1.35) ** 2 + ((Y[s] - c[1]) / 1.2) ** 2 + (Z[s] - c[2]) ** 2) - r; hole = np.maximum(-d, -(depth[s] - .014)); f[s] = np.maximum(f[s], np.where(depth[s] > .012, -d, f[s]))
    f = np.pad(f[1:-1, 1:-1, 1:-1], 1, constant_values=.02).astype(np.float32); V, Q = nets(f, (X[0, 0, 0], Y[0, 0, 0], Z[0, 0, 0]), step); lo = np.array([X[0, 0, 0], Y[0, 0, 0], Z[0, 0, 0]]); ix = tuple(np.clip(np.round((V - lo) / step).astype(int), 0, np.array(sh) - 1).T); dep, gr, e2 = depth[ix], groove[ix], ear[ix]
    v = fbm(V * 16 + S, 4)[:, None]; w = np.clip(V[:, 2:] / rz, -1, 1); dark, gold, pale = np.array([.115, .038, .011]), np.array([.36, .150, .040]), np.array([.60, .37, .16]); crust = dark + (gold - dark) * np.clip(1.6 * v - .35 - .35 * w, 0, 1); crust = crust * (1 - gr[:, None]) + pale * gr[:, None]; crust = crust * (1 - .6 * e2[:, None]) + dark * .6 * .6 * e2[:, None]
    flour = np.clip(fbm(V * [40, 40, 40] + 3, 3) * 2.6 - 1.35, 0, 1)[:, None] * np.clip(w + .35, 0, 1) * .75; crust = crust * (1 - flour) + np.array([.72, .62, .48]) * flour; crumb = np.array([.66, .49, .30]) * (.62 + .7 * v); t = np.clip((dep[:, None] - .010) / .012, 0, 1) if torn else 0 * v; return V, Q, np.clip(crust * (1 - t) + crumb * t, 0, 1)
def bread(at, turn=0, tip=0, **k): V, Q, C = loaf(**k); p = spin((V, Q), (tip, 0, turn), at); return vcol(mesh('bread', *p[:2]), C)
def crumbs(at, spread, n, seed=0, r=(.002, .007)):
    g = np.random.default_rng(seed); c = np.stack([at[0] + g.normal(0, spread[0], n), at[1] + g.normal(0, spread[1], n), np.full(n, at[2])], -1); V, F, _u = balls(c + [0, 0, .003], g.uniform(*r, n), 12); V = V + (fbm(V * 160, 2)[:, None] - .5) * .006 * [1, 1, .7]; C = np.repeat(np.where(g.random((n, 1)) < .5, [[.62, .42, .22]], [[.30, .13, .04]]), len(V) // n, 0); vcol(mesh('crumb', V, F), C)
def goblet(at, high, which=0, turn=0, sat=1.0, bright=1.0, wine=.80):
    """One of the scanned goblets, filled with red wine"""
    e = model('brass_goblets', '2k'); bpy.context.view_layer.update(); kids = sorted([o for o in bpy.data.objects if o.type == 'MESH' and o.parent == e], key=lambda o: o.name); o = kids[which % len(kids)]; M = np.array(o.matrix_world); V = np.empty(len(o.data.vertices) * 3, np.float32); o.data.vertices.foreach_get('co', V); V = V.reshape(-1, 3) @ M[:3, :3].T
    c = (V.min(0) + V.max(0)) / 2; V = V - [c[0], c[1], V[:, 2].min()]; V *= high / V[:, 2].max(); a = np.radians(turn); V = V @ np.array([[np.cos(a), np.sin(a), 0], [-np.sin(a), np.cos(a), 0], [0, 0, 1]]); o.parent = None; o.matrix_world = Matrix.Translation(at); o.data.vertices.foreach_set('co', V.astype(np.float32).ravel()); o.data.update()
    for k in kids:
        if k != o: bpy.data.objects.remove(k)
    for m in o.data.materials:
        n, l = m.node_tree.nodes, m.node_tree.links; s = n['Principled BSDF'].inputs['Base Color'] if 'Principled BSDF' in n else [x for x in n if x.type == 'BSDF_PRINCIPLED'][0].inputs['Base Color']
        if s.links and (sat != 1 or bright != 1): h = n.new('ShaderNodeHueSaturation'); h.inputs['Saturation'].default_value = sat; h.inputs['Value'].default_value = bright; src = s.links[0].from_socket; l.new(src, h.inputs['Color']); l.new(h.outputs[0], s)
    z = high * wine; q = V[np.abs(V[:, 2] - z) < high * .03]; r = np.percentile(np.hypot(q[:, 0], q[:, 1]), 20) * 1.01 if len(q) else high * .2; t = np.linspace(0, 1, 30); prof = np.stack([np.maximum(t, .004) * r, z + high * .010 * np.clip((t - .90) / .10, 0, 1) ** 2], -1); w = plain('grape', (.075, .002, .006), .03, coat=1.0); mesh('grape', *(lambda p: (p[0] + at, p[1]))(lathe(prof, 96)[:2]), w); return o
@scene('cawanroti', ratio=1.3, size=1.06, cam=(-.5, -6, 2.6), look=(0, 0, .120))
def _():
    studio(1.0); planks(1.20, (-.20, .02, .24), .22, .062, 0, dark_wood()); V, F, uv = sheet(.74, .60, 160, 134, (.03, -.105, .11), 7, 7); drape('tablecloth3', V, F, uv, linen(.95, stripes=((-1.88, -1.73), (-1.65, -1.61))), slab_shape((-.62, -.318, -.08), (.62, .36, .008)), 160, 134, thick=.004, wave=.022, gather=.93, pleats=5)
    goblet((-.25, -.02, .018), .50, 1, 30, .30, 1.1, .93); bread((.27, .14, .092), 65, seed=1, slash=2); bread((.14, -.13, .090), 0, 6, seed=2, rx=.19, ry=.18, rz=.115, torn=(-.42, -.90, .015), step=.0026); bread((-.02, -.24, .042), 40, 0, seed=5, rx=.075, ry=.06, rz=.05, torn=(.3, -.95, .005), step=.0016, slash=0, grain=1); crumbs((.10, -.27, .017), (.10, .025), 46)

# ---- fire
def flame_picture(path, w=220, h=440):
    """A candle flame: bright core, orange edge, blue foot and a soft glow around it"""
    from PIL import Image
    if os.path.exists(path): return path
    x, z = np.meshgrid(np.linspace(-.5, .5, w), np.linspace(1.42, -.30, h)); x = x * .86; x = x - .020 * np.sin(z * 5) * np.clip(z, 0, 1); t = np.clip(z, 0, 1); half = .155 * np.sin(np.pi * t ** .60) ** .85 * (1 - .30 * t) + 1e-3; q = np.abs(x) / half; q = np.where((z > 0) & (z < 1), q, 9); body = np.clip((1 - q) / .42, 0, 1); body = body * body * (3 - 2 * body); core = np.clip(1 - q / .72, 0, 1) ** .6 * np.clip((z - .10) / .22, 0, 1) * np.clip((1.02 - z) / .45, 0, 1); foot = np.clip(1 - z / .17, 0, 1) * body; dark = np.exp(-(x / .035) ** 2 - ((z - .10) / .09) ** 2)
    c = np.array([1, .42, .07]) * (1 - core[..., None]) + np.array([1, .80, .42]) * core[..., None]; c = c * (1 - .85 * foot[..., None]) + np.array([.16, .26, .95]) * .8 * .85 * foot[..., None]; g = np.exp(-np.hypot(x / .17, (z - .48) / .36) ** 1.5) * .26; e = np.minimum(np.minimum(.43 - np.abs(x), 1.40 - z), z + .28); g = g * np.clip(e / .12, 0, 1); al = body * (.35 + .65 * np.clip(z / .22, 0, 1)) * (1 - .45 * dark); c = np.where((al > g)[..., None], c, c * np.clip(al / (g + 1e-6), 0, 1)[..., None] + np.array([1, .40, .09]) * (1 - np.clip(al / (g + 1e-6), 0, 1))[..., None]); Image.fromarray((np.dstack([np.clip(c, 0, 1) ** (1 / 2.2), np.clip(al + g * (1 - al), 0, 1)]) * 255 + .5).astype(np.uint8), 'RGBA').save(path); return path
def light_card(path, corners, uv, power):
    """A picture that gives light, cut out by its alpha"""
    m, n, l = new_mat('fire'); t = n.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(path, check_existing=True); t.image.alpha_mode = 'CHANNEL_PACKED'; t.extension = 'CLIP'; e = n.new('ShaderNodeEmission'); tr = n.new('ShaderNodeBsdfTransparent'); x = n.new('ShaderNodeMixShader'); l.new(t.outputs[0], e.inputs[0]); l.new(t.outputs[1], x.inputs[0]); l.new(tr.outputs[0], x.inputs[1]); l.new(e.outputs[0], x.inputs[2]); l.new(x.outputs[0], n['Material Output'].inputs[0]); GLOW.append((e.inputs[1], power)); o = mesh('fire', corners, [[0, 1, 2, 3]], m, uv, False); o.visible_shadow = o.visible_diffuse = False; return o
def flame(at, h, lean=0.0, power=3.0, color=(1, .52, .16), flip=1):
    """A small still flame with its own light, foot at `at`"""
    a = np.asarray(at, float) + [0, -.004, 0]; w = h * .43; z0, z1 = -.30 * h, 1.42 * h; s = lean * .12 * h; light_card(flame_picture(OUT + '/king_flame.png'), [a + [-w - s, 0, z0], a + [w - s, 0, z0], a + [w + s * 3, 0, z1], a + [-w + s * 3, 0, z1]], [(0, 0), (1, 0), (1, 1), (0, 1)] if flip > 0 else [(1, 0), (0, 0), (0, 1), (1, 1)], 60.0); o = lamp((at[0], at[1] - .1 * h, at[2] + h * .5), power, h * .2, color); o.visible_camera = False
_lamp = {}
def oil_lamp(at, s, turn, mat, lit=True, power=.5):
    """Small clay lamp: round body, spout, ring handle, a hole to fill it"""
    if 'v' not in _lamp:
        X, Y, Z = box_grid((-.62, -.44, -.03), (.92, .44, .52), .011); P = np.stack([X, Y, Z], -1); r = np.hypot(X, Y); w = fbm(P * 4, 2) - .5; b = (np.sqrt((X / .40) ** 2 + (Y / .40) ** 2 + ((Z - .16) / .165) ** 2) - 1) * .16; f = smin(b, stroke(X, Y, Z, curve([(.22, 0, .15), (.45, 0, .17), (.66, 0, .215), (.74, 0, .225)], 10), np.linspace(.13, .088, 10), 1.0), .06); a = np.linspace(0, TAU, 22); f = smin(f, stroke(X, Y, Z, np.stack([-.44 + .095 * np.cos(a), 0 * a, .215 + .105 * np.sin(a)], -1), .034, .8), .025)
        f = smin(f, np.hypot(np.hypot(X, Y) - .27, Z - .305) - .013, .012); f = smin(f, np.hypot(np.hypot(X, Y) - .15, Z - .300) - .016, .014); f = np.maximum(f, .022 - Z); f = -smin(-f, np.maximum(r - .098, -(Z - .12)) * 1.0, .012); f = -smin(-f, stroke(X, Y, Z, [(.735, 0, .20), (.745, 0, .36)], .044), .01); f = f + .012 * w + .003 * (fbm(P * 30, 2) - .5) - .002 * np.cos(np.arctan2(Y, X) * 18) * np.exp(-((r - .22) / .03) ** 2) * (Z > .2)
        _lamp['v'] = nets(np.pad(f[1:-1, 1:-1, 1:-1], 1, constant_values=.02).astype(np.float32), (-.62, -.44, -.03), .011)
    V, F = _lamp['v']; mesh('lamp', *spin((V * s, F), (0, 0, turn), at)[:2], mat); a = np.radians(turn); q = np.array([np.cos(a), np.sin(a), 0]) * .74 * s + at; mesh('wick', *sweep(q + np.array([[-.05 * np.cos(a), -.05 * np.sin(a), .20], [0, 0, .25], [0, 0, .335]]) * s, .020 * s, 8)[:2], plain('wick', (.03, .02, .015), .95))
    if lit: flame(q + np.array([0, 0, .27]) * s, .72 * s, .5 * (-1) ** int(at[0] * 100), power, flip=1 if at[0] < 0 else -1)
def clay(tint=(1, 1, 1), bright=.8, box=3.0): return pbr('clay_plaster', '2k', box=box, tint=tint, bright=bright, sat=1.0, bump=.5)
def pot(prof, at, s, mat, wob=.02, seed=0, ribs=.004, handle=None):
    p = curve(np.asarray(prof, float), 220); L = np.linspace(0, 1, 220); p = p + np.stack([ribs * np.sin(L * 150) * (p[:, 0] > .05), 0 * L], -1); V, F, _u = lathe(p, 200, wob, seed); parts = [(V, F[:, ::-1], _u)]
    if handle is not None: h = curve(handle, 40); parts.append(sweep(h, np.interp(np.linspace(0, 1, 40), [0, .5, 1], [.045, .034, .045]), 16, .05))
    v, f, _u = join(parts); return mesh('pottery', v * s + at, f, mat)
CUP = [(.01, .03), (.20, .03), (.36, .16), (.42, .42), (.43, .62), (.455, .64), (.47, .62), (.465, .42), (.40, .12), (.27, .01), (.24, 0), (.01, 0)]
BOWL = [(.01, .05), (.25, .06), (.45, .19), (.54, .36), (.57, .37), (.58, .35), (.49, .14), (.30, .03), (.27, 0), (.01, 0)]
JUG = [(.01, .03), (.22, .04), (.36, .25), (.38, .48), (.27, .74), (.155, .92), (.150, 1.02), (.205, 1.12), (.225, 1.12), (.23, 1.09), (.18, 1.0), (.185, .92), (.30, .74), (.41, .48), (.39, .22), (.25, .0), (.01, 0)]
PLATE = [(.01, .03), (.35, .035), (.62, .09), (.70, .115), (.72, .10), (.63, .06), (.40, 0), (.01, 0)]
@scene('mejaperjamuan', ratio=16 / 9, high=900, size=1.0, cam=(0, -6, 1.45), look=(0, 0, .36))
def _():
    top = .115; g = np.random.default_rng(8); wood = dark_wood(.5); planks(1.68, (-.23, -.075, .08, .235), .155, .048, top, wood, 11)
    from scenes_good_friday import beam, place
    for x in (-.66, .66):
        for y in (-.22, .22): p = place(thin(beam(.52, .062, .062, int(x * 9 + y * 20) + 30, tile=.3)), at=(x, y, -.20)); mesh('foot', *p[:2], wood, p[2])
    for y in (-.25, .25): p = place(thin(beam(1.46, .055, .03, 41, tile=.3)), (0, 90, 0), (0, y, top - .078)); mesh('bar', *p[:2], wood, p[2])
    V, F, uv = sheet(1.18, .50, 260, 112, (0, -.13, top + .036), 8, 0); drape('tablecloth4', V, F, uv, linen(.8, stripes=((-1.86, -1.72), (-1.64, -1.60))), slab_shape((-.84, -.318, top - .05), (.84, .312, top + .016), .008), 260, 112, (120, 50), .004, wave=.007, gather=.985, pleats=9); z = top + .019; low = lambda x: z - .011 * (abs(x) > .6); terra = clay((1, .62, .42), .62); dark = clay((.55, .40, .32), .5); cream = clay((1, .80, .62), .85)
    goblet((0, .02, z), .235, 2, 40, .55, 1.0); bread((-.155, -.10, z + .041), 10, seed=1, rx=.105, ry=.095, rz=.060, step=.0021); bread((.15, -.125, z + .040), -8, 4, seed=2, rx=.10, ry=.09, rz=.058, torn=(.30, -.95, .012), step=.0018); bread((.225, .06, z + .040), 60, seed=4, rx=.10, ry=.09, rz=.058, step=.0022); crumbs((.12, -.215, z), (.05, .012), 22, 3, (.001, .0035))
    for i, (x, y, s) in enumerate([(-.30, -.16, .085), (.335, -.17, .085), (-.47, .02, .082), (.52, -.05, .085), (-.64, -.13, .085), (.69, -.15, .08)]): pot(CUP, (x, y, low(x)), s, (terra, dark)[i % 2], .05, i); V, F, _u = lathe([(.0005, .0), (.415, .0), (.42, .02)], 60); mesh('filling', V * s + [x, y, low(x) + .46 * s], F, plain('grape', (.075, .002, .006), .04, coat=1.0))
    pot(JUG, (-.60, .12, low(9)), .235, terra, .02, 3, .003, [(.21, 0, 1.02), (.42, 0, 1.06), (.56, 0, .84), (.40, 0, .56)]); pot(JUG, (.60, .13, low(9)), .20, dark, .02, 5, .003, [(-.21, 0, 1.02), (-.42, 0, 1.06), (-.56, 0, .84), (-.40, 0, .56)])
    for x, y, s, m in ((-.42, -.17, .135, cream), (.44, .10, .14, terra)):
        pot(BOWL, (x, y, z), s, m, .03, int(x * 50)); n = 26; a, r = g.uniform(0, TAU, n), .34 * np.sqrt(g.random(n)); c = np.stack([x + r * np.cos(a) * s, y + r * np.sin(a) * s, z + s * (.25 + .13 * g.random(n) + .10 * (1 - r / .34))], -1); V, F, _u = balls(c, .013, 18); k = len(V) // n; T = np.repeat(g.normal(size=(n, 3)), k, 0); T /= np.linalg.norm(T, axis=1, keepdims=True); d = V - np.repeat(c, k, 0); V = V + T * (d * T).sum(1)[:, None] * .38; C = np.repeat(np.array([[.05, .045, .012], [.022, .010, .014], [.10, .085, .020]])[g.integers(0, 3, n)], k, 0); vcol(mesh('olive', V, F), C, .22, .05, .1)
    pot(PLATE, (.46, -.19, z), .10, cream, .03, 9); bread((.46, -.19, z + .026), 0, seed=6, rx=.055, ry=.05, rz=.028, step=.0014, slash=0)
    for x, y, t in ((-.235, .12, -60), (.36, .15, -115), (-.55, -.20, -70), (.60, -.20, -110)): oil_lamp((x, y, low(x)), .125, t, terra if x < 0 else dark, True, .55)

# ---- the open Bible
def page_picture(path, seed, w=1100, h=1500):
    """Two columns of fine lines that look like old print and cannot be read"""
    from PIL import Image, ImageDraw, ImageFilter
    if os.path.exists(path): return path
    g = np.random.default_rng(seed); y, x = np.mgrid[0:h, 0:w]; p = np.stack([x / 170, y / 170, 0 * x + seed], -1); age = fbm(p, 5); edge = np.minimum(np.minimum(x, w - x) / w, np.minimum(y, h - y) / h); a = np.array([226, 204, 160]) * (1 - .20 * age[..., None]) * (1 - .30 * np.exp(-edge / .035)[..., None] * (.4 + age[..., None])); im = Image.fromarray(a.clip(0, 255).astype(np.uint8)); ink = Image.new('L', (w, h), 0); red = Image.new('L', (w, h), 0); d, r = ImageDraw.Draw(ink), ImageDraw.Draw(red); lh = 19
    d.rectangle((300, 82, 800, 85), fill=150); d.rectangle((300, 92, 800, 93), fill=120)
    for c in range(2):
        x0 = 115 + c * 455; x1 = x0 + 415; yy = 125; k = 0
        while yy < h - 120:
            x = x0; big = k % 17 == 0
            if big: r.rectangle((x0, yy, x0 + 62, yy + lh * 3 - 6), outline=230, width=3); r.ellipse((x0 + 14, yy + 8, x0 + 48, yy + lh * 3 - 14), outline=240, width=8); r.line((x0 + 8, yy + 44, x0 + 54, yy + 8), fill=200, width=3)
            if k % 17 < 3: x = x0 + 74
            end = x1 - (g.integers(60, 260) if k % 17 == 16 else 0)
            while x < end - 14:
                n = g.integers(2, 9)
                for _ in range(n):
                    if x > end - 6: break
                    t = g.integers(0, 5); up = -4 if t == 0 else 0; dn = 4 if t == 1 else 0; d.line((x, yy + 3 + up, x, yy + 11 + dn), fill=int(g.integers(190, 250)), width=2)
                    if t != 2: d.line((x, yy + (3 if t % 2 else 10), x + 4, yy + (4 if t % 2 else 11)), fill=170, width=1)
                    x += 5 if t < 3 else 6
                x += 6
            yy += lh; k += 1
        if c == 0: d.line((x1 + 20, 125, x1 + 20, h - 125), fill=70, width=1)
    for mask, col in ((ink, (38, 24, 15)), (red, (120, 22, 14))): im.paste(Image.new('RGB', (w, h), col), (0, 0), mask.filter(ImageFilter.GaussianBlur(.5)))
    im.save(path, quality=93); return path
def picture_mat(path, rough=.8, sss=.0, trans=0.0):
    m, n, l = new_mat('picture'); b = n['Principled BSDF']; t = n.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(path, check_existing=True); l.new(t.outputs[0], b.inputs['Base Color']); b.inputs['Roughness'].default_value = rough; b.inputs['Specular IOR Level'].default_value = .25; co = n.new('ShaderNodeTexCoord'); f = n.new('ShaderNodeTexNoise'); f.inputs['Scale'].default_value = 26; f.inputs['Detail'].default_value = 7; l.new(co.outputs['Object'], f.inputs[0]); bm = n.new('ShaderNodeBump'); bm.inputs['Strength'].default_value = .28; bm.inputs['Distance'].default_value = .006; l.new(f.outputs[0], bm.inputs['Height']); l.new(bm.outputs[0], b.inputs['Normal']); return m
@scene('alkitabtua', ratio=1.56, size=1.08, cam=(.38, -6, 4.3), look=(.09, 0, .10))
def _():
    W, H, D = .50, .70, .105; pages = [picture_mat(page_picture(f'{OUT}/king_page{i}.jpg', i + 3)) for i in (0, 1)]; paper = plain('paper edge', (.52, .38, .20), .9, noise_scale=30, color2=(.25, .15, .07)); nx, ny = 150, 170
    def shape(x, t, lift=0): # height of the page over its width: deep in the middle, a soft hill, then down to the edge
        u = x / W; return .022 + (D + lift) * (np.clip(u / .17, 0, 1) ** .55) * (1 - .30 * np.clip((u - .17) / .83, 0, 1) ** 1.6) + .004 * np.sin(u * 7 + t * 3)
    for sg in (-1, 1):
        x, t = np.meshgrid(np.linspace(.002, 1, nx), np.linspace(0, 1, ny)); wav = fbm(np.stack([x * 2.2, t * 2.6, 0 * x + sg * 7], -1), 3) - .5; X = x * W; Z = shape(X, t) + .014 * wav * x + .012 * x ** 5 * np.cos(t * np.pi * 2 + sg); V = np.stack([sg * X, (t - .5) * H + .004 * wav, Z], -1).reshape(-1, 3); uv = np.stack([x if sg > 0 else 1 - x, t], -1).reshape(-1, 2); F = grid_faces(ny, nx, False); mesh('page', V, F if sg > 0 else F[:, ::-1], pages[sg > 0], uv)
        # the block below: many thin leaves, a few stand out
        m = 90; q = np.linspace(0, 1, m); g = np.random.default_rng(5 + sg); jit = np.repeat(g.normal(0, .0022, m // 2 + 1), 2)[:m]
        for kind in range(3):
            if kind == 0: s = np.linspace(0, 1, 170); base = np.stack([np.full(170, W), (s - .5) * H], -1); zt = Z[np.clip((s * (ny - 1)).astype(int), 0, ny - 1), -1]
            else: s = np.linspace(.002, 1, 150); base = np.stack([s * W, np.full(150, (-.5 if kind == 1 else .5) * H)], -1); zt = Z[0 if kind == 1 else -1]
            nn = np.array([[1, 0], [0, -1], [0, 1]])[kind]; bow = .018 * q * (1 - q) * 4 if kind == 0 else 0 * q; B = np.stack([base[None, :, 0] + nn[0] * (jit[:, None] - bow[:, None] * 0 - .012 * (1 - q[:, None]) * (kind == 0)), base[None, :, 1] + nn[1] * jit[:, None], .020 + (zt[None] - .020) * q[:, None] - .0004], -1); B = B + (fbm(B * [30, 30, 90], 2)[..., None] - .5) * .0015; B[..., 0] *= sg; mesh('sheet', B.reshape(-1, 3), grid_faces(m, len(s), False), paper)
    # loose leaves that curl up
    for sg, up, i in ((1, .10, 0), (-1, .055, 1), (1, .045, 0)):
        x, t = np.meshgrid(np.linspace(.002, 1, 90), np.linspace(0, 1, 90)); X = x * W * (1 - .16 * up / .1); Z = shape(X, t) + .004 + up * x ** 1.8 * (1 + .35 * np.sin(t * 2.4 + sg)) + .010 * (fbm(np.stack([x * 3, t * 3, 0 * x + up * 90], -1), 2) - .5); o = mesh('loose', np.stack([sg * X, (t - .5) * H * .995, Z], -1).reshape(-1, 3), grid_faces(90, 90, False) if sg > 0 else grid_faces(90, 90, False)[:, ::-1], pages[sg > 0], np.stack([x if sg > 0 else 1 - x, t], -1).reshape(-1, 2)); d = o.modifiers.new('t', 'SOLIDIFY'); d.thickness = .0012
    lea = pbr('brown_leather', '2k', box=2.2, bright=.42, tint=(1, .62, .42), sat=1.1, rough=.85, bump=1.0); st = .006; X, Y, Z = box_grid((-.60, -.43, -.05), (.60, .43, .05), st); d = np.maximum(np.abs(X) - .555, np.abs(Y) - .392); w = fbm(np.stack([X * 16, Y * 16, Z * 16], -1), 3) - .5; f = np.maximum(d + .02 * np.maximum(w - .10, 0), np.abs(Z - .010 * np.abs(X / .55) ** 2) - .013); f = np.minimum(f + 0, np.hypot(np.maximum(np.abs(Y) - .37, 0), np.hypot(X, Z + .004)) - .026) + .003 * w; mesh('cover', *nets(f, (-.60, -.43, -.05), st), lea)
    s = Smith(metal('brass', (.72, .44, .15), (.05, .022, .008), .28, .5, .6, .03, .3))
    for sx in (-1, 1):
        for sy in (-1, 1): c = plate(np.array([(0, 0), (.10, 0), (.085, .03), (.05, .045), (.045, .05), (.03, .085), (0, .10)]) * [1, 1], .005, .003, .0022, .006, .0015); V = c[0]; s.add('gold', (np.stack([sx * (.566 - V[:, 0]), sy * (.403 - V[:, 2]), .014 - V[:, 1]], -1), c[1] if sx * sy > 0 else c[1][:, ::-1], None))
    s.done(); p = curve([(.012, .30, .10), (.016, 0, .072), (.020, -.32, .075), (.030, -.372, .050), (.055, -.44, .008), (.075, -.52, .000)], 90); r = np.array([1.0, .08, 0]); V = np.stack([p - r * .013, p + r * .013 + [0, 0, .002]], 1).reshape(-1, 3); o = mesh('ribbon', V, grid_faces(90, 2, False), plain('ribbon', (.22, .008, .012), .5, sheen=.6)); q = o.modifiers.new('t', 'SOLIDIFY'); q.thickness = .0022
    # candle
    at = np.array([.70, .20, -.012]); br = metal('brass', (.72, .42, .14), (.05, .022, .008), .22, .48, .55, .04, .2); hold = curve([(.004, .018), (.075, .014), (.108, .026), (.114, .034), (.118, .030), (.110, .016), (.080, .0), (.004, 0)], 90); mesh('plate', *(lambda p: (p[0] + at, p[1][:, ::-1]))(lathe(hold, 160)[:2]), br); mesh('socket', *(lambda p: (p[0] + at, p[1]))(lathe([(.030, .012), (.034, .03), (.040, .045), (.044, .075), (.047, .078), (.047, .072), (.050, .08), (.046, .086), (.041, .084), (.040, .05)], 120)[:2]), br); a = np.linspace(-2.3, 2.3, 40); mesh('grip', *sweep(np.stack([at[0] + .150 + .042 * np.cos(a + np.pi), np.full(40, at[1]) , at[2] + .034 + .036 * np.sin(a + np.pi)], -1), .007, 12)[:2], br)
    n = 200; a = np.arange(n) / n * TAU; tz = np.linspace(0, 1, 160); T, A = np.meshgrid(tz, a, indexing='ij'); hi = .30; drip = np.clip(fbm(np.stack([np.cos(A) * 3.2, np.sin(A) * 3.2, T * .9], -1), 3) - .52, 0, 1) * np.clip(T * 3 - .3, 0, 1); r = .0385 * (1 - .05 * T) + .055 * drip; z = .05 + hi * T + .012 * np.cos(A - 1) * T ** 6; ins = [np.stack([r[-1] * k * np.cos(a), r[-1] * k * np.sin(a), z[-1] - dz], -1) for k, dz in ((.86, .002), (.70, .016), (.3, .024), (.02, .024))]; V = np.concatenate([np.stack([r * np.cos(A), r * np.sin(A), z], -1), np.stack(ins)]); wax = plain('candle', (.80, .66, .42), .42, sss=.6); wax.node_tree.nodes['Principled BSDF'].inputs['Subsurface Radius'].default_value = (.06, .03, .012); mesh('candle', V.reshape(-1, 3) + at, grid_faces(len(V), n), wax)
    tp = at + [0, 0, .05 + hi - .024]; mesh('wick', *sweep(tp + np.array([[0, 0, 0], [.001, 0, .02], [.005, 0, .036]]), .0032, 8)[:2], plain('wick', (.02, .014, .01), .95)); flame(tp + [.004, 0, .020], .125, .15, 3.2)

# ---- church door
def arch_line(w, z0, n=60, k=1.18):
    """Pointed arch over an opening of half width w that springs at z0. k: how pointed. Goes from left to right."""
    R = w * k * 1.25; c = R - w; a1 = np.arccos(c / R); a = np.linspace(0, a1, n); L = np.stack([-(R * np.cos(a) - c), z0 + R * np.sin(a)], -1); return np.concatenate([L, (L * [-1, 1])[::-1][1:]])
def ashlar(w, d, h, seed, r=.012, rough=.010):
    """A worn block of stone around the origin, x w, y d, z h"""
    n = 26; q = np.linspace(-1, 1, n); f = []; S = seed * 5.7
    for ax in range(3):
        for sg in (-1, 1): a, b = np.meshgrid(q, q, indexing='ij'); c = np.full_like(a, sg); v = [a, b]; v.insert(ax, c); f.append((np.stack(v, -1).reshape(-1, 3), grid_faces(n, n, False)[:, ::(1 if (sg > 0) == (ax != 1) else -1)], None))
    V, F, _u = join(f); half = np.array([w, d, h]) / 2; P = V * half; core = np.clip(P, -(half - r), half - r); e = P - core; L = np.linalg.norm(e, axis=1, keepdims=True); on = np.abs(V).max(1, keepdims=True); N = np.where(L > 1e-9, e / np.maximum(L, 1e-9), 0); P = core + N * r; chip = np.clip(fbm(P * 16 + S, 3) - .55, 0, 1)[:, None] * (np.sort(np.abs(V), 1)[:, 1:2] > .8); return P + N * ((fbm(P * 11 + S, 4)[:, None] - .5) * rough * 2 + (fbm(P * 45 + S, 2)[:, None] - .5) * rough * .5 - chip * .07), F, None
@scene('pintuwittenberg', ratio=.70, size=2.86, cam=(-1.5, -9, 0), look=(0, 0, .13))
def _():
    from scenes_good_friday import beam
    w, z0, foot = .56, .18, -1.08; line = arch_line(w, z0); H = lambda x: np.interp(x, line[:, 0], line[:, 1]); wood = pbr('rough_wood', '4k', sat=1.15, bright=.40, tint=(1, .72, .50), rough=.85); g = np.random.default_rng(6); n = 8; pw = 2 * w / n
    for i in range(n): x = -w + (i + .5) * pw; V, F, uv = beam(.6, pw * 1.0, .085, i + 60, tile=.5); t = V[:, 2] / .6 + .5; px = V[:, 0] * .97; V = np.stack([x + px, V[:, 1] + .008 * g.normal(), foot + t * (H(np.clip(x + px, -w, w)) + .02 - foot)], -1); mesh('plank', V, F, wood, uv * [1, 1.6])
    iron = metal('iron', (.075, .068, .062), (.03, .012, .006), .34, .62, .6, .04, .9, 16)
    st = .006
    for zc in (-.78, -.18, .34): # strap hinges with split, curled ends, from both sides
        for sg in (-1, 1):
            X, Y, Z = box_grid((-.02, -.05, -.15), (.56, .03, .15), st); L = .44; f = stroke(X, Y, Z, [(-.02, 0, 0), (.25, 0, 0), (L - .10, 0, 0)], [.036, .028, .020], 2.0)
            for q in (-1, 1): f = np.minimum(f, stroke(X, Y, Z, curve([(L - .13, 0, 0), (L - .05, 0, .045 * q), (L + .02, 0, .095 * q), (L - .035, 0, .125 * q), (L - .075, 0, .095 * q)], 14), np.linspace(.018, .010, 14), 1.6)); f = np.minimum(f, stroke(X, Y, Z, curve([(.17, 0, 0), (.20, 0, .055 * q), (.165, 0, .095 * q), (.125, 0, .075 * q)], 12), np.linspace(.015, .009, 12), 1.6))
            f = np.minimum(f, stroke(X, Y, Z, [(L - .13, 0, 0), (L + .03, 0, 0), (L + .085, 0, 0)], [.018, .024, .003], 1.6)); f = np.maximum(f, -Y - .024) + .004 * (fbm(np.stack([X, Y, Z], -1) * 25 + zc, 2) - .5); V, Q = nets(f, (-.02, -.05, -.15), st); V = V * [1, 1, 1] + [-w + .005, -.058, zc]; mesh('hinge', V * [sg * -1 * -1 if sg > 0 else -1, 1, 1], Q if sg > 0 else Q[:, ::-1], iron)
            mesh('nail', *balls(np.array([[sg * (-w + x), -.080, zc] for x in (.05, .12, .24, .32)]), .014, 14)[:2], iron)
    nails = [[-w + (i + .5) * pw, -.052, z] for i in range(n) for z in np.arange(-.98, .9, .1) if z < H(-w + (i + .5) * pw) - .10 and min(abs(z - q) for q in (-.78, -.18, .34)) > .055]; mesh('nail', *balls(np.array(nails) + g.normal(0, .003, (len(nails), 3)), .0095, 12)[:2], iron)
    a = np.linspace(0, TAU, 60); mesh('band', *sweep(np.stack([.075 + .062 * np.cos(a), -.090 + .012 * np.sin(a), -.47 + .062 * np.sin(a)], -1), .0085, 12)[:2], iron); mesh('band', *balls([[.075, -.068, -.405]], .026, 20)[:2], iron); V, F, _u = lathe([(.001, .02), (.05, .018), (.062, .008), (.064, 0)], 48); mesh('band', V[:, [0, 2, 1]] * [1, -1, 1] + [.075, -.046, -.405], F, iron)
    # stone: jambs and a pointed arch in two steps, a worn sill
    rock = pbr('large_sandstone_blocks_01', '2k', box=.9, sat=.55, bright=.62, tint=(1, .93, .84), rough=1, bump=.5) if False else pbr('rock_boulder_dry', '2k', box=.9, sat=.7, bright=.50, tint=(1, .88, .74), bump=.9); parts = []; s = 0
    for off, dep, yy, wide in ((.075, .26, -.02, .15), (.225, .34, -.02, .15)):
        z = foot - .02; k = 0
        while z < z0 - .02:
            h = min((.30, .22, .26)[k % 3], z0 - z); h = z0 - z if z0 - z - h < .1 else h; s += 1; k += 1
            for sg in (-1, 1): p = ashlar(wide - .006, dep, h - .007, s * 2 + sg); parts.append((p[0] + [sg * (w + off), yy - (off - .075) * .55, z + h / 2], p[1], None))
            z += h
        path = arch_line(w + off, z0, 200); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]; m = int(round(d[-1] / 2 / .20)) * 2 + 1; cuts = np.linspace(0, d[-1], m + 1)
        for i in range(m):
            p, F, _u = ashlar(cuts[1] - .006, dep, wide - .006, 90 + i + int(off * 100) * 7); u = (cuts[i] + cuts[i + 1]) / 2 + p[:, 0]; q = np.stack([np.interp(u, d, path[:, 0]), np.interp(u, d, path[:, 1])], -1); e = np.stack([np.interp(u + .01, d, path[:, 0]) - np.interp(u - .01, d, path[:, 0]), np.interp(u + .01, d, path[:, 1]) - np.interp(u - .01, d, path[:, 1])], -1); e /= np.linalg.norm(e, axis=1, keepdims=True) + 1e-9; parts.append((np.stack([q[:, 0] - e[:, 1] * p[:, 2], p[:, 1] + yy - (off - .075) * .55, q[:, 1] + e[:, 0] * p[:, 2]], -1), F, None))
    for x, l in ((-.52, .50), (.0, .52), (.52, .50)): p = ashlar(l, .60, .10, int(x * 10) + 200, .02, .014); parts.append((p[0] + [x, -.16, foot - .055], p[1], None))
    mesh('stone', *join(parts)[:2], rock)
    # nailed sheets
    for i, (x, z, a, W, L) in enumerate(((-.115, -.03, 2.5, .27, .37), (.185, .05, -3.5, .21, .29))):
        u, v = np.meshgrid(np.linspace(0, 1, 60), np.linspace(0, 1, 80)); wav = fbm(np.stack([u * 3, v * 3, 0 * u + i * 9], -1), 3) - .5; y = -.072 - .035 * (1 - v) ** 2.5 * (.4 + u if i == 0 else 1.4 - u) - .014 * wav - .02 * np.abs(u - .5) ** 3 * 8 * (1 - v); X = (u - .5) * W * (1 + .02 * wav); Zz = (v - 1) * L + .010 * (1 - v) * wav; c, sn = np.cos(np.radians(a)), np.sin(np.radians(a)); o = mesh('paper', np.stack([x + X * c - Zz * sn, y, z + .22 + X * sn + Zz * c], -1).reshape(-1, 3), grid_faces(80, 60, False), picture_mat(page_picture(f'{OUT}/king_page{i}.jpg', i + 3)), np.stack([u, v], -1).reshape(-1, 2)); d = o.modifiers.new('t', 'SOLIDIFY'); d.thickness = .0022; mesh('nail', *balls([[x - W * .40, -.080, z + .20], [x + W * .40, -.080, z + .20 - .002 * i]], .0095, 12)[:2], iron)
    model('cross_pein_hammer', '2k', (.36, -.30, foot + .185), .40, (166, 0, 28))

# ---- dove
def feather(L, W, bend=.12, asym=.30, curl=.06, n=26, m=9):
    """One flight feather from the origin along +x: a curved vane with a shaft. y is the wing's trailing side."""
    t = np.linspace(0, 1, n); s = np.linspace(-1, 1, m); w = W * np.clip(t / .10, .12, 1) ** .8 * np.sqrt(np.clip(1 - np.clip((t - .70) / .30, 0, 1) ** 2.4, 0, 1)); mid = bend * L * t ** 2; T, S = np.meshgrid(t, s, indexing='ij'); off = np.where(S > 0, S * (1 + asym), S * (1 - asym)) * w[:, None]; x = T * L - .10 * W * np.abs(S) ** 1.5 * (T > .1); y = mid[:, None] + off; z = -curl * L * T ** 2 - .16 * W * S ** 2 + .05 * W * (1 - np.abs(S)) ** 3; return np.stack([x, y, z], -1).reshape(-1, 3), grid_faces(n, m, False), np.stack([(S + 1) / 2, T * L / W * .5], -1).reshape(-1, 2)
def feather_mat():
    """White vanes: barbs as fine slanting lines, light comes through"""
    m, n, l = new_mat('feather'); b = n['Principled BSDF']; b.inputs['Roughness'].default_value = .62; b.inputs['Sheen Weight'].default_value = .25; b.inputs['Specular IOR Level'].default_value = .25; uv = n.new('ShaderNodeTexCoord'); sp = n.new('ShaderNodeSeparateXYZ'); l.new(uv.outputs['UV'], sp.inputs[0]); a = n.new('ShaderNodeMath'); a.operation = 'SUBTRACT'; a.inputs[1].default_value = .5; l.new(sp.outputs[0], a.inputs[0]); ab = n.new('ShaderNodeMath'); ab.operation = 'ABSOLUTE'; l.new(a.outputs[0], ab.inputs[0]); c = n.new('ShaderNodeMath'); c.operation = 'MULTIPLY_ADD'; c.inputs[1].default_value = -.9; l.new(ab.outputs[0], c.inputs[0]); l.new(sp.outputs[1], c.inputs[2])
    si = n.new('ShaderNodeMath'); si.operation = 'MULTIPLY'; si.inputs[1].default_value = 150; l.new(c.outputs[0], si.inputs[0]); sn = n.new('ShaderNodeMath'); sn.operation = 'SINE'; l.new(si.outputs[0], sn.inputs[0]); bm = n.new('ShaderNodeBump'); bm.inputs['Strength'].default_value = .25; bm.inputs['Distance'].default_value = .002; l.new(sn.outputs[0], bm.inputs['Height']); l.new(bm.outputs[0], b.inputs['Normal'])
    co, _o = ao_dark(m, n, l, (.93, .91, .87), (.60, .55, .49), .025, 1.0); l.new(co, b.inputs['Base Color']); t = n.new('ShaderNodeBsdfTranslucent'); t.inputs[0].default_value = (.80, .72, .60, 1); x = n.new('ShaderNodeMixShader'); x.inputs[0].default_value = .34; l.new(b.outputs[0], x.inputs[1]); l.new(t.outputs[0], x.inputs[2]); l.new(x.outputs[0], n['Material Output'].inputs[0]); return m
def lay(part, at, along, up, side=1):
    """Place a feather: x runs `along`, its face looks to `up`"""
    a = np.asarray(along, float); a = a / np.linalg.norm(a); u = np.asarray(up, float); u = u - a * (u @ a); u /= np.linalg.norm(u); y = np.cross(u, a) * side; V = part[0]; return V[:, :1] * a + V[:, 1:2] * y + V[:, 2:] * u + at, part[1], part[2]
@scene('merpatinyata', ratio=1.22, size=1.20, cam=(.03, -6, .10), look=(.03, 0, .13), back=1.3)
def _():
    g = np.random.default_rng(12); parts = []; small = []
    # bird: x to the head, y to its left wing, z its back. Body from ellipsoid strokes.
    X, Y, Z = box_grid((-.34, -.13, -.15), (.33, .13, .13), .0045); spine = curve([(-.27, 0, .008), (-.15, 0, .002), (0, 0, -.018), (.10, 0, -.012), (.17, 0, .012), (.225, 0, .040), (.252, 0, .046)], 22); body = stroke(X, Y, Z, spine, np.interp(np.linspace(0, 1, 22), [0, .2, .45, .60, .76, .90, 1], [.014, .048, .086, .082, .056, .044, .040]), 1.0); beak = stroke(X, Y, Z, curve([(.268, 0, .040), (.300, 0, .033), (.316, 0, .020)], 8), np.interp(np.linspace(0, 1, 8), [0, .5, 1], [.017, .0095, .0035]), 1.25); V, F = nets(np.minimum(body, 9), (-.34, -.13, -.15), .0045); down = plain('body', (.84, .82, .78), .75, sss=.15, sheen=.5, noise_scale=40, color2=(.70, .67, .62), noise_mix=1.2, bump=.2); bird = [('body', V, F, down)]
    vb, fb = nets(beak, (-.34, -.13, -.15), .0045); bird.append(('beak', vb, fb, plain('beak', (.42, .24, .17), .45))); e = balls(np.array([[.262, .0355, .056], [.262, -.0355, .056]]), .0072, 20); bird.append(('eye', e[0], e[1], plain('eye', (.02, .008, .004), .05, coat=1)))
    # small feathers over the body, tail end first so that the front ones lie on top
    ce = np.stack([V[F[:, i]] for i in range(4)]).mean(0); fn = np.cross(V[F[:, 2]] - V[F[:, 0]], V[F[:, 3]] - V[F[:, 1]]); fn /= np.linalg.norm(fn, axis=1, keepdims=True) + 1e-9; ax = np.stack([np.interp(ce[:, 0], spine[:, 0], spine[:, i]) for i in range(3)], -1); fn *= np.sign((fn * (ce - ax)).sum(1, keepdims=True)); pick = g.permutation(len(ce)); taken = []; cell = {}
    for i in pick:
        p = ce[i]; s = .021 + .016 * np.clip((.14 - p[0]) / .3, 0, 1) - .009 * np.clip((p[0] - .14) / .08, 0, 1); k = tuple((p / .012).astype(int)); near = [q for a in (-1, 0, 1) for b in (-1, 0, 1) for c in (-1, 0, 1) for q in cell.get((k[0] + a, k[1] + b, k[2] + c), [])]
        if p[0] > .245 or any(np.linalg.norm(p - q) < s * .40 for q in near): continue
        cell.setdefault(k, []).append(p); back = np.array([-1, 0, 0]) + g.normal(0, .07, 3); nrm = fn[i]; tan = back - nrm * (back @ nrm); tan /= np.linalg.norm(tan) + 1e-9; small.append(lay(feather(s * 1.9, s * .55, 0, 0, .06, 7, 5), p - nrm * .001, tan + nrm * .035, nrm))
    # wing: shoulder, elbow, wrist, tip; feathers fan from the hand and the forearm
    for sd in (-1, 1):
        sh, el, wr, tp = [np.array(p) * [1, sd, 1] for p in ((.075, .050, .030), (.020, .165, .090), (.120, .310, .150), (.085, .425, .185))]; up = lambda q: np.array([.05, -sd * (.45 + .1 * q), 1.0]); arm = curve([sh, el, wr, tp], 60); bird.append(('arm', *sweep(arm, np.interp(np.linspace(0, 1, 60), [0, .33, .66, 1], [.030, .020, .013, .005]), 12)[:2], down)); jit = lambda s: g.normal(0, s, 3)
        def fan(n, a, b, d0, d1, L0, L1, W, lift, kind='big', asym=.35, power=1.0):
            for i in range(n):
                q = i / max(n - 1, 1); p = a + (b - a) * q; an = np.radians(d0 + (d1 - d0) * q ** power); d = np.array([-np.cos(an), sd * np.sin(an), .10 + .10 * q]) + jit(.012); L = (L0 + (L1 - L0) * q) * (1 + g.normal(0, .015)); fe = feather(L, W * (1 - .22 * q), -.10 * (1 if kind == 'big' else .4), asym * (1 if kind == 'big' else .2), .05 + .05 * q, 26 if kind == 'big' else 12, 9 if kind == 'big' else 5); parts.append(lay(fe, p + np.array([0, 0, lift + .0012 * i * (1 if kind == 'big' else .3)]), d, up(q), -sd))
        fan(12, el * .75 + sh * .25, wr, 2, 14, .225, .235, .024, 0, asym=.2); fan(10, wr, tp, 18, 82, .250, .335, .0215, .002, asym=.5, power=.9); fan(3, el * .3 + sh * .7, el * .75 + sh * .25, -6, 2, .19, .22, .026, .002, asym=.1)
        for lift, sg in ((.010, 1), (-.010, -1)): # coverts above and below
            for k, (L, W, n) in enumerate(((.125, .017, 17), (.082, .015, 20), (.055, .013, 24), (.034, .011, 28))): fan(n, sh * .7 + el * .3, wr, 0, 16, L, L, W, lift + sg * .0035 * k, 'small'); fan(max(6, n // 2), wr, tp, 18, 74, L * 1.05, L * .95, W * .9, lift + sg * .0035 * k, 'small')
    for i in range(12): q = (i - 5.5) / 5.5; a = np.radians(q * 38); parts.append(lay(feather(.235 - .012 * abs(q), .0265, .05 * q, .15 * np.sign(q), .03, 26, 9), np.array([-.225, .010 * q, .008 + .0022 * (5.5 - abs(i - 5.5))]), np.array([-np.cos(a), np.sin(a), .02 - .05 * q * q]), (0, 0, 1)))
    for i in range(16): q = (i - 7.5) / 7.5; a = np.radians(q * 30); small.append(lay(feather(.11, .018, 0, 0, .04, 12, 5), np.array([-.185, .020 * q, -.010 - .002 * (i % 2)]), np.array([-np.cos(a), np.sin(a), -.02]), (0, 0, -1)))
    from mathutils import Euler
    # seen from below at the front: the head turns up to the left
    M = np.array((Euler(deg(0, 0, 0)).to_matrix())); fwd = np.array([-.74, -.22, .62]); fwd /= np.linalg.norm(fwd); bk = np.array([.12, .86, .50]); bk = bk - fwd * (bk @ fwd); bk /= np.linalg.norm(bk); M = np.stack([fwd, np.cross(bk, fwd), bk], 1); fm = feather_mat()
    for p in (parts, small): v, f, u = join(p); mesh('feather', v @ M.T, f, fm, u)
    for n, v, f, m in bird: mesh(n, v @ M.T, f, m)

# ---- seven tongues of fire
def burn(shots=7, nx=72, nz=208, first=95, every=16):
    """A small fire simulation: hot gas rises, spins and burns out. Gives one picture (colour, cover) per moment. Kept in out/."""
    path = f'{OUT}/king_fire.npz'
    if os.path.exists(path): d = np.load(path); return d['C'], d['A']
    f4 = np.float32; g = np.random.default_rng(4); sh = (nx, nx, nz); i, j, k = np.meshgrid(*[np.arange(n, dtype=f4) for n in sh], indexing='ij'); u, v, w, Y = [np.zeros(sh, f4) for _ in range(4)]; kx, ky, kz = np.meshgrid(np.fft.fftfreq(nx).astype(f4), np.fft.fftfreq(nx).astype(f4), np.fft.rfftfreq(nz).astype(f4), indexing='ij'); k2 = kx ** 2 + ky ** 2 + kz ** 2; k2[0, 0, 0] = 1; c = (nx - 1) / 2; hold = np.clip((nz - 1 - k) / 26, 0, 1) * np.clip(k / 3, 0, 1); C, A = [], []
    def carry(q, x, y, z):
        a, b, d = x.astype(np.int32), y.astype(np.int32), z.astype(np.int32); fx, fy, fz = x - a, y - b, z - d; ix = (a * nx + b) * nz + d; r = q.ravel(); t = lambda o: r[ix + o] * (1 - fz) + r[ix + o + 1] * fz; return (t(0) * (1 - fy) + t(nz) * fy) * (1 - fx) + (t(nx * nz) * (1 - fy) + t(nx * nz + nz) * fy) * fx
    dif = lambda q, ax: (np.roll(q, -1, ax) - np.roll(q, 1, ax)) * f4(.5)
    for n in range(first + every * (shots - 1) + 1):
        a = n * .21; bx = c + 3.2 * np.sin(a) + 1.5 * np.sin(a * 2.7); by = c + 3.2 * np.cos(a * 1.31); rr = np.hypot((i - bx) / 1.15, j - by); src = np.clip((11.5 + 2.5 * np.sin(n * .47) - rr) / 2.5, 0, 1) * (k > 2) * (k < 9); ang = np.arctan2(j - by, i - bx); src = src * (1 + .25 * np.sin(ang * 3 + n * .3)); Y = np.maximum(Y, src.clip(0, 1)); w += .115 * np.sqrt(Y) * (Y > 0) ; w += src * .10
        ox, oy, oz = dif(w, 1) - dif(v, 2), dif(u, 2) - dif(w, 0), dif(v, 0) - dif(u, 1); m = np.sqrt(ox ** 2 + oy ** 2 + oz ** 2); gx, gy, gz = dif(m, 0), dif(m, 1), dif(m, 2); gm = np.sqrt(gx ** 2 + gy ** 2 + gz ** 2) + 1e-5; gx /= gm; gy /= gm; gz /= gm; e = f4(.32); u += e * (gy * oz - gz * oy); v += e * (gz * ox - gx * oz); w += e * (gx * oy - gy * ox)
        fu, fv, fw = np.fft.rfftn(u), np.fft.rfftn(v), np.fft.rfftn(w); dv = (kx * fu + ky * fv + kz * fw) / k2; u, v, w = [np.fft.irfftn(q, sh).astype(f4) * hold for q in (fu - kx * dv, fv - ky * dv, fw - kz * dv)]
        x, y, z = np.clip(i - u, 0, nx - 1.01), np.clip(j - v, 0, nx - 1.01), np.clip(k - w, 0, nz - 1.01); u, v, w, Y = [carry(q, x, y, z).astype(f4) for q in (u, v, w, Y)]; Y = np.maximum(Y - .0165 * (.6 + .7 * k / nz), 0)
        if n >= first and (n - first) % every == 0:
            heat = Y; sheetf = np.exp(-((Y - .20) / .16) ** 2) * (Y > .004) + .30 * np.clip(Y * 1.5, 0, 1); ramp = lambda q: np.stack([np.interp(q, [0, .12, .35, .8], [.75, 1, 1, 1]), np.interp(q, [0, .10, .30, .55, 1], [.045, .17, .42, .66, .80]), np.interp(q, [0, .15, .40, .7, 1], [.003, .015, .075, .25, .42])], -1); dens = sheetf * .16; col = np.zeros((nx, nz, 3)); al = np.ones((nx, nz)) # front to back
            for q in range(nx): o = 1 - np.exp(-dens[:, q]); col += (al * o)[..., None] * ramp(heat[:, q]); al *= 1 - o
            cov = 1 - al; C.append(col / np.maximum(cov, 1e-3)[..., None]); A.append(cov * np.clip(np.arange(nz) / 8, 0, 1))
    C, A = np.stack(C), np.stack(A); np.savez(path, C=C.astype(np.float32), A=A.astype(np.float32)); return C, A
@scene('apinyata', ratio=1.9, size=1.24, cam=(0, -6, .1), look=(0, 0, .53), glow=True)
def _():
    from PIL import Image
    from fire import tongue
    for i, (s, h) in enumerate(((3, .56), (31, .66), (10, .72), (38, .86), (24, .74), (52, .64), (45, .57))):
        c, a = tongue(s, bend=(-1) ** (i + (i > 3)) * .10); p = f'{OUT}/king_fire{i}.png'; Image.fromarray((np.dstack([np.clip(c, 0, 1) ** (1 / 2.2), a]) * 255 + .5).astype(np.uint8), 'RGBA').save(p)
        u = (i - 3) / 3; w = h * 700 / 1200; X, z, y = .98 * u, .20 - .20 * u * u + (.03, -.02)[i % 2], -.02 * (3 - abs(i - 3)); light_card(p, [(X - w / 2, y, z), (X + w / 2, y, z), (X + w / 2, y, z + h), (X - w / 2, y, z + h)], [(0, 0), (1, 0), (1, 1), (0, 1)], 1.0)

# ---- basin and towel
def dents(u, v, seed=0):
    """Hammer marks: each cell of the grid has one hollow"""
    i, j = np.floor(u).astype(np.int64), np.floor(v).astype(np.int64); d = np.full(u.shape, 9.0)
    for a in (-1, 0, 1):
        for b in (-1, 0, 1): x, y = i + a, j + b; d = np.minimum(d, np.hypot(x + .5 + .7 * (_hh(x, y, seed) - .5) - u, y + .5 + .7 * (_hh(x, y, seed + 9) - .5) - v))
    return d
def _hh(i, j, k):
    from kit import _h
    return _h(i, j, np.full_like(i, k))
def turned_shape(prof, half):
    """Distance to a thin turned wall around the z axis"""
    q = np.asarray(prof, float); a, b = q[:-1], q[1:]; d = b - a; dd = (d * d).sum(-1) + 1e-12
    def f(P):
        r = np.stack([np.hypot(P[..., 0], P[..., 1]), P[..., 2]], -1); out = np.full(r.shape[:-1], 9.0)
        for i in range(len(a)): w = r - a[i]; t = np.clip((w @ d[i]) / dd[i], 0, 1); out = np.minimum(out, np.hypot(w[..., 0] - t * d[i, 0], w[..., 1] - t * d[i, 1]))
        return out - half
    return f
@scene('baskomkain', ratio=1.25, size=1.34, cam=(.6, -6, 3.1), look=(-.01, 0, .13))
def _():
    studio(1.3, behind=False, above=False); planks(1.42, (-.40, -.13, .14, .41), .27, .07, 0, dark_wood()); prof = curve([(.004, .030), (.20, .032), (.33, .050), (.40, .12), (.445, .22), (.478, .275), (.505, .282), (.512, .272), (.496, .258), (.460, .215), (.415, .11), (.345, .030), (.24, .012), (.004, .010)], 300); n = 1100; V, F, _u = lathe(prof, n, .012); s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(prof, axis=0), axis=1))]
    a = np.repeat(np.arange(n)[None] / n, len(prof), 0); t = np.repeat(s[:, None], n, 1); wall = (np.interp(t, [0, .18, .24, .50, .56, .66, .72, 1.1, 1.3], [.3, .6, 1, 1, 0, 0, 1, 1, 0])); h = dents(a * 46 - 23, t / .055, 3).ravel() * wall.ravel(); d = np.stack([np.cos(a), np.sin(a), 0 * a], -1).reshape(-1, 3); V = V + d * (h * .0058)[:, None]; mesh('basin', V, F[:, ::-1], metal('copper', (.80, .30, .13), (.055, .020, .014), .20, .48, .55, .05, .2, 8))
    t = np.linspace(.003, 1, 160); T, A = np.meshgrid(t, np.arange(360) / 360 * TAU, indexing='ij'); r = T * .432; x, y = r * np.cos(A), r * np.sin(A); q = np.hypot(x + .10, y + .12); z = .178 + .0022 * np.sin(q * 95) * np.exp(-q * 5) + .0035 * (fbm(np.stack([x * 6, y * 6, 0 * x], -1), 2) - .5); m, nn, l = new_mat('air'); tr = nn.new('ShaderNodeBsdfTransparent'); tr.inputs[0].default_value = (.74, .80, .80, 1); gl = nn.new('ShaderNodeBsdfAnisotropic'); gl.inputs['Roughness'].default_value = .03; fr = nn.new('ShaderNodeFresnel'); fr.inputs[0].default_value = 1.33; x_ = nn.new('ShaderNodeMixShader'); l.new(fr.outputs[0], x_.inputs[0]); l.new(tr.outputs[0], x_.inputs[1]); l.new(gl.outputs[0], x_.inputs[2]); l.new(x_.outputs[0], nn['Material Output'].inputs[0]); mesh('air', np.stack([x, y, z], -1).reshape(-1, 3), grid_faces(160, 360)[:, ::-1], m)
    # the towel: it hangs over the front edge, one end in the basin
    wall_ = turned_shape([(0, .022), (.24, .022), (.34, .04), (.40, .11), (.45, .215), (.487, .268), (.503, .272)], .012); floor_ = slab_shape((-.72, -.56, -.10), (.72, .56, .001)); V, F, uv = sheet(.50, .62, 110, 136, (.17, -.445, .345), 7, 12); k, P = drape('towel3', V, F, uv, linen(1.0, stripes=((-1.95, -1.75), (-1.67, -1.62), (-2.08, -2.03)), color=(.10, .13, .26)), lambda P: np.minimum(wall_(P), floor_(P)), 110, 136, (150, 50), .007, .8, .35, gather=.70, pleats=4)
    g = np.random.default_rng(3); e = P.reshape(136, 110, 3); f = []
    for i in np.linspace(0, 108, 96): j = int(i); p0 = e[0, j] * (1 - i + j) + e[0, j + 1] * (i - j); v = p0 - (e[4, j]); v /= np.linalg.norm(v); w = g.normal(0, .18, 3); q = np.linspace(0, 1, 7)[:, None]; p = p0 + (v + w * q) * q * .055; p[:, 2] = np.maximum(p[:, 2], .006); f.append(sweep(p, .0021, 6))
    mesh('tassel', *join(f)[:2], plain('thread', (.74, .68, .58), .9)); pot(JUG, (-.62, .40, .0), .47, clay((.80, .50, .34), .55, 2.0), .02, 4, .002, [(-.21, 0, 1.02), (-.42, 0, 1.06), (-.56, 0, .84), (-.40, 0, .56)])

# ---- the gifts of the wise men: gold, frankincense and myrrh
def coin():
    p = curve([(.001, .006), (.030, .006), (.033, .010), (.038, .010), (.040, .007), (.040, -.001), (.038, -.004), (.001, -.004)], 40); return lathe(p, 40)
def tilted(part, at, tilt, turn, spin=0, s=1.0):
    a, b, c = tilt, turn, spin; rx = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]]); rz = lambda q: np.array([[np.cos(q), -np.sin(q), 0], [np.sin(q), np.cos(q), 0], [0, 0, 1]]); return part[0] * s @ (rz(b) @ rx @ rz(c)).T + np.asarray(at, float), part[1][:, ::-1], part[2]
def lump(g, r):
    """A tear of resin: a pebble with soft dents"""
    V, F, u = lathe(np.stack([np.sin(np.linspace(.03, np.pi - .03, 26)), np.cos(np.linspace(.03, np.pi - .03, 26))], -1), 30); k = g.uniform(0, 90, 3); V = V * (1 + .55 * (fbm(V * 1.3 + k, 3) - .5))[:, None] * g.uniform(.65, 1.15, 3) * r; return V, F, u
def heap(g, n, R, z, h):
    """Places on a low dome, from the outside in"""
    q = np.sqrt(g.uniform(0, 1, n)); a = g.uniform(0, TAU, n); return np.stack([q * R * np.cos(a), q * R * np.sin(a), z + h * (1 - q ** 2) + g.uniform(-.012, .012, n)], -1), a, q
@scene('persembahan', ratio=1.8, size=1.12, cam=(0, -6, 1.75), look=(0, 0, .345), gain=2.2)
def _():
    g = np.random.default_rng(8); studio(1.5, above=False); planks(1.86, (-.30, -.02, .26), .29, .07, 0, dark_wood()); gold = metal('gold'); s = Smith(gold)
    turn = lambda prof, at, n=300: (lambda q: (q[0] + np.asarray(at, float), q[1][:, ::-1], q[2]))(lathe(curve(prof, n), 220))
    def band(at, r, z, kinds, a, b, n, beads=True):
        for i in range(n):
            t = i / n * TAU - np.pi / 2; out = (np.cos(t), np.sin(t), 0); s.gem(kinds[i % len(kinds)], frame(np.array(at) + [r * np.cos(t), r * np.sin(t), z], out), a, b, .0045, cab=kinds[i % len(kinds)] == 'blue')
        if beads:
            t = np.arange(72) / 72 * TAU
            for zz in (z - b * 1.75, z + b * 1.75): s.add('gold', balls(np.array(at) + np.stack([r * np.cos(t), r * np.sin(t), 0 * t + zz], -1), .0085))
    # gold: a footed bowl full of coins
    A = (-.60, -.02, 0); s.add('gold', turn([(.001, .0), (.15, .0), (.155, .018), (.12, .035), (.05, .07), (.038, .12), (.052, .135), (.038, .15), (.06, .185), (.17, .235), (.232, .32), (.240, .405), (.252, .412), (.250, .422), (.232, .42), (.222, .33), (.16, .26), (.001, .25)], A)); band(A, .2385, .365, ('ruby', 'green'), .022, .018, 14)
    P, a, q = heap(g, 150, .195, .385, .105); c = coin()
    for p, t, w in zip(P, a, q): s.add('gold', tilted(c, np.array(A) + p, g.normal(0, .22) - .5 * w, t + np.pi / 2 + g.normal(0, .5), g.uniform(0, 6)))
    for x, y, z, t in ((-.84, -.30, .008, 0), (-.79, -.33, .008, .0), (-.815, -.315, .019, .06), (-.42, -.33, .008, 0), (-.36, -.30, .008, 0), (-.68, -.36, .008, 0)): s.add('gold', tilted(c, (x, y, z), t, g.uniform(0, 6)))
    # myrrh: a tall covered jar
    B = (0, .06, 0); s.add('gold', turn([(.001, 0), (.135, 0), (.14, .016), (.115, .034), (.075, .055), (.066, .08), (.085, .10), (.155, .19), (.188, .31), (.182, .40), (.135, .49), (.098, .53), (.092, .575), (.118, .592), (.122, .606), (.112, .615), (.118, .628), (.098, .665), (.050, .705), (.026, .725), (.022, .745), (.040, .765), (.044, .79), (.028, .815), (.001, .822)], B, 500))
    band(B, .186, .335, ('ruby', 'white', 'green', 'white'), .028, .025, 12); band(B, .097, .552, ('ruby',), .010, .010, 10, False)
    for i in range(16): # raised petals round the foot of the body
        t = i / 16 * TAU; u = np.linspace(0, 1, 30); r = np.interp(u, [0, .35, 1], [.088, .128, .176]); z = np.interp(u, [0, .35, 1], [.105, .155, .262]); w = .0 + (TAU / 34) * np.sin(np.pi * np.clip(u * .92 + .06, 0, 1)) ** .7
        for e in (-1, 1): s.add('gold', sweep(np.array(B) + np.stack([r * np.cos(t + e * w), r * np.sin(t + e * w), z], -1), .0052, 8))
    s.done()
    # frankincense: a copper bowl with tears of resin
    C = (.60, -.02, 0); V, F, u = turn([(.001, 0), (.14, 0), (.145, .016), (.10, .04), (.062, .075), (.075, .10), (.19, .17), (.246, .27), (.252, .335), (.266, .345), (.262, .356), (.240, .35), (.226, .27), (.15, .19), (.001, .18)], C); mesh('bowl', V, F, metal('copper', (.80, .30, .13), (.055, .02, .012)))
    P, a, q = heap(g, 170, .20, .315, .105); L = [lump(g, g.uniform(.020, .036)) for _ in P]; mesh('resin', *join([(v + np.array(C) + p, f[:, ::-1], t) for (v, f, t), p in zip(L, P)])[:2], resin()); 
    L = [lump(g, .024) for _ in range(5)]; mesh('loose resin', *join([(v + np.array(p), f[:, ::-1], t) for (v, f, t), p in zip(L, ((.34, -.32, .016), (.40, -.35, .016), (.80, -.33, .016), (.86, -.29, .016), (.61, -.37, .016)))])[:2], resin())
def resin():
    m = plain('resin', (1.0, .43, .07), .28); b = m.node_tree.nodes['Principled BSDF']; b.inputs['Subsurface Weight'].default_value = .7; b.inputs['Subsurface Scale'].default_value = .02; b.inputs['Subsurface Radius'].default_value = (1, .5, .2); b.inputs['Coat Weight'].default_value = .35; return m
