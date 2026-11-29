"""Зубам — свой материал (слоновая кость) вместо цвета, снятого с текстуры TRELLIS (там тёмная пасть).

  "/d/Blender/blender.exe" -b --python tools/characters/rig/teeth_material.py -- <blend> <teeth.json> [расстояние_м]

teeth.json: {"teeth": [[[x,y,z], ...], ...]} — вершины каждого зуба в координатах модели (м), например зубы из сцены
ручной правки, перенесённые по габаритам. Грани сетки Werewolf_Young, чьи центры лежат ближе `расстояние` (по умолчанию
3 мм) к поверхности зубов (выпуклая оболочка каждого зуба), получают слот материала «Teeth». Экспорт — export_hybrid.py
(он сохраняет дополнительные слоты).
"""
import bpy, bmesh, json, sys
from mathutils import Vector
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.open_mainfile(filepath=argv[0])
teeth = json.load(open(argv[1], encoding="utf-8"))["teeth"]
dist = float(argv[2]) if len(argv) > 2 else 0.003
ob = bpy.data.objects["Werewolf_Young"]; me = ob.data; mw = ob.matrix_world

bm = bmesh.new()
for t in teeth:
    vs = [bm.verts.new(Vector(p)) for p in t]
    bmesh.ops.convex_hull(bm, input=vs)
bm.normal_update()
tree = BVHTree.FromBMesh(bm)
lo = Vector([min(p[i] for t in teeth for p in t) - 0.01 for i in range(3)])
hi = Vector([max(p[i] for t in teeth for p in t) + 0.01 for i in range(3)])

mat = bpy.data.materials.get("Teeth") or bpy.data.materials.new("Teeth")
mat.use_nodes = True
b = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
b.inputs["Base Color"].default_value = (0.6, 0.54, 0.42, 1.0)
b.inputs["Roughness"].default_value = 0.55
if mat.name not in [m.name for m in me.materials if m]:
    me.materials.append(mat)
slot = [m.name if m else "" for m in me.materials].index(mat.name)
n = 0
for p in me.polygons:
    c = mw @ p.center
    if not all(lo[i] < c[i] < hi[i] for i in range(3)):
        continue
    hit = tree.find_nearest(c)
    if hit[0] is not None and hit[3] <= dist:
        p.material_index = slot; n += 1
bm.free()
bpy.ops.wm.save_mainfile()
print("TEETH faces", n, "slot", slot, "teeth", len(teeth))
