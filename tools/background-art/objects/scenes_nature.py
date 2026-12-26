"""Nature that stands behind any theme"""
from kit import *

@scene('hutanpinus', ratio=16 / 9, high=900, size=1.0, cam=(0, -6, .16), look=(0, 0, .42), samples=48, back=1.3)
def _():
    g = np.random.default_rng(5); keep = TEX + '/pinus.blend'
    if not os.path.exists(keep): # the scan is 480 MB: keep only its two lighter trees
        a = model('fir_tree_01', '1k'); bpy.context.view_layer.update(); two = sorted((o for o in a.children_recursive if o.type == 'MESH'), key=lambda o: len(o.data.polygons))[:2]
        for i, o in enumerate(two): m = o.matrix_world.copy(); o.parent = None; o.data.transform(m); o.matrix_world = Matrix(); o.name = f'pine{i}'
        bpy.data.libraries.write(keep, set(two), compress=False)
        for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    with bpy.data.libraries.load(keep) as (src, dst): dst.objects = [n for n in src.objects if n == 'pinus1'] # one full tree, turned and sized, is enough
    kinds = []
    for o in dst.objects: b = np.array(o.bound_box); kinds.append((o.data, b[:, 2].min(), b[:, 2].max() - b[:, 2].min(), b[:, 0].mean(), b[:, 1].mean()))
    def tree(x, y, h, turn):
        d, lo, high, mx, my = kinds[int(g.integers(len(kinds)))]; o = bpy.data.objects.new('tree', d); bpy.context.collection.objects.link(o); o.matrix_world = Matrix.Translation((x, y, .11 - .05 * (6 + y))) @ Matrix.Rotation(turn, 4, 'Z') @ Matrix.Scale(h / high, 4) @ Matrix.Translation((-mx, -my, -lo))
    for y, n, h, gap in ((-.6, 9, .92, .55), (.4, 17, .80, .36), (1.4, 26, .72, .18), (2.8, 42, .70, .05), (4.6, 64, .74, 0)):
        wide = 1.15 * (1 + (y + 6) / 6 * .1) * (6 + y) / 6
        for i in range(n):
            x = (i + g.uniform(.1, .9)) / n * 2 - 1
            if abs(x) < gap: continue
            tree(x * wide, y + g.uniform(-.3, .3), h * g.uniform(.7, 1.25) * (.72 + .5 * abs(x)), g.uniform(0, 6.3))
