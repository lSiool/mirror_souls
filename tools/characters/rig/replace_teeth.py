"""Заменить зубы, оплывшие при упрощении сетки, исходными чистыми зубами из сцены ручной правки.

  "/d/Blender/blender.exe" -b --python tools/characters/rig/replace_teeth.py -- <rig.blend> <правка.blend> [префикс_зубов]

<правка.blend> — сцена, где правили тяжёлую сетку (тело Mesh_0 + зубы Tooth_*; так экспортировали в чистовик).
Перенос по габаритам (рост и центр x/y, стопы на пол) — тем же путём, каким шла сетка через конвейер.
Старые оплывшие зубы НЕ удаляются (они короче новых и прячутся внутри; удаление рвало нёбо и десну).
С флагом `cut` удаляются только грани строго внутри оболочек зубов. Новые зубы входят в ту же сетку, материал «Teeth»
(слоновая кость), вес — 100 % на mixamorig_Head. Потом export_hybrid.py.
"""
import bpy, bmesh, sys
from mathutils import Vector
from mathutils.bvhtree import BVHTree

argv = sys.argv[sys.argv.index("--") + 1:]
rig_path, src_path = argv[0], argv[1]
cut = "cut" in argv
argv = [a for a in argv if a != "cut"]
prefix = argv[2] if len(argv) > 2 else "Tooth_"
bpy.ops.wm.open_mainfile(filepath=rig_path)
ob = bpy.data.objects["Werewolf_Young"]; me = ob.data; mw = ob.matrix_world; mwi = mw.inverted()

with bpy.data.libraries.load(src_path) as (src, dst):
    dst.objects = [n for n in src.objects if n == "Mesh_0" or n.startswith(prefix)]
objs = [o for o in dst.objects if o]
teeth = [o for o in objs if o.name.startswith(prefix)]


def bb(pts):
    return (Vector([min(p[i] for p in pts) for i in range(3)]), Vector([max(p[i] for p in pts) for i in range(3)]))


flo, fhi = bb([o.matrix_basis @ v.co for o in objs for v in o.data.vertices])
glo, ghi = bb([mw @ v.co for v in me.vertices])
s = (ghi.z - glo.z) / (fhi.z - flo.z)


def mp(p):
    return Vector(((p.x - (flo.x + fhi.x) / 2) * s + (glo.x + ghi.x) / 2,
                   (p.y - (flo.y + fhi.y) / 2) * s + (glo.y + ghi.y) / 2,
                   (p.z - flo.z) * s + glo.z))


# оболочки зубов — чтобы найти оплывшие остатки
hb = bmesh.new()
for t in teeth:
    bmesh.ops.convex_hull(hb, input=[hb.verts.new(mp(t.matrix_basis @ v.co)) for v in t.data.vertices])
hb.normal_update()
tree = BVHTree.FromBMesh(hb)

bm = bmesh.new(); bm.from_mesh(me)
dead = []
for f in bm.faces:
    c = mw @ f.calc_center_median()
    loc, nor, idx, d = tree.find_nearest(c)
    if loc is None:
        continue
    if cut and (c - loc).dot(nor) < -0.0005:
        dead.append(f)
bmesh.ops.delete(bm, geom=dead, context="FACES")
loose = [v for v in bm.verts if not v.link_faces]
bmesh.ops.delete(bm, geom=loose, context="VERTS")

mat = bpy.data.materials.get("Teeth") or bpy.data.materials.new("Teeth")
mat.use_nodes = True
b = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
b.inputs["Base Color"].default_value = (0.6, 0.54, 0.42, 1.0)
b.inputs["Roughness"].default_value = 0.55
if mat.name not in [m.name for m in me.materials if m]:
    me.materials.append(mat)
slot = [m.name if m else "" for m in me.materials].index(mat.name)

deform = bm.verts.layers.deform.verify()
head = ob.vertex_groups.get("mixamorig_Head") or ob.vertex_groups.new(name="mixamorig_Head")
new_faces = 0
for t in teeth:
    vm = {}
    for v in t.data.vertices:
        nv = bm.verts.new(mwi @ mp(t.matrix_basis @ v.co))
        nv[deform][head.index] = 1.0
        vm[v.index] = nv
    for p in t.data.polygons:
        try:
            f = bm.faces.new([vm[i] for i in p.vertices]); f.material_index = slot; f.smooth = True; new_faces += 1
        except ValueError:
            pass
bm.normal_update(); bm.to_mesh(me); bm.free(); hb.free()
bpy.ops.wm.save_mainfile()
print("TEETH removed", len(dead), "faces; added", len(teeth), "teeth,", new_faces, "faces; scale", round(s, 4))
