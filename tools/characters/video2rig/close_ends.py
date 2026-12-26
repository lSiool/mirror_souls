"""Движение начинается и кончается ровно в стартовой позе: несколько клипов подряд сходятся без рывка (занятия жителя).

  python close_ends.py <движение.npz> <проект>/rig/rig.json <выход.npz> [кадров]

Первые кадры плавно отходят от стартовой позы, в конец дописан возврат к ней: чем дальше ушла рука, тем он длиннее.
кадров — взять только начало движения: хвост ролика бывает лишним.
"""
import json
import sys

import numpy as np
from scipy.spatial.transform import Rotation as R

IN, SPEED = 8, 3.6                              # кадров на вход; градусов за кадр на возврате
src, rig, out = sys.argv[1:4]
d = dict(np.load(src, allow_pickle=True))
if len(sys.argv) > 4:
    full = len(d['quaternions'])
    d = {k: v[:int(sys.argv[4])] if v.ndim and len(v) == full and k not in ('bones', 'props') else v for k, v in d.items()}
start = {n: np.array(m) for n, m in json.load(open(rig, encoding='utf-8'))['start_pose'].items()}
names = [str(n) for n in d['bones']]
q, root = d['quaternions'].copy(), d['root_location'].copy()
base = np.stack([np.roll(R.from_matrix(start[n][:3, :3]).as_quat(), 1) if n in start else q[0, i] for i, n in enumerate(names)])
home = start[str(d['root'])][:3, 3]


def mix(a, b, w):
    b = np.where((a * b).sum(-1, keepdims=True) < 0, -b, b)
    ang = np.arccos(np.clip((a * b).sum(-1, keepdims=True), -1, 1))
    s = np.sin(ang)
    m = np.where(s < 1e-4, a + (b - a) * w, (np.sin((1 - w) * ang) * a + np.sin(w * ang) * b) / np.maximum(s, 1e-6))
    return m / np.linalg.norm(m, axis=-1, keepdims=True)


ease = lambda t: t * t * (3 - 2 * t)
last, end = q[-1].copy(), root[-1].copy()
far = np.degrees(2 * np.arccos(np.clip(np.abs((last * base).sum(-1)), 0, 1))).max()
n = int(np.clip(round(far / SPEED), 10, 30))
for f in range(IN):
    w = ease(f / IN)
    q[f], root[f] = mix(base, q[f], w), home + (root[f] - home) * w
q = np.concatenate([q, [mix(last, base, ease(k / n)) for k in range(1, n + 1)]])
root = np.concatenate([root, [end + (home - end) * ease(k / n) for k in range(1, n + 1)]])
for f in range(1, len(q)):
    q[f][(q[f] * q[f - 1]).sum(-1) < 0] *= -1
d['quaternions'], d['root_location'] = q, root
dt = d['times'][1] - d['times'][0]
d['times'] = d['times'][0] + np.arange(len(q)) * dt
if len(d['prop_matrices']) != len(q):
    d['prop_matrices'] = np.concatenate([d['prop_matrices'], np.repeat(d['prop_matrices'][-1:], n, 0)])
np.savez_compressed(out, **d)
print('возврат', n, 'кадров, всего', len(q))
