r"""Одежда не заходит в тело: веса для фартуков, юбок и пол плаща и проверка числом на наших клипах.

Работает прямо с .glb (сетка + скелет), без Blender. Python — встроенный из ComfyUI (numpy, scipy).

  1) части модели — что из чего состоит (у Tripo одежда обычно лежит отдельными кусками):
     <python> -I -X utf8 tools/characters/rig/cloth_fit.py parts <модель.glb>
  2) движение костей в клипах — снимает Godot (модель уже импортирована, карта костей стоит):
     <godot> --headless --path . res://tools/characters/rig/clip_bones.tscn -- model=res://…/модель.glb clips=Walk,Idle out=<bones.json>
  3) проверка — сколько точек одежды внутри тела и как глубоко, по каждому клипу:
     <python> -I -X utf8 tools/characters/rig/cloth_fit.py check <модель.glb> <bones.json> --body 2899 [--skip 3344,3485]
              [--band 0.25,0.53] [--height 1.75] [--before <старая.glb>]
     --body — части, в которые заходить нельзя (штаны, ноги), --skip — что не проверять (кисти). Части зовём числом граней.
     --band — по какой высоте смотреть, в долях роста. Печатает и место худших заходов — туда и править.

Чем лечить (функции для скрипта сборки, образец — tools/characters/glassblower/build_glassblower.py):
  hang()  — веса висящей от пояса одежды: у пояса таз, ниже — бёдра; левое в правое переходит плавно, поэтому фартук не
            ломается складкой; задние нижние углы — на голень, иначе в них входит икра согнутой ноги.
            split: шире переход — меньше растяжение посередине, но больше заходов у бёдер.
  slim()  — поджать штаны там, где их закрывает одежда: зазор, которого не видно. Даёт больше, чем подбор весов.
  Предметы на поясе (склянка, кобура) — один вес на весь предмет, почти целиком таз: иначе гнутся и ходят с бедром.
Замер на стекольщике (2026-12-25), ходьба: 2,2 % точек и до 81 мм → 0,1 % и до 7 мм.

Чего не умеет: сидячую позу (фартук встаёт полкой, нужна живая ткань) и широкий плащ, который летит за телом.
Оси glTF: x — левая сторона персонажа, y — вверх, z — вперёд.
"""
import argparse
import json
import struct

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

TYPES = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
WIDTH = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}
NEAR = 0.06     # дальше от тела (доля роста) «внутри» не считаем: это другая сторона ноги
TOUCH = 0.0017  # 3 мм при росте 1,75 — касание, не заход


def step(a, b, x):
    """Плавно 0 → 1 от a к b (можно и сверху вниз)."""
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def read(path):
    raw = open(path, 'rb').read()
    n = struct.unpack('<I', raw[12:16])[0]
    return json.loads(raw[20:20 + n]), raw[20 + n + 8:]


def accessor(doc, data, i):
    a = doc['accessors'][i]
    v = doc['bufferViews'][a['bufferView']]
    width = WIDTH[a['type']]
    kind = TYPES[a['componentType']]
    assert v.get('byteStride', 0) in (0, width * kind().nbytes), 'вершины вперемешку — пересохранить .glb'
    return np.frombuffer(data, kind, a['count'] * width, v.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(-1, width).copy()


def labels(faces, count):
    e = np.r_[faces[:, :2], faces[:, 1:]]
    return connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (count, count)), directed=False)[1]


def welded(pos):
    """Вершины на швах развёртки раздвоены — один номер на место."""
    return np.unique(pos, axis=0, return_inverse=True)[1].ravel()


class Body:
    """Сетка со скелетом из .glb: все поверхности вместе."""

    def __init__(self, path):
        doc, data = read(path)
        node = next(n for n in doc['nodes'] if 'mesh' in n and 'skin' in n)
        pos, faces, joints, weights, at = [], [], [], [], {}
        for p in doc['meshes'][node['mesh']]['primitives']:
            a = p['attributes']
            if a['POSITION'] not in at:     # поверхности часто делят одни вершины
                at[a['POSITION']] = sum(map(len, pos))
                pos.append(accessor(doc, data, a['POSITION']))
                joints.append(accessor(doc, data, a['JOINTS_0']).astype(int))
                weights.append(accessor(doc, data, a['WEIGHTS_0']))
            faces.append(accessor(doc, data, p['indices']).reshape(-1, 3).astype(int) + at[a['POSITION']])
        self.pos, self.faces, self.joints, self.weights = map(np.concatenate, (pos, faces, joints, weights))
        if self.weights.dtype != np.float32:
            self.weights = self.weights / np.iinfo(self.weights.dtype).max
        self.bones = [doc['nodes'][i]['name'].split(':')[-1] for i in doc['skins'][node['skin']]['joints']]
        weld = welded(self.pos)
        self.part = labels(weld[self.faces], weld.max() + 1)[weld]
        self.sizes = np.bincount(self.part[self.faces[:, 0]], minlength=self.part.max() + 1)
        self.tall = np.ptp(self.pos[:, 1])

    def parts(self, sizes):
        found = [p for p, n in enumerate(self.sizes) if n in sizes]
        missing = set(sizes) - {int(self.sizes[p]) for p in found}
        assert not missing, f'нет частей из {missing} граней'
        return found

    def pose(self, bones):
        """Вершины в позе: bones — матрицы 3×4 по костям скина."""
        return np.einsum('nk,nkij,nj->ni', self.weights, bones[self.joints], np.c_[self.pos, np.ones(len(self.pos))], optimize=True)


def hang(pos, bones, belt=0.55, thigh=0.46, split=0.12, knee=0.6, corner=(0.34, 0.25), back=-0.06):
    """Веса того, что висит от пояса. Высоты и ширины — в единицах модели (числа — для роста 1)."""
    at = [bones.index(n) for n in ('Hips', 'LeftUpLeg', 'RightUpLeg', 'LeftLeg', 'RightLeg')]
    down, left = step(belt, thigh, pos[:, 1]), step(-split, split, pos[:, 0])
    low = knee * step(corner[0], corner[1], pos[:, 1]) * step(0, back, pos[:, 2])
    w = np.zeros((len(pos), len(bones)))
    for bone, value in zip(at, (1 - down, down * left * (1 - low), down * (1 - left) * (1 - low), down * left * low, down * (1 - left) * low)):
        w[:, bone] = value
    return w


def slim(pos, hip, knee, amount=0.25, front=(-0.01, 0.03), low=(0.27, 0.33)):
    """Штаны под одеждой ближе к оси бедра. hip, knee — суставы левой ноги, правая — зеркально; front — где спереди начинается."""
    out = pos.copy()
    for side in (1, -1):
        a, b = np.array(hip) * [side, 1, 1], np.array(knee) * [side, 1, 1]
        axis = a + ((out[:, 1] - a[1]) / (b[1] - a[1]))[:, None] * (b - a)
        k = amount * step(*front, out[:, 2]) * step(*low, out[:, 1]) * (out[:, 0] * side > 0)
        out = out - (out - axis) * [1, 0, 1] * k[:, None]
    return out


def depth(body, cloth, inner, bones):
    """Насколько каждая точка одежды внутри тела (< 0 — внутри)."""
    v = body.pose(bones)
    tri = v[inner]
    normal = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    normal /= np.linalg.norm(normal, axis=1)[:, None] + 1e-12
    centre = tri.mean(1)
    dist, near = cKDTree(centre).query(v[cloth], k=3)
    side = np.median(((v[cloth][:, None] - centre[near]) * normal[near]).sum(2), 1)
    return np.where(dist.min(1) < NEAR * body.tall, side, np.inf)


def check(path, clips, body_parts, skip=(), band=(0.0, 1.0), height=1.75):
    body = Body(path)
    solid, off = body.parts(body_parts), body.parts(skip)
    inner = body.faces[np.isin(body.part[body.faces[:, 0]], solid)]
    y = (body.pos[:, 1] - body.pos[:, 1].min()) / body.tall
    used = np.zeros(len(body.pos), bool)
    used[body.faces] = True
    cloth = np.flatnonzero(used & (y > band[0]) & (y < band[1]) & ~np.isin(body.part, solid + off))
    result = {}
    for name, frames in clips.items():
        d = np.array([depth(body, cloth, inner, f) for f in frames]) / body.tall
        worst = d.min(0)
        deep = cloth[worst < -0.004]
        result[name] = ((d < -TOUCH).mean() * 100, max(0.0, -d.min()) * height * 1000, int(d.min(1).argmin()),
                        [round(float(x), 2) for x in np.median(body.pos[deep], 0)] if len(deep) else None)
    return result


if __name__ == '__main__':
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest='cmd', required=True)
    s = sub.add_parser('parts')
    s.add_argument('model')
    s = sub.add_parser('check')
    s.add_argument('model')
    s.add_argument('bones')
    s.add_argument('--body', required=True)
    s.add_argument('--skip', default='')
    s.add_argument('--band', default='0,1')
    s.add_argument('--height', type=float, default=1.75)
    s.add_argument('--before')
    a = ap.parse_args()
    if a.cmd == 'parts':
        b = Body(a.model)
        print(f'Рост {b.tall:.3f}, граней {len(b.faces)}, частей {len(b.sizes)}')
        for p in np.argsort(-b.sizes):
            rows = b.part == p
            total = np.bincount(b.joints[rows].ravel(), b.weights[rows].ravel(), len(b.bones)) / rows.sum()
            main = ', '.join(f'{b.bones[i]} {total[i]:.2f}' for i in np.argsort(-total)[:3] if total[i] > 0.02)
            print(f'{b.sizes[p]:6} граней  x {b.pos[rows, 0].min():.2f}…{b.pos[rows, 0].max():.2f}  y {b.pos[rows, 1].min():.2f}…{b.pos[rows, 1].max():.2f}'
                  f'  z {b.pos[rows, 2].min():.2f}…{b.pos[rows, 2].max():.2f}  {main}')
    else:
        def numbers(text, kind=int):
            return [kind(x) for x in text.split(',') if x]
        clips = {k: np.array(v['frames']).reshape(len(v['frames']), -1, 3, 4) for k, v in json.load(open(a.bones, encoding='utf-8')).items()}
        runs = [(t, check(p, clips, numbers(a.body), numbers(a.skip), numbers(a.band, float), a.height))
                for t, p in (('было', a.before), ('стало', a.model)) if p]
        for clip in clips:
            for title, r in runs:
                share, mm, frame, where = r[clip]
                print(f'{clip:16} {title if len(runs) > 1 else "":6} внутри {share:4.1f} %, глубже всего {mm:3.0f} мм (кадр {frame})' + (f', место x y z {where}' if where else ''))
