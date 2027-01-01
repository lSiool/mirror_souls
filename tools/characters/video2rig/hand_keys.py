r"""Живая кисть по кадрам ролика: куда смотрят пальцы и ладонь, насколько согнуты пальцы. Читатель video2rig пальцев не видит, и кисть застывает.

  "$MS_BLENDER" -b <движение.blend> --python hand_keys.py -- <выход.blend> <Left|Right> <ключи.txt>

Ключ: «кадр  пальцы  ладонь  сгиб  большой  врозь»: пальцы и ладонь — направления (в сторону, вперёд, вверх; персонаж лицом к −Y), сгиб — три сустава,
большой — к середине пальцев, врозь — веером, всё в градусах. «кадр =» — кисть остаётся как была (концы клипа, предмет в руке).
«трёт с по» — указательный и большой перетирают то, что держат. Запястье и рука не сдвигаются. Потом — elbow_hinge.py: проворот он поделит с предплечьем.
"""
import math
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

out, side, path = sys.argv[sys.argv.index('--') + 1:]
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
update = bpy.context.view_layer.update
bone = lambda n: arm.pose.bones[f'mixamorig_{side}{n}']
OUT = 1 if side == 'Left' else -1
space = arm.matrix_world.to_3x3().inverted()
FINGERS = ('Index', 'Middle', 'Ring', 'Pinky')
NAMES = [f'Hand{f}{i}' for f in ('Thumb', *FINGERS) for i in (1, 2, 3)]
LATE = {'Thumb': 0.0, 'Index': 0.0, 'Middle': 0.6, 'Ring': 1.2, 'Pinky': 1.8}       # пальцы идут волной, а не все разом
hand = bone('Hand')
for n in ('Hand', *NAMES):
    bone(n).rotation_mode = 'QUATERNION'


def rows():
    for x in open(path, encoding='utf-8'):
        x = x.split('#')[0].split()
        if x:
            yield x


def turn(n, q):
    b = bone(n)
    b.matrix = Matrix.Translation(b.head) @ q.to_matrix().to_4x4() @ Matrix.Translation(-b.head) @ b.matrix
    update()


def ways():
    """Вдоль пальцев и нормаль ладони — как кисть стоит сейчас."""
    f = (bone('HandMiddle1').head - hand.head).normalized()
    u = bone('HandIndex1').head - bone('HandPinky1').head
    u = (u - f * u.dot(f)).normalized()
    return f, f.cross(u) if side == 'Left' else u.cross(f)


def basis(f, n):
    n = (n - f * n.dot(f)).normalized()
    return Matrix((f, n.cross(f), n)).transposed()


def fingers(curl, thumb, spread):
    """Пальцы заново от прямой ладони; повороты — в своих осях костей, поэтому от поворота кисти не зависят."""
    for n in NAMES:
        bone(n).rotation_quaternion = Quaternion()
    update()
    _, palm = ways()
    for j, f in enumerate(FINGERS):
        turn(f'Hand{f}1', Quaternion(palm, math.radians(spread * (1.5 - j) * -OUT)))
        normal = palm
        for i, a in enumerate(curl):
            n = f'Hand{f}{i + 1}'
            d = (bone(f'Hand{f}{i + 2}').head - bone(n).head).normalized()
            r = Quaternion(d.cross(normal).normalized(), math.radians(a * (1 + 0.06 * j)))
            turn(n, r)
            normal = r @ normal
    for i in (1, 2):
        d = (bone(f'HandThumb{i + 1}').head - bone(f'HandThumb{i}').head).normalized()
        goal = (bone('HandIndex3').head.lerp(bone('HandMiddle3').head, 0.5) - bone(f'HandThumb{i}').head).normalized()
        turn(f'HandThumb{i}', Quaternion(d.cross(goal).normalized(), math.radians(thumb)))


def line(t, p):
    """Плавная линия через ключи; между двумя одинаковыми ключами — покой."""
    p = np.array(p, float)
    t = np.array(t, float)
    step = np.diff(p, axis=0) / np.diff(t)[:, None]
    slope = np.zeros_like(p)
    for i in range(1, len(t) - 1):
        a, b = step[i - 1], step[i]
        slope[i] = np.where(a * b > 0, 2 * a * b / (a + b + 1e-12), 0)          # без проскока за ключ

    def at(x):
        x = min(max(x, t[0]), t[-1])
        i = min(int(np.searchsorted(t, x, 'right')) - 1, len(t) - 2)
        h = t[i + 1] - t[i]
        u = (x - t[i]) / h
        return ((2 * u**3 - 3 * u**2 + 1) * p[i] + (u**3 - 2 * u**2 + u) * h * slope[i]
                + (3 * u**2 - 2 * u**3) * p[i + 1] + (u**3 - u**2) * h * slope[i + 1])
    return at


times, turns, poses, rubs = [], [], {n: [] for n in NAMES}, []
for r in rows():
    if r[0] == 'трёт':
        rubs.append((int(r[1]), int(r[2])))
        continue
    f = int(r[0])
    sc.frame_set(f)
    update()
    if r[1] == '=':
        F, N = ways()
    else:
        v = [float(x) for x in r[1:]]
        F, N = ((space @ Vector((v[i] * OUT, -v[i + 1], v[i + 2]))).normalized() for i in (0, 3))
        N = (N - F * N.dot(F)).normalized()
        fingers(v[6:9], v[9], v[10])
    times.append(f)
    turns.append([*F, *N])
    for n in NAMES:
        q = bone(n).rotation_quaternion.copy()
        if poses[n] and q.dot(Quaternion(poses[n][-1])) < 0:
            q.negate()
        poses[n].append(list(q))
way = line(times, turns)
curl = {n: line(times, p) for n, p in poses.items()}
bend = 0
for f in range(times[0], times[-1] + 1):
    sc.frame_set(f)
    update()
    v = way(f)
    F, N = Vector(v[:3]).normalized(), Vector(v[3:])
    have = basis(*ways())
    q = (basis(F, N) @ have.inverted()).to_quaternion()
    hand.matrix = Matrix.LocRotScale(hand.matrix.translation, q @ hand.matrix.to_quaternion(), hand.matrix.to_scale())
    update()
    fore = (hand.head - bone('ForeArm').head).normalized()
    bend = max(bend, math.degrees(fore.angle(F)))
    hand.keyframe_insert('rotation_quaternion', frame=f)
    for n in NAMES:
        finger = n[4:-1]
        q = Quaternion(curl[n](f - LATE[finger] if f < times[-1] else f)).normalized()
        for a, b in rubs:
            if a < f < b and finger in ('Index', 'Thumb', 'Middle') and n[-1] != '3':
                w = math.sin(math.pi * (f - a) / (b - a)) ** 0.7
                s = math.sin(2 * math.pi * (f - a) / 11 + (math.pi if finger == 'Thumb' else 0.6 if finger == 'Middle' else 0))
                flex = Quaternion(poses[n][0]).rotation_difference(Quaternion()).axis                 # ось сгиба этого сустава
                q = q @ Quaternion(flex, math.radians(6 * w * s))
        bone(n).rotation_quaternion = q
        bone(n).keyframe_insert('rotation_quaternion', frame=f)
bpy.ops.wm.save_as_mainfile(filepath=out)
print(f'KEYS {side}: кисть к предплечью до {bend:.0f}°', out)
