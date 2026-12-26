r"""Насколько лестница съехала вниз в кадре: камера ролика идёт за героем. <python ComfyUI> -I ladder_shift.py <ролик.mp4> <shift.npy>
Просвет известен (0,4 м), поэтому сдвиг — это фаза узора перекладин на стойках вида сзади. Нужен ffmpeg в PATH или V2R_FFMPEG."""
import os
import subprocess
import sys

import numpy as np

W, H, METRES = 1280, 720, 3.7
raw = subprocess.run([os.environ.get('V2R_FFMPEG', 'ffmpeg'), '-v', 'error', '-i', sys.argv[1], '-f', 'rawvideo', '-pix_fmt', 'gray', '-'],
                     capture_output=True, check=True).stdout
a = np.frombuffer(raw, np.uint8).reshape(-1, H, W).astype(float)
step = 0.4 * H / METRES
wave = np.exp(-2j * np.pi * np.arange(H) / step)
rows = []
for x0, x1 in ((228, 250), (342, 364)):
    p = a[:, :, x0:x1].mean(2)
    k = int(step) | 1
    p = p - np.stack([np.convolve(np.pad(r, k // 2, 'edge'), np.ones(k) / k, 'valid')[:H] for r in p])
    rows.append(p @ wave)
c = np.array(rows).sum(0)
d = -np.unwrap(np.angle(c)) / (2 * np.pi) * 0.4
d -= d[0]
np.save(sys.argv[2], d)
print('кадров', len(d), 'сдвиг, м', np.round(d[::12], 2))
