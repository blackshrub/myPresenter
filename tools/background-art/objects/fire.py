"""Tongues of fire, drawn as glowing gas: a body that narrows upward, torn by rising turbulence. Returns colour (linear) and alpha."""
import numpy as np
def _h(i, j, s): n = np.sin(i * 127.1 + j * 311.7 + s * 74.7) * 43758.5453; return n - np.floor(n)
def vn(x, y, s):
    i, j = np.floor(x), np.floor(y); f, g = x - i, y - j; f, g = f * f * (3 - 2 * f), g * g * (3 - 2 * g)
    return (_h(i, j, s) * (1 - f) + _h(i + 1, j, s) * f) * (1 - g) + (_h(i, j + 1, s) * (1 - f) + _h(i + 1, j + 1, s) * f) * g
def fb(x, y, s, n=5): return sum(vn(x * 2 ** k, y * 2 ** k, s + k) * .5 ** k for k in range(n)) / sum(.5 ** k for k in range(n))
def smooth(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def tongue(seed, w=700, h=1200, bend=.10):
    u, v = np.meshgrid(np.linspace(-.5, .5, w) * w / h, 1 - np.linspace(0, 1, h)); v = (v - .04) / .92; up = np.clip(v, 0, 1)
    # Rising air: big slow waves low down, finer curls near the tip
    x = u + (fb(u * 3.2, v * 2.0, seed) - .5) * .34 * up ** 1.1 + (fb(u * 9, v * 4.5, seed + 20, 4) - .5) * .065 * up ** .8 - bend * np.sin(up * 2.6) * up
    wide = .158 * smooth(-.06, .36, up) ** .9 * np.clip(1 - up, 0, 1) ** .62 + 1e-4; d = np.abs(x) / wide
    lick = fb(x * 15, v * 2.4 + 3, seed + 40, 4); body = np.clip(1 - d ** 1.7, 0, 1) * (v > 0) * smooth(0, .16, v)
    heat = body * (1.06 - .62 * up) * (.62 + .38 * smooth(.02, .26, up)) * (.62 + .85 * lick) - .30 * up * (1 - lick)
    # A few sparks of flame that let go near the tip
    heat = np.clip(heat, 0, 1.25); T = np.clip(heat, 0, 1)
    stops = [0, .12, .32, .55, .78, 1]; col = np.stack([np.interp(T, stops, c) for c in ((.55, .85, 1, 1, 1, 1), (.03, .09, .22, .40, .56, .70), (.005, .008, .015, .04, .10, .22))], -1)
    return col * (.35 + .65 * T)[..., None], smooth(.015, .42, heat)
