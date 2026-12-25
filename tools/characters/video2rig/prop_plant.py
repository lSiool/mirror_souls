"""Предмет, вбитый концом в землю: рукоять стоит в одной точке пола, навершие не крутится (video2rig).

  cd <video2rig>; .venv/Scripts/python.exe <репозиторий>/tools/characters/video2rig/prop_plant.py \
      work/silent_smith h3_cast_a_s1 -raw-fix Hammer .32,-.28,1.0 -.85,-.08,.45 1.33,1.46 -0.03 0.09

Запускать после prop_fix.py: тот держит навершие длинной стороной в вертикальной плоскости рукояти, а у стоящей отвесно
рукояти такой плоскости нет — навершие проворачивалось на четверть оборота прямо в ударе, а потом гуляло. Здесь поворот вокруг
рукояти убран весь: навершие смотрит, как в начале ролика. Секунды клипа: с первой по вторую конец рукояти
приходит в свою точку на полу и дальше не сдвигается (верх рукояти качается, как снято). Предпоследнее число — высота точки
конца рукояти над полом, м (меньше нуля — вошёл в землю); последнее — на сколько отвести предмет вперёд, если навершие
входит в шлем (отходит чуть раньше удара). Ладони дотягивает export_clip.py. Пишет out/<клип><метка>-plant.npz.
"""
import sys

import numpy as np
from scipy.spatial.transform import Rotation

sys.path.insert(0, '.')
from video2rig.common import Project

root, clip, tag, prop, at, way, when, height = sys.argv[1:9]
forward = float(sys.argv[9]) if len(sys.argv) > 9 else 0.0
P0, S0 = (np.array([float(x) for x in a.split(',')]) for a in (at, way))
S0 /= np.linalg.norm(S0)
t0, t1 = (float(x) for x in when.split(','))
pr = Project(root)
d = dict(np.load(pr.out() / f'{clip}{tag}.npz'))
k = [str(x) for x in d['props']].index(prop)
M = d['prop_matrices'].copy()
times = d['times'] - d['times'][0]
R, L = M[:, k, :3, :3].copy(), M[:, k, :3, 3]
base, axis = R @ P0 + L, R @ S0
side = np.cross(S0, [0.0, 0.0, 1.0])
side = R @ (side / np.linalg.norm(side))
spin = np.zeros(len(R))
for i in range(1, len(R)):
    carried = side[i - 1] - axis[i] * (side[i - 1] @ axis[i])
    spin[i] = spin[i - 1] + np.arctan2(np.cross(carried, side[i]) @ axis[i], carried @ side[i])
R = (Rotation.from_rotvec(-spin[:, None] * axis) * Rotation.from_matrix(R)).as_matrix()
after = times >= t1
spot = np.median(base[after], 0)
spot[2] = float(height)


def ease(a, b):
    x = np.clip((times - a) / (b - a), 0, 1)
    return (x * x * (3 - 2 * x))[:, None]


w = ease(t0, t1)
moved = base * (1 - w) + spot * w
moved[:, 1:2] -= forward * ease(t0 - 0.2, t0 + 0.04)
M[:, k, :3, :3] = R
M[:, k, :3, 3] = moved - R @ P0
d['prop_matrices'] = M
np.savez(pr.out() / f'{clip}{tag}-plant.npz', **d)
print(f'PLANT {clip}{tag}: убрано кручения до {np.degrees(np.abs(spin).max()):.0f} град; конец в точке {spot.round(2)}, '
      f'сдвинут до {np.linalg.norm(moved - base, axis=1).max() * 100:.0f} см')
