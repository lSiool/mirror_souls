r"""Оборотень: первые кадры для съёмки — стоя (stand) и на четвереньках (fours).

  "$MS_BLENDER" -b --factory-startup --python tools/characters/video2rig/werewolf/build_start.py -- stand|fours <выход.blend>
Взять позу на четвереньках из клипа (один раз; кладёт fours.json рядом):
  … -- take <клип.blend> <кадр>

Риг — art/blender/werewolf2.blend (tools/characters/werewolf/build_werewolf.py), рост 2 м. Пасть прикрыта, пальцы расслаблены,
тряпки на поясе висят отвесно. Потом: blender/render_start.py -- --out <проект>/start (ключи — в prompts рядом).
"""
import json
import math
import pathlib
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

HERE = pathlib.Path(__file__).resolve().parent
RIG = HERE.parents[3] / 'art/blender/werewolf2.blend'
HEIGHT = 2.0
JAW = -8
OPEN = {'Index': (-25, -50, -40), 'Middle': (-25, -50, -40), 'Ring': (-25, -50, -40), 'Thumb': (-15, -15, -15)}
IDLE = 0.35


def set_turn(pb, axis, deg):
    """Поворот вокруг оси мира (позы покоя)."""
    pb.rotation_mode = 'QUATERNION'
    pb.rotation_quaternion = Quaternion(pb.bone.matrix_local.to_3x3().inverted() @ axis, math.radians(deg))


def main():
    a = sys.argv[sys.argv.index('--') + 1:]
    if a[0] == 'take':
        bpy.ops.wm.open_mainfile(filepath=a[1])
        bpy.context.scene.frame_set(int(a[2]))
        rig = bpy.data.objects['Werewolf_Rig']
        pose = {b.name: [round(x, 5) for x in (*b.rotation_quaternion, *b.location)] for b in rig.pose.bones
                if not b.name.startswith(('Skirt', 'Jaw', 'Ear'))}
        (HERE / 'fours.json').write_text(json.dumps(pose, indent=0), encoding='utf-8')
        return
    bpy.ops.wm.open_mainfile(filepath=str(RIG))
    rig, body = bpy.data.objects['Werewolf_Rig'], bpy.data.objects['Werewolf']
    bones = rig.data.bones
    if a[0] == 'fours':
        for n, v in json.loads((HERE / 'fours.json').read_text(encoding='utf-8')).items():
            pb = rig.pose.bones[n]
            pb.rotation_mode, pb.rotation_quaternion, pb.location = 'QUATERNION', v[:4], v[4:]
        for n in ('Neck', 'Head'):                             # смотрит вперёд, на добычу
            bpy.context.view_layer.update()
            pb = rig.pose.bones['mixamorig_' + n]
            m = pb.matrix.copy()
            pb.matrix = Matrix.Translation(m.translation) @ (Matrix.Rotation(math.radians(-9), 3, 'X') @ m.to_3x3()).to_4x4()
    else:
        for side in ('Left', 'Right'):
            for f, deg in OPEN.items():
                way = [(bones[f'mixamorig_{side}Hand{f}{i}'].tail_local - bones[f'mixamorig_{side}Hand{f}{i}'].head_local).normalized() for i in (1, 2, 3)]
                hinge = (way[0].cross(way[1]) + way[1].cross(way[2])).normalized()
                for i in (1, 2, 3):
                    set_turn(rig.pose.bones[f'mixamorig_{side}Hand{f}{i}'], hinge, deg[i - 1] * IDLE)
    set_turn(rig.pose.bones['Jaw'], Vector((1, 0, 0)), JAW)
    bpy.context.view_layer.update()
    for chain in ('Skirt_0_', 'Skirt_1_'):                     # ткань — отвесно, куда бы ни наклонился таз
        for i in range(3):
            pb = rig.pose.bones[f'{chain}{i}']
            pb.rotation_mode = 'QUATERNION'
            m = pb.matrix.copy()
            turn = (pb.tail - pb.head).normalized().rotation_difference(Vector((0, 1.1 if f'{chain}{i}' == 'Skirt_0_2' and a[0] == 'fours' else 0, -1)))
            part = Quaternion().slerp(turn, 0.0 if a[0] == 'stand' else 0.9)
            pb.matrix = Matrix.Translation(m.translation) @ (part.to_matrix() @ m.to_3x3()).to_4x4()
            bpy.context.view_layer.update()
    big = Matrix.Scale(HEIGHT, 4)
    body.parent = None
    body.data.transform(big)
    rig.data.transform(big)
    for pb in rig.pose.bones:
        pb.location = pb.location * HEIGHT
    body.parent = rig
    bpy.ops.wm.save_as_mainfile(filepath=a[1])


if __name__ == '__main__':
    main()
