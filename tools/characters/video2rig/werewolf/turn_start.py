r"""Оборотень в стойке — и он же кругом: первый и последний кадр разворота на месте.

  "$MS_BLENDER" -b <work>/wolf_stand/wolf_stand.blend --python tools/characters/video2rig/werewolf/turn_start.py -- <start.blend> <last.blend>

Ось — PIVOT, посередине между стопами и плечами (рост 2): вокруг неё же его повернёт игра.
"""
import math
import sys

import bpy
from mathutils import Matrix

PIVOT = (0, 0.16, 0)
start, last = sys.argv[sys.argv.index('--') + 1:]
rig = bpy.data.objects['Werewolf_Rig']
# Место под лапы на всём круге: невидимая коробка, по ней render_start.py ставит камеры; в риг (export_rig.py) она не идёт
bpy.ops.mesh.primitive_cube_add(location=(*PIVOT[:2], 1.0))
room = bpy.context.object
room.name, room.hide_render, room.scale = 'Frame', True, (1.15, 1.15, 1.0)
bpy.ops.wm.save_as_mainfile(filepath=start)
there = Matrix.Translation(PIVOT)
rig.matrix_world = there @ Matrix.Rotation(math.pi, 4, 'Z') @ there.inverted() @ rig.matrix_world
bpy.ops.wm.save_as_mainfile(filepath=last)
