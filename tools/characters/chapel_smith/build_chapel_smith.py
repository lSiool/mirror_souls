r"""Деревенский кузнец: модель Tripo с ригом -> модель для игры (docs/characters/npcs/chapel_smith.md).

  <python ComfyUI> -I -X utf8 tools/characters/chapel_smith/build_chapel_smith.py <tripo.glb> <выход.glb>

Скелет, развёртка и форма остаются от Tripo, правится только то, что мешает:
  1. Складка сзади под поясом: лоскут лежал поверх той же юбки, с рваным краем. Оба слоя прижаты к одной гладкой поверхности,
     нарисованный край убран с карт.
  2. Веса. Юбка и фартук были привязаны к кистям и летели за руками: ниже пояса — таз и бёдра, пояс — таз; ремни, нагрудник и
     заклёпки идут за курткой под ними, пряжка — одним куском. Штаны под фартуком поджаты: нужен зазор на ходу.
  3. Между усами и бородой щель, сквозь неё светлела изнанка шеи — закрыта изнутри тёмной заплаткой. Пройма куртки — тоже: внутри она пустая.
  4. Материалы: у Tripo шероховатость одна на всё, кожа блестела. Раздаём по частям; материалы — cloth, leather, hair, skin.

Оси glTF: x — его левая сторона, y — вверх, z — вперёд; рост 1. Части зовём числом граней (модель одна).
"""
import sys
from pathlib import Path

import numpy as np
from scipy import ndimage
from scipy.interpolate import RBFInterpolator
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra
from scipy.spatial import cKDTree

sys.path[:0] = [str(Path(__file__).resolve().parent), str(Path(__file__).resolve().parents[1] / 'rig')]
from cloth_fit import accessor, hang, labels, read, slim, step, welded  # noqa: E402
from tripo_glb import SIZE, from_lab, picture, raster, save, to_lab  # noqa: E402
from volume_bones import add as add_volume, add_root, read_binds  # noqa: E402
from arms import Pattern, Socket, in_hole  # noqa: E402

BELT = 0.553        # середина пояса: ниже — юбка и фартук, выше — куртка и нагрудник
ROUGH = {'trousers': 0.92, 'jerkin': 0.74, 'apron': 0.72, 'gloves': 0.68, 'boots': 0.68, 'belt': 0.66, 'skin': 0.62, 'hair': 0.86, 'eye': 0.25, 'rivet': 0.5}
MATERIAL = {'trousers': 'cloth', 'skin': 'skin', 'eye': 'skin', 'hair': 'hair', 'armpit': 'armpit'}     # остальное — leather

src, dst = sys.argv[1:3]
doc, data = read(src)
prim = doc['meshes'][0]['primitives'][0]
at = {k: accessor(doc, data, i) for k, i in prim['attributes'].items()}
faces = accessor(doc, data, prim['indices']).reshape(-1, 3).astype(int)
pos = at['POSITION'].astype(np.float64)
rest = pos.copy()
normals = at['NORMAL'].astype(np.float64)
bones = [doc['nodes'][i]['name'].split(':')[-1] for i in doc['skins'][0]['joints']]
HIPS, HEAD = bones.index('Hips'), bones.index('Head')
ARMS = np.array([any(s in b for s in ('Arm', 'Hand')) for b in bones])
LEGS = np.array(['Leg' in b or 'Foot' in b or 'Toe' in b for b in bones])
skin = np.zeros((len(pos), len(bones)))
np.add.at(skin, (np.arange(len(pos))[:, None], at['JOINTS_0'].astype(int)), at['WEIGHTS_0'])

# --- части: вершины на швах развёртки раздвоены, склеиваем по месту
weld = welded(np.round(rest, 5))
part = labels(weld[faces], weld.max() + 1)[weld]
fpart = part[faces[:, 0]]
sizes = np.bincount(fpart)
box = {p: (rest[part == p].min(0), rest[part == p].max(0)) for p in range(len(sizes))}


def by_size(n):
    found = [p for p in range(len(sizes)) if sizes[p] == n]
    assert len(found) == 1, f'часть из {n} граней: найдено {len(found)} — модель другая'
    return found[0]


main, apron, trousers, belt, panel = map(by_size, (28326, 5360, 1438, 1309, 776))
gloves = [by_size(n) for n in (2732, 2726)]
boots = [by_size(n) for n in (2512, 2507)]
straps = [by_size(n) for n in (857, 534, 254)]
ties = [by_size(n) for n in (537, 436, 274)]

# --- 1. складка сзади: радиус вокруг оси тела — гладкая функция угла и высоты
corner = rest[faces]
flat = np.cross(corner[:, 1] - corner[:, 0], corner[:, 2] - corner[:, 0])
flat /= np.linalg.norm(flat, axis=1)[:, None] + 1e-12
centre = corner.mean(1)


def polar(p):
    return np.stack([np.arctan2(p[:, 0], -p[:, 2]), p[:, 1]], 1), np.hypot(p[:, 0], p[:, 2])


def in_fold(q):
    """Место складки: угол (плюс — его левый бок) и высота."""
    return (q[:, 0] > -1.2) & (q[:, 0] < 0.8) & (q[:, 1] > 0.39) & (q[:, 1] < 0.545)


outward = (flat * np.stack([centre[:, 0], np.zeros(len(centre)), centre[:, 2]], 1)).sum(1) > 0
back = (fpart == apron) & (centre[:, 2] < -0.015) & (centre[:, 1] < 0.57) & (centre[:, 1] > 0.24)
outer = np.zeros(weld.max() + 1, bool)
outer[weld[faces[back & outward]]] = True
rows = np.flatnonzero((part == apron) & (rest[:, 2] < -0.015) & (rest[:, 1] < 0.57) & (rest[:, 1] > 0.24))
ang, rad = polar(rest[rows])
fold = in_fold(ang)
good = outer[weld[rows]] & ~fold & (np.abs(ang[:, 0]) < 1.3)
_, one = np.unique(weld[rows[good]], return_index=True)
smooth = RBFInterpolator(ang[good][one] * [0.12, 1], rad[good][one], smoothing=2e-4, neighbors=None, kernel='thin_plate_spline')
bent = rows[fold]
goal = smooth(ang[fold] * [0.12, 1])
near_edge = np.clip(np.minimum.reduce([ang[fold][:, 0] + 1.2, 0.8 - ang[fold][:, 0], (ang[fold][:, 1] - 0.39) * 8, (0.545 - ang[fold][:, 1]) * 8]) / 0.12, 0, 1)
lift = np.where(outer[weld[bent]], 0.0, -0.004)
new = rad[fold] * (1 - near_edge) + (goal + lift) * near_edge
pos[bent, 0], pos[bent, 2] = np.sin(ang[fold][:, 0]) * new, -np.cos(ang[fold][:, 0]) * new
print('Складка: вершин', len(bent), 'сдвиг до', round(float(np.abs(new - rad[fold]).max()) * 1750), 'мм')

# штаны под фартуком и юбкой — ближе к оси бедра (числа подобраны замером cloth_fit.py: ходьба, бег, разговор, удар)
leg = np.flatnonzero(part == trousers)
for amount, side in ((0.45, (-0.01, 0.03)), (0.3, (0.01, -0.03))):
    pos[leg] = slim(pos[leg], (0.075, 0.51, 0.0), (0.105, 0.283, 0.0), amount=amount, front=side)


# --- 2. карты и что из чего сделано
mat = doc['materials'][0]
pbr = mat['pbrMetallicRoughness']
color = picture(doc, data, pbr['baseColorTexture']['index'])
orm = picture(doc, data, pbr['metallicRoughnessTexture']['index'])
normal = picture(doc, data, mat['normalTexture']['index'])
face, bary = raster(at['TEXCOORD_0'], faces)
ys, xs = np.nonzero(face >= 0)
owner = face[ys, xs]
place = (rest[faces[owner]] * bary[ys, xs][:, :, None]).sum(1)
rgb = color[ys, xs]
lab = to_lab(rgb)

# тон вершины, сглаженный по соседям: кожа рук и лица или волосы и куртка
wf = weld[faces]
tone = np.stack([np.bincount(owner, lab[:, i], len(faces)) for i in range(3)], 1) / np.maximum(np.bincount(owner, minlength=len(faces)), 1)[:, None]
for _ in range(3):
    n = np.bincount(wf.ravel(), minlength=weld.max() + 1)
    vert = np.stack([np.bincount(wf.ravel(), np.repeat(tone[:, i], 3), weld.max() + 1) for i in range(3)], 1) / np.maximum(n, 1)[:, None]
    tone = vert[wf].mean(1)

# главная часть — голова с бородой, торс и руки одним куском. Делим по сетке: чьё начало ближе по рёбрам (смена цвета — «дальше»)
spot3 = np.zeros((weld.max() + 1, 3))
spot3[weld] = rest
spot = spot3
wm = wf[fpart == main]
edge = np.r_[wm[:, [0, 1]], wm[:, [1, 2]], wm[:, [2, 0]]]
far = (np.linalg.norm(spot[edge[:, 0]] - spot[edge[:, 1]], axis=1) + 1e-6) * (1 + np.linalg.norm((vert[edge[:, 0]] - vert[edge[:, 1]]) * [0.3, 1, 1], axis=1) / 4)
graph = coo_matrix((far, (edge[:, 0], edge[:, 1])), (len(spot), len(spot))).tocsr()
graph = graph.maximum(graph.T)
own = np.zeros(len(spot), bool)
own[wm] = True
side = np.abs(spot[:, 0])
starts = ((spot[:, 1] > 0.885) | (spot[:, 1] > 0.835) & (spot[:, 2] > 0.062) & (side < 0.035), (spot[:, 1] < 0.76) & (side < 0.085),
          (side > 0.165) & (spot[:, 1] < 0.74))
away = np.stack([dijkstra(graph, indices=np.flatnonzero(own & s), min_only=True) for s in starts])
IS_HEAD, IS_TORSO, IS_ARM = 0, 1, 2
body = np.where(own, away.argmin(0), -1)
away[:, ~own] = 0
fbody = np.where((fpart == main) & (body[wf].min(1) == body[wf].max(1)), body[wf[:, 0]], -1)
kind = np.full(len(faces), 'apron', object)
warm = tone[:, 2] > 12
kind[fpart == main] = 'jerkin'
kind[(fbody == IS_HEAD) & ((away[1] - away[0])[wf].mean(1) > 0.02)] = 'hair'
kind[(fpart == main) & warm] = 'skin'
kind[(fpart == apron) & outward & (tone[:, 1] < 9) & (centre[:, 1] < 0.56)] = 'jerkin'
kind[fpart == panel] = 'jerkin'
kind[np.isin(fpart, gloves)] = 'gloves'
kind[np.isin(fpart, boots)] = 'boots'
kind[fpart == trousers] = 'trousers'
kind[np.isin(fpart, straps + ties + [belt])] = 'belt'
for p, (lo, hi) in box.items():
    if p == main or sizes[p] > 200:
        continue
    if lo[1] > 0.88:
        kind[fpart == p] = 'eye' if hi[0] - lo[0] < 0.02 else 'hair'
    elif sizes[p] <= 60:
        kind[fpart == p] = 'rivet'
    else:
        kind[fpart == p] = 'skin'       # пальцы
print({k: int((kind == k).sum()) for k in ROUGH})
texel = kind[owner]


# --- 3. веса
def renorm(w):
    return w / w.sum(1, keepdims=True)


# куртка и грудь: у Tripo рука тянула за собой пол-спины. Плечо куртки поднимается за рукой, ниже подмышки она стоит на позвоночнике
joints = np.linalg.inv(accessor(doc, data, doc['skins'][0]['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1))[:, :3, 3]


def torso(p):
    w = np.zeros((len(p), len(bones)))
    chain = [bones.index(n) for n in ('Hips', 'Spine', 'Spine1', 'Spine2')]
    level = [joints[chain[1], 1] - 0.01, *((joints[chain[k], 1] + joints[chain[k + 1], 1]) / 2 for k in (1, 2)), joints[chain[3], 1] + 0.05]
    for k, bone in enumerate(chain):
        w[:, bone] = np.interp(p[:, 1], level, np.eye(4)[k])
    x, y = np.abs(p[:, 0]), p[:, 1]
    arm = 0.5 * step(0.095, 0.155, x) * step(0.70, 0.79, y)
    shoulder = 0.75 * step(0.03, 0.10, x) * step(0.70, 0.80, y) * (1 - arm)
    w *= (1 - arm - shoulder)[:, None]
    for side, sign in (('Left', 1), ('Right', -1)):
        here = p[:, 0] * sign > 0
        w[here, bones.index(side + 'Arm')] = arm[here]
        w[here, bones.index(side + 'Shoulder')] = shoulder[here]
    return w


final = skin.copy()
of = np.where(part == main, body[weld], -1)
r = np.flatnonzero((of == IS_TORSO) | (of == IS_HEAD))
k = step(-0.02, 0.02, (away[0] - away[1])[weld[r]])[:, None]       # шея — плавно от головы к торсу
final[r] = final[r] * (1 - k) + torso(rest[r]) * k
# лицо, усы и борода — одним куском с головой: у Tripo они тянулись за шеей, и ус заходил на нос
hairy = np.zeros(len(spot), bool)
hairy[wf[kind == 'hair']] = True
r = np.flatnonzero(of == IS_HEAD)
k = np.maximum(step(0.835, 0.865, rest[r, 1]), hairy[weld[r]] * step(-0.02, 0.01, rest[r, 2]))[:, None]
final[r] *= 1 - k
final[r, HEAD] += k[:, 0]
# руки сверху открыты: край ровняем, от него под куртку — подмышка (arms.py)
socket_skin, sockets = [], []
by_spot = np.zeros((len(spot3), len(bones)))
by_spot[weld] = final
for sign in (1, -1):
    shell = rest[(of == IS_TORSO) & (np.abs(rest[:, 0] * sign - 0.088) < 0.014)]
    mine = wf[(fbody == IS_ARM) & (centre[:, 0] * sign > 0)]
    socket = Socket(mine, spot3, shell)
    changed, by_spot[changed], under_arm = socket.weights(mine, spot3, by_spot, torso)
    sockets.append(socket)
    socket_skin.append(under_arm)
    spot3[socket.loop] = socket.edge
r = np.flatnonzero(of == IS_ARM)
final[r] = by_spot[weld[r]]
pos[r] = spot3[weld[r]]
# край проймы — за кожей, которая под ним; ниже подмышки куртка стоит
arm = np.flatnonzero(of == IS_ARM)
bare_at = np.r_[pos[arm], *(s.grid.reshape(-1, 3) for s in sockets)]
bare_skin = np.r_[final[arm], *socket_skin]
r = np.flatnonzero(of == IS_TORSO)
d, near = cKDTree(bare_at).query(rest[r], k=4)
k = (step(0.06, 0.02, d[:, 0]) * step(0.70, 0.745, rest[r, 1]) * step(0.06, 0.09, np.abs(rest[r, 0])))[:, None]
final[r] = final[r] * (1 - k) + bare_skin[near].mean(1) * k
# рука срослась с курткой у подмышки: эти грани тянулись клином — снимаем
seam = (fpart == main) & (body[wf] == IS_ARM).any(1) & (body[wf] == IS_TORSO).any(1)
print('Снято граней у подмышек:', int(seam.sum()))
for p, (lo, hi) in box.items():
    r = np.flatnonzero(part == p)
    if p in gloves or p in boots or lo[1] > 0.88 and hi[1] < 0.95 and hi[0] - lo[0] < 0.05:
        if p not in gloves and p not in boots:
            final[r] = 0
            final[r, HEAD] = 1
    elif p == belt:
        final[r] = 0
        final[r, HIPS] = 1
    elif p == trousers:
        k = step(0.552, 0.515, rest[r, 1])
        lost = (final[r] * LEGS) * (1 - k)[:, None]
        final[r] -= lost
        final[r, HIPS] += lost.sum(1)
    elif p in (apron, panel) or p in ties:
        low = hang(rest[r], bones, knee=1.0, corner=(0.42, 0.25), back=-0.03)
        up = torso(rest[r])
        k = step(BELT, BELT + 0.05, rest[r, 1])[:, None]
        final[r] = low * (1 - k) + up * k
    elif p in straps:
        final[r] = torso(rest[r])
        k = step(BELT + 0.03, BELT, rest[r, 1])[:, None]
        final[r] = final[r] * (1 - k)
        final[r, HIPS] += k[:, 0]
# пряжки: жёсткий кусок, веса — одни на всю
for p, spot in ((straps[0], (0.037, 0.688)), (straps[1], (-0.034, 0.692))):
    r = np.flatnonzero((part == p) & (np.hypot(rest[:, 0] - spot[0], rest[:, 1] - spot[1]) < 0.0215))
    final[r] = renorm(final[r].mean(0, keepdims=True))
    print('Пряжка: вершин', len(r))
# заклёпки — как вещь под ними
carrier = np.flatnonzero(np.isin(part, [apron, panel, belt, main] + ties + straps))
under = cKDTree(rest[carrier])
for p, (lo, hi) in box.items():
    if sizes[p] <= 60 and hi[1] < 0.88:
        near = carrier[under.query((lo + hi) / 2, k=6)[1]]
        final[part == p] = renorm(final[near].mean(0, keepdims=True))
skin = final

# обрывки срастания внутри проймы
seam |= (fpart == main) & (fbody != IS_ARM) & (np.abs(centre[:, 0]) > 0.08) & (in_hole(rest[faces].reshape(-1, 3)).reshape(-1, 3).min(1) < 0.9) & (body[wf] == IS_TORSO).any(1)
print('Обрывки в проймах сняты, всего граней:', int(seam.sum()))

# локти: предплечье в клипах повёрнуто к плечу до 120° — без промежуточных костей от локтя оставалась треть толщины
# и плечи: рука над головой — поворот до 110° на коротком месте
binds = read_binds(doc, data)
skin = np.concatenate([skin, *socket_skin])
where = np.concatenate([rest, *(s.grid.reshape(-1, 3) for s in sockets)])
for s in ('Left', 'Right'):
    binds, skin = add_root(doc, binds, skin, where, s + 'Shoulder', s + 'Arm', s + 'ForeArm', s + 'Hand', s + 'UpperArm')
for s in ('Left', 'Right'):
    binds, skin = add_volume(doc, binds, skin, where, s + 'Arm', s + 'ForeArm', s + 'Hand', s + 'LowerArm')
skin, *socket_skin = np.split(skin, np.cumsum([len(rest), *(s.deep.size for s in sockets)])[:-1])

order = np.argsort(-skin, 1)[:, :4]
top4 = np.take_along_axis(skin, order, 1)
at['JOINTS_0'] = np.where(top4 > 0, order, 0).astype(at['JOINTS_0'].dtype)
at['WEIGHTS_0'] = renorm(top4).astype(np.float32)
at['POSITION'] = pos.astype(np.float32)

# нормали там, где сдвинули: у складки — по гладкой поверхности
moved = pos[faces]
fresh = np.cross(moved[:, 1] - moved[:, 0], moved[:, 2] - moved[:, 0])
total = np.zeros((weld.max() + 1, 3))
np.add.at(total, weld[faces].ravel(), np.repeat(fresh, 3, 0))
leg_n = total[weld[leg]]
normals[leg] = leg_n / (np.linalg.norm(leg_n, axis=1)[:, None] + 1e-12)
e = 1e-3
q = ang[fold]
f0 = smooth(q * [0.12, 1])
da = (smooth((q + [e, 0]) * [0.12, 1]) - f0) / e
dy = (smooth((q + [0, e]) * [0.12, 1]) - f0) / e
s, c = np.sin(q[:, 0]), np.cos(q[:, 0])
ideal = np.stack([s - da / f0 * c, -dy, -c - da / f0 * s], 1)
ideal /= np.linalg.norm(ideal, axis=1)[:, None]
sign = np.where(outer[weld[bent]], 1.0, -1.0)[:, None]
mixed = normals[bent] * (1 - near_edge)[:, None] + ideal * sign * near_edge[:, None]
normals[bent] = mixed / np.linalg.norm(mixed, axis=1)[:, None]
at['NORMAL'] = normals.astype(np.float32)

# --- 4. правки карт
# внутренняя сторона рук у подмышки не докрашена (видна при поднятой руке) — в тон плеча
on_arm = (fbody[owner] == IS_ARM)
upper = np.flatnonzero(on_arm & (place[:, 1] > 0.57))
near = cKDTree(place[upper][::7]).query(place[upper], k=60, workers=-1)[1]
around = lab[upper][::7][near].mean(1)                # тон вокруг точки
fine = upper[(place[upper, 0] > 0) & (around[:, 0] > 40) & (around[:, 2] > 19) & (lab[upper, 0] > 30)]
pattern = Pattern(*(joints[bones.index('Left' + n)] for n in ('Arm', 'ForeArm', 'Hand')), place[fine], lab[fine])
bare = np.maximum(step(44, 34, around[:, 0]), step(21, 17, around[:, 2]))[:, None] * step(0.58, 0.61, place[upper, 1])[:, None]
lab[upper] += bare * (pattern(*pattern.where(place[upper])) - lab[upper])
normal[ys[upper], xs[upper]] += bare * 0.7 * (np.array([0.5, 0.5, 1.0]) - normal[ys[upper], xs[upper]])
print('Внутренняя сторона рук, пикселей:', int((bare > 0.3).sum()), 'образец:', len(fine))

# нарисованный край складки: цвет — от соседней кожи, рельеф — ровный
qa = polar(place)[0]
hem = (fpart[owner] == apron) & outward[owner] & (place[:, 2] < -0.015) & in_fold(qa)
normal[ys[hem], xs[hem]] = normal[ys[hem], xs[hem]] * 0.15 + np.array([0.5, 0.5, 1.0]) * 0.85
bad = np.zeros((SIZE, SIZE), np.float32)
stain = hem & (place[:, 1] < 0.538) & ((lab[:, 0] < 9) | (lab[:, 1] > 7))
bad[ys[stain], xs[stain]] = 1
soft = np.clip(ndimage.gaussian_filter(bad, 5) * 3, 0, 1)[ys, xs] * hem
clean = np.flatnonzero(hem & (soft < 0.02) & (lab[:, 0] > 14) & (lab[:, 0] < 30))
fix = np.flatnonzero(soft > 0)
patch = lab[clean][cKDTree(place[clean]).query(place[fix], k=60)[1]].mean(1)
lab[fix] = lab[fix] * (1 - soft[fix])[:, None] + patch * soft[fix][:, None]
print('Складка, пикселей:', int(hem.sum()), 'закрашено', len(fix))
color[ys, xs] = from_lab(lab)

rough = np.array([ROUGH[k] for k in kind], np.float32)[owner]
rough = rough + (orm[ys, xs, 1] - np.median(orm[ys, xs, 1])) * 0.6 - (lab[:, 0] - 25) / 100 * 0.1
metal = np.where(texel == 'rivet', 0.8, 0.0)
orm[ys, xs] = np.stack([np.ones_like(rough), np.clip(rough, 0.08, 1), metal], 1)
# место снятых граней — как пустое: иначе их цвет затекает на шов
hole = ndimage.distance_transform_edt((face < 0) | seam[face], return_distances=False, return_indices=True)
color, orm, normal = (m[hole[0], hole[1]] for m in (color, orm, normal))

# --- 5. закрытые дыры: за ртом — заплатка изнутри (весь цвет — одна тёмная точка рядом), под мышками — кожа со своей картой
def dark_dot(where, share):
    found = np.flatnonzero(where)
    return found[np.argsort(lab[found, 0])[int(len(found) * share)]]


def add_patch(points, quads, facing, weights, dot, name, uv=None):
    global at, faces, kind
    first = len(at['POSITION'])
    top = np.argsort(-weights, 1, kind='stable')[:, :4]
    part_w = np.take_along_axis(weights, top, 1)
    new = {'POSITION': points, 'NORMAL': facing, 'TEXCOORD_0': np.tile([(xs[dot] + 0.5) / SIZE, (ys[dot] + 0.5) / SIZE], (len(points), 1)) if uv is None else uv,
           'JOINTS_0': np.where(part_w > 0, top, 0), 'WEIGHTS_0': renorm(part_w)}
    at = {k: np.r_[a, new[k].astype(a.dtype)] for k, a in at.items()}
    faces = np.r_[faces, first + np.concatenate([quads[:, [0, 1, 2]], quads[:, [0, 2, 3]]])]
    kind = np.r_[kind, [name] * (2 * len(quads))]


original = len(faces)
mouth = np.array([[-0.030, 0.848, 0.030], [0.022, 0.848, 0.030], [0.022, 0.870, 0.030], [-0.030, 0.870, 0.030]])
add_patch(mouth, np.array([[0, 1, 2, 3]]), np.tile([0, 0, 1], (4, 1)), np.tile(np.eye(skin.shape[1])[HEAD], (4, 1)),
          dark_dot((texel == 'hair') & (np.abs(place[:, 0]) < 0.03) & (np.abs(place[:, 1] - 0.856) < 0.006) & (place[:, 2] > 0.03), 0.2), 'hair')

# подмышки: своя карта 512 × 256, по половине на руку
PIT = (128, 512)
pit_color = np.zeros((256, 512, 3), np.float32)
arm_texel = np.flatnonzero(on_arm & (place[:, 1] > 0.62))
arm_tree = cKDTree(place[arm_texel])
for half, socket in enumerate(sockets):
    first, shape = len(at['POSITION']), socket.deep.shape
    flat = socket.normals()
    # у края нормаль общая с рукой
    copies = [np.flatnonzero((weld == v) & (of == IS_ARM)) for v in socket.loop]
    joined = np.array([normals[c].mean(0) for c in copies])
    joined += flat[0, :-1] / (np.linalg.norm(flat[0, :-1], axis=1)[:, None] + 1e-12)
    joined /= np.linalg.norm(joined, axis=1)[:, None]
    for c, n in zip(copies, joined):
        at['NORMAL'][c] = n
    flat[0] = np.r_[joined, joined[:1]]
    flat /= np.linalg.norm(flat, axis=2)[:, :, None] + 1e-12
    u, v = np.meshgrid(np.linspace(1, PIT[1] - 1, shape[1]), half * PIT[0] + np.linspace(1, PIT[0] - 1, shape[0]))
    add_patch(socket.grid.reshape(-1, 3), socket.quads, flat.reshape(-1, 3), socket_skin[half], None, 'armpit',
              np.stack([u.ravel() / 512, v.ravel() / 256], 1))
    # веса края — один в один с рукой, иначе в движении по шву щель
    for key in ('JOINTS_0', 'WEIGHTS_0'):
        for i, c in enumerate(copies):
            at[key][c] = at[key][c[0]]
            at[key][first + i] = at[key][c[0]]
        at[key][first + len(copies)] = at[key][first]
    # цвет: продолжение рисунка руки, у края — точно её цвет, вглубь темнее и теплее
    row, col = np.meshgrid((np.arange(PIT[0]) + 0.5 - 1) / (PIT[0] - 2) * (shape[0] - 1), (np.arange(PIT[1]) + 0.5 - 1) / (PIT[1] - 2) * (shape[1] - 1), indexing='ij')
    spots = np.stack([ndimage.map_coordinates(socket.grid[:, :, i], [row, col], order=1, mode='nearest') for i in range(3)], -1)
    deep = np.clip(row / (shape[0] - 1), 0, 1)[..., None]
    pu, pv = pattern.where(spots.reshape(-1, 3))
    edge_u, edge_v = (np.tile(x, (PIT[0], 1)) for x in pattern.where(spots[0]))
    tone = pattern((edge_u - deep[..., 0] * 0.06).ravel(), edge_v.ravel()).reshape(*PIT, 3)
    actual = lab[arm_texel][arm_tree.query(spots[0], k=12)[1]].mean(1)
    tone += (actual - tone[0]) * (1 - step(0, 0.35, deep))
    wide = np.stack([ndimage.gaussian_filter1d(tone[:, :, i], 60, axis=1, mode='wrap') for i in range(3)], -1)
    tone += (wide - tone) * step(0.0, 0.3, deep) * 0.85
    tone += np.array([-15.0, 4.0, -3.0]) * step(0.1, 0.75, deep)
    pit_color[half * PIT[0]:(half + 1) * PIT[0]] = from_lab(tone.reshape(-1, 3)).reshape(*PIT, 3)
pit_orm = np.tile(np.array([1, 0.7, 0], np.float32), (256, 512, 1))
pit_normal = np.tile(np.array([0.5, 0.5, 1], np.float32), (256, 512, 1))

# --- 6. запись
keep = ~np.r_[seam, np.zeros(len(faces) - original, bool)]
faces, kind = faces[keep], kind[keep]
surface = np.array([MATERIAL.get(k, 'leather') for k in kind])
save(dst, doc, data, at, faces, surface, ['cloth', 'leather', 'hair', 'skin', 'armpit'], (('color', color), ('orm', orm), ('normal', normal)), 'chapel_smith',
     double=lambda n: True, binds=binds, own={'armpit': (('pit_color', pit_color), ('pit_orm', pit_orm), ('pit_normal', pit_normal))})
