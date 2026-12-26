r"""Предметы кузни часовни: исходники TRELLIS.2 -> модели для игры (docs/characters/npcs/chapel_smith.md, «Рабочее место»).

  <python ComfyUI> -I -X utf8 tools/props/smith/build_smith_props.py <папка исходников> <куда> [имя …]

Картинки — art/concepts/props/prop_smith_*_v01.png, исходники — to3d.py, сид 42 (`prop_smith_<имя>_00001.glb`).
Что делаем: материалы по месту (доли 0…1 по осям glTF, правила — по порядку, последнее побеждает); плоскому оружию — цвет
прямо с картинки (TRELLIS дал всему мечу один бурый); копью — длинное древко; текстуры — мельче. Бочка — open_barrel.py, дом — trim_house.py.
"""
import io
import json
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as nd

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.join(HERE, '..', '..')]
import paths  # noqa: E402

sys.path[:0] = [os.path.join(str(paths.AI), 'comfy_tools')]
import glb_materials as gm  # noqa: E402

CONCEPTS = os.path.join(HERE, '..', '..', '..', 'art', 'concepts', 'props')
gm.MATERIALS['water'] = dict(rough=0.08, metal=0.0, var=0.01, delight=False)


def at(material, **box):
    return {'zones': 'all', 'box': box, 'material': material}


PROPS = {
    'block': [at('wood'), at('iron_forged', y=(0.66, 0.82)), at('iron_forged', y=(0.27, 0.43))],
    'crate': [at('wood')],
    'table': [at('wood')],
    'trough': [at('wood'), at('water', x=(0.09, 0.91), z=(0.09, 0.91), y=(0.72, 0.95))],
    'forge': [at('stone'), at('iron_forged', y=(0.505, 1))],
    'anvil': [at('iron_forged')],
    'toolbeam': [at('iron_forged'), at('wood', y=(0.87, 0.97)), at('wood', x=(0.55, 0.62))],
    'helmet': [at('iron_forged'), at('bone', x=(0, 0.23)), at('bone', x=(0.77, 1))],
    'shield': [at('iron_forged')],
    'hammer': [at('iron_forged'), at('leather', y=(0, 0.83)), at('wood', y=(0.17, 0.72))],
    'sword': [at('iron_forged'), at('steel_blade', x=(0, 0.67)), at('leather', x=(0.74, 0.91))],
    'short': [at('iron_forged'), at('steel_blade', y=(0, 0.53))],
    'long': [at('iron_forged'), at('steel_blade', y=(0, 0.6))],
    'spear': [at('iron_forged'), at('steel_blade', y=(0.72, 1)), at('wood', y=(0, 0.29))],
}
PAINT = ('short', 'long', 'spear')          # цвет — с картинки: предмет плоский, снят строго спереди
SMALL = ('short', 'long', 'spear', 'sword', 'shield', 'hammer', 'helmet')   # в кадре мелкие — текстура 1024
SHAFT = {'spear': (0.27, 4.0)}              # ниже этой доли высоты древко вытянуть во столько раз

def picture(name):
    """Предмет с картинки без фона: фон залит ближайшим цветом предмета, края не бледнеют."""
    a = np.asarray(Image.open(os.path.join(CONCEPTS, f'prop_smith_{name}_v01.png')).convert('RGB')).astype(float)
    bg = nd.gaussian_filter(np.median(np.concatenate([a[:, :80], a[:, -80:]], 1), axis=1), (12, 0))[:, None]
    mask = nd.binary_opening(np.abs(a - bg).max(axis=2) > 26, iterations=2)
    lab, n = nd.label(nd.binary_closing(mask, iterations=6))
    mask &= lab == 1 + int(np.argmax(nd.sum(mask, lab, range(1, n + 1))))
    ys, xs = np.nonzero(mask)
    near = nd.distance_transform_edt(~nd.binary_erosion(mask, iterations=3), return_distances=False, return_indices=True)
    return a[tuple(near)], (xs.min(), xs.max(), ys.min(), ys.max())


def paint(src, name, out):
    g, geo, (bi, base), (oi, orm) = gm.load(src)
    z = gm.compute_zones(geo, base, 2, 0, 1, 4, 0.6, orm, 0.0)
    pos = gm.dilate(z['npos'], z['cov'])
    img, (x0, x1, y0, y1) = picture(name)
    where = [y1 - pos[..., 1] * (y1 - y0), x0 + pos[..., 0] * (x1 - x0)]
    new = base.copy()
    for c in range(3):
        new[..., c] = np.clip(nd.map_coordinates(img[..., c], where, order=1, mode='nearest'), 0, 255)
    g.set_image(bi, new)
    g.save(out)


def shrink(path, size):
    """Карта цвета — JPEG этого размера, рельеф и материалы — вдвое мельче: TRELLIS кладёт в каждый предмет по 4–5 МБ."""
    g = gm.Glb(path)
    color = g.j['textures'][g.j['materials'][0]['pbrMetallicRoughness']['baseColorTexture']['index']]['source']
    for i, image in enumerate(g.j['images']):
        data = g.replaced.get(i) or g.view(image['bufferView'])
        im = Image.open(io.BytesIO(data)).convert('RGB')
        b = io.BytesIO()
        if i == color:
            im.resize((min(size, im.width),) * 2, Image.LANCZOS).save(b, 'JPEG', quality=93, subsampling=0)
            image['mimeType'] = 'image/jpeg'
        else:
            im.resize((size // 2,) * 2, Image.LANCZOS).save(b, 'PNG')
        g.replaced[i] = b.getvalue()
    g.save(path)


def grey(src, out):
    """Железо инструментов вышло болотным: зеленоватым точкам — серый той же светлоты, дерево не трогаем."""
    g, geo, (bi, base), (oi, orm) = gm.load(src)
    rgb = base[..., :3].astype(float)
    k = np.clip((nd.gaussian_filter(rgb[..., 1] - rgb[..., 0], 2) + 14) / 10, 0, 1)[..., None] * 0.85
    new = base.copy()
    new[..., :3] = np.clip(rgb * (1 - k) + rgb.mean(axis=2, keepdims=True) * k, 0, 255)
    g.set_image(bi, new)
    g.save(out)


def lengthen(path, below, times):
    def move(p):
        lo, hi = p[:, 1].min(), p[:, 1].max()
        cut = lo + below * (hi - lo)
        low = p[:, 1] < cut
        p[low, 1] = cut - (cut - p[low, 1]) * times
        return p
    edit(path, move)


def edit(path, move):
    g = gm.Glb(path)
    raw = bytearray(g.bin)
    for mesh in g.j['meshes']:
        for prim in mesh['primitives']:
            i = prim['attributes']['POSITION']
            p = move(g.acc(i).copy())
            a = g.j['accessors'][i]
            v = g.j['bufferViews'][a['bufferView']]
            assert not v.get('byteStride') or v['byteStride'] == 12
            s = v.get('byteOffset', 0) + a.get('byteOffset', 0)
            raw[s:s + p.nbytes] = p.astype('<f4').tobytes()
            a['min'], a['max'] = p.min(0).tolist(), p.max(0).tolist()
    g.bin = bytes(raw)
    g.save(path)


def build(name, src, out):
    tmp = out + '.tmp.glb'
    source = src
    if name in PAINT:
        paint(src, name, tmp)
        source = tmp
    if name == 'toolbeam':
        grey(src, tmp)
        source = tmp
    recipe = {'zones': {'k': 2, 'xyz': 0, 'seed': 1, 'smooth': 4}, 'materials': {}, 'rules': PROPS[name], 'delight': 0.0}
    with open(out + '.json', 'w', encoding='utf-8') as f:
        json.dump(recipe, f)
    args = type('A', (), dict(glb=source, recipe=out + '.json', out=out, delight=None))()
    gm.cmd_apply(args)
    os.remove(out + '.json')
    if os.path.exists(tmp):
        os.remove(tmp)
    if name in SHAFT:
        lengthen(out, *SHAFT[name])
    shrink(out, 1024 if name in SMALL else 2048)


if __name__ == '__main__':
    src, out = sys.argv[1:3]
    os.makedirs(out, exist_ok=True)
    for name in sys.argv[3:] or PROPS:
        build(name, os.path.join(src, f'prop_smith_{name}_00001.glb'), os.path.join(out, f'prop_smith_{name}.glb'))
