r"""Задержать движение на середине: тело плавно замирает, руки тем временем успевают сделать своё (hands_clear.py).

  "$MS_BLENDER" -b <движение.blend> --python slow_part.py -- <выход.blend> <тормозит с>-<замер>-<пошёл>-<опять в темпе> [темп=0.08] [end=<последний кадр ролика>]

Кадры — новые; до первого из них номера не меняются. Кадр ролика на каждом новом кадре считается по скорости, без рывка на стыках. Печатает длину.
Только обрезать хвост — кадры за концом ролика: 900-901-902-903 end=63.
"""
import sys

import bpy

out, spans, *opt = sys.argv[sys.argv.index('--') + 1:]
a, b, c, d = (int(x) for x in spans.split('-'))
slow = next((float(x) for x in opt if '=' not in x), 0.08)
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
sc = bpy.context.scene
f0, f1 = (int(round(x)) for x in arm.animation_data.action.frame_range)
last = next((int(x[4:]) for x in opt if x.startswith('end=')), f1)
ease = lambda x: (lambda k: k * k * (3 - 2 * k))(min(max(x, 0), 1))
pace = lambda f: 1 - (1 - slow) * ease((f - a) / (b - a)) * (1 - ease((f - c) / (d - c)))
at, times = float(f0), [float(f0)]
while at < last:
    f = f0 + len(times) - 1
    at = min(at + (pace(f) + pace(f + 1)) / 2, last)
    times.append(at)
poses = []
for t in times:
    sc.frame_set(int(t), subframe=t - int(t))
    poses.append({p.name: p.matrix_basis.decompose() for p in arm.pose.bones})
arm.animation_data.action = bpy.data.actions.new('slow')
before = {}
for k, pose in enumerate(poses):
    for p in arm.pose.bones:
        p.rotation_mode = 'QUATERNION'
        place, turn, size = pose[p.name]
        if p.name in before and before[p.name].dot(turn) < 0:
            turn = -turn
        before[p.name] = turn
        p.location, p.rotation_quaternion, p.scale = place, turn, size
        p.keyframe_insert('location', frame=f0 + k)
        p.keyframe_insert('rotation_quaternion', frame=f0 + k)
sc.frame_start, sc.frame_end = f0, f0 + len(times) - 1
bpy.ops.wm.save_as_mainfile(filepath=out)
print('EASE длина', sc.frame_end, 'кадр ролика на', b, '—', round(times[min(b - f0, len(times) - 1)], 1), 'на', c, '—', round(times[min(c - f0, len(times) - 1)], 1))
