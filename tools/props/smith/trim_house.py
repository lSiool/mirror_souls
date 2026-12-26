r"""Дом кузнеца из Tripo -> модель для двора: короче вглубь.
  "$MS_BLENDER" -b --factory-startup --python tools/props/smith/trim_house.py -- <исходник.glb> <выход.glb>
Стены, конёк и навес вглубь одинаковы, поэтому вынут кусок из середины (CUT, единицы файла) и задняя часть придвинута: правая труба
(над горном), задние столбы и задний фронтон целы. С куском ушли окно и половина лавки под навесом, остаток лавки
убран: там встаёт горн; шпиль на коньке убран.
Добавлена только подкладка под черепицу навеса: в крыше были сквозные дырки."""
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform

CUT = (-0.135, 0.015)
SPIRE = 0.585              # выше конька у переднего фронтона — только шпиль
src, out = sys.argv[-2:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
o = next(o for o in bpy.data.objects if o.type == 'MESH')
bpy.context.view_layer.objects.active = o
o.select_set(True)
bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bm = bmesh.new()
bm.from_mesh(o.data)
for y in CUT:
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, y, 0), plane_no=(0, 1, 0))
bmesh.ops.delete(bm, geom=[f for f in bm.faces if CUT[0] < f.calc_center_median().y < CUT[1]], context='FACES')
spire = [v for v in bm.verts if v.co.z > SPIRE and -0.3 < v.co.x < -0.18 and v.co.y < -0.27]
print('шпиль, вершин:', len(spire))
bmesh.ops.delete(bm, geom=spire, context='VERTS')
for v in bm.verts:
    if v.co.y >= CUT[1] - 1e-6:
        v.co.y -= CUT[1] - CUT[0]

bmesh.ops.delete(bm, geom=[f for f in bm.faces if all(-0.036 < v.co.x < 0.02 and -0.14 < v.co.y < -0.03 and v.co.z < 0.145 for v in f.verts)
                           and max(v.co.z for v in f.verts) > 0.016], context='FACES')           # остаток лавки
uv = bm.loops.layers.uv.active
bmesh.ops.triangulate(bm, faces=bm.faces[:])
bm.faces.ensure_lookup_table()
tree = BVHTree.FromBMesh(bm)
known = list(bm.faces)


def quad(points, like, side, wrap=None):
    """Плитка с той же картинкой, что у поверхности в точке like (луч оттуда по side)."""
    hit, _, index, _ = tree.ray_cast(Vector(like), Vector(side))
    f = known[index]
    a = [l.vert.co for l in f.loops]
    t = [Vector((*l[uv].uv, 0)) for l in f.loops]
    centre = sum((Vector(p) for p in points), Vector()) / 4
    new = bm.faces.new([bm.verts.new(p) for p in points])
    new.material_index = f.material_index
    for l in new.loops:
        l[uv].uv = barycentric_transform(hit + (l.vert.co - centre) * (0 if wrap else 1), *a, *t).xy
    return new


def steps(a, b, d):
    n = max(1, round((b - a) / d))
    return [a + (b - a) * k / n for k in range(n + 1)]



def top(x, y):
    h = [tree.ray_cast(Vector((x + dx, y + dy, 0.35)), Vector((0, 0, -1)))[0] for dx in (-0.012, 0, 0.012) for dy in (-0.012, 0, 0.012)]
    h = sorted(p.z for p in h if p and p.z > 0.24)
    return h[0] - 0.006 if len(h) > 4 else None


xs, ys = steps(0.0, 0.465, 0.012), steps(-0.265, 0.145, 0.012)   # подкладка под черепицу
grid = {(i, j): top(x, y) for i, x in enumerate(xs) for j, y in enumerate(ys)}
for i in range(len(xs) - 1):
    for j in range(len(ys) - 1):
        c = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
        if all(grid[k] for k in c):
            quad([(xs[a], ys[b], grid[a, b]) for a, b in c], (0.25, -0.06, 0.4), (0, 0, -1), wrap=True)

bm.to_mesh(o.data)
bm.free()
print('граней:', len(o.data.polygons), 'габариты:', [round(d, 3) for d in o.dimensions])
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_image_format='AUTO')
