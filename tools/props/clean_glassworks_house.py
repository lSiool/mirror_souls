"""Дом стекольщика после TRELLIS.2 -> модель для двора (chapel_yard, build_village.py).

  "$MS_BLENDER" -b --python tools/props/clean_glassworks_house.py -- <исходник.glb> <prop_glassworks_house.glb>

Обрывки мха и коры, повисшие на балке и столбах, прижимаются к своей поверхности; в стене между мастерской и жилой частью
вырезается проём (дверь — отдельный узел двора, сюда уходит стекольщик); стены и потолок мастерской — свой материал темнее:
рыжие доски из картинки ночью горели от печи. Числа — координаты исходника (дом шириной ~1).
"""
import json
import struct
import sys
import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.geometry import barycentric_transform

src, out = sys.argv[sys.argv.index('--') + 1:][:2]
DOOR_Y, DOOR_TOP = (-0.1396, -0.0396), -0.256    # проём: по глубине и верх
INSIDE = (0.40, 0.43, 0.46, 1.0)                 # множитель цвета стен мастерской

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
o = next(o for o in bpy.data.objects if o.type == 'MESH')
bpy.context.view_layer.objects.active = o
o.select_set(True)
o.data.transform(o.matrix_world)
o.matrix_world.identity()
bm = bmesh.new()
bm.from_mesh(o.data)
for v in bm.verts:
    c = v.co
    if 0.17 < c.x < 0.27 and c.y < -0.165 and -0.19 < c.z < -0.098:          # обрывок на балке
        c.y, c.z = max(c.y, -0.1935), max(c.z, -0.1435)
    if -0.10 < c.x < 0.065 and -0.130 < c.z < -0.090:                        # под выпусками балок
        c.y = max(c.y, -0.1885)
    if -0.43 < c.z < -0.21 and -0.19 < c.y < -0.12:                         # полосы коры у столбов
        if -0.1345 < c.x < -0.09:
            c.x = -0.1345
        elif -0.02 < c.x < 0.045:
            c.x = 0.045
        elif 0.065 < c.x < 0.10:
            c.x = 0.065
        elif 0.39 < c.x < 0.429:
            c.x = 0.429
# остатки зелени на балке — рисунком чистых досок правее, на той же высоте
uv = bm.loops.layers.uv.active
bm.faces.ensure_lookup_table()
tree = BVHTree.FromBMesh(bm)


def paint(x, z):
    """Точка текстуры, что видна спереди в (x, z)."""
    at, _, i, _ = tree.ray_cast(Vector((x, -0.4, z)), Vector((0, 1, 0)))
    tri = bm.faces[i].loops
    a = barycentric_transform(at, *(q.vert.co for q in tri), *(q[uv].uv.to_3d() for q in tri))
    return a.to_2d()


patches = []
for f in bm.faces:
    c = f.calc_center_median()
    for x0, x1, z0, z1, shift in ((-0.095, -0.025, -0.131, -0.0925, 0.16), (0.005, 0.056, -0.131, -0.0925, 0.08),
                                  (0.175, 0.262, -0.146, -0.100, 0.10)):
        if x0 < c.x < x1 and z0 < c.z < z1 and c.y < -0.17:
            spots = [paint(q.vert.co.x + shift, q.vert.co.z) for q in f.loops]
            if max((s - spots[0]).length for s in spots) > 0.06:       # углы попали на разные куски развёртки
                spots = [paint(c.x + shift, c.z)] * len(spots)
            patches.append((f, spots))
for f, spots in patches:
    for loop, s in zip(f.loops, spots):
        loop[uv].uv = s
for co, no in (((0, DOOR_Y[0], 0), (0, 1, 0)), ((0, DOOR_Y[1], 0), (0, 1, 0)), ((0, 0, DOOR_TOP), (0, 0, 1))):
    near = [f for f in bm.faces if all(-0.17 < v.co.x < -0.11 for v in f.verts)]
    geom = near + list({e for f in near for e in f.edges}) + list({v for f in near for v in f.verts})
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no)
gone = []
for f in bm.faces:
    c = f.calc_center_median()
    if -0.17 < c.x < -0.12 and DOOR_Y[0] < c.y < DOOR_Y[1] and -0.445 < c.z < DOOR_TOP:
        gone.append(f)
bmesh.ops.delete(bm, geom=gone, context='FACES')
dark = o.data.materials[0].copy()
dark.name = 'inside'
o.data.materials[0].name = 'house'
o.data.materials.append(dark)
n = 0
for f in bm.faces:
    c = f.calc_center_median()
    if -0.1365 < c.x < 0.455 and -0.165 < c.y < 0.2 and -0.445 < c.z < -0.095 and f.normal.z < 0.7:
        if c.y > -0.148 and not (c.x > 0.425 and c.y < -0.13):               # столбы остаются светлыми
            f.material_index, n = 1, n + 1
bm.to_mesh(o.data)
print('HOUSE вырезано', len(gone), 'внутри', n, 'всего', len(bm.faces))
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True)

raw = open(out, 'rb').read()
size = struct.unpack('<I', raw[12:16])[0]
doc = json.loads(raw[20:20 + size])
for m in doc['materials']:
    pbr = m['pbrMetallicRoughness']
    pbr['metallicFactor'] = 0.0
    if m['name'] == 'inside':
        pbr['baseColorFactor'] = INSIDE
text = json.dumps(doc, separators=(',', ':')).encode()
text += b' ' * (-len(text) % 4)
rest = raw[20 + size:]
open(out, 'wb').write(raw[:8] + struct.pack('<I', 20 + len(text) + len(rest)) + struct.pack('<I', len(text)) + b'JSON' + text + rest)
