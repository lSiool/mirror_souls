"""Левая и правая нога в виде сбоку — для клипов с бегом и шагом (video2rig).

  cd <video2rig>; .venv/Scripts/python.exe <репозиторий>/tools/characters/video2rig/leg_fix.py work/silent_smith h3_ram_s1
  .venv/Scripts/python.exe -m video2rig.reader.fit work/silent_smith h3_ram_s1 --reading work/silent_smith/work/h3_ram_s1/reader-legs.npz …

Сбоку ноги одинаковые и тёмные: читатель подписывает переднюю всегда одной стороной, заднюю — другой, и после подгонки
одна нога стоит впереди, а другая волочится. Спереди стороны не спутать, а высота точки в обоих видах одна: в каждом
кадре выбираем подпись, при которой высоты сходятся, а след каждой ноги непрерывен (кратчайший путь по кадрам).
Пишет work/<клип>/reader-legs.npz, исходное чтение не трогает.
"""
import json
import sys

import numpy as np

sys.path.insert(0, '.')
from video2rig.common import Project

PARTS = ('Leg', 'Foot', 'ToeBase')          # бедро не меняем: сбоку оба почти в одной точке
JUMP = 0.35                                  # цена скачка следа против расхождения высот

pr = Project(sys.argv[1])
work = pr.work(sys.argv[2])
r = dict(np.load(work / 'reader.npz'))
labels = [str(x) for x in r['labels']]
views = [str(x) for x in r['views']]
front, side = (next(i for i, v in enumerate(views) if n in v) for n in ('front', 'side'))
pairs = []
for i, name in enumerate(labels):
    for part in PARTS:
        if name.startswith(f'mixamorig_Left{part}'):
            pairs.append((i, labels.index(name.replace('Left', 'Right'))))
uv, conf = r['uv'].astype(float), r['conf'].astype(float).clip(0, 1)
T = len(uv)
L, R = (np.array([p[k] for p in pairs]) for k in (0, 1))
w = np.minimum(np.minimum(conf[:, front][:, L], conf[:, front][:, R]), np.minimum(conf[:, side][:, L], conf[:, side][:, R])) + 0.05
w /= w.sum(1, keepdims=True)
yf = [uv[:, front][:, k, 1] for k in (L, R)]
s = [uv[:, side][:, k] for k in (L, R)]
# Постоянная разница высот между видами (камеры) — не ошибка подписи.
shift = np.median((s[0][..., 1] + s[1][..., 1] - yf[0] - yf[1]) / 2)
cap = lambda d: np.minimum(np.abs(d), 60)
cost = np.stack([(w * (cap(s[k][..., 1] - yf[0] - shift) + cap(s[1 - k][..., 1] - yf[1] - shift))).sum(1) for k in (0, 1)], 1)
best, back = cost[0], []
for t in range(1, T):
    move = np.array([[(w[t] * (np.linalg.norm(s[b][t] - s[a][t - 1], axis=-1) + np.linalg.norm(s[1 - b][t] - s[1 - a][t - 1], axis=-1))).sum()
                      for b in (0, 1)] for a in (0, 1)])
    total = best[:, None] + JUMP * move
    back.append(total.argmin(0))
    best = total.min(0) + cost[t]
path = [int(best.argmin())]
for b in reversed(back):
    path.append(int(b[path[-1]]))
path = np.array(path[::-1])
for key in ('uv', 'conf'):
    a = r[key][:, side].copy()
    for i, j in pairs:
        r[key][path == 1, side, i], r[key][path == 1, side, j] = a[path == 1, j], a[path == 1, i]
np.savez(work / 'reader-legs.npz', **r)
print(f'LEGS {sys.argv[2]}: переподписано {path.sum()} кадров из {T}; расхождение высот, px: '
      f'{cost[:, 0].mean():.1f} -> {cost[np.arange(T), path].mean():.1f}')
print('  ', ''.join('x' if p else '.' for p in path))
