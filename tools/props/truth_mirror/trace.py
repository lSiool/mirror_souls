r"""Зеркало правды, шаг 1: картинка складня → рельефы частей. TRELLIS рвёт тонкую решётку, поэтому форма берётся с картинки.

  <python ComfyUI> -I trace.py <картинка на малиновом фоне> <исходная картинка (цвет)> <папка>

Картинка — тот же складень, где стекло, фон и просветы залиты ровным малиновым (gen3 --ref, «replace the glass … with flat magenta»).
Пишет relief.npz (полутолщина металла в пикселях картинки, <0 — просвет) и color.png — одна текстура на все части."""
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as nd

# Лицевые грани створок на картинке: верх-наружу, верх-внутрь, низ-внутрь, низ-наружу; в развёртке — прямоугольник.
SHUTTER = (255, 715)
QUADS = {'left': ((58, 417), (285, 433), (285, 1131), (57, 1146)), 'right': ((982, 419), (762, 434), (767, 1133), (982, 1150))}
PEAK = 220                       # запас над плечом створки под острый верх
CENTER = (322, 30, 728, 1138)    # x0, y0, x1, y1 средней части
FRAME = 42                       # ширина рамы, пикселей


def homography(src, dst):
    a, b = [], []
    for (x, y), (u, v) in zip(src, dst):
        a += [[x, y, 1, 0, 0, 0, -u * x, -u * y], [0, 0, 0, x, y, 1, -v * x, -v * y]]
        b += [u, v]
    return np.append(np.linalg.solve(np.array(a, float), np.array(b, float)), 1).reshape(3, 3)


def clean(metal):
    for keep, least in ((True, 400), (False, 30)):
        lab, n = nd.label(metal == keep)
        size = nd.sum(metal == keep, lab, range(1, n + 1))
        metal = metal ^ np.isin(lab, 1 + np.flatnonzero(size < least))
    return metal


def relief(metal):
    """Рама — уступами от внешнего края, решётка — круглыми прутьями."""
    pad = np.pad(metal, 4)
    d = nd.distance_transform_edt(pad)
    gap = nd.distance_transform_edt(~pad)
    outside = nd.distance_transform_edt(nd.binary_fill_holes(pad))
    bar = 9.5 * np.sqrt(np.clip(1 - (1 - np.minimum(d, 7.5) / 7.5) ** 2, 0, 1))
    steps = np.interp(outside, [0, 1, 4, 20, 22, 25, 27, 32, 34, 40, FRAME, FRAME + 1], [0, 10, 15, 15, 11, 11, 14, 14, 9, 9, 4, 0])
    steps = np.minimum(steps, 6 * d)
    h = np.where(pad, np.maximum(bar, steps), -gap)
    return nd.gaussian_filter(h, 0.7)[4:-4, 4:-4], outside[4:-4, 4:-4]


def main():
    keyed, source, out = sys.argv[1:4]
    a = np.asarray(Image.open(keyed).convert('RGB')).astype(float)
    pink = np.minimum(a[..., 0], a[..., 2]) - a[..., 1]
    metal = clean(pink < 50)
    parts = {}

    x0, y0, x1, y1 = CENTER
    mid = metal[y0:y1, x0:x1].copy()
    lab, _ = nd.label(mid)
    mid = lab == np.argmax(np.bincount(lab[lab > 0]))
    mid[:400 - y0, :8] = False
    mid[:400 - y0, -8:] = False
    h, outside = relief(mid)
    parts['center'], parts['center_edge'] = h, outside
    parts['center_glass'] = outside > 26

    w, tall = SHUTTER
    for side, quad in QUADS.items():
        flat = ((0, PEAK), (w, PEAK), (w, PEAK + tall), (0, PEAK + tall)) if side == 'left' else ((w, PEAK), (0, PEAK), (0, PEAK + tall), (w, PEAK + tall))
        back = homography(flat, quad)
        v, u = np.mgrid[:PEAK + tall + 1, :w + 1]
        p = back @ np.stack([u.ravel(), v.ravel(), np.ones(u.size)])
        sx, sy = (p[0] / p[2]).reshape(u.shape), (p[1] / p[2]).reshape(u.shape)
        cut = nd.map_coordinates(metal.astype(float), [sy, sx], order=1) > 0.5
        cut[-2:] = False
        parts[side], parts[side + '_edge'] = relief(clean(cut))
        parts[side + '_map'] = back

    # Столбик с пикой: радиус по строкам, где он виден целиком; у створок — ровный, с двумя петлями.
    r = np.full(a.shape[0], 0.0)
    for y in range(a.shape[0]):
        run = metal[y, 280:332]
        if y < 405 or y > 1140:
            r[y] = run.sum() / 2
        else:
            r[y] = 19.5 if 498 <= y <= 592 or 966 <= y <= 1064 else 16.5
    parts['post'] = nd.gaussian_filter1d(r, 0.8) * (r > 0)

    # Цвет: оттенок исходной картинки, малиновые края — цветом ближайшего чистого металла.
    good = metal & (pink < 14) & (nd.distance_transform_edt(metal) > 1.5)
    src = np.asarray(Image.open(source).convert('RGB')).astype(float)
    inner = nd.binary_erosion(metal, iterations=4)
    col = a.copy()
    for c in range(3):
        col[..., c] = (a[..., c] - a[inner][:, c].mean()) / a[inner][:, c].std() * src[inner][:, c].std() + src[inner][:, c].mean()
    near = nd.distance_transform_edt(~good, return_distances=False, return_indices=True)
    col = np.where(good[..., None], col, col[tuple(near)])
    Image.fromarray(np.clip(col, 0, 255).astype('uint8')).save(out + '/color.png')
    np.savez(out + '/relief.npz', **parts)
    print({k: v.shape for k, v in parts.items()})


main()
