"""Замер тел из hero_muscle.blend: обхват икры и ширина спины на уровне широчайших — подогнать уровни мышц.

  "D:\\Blender\\blender.exe" -b art/blender/hero_muscle.blend --python tools/characters/hero/measure_muscle.py

Икра — вершины с весом calf_l > 0.6, срезы по 1 см, наибольший обхват ≈ π·(ширина + глубина)/2.
Спина — срез ±1,5 см у головы spine_03 без рук: ширина торса по X (широчайшие разводят её)."""
import bpy, math
from mathutils import Vector

ARMS = ("upperarm", "lowerarm", "hand", "clavicle")


def measure(col):
    body = next(o for o in col.all_objects if o is not None and o.name.endswith("_body"))
    rig = body.parent
    ev = body.evaluated_get(bpy.context.evaluated_depsgraph_get())
    me = ev.to_mesh()
    gi = {g.index: g.name for g in body.vertex_groups}
    src = body.data.vertices
    calf, torso = [], []
    for v in me.vertices:
        w = {gi[g.group]: g.weight for g in src[v.index].groups}
        if w.get("body", 0) < 0.5:
            continue
        p = ev.matrix_world @ v.co - rig.matrix_world.translation
        if w.get("calf_l", 0) > 0.6:
            calf.append(p)
        if not any(w.get(n + s, 0) > 0.01 for n in ARMS for s in ("_l", "_r")):
            torso.append(p)
    ev.to_mesh_clear()
    best = 0.0
    z0, z1 = min(p.z for p in calf), max(p.z for p in calf)
    z = z0
    while z < z1:
        sl = [p for p in calf if z <= p.z < z + 0.01]
        if len(sl) > 6:
            wdt = max(p.x for p in sl) - min(p.x for p in sl)
            dep = max(p.y for p in sl) - min(p.y for p in sl)
            best = max(best, math.pi * (wdt + dep) / 2)
        z += 0.01
    zs = (rig.pose.bones["spine_03"].head).z
    sl = [p for p in torso if abs(p.z - zs) < 0.015]
    back = max(p.x for p in sl) - min(p.x for p in sl)
    return best, back


for c in bpy.data.collections:
    if c.name.startswith("MUSCLE_"):
        calf, back = measure(c)
        print(f"MEASURE {c.name:18s} calf {calf * 100:5.1f} cm   back {back * 100:5.1f} cm")
