r"""Клип начинается и кончается ровно в позах, из которых снимали: первый кадр ролика — картинка нашей же сцены, и поза там известна точно.

  "$MS_BLENDER" -b <движение.blend> --python ends_match.py -- <выход.blend> <сцена первого кадра.blend> [сцена последнего кадра.blend]

Подгонка держит движение, но сдвигает его целиком на пару сантиметров (рука мимо стебля). Поправка снимается на концах и плавно переходит
от одной к другой по всей длине клипа — само движение не меняется, а клипы, снятые друг за другом, сходятся без рывка.
Корпус и голова правятся поворотом суставов, руки — по месту: сдвигается путь кисти и локтя, плечо и предплечье ставятся под него
(поворотом суставов ошибка плеча уводила кисть в середине клипа на 8 см). Проворот руки потом ставит elbow_hinge.py.
Ключица по ролику почти не читается: подгонка крутила её до 45°, и плечо уходило внутрь модели. Она держится у позы первого и последнего
кадра — не дальше COLLAR от неё; кисть и локоть при этом на своих местах.
"""
import math
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

out, *scenes = sys.argv[sys.argv.index('--') + 1:]
REACH = 0.95                # рука вытянута почти до конца
COLLAR = (5.0, 12.0)        # ключица: до скольких градусов от позы как есть и сколько самое большее
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
f0, f1 = (int(round(x)) for x in arm.animation_data.action.frame_range)
bones = [b.name for b in arm.pose.bones]


def pose(path):
    with bpy.data.libraries.load(path) as (have, take):
        take.objects = [n for n in have.objects if n == arm.name]
    o = take.objects[0]
    got = {n: (o.pose.bones[n].matrix_basis.to_quaternion(), o.pose.bones[n].location.copy()) for n in bones}
    bpy.data.objects.remove(o)
    return got


def now():
    return {n: (arm.pose.bones[n].matrix_basis.to_quaternion(), arm.pose.bones[n].location.copy()) for n in bones}


def put(got):
    for n, (q, p) in got.items():
        b = arm.pose.bones[n]
        b.rotation_mode = 'QUATERNION'
        b.rotation_quaternion, b.location = q, p
    bpy.context.view_layer.update()


def arms():
    """Локоть, кисть и её поворот у обеих рук."""
    return {s: (arm.pose.bones[f'mixamorig_{s}ForeArm'].head.copy(), arm.pose.bones[f'mixamorig_{s}Hand'].head.copy(),
                arm.pose.bones[f'mixamorig_{s}Hand'].matrix.to_quaternion()) for s in ('Left', 'Right')}


def held_back(q, base):
    """Поворот q, но не дальше COLLAR[1] от base — плавно, без упора."""
    turn = near(base.inverted() @ q, Quaternion())
    a, (free, most) = math.degrees(turn.angle), COLLAR
    if a <= free:
        return q
    return base @ Quaternion().slerp(turn, (free + (most - free) * (1 - math.exp(-(a - free) / (most - free)))) / a)


def near(q, to):
    return -q if q.dot(to) < 0 else q


goal = [pose(p) for p in scenes]
goal = goal * 2 if len(goal) == 1 else goal
frames, held = {}, {}
for f in range(f0, f1 + 1):
    sc.frame_set(f)
    frames[f], held[f] = now(), arms()


def calm(s, f):
    """Локоть без дрожи: среднее по соседним кадрам; на концах клипа — ровно как было."""
    def at(k):
        e = f0 if k < f0 else f1
        return held[k][s][0] if f0 <= k <= f1 else held[e][s][0] * 2 - held[2 * e - k][s][0]
    w = {d: math.exp(-d * d / 8) for d in range(-5, 6)}
    return sum((at(f + d) * x for d, x in w.items()), Vector()) / sum(w.values())


soft = {f: {s: calm(s, f) for s in ('Left', 'Right')} for f in held}
held = {f: {s: (soft[f][s], *held[f][s][1:]) for s in soft[f]} for f in held}
ends = []
for g in goal:
    put(g)
    ends.append(arms())
one = Quaternion()
fix = [{n: (near(frames[f][n][0].inverted() @ g[n][0], one), g[n][1] - frames[f][n][1]) for n in bones} for f, g in zip((f0, f1), goal)]
shift = [{s: (e[s][0] - held[f][s][0], e[s][1] - held[f][s][1], near(held[f][s][2].inverted() @ e[s][2], one)) for s in e} for f, e in zip((f0, f1), ends)]
for k, name in enumerate(('начало', 'конец')):
    far = sorted(((math.degrees(q.angle), n.replace('mixamorig_', '')) for n, (q, _) in fix[k].items()), reverse=True)[:5]
    print(name, 'поправка:', ', '.join(f'{n} {a:.0f}°' for a, n in far), '| кисти:', ', '.join(f'{s} {v[1].length * 100:.0f} см' for s, v in shift[k].items()))
lack = []
for f in range(f0, f1 + 1):
    t = (f - f0) / (f1 - f0)
    t = t * t * (3 - 2 * t)
    for n in bones:
        b = arm.pose.bones[n]
        q, p = frames[f][n]
        b.rotation_mode = 'QUATERNION'
        b.rotation_quaternion = q @ fix[0][n][0].slerp(fix[1][n][0], t)
        if n.endswith('Shoulder'):
            b.rotation_quaternion = held_back(b.rotation_quaternion.copy(), goal[0][n][0].slerp(near(goal[1][n][0], goal[0][n][0]), t))
        b.location = p + fix[0][n][1].lerp(fix[1][n][1], t)
    bpy.context.view_layer.update()
    for s in ('Left', 'Right'):
        up, fore, hand = (arm.pose.bones[f'mixamorig_{s}{x}'] for x in ('Arm', 'ForeArm', 'Hand'))
        long, low = (fore.head - up.head).length, (hand.head - fore.head).length
        elbow, wrist = (held[f][s][i] + shift[0][s][i].lerp(shift[1][s][i], t) for i in (0, 1))
        collar = arm.pose.bones[f'mixamorig_{s}Shoulder']
        for _ in range(3):                                  # не дотянуться — вперёд подаётся плечо
            over = (wrist - up.head).length - (long + low) * REACH
            over = math.log1p(math.exp(min(over / 0.006, 50))) * 0.006
            if over < 0.001:
                break
            m, arc = collar.matrix.copy(), up.head - collar.head
            turn = arc.rotation_difference(arc + (wrist - up.head).normalized() * over * 1.2)
            collar.matrix = Matrix.LocRotScale(m.translation, turn @ m.to_quaternion(), m.to_scale())
            bpy.context.view_layer.update()
        a = up.head.copy()
        way = wrist - a
        far, free = way.length / (long + low), 0.94
        far = (far if far < free else free + (0.99 - free) * (1 - math.exp(-(far - free) / (0.99 - free)))) * (long + low)       # мягкий предел: локоть не щёлкает
        lack.append((way.length - far, f, s))
        way.normalize()
        pole = elbow - a
        pole = (pole - way * pole.dot(way)).normalized()
        k = (long * long + far * far - low * low) / (2 * far)
        elbow, wrist = a + way * k + pole * max(long * long - k * k, 0) ** 0.5, a + way * far
        for b, tip, to in ((up, fore, elbow), (fore, hand, wrist)):
            m = b.matrix.copy()
            b.matrix = Matrix.LocRotScale(m.translation, (tip.head - m.translation).rotation_difference(to - m.translation) @ m.to_quaternion(), m.to_scale())
            bpy.context.view_layer.update()
        turn = held[f][s][2] @ shift[0][s][2].slerp(shift[1][s][2], t)
        hand.matrix = Matrix.LocRotScale(hand.matrix.translation, turn, hand.matrix.to_scale())
        bpy.context.view_layer.update()
    for n in bones:
        b = arm.pose.bones[n]
        if f > f0:
            b.rotation_quaternion = near(b.rotation_quaternion.copy(), frames[f - 1][n][0])
        b.keyframe_insert('rotation_quaternion', frame=f)
        b.keyframe_insert('location', frame=f)
        frames[f][n] = (b.rotation_quaternion.copy(), None)
bpy.ops.wm.save_as_mainfile(filepath=out)
print('ENDS кисть не дотянулась до', '{:.1f} см, кадр {}, {}'.format(max(lack)[0] * 100, *max(lack)[1:]), out)
