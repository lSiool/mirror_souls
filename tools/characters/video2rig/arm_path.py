r"""Быстрый взмах, где подгонка пошла не тем путём (в ролике смаз: локоть вместо «вниз» ушёл «вверх»), — рука заново по кадрам ролика.

  "$MS_BLENDER" -b <сцена.blend> --python arm_path.py -- <выход.blend> <Left|Right> <ключи.txt>

Ключи снимаются глазами с двух видов ролика: «кадр  плечо  предплечье  ладонь  [пальцы]», у каждого — в сторону, вперёд, вверх (ладонь — куда она обращена).
«кадр =» — здесь рука остаётся как была (концы правки). Без пальцев кисть вытянута вдоль предплечья, у концов плавно переходит в прежнюю.
Персонаж лицом к −Y. Потом — elbow_hinge.py: он ставит проворот плеча.
"""
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

out, side, path = sys.argv[sys.argv.index('--') + 1:]
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
sc = bpy.context.scene
up, fore, hand = (arm.pose.bones[f'mixamorig_{side}{n}'] for n in ('Arm', 'ForeArm', 'Hand'))
OUT = 1 if side == 'Left' else -1                       # её левая рука — к +X
space = arm.matrix_world.to_3x3().inverted()
update = bpy.context.view_layer.update
rows = [x.split('#')[0].split() for x in open(path, encoding='utf-8') if x.split('#')[0].strip()]
was = {}


def now(f):
    if f not in was:
        sc.frame_set(f)
        was[f] = [b.matrix.copy() for b in (up, fore, hand)]
    return was[f]


PALM = (hand.bone.matrix_local.to_3x3().inverted() @ space @ Vector((0, 0, -1))).normalized()       # в позе покоя ладони вниз
PALM = (PALM - Vector((0, PALM.y, 0))).normalized()


def ways(f):
    m = now(f)
    a, b, c = (x.translation for x in m)
    q = m[2].to_quaternion()
    return [*(b - a).normalized(), *(c - b).normalized(), *(q @ PALM), *(q @ Vector((0, 1, 0)))]


def facing(fingers, palm):
    """Поворот кисти: пальцы — вдоль fingers, ладонь обращена к palm."""
    y = fingers.normalized()
    n = (palm - y * palm.dot(y)).normalized()
    want = Matrix((n.cross(y), y, n)).transposed()
    have = Matrix((PALM.cross(Vector((0, 1, 0))), Vector((0, 1, 0)), PALM)).transposed()
    return (want @ have.inverted()).to_quaternion()


frames, points, stays = [], [], []
for r in rows:
    f = int(r[0])
    frames.append(f)
    if r[1] == '=':
        stays.append(f)
        points.append(ways(f))
    else:
        v = [float(x) for x in r[1:13]]
        v = [(space @ Vector((v[i] * OUT, -v[i + 1], v[i + 2]))).normalized() for i in range(0, len(v), 3)]
        points.append([c for x in (*v[:3], v[3] if len(v) > 3 else v[1]) for c in x])
t, p = np.array(frames, float), np.array(points)
slope = np.gradient(p, t, axis=0)
made = []
for f in range(frames[0] + 1, frames[-1]):
    if f in stays:
        continue
    i = int(np.searchsorted(t, f, 'right')) - 1
    h = t[i + 1] - t[i]
    x = (f - t[i]) / h
    v = (2 * x**3 - 3 * x**2 + 1) * p[i] + (x**3 - 2 * x**2 + x) * h * slope[i] + (3 * x**2 - 2 * x**3) * p[i + 1] + (x**3 - x**2) * h * slope[i + 1]
    u, d, palm, fingers = (Vector(v[i:i + 3]).normalized() for i in (0, 3, 6, 9))
    made.append((f, u, d, facing(fingers, palm)))
for f, u, d, q in made:
    sc.frame_set(f)
    for b, tip, way in ((up, fore, u), (fore, hand, d)):
        m = b.matrix.copy()
        r = (tip.matrix.translation - m.translation).normalized().rotation_difference(way) @ m.to_quaternion()
        b.matrix = Matrix.LocRotScale(m.translation, r, m.to_scale())
        update()
    hand.matrix = Matrix.LocRotScale(hand.matrix.translation, q, hand.matrix.to_scale())
    update()
    for b in (up, fore, hand):
        b.keyframe_insert('rotation_quaternion', frame=f)
bpy.ops.wm.save_as_mainfile(filepath=out)
print('ARM', len(made), 'кадров', out)
