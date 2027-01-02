"""Точки ног, поставленные в метрах, — когда ноги закрыты подолом почти весь ролик и обеим камерам сразу (video2rig).

  cd <video2rig>; .venv/Scripts/python.exe <репозиторий>/tools/characters/video2rig/leg_space.py \\
      work/herb_free h3to_free_s1 <файл.json>

Похоже на leg_keys.py, но ключ один на оба вида: {"Left": {"Foot": [[кадр, x, y, z], …], "ToeBase": […], "Leg": […]}, …} — место сустава
в метрах (лицом к −Y, её левая сторона +X, пол z = 0), кадры ролика с нуля; между ключами — плавно, без перелёта. «Leg» — колено: можно только там,
где его видно или ясно, где оно. "off": [[a, b], …] — кадры, где чтение остальных точек этой ноги выключено.
"_body": [a, b, "Spine"] — с какого по какой кадр не верить и тазу. Чтение подола выключается всегда.
Пишет work/<клип>/reader-legs.npz.
"""
import json
import sys

import numpy as np
from scipy.interpolate import PchipInterpolator

sys.path.insert(0, '.')
from video2rig.common import Project
from video2rig.reader.fit import creature_for

pr, clip = Project(sys.argv[1]), sys.argv[2]
work = pr.work(clip)
r = dict(np.load(work / 'reader.npz'))
labels = [str(x) for x in r['labels']]
cr, _ = creature_for(pr, pr.clip_cfg(clip), [tuple(k) for k in json.loads(str(r['keypoints']))])
views = cr.views(clip)
A = np.array(cr.data['armature_world'], float)
keys = json.load(open(sys.argv[3], encoding='utf-8'))
n = len(r['uv'])
r['conf'][:, :, [i for i, x in enumerate(labels) if x.startswith('Skirt')]] = 0.0
for side in ('Left', 'Right'):
    leg = keys[side]
    mine = [i for i, x in enumerate(labels) if any(x.startswith(f'mixamorig_{side}{p}') for p in ('UpLeg', 'Leg', 'Foot', 'ToeBase'))]
    for a, b in leg.get('off', [[0, n]]):
        r['conf'][a:b + 1, :, mine] = 0.0
    for part in ('Leg', 'Foot', 'ToeBase'):
        if part not in leg:
            continue
        k = np.array(leg[part], float)
        t = np.arange(int(k[0, 0]), min(int(k[-1, 0]), n - 1) + 1)
        world = np.stack([PchipInterpolator(k[:, 0], k[:, c])(t) for c in (1, 2, 3)], 1)
        local = (world - A[:3, 3]) @ np.linalg.inv(A[:3, :3]).T
        i = labels.index(f'mixamorig_{side}{part}')
        for v, view in enumerate(views):
            r['uv'][t, v, i] = np.asarray(view['project'](local)).reshape(len(t), 2)
            r['conf'][t, v, i] = 0.5 if part == 'Leg' else 1.0
np.savez(work / 'reader-legs.npz', **r)
print('LEGS', clip, 'first frame', {x: [np.round(r['uv'][0, v, labels.index(x)], 1).tolist() for v in (0, 1)] for x in labels[1:5]})
