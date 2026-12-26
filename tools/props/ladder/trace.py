r"""Лестница, шаг 1: картинка (ровно спереди, восемь перекладин) → рельеф и текстура с ровным шагом перекладин.

  <python ComfyUI> -I trace.py <картинка> <папка>

Пишет relief.npz (полутолщина в пикселях, <0 — просвет), color.png и normal.png. Масштаб: STEP пикселей = 0,4 м."""
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as nd

STEP = 164                      # пикселей на просвет
HALF = 192                      # полширины листа: перекладины, плющ
RAIL = 0.29 / 0.4 * STEP        # стойки от оси, как в tools/characters/video2rig/hero_ladder/build_start.py
LAP = 3                         # нахлёст соседних кусков, пикселей
SEAM = 44                       # на столько стык повтора переходит из одного куска в другой


def main():
    src, out = sys.argv[1:3]
    a = np.asarray(Image.open(src).convert('RGB')).astype(float)
    h, w, _ = a.shape
    side = np.concatenate([a[:, :40], a[:, -40:]], 1)
    bg = nd.gaussian_filter1d(np.median(side, 1), 40, axis=0)[:, None]
    mask = np.abs(a - bg).max(2) > 26
    mask = nd.binary_opening(mask) | (np.abs(a - bg).max(2) > 60)
    lab, n = nd.label(mask)
    mask = lab == 1 + np.argmax(nd.sum(mask, lab, range(1, n + 1)))
    # цвет — только с самой лестницы: фон, видный между листьев, в текстуру не берём
    solid = nd.binary_erosion(mask) & (np.abs(a - bg).max(2) > 40)
    solid &= nd.uniform_filter(solid.astype(float), 3) > .5
    hole, n = nd.label(~mask)
    size = nd.sum(~mask, hole, range(1, n + 1))
    mask |= np.isin(hole, 1 + np.flatnonzero(size < 60))

    # перекладины и стойки на картинке → ровная сетка
    def centre(y0, y1, x0, x1, axis):
        return np.average(np.arange(y0, y1) if axis else np.arange(x0, x1), weights=mask[y0:y1, x0:x1].sum(1 if axis else 0) + 1e-6)
    rows = mask[:, int(w * .42):int(w * .58)].mean(1) > .5
    e = np.flatnonzero(np.diff(np.r_[0, rows, 0].astype(int)))
    rungs = [(e[i] + e[i + 1]) / 2 for i in range(0, len(e), 2) if e[i + 1] - e[i] > 6]
    assert len(rungs) == 8, rungs
    left, right = [], []
    for p, q in zip(rungs, rungs[1:]):
        y = int((p + q) / 2)
        left.append(centre(y - 25, y + 25, 185, 232, False))
        right.append(centre(y - 25, y + 25, 412, 460, False))
    mids = [(p + q) / 2 for p, q in zip(rungs, rungs[1:])]
    H = 8 * STEP + 120          # 60 пикселей запаса сверху и снизу: концы стоек
    want = 60 + STEP / 2 + STEP * np.arange(8)
    v, u = np.mgrid[:H, :2 * HALF].astype(float)
    sy = np.interp(v[:, 0], np.r_[0, want, H], np.r_[rungs[0] - want[0], rungs, rungs[-1] + H - want[-1]])
    l, r = np.interp(sy, mids, left), np.interp(sy, mids, right)
    sx = (l + r)[:, None] / 2 + (u - HALF) * ((r - l) / (2 * RAIL))[:, None]
    sy = np.repeat(sy[:, None], 2 * HALF, 1)

    near = nd.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    col = a[tuple(near)]
    col = np.stack([nd.map_coordinates(col[..., c], [sy, sx], order=1, mode='nearest') for c in range(3)], 2)
    m = nd.map_coordinates(mask.astype(float), [sy, sx], order=1) > .5
    m[:2] = m[-2:] = False

    d = nd.distance_transform_edt(m)
    gap = nd.distance_transform_edt(~m)
    d = np.minimum(d, 22)           # узел шире стойки, но не толще её вдвое
    R = np.maximum(nd.gaussian_filter(nd.maximum_filter(d, 27), 6), d)
    round_ = np.sqrt(np.clip(2 * R * d - d * d, 0, None))
    light = col.mean(2)
    fine = np.clip((nd.gaussian_filter(light, 0.8) - nd.gaussian_filter(light, 7)) / 45, -1, 1) * np.minimum(d / 5, 1)
    relief = np.where(m, np.maximum(round_ + 2.0 * fine, 0.4), -gap)
    relief = np.where(m, np.maximum(nd.gaussian_filter(relief, 0.8), 0.3), relief)

    # Повтор: середины 1…6, за шестой снова первая — низ шестой переходит в низ нулевой.
    cut = lambda i: 60 + STEP * i
    k = np.clip((np.arange(SEAM) + 1) / (SEAM - 2 * LAP), 0, 1)
    k = (k * k * (3 - 2 * k))[:, None]
    loop_h, loop_c = relief[cut(6) - LAP:cut(7) + LAP + 1].copy(), col[cut(6) - LAP:cut(7) + LAP + 1].copy()
    to_h, to_c = relief[cut(0) - LAP:cut(1) + LAP + 1], col[cut(0) - LAP:cut(1) + LAP + 1]
    loop_h[-SEAM:] = loop_h[-SEAM:] * (1 - k) + to_h[-SEAM:] * k
    loop_c[-SEAM:] = loop_c[-SEAM:] * (1 - k[..., None]) + to_c[-SEAM:] * k[..., None]
    # последняя середина — отдельным куском под листом: прежняя нужна перед нижним концом
    relief, col = np.vstack([relief, loop_h]), np.vstack([col, loop_c])

    bump = np.where(relief > 0, relief, 0) * 0.35 + (nd.gaussian_filter(col.mean(2), 0.6) - nd.gaussian_filter(col.mean(2), 5)) * 0.05
    gy, gx = np.gradient(bump)
    nrm = np.stack([-gx, gy, np.ones_like(gx)], 2)
    nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
    Image.fromarray(np.clip(col, 0, 255).astype('uint8')).save(out + '/color.png')
    Image.fromarray(((nrm * .5 + .5) * 255).astype('uint8')).save(out + '/normal.png')
    np.savez(out + '/relief.npz', relief=relief, height=H)
    print(out, col.shape, 'стойки', np.round(left), np.round(right), 'толщина', round(float(relief.max()), 1))


main()
