r"""Голова на стыке круга: остаётся в рабочем повороте, а не возвращается к позе первого кадра ролика.

  "$MS_BLENDER" -b <сцена.blend> --python head_even.py -- <выход.blend> <с какого кадра> <до какого кадра после начала> [за сколько кадров]

Шея и голова с кадра «с» плавно приходят к позе кадра «до» и держат её через стык; тело и руки не трогаются.
"""
import sys

import bpy

a = sys.argv[sys.argv.index('--') + 1:]
out, p, q = a[0], int(a[1]), int(a[2])
over = int(a[3]) if len(a) > 3 else 16
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
neck, head = (arm.pose.bones['mixamorig_' + n] for n in ('Neck', 'Head'))
pose = {}
for f in (p, q):
    sc.frame_set(f)
    pose[f] = neck.matrix_basis.to_quaternion(), head.matrix.to_quaternion()
F0, F1 = sc.frame_start, sc.frame_end
last = None
for f in [*range(p, F1 + 1), *range(F0, q + 1)]:
    t = min((f - p) / over, 1) if f >= p else 1
    t = t * t * (3 - 2 * t)
    sc.frame_set(f)
    a0, a1 = pose[p], pose[q]
    neck.rotation_mode = head.rotation_mode = 'QUATERNION'
    neck.rotation_quaternion = a0[0].slerp(a1[0] if a0[0].dot(a1[0]) >= 0 else -a1[0], t)
    bpy.context.view_layer.update()
    m = a0[1].slerp(a1[1] if a0[1].dot(a1[1]) >= 0 else -a1[1], t).to_matrix().to_4x4()    # голова — в осях модели: корпус её не доворачивает
    m.translation = head.matrix.translation
    head.matrix = m
    if last and last.dot(head.rotation_quaternion) < 0:
        head.rotation_quaternion = -head.rotation_quaternion
    last = head.rotation_quaternion.copy()
    for b in (neck, head):
        b.keyframe_insert('rotation_quaternion', frame=f)
sc.frame_set(F0)
bpy.ops.wm.save_as_mainfile(filepath=out)
print('OK', out)
