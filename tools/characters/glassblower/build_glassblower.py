r"""Стекольщик: модель Tripo с ригом -> модель для игры (docs/characters/npcs/glassblower.md).

  <python ComfyUI> -I -X utf8 tools/characters/glassblower/build_glassblower.py <tripo.glb> <выход.glb>

Скелет, развёртка и форма остаются от Tripo, правится только то, что мешает:
  1. Сзади Tripo слепил вторые «штаны» с кромкой фартука и рваным углом — снимаем: под ними целые штаны.
     Верх этих штанов красим под низ, спереди чуть поджимаем под фартук: нужен зазор на ходу.
  2. Веса. Пояс — таз; фартук и клапаны ниже пояса плавно переходят на бёдра (слева направо тоже плавно), задние углы у колена —
     на голень; склянка, кронциркуль и кобура — жёсткие предметы на поясе, а не на бедре.
  3. Материалы: у Tripo шероховатость одна на всё. Раздаём по частям — лён, кожа, лицо, борода, стекло; металл берём его же.
     Части — отдельные материалы (cloth, leather, skin, glass), карты у них общие, 2048.
  4. Жёлтое пятно на правом предплечье.

Оси glTF: x — его левая сторона, y — вверх, z — вперёд; рост 1. Номера частей привязаны к этой модели (число граней).
"""
import io
import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rig'))
from cloth_fit import TYPES, WIDTH, accessor, hang, labels, read, slim, step, welded  # noqa: E402

SIZE = 2048
WAIST = 0.545       # ниже — полосы фартука и штанин, выше их закрывает пояс
ON_BELT = 0.25      # доля бедра у предметов на поясе

# шероховатость частей
ROUGH = {'linen': 0.93, 'trousers': 0.9, 'apron': 0.62, 'gloves': 0.58, 'boots': 0.55, 'belt': 0.52, 'skin': 0.62, 'beard': 0.85, 'goggles': 0.38,
         'glass': 0.12}
MATERIAL = {'linen': 'cloth', 'trousers': 'cloth', 'skin': 'skin', 'beard': 'skin', 'glass': 'glass'}     # остальное — leather
METAL_ROUGH = 0.4


def picture(doc, data, texture):
    v = doc['bufferViews'][doc['images'][doc['textures'][texture]['source']]['bufferView']]
    start = v.get('byteOffset', 0)
    img = Image.open(io.BytesIO(data[start:start + v['byteLength']])).convert('RGB')
    return np.asarray(img.resize((SIZE, SIZE), Image.BOX)).astype(np.float32) / 255


def raster(uv, faces):
    """Какая грань в каком пикселе развёртки и где в ней точка."""
    face = np.full((SIZE, SIZE), -1, np.int32)
    bary = np.zeros((SIZE, SIZE, 3), np.float32)
    t = uv[faces] * SIZE - 0.5
    lo = np.clip(np.floor(t.min(1)).astype(int), 0, SIZE - 1)
    hi = np.clip(np.ceil(t.max(1)).astype(int), 0, SIZE - 1)
    for i, (a, b, c) in enumerate(t):
        det = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(det) < 1e-9:
            continue
        x, y = np.meshgrid(np.arange(lo[i, 0], hi[i, 0] + 1), np.arange(lo[i, 1], hi[i, 1] + 1))
        v = ((x - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (y - a[1])) / det
        w = ((b[0] - a[0]) * (y - a[1]) - (x - a[0]) * (b[1] - a[1])) / det
        m = (v >= -0.02) & (w >= -0.02) & (v + w <= 1.02)
        face[y[m], x[m]] = i
        bary[y[m], x[m]] = np.stack([1 - v[m] - w[m], v[m], w[m]], 1)
    return face, bary


M = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]])
WHITE = M.sum(1)


def to_lab(c):
    lin = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    f = np.cbrt(np.maximum(lin @ M.T / WHITE, 1e-6))
    return np.stack([116 * f[:, 1] - 16, 500 * (f[:, 0] - f[:, 1]), 200 * (f[:, 1] - f[:, 2])], 1)


def from_lab(lab):
    y = (lab[:, 0] + 16) / 116
    f = np.stack([y + lab[:, 1] / 500, y, y - lab[:, 2] / 200], 1)
    lin = np.clip((f ** 3 * WHITE) @ np.linalg.inv(M).T, 0, 1)
    return np.where(lin <= 0.0031308, lin * 12.92, 1.055 * lin ** (1 / 2.4) - 0.055)


src, dst = sys.argv[1:3]
doc, data = read(src)
prim = doc['meshes'][0]['primitives'][0]
at = {k: accessor(doc, data, i) for k, i in prim['attributes'].items()}
faces = accessor(doc, data, prim['indices']).reshape(-1, 3).astype(int)
pos = at['POSITION'].astype(np.float64)
rest = pos.copy()
bones = [doc['nodes'][i]['name'].split(':')[-1] for i in doc['skins'][0]['joints']]
HIPS, L_UP, R_UP, L_LOW, R_LOW = (bones.index(n) for n in ('Hips', 'LeftUpLeg', 'RightUpLeg', 'LeftLeg', 'RightLeg'))
skin = np.zeros((len(pos), len(bones)))
np.add.at(skin, (np.arange(len(pos))[:, None], at['JOINTS_0'].astype(int)), at['WEIGHTS_0'])

# --- части: вершины на швах развёртки раздвоены, склеиваем по месту
weld = welded(rest)
part = labels(weld[faces], weld.max() + 1)[weld]
sizes = np.bincount(part[faces[:, 0]])
box = {p: (rest[part == p].min(0), rest[part == p].max(0)) for p in range(len(sizes))}


def by_size(n):
    found = [p for p in range(len(sizes)) if sizes[p] == n]
    assert len(found) == 1, f'часть из {n} граней: найдено {len(found)} — модель другая'
    return found[0]


main, head, l_glove, r_glove, trousers, beard = map(by_size, (15728, 4344, 3485, 3344, 2899, 1560))
flask = [by_size(n) for n in (612, 332, 286)]
callipers = [by_size(n) for n in (248, 200)]
holster = [by_size(n) for n in (520, 220)]
goggles = [by_size(n) for n in (563, 549)]

# --- 1. задние панели прочь
low = (part[faces[:, 0]] == main) & (rest[faces][:, :, 1].max(1) < WAIST)
strip = labels(weld[faces[low]], weld.max() + 1)[weld[faces[low][:, 0]]]
drop = np.zeros(len(faces), bool)
for s in np.unique(strip):
    f = np.flatnonzero(low)[strip == s]
    p = rest[faces[f]].reshape(-1, 3)
    if len(f) > 500 and p[:, 2].max() < 0:
        drop[f] = True
# их остаток под поясом (завязка лежит снаружи пояса — её не трогаем)
mid = rest[faces].mean(1)
hem = (part[faces[:, 0]] == main) & (rest[faces][:, :, 1].max(1) < 0.566) & (mid[:, 1] > 0.525) & (mid[:, 2] < -0.02) & (np.abs(mid[:, 0]) < 0.1)
drop |= hem & ~((np.abs(mid[:, 0]) < 0.035) & (mid[:, 2] < -0.069))
print('Снято граней сзади:', drop.sum())
faces = faces[~drop]
fpart = part[faces[:, 0]]

# штаны под фартуком — ближе к оси бедра
leg = np.flatnonzero(part == trousers)
v = slim(pos[leg], (0.061, 0.51, 0.002), (0.088, 0.283, 0.002))
v[:, 1] += 0.02 * step(0.50, 0.546, v[:, 1])    # верх — под пояс
pos[leg] = v
# завязка лежала на снятой панели — прижать к штанам
tie = np.flatnonzero((part != trousers) & (np.abs(rest[:, 0]) < 0.04) & (rest[:, 2] < -0.045) & (rest[:, 1] < 0.6) & (rest[:, 1] > 0.45))
pos[tie, 2] += 0.017 * np.clip((0.555 - rest[tie, 1]) / 0.08, 0, 1)


# --- 2. веса
def legs_to_hips(rows, keep):
    legs = [L_UP, R_UP, L_LOW, R_LOW]
    lost = skin[np.ix_(rows, legs)] * (1 - keep)[:, None]
    skin[np.ix_(rows, legs)] -= lost
    skin[rows, HIPS] += lost.sum(1)


rigid = {p: ON_BELT for p in flask + callipers + holster}
for p, (lo, hi) in box.items():
    rows = np.flatnonzero(part == p)
    if p in (head, beard, l_glove, r_glove) or hi[1] < 0.2 or lo[1] > 0.6:
        continue
    if p == trousers:
        legs_to_hips(rows, step(0.552, 0.515, rest[rows, 1]))
    elif p in rigid:
        side = L_UP if (lo + hi)[0] > 0 else R_UP
        skin[rows] = 0
        skin[rows, side], skin[rows, HIPS] = rigid[p], 1 - rigid[p]
    elif p == main:
        belt = rows[(rest[rows, 1] >= WAIST) & (rest[rows, 1] < 0.65)]
        legs_to_hips(belt, np.zeros(len(belt)))
        below = rows[(rest[rows, 1] < WAIST) & (np.abs(rest[rows, 0]) < 0.17)]
        skin[below] = hang(rest[below], bones)
    elif hi[1] < 0.6:
        skin[rows] = hang(rest[rows], bones)
    else:
        legs_to_hips(rows, np.zeros(len(rows)))
# завязка — на пояс
skin[tie] = 0
skin[tie, HIPS] = 1

order = np.argsort(-skin, 1)[:, :4]
top4 = np.take_along_axis(skin, order, 1)
at['JOINTS_0'] = np.where(top4 > 0, order, 0).astype(at['JOINTS_0'].dtype)
at['WEIGHTS_0'] = (top4 / top4.sum(1, keepdims=True)).astype(np.float32)
at['POSITION'] = pos.astype(np.float32)

# --- 3. карты
mat = doc['materials'][0]
pbr = mat['pbrMetallicRoughness']
color = picture(doc, data, pbr['baseColorTexture']['index'])
orm = picture(doc, data, pbr['metallicRoughnessTexture']['index'])
normal = picture(doc, data, mat['normalTexture']['index'])
face, bary = raster(at['TEXCOORD_0'], faces)
ys, xs = np.nonzero(face >= 0)
owner = face[ys, xs]
rgb = color[ys, xs]
place = (rest[faces[owner]] * bary[ys, xs][:, :, None]).sum(1)

# тон грани, сглаженный по соседям: лён или кожа, голая рука или краги
tone = np.stack([np.bincount(owner, rgb[:, i], len(faces)) for i in range(3)], 1) / np.maximum(np.bincount(owner, minlength=len(faces)), 1)[:, None]
wf = weld[faces]
for _ in range(6):
    n = np.bincount(wf.ravel(), minlength=weld.max() + 1)
    vert = np.stack([np.bincount(wf.ravel(), np.repeat(tone[:, i], 3), weld.max() + 1) for i in range(3)], 1) / np.maximum(n, 1)[:, None]
    tone = vert[wf].mean(1)
sat = 1 - tone.min(1) / np.maximum(tone.max(1), 1e-3)
height = rest[faces][:, :, 1].mean(1)
kind = np.full(len(faces), 'belt', object)
kind[height < 0.2] = 'boots'
kind[(fpart == main) | (np.isin(fpart, [by_size(468), by_size(414), by_size(367), by_size(459)]))] = 'apron'
kind[(fpart == main) & (height > 0.57) & (sat < 0.42)] = 'linen'
kind[np.isin(fpart, (l_glove, r_glove))] = 'gloves'
kind[np.isin(fpart, (l_glove, r_glove)) & (tone[:, 0] > 0.45)] = 'skin'
kind[fpart == trousers] = 'trousers'
kind[fpart == head] = 'skin'
kind[fpart == beard] = 'beard'
kind[np.isin(fpart, goggles)] = 'goggles'
kind[fpart == flask[0]] = 'glass'
print({k: int((kind == k).sum()) for k in ROUGH})

texel = kind[owner]
lab = to_lab(rgb)
# верх штанов — в тон низу: раньше его закрывали панели, Tripo закрасил его под фартук
t = texel == 'trousers'
h = place[:, 1]
sample = lab[t & (h < 0.25)]
mix = (step(0.23, 0.30, h) * t)[:, None]
top = lab[t & (h > 0.30)]
goal = sample.mean(0) + (lab - top.mean(0)) * [0.8, 0.25, 0.25]
lab = lab * (1 - mix) + goal * mix
# жёлтое пятно на предплечье
arm = np.flatnonzero((texel == 'skin') & (np.abs(place[:, 0]) > 0.14))
warm = lab[arm, 2] - lab[arm, 1]
bad = warm > np.median(warm) + 6
good = arm[~bad]
near = cKDTree(place[good]).query(place[arm[bad]], k=60)[1]
lab[arm[bad]] = lab[good][near].mean(1)
print('Пятно на руке, пикселей:', bad.sum())
color[ys, xs] = from_lab(lab)

metal = np.where(orm[ys, xs, 2] > 0.4, orm[ys, xs, 2], 0)
metal[np.isin(texel, ['skin', 'beard', 'linen', 'trousers', 'glass'])] = 0
rough = np.array([ROUGH[k] for k in kind], np.float32)[owner]
rough = rough + (orm[ys, xs, 1] - np.median(orm[ys, xs, 1])) * 0.6 - (lab[:, 0] - 30) / 100 * 0.12
rough = rough * (1 - metal) + METAL_ROUGH * metal
orm[ys, xs] = np.stack([np.ones_like(rough), np.clip(rough, 0.08, 1), metal], 1)
hole = ndimage.distance_transform_edt(face < 0, return_distances=False, return_indices=True)
color, orm = color[hole[0], hole[1]], orm[hole[0], hole[1]]

# --- 4. запись: скелет и узлы как были, вершины — только нужные
used = np.unique(faces)
remap = np.zeros(len(pos), int)
remap[used] = np.arange(len(used))
blob, views, accs = bytearray(), [], []


def add(raw, **extra):
    while len(blob) % 4:
        blob.append(0)
    views.append({'buffer': 0, 'byteOffset': len(blob), 'byteLength': len(raw), **extra})
    blob.extend(raw)
    return len(views) - 1


def add_accessor(arr, kind_, target=None, **extra):
    code = next(k for k, t in TYPES.items() if t == arr.dtype.type)
    accs.append({'bufferView': add(arr.tobytes(), **({'target': target} if target else {})), 'componentType': code,
                 'count': arr.size // WIDTH[kind_], 'type': kind_, **extra})
    return len(accs) - 1


shape = {'POSITION': 'VEC3', 'NORMAL': 'VEC3', 'TEXCOORD_0': 'VEC2', 'JOINTS_0': 'VEC4', 'WEIGHTS_0': 'VEC4'}
attributes = {k: add_accessor(a[used], shape[k], 34962, **({'min': a[used].min(0).tolist(), 'max': a[used].max(0).tolist()} if k == 'POSITION' else {}))
              for k, a in at.items()}
surface = np.array([MATERIAL.get(k, 'leather') for k in kind])
names = ['cloth', 'leather', 'skin', 'glass']
prims = [{'attributes': attributes, 'indices': add_accessor(remap[faces[surface == n]].astype(np.uint32).ravel(), 'SCALAR', 34963), 'material': i, 'mode': 4}
         for i, n in enumerate(names)]
binds = add_accessor(accessor(doc, data, doc['skins'][0]['inverseBindMatrices']), 'MAT4')
images = []
for name, arr in (('color', color), ('orm', orm), ('normal', normal)):
    buf = io.BytesIO()
    Image.fromarray((np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8)).save(buf, 'PNG', optimize=True)
    images.append({'name': name, 'mimeType': 'image/png', 'bufferView': add(buf.getvalue())})
doc.update(accessors=accs, bufferViews=views, buffers=[{'byteLength': len(blob)}], images=images, samplers=[{'magFilter': 9729, 'minFilter': 9987}],
           textures=[{'source': i, 'sampler': 0} for i in range(3)],
           materials=[{'name': n, 'pbrMetallicRoughness': {'baseColorTexture': {'index': 0}, 'metallicRoughnessTexture': {'index': 1}},
                       'normalTexture': {'index': 2}, 'doubleSided': n != 'skin'} for n in names])
doc['meshes'] = [{'name': 'glassblower', 'primitives': prims}]
doc['skins'][0]['inverseBindMatrices'] = binds
for node in doc['nodes']:
    if 'mesh' in node:
        node['name'] = 'glassblower'
text = json.dumps(doc, separators=(',', ':')).encode()
text += b' ' * (-len(text) % 4)
while len(blob) % 4:
    blob.append(0)
with open(dst, 'wb') as f:
    f.write(struct.pack('<4sII', b'glTF', 2, 28 + len(text) + len(blob)) + struct.pack('<I4s', len(text), b'JSON') + text)
    f.write(struct.pack('<I4s', len(blob), b'BIN\0') + blob)
print('Граней:', len(faces), 'вершин:', len(used), 'МБ:', round((len(blob) + len(text)) / 1e6, 1))
