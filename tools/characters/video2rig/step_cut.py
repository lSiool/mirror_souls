"""Шаг вперёд — из клипа в игру: таз остаётся на месте, а насколько персонаж ушёл, печатается таблицей (video2rig).

  blender -b движение.blend --python tools/characters/video2rig/step_cut.py -- <куда.blend> Hammer [0.25]

В ролике удар снят с настоящим шагом: тело уходит вперёд и возвращается. Если оставить это в клипе, модель отъезжает от своей
капсулы — влезает в героя, а рывок из кода ещё и тащит опорную стопу по полу. Поэтому путь таза вперёд (−Y) снимается с костей и
с предмета, а двигает им игра — по таблице [секунда клипа, метры при росте 1] (Blacksmith.SWEEP_STEP). Отход назад на
замахе (таз позади начала) остаётся в клипе. Последнее число — шаг таблицы, с.
"""
import math
import sys

import bpy
from mathutils import Vector

out, prop = sys.argv[sys.argv.index('--') + 1:][:2]
extra = sys.argv[sys.argv.index('--') + 3:]
every = float(extra[0]) if extra else 0.25
sc = bpy.context.scene
fps = sc.render.fps
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE' and o.animation_data and o.animation_data.action)
item = bpy.data.objects[prop]
hips = next(b for b in arm.pose.bones if b.name.endswith('Hips'))


def curves(o):
    action = o.animation_data.action
    if hasattr(action, 'fcurves'):
        return list(action.fcurves)
    return [c for layer in action.layers for strip in layer.strips for bag in strip.channelbags for c in bag.fcurves
            if bag.slot == o.animation_data.action_slot]


frames = range(sc.frame_start, sc.frame_end + 1)
way = []
for f in frames:
    sc.frame_set(f)
    way.append(-(arm.matrix_world @ hips.head).y)
way = [max(0.0, w - way[0]) for w in way]
sigma = 0.06 * fps
near = range(-int(3 * sigma), int(3 * sigma) + 1)
bell = [math.exp(-0.5 * (k / sigma) ** 2) for k in near]
gone = [sum(b * way[min(max(i + k, 0), len(way) - 1)] for k, b in zip(near, bell)) / sum(bell) for i in range(len(way))]
at = lambda frame: gone[min(max(int(round(frame)) - sc.frame_start, 0), len(gone) - 1)]


def shift(o, path, axis):
    """axis — насколько меняется каждая составляющая на метр пути назад."""
    done = 0
    for c in curves(o):
        if c.data_path != path or abs(axis[c.array_index]) < 1e-6:
            continue
        for key in c.keyframe_points:
            d = at(key.co.x) * axis[c.array_index]
            key.co.y += d
            key.handle_left.y += d
            key.handle_right.y += d
        c.update()
        done += 1
    assert done, f'нет ключей {path}'


back = Vector((0.0, 1.0, 0.0))
rest = (arm.matrix_world @ hips.bone.matrix_local).to_3x3()
shift(arm, f'pose.bones["{hips.name}"].location', rest.inverted() @ back)
shift(item, 'location', back)
step = max(1, round(every * fps))
print('STEP', [[round(i / fps, 2), round(gone[i], 3)] for i in range(0, len(gone), step)])
left = []
for f in frames:
    sc.frame_set(f)
    left.append(-(arm.matrix_world @ hips.head).y)
print(f'STEP путь до {max(gone):.2f} м; таз теперь гуляет {min(left):.2f}…{max(left):.2f} м')
bpy.ops.wm.save_as_mainfile(filepath=out)
