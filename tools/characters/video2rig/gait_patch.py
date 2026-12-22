"""Сбитый шаг в беге — ноги из чистого шага того же ролика (video2rig).

  cd <video2rig>; .venv/Scripts/python.exe <репозиторий>/tools/characters/video2rig/gait_patch.py \\
      work/silent_smith h3_ram_run_s2 -mix 36 99-109,119-123

Бег повторяется, а читатель на отдельном шаге может потерять дальнюю ногу. В указанных кадрах (24 к/с) бёдра, голени и
стопы берутся из кадра на столько-то раньше (целое число циклов), по краям — плавный переход; таз, корпус, руки и предмет
остаются свои. Подобрать сдвиг: печатает, насколько ноги на краях расходятся, — больше 10 градусов значит, что не в фазе.
Пишет out/<клип><метка>-gait.npz и work/<клип>/fit<метка>-gait.npz (для prop_fix.py).
"""
import shutil
import sys

import numpy as np

sys.path.insert(0, '.')
from video2rig.common import Project

EDGE = 4                                     # кадров на переход с каждой стороны

root, clip, tag, lag, spans = sys.argv[1:6]
lag = int(lag)
pr = Project(root)
data = dict(np.load(pr.out() / f'{clip}{tag}.npz'))
names = [str(x) for x in data['bones']]
legs = [i for i, n in enumerate(names) if any(p in n for p in ('UpLeg', 'Leg', 'Foot', 'Toe'))]
q = data['quaternions'].copy()
src = data['quaternions']
T = len(q)
share = np.zeros(T)
for span in spans.split(','):
    a, b = (int(x) for x in span.split('-'))
    t = np.arange(T)
    w = np.clip(np.minimum((t - a + EDGE) / EDGE, (b + EDGE - t) / EDGE if b < T - 1 else 1), 0, 1)
    share = np.maximum(share, w * w * (3 - 2 * w))
    for edge in (a - EDGE, b + EDGE):
        if lag <= edge < T:
            dot = np.abs((src[edge][legs] * src[edge - lag][legs]).sum(-1)).clip(0, 1)
            print(f'  край {edge}: ноги расходятся на {np.degrees(2 * np.arccos(dot)).mean():.0f} град')
for t in np.nonzero(share)[0]:
    assert t >= lag, 'раньше этого кадра брать нечего'
    a, b = src[t][legs], src[t - lag][legs]
    b = np.where((a * b).sum(-1, keepdims=True) < 0, -b, b)
    m = a + (b - a) * share[t]
    q[t][legs] = m / np.linalg.norm(m, axis=-1, keepdims=True)
data['quaternions'] = q
np.savez(pr.out() / f'{clip}{tag}-gait.npz', **data)
shutil.copy(pr.work(clip) / f'fit{tag}.npz', pr.work(clip) / f'fit{tag}-gait.npz')
print(f'GAIT {clip}: ноги заменены в {int((share > 0).sum())} кадрах из {T}')
