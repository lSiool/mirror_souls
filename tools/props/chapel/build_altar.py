r"""Алтарь часовни (§8.3): ниша за стрельчатой аркой для Главного Зеркала, ступени и свечи.

  "$MS_BLENDER" -b --factory-startup --python tools/props/chapel/build_altar.py -- assets/props/chapel_altar

chapel_altar.glb — в осях комнаты (x, вверх, к зрителю), candles.json — фитили. Материалы называются как фактуры комнаты (ashlar,
stone_trim, flagstones, wax): их ставит build_village.py. Он же знает, что стена — в z = -2, а задняя стена ниши — в z = -3,55."""
import json
import math
import os
import random
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from gothic import Stone, arch, roll, shaft  # noqa: E402

out = os.path.abspath(sys.argv[-1])
bpy.ops.wm.read_factory_settings(use_empty=True)

WALL, TOP, SIDE = 2.0, 16.5, 5.0                  # лицо стены, верх, край среднего куска стены
HALF, SPRING, REACH = 3.2, 9.3, 5.9                # арка
BACK, NICHE = 3.55, 3.0                            # задняя стена ниши, полширины


# Глубина в Blender: -Y к зрителю, поэтому стена комнаты z = -2 — это y = +2.
def chapel_altar():
    s = Stone()
    path = arch(HALF, SPRING, REACH, 16)
    for sign in (-1, 1):
        side = sorted([(x, z) for x, z in path if x * sign >= -1e-6], key=lambda q: q[1])
        s.grid([[(x, WALL, z), (SIDE * sign, WALL, z)] for x, z in side], 'ashlar', False, False, sign < 0)
    apex = max(z for _, z in path)
    s.add([(-SIDE, WALL, apex), (SIDE, WALL, apex), (SIDE, WALL, TOP), (-SIDE, WALL, TOP)], [(0, 1, 2, 3)], 'ashlar', False)
    # Обломы: наличник на стене и три уступа с валиками вглубь ниши.
    profile = [(0.42, WALL), (0.42, WALL - 0.1)] + roll(0.27, WALL - 0.1, 0.11, 7, 0, -180) + [(0.1, WALL - 0.1), (0.1, WALL)]
    for o, y, r in ((0.0, WALL + 0.04, 0.1), (-0.2, WALL + 0.3, 0.095), (-0.39, WALL + 0.56, 0.09)):
        profile += roll(o, y, r, 7, 30, -210) + [(o - 0.11, y + 0.1), (o - 0.11, y + 0.18)]
    profile += [(-0.52, WALL + 0.95)]
    s.moulding(path[::-1], [(-a, b) for a, b in profile], 'stone_trim', True)
    # Капители и базы пучков у пяты арки.
    for sign in (-1, 1):
        for o, y, r in ((0.0, WALL + 0.04, 0.12), (-0.2, WALL + 0.3, 0.115), (-0.39, WALL + 0.56, 0.11)):
            shaft(s, (sign * (HALF + o), y, 0), r, SPRING, 'stone_trim', 14)
    # Ниша: бока, задняя стена, ступени свода.
    s.add([(-NICHE, BACK, 0), (NICHE, BACK, 0), (NICHE, BACK, TOP), (-NICHE, BACK, TOP)], [(0, 1, 2, 3)], 'ashlar', False)
    for sign in (-1, 1):
        q = [(sign * NICHE, WALL + 0.5, 0), (sign * NICHE, BACK, 0), (sign * NICHE, BACK, TOP), (sign * NICHE, WALL + 0.5, TOP)]
        s.add(q, [(0, 1, 2, 3) if sign > 0 else (3, 2, 1, 0)], 'ashlar', False)
    s.add([(-NICHE, WALL, 0), (NICHE, WALL, 0), (NICHE, BACK, 0), (-NICHE, BACK, 0)], [(0, 1, 2, 3)], 'flagstones', False)
    # Ступени: шестигранные, с выступом плиты.
    for i, (half, front) in enumerate(((2.62, 0.85), (2.28, 1.12), (1.98, 1.38))):
        for lip, z0, z1, mat in ((0.0, i * 0.16, i * 0.16 + 0.115, 'stone_trim'), (0.035, i * 0.16 + 0.115, i * 0.16 + 0.16, 'flagstones')):
            h, f, cut = half + lip, front - lip, 0.55
            s.prism([(-h, BACK), (-h, f + cut), (-h + cut, f), (h - cut, f), (h, f + cut), (h, BACK)], z0, z1, mat)
    # Свечи гроздьями по бокам: перед стеклом — пусто, там стоит герой.
    rng = random.Random(5)
    wicks = {'L': [], 'R': []}
    spots = []
    for side, sign in (('L', -1), ('R', 1)):
        for z, y, x0, x1, n in ((0.16, 0.98, 1.45, 2.1, 4), (0.32, 1.24, 1.6, 2.1, 3), (0.0, 1.3, 2.8, 3.4, 4)):
            for k in range(n):
                for _ in range(60):
                    x = sign * (x0 + (x1 - x0) * rng.random())
                    d = y + rng.uniform(-0.07, 0.07) + (0.12 * rng.random() if z == 0 else 0)
                    r = rng.choice((0.028, 0.034, 0.042, 0.05))
                    if all(math.dist((x, d, z), q[:3]) > r + q[3] + 0.015 for q in spots):
                        break
                spots.append((x, d, z, r))
                h = rng.uniform(0.09, 0.22) + (0.24 * rng.random() if r < 0.045 else 0.05) * (abs(x) - 1.0)
                melt = [(r * 1.9, 0), (r * 1.7, 0.012), (r * 1.15, 0.03), (r, 0.06), (r, h - 0.02), (r * 1.06, h - 0.006), (r * 0.9, h), (r * 0.45, h - 0.014), (0.001, h - 0.014)]
                s.lathe(melt, (x, d, z), 'wax', 9, rng.random())
                for _ in range(2):                              # потёки
                    a = rng.uniform(math.pi, 2 * math.pi)
                    long = h * rng.uniform(0.3, 0.75)
                    px, py = x + r * math.cos(a), d + r * math.sin(a)
                    s.tube([(px, py, z + h - 0.008), (px, py, z + h - long * 0.5), (px, py, z + h - long)], [0.006, 0.007, 0.0095], 'wax', 5)
                wicks[side].append([round(x, 3), round(z + h - 0.004, 3), round(-d, 3)])
    return s, wicks


def save(stone, name):
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o)
    ob = stone.build(name)
    print('PART', name, len(ob.data.polygons), [round(v, 2) for v in ob.dimensions], stone.names)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, name + '.glb'), export_format='GLB')


altar, near = chapel_altar()
save(altar, 'chapel_altar')
with open(os.path.join(out, 'candles.json'), 'w', encoding='utf-8', newline='\n') as f:
    json.dump({'left': near['L'], 'right': near['R']}, f)
