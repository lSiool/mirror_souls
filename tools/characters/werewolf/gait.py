r"""Шаг по кругу из ролика «бег на месте»: несколько одинаковых шагов усреднить в один и пустить вперёд с настоящей скоростью.

  "$MS_BLENDER" -b --factory-startup --python tools/characters/werewolf/gait.py -- <дубль.blend> <выход.blend> <первый кадр> <период> <кругов> [head=12] [speed=0.05] [times=4]
  … -- cut <готовое.blend> <круг.blend> <период> [круг по счёту = 2]

Кадры — ролика, с нуля. Идёт вперёд — значит, лапа на опоре стоит на месте: дальше обычные join.py и paws.py. cut вырезает один круг и убирает ход:
в игре тело двигает сама игра, скорость (доли роста за секунду) печатается. head — поднять голову на столько градусов: подгонка её роняет.
"""
import math
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

P = 'mixamorig_'
PAWS = ('LeftToeBase', 'RightToeBase', 'LeftHandMiddle1', 'RightHandMiddle1')


def key(rig, pose, hips, f, last):
    for b in rig.pose.bones:
        q = pose[b.name].copy()
        if b.name in last and last[b.name].dot(q) < 0:
            q.negate()
        last[b.name] = q
        b.rotation_mode, b.rotation_quaternion = 'QUATERNION', q
        b.keyframe_insert('rotation_quaternion', frame=f)
    h = rig.pose.bones[P + 'Hips']
    h.location = hips
    h.keyframe_insert('location', frame=f)


def main():
    a = sys.argv[sys.argv.index('--') + 1:]
    opts = dict(x.split('=') for x in a if '=' in x and ':' not in x.split('=')[0])
    a = [x for x in a if x.split('=')[0] not in opts]
    cut = a[0] == 'cut'
    src, out, *n = a[1:] if cut else a
    bpy.ops.wm.open_mainfile(filepath=src)
    sc, rig = bpy.context.scene, bpy.data.objects['Werewolf_Rig']
    hips = rig.pose.bones[P + 'Hips']
    turn = hips.bone.matrix_local.to_3x3()                 # место таза: из осей кости в оси мира
    if cut:
        period, which = int(n[0]), int(n[1]) if len(n) > 1 else 2
        first = 1 + period * (which - 1)
        frames = []
        for f in range(first, first + period + 1):
            sc.frame_set(f)
            frames.append(({b.name: b.rotation_quaternion.copy() if b.rotation_mode == 'QUATERNION' else b.matrix_basis.to_quaternion() for b in rig.pose.bones}, turn @ hips.location))
        go = (frames[-1][1] - frames[0][1]).y
        # Последний кадр равен первому: остаток расхождения раздать по кругу
        ends = {b: (frames[0][0][b], frames[-1][0][b]) for b in frames[0][0]}
        rig.animation_data_clear()
        last = {}
        for i, (pose, at) in enumerate(frames):
            k = i / period
            for b, (p, q) in ends.items():
                q = q if p.dot(q) >= 0 else -q
                pose[b] = Quaternion().slerp(p @ q.inverted(), k) @ pose[b]
            key(rig, pose, turn.inverted() @ (at - Vector((0, go * (which - 1 + k), 0))), i + 1, last)
        sc.frame_start, sc.frame_end = 1, period + 1
        bpy.ops.wm.save_as_mainfile(filepath=out)
        print('КРУГ', period, 'кадров, скорость', round(-go / period * sc.render.fps, 3), 'роста в секунду')
        return
    first, period, rounds = map(int, n)
    mean = []
    for k in range(period):
        quats, place = {}, Vector()
        for c in range(rounds):
            sc.frame_set(first + k + c * period + 1)
            for b in rig.pose.bones:
                q = b.matrix_basis.to_quaternion()
                s = quats.get(b.name)
                quats[b.name] = q.copy() if s is None else Quaternion([x + y for x, y in zip(s, q if s.dot(q) >= 0 else -q)])
            place += hips.location
        mean.append(({b: q.normalized() for b, q in quats.items()}, place / rounds))
    rig.animation_data_clear()
    lift = math.radians(float(opts.get('head', 0)))
    spots = {p: [] for p in PAWS}
    for i, (pose, at) in enumerate(mean):
        for b in rig.pose.bones:
            b.rotation_mode, b.rotation_quaternion = 'QUATERNION', pose[b.name]
        hips.location = at
        bpy.context.view_layer.update()
        for b in ('Neck', 'Head'):
            x = rig.pose.bones[P + b]
            m = x.matrix.copy()
            x.matrix = Matrix.Translation(m.translation) @ (Matrix.Rotation(-lift / 2, 3, 'X') @ m.to_3x3()).to_4x4()
            bpy.context.view_layer.update()
            pose[P + b] = x.rotation_quaternion.copy()
        for p in PAWS:
            spots[p].append(rig.pose.bones[P + p].matrix.translation.copy())
    speeds = []
    for p, s in spots.items():
        low = min(v.z for v in s)
        on = [i for i in range(period) if max(s[i].z, s[(i + 1) % period].z) < low + 0.035]
        v = sorted((s[(i + 1) % period] - s[i]).y for i in on)
        print('ЛАПА', p, 'ниже всего', round(low, 3), 'на опоре', on, 'ход', [round(x, 3) for x in v])
        speeds += [x for x in v if x > 0]
    speed = float(opts['speed']) if 'speed' in opts else sorted(speeds)[len(speeds) // 2]
    times = int(opts.get('times', 4))
    last, back = {}, turn.inverted()
    for f in range(period * times + 1):
        pose, at = mean[f % period]
        key(rig, pose, at + back @ Vector((0, -speed * f, 0)), f + 1, last)
    sc.frame_start, sc.frame_end = 1, period * times + 1
    bpy.ops.wm.save_as_mainfile(filepath=out)
    print('ШАГ', period, 'кадров,', round(speed * sc.render.fps, 3), 'роста в секунду')


main()
