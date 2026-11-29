"""Веса ног после авторига Mixamo: переход между костями — узкой полосой у сустава, а не по всей длине.

  "/d/Blender/blender.exe" -b --python tools/characters/rig/leg_weights.py -- <rig.blend> <out.blend> [колено щиколотка носок]

Mixamo размазывает веса Leg/Foot/ToeBase по всей голени и стопе — длинная звериная стопа гнётся «бананом»,
голень — дугой. Здесь для вершин ноги ниже колена (+запас) вес считается по плоскостям-биссектрисам суставов
(колено UpLeg|Leg, щиколотка Leg|Foot, носок Foot|ToeBase): по одну сторону плоскости — одна кость, по другую —
следующая, в полосе ±ширина — плавный переход (smoothstep). Ширины по умолчанию 0.06 / 0.05 / 0.03 м.
Трогает только вершины, у которых ≥ 98 % веса в цепочке одной ноги (лоскуты между ног и таз не трогает).
Исходный .blend не меняется — результат в <out.blend>.
"""
import bpy, sys
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
src, out = argv[0], argv[1]
widths = [float(x) for x in argv[2:5]] if len(argv) >= 5 else [0.06, 0.05, 0.03]
bpy.ops.wm.open_mainfile(filepath=src)
ob = bpy.data.objects["Werewolf_Young"]; rig = bpy.data.objects["Werewolf_Rig"]
M, R = ob.matrix_world, rig.matrix_world
CHAIN = ("UpLeg", "Leg", "Foot", "ToeBase")


def smooth(e0, e1, x):
    t = min(1.0, max(0.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


for side in ("Left", "Right"):
    names = [f"mixamorig_{side}{b}" for b in CHAIN]
    bones = [rig.data.bones[n] for n in names]
    heads = [R @ b.head_local for b in bones]
    dirs = [((R @ b.tail_local) - (R @ b.head_local)).normalized() for b in bones]
    joints = []                       # (точка, нормаль биссектрисы, полуширина)
    for k in range(1, 4):
        n = (dirs[k - 1] + dirs[k]).normalized()
        joints.append((heads[k], n, widths[k - 1]))
    groups = [ob.vertex_groups.get(n) or ob.vertex_groups.new(name=n) for n in names]
    gidx = {g.index: i for i, g in enumerate(groups)}
    knee_z = heads[1].z
    touched = blend_before = blend_after = 0
    for v in ob.data.vertices:
        tot = sum(g.weight for g in v.groups)
        own = sum(g.weight for g in v.groups if g.group in gidx)
        if tot <= 0 or own / tot < 0.98:
            continue
        p = M @ v.co
        if p.z > knee_z + 0.12:
            continue
        if max(g.weight for g in v.groups) < 0.9:
            blend_before += 1
        f = [smooth(-w, w, (p - j).dot(n)) for j, n, w in joints]
        w = [1 - f[0], f[0] * (1 - f[1]), f[0] * f[1] * (1 - f[2]), f[0] * f[1] * f[2]]
        for g in list(v.groups):          # чужие крохи (<2 %) — убрать
            if g.group not in gidx:
                ob.vertex_groups[g.group].remove([v.index])
        for i, g in enumerate(groups):
            if w[i] > 1e-3:
                g.add([v.index], w[i], "REPLACE")
            else:
                g.remove([v.index])
        if max(w) < 0.9:
            blend_after += 1
        touched += 1
    print(f"LEG {side}: вершин {touched}, в переходе было {blend_before} → стало {blend_after}; "
          f"суставы z колено {heads[1].z:.3f} щиколотка {heads[2].z:.3f} носок {heads[3].z:.3f}")
bpy.ops.wm.save_as_mainfile(filepath=out)
print("SAVED", out)
