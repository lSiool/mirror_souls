r"""Лицо травницы: чистая кожа вместо грязи из модели и отдельный слой земли (docs/characters/npcs/herbalist.md).

  <python ComfyUI> -I -X utf8 tools/characters/herbalist/face.py <папка снимков> <папка картинок herbalist> <куда>

Снимки делает build_herbalist.py (`-- shots`): full.png — голова с волосами, skin.png — одна кожа, обе спереди, ровным цветом, одно и то же окно.
Чистое и испачканное лицо рисует FLUX по full.png (comfy_tools/herbalist/face_clean.py, face_dirt.py). Отсюда: face.png — кожа в развёртке
«спереди», dirt.png — земля с прозрачностью, в той же развёртке.
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

shots, drawn, out = sys.argv[1:4]
CLEAN, DIRT = 'face_clean_12.png', 'face_dirt_21.png'


def load(path):
    return np.asarray(Image.open(path).convert('RGB').resize((1024, 1024))).astype(np.float32) / 255


full, skin = load(os.path.join(shots, 'full.png')), load(os.path.join(shots, 'skin.png'))
clean, dirt = load(os.path.join(drawn, CLEAN)), load(os.path.join(drawn, DIRT))
back = np.abs(skin - skin[2, 2]).sum(2) < 0.02                                 # фон снимка
open_skin = (np.abs(full - skin).sum(2) < 0.03) & ~back                        # кожа, не закрытая волосами и воротом
open_skin = ndimage.binary_opening(open_skin, iterations=2)
mask = ndimage.gaussian_filter(ndimage.binary_erosion(open_skin, iterations=9).astype(np.float32), 5)[..., None]
face = skin * (1 - mask) + clean * mask
# за край кожи — ближайший цвет кожи, чтобы на шве не было серого фона
near = ndimage.distance_transform_edt(ndimage.binary_dilation(back, iterations=2), return_distances=False, return_indices=True)
face = face[near[0], near[1]]
Image.fromarray((face * 255).round().astype(np.uint8)).save(os.path.join(out, 'face.png'))

lum = np.array([0.3, 0.59, 0.11])
dark = ndimage.gaussian_filter((clean - dirt) @ lum, 0.8)
alpha = np.clip((dark - 0.07) / 0.28, 0, 1) * mask[..., 0]
rgba = np.zeros((1024, 1024, 4), np.float32)
rgba[..., :3] = (0.2, 0.135, 0.085)
rgba[..., 3] = alpha * 0.82
Image.fromarray((rgba * 255).round().astype(np.uint8)).save(os.path.join(out, 'dirt.png'))
print(f'FACE кожа {open_skin.mean():.2f} кадра, земля {(alpha > 0.1).mean() * 100:.1f} %')
