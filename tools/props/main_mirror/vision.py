r"""Видение в Главном Зеркале: замок в мареве — с картинки автора (art/concepts/models/main_mirror_general.jpg) → mirror_vision.jpg.

  <python ComfyUI> -I -X utf8 tools/props/main_mirror/vision.py <картинка> assets/props/main_mirror/mirror_vision.jpg

Овал стекла с картинки растянут на весь прямоугольник проёма; за его краем — продолжение крайних точек: шейдер чуть сдвигает картину."""
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as nd

SIZE = (512, 1152)
OVAL = (565 / 1145, 693 / 1374, 158 / 1145, 378 / 1374)      # середина и полуоси стекла, доли картинки

img = Image.open(sys.argv[1]).convert('RGB')
w, h = img.size
a = np.asarray(img).astype(np.float32) / 255
v, u = np.mgrid[0:SIZE[1], 0:SIZE[0]].astype(np.float32)
u, v = (u + 0.5) / SIZE[0] * 2 - 1, (v + 0.5) / SIZE[1] * 2 - 1
r = np.hypot(u, v)
k = np.where(r > 0.97, 0.97 / np.maximum(r, 1e-6), 1.0)      # за краем — крайняя точка
x, y = (OVAL[0] + u * k * OVAL[2]) * w, (OVAL[1] + v * k * OVAL[3]) * h
out = np.stack([nd.map_coordinates(a[..., c], [y, x], order=3, mode='nearest') for c in range(3)], -1)
soft = np.stack([nd.gaussian_filter(out[..., c], 14) for c in range(3)], -1)
far = np.clip((r - 0.93) / 0.07, 0, 1)[..., None]
out = out * (1 - far) + soft * far
# подвес рамы, который на картинке заходит на стекло сверху и снизу, — закрыть маревом
for cv, hv in ((-1.0, 0.11), (1.0, 0.1)):
    m = np.exp(-((u / 0.2) ** 2 + ((v - cv) / hv) ** 2) * 1.2)[..., None]
    m = np.clip(m * 1.6, 0, 1)
    side = np.stack([nd.gaussian_filter(np.roll(out[..., c], 130, 1) * 0.5 + np.roll(out[..., c], -130, 1) * 0.5, 9) for c in range(3)], -1)
    out = out * (1 - m) + side * m
Image.fromarray((np.clip(out, 0, 1) * 255).round().astype(np.uint8)).save(sys.argv[2], quality=93)
