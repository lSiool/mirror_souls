"""Левая и правая нога в виде сбоку — для клипов с бегом и шагом (video2rig).

  cd <video2rig>; .venv/Scripts/python.exe <репозиторий>/tools/characters/video2rig/leg_fix.py work/silent_smith h3_ram_s1
  .venv/Scripts/python.exe -m video2rig.reader.fit work/silent_smith h3_ram_s1 --reading work/silent_smith/work/h3_ram_s1/reader-legs.npz …

Сбоку ноги одинаковые и тёмные: читатель подписывает переднюю всегда одной стороной, заднюю — другой, и после подгонки
одна нога стоит впереди, а другая волочится. Спереди стороны не спутать, а высота точки в обоих видах одна: в каждом
кадре выбираем подпись, при которой высоты сходятся, а след каждой ноги непрерывен (кратчайший путь по кадрам).
Колено и стопа решаются отдельно, но голень не длиннее настоящей: читатель путает их и порознь. Дальняя нога, спрятанная
за ближней, часто получает метку на ближней — из двух меток в одной точке остаётся та, что продолжает свой след.
Пишет work/<клип>/reader-legs.npz, исходное чтение не трогает.
"""
import json
import sys

import numpy as np

sys.path.insert(0, '.')
from video2rig.common import Project

ARMS = 'arms' in sys.argv[3:]                # третьим словом arms — то же для рук зверя на четвереньках (после ног, если их правили)
KNEE, FOOT = (('ForeArm',), ('Hand',)) if ARMS else (('Leg',), ('Foot', 'ToeBase'))   # бедро не меняем: сбоку оба почти в одной точке
JUMP = 0.35                                  # цена скачка следа против расхождения высот
SHIN = 1.15                                  # голень на снимке не длиннее стартовой больше чем во столько раз
SHORT = 0.7                                  # а сбоку и не короче: бегущий сгибает ноги в плоскости кадра
SAME = 14.0                                  # px: две метки ближе — это одна и та же нога

pr = Project(sys.argv[1])
work = pr.work(sys.argv[2])
done = work / 'reader-legs.npz'
r = dict(np.load(done if ARMS and done.exists() else work / 'reader.npz'))
labels = [str(x) for x in r['labels']]
views = [str(x) for x in r['views']]
front, side = (next(i for i, v in enumerate(views) if n in v) for n in ('front', 'side'))


def pairs_of(parts):
    out = [(i, labels.index(n.replace('Left', 'Right'))) for i, n in enumerate(labels)
           if any(n.startswith(f'mixamorig_Left{p}') for p in parts)]
    return [np.array([p[k] for p in out]) for k in (0, 1)]


uv, conf = r['uv'].astype(float), r['conf'].astype(float).clip(0, 1)
T = len(uv)
groups = [pairs_of(KNEE), pairs_of(FOOT)]
both = np.concatenate([np.concatenate(g) for g in groups])
# Постоянная разница высот между видами (камеры) — не ошибка подписи.
shift = np.median(uv[:, side][:, both, 1] - uv[:, front][:, both, 1])


def cap(d):
    return np.minimum(np.abs(d), 60)


def side_at(g, k, swap):
    """Точки ноги k (0 левая, 1 правая) сбоку при подписи swap."""
    return uv[:, side][:, groups[g][k ^ swap]]


def weight(g):
    L, R = groups[g]
    return np.minimum(conf[:, side][:, L], conf[:, side][:, R]).mean(1) + 0.05


# Цена кадра: высоты против вида спереди (вес — уверенность вида спереди) + слишком длинная голень.
height = np.zeros((2, 2, T))
for g in (0, 1):
    for swap in (0, 1):
        for k in (0, 1):
            wf = conf[:, front][:, groups[g][k]]
            height[g, swap] += (wf * cap(side_at(g, k, swap)[..., 1] - uv[:, front][:, groups[g][k], 1] - shift)).mean(1)
shin0 = max(np.linalg.norm(uv[:12, v][:, groups[0][k][0]] - uv[:12, v][:, groups[1][k][0]], axis=-1).mean()
            for v in (front, side) for k in (0, 1))
states = [(a, b) for a in (0, 1) for b in (0, 1)]        # (колено, стопа)
cost = np.zeros((T, 4))
for n, (a, b) in enumerate(states):
    cost[:, n] = height[0, a] + height[1, b]
    for k in (0, 1):
        long = np.linalg.norm(side_at(0, k, a)[:, 0] - side_at(1, k, b)[:, 0], axis=-1) - SHIN * shin0
        cost[:, n] += cap(np.maximum(long, 0)) * np.minimum(weight(0), weight(1))
step = np.zeros((T, 2, 2, 2))                             # [кадр, часть, подпись до, подпись после]
for g in (0, 1):
    for a in (0, 1):
        for b in (0, 1):
            for k in (0, 1):
                d = np.linalg.norm(side_at(g, k, b)[1:] - side_at(g, k, a)[:-1], axis=-1).mean(1)
                step[1:, g, a, b] += np.minimum(weight(g)[1:], weight(g)[:-1]) * d
best, back = cost[0], []
for t in range(1, T):
    move = np.array([[step[t, 0, p[0], q[0]] + step[t, 1, p[1], q[1]] for q in states] for p in states])
    total = best[:, None] + JUMP * move
    back.append(total.argmin(0))
    best = total.min(0) + cost[t]
path = [int(best.argmin())]
for b in reversed(back):
    path.append(int(b[path[-1]]))
path = np.array([states[p] for p in path[::-1]])
for key in ('uv', 'conf'):
    old = r[key][:, side].copy()
    for g in (0, 1):
        on = path[:, g] == 1
        for i, j in zip(*groups[g]):
            r[key][on, side, i], r[key][on, side, j] = old[on, j], old[on, i]
# Две метки в одной точке: лишней (дальше от своего следа с обеих сторон) не верим.
dropped = 0
for i, j in (p for g in groups for p in zip(*g)):
    p = r['uv'][:, side].astype(float)
    same = np.linalg.norm(p[:, i] - p[:, j], axis=-1) < SAME
    for t in np.nonzero(same)[0]:
        far = []
        for q in (i, j):
            good = np.nonzero(~same & (r['conf'][:, side, q] > .3))[0]
            near = good[np.argsort(np.abs(good - t))[:1]]
            far.append(np.linalg.norm(p[t, q] - p[near[0], q]) / max(abs(int(near[0]) - t), 1) if len(near) else 0)
        r['conf'][t, side, (i, j)[int(np.argmax(far))]] = 0
        dropped += 1
# Колено, прочитанное у собственной стопы, — не колено: пусть его поставит подгонка по бедру и стопе.
short = 0
for k in (0, 1):
    knee, foot = groups[0][k][0], groups[1][k][0]
    d = np.linalg.norm(r['uv'][:, side, knee].astype(float) - r['uv'][:, side, foot], axis=-1)
    bad = (d < SHORT * shin0) & (r['conf'][:, side, foot] > .3)
    r['conf'][bad, side, knee] = 0
    short += int(bad.sum())
# Стопы ни разу не перепутаны (шаг, стойка) — читатель справился сам, а правка коленей только портила бы их.
if not path[:, 1].any():
    if not ARMS:
        done.unlink(missing_ok=True)
    sys.exit(print(f'LEGS {sys.argv[2]}: левая и правая не перепутаны, чтение остаётся прежним'))
np.savez(done, **r)
print(f'LEGS {sys.argv[2]}: колено переподписано в {path[:, 0].sum()} кадрах, стопа в {path[:, 1].sum()} из {T}; '
      f'двойных меток выброшено {dropped}; колен у стопы {short}; голень {shin0:.0f} px')
for g in (0, 1):
    print('  ', ''.join('x' if p else '.' for p in path[:, g]))
