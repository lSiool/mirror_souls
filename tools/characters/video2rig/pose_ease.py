r"""Кости, которых ролик не показывает (подол, пальцы, носки сапог): от позы первого кадра к позе последнего — в свои кадры, а не весь клип.

  "$MS_BLENDER" -b <движение.blend> --python pose_ease.py -- <выход.blend> <маска>:<a>-<b> … [flat=<Left|Right>:<a>-<b>] …

Маска — начало имени кости (Skirt, mixamorig_RightHandI…, можно RightHand* — тогда все пальцы этой руки). Ставить после ends_match.py: он приводит
к позам сцен концы клипа, а середину правит понемногу — подол и пальцы «плыли» бы всё движение.
flat — стопа стоит на носке: носок сапога лежит на земле и смотрит вперёд (−Y), вход и выход — за 4 кадра.
"""
import math
import sys

import bpy
from mathutils import Quaternion, Vector

out, *jobs = sys.argv[sys.argv.index('--') + 1:]
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
sc = bpy.context.scene
f0, f1 = (int(round(x)) for x in arm.animation_data.action.frame_range)
update = bpy.context.view_layer.update
plan, flat = {}, []
for job in jobs:
    mask, span = job.split(':')
    a, b = (int(x) for x in span.split('-'))
    if mask.startswith('flat='):
        flat.append((arm.pose.bones[f'mixamorig_{mask[5:]}ToeBase'], a, b))
        continue
    fingers = mask.endswith('*')
    for p in arm.pose.bones:
        n = p.name.removeprefix('mixamorig_')
        if n.startswith(mask.rstrip('*')) and not (fingers and n == mask.rstrip('*')):
            plan[p.name] = (p, a, b)
ends = []
for f in (f0, f1):
    sc.frame_set(f)
    ends.append({n: p.matrix_basis.to_quaternion() for n, (p, _, _) in plan.items()})
most = 0
for f in range(f0, f1 + 1):
    sc.frame_set(f)
    for n, (p, a, b) in plan.items():
        t = min(max((f - a) / max(b - a, 1), 0.0), 1.0)
        t = t * t * (3 - 2 * t)
        q0, q1 = ends[0][n], ends[1][n]
        if q0.dot(q1) < 0:
            q1 = Quaternion([-x for x in q1])
        p.rotation_mode = 'QUATERNION'
        p.rotation_quaternion = q0.slerp(q1, t)
        p.keyframe_insert('rotation_quaternion', frame=f)
    update()
    for p, a, b in flat:
        w = min(max((f - a + 4) / 4, 0), max((b + 4 - f) / 4, 0), 1)
        if w <= 0:
            continue
        space = arm.matrix_world.to_3x3()
        now = (space @ p.matrix.col[1].to_3d()).normalized()
        turn = now.rotation_difference(Vector((now.x * .5, -1, 0)).normalized())
        ax, ang = turn.to_axis_angle()
        ang = min(ang, math.radians(75)) * w
        most = max(most, math.degrees(ang))
        m = p.matrix.copy()
        q = Quaternion(space.inverted() @ ax, ang) @ m.to_quaternion()
        new = q.to_matrix().to_4x4()
        new.translation = m.translation
        p.matrix = new
        update()
        p.keyframe_insert('rotation_quaternion', frame=f)
print(f'EASE костей {len(plan)}, носок довёрнут до {most:.0f}°', out)
bpy.ops.wm.save_as_mainfile(filepath=out)
