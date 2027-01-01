"""Звериные глаза из готовых текстур набора: белок тёмный, радужка почти во всё яблоко, без чёрного края (он давал шов сбоку).

  "$MS_AI_ROOT/ComfyUI_windows_portable/python_embeded/python.exe" -I -X utf8 tools/characters/eyes/beast_eyes.py

art/eyes/eye_<исходный>.png → art/eyes/eye_beast_<имя>.png; потом build_eye_kit.py.
"""
import os

import numpy as np
from PIL import Image

EYES = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', 'art', 'eyes')
# имя: исходный глаз, радиус его радужки (доля полукадра), радиус новой, яркость и сдвиг цвета радужки
LOOKS = {'amber': ('wolf', 0.72, 0.84, (1.15, 1.05, 1.0)), 'yellow': ('wolf', 0.72, 0.84, (1.45, 1.75, 1.1)),
         'ember': ('evil', 0.62, 0.8, (1.0, 1.0, 1.0)), 'slit': ('dragon', 0.76, 0.86, (1.35, 1.3, 1.0))}
SCLERA = np.array([38, 24, 16.0])
N = 512
y, x = (np.mgrid[0:N, 0:N] + 0.5) / N * 2 - 1
r = np.hypot(x, y)
for name, (src, was, now, tint) in LOOKS.items():
    im = Image.open(os.path.join(EYES, f'eye_{src}.png')).convert('RGB')
    im = im.resize((round(N * now / was),) * 2, Image.LANCZOS)
    o = (im.width - N) // 2
    iris = np.asarray(im.crop((o, o, o + N, o + N)), float) * tint
    k = np.clip((now - r) / 0.05, 0, 1)[..., None]                       # кромка радужки мягкая и тёмная
    rim = 1 - 0.55 * np.clip((r - now + 0.16) / 0.16, 0, 1)[..., None]
    Image.fromarray(np.clip(iris * rim * k + SCLERA * (1 - k), 0, 255).astype('uint8')).save(os.path.join(EYES, f'eye_beast_{name}.png'))
    print('ГЛАЗ', name)
