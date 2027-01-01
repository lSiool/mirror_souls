r"""Срезанная трава в левой руке смотрит головкой вверх: кисть доворачивается так, чтобы стебель стоял, — от среза до мешочка.

  "$MS_BLENDER" -b <движение.blend> --python stem_upright.py -- <выход.blend> <срез> <ещё прямо> <в мешочке>

До кадра среза стебель растёт в земле (вертикально); после «ещё прямо» кисть плавно возвращается к своему повороту. Запястье не сдвигается. Потом — elbow_hinge.py.
"""
import sys

import bpy
from mathutils import Matrix, Vector

out, *k = sys.argv[sys.argv.index('--') + 1:]
cut, keep, end = map(int, k)
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
hand = arm.pose.bones['mixamorig_LeftHand']
up = (arm.matrix_world.to_3x3().inverted() @ Vector((0, 0, 1))).normalized()
sc.frame_set(cut)
stem = hand.matrix.to_quaternion().inverted() @ up
worst = 0
for f in range(cut, end + 1):
    sc.frame_set(f)
    m = hand.matrix.copy()
    turn = (m.to_quaternion() @ stem).rotation_difference(up)
    worst = max(worst, turn.angle)
    t = max(0, (f - keep) / (end - keep))
    turn = turn.slerp(turn.__class__(), t * t * (3 - 2 * t))
    hand.matrix = Matrix.LocRotScale(m.translation, turn @ m.to_quaternion(), m.to_scale())
    hand.keyframe_insert('rotation_quaternion', frame=f)
bpy.ops.wm.save_as_mainfile(filepath=out)
print(f'STEM стебель кренился до {worst * 57.3:.0f}°', out)
