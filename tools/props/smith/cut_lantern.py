r"""Фонарь кузнеца: лампа со столба двора (prop_lanternpost.glb) отдельной моделью — без столба, перекладины и чеснока.

  "$MS_BLENDER" -b --factory-startup --python tools/props/smith/cut_lantern.py

Начало модели — в верхе дужки (за неё висит), высота с дужкой — HEIGHT. Стекло — отдельный материал glass: его зажигает WallLantern.
"""
import pathlib

import bpy
import bmesh

HERE = pathlib.Path(__file__).resolve().parents[3] / 'assets/props'
HEIGHT = 0.52
Y, LOW, HIGH = -0.088, -0.1545, 0.262           # лампа: y меньше (дальше — подкос и столб), z — от донца до дужки
AXIS, GLASS = -0.179, (-0.078, 0.047, 0.0535)   # ось лампы (y); стекло: z от, до, радиус
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(HERE / 'lanternpost/prop_lanternpost.glb'))
o = next(x for x in bpy.data.objects if x.type == 'MESH')
o.data.transform(o.matrix_world)
o.matrix_world.identity()
glass = o.data.materials[0].copy()
glass.name = 'glass'
o.data.materials[0].name = 'lantern'
o.data.materials.append(glass)
bm = bmesh.new()
bm.from_mesh(o.data)
inside = lambda p: p.y < Y and LOW < p.z < HIGH
bmesh.ops.delete(bm, geom=[f for f in bm.faces if not inside(f.calc_center_median())], context='FACES')
bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')
for f in bm.faces:
    c = f.calc_center_median()
    f.material_index = int(GLASS[0] < c.z < GLASS[1] and (c.x ** 2 + (c.y - AXIS) ** 2) ** 0.5 < GLASS[2])
top = max(v.co.z for v in bm.verts)
low = min(v.co.z for v in bm.verts)
k = HEIGHT / (top - low)
for v in bm.verts:
    v.co = (v.co.x * k, (v.co.y - AXIS) * k, (v.co.z - top) * k)
bm.to_mesh(o.data)
o.name = 'SmithLantern'
print('LANTERN граней', len(o.data.polygons), 'стекло', sum(p.material_index for p in o.data.polygons), 'масштаб', round(k, 3))
bpy.ops.export_scene.gltf(filepath=str(HERE / 'smith/prop_smith_lantern.glb'), export_format='GLB', export_yup=True, export_image_format='WEBP')
