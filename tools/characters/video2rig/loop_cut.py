"""Повторяющийся шаг из ролика: отрезок движения, конец которого плавно приходит в своё начало (video2rig).

  cd <video2rig>; .venv/Scripts/python.exe <репозиторий>/tools/characters/video2rig/loop_cut.py \\
      work/silent_smith h3_walk_b_s2 -raw-fix 79 121 [10]

Кадры — ролика (24 к/с), от первого до второго ровно один цикл (два шага). Последние N кадров переходят в кадры прошлого цикла:
последняя поза равна первой, и шаг повторяется без рывка. Нужно не меньше N кадров ходьбы до начала отрезка.
Пишет out/<клип><метка>-loop.npz (для import_motion.py), печатает расхождение краёв до сшивки.
"""
import sys

import numpy as np
from scipy.spatial.transform import Rotation, Slerp

sys.path.insert(0, '.')
from video2rig.common import Project

root, clip, tag, first, last = sys.argv[1:6]
blend = int(sys.argv[6]) if len(sys.argv) > 6 else 10
pr = Project(root)
d = dict(np.load(pr.out() / f'{clip}{tag}.npz'))
times = d['times'] - d['times'][0]
at = lambda frame: int(np.abs(times - int(frame) / 24).argmin())
a, b = at(first), at(last)
n = int(round(blend / 24 / (times[1] - times[0])))
if a < n:
    sys.exit(f'loop_cut: до кадра {first} меньше {blend} кадров')


def mix(p, q, w):
    """Повороты p -> q на долю w, (…, 4) w x y z."""
    r = Rotation.from_quat(np.stack([p, q]), scalar_first=True)
    return Slerp([0, 1], r)([w]).as_quat(scalar_first=True)[0]


Q, L, M = d['quaternions'], d['root_location'], d['prop_matrices']
turn = np.degrees(2 * np.arccos(np.abs((Q[a] * Q[b]).sum(-1)).clip(0, 1)))
worst = int(turn.argmax())
print(f'LOOP {clip}{tag}: {b - a} ключей, {times[b] - times[a]:.2f} с; края: кости до {turn[worst]:.0f} град ({d["bones"][worst]}), '
      f'таз {np.linalg.norm(L[a] - L[b]) * 100:.1f} см, предмет {np.linalg.norm(M[a, :, :3, 3] - M[b, :, :3, 3]) * 100:.1f} см')
q, loc, props = Q[a:b + 1].copy(), L[a:b + 1].copy(), M[a:b + 1].copy()
for k in range(n + 1):
    i, w = b - a - n + k, k / n
    w = w * w * (3 - 2 * w)
    j = a - n + k                        # тот же миг шага циклом раньше
    for bone in range(Q.shape[1]):
        q[i, bone] = mix(q[i, bone], Q[j, bone], w)
    loc[i] = loc[i] * (1 - w) + L[j] * w
    for p in range(M.shape[1]):
        r = [Rotation.from_matrix(m[:3, :3]).as_quat(scalar_first=True) for m in (props[i, p], M[j, p])]
        props[i, p, :3, 3] = props[i, p, :3, 3] * (1 - w) + M[j, p, :3, 3] * w
        props[i, p, :3, :3] = Rotation.from_quat(mix(*r, w), scalar_first=True).as_matrix()
d.update(quaternions=q, root_location=loc, prop_matrices=props, times=times[a:b + 1] - times[a])
np.savez_compressed(pr.out() / f'{clip}{tag}-loop.npz', **d)
