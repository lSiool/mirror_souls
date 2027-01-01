r"""Локоть сгибается как шарнир. Подгонка video2rig верно ставит плечо, локоть и кисть, но проворот руки вокруг себя путает:
локоть гнётся вбок, рукав перекручен, а за несколько кадров проворот перескакивает.

  "$MS_BLENDER" -b <сцена.blend> --python elbow_hinge.py -- <выход.blend> [Left,Right]     по умолчанию обе руки; кости — mixamorig_*

Точки руки и поворот кисти в пространстве остаются как были. Меняется только проворот: плечо — так, чтобы сгиб шёл вокруг оси локтя
(у почти прямой руки оси не видно — там проворот делят поровну плечо, предплечье и кисть, иначе рукав пережимает в одном месте). Запускать последним, после правок кистей.
"""
import math
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

out, *rest = sys.argv[sys.argv.index('--') + 1:]
sides = rest[0].split(',') if rest else ['Left', 'Right']
HINGE = {'Left': Vector((0, 0, -1)), 'Right': Vector((0, 0, 1))}        # ось сгиба локтя в осях плеча (Mixamo, T-поза)
SEEN = (12, 45)             # сгиб, градусы: ниже оси не видно, выше — верим полностью
SMOOTH = 3.0                # насколько плавно проворот плеча идёт от кадра к кадру
SHARE = 0.55                # доля проворота кисти, которую берёт предплечье
SHOULDER = 0.35             # доля всего проворота, которую у прямой руки берёт плечо
Y = Vector((0, 1, 0))
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
act = arm.animation_data.action
F = range(*(int(round(x)) + i for i, x in enumerate(act.frame_range)))
bone = lambda n: arm.pose.bones['mixamorig_' + n]
update = bpy.context.view_layer.update


def roll(q):
    """Проворот поворота q вокруг Y, градусы −180…180."""
    a = math.degrees(2 * math.atan2(q.y, q.w))
    return (a + 180) % 360 - 180


def unwrap(a):
    return np.degrees(np.unwrap(np.radians(a)))


def steady(want, trust):
    """Плавная линия через надёжные кадры; конец и начало клипа — как в ролике."""
    n = len(want)
    m = np.diag(trust)
    for i in range(n - 1):
        m[i, i] += SMOOTH
        m[i + 1, i + 1] += SMOOTH
        m[i, i + 1] -= SMOOTH
        m[i + 1, i] -= SMOOTH
    return np.linalg.solve(m, trust * want)


for side in sides:
    up, fore, hand = (bone(side + n) for n in ('Arm', 'ForeArm', 'Hand'))
    for b in (up, fore, hand):
        b.rotation_mode = 'QUATERNION'
    rest_fore = (up.bone.matrix_local.inverted() @ fore.bone.matrix_local).to_quaternion()
    rest_hand = (fore.bone.matrix_local.inverted() @ hand.bone.matrix_local).to_quaternion()
    poses, want, trust, own, whole = [], [], [], [], []
    for f in F:
        sc.frame_set(f)
        poses.append((up.matrix.copy(), fore.matrix.copy(), hand.matrix.copy()))
        q = (rest_fore.inverted() @ up.matrix.to_quaternion().inverted() @ fore.matrix.to_quaternion())
        d = q @ Y                                       # куда смотрит предплечье в осях плеча
        bend = math.degrees(Y.angle(d))
        own.append(roll(up.matrix_basis.to_quaternion()))
        straight = up.matrix.to_quaternion() @ rest_fore @ Y.rotation_difference(d)
        whole.append(roll((straight @ rest_hand).inverted() @ hand.matrix.to_quaternion()))
        axis = Y.cross(d)
        h = HINGE[side]
        want.append(math.degrees(math.atan2(h.cross(axis).dot(Y), h.dot(axis))) if bend > 1 else 0.0)
        t = min(1, max(0, (bend - SEEN[0]) / (SEEN[1] - SEEN[0])))
        trust.append(t * t * (3 - 2 * t))
    want, trust = np.array(want), np.array(trust)
    own, whole = unwrap(np.array(own)), unwrap(np.array(whole))
    evenly = SHOULDER * (own + whole) - own                                            # прямая рука: плечу — его доля
    evenly = evenly - 360 * np.round(evenly / 360)
    hinge = want + 360 * np.round((evenly - want) / 360)
    turn = steady(trust * hinge + (1 - trust) * evenly, 0.3 + trust * 4)
    print(f'{side}: сгиб шёл мимо оси на {np.abs(want * (trust > 0.5)).max():.0f}°, проворот плеча {turn.min():.0f}…{turn.max():.0f}°')

    spare = []
    shoulder, lower = [], []
    for (a, b, c), t in zip(poses, turn):
        q = a.to_quaternion() @ Quaternion(Y, math.radians(t))
        d = (c.translation - b.translation).normalized()
        base = q @ rest_fore
        zero = (base @ Y).rotation_difference(d) @ base                                 # предплечье без своего проворота
        shoulder.append(q)
        lower.append(zero)
        spare.append(roll(((zero @ rest_hand).inverted() @ c.to_quaternion())))
    spare = unwrap(np.array(spare))
    spare -= 360 * round(float(np.median(spare)) / 360)
    print(f'   проворот кисти к предплечью {spare.min():.0f}…{spare.max():.0f}°, рывок за кадр до {np.abs(np.diff(spare)).max():.0f}°')
    last = {}
    for f, (a, b, c), q, zero, s in zip(F, poses, shoulder, lower, spare):
        sc.frame_set(f)
        for p, m in ((up, Matrix.LocRotScale(a.translation, q, a.to_scale())),
                     (fore, Matrix.LocRotScale(b.translation, zero @ Quaternion(Y, math.radians(s * SHARE)), b.to_scale())), (hand, c)):
            p.matrix = m
            update()
            r = p.rotation_quaternion.copy()
            if p.name in last and r.dot(last[p.name]) < 0:
                r.negate()
            last[p.name] = r
            p.rotation_quaternion = r
            p.keyframe_insert('rotation_quaternion', frame=f)
        for p, m in ((fore, b), (hand, c)):
            assert (p.matrix.translation - m.translation).length < 0.004, (side, f, p.name, (p.matrix.translation - m.translation).length)
bpy.ops.wm.save_as_mainfile(filepath=out)
print('ELBOW', out)
