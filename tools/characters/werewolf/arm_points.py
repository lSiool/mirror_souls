r"""Рука по точкам с ролика — там, где читатель ошибся (смаз на взмахе, перепутанные лапы).

  "$MS_BLENDER" -b --factory-startup --python tools/characters/werewolf/arm_points.py -- <клип.blend> <выход.blend> <cameras.json> <точки.txt>

Строка точек: «Right кадр  локоть_x y  кисть_x y  локоть_x y  кисть_x y» — пиксели ролика 1280×720, сперва вид спереди, потом сбоку
(x сбоку — от края всего кадра). «Right кадр =» — здесь рука ещё (уже) как прочитана; «Right кадр ~ x y z» — как прочитана, но сдвинута (доли роста). Кадры — как в ролике, с нуля.
«Hips кадр на_сколько_выше» (доли роста) — опустить корпус, если рука не достаёт до пола; стопы остаются на своих местах.
"""
import json
import pathlib
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from limbs import reach  # noqa: E402

P, TALL = 'mixamorig_', 2.0


def main():
    src, out, cams, keys = sys.argv[sys.argv.index('--') + 1:]
    front, side = json.load(open(cams))['views']
    k = 720 / front['height_px']

    def spot(f, s):
        x = front['location'][0] + (f[0] / (front['width_px'] * k) - 0.5) * front['ortho_width']
        y = side['location'][1] + ((s[0] - side['x0_px'] * k) / (side['width_px'] * k) - 0.5) * side['ortho_width']
        z = [v['location'][2] + (0.5 - p[1] / 720) * v['ortho_height'] for v, p in ((front, f), (side, s))]
        return Vector((x, y, sum(z) / 2)) / TALL

    arms, sink = {}, []
    for line in open(keys, encoding='utf-8'):
        n = line.split('#')[0].split()
        if n and n[0] == 'Hips':
            sink.append((int(n[1]) + 1, float(n[2])))
        elif n:
            v = [float(x) for x in n[2:] if x not in '=~']
            arms.setdefault(n[0], []).append((int(n[1]) + 1, (spot(v[0:2], v[4:6]), spot(v[2:4], v[6:8])) if len(v) == 8 else Vector(v or (0, 0, 0))))
    bpy.ops.wm.open_mainfile(filepath=src)
    sc, rig = bpy.context.scene, bpy.data.objects['Werewolf_Rig']
    update = bpy.context.view_layer.update
    hips = rig.pose.bones[P + 'Hips']
    for (f0, z0), (f1, z1) in zip(sink, sink[1:]):
        for f in range(f0, f1 + (f1 == sink[-1][0])):
            sc.frame_set(f)
            legs = [[rig.pose.bones[P + s + b] for b in ('UpLeg', 'Leg', 'Foot')] for s in ('Left', 'Right')]
            held = [leg[2].matrix.translation.copy() for leg in legs]
            x = (f - f0) / (f1 - f0)
            hips.matrix = Matrix.Translation((0, 0, z0 + (z1 - z0) * x * x * (3 - 2 * x))) @ hips.matrix
            update()
            for leg, where in zip(legs, held):
                reach(*leg, where)
            hips.keyframe_insert('location', frame=f)
            for bone in (x for leg in legs for x in leg):
                bone.keyframe_insert('rotation_quaternion', frame=f)
    for name, line in arms.items():
        up, fore, hand = (rig.pose.bones[P + name + b] for b in ('Arm', 'ForeArm', 'Hand'))
        held = []
        for f, spots in line:
            sc.frame_set(f)
            held.append((f, spots if isinstance(spots, tuple) else (fore.matrix.translation + spots, hand.matrix.translation + spots)))
        done = []
        for f in range(held[0][0], held[-1][0] + 1):
            i = max(j for j, h in enumerate(held) if h[0] <= f)
            if i == len(held) - 1:
                continue
            row = [held[max(i - 1, 0)], held[i], held[i + 1], held[min(i + 2, len(held) - 1)]]
            t = [r[0] for r in row]
            x = (f - t[1]) / (t[2] - t[1])
            at = []
            for j in (0, 1):
                p = [r[1][j] for r in row]
                m1 = (p[2] - p[0]) / max(t[2] - t[0], 1) * (t[2] - t[1])
                m2 = (p[3] - p[1]) / max(t[3] - t[1], 1) * (t[2] - t[1])
                at.append(p[1] * (2 * x**3 - 3 * x**2 + 1) + m1 * (x**3 - 2 * x**2 + x) + p[2] * (3 * x**2 - 2 * x**3) + m2 * (x**3 - x**2))
            sc.frame_set(f)
            short = reach(up, fore, hand, at[1], at[0], keep=False)
            done.append((f, [(b, b.rotation_quaternion.copy()) for b in (up, fore)], short))
        for f, turns, _ in done:
            for b, q in turns:
                b.rotation_quaternion = q
                b.keyframe_insert('rotation_quaternion', frame=f)
        print('РУКА', name, len(done), 'кадров; не дотянулась, доли роста:', round(max(d[2] for d in done), 3))
    bpy.ops.wm.save_as_mainfile(filepath=out)


main()
