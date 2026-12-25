"""Спрятанная рука: между кадрами a и b кости ведутся плавно от позы a к позе b вместо прочитанного.

  python arm_hold.py <движение.npz> <выход.npz> <Кость,Кость…> <a> <b>

Рука за спиной или за телом видна только в одном виде, и чтение её теряет: она отъезжает в сторону, хотя в ролике стоит.
Кадры a и b — последний верный до ошибки и первый верный после. Имена костей — по окончанию (RightArm = mixamorig_RightArm).
"""
import sys

import numpy as np

src, out, names, a, b = sys.argv[1:6]
a, b = int(a), int(b)
d = dict(np.load(src, allow_pickle=True))
q = d['quaternions'].copy()
bones = [str(n) for n in d['bones']]
for name in names.split(','):
    i = next(k for k, n in enumerate(bones) if n == name or n.endswith('_' + name) or n.endswith(':' + name))
    p, r = q[a, i], q[b, i]
    if p @ r < 0:
        r = -r
    w = np.arccos(np.clip(p @ r, -1, 1))
    for f in range(a + 1, b):
        t = (f - a) / (b - a)
        t = t * t * (3 - 2 * t)
        m = p + (r - p) * t if w < 1e-4 else (np.sin((1 - t) * w) * p + np.sin(t * w) * r) / np.sin(w)
        q[f, i] = m / np.linalg.norm(m)
d['quaternions'] = q
np.savez_compressed(out, **d)
print('рука', names, 'кадры', a, '—', b)
