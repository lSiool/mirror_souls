"""Ручные правки из файла проверки рига (werewolf_rig_check.blend) → рабочий риг для выгрузки.

  "/d/Blender/blender.exe" -b --factory-startup --disable-autoexec --python tools/characters/rig/adopt_check_edits.py -- \
      <check.blend> <out_rig.blend> [перед_y перед_z]

Автор правит модель руками в файле проверки (сшивает сетку, двигает кости, глаза, веса). Здесь из этого файла
делается чистый рабочий риг; сам файл проверки не меняется:
  - лишние скелеты (копии вроде «Werewolf_Rig.001») удаляются — остаются Werewolf_Rig и сетки под ним;
  - действие и поза сняты (покой — как в edit-режиме);
  - объект скелета возвращается в начало координат (случайный сдвиг объекта утопил бы модель в пол);
  - кость челюсти: голова (ось поворота) — как поставил автор, хвост — вперёд к «переду» пасти (по умолчанию
    −0.25 1.74, как в add_jaw.py), в плоскости YZ, roll по мировому Z. Код игры (actors/enemies/jaw.gd) удлиняет
    челюсть вдоль кости и сдвигает её вдоль кости вперёд — кость должна смотреть к подбородку.
"""
import bpy, sys
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
src, out = argv[0], argv[1]
FY, FZ = (float(argv[2]), float(argv[3])) if len(argv) >= 4 else (-0.25, 1.74)

bpy.ops.wm.open_mainfile(filepath=src)
rig = bpy.data.objects["Werewolf_Rig"]
for o in list(bpy.data.objects):
    if o.type == "ARMATURE" and o != rig:
        print("REMOVE", o.name)
        bpy.data.objects.remove(o)
for a in list(bpy.data.actions):
    if a.users == 0:
        bpy.data.actions.remove(a)

print("RIG LOC", tuple(round(x, 4) for x in rig.location), "-> 0")
rig.animation_data_clear()
rig.location = (0, 0, 0); rig.rotation_euler = (0, 0, 0); rig.scale = (1, 1, 1)
for pb in rig.pose.bones:
    pb.matrix_basis.identity()

bpy.context.view_layer.objects.active = rig
for o in bpy.context.view_layer.objects:
    o.select_set(o == rig)
bpy.ops.object.mode_set(mode="EDIT")
jaw = rig.data.edit_bones.get("mixamorig_Jaw")
if jaw:
    h = jaw.head.copy()
    d = Vector((0.0, FY - h.y, FZ - h.z))
    down = Vector((0.0, d.normalized().z, -d.normalized().y))
    old_tail = jaw.tail.copy()
    jaw.tail = Vector((h.x, h.y, h.z)) + d * 0.9 + down * 0.03
    jaw.align_roll(Vector((0, 0, 1)))
    print("JAW head", tuple(round(x, 3) for x in h), "tail", tuple(round(x, 3) for x in old_tail), "->", tuple(round(x, 3) for x in jaw.tail))
bpy.ops.object.mode_set(mode="OBJECT")

meshes = [o.name for o in bpy.data.objects if o.parent == rig and o.type == "MESH"]
ob = bpy.data.objects["Werewolf_Young"]

# Вершины без веса (стёрли лишнюю кость кистью — не осталось ни одной) стоят на месте, когда тело движется, и
# тянут за собой иглы (оборотень 2026-11-29: нос, челюсть, плечо — растяжение до 120×). Даём им средний вес
# соседей по рёбрам, волной от уже взвешенных.
me = ob.data
nbr = [[] for _ in me.vertices]
for e in me.edges:
    a, b = e.vertices
    nbr[a].append(b); nbr[b].append(a)
def weights(i):
    d = {g.group: g.weight for g in me.vertices[i].groups if g.weight > 1e-4}
    s = sum(d.values())
    return {k: w / s for k, w in d.items()} if s > 1e-3 else None
cache = {v.index: weights(v.index) for v in me.vertices}
empty = [i for i, w in cache.items() if w is None]
print("UNWEIGHTED", len(empty), [tuple(round(x, 3) for x in me.vertices[i].co) for i in empty][:12])
for _ in range(20):
    if not empty:
        break
    left = []
    for i in empty:
        got = [cache[j] for j in nbr[i] if cache[j]]
        if not got:
            left.append(i); continue
        acc = {}
        for w in got:
            for k, x in w.items():
                acc[k] = acc.get(k, 0.0) + x / len(got)
        cache[i] = acc
        for k, x in acc.items():
            ob.vertex_groups[k].add([i], x, "REPLACE")
    empty = left
print("UNWEIGHTED LEFT", len(empty))
print("MESHES", meshes, "verts", len(ob.data.vertices), "bones", len(rig.data.bones))
bpy.ops.wm.save_as_mainfile(filepath=out)
print("SAVED", out)
