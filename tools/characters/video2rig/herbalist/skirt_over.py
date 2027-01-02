r"""Подол лежит поверх ног: цепочки Skirt_* выталкиваются наружу из бёдер и голеней и не уходят под пол.

  "$MS_BLENDER" -b <движение.blend> --python skirt_over.py -- <выход.blend> [с-по]

Нужен там, где ноги под юбкой сильно меняют позу (встаёт с колен через одно колено). Каждая цепочка знает свою сторону (вперёд, вбок, назад)
и остаётся с этой стороны ноги, даже если нога уже прошла сквозь неё. с-по — кадры, где это нужно (вход и выход — за 8 кадров). Ставить после pose_ease.py: оттуда — общая форма подола.
"""
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

out, *span = sys.argv[sys.argv.index('--') + 1:]
THICK = {'UpLeg': 0.115, 'Leg': 0.1}        # нога и запас, м
FLOOR = 0.02
WEIGHT = 0.03                                 # насколько край тянет вниз за проход, м
SMOOTH = 3.5                                  # кадров
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
sc = bpy.context.scene
f0, f1 = (int(round(x)) for x in arm.animation_data.action.frame_range)
update = bpy.context.view_layer.update
W = arm.matrix_world
chains = []
while arm.pose.bones.get(f'Skirt_{len(chains)}_0'):
    chains.append([arm.pose.bones[f'Skirt_{len(chains)}_{j}'] for j in range(3)])
spots = lambda c: np.array([(W @ b.head)[:] for b in c] + [(W @ c[-1].tail)[:]])
legs = [(arm.pose.bones[f'mixamorig_{s}{a}'], arm.pose.bones[f'mixamorig_{s}{b}'], THICK[a]) for s in ('Left', 'Right') for a, b in (('UpLeg', 'Leg'), ('Leg', 'Foot'))]
rest = [np.array((W @ c[2].bone.tail_local)[:2] + (0,)) for c in chains]
side = [v / np.linalg.norm(v) for v in rest]


def solve(P, O, caps):
    """P — точки всех цепочек сразу: между соседними тоже ткань, и нога не должна пройти между ними."""
    size = np.linalg.norm(np.diff(P, axis=1), axis=2)
    P = P.copy()
    n = len(P)
    lift = np.array([0, 0, 0.35])
    spots = []                                                 # (доли точек, сторона)
    for i in range(n):
        j = (i + 1) % n
        mid = O[i] + O[j]
        mid = mid / np.linalg.norm(mid)
        for k in (1, 2, 3):
            spots.append((((i, k, 1.0),), O[i] + lift))
            spots.append((((i, k, .5), (j, k, .5)), mid + lift))
            if k > 1:
                spots.append((((i, k, .5), (i, k - 1, .5)), O[i] + lift))
                spots.append((((i, k, .25), (j, k, .25), (i, k - 1, .25), (j, k - 1, .25)), mid + lift))
    ways = []
    for a, b, r in caps:
        long = np.linalg.norm(b - a)
        ax = (b - a) / long
        ways.append((a, ax, long, r, [(lambda u: u / np.linalg.norm(u))(w - ax * (w @ ax)) for _, w in spots]))
    for step in range(30):
        P[:, 2:, 2] -= WEIGHT * (1 - step / 30)                  # ткань свисает: за коленом край падает, а не торчит
        for m, (parts, _) in enumerate(spots):
            for a, ax, long, r, ups in ways:
                d = sum(P[i, k] * x for i, k, x in parts) - a
                t = d @ ax
                if t < -0.02 or t > long + 0.06:
                    continue
                d = d - ax * t
                up = ups[m]
                h = d @ up
                lat2 = d @ d - h * h
                if lat2 < r * r and h < (need := (r * r - lat2) ** .5):
                    for i, k, _ in parts:
                        P[i, k] += up * (need - h) * .6
        P[:, 1:, 2] = np.maximum(P[:, 1:, 2], FLOOR)
        for k in (1, 2, 3):
            d = P[:, k] - P[:, k - 1]
            P[:, k] = P[:, k - 1] + d / np.linalg.norm(d, axis=1, keepdims=True) * size[:, k - 1:k]
    return P


path = []
moved = 0
for f in range(f0, f1 + 1):
    sc.frame_set(f)
    caps = [(np.array((W @ a.head)[:]), np.array((W @ b.head)[:]), r) for a, b, r in legs]
    hips = np.array((W.to_3x3() @ arm.pose.bones['mixamorig_Hips'].matrix.to_3x3() @ arm.pose.bones['mixamorig_Hips'].bone.matrix_local.to_3x3().inverted()))
    p = np.array([spots(c) for c in chains])
    q = solve(p, [hips @ o for o in side], caps)
    moved = max(moved, np.linalg.norm(q - p, axis=2).max())
    path.append(q - p)
path = np.array(path)
first, last = (int(x) for x in span[0].split('-')) if span else (f0, f1)
at = np.arange(f0, f1 + 1)
ends = np.clip(np.minimum(at - first, last - at) / 8, 0, 1)
ends = ends * ends * (3 - 2 * ends)
w = np.exp(-np.arange(-10, 11) ** 2 / (2 * SMOOTH ** 2))
w /= w.sum()
pad = np.pad(path, ((10, 10), (0, 0), (0, 0), (0, 0)), mode='edge')
path = sum(pad[i:i + len(path)] * x for i, x in enumerate(w)) * ends[:, None, None, None]
inv = W.inverted()
for i, f in enumerate(range(f0, f1 + 1)):
    sc.frame_set(f)
    for c, shift in zip(chains, path[i]):
        goal = spots(c) + shift
        for j, b in enumerate(c):
            tip = b.tail if j == 2 else c[j + 1].head
            m = b.matrix.copy()
            to = inv @ Vector(goal[j + 1]) - m.translation
            b.rotation_mode = 'QUATERNION'
            b.matrix = Matrix.LocRotScale(m.translation, (tip - m.translation).rotation_difference(to) @ m.to_quaternion(), m.to_scale())
            update()
            b.keyframe_insert('rotation_quaternion', frame=f)
print(f'SKIRT цепочек {len(chains)}, сдвиг до {moved * 100:.0f} см', out)
bpy.ops.wm.save_as_mainfile(filepath=out)
