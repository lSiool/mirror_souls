r"""Запястье не загибается дальше человеческого: кисть доворачивается к линии предплечья, предмет в кулаке едет с ней.

  "$MS_BLENDER" -b <движение.blend> --python wrist_limit.py -- <выход.blend> <Left|Right> [с-по]

До EASY градусов всё остаётся как было, дальше угол сжимается и не превышает MOST. с-по — на этих кадрах инструмент в кулаке смотрит вперёд
(большой палец — от персонажа), вход и выход — за BLEND кадров. Потом — elbow_hinge.py и предметы.
"""
import math
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

EASY, MOST, BLEND = 22, 34, 16
out, side, *span = sys.argv[sys.argv.index('--') + 1:]
first, last = (int(x) for x in span[0].split('-')) if span else (0, 0)
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
update = bpy.context.view_layer.update
bone = lambda n: arm.pose.bones[f'mixamorig_{side}{n}']
ahead = (arm.matrix_world.to_3x3().inverted() @ Vector((0, -1, 0))).normalized()
hand = bone('Hand')
was = now = 0
for f in range(*(int(round(x)) + i for i, x in enumerate(arm.animation_data.action.frame_range))):
    sc.frame_set(f)
    update()
    fore = (hand.head - bone('ForeArm').head).normalized()
    F = (bone('HandMiddle1').head - hand.head).normalized()
    a = math.degrees(fore.angle(F))
    b = a if a < EASY else EASY + (MOST - EASY) * (1 - math.exp(-(a - EASY) / (MOST - EASY)))
    was, now = max(was, a), max(now, b)
    q = Quaternion(F.cross(fore).normalized(), math.radians(a - b)) if a > 1 else Quaternion()
    if span:
        w = min(1, max(0, (f - first + BLEND) / BLEND), max(0, (last + BLEND - f) / BLEND))
        w = w * w * (3 - 2 * w)
        u = q @ (bone('HandIndex1').head - bone('HandPinky1').head)
        F = q @ F
        u, goal = ((v - F * v.dot(F)).normalized() for v in (u, ahead))
        t = math.atan2(u.cross(goal).dot(F), u.dot(goal))
        q = Quaternion(F, t * w) @ q
    hand.matrix = Matrix.LocRotScale(hand.matrix.translation, q @ hand.matrix.to_quaternion(), hand.matrix.to_scale())
    update()
    hand.keyframe_insert('rotation_quaternion', frame=f)
bpy.ops.wm.save_as_mainfile(filepath=out)
print(f'WRIST {side}: загиб был до {was:.0f}°, стал до {now:.0f}°', out)
