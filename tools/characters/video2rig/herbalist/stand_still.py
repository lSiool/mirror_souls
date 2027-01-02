r"""Стоит и дышит: последняя поза движения -> петля на 4 секунды. Общая стойка героя (Idle) — боевая, с кулаками: жителю после сцены она не подходит.

  "$MS_BLENDER" -b <движение.blend> --python stand_still.py -- <выход.blend> [кадров]

Вдох — грудь чуть назад, голова остаётся ровно; руки идут за плечами.
"""
import math
import sys

import bpy
from mathutils import Matrix, Quaternion

out, *rest = sys.argv[sys.argv.index('--') + 1:]
LONG = int(rest[0]) if rest else 96
DEEP = {'Spine1': 0.5, 'Spine2': 0.7, 'Neck': -0.6, 'Head': -0.6}        # градусов
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
sc.frame_set(int(round(arm.animation_data.action.frame_range[1])))
pose = {b.name: b.matrix_basis.copy() for b in arm.pose.bones}
arm.animation_data.action = bpy.data.actions.new('stand_still')
across = (arm.matrix_world.inverted().to_3x3() @ Matrix.Identity(3).col[0]).normalized()
for f in range(1, LONG + 2):
    sc.frame_set(f)
    breath = (1 - math.cos(2 * math.pi * (f - 1) / LONG)) / 2
    for b in arm.pose.bones:
        b.rotation_mode = 'QUATERNION'
        b.matrix_basis = pose[b.name]
    for b in arm.pose.bones:
        deep = DEEP.get(b.name.split('_')[-1])
        if deep:
            axis = b.bone.matrix_local.to_3x3().inverted() @ across
            b.rotation_quaternion = b.rotation_quaternion @ Quaternion(axis, math.radians(-deep * breath))
        b.keyframe_insert('rotation_quaternion', frame=f)
        b.keyframe_insert('location', frame=f)
sc.frame_start, sc.frame_end = 1, LONG + 1
bpy.ops.wm.save_as_mainfile(filepath=out)
