"""Сидит всё движение: таз, ноги и подол — как в стартовой позе, наклон спины сохраняется.

  python seat_hold.py <движение.npz> <проект>/rig/rig.json <выход.npz>

Сбоку одна нога сидящего закрыта другой, и её чтение недостоверно (вышло «стоит на колене»). Таз закрепляется, а кости,
растущие из него вверх, доворачиваются так, чтобы в пространстве остались на месте.
"""
import json
import sys

import numpy as np
from scipy.spatial.transform import Rotation as R

src, rig, out = sys.argv[1:4]
d = dict(np.load(src, allow_pickle=True))
rig = json.load(open(rig, encoding='utf-8'))
names = [str(n) for n in d['bones']]
rest = {b['name']: b for b in rig['bones']}
key = next(k for k in ('matrix', 'rest', 'matrix_local', 'rest_matrix') if k in rig['bones'][0])
quat = d['quaternions'].copy()                                  # w x y z
rot = lambda q: R.from_quat(np.roll(q, -1, axis=-1))
wxyz = lambda r: np.roll(r.as_quat(), 1, axis=-1)
start = {n: np.array(m) for n, m in rig['start_pose'].items()}
hips = str(d['root'])
M = lambda n: R.from_matrix(np.linalg.qr(np.array(rest[n][key])[:3, :3])[0] * np.sign(np.diag(np.linalg.qr(np.array(rest[n][key])[:3, :3])[1])))
i = names.index(hips)
old, new = rot(quat[:, i]), R.from_matrix(start[hips][:3, :3])
print('таз гулял на', np.round(np.degrees((new.inv() * old).magnitude()).max(), 1), 'град., сдвиг',
      np.round(np.abs(d['root_location'] - start[hips][:3, 3]).max(0), 3))
quat[:, i] = wxyz(new)
d['root_location'] = np.repeat(start[hips][None, :3, 3], len(quat), 0)
for n in names:
    if rest[n].get('parent') == hips and 'Leg' not in n:
        link = M(hips).inv() * M(n)
        k = names.index(n)
        quat[:, k] = wxyz(link.inv() * new.inv() * old * link * rot(quat[:, k]))
for n in names:
    if any(w in n for w in ('UpLeg', 'Leg', 'Foot', 'Toe', 'Skirt')):
        quat[:, names.index(n)] = wxyz(R.from_matrix(start[n][:3, :3]))
for f in range(1, len(quat)):                                   # знак кватерниона — как у соседнего кадра
    quat[f][(quat[f] * quat[f - 1]).sum(-1) < 0] *= -1
d['quaternions'] = quat
np.savez_compressed(out, **d)
