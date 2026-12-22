"""Точки ног, поставленные глазами, — там, где юбка, молот или тело закрывают ногу от обеих камер (video2rig).

  cd <video2rig>; .venv/Scripts/python.exe <репозиторий>/tools/characters/video2rig/leg_keys.py \\
      work/silent_smith h3_leap_c_s1 <файл ключей.json> [reader-legs.npz]

Файл: {"Right.Foot.side": [[[кадр, x, y], …], …], …} — кадры ролика (24 к/с), пиксели одного вида (640x720, как в кадре ролика),
части UpLeg (бедро у таза), Leg (колено), Foot (щиколотка), ToeBase (подушечка), вид front или side. Каждый внутренний список — отрезок: между
ключами ровно ([кадр] без x, y — прочитанное место), за его краями остаётся чтение. Стоящая стопа — два одинаковых ключа на краях опоры: не скользит.
Прочие точки той же стопы (носок, края) на отрезке выключаются: их читатель ставил туда же, куда и саму стопу.
Пишет work/<клип>/reader-keys.npz.
"""
import json
import sys

import numpy as np

sys.path.insert(0, '.')
from video2rig.common import Project

pr = Project(sys.argv[1])
clip = sys.argv[2]
work = pr.work(clip)
r = dict(np.load(work / (sys.argv[4] if len(sys.argv) > 4 else 'reader.npz')))
labels, views = [str(x) for x in r['labels']], [str(x) for x in r['views']]
from video2rig.reader.fit import creature_for  # noqa: E402
kps = [tuple(k) for k in json.loads(str(r['keypoints']))]
cr, _ = creature_for(pr, pr.clip_cfg(clip), kps)
scale = [v['cam'].h / 720.0 for v in cr.views(clip)]
done = 0
for name, runs in json.loads(open(sys.argv[3], encoding='utf-8').read()).items():
    if name.startswith('_'):
        continue
    side, part, view = name.split('.')
    v = next(i for i, n in enumerate(views) if view in n)
    i = labels.index(f'mixamorig_{side}{part}')
    extra = [k for k, n in enumerate(labels) if n.startswith(f'mixamorig_{side}ToeBase.')] if part == 'ToeBase' else []
    for run in runs:
        # ключ из одного числа — сам кадр: там берётся прочитанная точка (плавный вход в отрезок и выход)
        key = np.array([k if len(k) > 1 else [k[0], *(r['uv'][int(k[0]), v, i] / scale[v])] for k in run], dtype=float)
        t = np.arange(int(key[0, 0]), min(int(key[-1, 0]), len(r['uv']) - 1) + 1)
        for a in (0, 1):
            r['uv'][t, v, i, a] = np.interp(t, key[:, 0], key[:, 1 + a]) * scale[v]
        r['conf'][t, v, i] = 1.0
        for k in extra:
            r['conf'][t, v, k] = 0.0
        done += len(t)
np.savez(work / 'reader-keys.npz', **r)
print(f'KEYS {clip}: поставлено точек {done}')
