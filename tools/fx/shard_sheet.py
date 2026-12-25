"""Картинка с осколками на чёрном → лист отдельных осколков для стены арены (effects/arena_wall/shards.webp).

    <python ComfyUI> -I -X utf8 tools/fx/shard_sheet.py <картинка.png>:<порог>:<сколько> [<ещё.png>:<порог>:<сколько> …] [--preview лист.png]

Осколок — связное светлое пятно. С каждой картинки берётся <сколько> —  самые острые целые (не у края); каждый ставится прямо в свою
клетку. Красный канал — рисунок стекла, зелёный — форма (прозрачность).
"""
import argparse
import os

import numpy as np
from PIL import Image
from scipy import ndimage

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "effects", "arena_wall", "shards.webp")
CELL = (128, 384)
GRID = (8, 3)

p = argparse.ArgumentParser()
p.add_argument("pictures", nargs="+")
p.add_argument("--preview")
a = p.parse_args()


def blunt(shape) -> float:
    """Тупые концы: ширина у верха и низа к самой широкой строке."""
    rows = shape.sum(1)
    k = max(2, len(rows) // 12)
    return (rows[:k].mean() + rows[-k:].mean()) / rows.max()


groups = []
for item in a.pictures:
    path, level, take = item.rsplit(":", 2)
    found = []
    v = np.asarray(Image.open(path).convert("L"), np.float32) / 255.0
    mask = ndimage.binary_opening(ndimage.gaussian_filter(v, 1.0) > float(level), iterations=2)
    labels, count = ndimage.label(mask)
    for i, box in enumerate(ndimage.find_objects(labels), 1):
        ys, xs = box
        h, w = ys.stop - ys.start, xs.stop - xs.start
        if h < 90 or w < 20 or ys.start < 3 or xs.start < 3 or ys.stop > v.shape[0] - 3 or xs.stop > v.shape[1] - 3:
            continue
        shape = ndimage.binary_fill_holes(labels[box] == i)
        area = shape.sum()
        # Слипшиеся осколки — рыхлая рамка или слишком широкие.
        if h / w < 1.7 or area / (h * w) < 0.36:
            continue
        # Выпуклость: у слипшейся пары строки рвутся.
        breaks = np.mean([ndimage.label(row)[1] > 1 for row in shape])
        if breaks > 0.12:
            continue
        found.append((area, v[box], shape))
    found.sort(key=lambda f: blunt(f[2]))
    print(os.path.basename(path), "годных", len(found))
    groups.append(found[:int(take)])
n = GRID[0] * GRID[1]
found = [g[i] for i in range(max(map(len, groups))) for g in groups if i < len(g)][:n]
sheet = np.zeros((GRID[1] * CELL[1], GRID[0] * CELL[0], 3), np.uint8)
for i in range(n):
    _, v, shape = found[i % len(found)]
    k = min((CELL[0] - 8) / v.shape[1], (CELL[1] - 8) / v.shape[0])
    size = (max(1, round(v.shape[1] * k)), max(1, round(v.shape[0] * k)))
    inside = v[shape]
    lo, hi = np.percentile(inside, [2, 99])
    tone = np.clip((v - lo) / (hi - lo + 1e-3), 0, 1) * 0.85 + 0.15
    glass = Image.fromarray((np.where(shape, tone, 0.15) * 255).astype(np.uint8)).resize(size, Image.LANCZOS)
    form = Image.fromarray((shape * 255).astype(np.uint8)).resize(size, Image.LANCZOS)
    if i >= len(found):
        glass, form = glass.transpose(Image.FLIP_LEFT_RIGHT), form.transpose(Image.FLIP_LEFT_RIGHT)
    x = i % GRID[0] * CELL[0] + (CELL[0] - size[0]) // 2
    y = i // GRID[0] * CELL[1] + (CELL[1] - size[1]) // 2
    sheet[y:y + size[1], x:x + size[0], 0] = np.asarray(glass)
    sheet[y:y + size[1], x:x + size[0], 1] = np.asarray(form)
Image.fromarray(sheet).save(OUT, quality=92, method=6)
if a.preview:
    Image.fromarray((sheet[..., 0] * (sheet[..., 1] / 255.0)).astype(np.uint8)).save(a.preview)
