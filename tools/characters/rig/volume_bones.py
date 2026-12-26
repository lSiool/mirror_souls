"""Сустав держит объём: вспомогательные кости вместо галочки Blender «Preserve Volume» (в .glb и в Godot её нет).

Обычные веса складывают матрицы двух костей: повернулось предплечье вокруг своей оси на 120° — точки посередине сходятся к оси,
и локоть становится тонким, как фантик. Здесь между двумя костями встают промежуточные: каждая повёрнута на свою долю, соседние
отличаются мало, и сжиматься нечему. Поворот вокруг оси растянут по руке (lo…hi), сгиб остаётся у сустава (bend).
Позу им даёт world/common/keep_volume.gd, доли — в имени кости: Volume-<кость профиля>-<поворот, %>-<сгиб, %>.

Место на руке: 0 — начало первой кости, 1 — сустав, 2 — конец второй.
"""
import numpy as np

from cloth_fit import accessor, step

NAME = 'Volume-%s-%d-%d'


def along(p, a, e, h):
    """Место точки вдоль руки a → сустав e → h."""
    u = (p - a) @ (e - a) / ((e - a) @ (e - a))
    f = (p - e) @ (h - e) / ((h - e) @ (h - e))
    return np.where(f > 0, 1 + f, np.minimum(u, 1))


def grow(doc, binds, names, upper, lower, target, parts):
    """Дописать кости в скелет: parts — (доля поворота, доля сгиба). Возвращает binds и номера новых костей."""
    joints = doc['skins'][0]['joints']
    u, l = names.index(upper), names.index(lower)
    first = len(joints)
    for turn, bend in parts:
        node = {k: v for k, v in doc['nodes'][joints[l]].items() if k in ('translation', 'rotation', 'scale', 'matrix')}
        node['name'] = NAME % (target, round(100 * turn), round(100 * bend))
        doc['nodes'].append(node)
        doc['nodes'][joints[u]]['children'].append(len(doc['nodes']) - 1)
        joints.append(len(doc['nodes']) - 1)
    return np.r_[binds, np.repeat(binds[l][None], len(parts), 0)], list(range(first, len(joints)))


def bone_names(doc):
    return [doc['nodes'][i]['name'].split(':')[-1] for i in doc['skins'][0]['joints']]


def add(doc, binds, skin, pos, upper, lower, tip, target, lo=0.5, hi=1.3, bend=(0.75, 1.25), count=5):
    """Локоть: кости между upper и lower (имена в .glb), target — имя lower в профиле Godot. Доля — по месту на руке.
    Возвращает новые binds и веса (вершины × кости)."""
    names = bone_names(doc)
    u, l, t = (names.index(n) for n in (upper, lower, tip))
    a, e, h = (np.linalg.inv(binds[i])[:3, 3] for i in (u, l, t))
    marks = np.linspace(lo, hi, count + 2)[1:-1]
    binds, new = grow(doc, binds, names, upper, lower, target, [((m - lo) / (hi - lo), step(*bend, m)) for m in marks])
    skin = np.c_[skin, np.zeros((len(skin), count))]
    share = skin[:, u] + skin[:, l]
    x = np.clip((along(pos, a, e, h) - lo) / (hi - lo) * (count + 1), 0, count + 1)
    k = np.minimum(x.astype(int), count)
    row, chain = np.arange(len(skin)), np.array([u, *new, l])
    skin[:, [u, l]] = 0
    skin[row, chain[k]] += share * (1 - (x - k))
    skin[row, chain[k + 1]] += share * (x - k)
    return binds, skin


def add_root(doc, binds, skin, pos, upper, lower, below, tip, target, count=4):
    """Плечо: кости между ключицей (upper) и плечом (lower). Доля — сам вес плеча: где кожа и край одежды переходят от руки
    к торсу, вместо смеси «рука + торс» стоит кость, повёрнутая на эту долю. below, tip — предплечье и кисть.
    Вызывать до add() для локтя."""
    names = bone_names(doc)
    l = names.index(lower)
    binds, new = grow(doc, binds, names, upper, lower, target, [((i + 1) / (count + 1),) * 2 for i in range(count)])
    skin = np.c_[skin, np.zeros((len(skin), count))]
    b, t = names.index(below), names.index(tip)
    a, e, h = (np.linalg.inv(binds[i])[:3, 3] for i in (l, b, t))
    high = (along(pos, a, e, h) < 0.8) & (skin[:, l] + skin[:, b] > 1e-3)
    skin[high, l] += skin[high, b]              # предплечье здесь — крохи, а локоть add() раздаёт заново
    skin[high, b] = 0
    r = np.flatnonzero(high & (skin[:, l] < 0.9999))
    print(target, 'точек на костях плеча:', len(r))
    f = skin[r, l]
    x = f * (count + 1)
    k = np.minimum(x.astype(int), count)
    rest = skin[r]
    rest[:, l] = 0
    rest /= rest.sum(1, keepdims=True)
    chain = np.array([-1, *new, l])
    made = rest * np.where(k == 0, 1 - x, 0)[:, None]
    row = np.arange(len(r))
    inner = k > 0
    made[row[inner], chain[k[inner]]] += (1 - (x - k))[inner]
    made[row, chain[k + 1]] += x - k
    skin[r] = made
    return binds, skin


def read_binds(doc, data):
    return accessor(doc, data, doc['skins'][0]['inverseBindMatrices']).reshape(-1, 4, 4).transpose(0, 2, 1).astype(np.float64)
