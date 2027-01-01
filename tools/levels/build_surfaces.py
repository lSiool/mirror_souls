r"""Фактуры стен, полов и земли, небо и силуэты дальнего плана деревни: рисунки ComfyUI -> assets/surfaces (GAME_DESIGN §8.9).

  <python ComfyUI> -I -X utf8 tools/levels/build_surfaces.py <папка output/mirror_souls/surfaces> [имя …]

Описания и сиды — comfy_tools/village/surfaces.py. Фактура: убран общий перепад света, края сведены внахлёст (плитка без швов),
средний цвет приведён к MEAN — комнаты красят её своим цветом (`SURFACES` в build_village.py), рельеф — из светлоты.
Силуэт: чёрное по белому -> белое с прозрачностью, цвет даёт материал фона.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

PICK = {'tile_mud': 6900, 'tile_earth': 6900, 'tile_plaster': 6901, 'tile_planks': 6901, 'tile_boards': 6901, 'tile_beam': 6900,
        'tile_stonewall': 6901, 'tile_ashlar': 6901, 'tile_flagstones': 6901, 'tile_thatch': 6901, 'tile_bark': 6900, 'sky_night': 6900, 'sky_fire': 6901,
        'sil_ridge': 6901, 'sil_firs': 6900, 'sil_roofs': 6900, 'sil_trees': 6900, 'sil_grass': 6901}
TURN = ('tile_mud',)  # колеи — вдоль дороги, а не поперёк
FILL = ('sil_ridge', 'sil_roofs')            # под контуром — сплошь: штрихи и окна не просвечивают
MEAN = 0.5           # средняя яркость фактуры (sRGB)
LAP = 160            # нахлёст краёв, точек
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', '..', 'assets', 'surfaces')


def wrap(a, lap=LAP, axes=(0, 1)):
    """Плитка без швов: последние lap точек плавно переходят в первые."""
    for axis in axes:
        a = np.moveaxis(a, axis, 0)
        n = len(a) - lap
        t = np.linspace(0, 1, lap)[:, None, None]
        t = t * t * (3 - 2 * t)
        body = a[:n].copy()
        body[:lap] = a[:lap] * t + a[n:] * (1 - t)
        a = np.moveaxis(body, 0, axis)
    return a


def tile(img, name):
    a = np.asarray(img.convert('RGB')).astype(float) / 255
    if name in TURN:
        a = np.rot90(a).copy()
    a = a - nd.gaussian_filter(a, (150, 150, 0), mode='nearest') + a.mean((0, 1))
    a = wrap(a)
    a = np.clip(a * (MEAN / a.mean((0, 1))), 0, 1)          # серая в среднем: оттенок даёт комната
    out = Image.fromarray((a * 255).round().astype('uint8')).resize((1024, 1024), Image.LANCZOS)
    out.save(os.path.join(OUT, name + '.jpg'), quality=90)
    h = np.asarray(out.convert('L')).astype(float) / 255
    h = nd.gaussian_filter(h, 1.2, mode='wrap')
    gy, gx = nd.sobel(h, 0, mode='wrap'), nd.sobel(h, 1, mode='wrap')
    n = np.dstack([-gx * 1.6, gy * 1.6, np.ones_like(h)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).round().astype('uint8')).resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, name + '_n.png'))


def sky(img, name):
    a = np.asarray(img.convert('RGB')).astype(float)
    Image.fromarray(wrap(a, 300, (1,)).round().astype('uint8')).save(os.path.join(OUT, name + '.jpg'), quality=92)


def silhouette(img, name):
    a = 1 - np.asarray(img.convert('L')).astype(float) / 255
    a = np.clip((a - 0.35) / 0.3, 0, 1)
    rows = np.nonzero((a > 0.5).mean(1) > 0.02)[0]
    a = a[max(0, rows[0] - 40):rows[-1] - 2]             # низ — по земле рисунка
    if name in FILL:
        a = np.maximum.accumulate(np.where(a > 0.5, 1.0, 0.0), axis=0) * (a <= 0.5) + a * (a > 0.5)
    lap = 240                             # стык — по столбцу, где края рисунка похожи больше всего
    n = a.shape[1] - lap
    seam = 8 + int(np.argmin(nd.uniform_filter1d(np.abs(a[:, n:] - a[:, :lap]).mean(0), 5)[8:-8]))
    a = np.concatenate([a[:, n:n + seam], a[:, seam:n]], axis=1)
    top = np.nonzero(a.max(1) > 0.5)[0][0]
    a = a[max(0, top - 4):]
    rgba = np.dstack([np.full(a.shape + (3,), 255.0), a * 255]).round().astype('uint8')
    Image.fromarray(rgba, 'RGBA').save(os.path.join(OUT, name + '.png'))
    print(name, rgba.shape[1], 'x', rgba.shape[0])


def window(folder):
    """Витраж часовни (выбран автором, village_concepts/window_castle_6500): рама и стекло — картинка, светится только стекло."""
    img = Image.open(os.path.join(folder, '..', 'village_concepts', 'window_castle_6500.png')).convert('RGB')
    a = np.asarray(img).astype(float)
    away = np.abs(a - np.array(a[:30, :30].mean((0, 1)))).max(2)
    solid = nd.binary_fill_holes(nd.binary_opening(away > 16, iterations=2))
    lab, n = nd.label(solid)
    solid = lab == 1 + int(np.argmax(nd.sum(solid, lab, range(1, n + 1))))
    alpha = nd.gaussian_filter(nd.binary_erosion(solid, iterations=2).astype(float), 0.8)
    ys, xs = np.nonzero(solid)
    box = (xs.min(), ys.min(), xs.max() + 1, ys.max() + 1)
    hole = Image.new('L', img.size)
    ImageDraw.Draw(hole).polygon([(212, 1088), (633, 1088), (633, 400), (603, 305), (548, 215), (480, 152), (422, 126),
                                  (365, 152), (297, 215), (242, 305), (212, 400)], fill=255)
    lit = nd.gaussian_filter(np.asarray(hole).astype(float) / 255, 2)[..., None]
    glow = a / 255 * lit
    a = a * (1 - 0.7 * lit)                              # само стекло тёмное: его цвет — от света за ним
    Image.fromarray(np.dstack([a, alpha * 255]).round().astype('uint8'), 'RGBA').crop(box).save(os.path.join(OUT, 'window_castle.png'))
    Image.fromarray((glow * 255).round().astype('uint8')).crop(box).save(os.path.join(OUT, 'window_castle_glow.jpg'), quality=92)
    print('window_castle', box)


def cast():
    """Пятно лунного света из витража на полу (проектор прожектора): свечение окна, размытое, в середине квадрата."""
    glow = Image.open(os.path.join(OUT, 'window_castle_glow.jpg')).convert('RGB')
    glow = glow.resize((round(440 * glow.width / glow.height), 440), Image.LANCZOS)
    a = np.zeros((512, 512, 3))
    x = (512 - glow.width) // 2
    a[36:476, x:x + glow.width] = np.asarray(glow).astype(float) / 255
    a = np.clip(nd.gaussian_filter(a, (5, 5, 0)) * 2.2, 0, 1) ** 0.8
    Image.fromarray((a * 255).round().astype('uint8')).save(os.path.join(OUT, 'window_castle_cast.jpg'), quality=90)


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    if 'window' in sys.argv[2:] or not sys.argv[2:]:
        window(sys.argv[1])
    if 'cast' in sys.argv[2:] or not sys.argv[2:]:
        cast()
    for name in [n for n in sys.argv[2:] if n not in ('window', 'cast')] or (PICK if not sys.argv[2:] else ()):
        img = Image.open(os.path.join(sys.argv[1], f'{name}_{PICK[name]}.png'))
        {'tile': tile, 'sky': sky, 'sil': silhouette}[name.split('_')[0]](img, name)
