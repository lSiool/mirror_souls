r"""Пасть и уши оборотня поверх готового движения (после paws.py): в роликах они читаются плохо, поэтому — ключами.

  "$MS_BLENDER" -b --factory-startup --python tools/characters/werewolf/mouth.py -- <клип.blend> <выход.blend> кадр:пасть:уши …

Кадры — с единицы, углы — градусы: пасть 0 — как в покое (приоткрыта), 20 — раскрыта во всю, −8 — зубы сомкнуты; уши + — прижаты назад.
За пределы SHUT…WIDE челюсть не пускаем: дальше клыки протыкают губу, а подбородок уходит в горло.
Движение кладётся на свежую модель (art/blender/werewolf2.blend): поправили веса — приёмы достаточно пересобрать.
"""
import math
import os
import sys

import bpy
from mathutils import Quaternion, Vector

SHUT, WIDE = -8, 22
src, out, *keys = sys.argv[sys.argv.index('--') + 1:]
bpy.ops.wm.open_mainfile(filepath=src)
fps = bpy.context.scene.render.fps
name = bpy.data.objects['Werewolf_Rig'].animation_data.action.name
bpy.ops.wm.open_mainfile(filepath=os.path.join(os.getcwd(), 'art/blender/werewolf2.blend'))
with bpy.data.libraries.load(os.path.abspath(src)) as (there, here):
    here.actions = [name]
action = here.actions[0]
rig = bpy.data.objects['Werewolf_Rig']
for b in rig.pose.bones:
    b.rotation_mode = 'QUATERNION'
data = rig.animation_data_create()
data.action = action
data.action_slot = action.slots[0]
scene = bpy.context.scene
scene.render.fps, scene.frame_start, scene.frame_end = fps, 1, int(round(action.frame_range[1]))
rows = [[float(x) for x in k.split(':')] for k in keys]
for row in rows:
    if not SHUT <= row[1] <= WIDE:
        sys.exit(f'Error: пасть {row[1]} на кадре {row[0]} — можно от {SHUT} до {WIDE}')
for name, col, sign in (('Jaw', 1, 1), ('EarLeft', 2, -1), ('EarRight', 2, -1)):
    b = rig.pose.bones[name]
    for f in range(1, scene.frame_end + 1):      # прежние ключи стоят в каждом кадре — убрать
        b.keyframe_delete('rotation_quaternion', frame=f)
        b.keyframe_delete('location', frame=f)
    b.location = (0, 0, 0)
    axis = b.bone.matrix_local.to_3x3().inverted() @ Vector((1, 0, 0))
    for row in rows:
        b.rotation_quaternion = Quaternion(axis, math.radians(sign * row[col]))
        b.keyframe_insert('rotation_quaternion', frame=row[0])
bpy.ops.wm.save_as_mainfile(filepath=out)
print('ПАСТЬ', len(rows), 'ключей', scene.frame_end, 'кадров')
