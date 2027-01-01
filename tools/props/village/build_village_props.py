r"""Бытовые вещи первых мест: исходники TRELLIS.2 -> модели для игры (GAME_DESIGN §8.9).

  <python ComfyUI> -I -X utf8 tools/props/village/build_village_props.py <папка исходников> assets/props/village [имя …]

Картинки — art/concepts/props/village/, описания и сиды — comfy_tools/village/props.py, исходники — to3d.py, сид 42
(`prop_<имя>_00001_.glb`). Модель выходит в метрах: середина низа — в нуле, размер — из SIZE, поэтому в генераторе комнат
(`Scene.thing`) масштаб 1. Материалы — по месту, как у кузни: доли 0…1 по осям, последнее правило побеждает.
"""
import glob
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.join(HERE, '..', 'smith')]
from build_smith_props import at, edit, gm, shrink  # noqa: E402

import json  # noqa: E402

import numpy as np  # noqa: E402

# имя: [высота, м; ширина, м, или null — как вышла; глубина, м, или null; текстура; материалы [[имя, рамка]]; четвертей оборота вокруг Y]
SIZE = json.load(open(os.path.join(HERE, 'sizes.json'), encoding='utf-8'))

# подсвечник и люстра: где искать фитили — доли высоты, расстояние от оси, м, и между свечами, м
CANDLES = {'candlestand': (0.86, 1.01, 0.0, 0.1), 'chandelier': (0.15, 0.62, 0.55, 0.3)}


def build(name, src, out):
    height, width, depth, texture, rules, turn = SIZE[name]
    recipe = {'source': f'ComfyUI/output/3d/{os.path.basename(src)} (TRELLIS.2, сид 42)',
              'zones': {'k': 2, 'xyz': 0.0, 'lw': 0.6, 'mr': 0.0, 'seed': 1, 'smooth': 4}, 'materials': {},
              'rules': [at(rule[0], **{axis: tuple(ends) for axis, ends in rule[1].items()}) for rule in rules], 'delight': 0.0}
    path = os.path.splitext(out)[0] + '_materials.json'
    json.dump(recipe, open(path, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    gm.cmd_apply(type('A', (), dict(glb=src, recipe=path, out=out, delight=None))())
    shrink(out, texture)

    grown = {}

    def quarter(p):                               # четверти оборота вокруг Y: длинная сторона — вдоль X
        for _ in range(turn % 4):
            p[:, 0], p[:, 2] = p[:, 2].copy(), -p[:, 0].copy()
        return p

    def metres(p):
        p = quarter(p)
        lo, hi = p.min(0), p.max(0)
        k = height / (hi[1] - lo[1])
        kx = width / (hi[0] - lo[0]) if width else k
        kz = depth / (hi[2] - lo[2]) if depth else k
        grown['k'] = np.array([kx, k, kz])
        p[:, 0] = (p[:, 0] - (lo[0] + hi[0]) / 2) * kx
        p[:, 1] = (p[:, 1] - lo[1]) * k
        p[:, 2] = (p[:, 2] - (lo[2] + hi[2]) / 2) * kz
        print(f'{name}: x{k:.2f}, по ширине x{kx / k:.2f}, по глубине x{kz / k:.2f}; размер {(p.max(0) - p.min(0)).round(2).tolist()} м')
        return p
    edit(out, metres)
    lean(out, quarter, grown['k'])
    if name in CANDLES:
        recipe['flames'] = wicks(out, *CANDLES[name])
        json.dump(recipe, open(path, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
        print(f'{name}: фитилей {len(recipe["flames"])}')


def lean(path, quarter, scale):
    """Нормали и касательные — вслед за поворотом и растяжением точек: иначе свет ложится не на ту сторону."""
    g = gm.Glb(path)
    raw = bytearray(g.bin)
    for mesh in g.j['meshes']:
        for prim in mesh['primitives']:
            for name, k in (('NORMAL', 1 / scale), ('TANGENT', scale)):
                if name not in prim['attributes']:
                    continue
                i = prim['attributes'][name]
                n = quarter(g.acc(i).copy())
                n[:, :3] *= k
                n[:, :3] /= np.maximum(np.linalg.norm(n[:, :3], axis=1, keepdims=True), 1e-9)
                a = g.j['accessors'][i]
                v = g.j['bufferViews'][a['bufferView']]
                assert a['componentType'] == 5126 and v.get('byteStride', 4 * n.shape[1]) == 4 * n.shape[1]
                s = v.get('byteOffset', 0) + a.get('byteOffset', 0)
                raw[s:s + n.nbytes] = n.astype('<f4').tobytes()
    g.bin = bytes(raw)
    g.save(path)


def wicks(path, low, high, inner, apart):
    """Верхушки свечей, м: самые высокие точки между долями высоты low…high, дальше inner от оси и не ближе apart друг к другу."""
    g = gm.Glb(path)
    p = np.concatenate([g.acc(prim['attributes']['POSITION']) for mesh in g.j['meshes'] for prim in mesh['primitives']])
    p = p[(p[:, 1] > low * p[:, 1].max()) & (p[:, 1] < high * p[:, 1].max()) & (np.hypot(p[:, 0], p[:, 2]) > inner)]
    found = []
    for q in p[np.argsort(-p[:, 1])]:
        near = np.hypot(p[:, 0] - q[0], p[:, 2] - q[2]) < apart * 0.35
        if all(np.hypot(q[0] - f[0], q[2] - f[2]) > apart for f in found) and p[near, 1].max() <= q[1] + 0.004:
            found.append(q)
    return [[round(float(v), 3) for v in q] for q in found]


if __name__ == '__main__':
    folder, dest = sys.argv[1:3]
    os.makedirs(dest, exist_ok=True)
    for name in sys.argv[3:] or SIZE:
        found = sorted(glob.glob(os.path.join(folder, f'prop_{name}_0*.glb')))
        if not found:
            print(name, '— исходника нет')
            continue
        build(name, found[-1], os.path.join(dest, f'prop_{name}.glb'))
