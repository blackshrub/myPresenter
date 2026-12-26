"""Good Friday and Easter"""
from kit import *

def beam(length, w, d, seed, tile=.62, ends=.02):
    """A hewn beam along z, centred. Real cracks and grain come from the scanned wood."""
    n, m = int(900 * length) + 60, 360; t = np.linspace(0, 1, n); a = (np.arange(m) + .5) / m * 2 * np.pi + np.pi / 2 # the seam lies at the back
    # rounded square, walked at an even pace
    e = .09; x = np.sign(np.cos(a)) * np.abs(np.cos(a)) ** e; y = np.sign(np.sin(a)) * np.abs(np.sin(a)) ** e; X, Y = x * w / 2, y * d / 2; step = np.hypot(np.diff(np.r_[X, X[0]]), np.diff(np.r_[Y, Y[0]])); per = np.r_[0, np.cumsum(step)]; q = np.linspace(0, per[-1], m, endpoint=False); X, Y = np.interp(q, per, np.r_[X, X[0]]), np.interp(q, per, np.r_[Y, Y[0]])
    Z = (t - .5) * length; V = np.stack([np.repeat(X[None], n, 0), np.repeat(Y[None], n, 0), np.repeat(Z[:, None], m, 1)], -1); S = seed * 13.7
    N = V * [1, 1, 0]; N = N / (np.linalg.norm(N, axis=-1, keepdims=True) + 1e-9)
    # axe cuts, slightly crooked growth, chipped corners
    corner = np.minimum(np.abs(np.abs(X) - w / 2), np.abs(np.abs(Y) - d / 2)); near = np.minimum(np.abs(X) / (w / 2), np.abs(Y) / (d / 2))[None]
    big = fbm(V * [6, 6, 2.2] + S, 3) - .5; cut = noise(V * [16, 16, 7] + S) - .5; chip = np.clip(fbm(V * [9, 9, 9] + S + 5, 3) - .56, 0, 1) * np.clip((near - .72) / .28, 0, 1)
    u, v = np.repeat((q / tile)[None], n, 0) + seed * .37, np.repeat((.03 + .94 * t)[:, None], m, 1) # one run of the scan over the whole beam, its ends do not meet
    deep = sample(height_map('rough_wood', '4k'), u, v) - .5
    V = V + N * (big * .017 + cut * .006 - chip * .13 + deep * .034)[..., None] * (w / .12)
    V[..., 0] += (fbm(np.stack([Z * 2.2, Z * 0 + S, Z * 0], -1), 2) - .5)[:, None] * .03; V[..., 1] += (fbm(np.stack([Z * 2.2, Z * 0 + S + 4, Z * 0], -1), 2) - .5)[:, None] * .02
    # rough sawn ends
    k = np.clip((np.abs(Z) - (length / 2 - ends)) / ends, 0, 1); V[..., :2] *= (1 - .22 * k ** 2)[:, None, None]; V[..., 2] += (fbm(V * [22, 22, 0] + S, 3) - .5) * .05 * k[:, None]
    # the end faces: rings that shrink to the middle
    lo = [V[0] * [k, k, 1] + [[0, 0, 1]] * (fbm(V[0] * [30 * k, 30 * k, 0] + S, 3)[:, None] - .4) * .02 for k in (.02, .3, .6, .85)]; hi = [V[-1] * [k, k, 1] - [[0, 0, 1]] * (fbm(V[-1] * [30 * k, 30 * k, 0] + S, 3)[:, None] - .4) * .02 for k in (.85, .6, .3, .02)]
    V = np.concatenate([np.stack(lo), V, np.stack(hi)]); pad = lambda a, ends: np.concatenate([np.stack(ends[0]), a, np.stack(ends[1])])
    u = pad(u, ([V[i][:, 0] / tile for i in range(4)], [V[-4 + i][:, 0] / tile for i in range(4)])); v = pad(v, ([V[i][:, 1] / tile for i in range(4)], [V[-4 + i][:, 1] / tile for i in range(4)]))
    P = V.reshape(-1, 3); uv = np.stack([u, v], -1).reshape(-1, 2); F = grid_faces(len(V), m)
    return P, F, uv
def place(part, turn=(0, 0, 0), at=(0, 0, 0)):
    from mathutils import Euler
    R = np.array(Euler(deg(*turn)).to_matrix()); return part[0] @ R.T + np.array(at), part[1], part[2]
def rope(path, r, mat, name='rope', strands=3, twist=26):
    """A laid rope: strands wound around the path"""
    P = np.asarray(path, float); s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]; T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True); N = np.cross(T, [0, 1.0, .01]); N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-9; B = np.cross(T, N); parts = []
    for i in range(strands): a = s / r / 7 * 2 * np.pi + i * 2 * np.pi / strands; parts.append(sweep(P + (N * np.cos(a)[:, None] + B * np.sin(a)[:, None]) * r * .52, r * .56, 10, .16, i))
    return mesh(name, *join(parts)[:2], mat)
def lashing(w, d, z, mat, r=.0085):
    """Rope crosswise over the joint of two beams"""
    for sgn in (1, -1):
        for i in range(4):
            o = (i - 1.5) * r * 2.25; t = np.linspace(-1, 1, 160); half = w * .5 + .012; x = np.clip(t * 1.5, -1, 1) * half; over = np.clip(np.abs(t) * 1.5 - 1, 0, .5) * 2; y = -(d / 2 + .016 + (.012 if sgn > 0 else 0)) + over * d * 1.1 + .006 * np.sin(t * 9 + i)
            rope(np.stack([x + o * .72 * sgn, y, z + sgn * x * 1.02 - o * .72], -1), r, mat)
def cross(high=1.0, w=.098, arm=.60, at=(0, 0, 0), seed=1, joint=.27, tie=True, wood=None):
    wood = wood or pbr('rough_wood', '4k', sat=1.15, bright=.8, tint=(1, .86, .7), rough=1.0, bump=1.0); d = w * .86; z = high * (.5 - joint)
    a = place(beam(high, w, d, seed), at=at); b = place(beam(arm, w * .92, d * .8, seed + 1), (0, 90, 0), np.array(at) + (0, -d * .42, z)); o = [mesh('post', *a[:2], wood, a[2]), mesh('bar', *b[:2], wood, b[2])]
    if tie: lashing(w, d * 1.75, at[2] + z, plain('rope', (.36, .25, .14), .95, noise_scale=60, color2=(.12, .075, .04), bump=.5))
    return o
def crown(R=.36, tube=.055, seed=3, vines=7, thick=.0125, thorns=17, long=.115):
    """Branches wound into a ring in the x-y plane, with thorns"""
    g = np.random.default_rng(seed); n = 900; th = np.linspace(0, 2 * np.pi, n); wood, spikes = [], []
    for i in range(vines):
        turns = [2, 3, -2, 4, -3, 2, 5, -4][i % 8]; ph = g.uniform(0, 7); wob = lambda f, s: (fbm(np.stack([np.cos(th) * f, np.sin(th) * f, th * 0 + s], -1), 3) - .5)
        rho = tube * (.62 + 1.1 * wob(2.2, i * 3.1)); a = turns * th + ph + 2.2 * wob(1.5, i * 5.3 + 1); r = R * (1 + .10 * wob(1.1, i * 1.7)) + rho * np.cos(a); P = np.stack([r * np.cos(th), r * np.sin(th), rho * np.sin(a) * 1.05 + .02 * wob(1.3, i + 40)], -1)
        rad = thick * g.uniform(.72, 1.2) * (1 + .5 * wob(6, i * 2.3)); spots = np.sort(g.uniform(0, 1, thorns))
        for x in spots: rad = rad + thick * .55 * np.exp(-((th / (2 * np.pi) - x) * 260) ** 2)
        wood.append(sweep(P, rad, 28, .16, seed + i))
        for x in spots:
            k = int(x * (n - 1)); c = P[k]; radial = np.array([np.cos(th[k]), np.sin(th[k]), 0]); tan = np.array([-np.sin(th[k]), np.cos(th[k]), 0]); out = radial * np.cos(a[k]) + np.array([0, 0, 1]) * np.sin(a[k]); d = out + radial * g.uniform(-.2, .5) + tan * g.uniform(-.8, .8) + g.normal(0, .3, 3); d /= np.linalg.norm(d); L = long * g.uniform(.4, 1.25)
            t = np.linspace(0, 1, 16)[:, None]; bend = np.cross(d, tan) * g.uniform(-.16, .16) + tan * g.uniform(-.14, .14); spikes.append(sweep(c + d * L * t + bend * L * t ** 2, thick * .62 * (1 - t[:, 0]) ** .8 + .0004, 10, .06, x))
    return join(wood), join(spikes)
def crown_at(at, turn, **k):
    a, b = crown(**k); bark = pbr('bark_brown_02', '2k', sat=.95, bright=.62, tint=(1, .78, .6), bump=1.6); tip = plain('thorn', (.17, .088, .042), .58, noise_scale=16, color2=(.055, .022, .012), bump=.3)
    for p, m in ((a, bark), (b, tip)): q = place(p, turn, at); mesh('thorn', *q[:2], m, q[2])

@scene('salibkayu', high=1080, ratio=.8, size=1.12, cam=(-1.1, -5, -.9), look=(0, 0, 0))
def _(): cross()
@scene('mahkotaduri', ratio=1.45, size=.80, cam=(.35, -3.4, 1.35), look=(0, 0, 0))
def _(): crown_at((0, 0, 0), (0, 0, 20))
