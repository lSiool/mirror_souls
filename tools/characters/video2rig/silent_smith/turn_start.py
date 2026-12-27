"""Кузнец в своей боевой стойке из игры (первый кадр клипа Smith_Guard) — и он же, развёрнутый на 180° вокруг своей оси:
первый и последний кадр ролика разворота.

  "$MS_BLENDER" -b <work>/silent_smith/silent_smith.blend --python turn_start.py -- <start.blend> <last.blend>
"""
import math
import pathlib
import sys

import bpy
from mathutils import Matrix, Vector

GAME = pathlib.Path(__file__).resolve().parents[4]
start, last = sys.argv[sys.argv.index('--') + 1:]
AT, WAY = Vector((.32, -.28, 1.0)), Vector((-.85, -.08, .45)).normalized()     # рукоять в build_stance.py
mount = Matrix.Translation(AT) @ Vector((0, 0, 1)).rotation_difference(WAY).to_matrix().to_4x4()
sc = bpy.context.scene
arm, hammer = bpy.data.objects['Smith_Rig'], bpy.data.objects['Hammer']
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=str(GAME / 'assets/characters/silent_smith/clips/smith_guard.glb'))
new = set(bpy.data.objects) - before
ref = next(o for o in new if o.type == 'ARMATURE')
grip = next(o for o in new if o.name.startswith('HammerGrip'))
move = ref.animation_data.nla_tracks[0].strips[0].action     # импорт оставляет движение костей заглушённой дорожкой
ref.animation_data.action = move
ref.animation_data.action_slot = move.slots[0]
sc.frame_set(1)
bpy.context.view_layer.update()
pose = {pb.name.replace(':', '_'): pb.matrix.copy() for pb in ref.pose.bones}
hammer.matrix_world = grip.matrix_world @ mount.inverted()
for pb in arm.pose.bones:                                   # родители в списке идут раньше детей
    if pb.name in pose:
        pb.matrix = pose[pb.name]
        bpy.context.view_layer.update()
for o in new:
    bpy.data.objects.remove(o)
shaft = (hammer.matrix_world.to_3x3() @ WAY).normalized()
off = {}
for side in ('Right', 'Left'):
    d = pose[f'mixamorig_{side}Hand'].translation - hammer.matrix_world @ AT
    off[side] = (d - shaft * d.dot(shaft)).length
assert max(off.values()) < 0.15, f'руки не на рукояти: {off}'
miss = max((arm.pose.bones[n].matrix.translation - m.translation).length for n, m in pose.items() if n in arm.pose.bones)
# Место под весь круг молота: невидимая коробка, по ней render_start.py ставит камеры. В риг (export_rig.py) она не идёт.
bpy.ops.mesh.primitive_cube_add(location=(0, 0, 1.0))
room = bpy.context.object
room.name, room.hide_render, room.scale = 'Frame', True, (1.75, 1.75, 1.0)
print('TURN костей', len(pose), 'промах, м', round(miss, 4), 'таз', [round(x, 2) for x in arm.pose.bones['mixamorig_Hips'].head])
bpy.ops.wm.save_as_mainfile(filepath=start)
half = Matrix.Rotation(math.pi, 4, 'Z')
arm.matrix_world = half @ arm.matrix_world
hammer.matrix_world = half @ hammer.matrix_world
bpy.ops.wm.save_as_mainfile(filepath=last)
