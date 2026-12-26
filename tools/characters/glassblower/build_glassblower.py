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
import sys
from pathlib import Path

import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'rig'))
from cloth_fit import accessor, hang, labels, read, slim, step, welded  # noqa: E402
from tripo_glb import from_lab, picture, raster, save, to_lab  # noqa: E402

WAIST = 0.545       # ниже — полосы фартука и штанин, выше их закрывает пояс
ON_BELT = 0.25      # доля бедра у предметов на поясе

# шероховатость частей
ROUGH = {'linen': 0.93, 'trousers': 0.9, 'apron': 0.62, 'gloves': 0.58, 'boots': 0.55, 'belt': 0.52, 'skin': 0.62, 'beard': 0.85, 'goggles': 0.38,
         'glass': 0.12}
MATERIAL = {'linen': 'cloth', 'trousers': 'cloth', 'skin': 'skin', 'beard': 'skin', 'glass': 'glass'}     # остальное — leather
METAL_ROUGH = 0.4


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

# --- 4. запись
surface = np.array([MATERIAL.get(k, 'leather') for k in kind])
save(dst, doc, data, at, faces, surface, ['cloth', 'leather', 'skin', 'glass'], (('color', color), ('orm', orm), ('normal', normal)), 'glassblower')
