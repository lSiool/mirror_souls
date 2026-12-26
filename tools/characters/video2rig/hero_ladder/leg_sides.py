"""Со спины чтение путает левую и правую ногу. На лестнице ноги не перекрещиваются: левая всегда левее (для видов сзади).

  cd <video2rig>; .venv/Scripts/python.exe <репозиторий>/…/leg_sides.py <проект> <клип>  →  work/<клип>/reader-legs.npz (для reader.fit --reading)

Метки меняются местами в обоих видах сразу: сбоку читатель подписывает ту же ногу так же (высоты совпадают)."""
import sys

import numpy as np

sys.path.insert(0, '.')
from video2rig.common import Project

work = Project(sys.argv[1]).work(sys.argv[2])
r = dict(np.load(work / 'reader.npz'))
labels = [str(x) for x in r['labels']]
front = next(i for i, v in enumerate(r['views']) if 'front' in str(v))
at = labels.index
x = lambda n: r['uv'][:, front, at(n), 0].astype(float)
swap = x('foot_l') > x('foot_r')
twins = [(i, at(n.replace('_l', '_r', 1))) for i, n in enumerate(labels)
         if n.startswith(('calf_l', 'foot_l', 'ball_l')) and n.replace('_l', '_r', 1) in labels]
lone = [i for i, n in enumerate(labels) if n.startswith(('calf_', 'foot_', 'ball_', 'thigh_')) and '.tip' in n and not any(i in t for t in twins)]
for key in ('uv', 'conf'):
    old = r[key].copy()
    for i, j in twins:
        r[key][swap, :, i], r[key][swap, :, j] = old[swap][:, :, j], old[swap][:, :, i]
r['conf'][:, :, lone] *= (~swap)[:, None, None]         # метка без пары: в перепутанных кадрах ей не верим
np.savez(work / 'reader-legs.npz', **r)
print('LEGS перепутано кадров', int(swap.sum()), 'из', len(swap), ''.join('x' if s else '.' for s in swap))
