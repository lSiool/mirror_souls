"""Сустав головы — от плеч к основанию черепа, чтобы шея вытягивалась (зверь пригнулся и смотрит вперёд).

  "$MS_BLENDER" -b <rig.blend> --python tools/characters/rig/skull_joint.py -- <out.blend>

Mixamo поставил Neck и Head оборотня в одну точку у плеч: череп, шея и загривок гнулись одним куском. Скрипт ведёт
кость Neck до основания черепа, ставит туда голову Head и делит её веса: холка и горло — шее, череп — голове,
между ними плавный переход. Сетка в покое не двигается, клипы и стартовый кадр video2rig остаются прежними.
Числа SKULL, AXIS, FROM, TO — под нынешнюю модель оборотня. Исходный .blend не меняется.
"""
import sys, os, bpy, numpy as np
from mathutils import Vector
SKULL = Vector((0.0, -0.045, 1.85))          # основание черепа (мир, м)
AXIS = Vector((0.0, -0.85, 0.53)).normalized()  # вдоль шеи вперёд-вверх
FROM, TO = 0.11, 0.26                        # переход «шея -> череп» вдоль AXIS от сустава шеи, м
out = os.path.abspath(sys.argv[sys.argv.index('--') + 1])
rig = bpy.data.objects['Werewolf_Rig']; P = 'mixamorig_'
inv = rig.matrix_world.inverted()
neck0 = rig.matrix_world @ rig.data.bones[P + 'Neck'].head_local
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode='EDIT')
eb = rig.data.edit_bones
h, n = eb[P + 'Head'], eb[P + 'Neck']
old_axes = {b.name: b.x_axis.copy() for b in (h, n)}
ln = h.tail - h.head
h.head = inv @ SKULL; h.tail = h.head + ln
xa = n.x_axis.copy()
n.tail = inv @ SKULL
best = min((((n.__setattr__('roll', r), -(n.x_axis.dot(xa)))[1], r) for r in np.linspace(-np.pi, np.pi, 721)))
n.roll = best[1]
print('NECK axes', [round(v, 2) for v in n.x_axis], 'was', [round(v, 2) for v in xa], 'HEAD', [round(v, 2) for v in h.x_axis])
bpy.ops.object.mode_set(mode='OBJECT')
ob = bpy.data.objects['Werewolf_Young']
gh, gn = ob.vertex_groups[P + 'Head'], ob.vertex_groups[P + 'Neck']
moved = 0
for v in ob.data.vertices:
    w = {g.group: g.weight for g in v.groups}
    wh = w.get(gh.index, 0.0)
    if wh <= 0: continue
    s = ((ob.matrix_world @ v.co) - neck0).dot(AXIS)
    k = min(max((s - FROM) / (TO - FROM), 0), 1); k = k * k * (3 - 2 * k)
    if k >= 1: continue
    gh.add([v.index], wh * k, 'REPLACE') if k > 0 else gh.remove([v.index])
    gn.add([v.index], w.get(gn.index, 0.0) + wh * (1 - k), 'REPLACE'); moved += 1
print('MOVED', moved)
bpy.ops.wm.save_as_mainfile(filepath=out)
