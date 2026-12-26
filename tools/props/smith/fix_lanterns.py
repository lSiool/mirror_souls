r"""Две лампы кузнеца (модели автора из Tripo, 2026-12-27): правка косяков → .glb для игры.

  "$MS_BLENDER" -b --factory-startup --python tools/props/smith/fix_lanterns.py -- <round|square> <модель из Tripo.glb> <куда.glb>

Квадратная: у Tripo с одной стороны глухая панель без креста — левая половина корпуса взята зеркально с правой; стёкол не было — четыре
листа материала glass; литое пламя убрано. Круглая: колба была непрозрачной с нарисованным огнём — точёное стекло по её же профилю;
сетка-проволока рвалась сзади — два новых кольца вокруг колбы.
Начало модели — в верхе дужки (за неё висит), высота HEIGHT. Пустышка Flame — низ огонька: сам огонёк и свет ставит WallLantern.
"""
import math
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector

KIND, SRC, OUT = sys.argv[sys.argv.index('--') + 1:][:3]
HEIGHT = {'round': 0.52, 'square': 0.46}[KIND]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
o = next(x for x in bpy.data.objects if x.type == 'MESH')
o.data.transform(o.matrix_world)
o.parent = None
o.matrix_world.identity()
iron = o.data.materials[0]
iron.name = 'lantern'
image = next(n.image for n in iron.node_tree.nodes if n.type == 'TEX_IMAGE' and n.image.colorspace_settings.name == 'sRGB')
W, H = image.size
pixels = np.array(image.pixels[:], 'f4').reshape(H, W, 4)
bm = bmesh.new()
bm.from_mesh(o.data)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
uv = bm.loops.layers.uv.active


def islands():
    seen, out = set(), []
    for v in bm.verts:
        if v in seen:
            continue
        stack, group = [v], []
        seen.add(v)
        while stack:
            q = stack.pop()
            group.append(q)
            for e in q.link_edges:
                w = e.other_vert(q)
                if w not in seen:
                    seen.add(w)
                    stack.append(w)
        lo = [min(q.co[i] for q in group) for i in range(3)]
        hi = [max(q.co[i] for q in group) for i in range(3)]
        out.append((group, lo, hi))
    return out


def find(lo, hi):
    """Кусок по габаритам (± 4 мм от высоты 1)."""
    hit = [g for g, a, b in islands() if all(abs(a[i] - lo[i]) < 0.004 and abs(b[i] - hi[i]) < 0.004 for i in range(3))]
    assert len(hit) == 1, (lo, hi, len(hit))
    return hit[0]


def colour(f):
    c = sum((l[uv].uv for l in f.loops), Vector((0, 0))) / len(f.loops)
    return pixels[int(c.y % 1 * (H - 1)), int(c.x % 1 * (W - 1)), :3]


def drop(verts):
    bmesh.ops.delete(bm, geom=list(verts), context='VERTS')


def dark_spot():
    """Точка развёртки с ровным тёмным железом."""
    best = min((f for f in bm.faces if f.calc_area() > 2e-5), key=lambda f: abs(float(colour(f).mean()) - 0.16) + float(np.ptp(colour(f))))
    return sum((l[uv].uv for l in best.loops), Vector((0, 0))) / len(best.loops)


SPOT = dark_spot()
sheets = []                                              # стекло: (точка, u, v) по сетке строк
if KIND == 'square':
    MID = 0.0055                                         # середина окон по x
    drop(find((-0.042, -0.038, 0.236), (0.034, 0.039, 0.427)))          # литое пламя
    body = [v for g, a, b in islands() for v in g
            if b[2] < 0.59 and not (a[0] > -0.1 and b[0] < 0.1 and a[1] > -0.1 and b[1] < 0.1)]
    geom = set(body) | {e for v in body for e in v.link_edges} | {f for v in body for f in v.link_faces}
    bmesh.ops.bisect_plane(bm, geom=list(geom), plane_co=(MID, 0, 0), plane_no=(1, 0, 0), clear_inner=True, dist=1e-5)
    candle = lambda a, b: a[0] > -0.1 and b[0] < 0.1 and a[1] > -0.1 and b[1] < 0.1
    half = [v for g, a, b in islands() for v in g if b[2] < 0.59 and not candle(a, b)]
    copy = bmesh.ops.duplicate(bm, geom=half + list({e for v in half for e in v.link_edges}) + list({f for v in half for f in v.link_faces}))['geom']
    for v in (g for g in copy if isinstance(g, bmesh.types.BMVert)):
        v.co.x = 2 * MID - v.co.x
    bmesh.ops.reverse_faces(bm, faces=[g for g in copy if isinstance(g, bmesh.types.BMFace)])
    bmesh.ops.remove_doubles(bm, verts=[v for v in bm.verts if abs(v.co.x - MID) < 1e-4], dist=2e-4)
    for f in bm.faces:                                   # изнутри рамы были закрашены «под стекло»
        p = f.calc_center_median()
        if 0.13 < p.z < 0.59 and max(abs(p.x - MID), abs(p.y)) > 0.13 and colour(f).mean() > 0.34:
            for l in f.loops:
                l[uv].uv = SPOT
    R, A, Z = 0.2, 0.158, (0.155, 0.54)
    for k in range(4):
        c, s = round(math.cos(k * math.pi / 2)), round(math.sin(k * math.pi / 2))
        put = lambda a, z: (MID + c * a + s * R, s * a - c * R, z)
        sheets.append([[(put(-A, z), 0, v), (put(A, z), 1, v)] for z, v in ((Z[0], 0), (Z[1], 1))])
    FLAME = (-0.004, -0.002, 0.262)
else:
    globe = find((-0.132, -0.131, 0.211), (0.136, 0.132, 0.493))
    at = Vector((0.002, 0.0))
    rings = {}
    for v in globe:
        z = round((v.co.z - 0.211) / 0.012)
        rings[z] = max(rings.get(z, 0), (v.co.xy - at).length)
    zs = np.array(sorted(rings), 'f8')
    rs = np.array([rings[z] for z in sorted(rings)], 'f8')
    radius = lambda z: float(np.interp((z - 0.211) / 0.012, zs, rs))
    drop(globe)
    drop(find((-0.135, -0.155, 0.207), (0.098, 0.132, 0.401)))          # рваные проволоки
    drop(find((-0.099, -0.141, 0.208), (0.136, 0.138, 0.398)))
    drop(find((-0.232, -0.073, 0.319), (-0.163, 0.009, 0.346)))         # петля, что торчала вбок
    for side in (1, -1):
        path = []
        for i in range(56):
            t = 2 * math.pi * i / 56
            z = 0.306 + side * 0.084 * math.sin(t)
            r = radius(z) + 0.006
            path.append(Vector((at.x + r * math.sin(t), at.y - r * math.cos(t), z)))
        loops = []
        for i, p in enumerate(path):
            along = (path[(i + 1) % 56] - path[i - 1]).normalized()
            out = Vector((p.x - at.x, p.y - at.y, 0)).normalized()
            up = along.cross(out).normalized()
            out = up.cross(along)
            loops.append([bm.verts.new(p + 0.0042 * (math.cos(a) * out + math.sin(a) * up)) for a in (2 * math.pi * j / 6 for j in range(6))])
        for i in range(56):
            for j in range(6):
                q = (loops[i][j], loops[i][(j + 1) % 6], loops[(i + 1) % 56][(j + 1) % 6], loops[(i + 1) % 56][j])
                f = bm.faces.new(q)
                f.smooth = True
                for l in f.loops:
                    l[uv].uv = SPOT
                f.normal_update()
                if f.normal.dot(f.calc_center_median() - (path[i] + path[(i + 1) % 56]) / 2) < 0:
                    f.normal_flip()
    lathe = []
    for i in range(17):
        z = 0.213 + (0.49 - 0.213) * i / 16
        lathe.append([((at.x + radius(z) * math.sin(t), at.y - radius(z) * math.cos(t), z), j / 32, i / 16) for j, t in ((j, 2 * math.pi * j / 32) for j in range(33))])
    sheets.append(lathe)
    FLAME = (0.0, 0.0, 0.272)

# старое стекло: почти прозрачное, копоть к краям и сверху, разводы
rng = np.random.default_rng(7)
n = 256
yy, xx = np.mgrid[0:n, 0:n] / (n - 1)
spots = sum(np.kron(rng.random((2 ** k, 2 ** k)), np.ones((n // 2 ** k,) * 2)) / 2 ** (k - 2) for k in range(2, 6))
for _ in range(10):
    spots = (spots + np.roll(spots, 3, 0) + np.roll(spots, -3, 0) + np.roll(spots, 3, 1) + np.roll(spots, -3, 1)) / 5
spots = (spots - spots.min()) / np.ptp(spots)
edge = np.maximum(np.abs(yy * 2 - 1), np.abs(xx * 2 - 1) if KIND == 'square' else 0) ** 6
alpha = np.clip(0.10 + 0.16 * spots + 0.42 * edge + 0.18 * yy ** 3, 0, 0.75)
rgb = np.array([0.80, 0.70, 0.52]) * (1 - 0.72 * np.clip(edge + 0.5 * yy ** 3, 0, 1))[..., None]
picture = bpy.data.images.new('lantern_glass', n, n, alpha=True)
picture.pixels = np.dstack([rgb, alpha]).astype('f4').ravel()
picture.pack()
glass = bpy.data.materials.new('glass')
glass.use_nodes = True
shade = glass.node_tree.nodes['Principled BSDF']
tex = glass.node_tree.nodes.new('ShaderNodeTexImage')
tex.image = picture
glass.node_tree.links.new(tex.outputs['Color'], shade.inputs['Base Color'])
glass.node_tree.links.new(tex.outputs['Alpha'], shade.inputs['Alpha'])
shade.inputs['Roughness'].default_value = 0.18
glass.surface_render_method = 'BLENDED'
o.data.materials.append(glass)
for grid in sheets:
    rows = [[(bm.verts.new(p), u, v) for p, u, v in row] for row in grid]
    for a, b in zip(rows, rows[1:]):
        for i in range(len(a) - 1):
            q = (a[i], a[i + 1], b[i + 1], b[i])
            f = bm.faces.new([x[0] for x in q])
            f.material_index, f.smooth = 1, True
            for l, x in zip(f.loops, q):
                l[uv].uv = (x[1], x[2])

top = max(v.co.z for v in bm.verts)
k = HEIGHT / (top - min(v.co.z for v in bm.verts))
axis = Vector((FLAME[0], FLAME[1]))
move = lambda p: Vector(((p[0] - axis.x) * k, (p[1] - axis.y) * k, (p[2] - top) * k))
for v in bm.verts:
    v.co = move(v.co)
for f in bm.faces:
    f.smooth = True
for e in bm.edges:                                       # жёсткие грани железа: без них по плоскостям ползут блики
    e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0) < math.radians(38)
bm.normal_update()
bm.to_mesh(o.data)
o.data.normals_split_custom_set([(0, 0, 0)] * len(o.data.loops))
o.name = 'SmithLantern'
flame = bpy.data.objects.new('Flame', None)
flame.location = move(FLAME)
bpy.context.scene.collection.objects.link(flame)
bumps = [n.inputs['Color'].links[0].from_node.image for n in iron.node_tree.nodes if n.type == 'NORMAL_MAP']
for i in bpy.data.images:
    if i.name != 'lantern_glass':
        i.name = 'color' if i == image else 'normal' if i in bumps else 'metal_rough'
    if i.size[0] > 1024:
        i.scale(1024, 1024)
        i.pack()
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_image_format='WEBP', export_yup=True)
print('LANTERN', KIND, 'граней', len(o.data.polygons), 'масштаб', round(k, 3))
