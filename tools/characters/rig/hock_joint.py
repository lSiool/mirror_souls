"""Щиколотка (голова кости Foot) — в скакательный сустав модели, как в игровых ригах оборотней.

  "/d/Blender/blender.exe" -b --python tools/characters/rig/hock_joint.py -- <rig.blend> <out.blend> [z_от z_до]

Mixamo ставит лодыжку по-человечески, у земли. У звероногой модели настоящий сгиб — скакательный сустав:
самая задняя точка голени на сбоку. Скрипт для каждой ноги ищет его среди вершин, где ведут Leg/Foot этой ноги,
в полосе высот z_от..z_до (по умолчанию 0.12..0.45 м): срез 2 см с наибольшим y (зад), сустав — в середине
среза по Y (X — как у Mixamo). Голова Foot и хвост Leg переносятся туда; колено и носок на месте. Сетка в покое не двигается.
После — leg_weights.py (веса по новым суставам). Исходный .blend не меняется.
"""
import bpy, sys, collections
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
src, out = argv[0], argv[1]
z0, z1 = (float(argv[2]), float(argv[3])) if len(argv) >= 4 else (0.12, 0.45)
bpy.ops.wm.open_mainfile(filepath=src)
ob = bpy.data.objects["Werewolf_Young"]; rig = bpy.data.objects["Werewolf_Rig"]
M, R = ob.matrix_world, rig.matrix_world
gi = {g.index: g.name for g in ob.vertex_groups}
targets = {}
for side in ("Left", "Right"):
    own = {f"mixamorig_{side}Leg", f"mixamorig_{side}Foot"}
    sl = collections.defaultdict(list)
    for v in ob.data.vertices:
        if not v.groups: continue
        g = max(v.groups, key=lambda g: g.weight)
        if gi[g.group] in own:
            p = M @ v.co
            if z0 <= p.z <= z1: sl[round(p.z / 0.02)].append(p)
    best = max(sl, key=lambda k: max(p.y for p in sl[k]))
    pts = sl[best]
    old = R @ rig.data.bones[f"mixamorig_{side}Foot"].head_local
    x = old.x   # X — как у Mixamo: в срез по X попадают лоскуты одежды с внутренней стороны ноги
    y = (min(p.y for p in pts) + max(p.y for p in pts)) / 2
    targets[side] = Vector((x, y, best * 0.02))
    print(f"HOCK {side}: было z={old.z:.3f} y={old.y:.3f} → стало z={targets[side].z:.3f} y={y:.3f} x={x:.3f} (зад голени y={max(p.y for p in pts):.3f})")
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode="EDIT")
Ri = R.inverted()
for side, t in targets.items():
    eb = rig.data.edit_bones
    foot, leg = eb[f"mixamorig_{side}Foot"], eb[f"mixamorig_{side}Leg"]
    roll_foot, roll_leg = foot.roll, leg.roll
    foot.head = Ri @ t
    if not foot.use_connect:
        leg.tail = Ri @ t
    foot.roll, leg.roll = roll_foot, roll_leg
bpy.ops.object.mode_set(mode="OBJECT")
bpy.ops.wm.save_as_mainfile(filepath=out)
print("SAVED", out)
