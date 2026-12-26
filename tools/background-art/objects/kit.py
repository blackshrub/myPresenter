"""Tools for the 3D objects of the backgrounds: CC0 materials from Poly Haven, meshes from numpy, one Cycles render per light.

A scene is a function in scenes_*.py marked with @scene(...). It builds its meshes around the origin: x right, z up,
the camera looks along +y. render() makes one picture for each light and packs them in one atlas, 3 x 3:
    colour | alpha | depth
    left   | right | top
    back   | fill  | own light
Everything but colour is grey, square-root coded. The renderer adds the lights up again, so each can move and take a colour."""
import bpy, json, math, os, sys, time, urllib.request, fcntl
import numpy as np
from mathutils import Vector, Matrix
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = HERE + '/out'; TEX = OUT + '/tex'; ART = HERE + '/../../../assets/backgrounds/objects'
for d in (OUT, TEX): os.makedirs(d, exist_ok=True)
SCENES = {}
def scene(key, ratio=1.0, high=1080, cam=(0, -6, 0.6), look=(0, 0, 0), lens=85, size=1.0, fill=.35, back=1.0, samples=96, gain=1.0, glow=False): # gain under 1 keeps a dark thing dark: every light is stored at full strength otherwise
    """key: the one in `objects` of ui/assets/backgrounds/catalog.json, which also holds the name, the season and the place on the screen.
    high: height of the picture in pixels. size: how many units it is high at the distance of `look`. lens only sets how strong the perspective is."""
    def add(f): SCENES[key] = dict(f=f, ratio=ratio, high=high, cam=cam, look=look, lens=lens, size=size, fill=fill, back=back, samples=samples, gain=gain, glow=glow)
    return add

# ---- numbers
rng = np.random.default_rng(7)
def _h(i, j, k): n = (i * 374761393 + j * 668265263 + k * 1274126177) & 0xffffffff; n = ((n ^ (n >> 13)) * 1274126177) & 0xffffffff; return ((n ^ (n >> 16)) & 0xffffff) / 0xffffff
def noise(p):
    """Smooth value noise 0..1 at points p (n,3)."""
    p = np.asarray(p, float); i = np.floor(p).astype(np.int64); f = p - i; w = f * f * (3 - 2 * f); r = 0
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1): r = r + _h(i[..., 0] + a, i[..., 1] + b, i[..., 2] + c) * (w[..., 0] if a else 1 - w[..., 0]) * (w[..., 1] if b else 1 - w[..., 1]) * (w[..., 2] if c else 1 - w[..., 2])
    return r
def fbm(p, n=4):
    p = np.asarray(p, float); r, a = 0, .5
    for _ in range(n): r = r + a * noise(p); p = p * 2.03 + 17.1; a *= .5
    return r / (1 - .5 ** n)

# ---- materials
def fetch(url, path):
    if not os.path.exists(path):
        req = urllib.request.Request(url, headers={'User-Agent': 'asset-fetch/1.0'}); data = urllib.request.urlopen(req, timeout=120).read(); open(path + '.part', 'wb').write(data); os.rename(path + '.part', path)
    return path
def files(name):
    return json.load(open(fetch(f'https://api.polyhaven.com/files/{name}', f'{TEX}/{name}.json')))
def tex(name, kind, res='2k'):
    """kind: Diffuse, Rough, nor_gl, Displacement, AO"""
    d = files(name); e = d[kind][res]; ext = 'png' if kind == 'Displacement' and 'png' in e else 'jpg' if 'jpg' in e else 'png'
    return fetch(e[ext]['url'], f'{TEX}/{name}_{kind}_{res}.{ext}')
def height_map(name, res='2k'):
    im = bpy.data.images.load(tex(name, 'Displacement', res), check_existing=True); w, h = im.size; a = np.empty(w * h * 4, np.float32); im.pixels.foreach_get(a); return a.reshape(h, w, 4)[..., 0]
def sample(img, u, v):
    h, w = img.shape; x = (u % 1) * w - .5; y = (v % 1) * h - .5; i, j = np.floor(x).astype(int), np.floor(y).astype(int); a, b = x - i, y - j
    return (img[j % h, i % w] * (1 - a) + img[j % h, (i + 1) % w] * a) * (1 - b) + (img[(j + 1) % h, i % w] * (1 - a) + img[(j + 1) % h, (i + 1) % w] * a) * b
def new_mat(name):
    m = bpy.data.materials.new(name); m.use_nodes = True; return m, m.node_tree.nodes, m.node_tree.links
def pbr(name, res='2k', tint=(1, 1, 1), sat=1.0, bright=1.0, rough=1.0, bump=1.0, box=None, metal=0.0):
    """Scanned material. box: tiles per unit with box projection, for meshes without UV. Otherwise the mesh UV is used."""
    m, n, l = new_mat(name); b = n['Principled BSDF']; b.inputs['Metallic'].default_value = metal
    co = n.new('ShaderNodeTexCoord'); mp = n.new('ShaderNodeMapping'); l.new(co.outputs['Object' if box else 'UV'], mp.inputs[0])
    if box: mp.inputs['Scale'].default_value = (box,) * 3
    def img(kind, color):
        t = n.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(tex(name, kind, res), check_existing=True); t.image.colorspace_settings.name = 'sRGB' if color else 'Non-Color'
        if box: t.projection = 'BOX'; t.projection_blend = .25
        l.new(mp.outputs[0], t.inputs[0]); return t
    hsv = n.new('ShaderNodeHueSaturation'); hsv.inputs['Saturation'].default_value = sat; hsv.inputs['Value'].default_value = bright
    mul = n.new('ShaderNodeMix'); mul.data_type = 'RGBA'; mul.blend_type = 'MULTIPLY'; mul.inputs[0].default_value = 1; mul.inputs[7].default_value = (*tint, 1)
    l.new(img('Diffuse', True).outputs[0], hsv.inputs['Color']); l.new(hsv.outputs[0], mul.inputs[6]); l.new(mul.outputs[2], b.inputs['Base Color'])
    r = n.new('ShaderNodeMath'); r.operation = 'MULTIPLY'; r.inputs[1].default_value = rough; r.use_clamp = True; l.new(img('Rough', False).outputs[0], r.inputs[0]); l.new(r.outputs[0], b.inputs['Roughness'])
    if box: bm = n.new('ShaderNodeBump'); bm.inputs['Strength'].default_value = min(1, bump); bm.inputs['Distance'].default_value = .02 * bump; l.new(img('Displacement', False).outputs[0], bm.inputs['Height']); l.new(bm.outputs[0], b.inputs['Normal'])
    else: nm = n.new('ShaderNodeNormalMap'); nm.inputs['Strength'].default_value = bump; l.new(img('nor_gl', False).outputs[0], nm.inputs['Color']); l.new(nm.outputs[0], b.inputs['Normal'])
    return m
def plain(name, color, rough=.5, metal=0.0, noise_scale=0, noise_mix=.5, bump=0.0, sss=0.0, color2=None, coat=0.0, trans=0.0, sheen=0.0):
    """One colour, or two mixed by noise, with a fine bump."""
    m, n, l = new_mat(name); b = n['Principled BSDF']; b.inputs['Base Color'].default_value = (*color, 1); b.inputs['Roughness'].default_value = rough; b.inputs['Metallic'].default_value = metal
    b.inputs['Coat Weight'].default_value = coat; b.inputs['Transmission Weight'].default_value = trans; b.inputs['Subsurface Weight'].default_value = sss; b.inputs['Subsurface Radius'].default_value = (.05, .03, .015); b.inputs['Sheen Weight'].default_value = sheen
    if noise_scale:
        co = n.new('ShaderNodeTexCoord'); t = n.new('ShaderNodeTexNoise'); t.inputs['Scale'].default_value = noise_scale; t.inputs['Detail'].default_value = 8; l.new(co.outputs['Object'], t.inputs['Vector'])
        mx = n.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.inputs[6].default_value = (*color, 1); mx.inputs[7].default_value = (*(color2 or [c * .35 for c in color]), 1)
        s = n.new('ShaderNodeMapRange'); s.inputs['From Min'].default_value = .5 - .5 * noise_mix; s.inputs['From Max'].default_value = .5 + .5 * noise_mix; l.new(t.outputs[0], s.inputs[0]); l.new(s.outputs[0], mx.inputs[0]); l.new(mx.outputs[2], b.inputs['Base Color'])
        if bump: bm = n.new('ShaderNodeBump'); bm.inputs['Strength'].default_value = min(1, bump); bm.inputs['Distance'].default_value = .02; l.new(t.outputs[0], bm.inputs['Height']); l.new(bm.outputs[0], b.inputs['Normal'])
    return m
GLOW = []
def glow(name, color=(1, 1, 1), power=5.0):
    """A material that gives light. It only shines in the picture of the object's own light."""
    m, n, l = new_mat(name); e = n.new('ShaderNodeEmission'); e.inputs[0].default_value = (*color, 1); e.inputs[1].default_value = power; l.new(e.outputs[0], n['Material Output'].inputs[0]); GLOW.append((e.inputs[1], power)); return m
def lamp(at, power=30, size=.1, color=(1, 1, 1)):
    """A light that belongs to the object, such as a flame or the light from a tomb."""
    d = bpy.data.lights.new('own', 'POINT'); d.energy = power; d.shadow_soft_size = size; d.color = color; o = bpy.data.objects.new('own', d); o.location = at; bpy.context.collection.objects.link(o); o['group'] = 'own'; return o

# ---- meshes
def mesh(name, verts, faces, mat=None, uv=None, smooth=True):
    """verts (n,3), faces (m,4) or (m,3), uv per vertex (n,2)"""
    me = bpy.data.meshes.new(name); faces = np.asarray(faces); k = faces.shape[1]; me.vertices.add(len(verts)); me.vertices.foreach_set('co', np.asarray(verts, np.float32).ravel())
    me.loops.add(faces.size); me.loops.foreach_set('vertex_index', faces.astype(np.int32).ravel()); me.polygons.add(len(faces)); me.polygons.foreach_set('loop_start', np.arange(0, faces.size, k, dtype=np.int32))
    if uv is not None: me.uv_layers.new(name='uv').data.foreach_set('uv', np.asarray(uv, np.float32)[faces.ravel()].ravel())
    me.update(calc_edges=True); me.validate()
    if smooth: me.polygons.foreach_set('use_smooth', np.ones(len(me.polygons), bool))
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    if mat: me.materials.append(mat)
    return o
def grid_faces(n, m, closed=True):
    """Faces of a tube with n rings of m points (each ring closed when the last point is not repeated)."""
    i, j = np.meshgrid(np.arange(n - 1), np.arange(m if closed else m - 1), indexing='ij'); a = i * m + j; b = i * m + (j + 1) % m; return np.stack([a, b, b + m, a + m], -1).reshape(-1, 4)
def sweep(points, radius, m=14, bark=0.0, seed=0, closed=False):
    """A tube along points (n,3) with a radius per point. bark: how rough. Returns verts, faces, uv."""
    P = np.asarray(points, float); n = len(P); r = np.broadcast_to(radius, n); T = np.gradient(P, axis=0) if not closed else np.roll(P, -1, 0) - np.roll(P, 1, 0); T /= np.linalg.norm(T, axis=1, keepdims=True) + 1e-9
    N = np.zeros_like(P); v = np.cross(T[0], [0, 0, 1.0]); v = v if np.linalg.norm(v) > .1 else np.cross(T[0], [0, 1.0, 0]); v /= np.linalg.norm(v)
    for i in range(n): v = v - T[i] * v.dot(T[i]); v /= np.linalg.norm(v); N[i] = v
    B = np.cross(T, N); a = np.arange(m) / m * 2 * np.pi; ring = N[:, None] * np.cos(a)[None, :, None] + B[:, None] * np.sin(a)[None, :, None]; s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
    R = np.repeat(r[:, None], m, 1)
    if bark: q = np.stack([np.cos(a)[None].repeat(n, 0) * 1.7, np.sin(a)[None].repeat(n, 0) * 1.7, np.repeat(s[:, None], m, 1) / (r.mean() * 5)], -1) + seed * 9.7; R = R * (1 + bark * (fbm(q, 4) * 2 - 1) + bark * .7 * (np.abs(fbm(q * [2.4, 2.4, .5], 3) * 2 - 1) - .3))
    V = (P[:, None] + ring * R[..., None]).reshape(-1, 3); uv = np.stack([np.repeat(np.arange(m)[None] / m, n, 0), np.repeat(s[:, None], m, 1) / (2 * np.pi * r.mean())], -1).reshape(-1, 2); return V, grid_faces(n, m), uv
def join(parts):
    """[(verts, faces, uv)] in one mesh"""
    V, F, U, k = [], [], [], 0
    for v, f, u in parts: V.append(v); F.append(np.asarray(f) + k); U.append(u if u is not None else np.zeros((len(v), 2))); k += len(v)
    return np.concatenate(V), np.concatenate(F), np.concatenate(U)
def model(name, res='2k', at=(0, 0, 0), scale=1.0, turn=(0, 0, 0)):
    """A scanned model from Poly Haven. Returns its objects under one empty parent. scale: its longest side in units."""
    d = files(name)['gltf'][res]['gltf']; base = f'{TEX}/{name}_{res}'; os.makedirs(base, exist_ok=True); main = fetch(d['url'], f'{base}/{name}.gltf')
    for rel, e in d['include'].items(): os.makedirs(os.path.dirname(f'{base}/{rel}'), exist_ok=True); fetch(e['url'], f'{base}/{rel}')
    old = set(bpy.data.objects); bpy.ops.import_scene.gltf(filepath=main); new = [o for o in bpy.data.objects if o not in old]; bpy.context.view_layer.update()
    c = np.array([o.matrix_world @ Vector(v) for o in new if o.type == 'MESH' for v in o.bound_box]); lo, hi = c.min(0), c.max(0)
    e = bpy.data.objects.new(name, None); bpy.context.collection.objects.link(e); mid = Vector((lo + hi) / 2)
    for o in new:
        if o.parent is None: o.parent = e; o.matrix_parent_inverse = Matrix.Translation(-mid)
    e.scale = (scale / (hi - lo).max(),) * 3; e.location = at; e.rotation_euler = [math.radians(a) for a in turn]; return e
def deg(*a): return [math.radians(x) for x in a]

# ---- light and render
def area(name, at, size, power, group, look=(0, 0, 0)):
    d = bpy.data.lights.new(name, 'AREA'); d.energy = power; d.size = size; o = bpy.data.objects.new(name, d); o.location = at; o.rotation_euler = (Vector(look) - Vector(at)).to_track_quat('-Z', 'Y').to_euler(); bpy.context.collection.objects.link(o); o['group'] = group; o.visible_camera = False; return o
def rig(s, k):
    """Five lights around the object, scaled with its size k."""
    q = k * k * 60
    area('left', (-2.4 * k, -1.1 * k, .9 * k), .7 * k, 9 * q, 'left'); area('right', (2.4 * k, -1.1 * k, .9 * k), .7 * k, 9 * q, 'right'); area('top', (0, -.5 * k, 2.6 * k), .8 * k, 9 * q, 'top')
    for x, z, p in ((-1.7, .5, 1), (1.7, .5, 1), (0, 2.1, .8)): area('back', (x * k, 2.0 * k, z * k), .8 * k, 11 * q * p * s['back'], 'back')
def render(key, scale=1.0, samples=None, folder=OUT):
    from PIL import Image
    s = SCENES[key]; t0 = time.time(); bpy.ops.wm.read_factory_settings(use_empty=True); GLOW.clear(); sc = bpy.context.scene
    pr = bpy.context.preferences.addons['cycles'].preferences; pr.compute_device_type = 'OPTIX'; pr.get_devices()
    for d in pr.devices: d.use = d.type == 'OPTIX'
    sc.render.engine = 'CYCLES'; c = sc.cycles; c.device = 'GPU'; c.samples = samples or s['samples']; c.use_denoising = True; c.denoiser = 'OPENIMAGEDENOISE'; c.denoising_use_gpu = True; c.use_adaptive_sampling = True; c.adaptive_threshold = .02; c.max_bounces = 6; c.sample_clamp_indirect = 8
    sc.render.use_persistent_data = True; sc.render.film_transparent = True; H = int(s['high'] * scale) // 2 * 2; W = int(H * s['ratio']) // 2 * 2; sc.render.resolution_x, sc.render.resolution_y = W, H; sc.view_settings.view_transform = 'Raw'
    s['f'](); rig(s, s['size'])
    look, at = Vector(s['look']), Vector(s['cam']); cd = bpy.data.cameras.new('c'); co = bpy.data.objects.new('c', cd); bpy.context.collection.objects.link(co); co.location = at; co.rotation_euler = (look - at).to_track_quat('-Z', 'Y').to_euler(); sc.camera = co
    cd.sensor_fit = 'VERTICAL'; cd.angle_y = 2 * math.atan(s['size'] / 2 / (look - at).length); cd.clip_end = 1000
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True; bg = w.node_tree.nodes['Background']; bg.inputs[0].default_value = (1, 1, 1, 1)
    v = sc.view_layers[0]; v.use_pass_z = True; built = time.time() - t0
    lights = [o for o in bpy.data.objects if o.type == 'LIGHT']; f = sc.render.image_settings; f.file_format = 'OPEN_EXR'; f.color_depth = '16'; f.color_mode = 'RGBA'; got = {}
    def shot(name):
        sc.render.filepath = f'{OUT}/{key}_{name}.exr'; bpy.ops.render.render(write_still=True); im = bpy.data.images.load(sc.render.filepath); a = np.empty(W * H * 4, np.float32); im.pixels.foreach_get(a); bpy.data.images.remove(im); os.remove(sc.render.filepath); return a.reshape(H, W, 4)[::-1]
    gate = open(OUT + '/.gpu', 'w'); fcntl.flock(gate, fcntl.LOCK_EX); t1 = time.time() # one render at a time on the shared graphics card; building needs only the processor
    own = bool(GLOW) or any(o['group'] == 'own' for o in lights)
    for g in ('left', 'right', 'top', 'back', 'fill', 'own'):
        if g == 'own' and not own: got[g] = np.zeros((H, W, 4), np.float32); continue
        for o in lights: o.hide_render = o['group'] != g
        for x, p in GLOW: x.default_value = p if g == 'own' else 0
        bg.inputs[1].default_value = s['fill'] if g == 'fill' else 0; got[g] = shot(g)
    # Distance, from a flat material that shows it
    dm, n, l = new_mat('depth'); cdn = n.new('ShaderNodeCameraData'); mr = n.new('ShaderNodeMapRange'); d0 = (look - at).length; k = s['size'] * max(1, s['ratio'] * .6); mr.inputs['From Min'].default_value = d0 + k * .6; mr.inputs['From Max'].default_value = d0 - k * .6; e = n.new('ShaderNodeEmission'); l.new(cdn.outputs['View Distance'], mr.inputs[0]); l.new(mr.outputs[0], e.inputs[0]); l.new(e.outputs[0], n['Material Output'].inputs[0])
    v.material_override = dm; c.samples = 16; bg.inputs[1].default_value = 0
    for o in lights: o.hide_render = True
    depth = shot('depth'); gate.close(); t2 = time.time()
    alpha = np.clip(got['left'][..., 3], 0, 1); A = np.maximum(alpha, 1e-3)[..., None]; P = {g: np.maximum(got[g][..., :3], 0) / A for g in got}
    # One colour for all lights, one grey picture per light
    total = sum(P[g] / max(np.percentile(P[g].max(-1)[alpha > .5], 99), 1e-4) for g in P if g != 'own') + (P['own'] / max(np.percentile(P['own'].max(-1)[alpha > .5], 99.5), 1e-4) if own else 0)
    col = total / np.maximum(total.max(-1, keepdims=True), 1e-4); grey = {}; note = {}
    for g in P:
        i = (P[g] * col).sum(-1) / np.maximum((col * col).sum(-1), 1e-4); top = max(np.percentile(i[alpha > .5], 99.6), 1e-4) if P[g].any() else 1; note[g] = float(top); grey[g] = np.sqrt(np.clip(i / top, 0, 1) * (1 if g == 'own' else s['gain'])) * (alpha > .002)
    # The air around a flame shines too: that light goes in the picture of the own light, also beside the object
    raw = P['own'].max(-1) * alpha; warm = None
    if own and raw.max() > 0:
        peak = np.percentile(raw[raw > 0], 99.9); src = np.clip(raw / peak, 0, 1) * (raw > .3 * peak); m = max(src.sum() / (H * H), 1e-5); halo = sum(w * blur(src, r * H) for r, w in ((.010, .5), (.035, .9), (.095, 1.3))); halo = halo / max(np.percentile(halo[raw > .3 * peak], 50), 1e-5) * min(1, .30 + m * 6)
        edge = np.minimum.reduce([*np.broadcast_arrays(np.linspace(0, 1, W)[None], np.linspace(1, 0, W)[None], np.linspace(0, 1, H)[:, None], np.linspace(1, 0, H)[:, None])]); halo = halo * np.clip(edge / .05, 0, 1); grey['own'] = np.sqrt(np.clip(np.square(grey['own']) + halo, 0, 1))
        tone = (P['own'] * src[..., None]).sum((0, 1)); warm = tone / tone.max()
    # Colour goes on past the edge, so no dark line appears around the object
    near = blur(alpha, .006 * H); ext = blur(col * alpha[..., None], .006 * H) / np.maximum(near, 1e-4)[..., None]; out = np.clip(near * 40, 0, 1)[..., None] * (alpha < .05)[..., None]; hard = (alpha >= .05)[..., None]
    col = col * hard + (1 - hard) * (ext * out + (1 - out) * (warm if warm is not None else 0))
    # Fire is only light, it has no surface: everything goes the way of the shining air, and nothing has an edge
    if s['glow']:
        k = np.clip(raw / peak, 0, 1); grey['own'] = np.sqrt(np.clip(k * .82 + halo * .20, 0, 1)); t = np.clip(k / .12, 0, 1)[..., None]; col = col * t + warm * (1 - t); alpha = alpha * 0; A = np.full_like(A, 1e-3)
    to8 = lambda a: (np.clip(a, 0, 1) * 255 + .5).astype(np.uint8); three = lambda a: np.repeat(to8(a)[..., None], 3, -1)
    rows = [[to8(np.sqrt(col)), three(alpha), three(np.clip(depth[..., 0] / A[..., 0], 0, 1))], [three(grey[g]) for g in ('left', 'right', 'top')], [three(grey[g]) for g in ('back', 'fill', 'own')]]
    atlas = Image.fromarray(np.concatenate([np.concatenate(r, 1) for r in rows], 0)); path = f'{folder}/{key}.webp'; atlas.save(path, quality=82, method=4)
    # What the renderer will make of it: light from the left, a rim from behind, some fill
    lin = col * (np.square(grey['left']) * 1.0 + np.square(grey['back']) * .55 + np.square(grey['fill']) * .12 + np.square(grey['own']) * 1.2)[..., None]; y, x = np.mgrid[0:H, 0:W]; bgd = (np.exp(-(((x / W - .5) * s['ratio']) ** 2 + (y / H - .45) ** 2) * 3) * .05)[..., None] * np.array([1, .62, .35])
    Image.fromarray(to8((lin * A + bgd * (1 - A)) ** (1 / 2.2))).save(f'{OUT}/{key}_preview.webp', quality=88)
    print(f'{key} {W}x{H} build {built:.0f}s render {t2 - t1:.0f}s total {time.time() - t0:.0f}s atlas {os.path.getsize(path) // 1024} KB cover {alpha.mean():.2f}', flush=True)
def blur(a, sigma):
    """Soft picture, for a grey (h,w) or colour (h,w,3) array. sigma in pixels."""
    h, w = a.shape[:2]; fy, fx = np.fft.fftfreq(h * 2)[:, None], np.fft.rfftfreq(w * 2)[None]; g = np.exp(-2 * (np.pi * sigma) ** 2 * (fx ** 2 + fy ** 2)); one = lambda c: np.fft.irfft2(np.fft.rfft2(c, (h * 2, w * 2)) * g, (h * 2, w * 2))[:h, :w]
    return np.maximum(one(a) if a.ndim == 2 else np.stack([one(a[..., i]) for i in range(3)], -1), 0)
def main():
    """python make.py [--low] key..."""
    import glob, importlib
    for f in sorted(glob.glob(HERE + '/scenes_*.py')): importlib.import_module(os.path.basename(f)[:-3])
    low = '--low' in sys.argv; keys = [a for a in sys.argv[1:] if a != '--low']; unknown = [k for k in keys if k not in SCENES]
    if unknown or not keys: raise SystemExit(f'{main.__doc__}\nunknown: {" ".join(unknown) or "-"}\nkeys: {" ".join(SCENES)}')
    for k in keys: render(k, .5, 32) if low else render(k, folder=ART)
