r"""Исходная стойка оборотня: поза первого кадра съёмки — на модель ростом 1. В ней начинаются и кончаются все приёмы (join.py).

  "$MS_BLENDER" -b --factory-startup --python tools/characters/werewolf/stance.py -- <съёмочная сцена.blend> <выход.blend>
"""
import os
import sys

import bpy

scene, out = sys.argv[sys.argv.index('--') + 1:]
bpy.ops.wm.open_mainfile(filepath=scene)
rig = bpy.data.objects['Werewolf_Rig']
pose = {b.name: (b.matrix_basis.to_quaternion(), b.location / 2) for b in rig.pose.bones}      # съёмочная сцена ростом 2
bpy.ops.wm.open_mainfile(filepath=os.path.join(os.getcwd(), 'art/blender/werewolf2.blend'))
sc, rig = bpy.context.scene, bpy.data.objects['Werewolf_Rig']
sc.render.fps, sc.frame_start, sc.frame_end = 24, 1, 48
for f in (1, 48):
    for n, (q, at) in pose.items():
        b = rig.pose.bones[n]
        b.rotation_mode, b.rotation_quaternion = 'QUATERNION', q
        b.keyframe_insert('rotation_quaternion', frame=f)
        if not b.parent:
            b.location = at
            b.keyframe_insert('location', frame=f)
bpy.ops.wm.save_as_mainfile(filepath=out)
print('СТОЙКА', out)
