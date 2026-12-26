"""Раскалённая заготовка в ролике ковки: два её конца по цвету, в обоих видах (чтение клещи теряет, а она яркая).

  <python ComfyUI> -I heat.py <ролик.mp4> <выход.npy>

Строка на кадр: спереди x y x y точек, сбоку x y x y точек (пиксели половины кадра 640x720). Дальше — hold_tools.py … heat=<выход.npy>.
"""
import os
import subprocess
import sys

import numpy as np
from scipy import ndimage as nd

ffmpeg = os.environ.get('V2R_FFMPEG') or 'ffmpeg'
raw = subprocess.run([ffmpeg, '-v', 'error', '-i', sys.argv[1], '-f', 'rawvideo', '-pix_fmt', 'rgb24', '-'], capture_output=True).stdout
clip = np.frombuffer(raw, 'u1').reshape(-1, 720, 1280, 3).astype(int)
out = []
for frame in clip:
    row = []
    for k in (0, 1):
        p = frame[:, k * 640:(k + 1) * 640]
        m = (p[..., 0] > 200) & (p[..., 0] - p[..., 2] > 45) & (p[..., 1] > 110)
        m[:40] = 0
        lab, n = nd.label(nd.binary_closing(m, iterations=2))
        if n == 0:
            row += [np.nan] * 5
            continue
        big = lab == 1 + int(np.argmax(nd.sum(m, lab, range(1, n + 1))))
        y, x = np.nonzero(big & m)
        c = np.array([x.mean(), y.mean()])
        q = np.stack([x, y], 1) - c
        way = np.linalg.eigh(np.cov(q.T))[1][:, 1]
        t = q @ way
        ends = sorted((c + way * np.percentile(t, 1), c + way * np.percentile(t, 99)), key=lambda e: e[0])
        row += [*ends[0], *ends[1], len(x)]
    out.append(row)
np.save(sys.argv[2], np.array(out))
