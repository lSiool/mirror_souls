r"""Кисти по кадрам ролика: кулак, ладонь на груди, свободная кисть. Читатель video2rig пальцев не видит и держит их как в первом кадре.

  "$MS_BLENDER" -b <сцена.blend> --python hand_shapes.py -- <выход.blend> <Сторона:хват:с-по> …
  например: Left:fist:14-28  Left:chest:12-31  Both:pull:43-60

Хваты — SHAPES: куда смотрит ладонь (x — наружу от тела, y — назад, z — вверх, относительно груди), пальцы (None — вдоль предплечья) и на сколько согнуты.
Поворот вокруг предплечья делится между ним и кистью, чтобы рукав не скручивало. Плечо и локоть остаются как в ролике. Вход и выход — за BLEND кадров.
"""
import math
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

SHAPES = {
    'fist': (None, (-1, 0.15, 0.05), (72, 88, 52), 34),                 # перед грудью, большой палец сверху
    'guard': (None, (-0.55, 0.80, 0.0), (72, 88, 52), 34),              # кулаки подняты к плечам
    'pull': (None, (-0.72, 0.10, -0.55), (72, 88, 52), 34),             # тянет канат перед собой
    'chest': ((-0.86, -0.06, 0.42), (-0.12, 1, 0.10), (6, 10, 6), 4),   # ладонь на груди: «я сама!»
    'loose': (None, (-1, 0.20, 0.0), (26, 34, 20), 12),                 # висит вдоль тела
}
BLEND = 4
NAMES = ('Index', 'Middle', 'Ring', 'Pinky')
out, *jobs = sys.argv[sys.argv.index('--') + 1:]
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
update = bpy.context.view_layer.update
bone = lambda n: arm.pose.bones['mixamorig_' + n]
F0, F1 = (int(round(x)) for x in arm.animation_data.action.frame_range)
sc.frame_start, sc.frame_end = F0, F1


def turn(name, q):
    b = bone(name)
    b.matrix = Matrix.Translation(b.head) @ q.to_matrix().to_4x4() @ Matrix.Translation(-b.head) @ b.matrix
    update()


def frame_of(side):
    """Кисть сейчас: вдоль пальцев, нормаль ладони."""
    f = (bone(side + 'HandMiddle1').head - bone(side + 'Hand').head).normalized()
    u = bone(side + 'HandIndex1').head - bone(side + 'HandPinky1').head
    u = (u - f * u.dot(f)).normalized()
    return f, f.cross(u) if side == 'Left' else u.cross(f)


def shape(side, kind):
    fingers, palm, curl, thumb = SHAPES[kind]
    k = 1 if side == 'Left' else -1
    across = (bone('LeftArm').head - bone('RightArm').head).normalized()
    yaw = Quaternion((0, 0, 1), math.atan2(across.y, across.x))
    way = lambda v: yaw @ Vector((v[0] * k, v[1], v[2]))
    fore = (bone(side + 'Hand').head - bone(side + 'ForeArm').head).normalized()
    F = way(fingers).normalized() if fingers else fore
    N = way(palm)
    N = (N - F * N.dot(F)).normalized()
    for i in (1, 2, 3):
        for n in (*NAMES, 'Thumb'):
            bone(f'{side}Hand{n}{i}').rotation_quaternion = Quaternion()
    update()
    f, n = frame_of(side)
    want, have = Matrix((F, N.cross(F), N)).transposed(), Matrix((f, n.cross(f), n)).transposed()
    q = (want @ have.inverted()).to_quaternion()
    twist = 2 * math.atan2(Vector(q[1:]).dot(fore), q.w)
    twist = (twist + math.pi) % (2 * math.pi) - math.pi
    hand = bone(side + 'Hand').matrix.to_quaternion()
    turn(side + 'ForeArm', Quaternion(fore, twist * 0.55))
    b = bone(side + 'Hand')
    b.matrix = Matrix.Translation(b.head) @ (q @ hand).to_matrix().to_4x4()
    update()
    for j, finger in enumerate(NAMES):
        normal = N
        for i, a in enumerate(curl):
            name = f'{side}Hand{finger}{i + 1}'
            d = (bone(f'{side}Hand{finger}{i + 2}').head - bone(name).head).normalized()
            r = Quaternion(d.cross(normal).normalized(), math.radians(a * (1 + 0.05 * j)))
            turn(name, r)
            normal = r @ normal
    for i in (1, 2):
        d = (bone(f'{side}HandThumb{i + 1}').head - bone(f'{side}HandThumb{i}').head).normalized()
        goal = (bone(side + 'HandMiddle2').head - bone(f'{side}HandThumb{i}').head).normalized()
        turn(f'{side}HandThumb{i}', Quaternion(d.cross(goal).normalized(), math.radians(thumb)))


plan = {'Left': [], 'Right': []}
for job in jobs:
    side, kind, span = job.split(':')
    a, b = (int(x) for x in span.split('-'))
    for s in ('Left', 'Right') if side == 'Both' else (side,):
        plan[s].append((kind, a, b))
keys = []
for side, parts in plan.items():
    names = [side + 'ForeArm', side + 'Hand'] + [f'{side}Hand{f}{i}' for f in ('Thumb', *NAMES) for i in (1, 2, 3)]
    for n in names:
        bone(n).rotation_mode = 'QUATERNION'
    for f in range(F0, F1 + 1):
        live = [(k, min(1, (f - a + BLEND) / BLEND, (b + BLEND - f) / BLEND)) for k, a, b in parts if a - BLEND < f < b + BLEND]
        if not live:
            continue
        sc.frame_set(f)
        update()
        was = {n: bone(n).rotation_quaternion.copy() for n in names}
        poses = []
        for kind, w in live:
            for n in names:
                bone(n).rotation_quaternion = was[n]
            update()
            shape(side, kind)
            poses.append((w, {n: bone(n).rotation_quaternion.copy() for n in names}))
        total = sum(w for w, _ in poses)
        for n in names:                                     # соседние хваты переходят друг в друга, с краю — в ролик
            q, seen = poses[0][1][n], poses[0][0]
            for w, p in poses[1:]:
                seen += w
                q = q.slerp(p[n] if q.dot(p[n]) >= 0 else -p[n], w / seen)
            t = min(1, total)
            t = t * t * (3 - 2 * t)
            keys.append((n, f, was[n].slerp(q if was[n].dot(q) >= 0 else -q, t)))
for n, f, q in keys:
    bone(n).rotation_quaternion = q
    bone(n).keyframe_insert('rotation_quaternion', frame=f)
for c in (c for layer in arm.animation_data.action.layers for strip in layer.strips for bag in strip.channelbags for c in bag.fcurves):
    c.update()
bpy.ops.wm.save_as_mainfile(filepath=out)
print('HANDS', len(keys), out)
