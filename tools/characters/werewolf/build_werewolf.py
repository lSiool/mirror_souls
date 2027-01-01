r"""Оборотень: модель автора из Tripo без рига -> скелет под звериное тело, веса и .glb для игры.

  "$MS_BLENDER" -b --factory-startup --python tools/characters/werewolf/build_werewolf.py -- <выход.blend> [выход.glb]

Исходник — $MS_AI_ROOT/models_src/werewolf2/werewolf_tripo.glb. Mixamo ему не подходит: пятка у него высоко, и «лодыжку» авториг ставит в землю.
Имена костей — Mixamo (карта костей та же, что у всех), а стоят они по телу: UpLeg — бедро, Leg — голень до скакательного сустава,
Foot — плюсна до подушечек, ToeBase — пальцы лапы; Neck кончается у основания черепа. Сверх того — Jaw, EarLeft/EarRight и тряпка
на поясе Skirt_0_* (перед) и Skirt_1_* (зад): в клипах людей их нет, ими ведает игра.
Суставы ниже — с крупных видов с сеткой, дальше каждый сам встаёт в середину тела (лучами в стороны). Веса — тепловые, на сплошной
копии тела из вокселей: у самой модели сотни прядей и открытых краёв, на ней тепло не считается. Прядь, коготь и зуб — целиком на своём корне.
Оси Blender: -Y — морда, +X — его левая сторона, рост 1.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
import paths  # noqa: E402 — tools/paths.py

SRC = str(paths.AI / 'models_src' / 'werewolf2' / 'werewolf_tripo.glb')
P = 'mixamorig_'
SMOOTH, BIG, MOUTH = 6, 20.0, -0.177
HINGE, THROAT = (-0.1, 0.83), (50, 100)          # сустав челюсти (y, z); между этими углами от него горло сходит с челюсти на шею
VOXEL, ENCLOSED = 0.004, 23          # кубик; со скольких сторон из 26 закрыт тот, что внутри

MID = {'Hips': (0, 0.14, 0.56), 'Spine': (0, 0.15, 0.62), 'Spine1': (0, 0.14, 0.69), 'Spine2': (0, 0.11, 0.765), 'Neck': (0, 0.015, 0.855),
       'Head': (0, -0.085, 0.872), 'HeadTop_End': (0, -0.13, 0.95), 'Jaw': (0, -0.1, 0.83), 'Jaw_End': (0, -0.195, 0.762)}
L = {'Shoulder': (0.03, 0.05, 0.845), 'Arm': (0.155, 0.058, 0.83), 'ForeArm': (0.232, 0.11, 0.675), 'Hand': (0.279, 0.03, 0.503),
     'UpLeg': (0.09, 0.125, 0.53), 'Leg': (0.147, -0.03, 0.345), 'Foot': (0.12, 0.205, 0.222), 'ToeBase': (0.18, 0.12, 0.042), 'Toe_End': (0.197, 0.03, 0.018),
     'HandThumb1': (0.25, 0.01, 0.478), 'HandThumb2': (0.226, 0.0, 0.455), 'HandThumb3': (0.22, -0.004, 0.43), 'HandThumb4': (0.224, -0.008, 0.401),
     'HandIndex1': (0.278, -0.012, 0.432), 'HandIndex2': (0.287, -0.046, 0.405), 'HandIndex3': (0.272, -0.042, 0.378), 'HandIndex4': (0.235, -0.012, 0.365),
     'HandMiddle1': (0.29, 0.01, 0.425), 'HandMiddle2': (0.3, 0.002, 0.398), 'HandMiddle3': (0.278, 0.02, 0.38), 'HandMiddle4': (0.229, 0.036, 0.391),
     'HandRing1': (0.3, 0.036, 0.425), 'HandRing2': (0.302, 0.052, 0.4), 'HandRing3': (0.278, 0.06, 0.394), 'HandRing4': (0.247, 0.055, 0.409),
     'Ear': (0.055, -0.135, 0.905), 'Ear_End': (0.07, -0.14, 0.985)}
CLOTH = {'Skirt_0': [(0, 0.005, 0.555), (0, 0.0, 0.47), (0, 0.005, 0.39), (0.005, 0.01, 0.3)],
         'Skirt_1': [(0, 0.235, 0.575), (0, 0.235, 0.49), (0, 0.222, 0.4), (0, 0.215, 0.31)]}
CHAINS = [('Hips', 'Spine', 'Spine1', 'Spine2', 'Neck', 'Head', 'HeadTop_End'), ('Head', 'Jaw', 'Jaw_End')]
SIDE = [('Spine2', 'Shoulder', 'Arm', 'ForeArm', 'Hand'), ('Hips', 'UpLeg', 'Leg', 'Foot', 'ToeBase', 'Toe_End'), ('Head', 'Ear', 'Ear_End'),
        *[('Hand', *[f'Hand{f}{i}' for i in (1, 2, 3, 4)]) for f in ('Middle', 'Index', 'Ring', 'Thumb')]]
# В середину тела встают: сустав -> до какой толщины искать стенку, м. Плечо и бедро — внутри туловища, там середины нет.
CENTRE = {'ForeArm': 0.09, 'Hand': 0.06, 'Leg': 0.1, 'Foot': 0.08, 'ToeBase': 0.06, 'HandThumb2': 0.03, 'HandThumb3': 0.03,
          **{f'Hand{f}{i}': 0.025 for f in ('Index', 'Middle', 'Ring') for i in (2, 3)}}


def load():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    body = next(o for o in bpy.data.objects if o.type == 'MESH')
    body.data.transform(body.matrix_world)
    body.parent = None
    body.matrix_world.identity()
    for o in list(bpy.data.objects):
        if o != body:
            bpy.data.objects.remove(o)
    body.name = body.data.name = 'Werewolf'
    for m in body.data.materials:                      # шерсть, кожа и холст — матовые: у Tripo блестят как мокрые
        for n in m.node_tree.nodes:
            if n.type == 'BSDF_PRINCIPLED':
                for name, value in (('Metallic', 0.0), ('Roughness', 0.9)):
                    for link in list(n.inputs[name].links):
                        m.node_tree.links.remove(link)
                    print('МАТЕРИАЛ', name, 'было', round(n.inputs[name].default_value, 2))
                    n.inputs[name].default_value = value
    return body


def islands(mesh):
    """Части сетки, сшитой по месту: номер части у каждой вершины и размеры."""
    at = np.array([v.co for v in mesh.vertices])
    _, same = np.unique(at.round(5), axis=0, return_inverse=True)
    same = same.ravel()
    root = np.arange(same.max() + 1)

    def find(i):
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i
    for e in mesh.edges:
        a, b = find(same[e.vertices[0]]), find(same[e.vertices[1]])
        if a != b:
            root[a] = b
    part = np.array([find(i) for i in same])
    _, part, size = np.unique(part, return_inverse=True, return_counts=True)
    return at, same, part.ravel(), size


def walled(grid, way):
    """Закрыт ли кубик стенкой, если смотреть из него в сторону way."""
    axis = next(k for k in range(3) if way[k])
    got = np.zeros_like(grid)
    n = grid.shape[axis]
    a, b = np.moveaxis(got, axis, 0), np.moveaxis(grid, axis, 0)
    rest = [-way[k] for k in range(3) if k != axis]
    for i in range(n - 2, -1, -1) if way[axis] > 0 else range(1, n):
        a[i] = np.roll(a[i + way[axis]] | b[i + way[axis]], rest, (0, 1))
    return got


def solid(body, keep):
    """Сплошная копия тела: поверхность -> кубики; внутри — те, что закрыты стенкой почти со всех сторон (дыры и открытые края не мешают)."""
    me = body.data
    me.calc_loop_triangles()
    at = np.array([v.co for v in me.vertices])
    tri = np.array([t.vertices for t in me.loop_triangles])
    a, b, c = (at[tri[keep[tri[:, 0]]][:, k]] for k in range(3))
    dots = []
    steps = np.ceil(np.maximum.reduce([np.linalg.norm(b - a, axis=1), np.linalg.norm(c - a, axis=1), np.linalg.norm(c - b, axis=1)]) / (VOXEL * 0.6)).astype(int) + 1
    for n in np.unique(steps):
        u, v = np.meshgrid(np.arange(n + 1) / n, np.arange(n + 1) / n)
        u, v = u[u + v <= 1.0001], v[u + v <= 1.0001]
        s = steps == n
        dots.append((a[s][:, None] + (b - a)[s][:, None] * u[None, :, None] + (c - a)[s][:, None] * v[None, :, None]).reshape(-1, 3))
    dots = np.concatenate(dots)
    low = at.min(0) - VOXEL * 4
    grid = np.zeros(((at.max(0) - low) / VOXEL).astype(int) + 5, bool)
    grid[tuple(((dots - low) / VOXEL).astype(int).T)] = True
    sides = [(x, y, z) for x in (-1, 0, 1) for y in (-1, 0, 1) for z in (-1, 0, 1) if x or y or z]
    full = grid | (sum(walled(grid, s).astype(np.int8) for s in sides) >= ENCLOSED)
    print('ОБЪЁМ', round(full.sum() * VOXEL ** 3, 4), 'стенка', round(grid.sum() * VOXEL ** 3, 4))
    corners, faces = {}, []
    for axis in range(3):
        for s in (1, -1):
            side = full & ~np.roll(full, -s, axis)
            u, v = [(1, 2), (2, 0), (0, 1)][axis]
            for q in np.argwhere(side):
                loop = []
                for du, dv in ((0, 0), (1, 0), (1, 1), (0, 1))[::s]:
                    w = q.copy()
                    w[axis] += s > 0
                    w[u] += du
                    w[v] += dv
                    loop.append(corners.setdefault(tuple(w), len(corners)))
                faces.append(loop)
    me = bpy.data.meshes.new('Solid')
    me.from_pydata((np.array(list(corners)) * VOXEL + low).tolist(), [], faces)
    o = bpy.data.objects.new('Solid', me)
    bpy.context.scene.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    m = o.modifiers.new('r', 'REMESH')
    m.mode, m.voxel_size = 'VOXEL', VOXEL * 1.5
    m = o.modifiers.new('s', 'SMOOTH')
    m.factor, m.iterations = 0.5, 4
    for n in ('r', 's'):
        bpy.ops.object.modifier_apply(modifier=n)
    _, _, part, size = islands(o.data)                 # крошки отдельно от тела теплу мешают
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in np.flatnonzero(part != size.argmax())], context='VERTS')
    bm.to_mesh(o.data)
    bm.free()
    return o


def centred(tree, p, along, limit):
    """Точка — в середину тела поперёк кости: лучи в обе стороны, середина между стенками."""
    p, along = Vector(p), Vector(along).normalized()
    a = along.orthogonal().normalized()
    b = along.cross(a)
    for _ in range(8):
        mids = []
        for k in range(12):
            d = a * math.cos(math.pi * k / 12) + b * math.sin(math.pi * k / 12)
            hit = [tree.ray_cast(p, s * d, limit)[0] for s in (1, -1)]
            if all(hit):
                mids.append((hit[0] + hit[1]) / 2)
        if len(mids) < 6:
            break
        p = p.lerp(sum(mids, Vector()) / len(mids), 0.7)
    return p


def joints(tree):
    at = {n: Vector(p) for n, p in MID.items()}
    for side, s in (('Left', 1), ('Right', -1)):
        guess = {n: Vector((p[0] * s, p[1], p[2])) for n, p in L.items()}
        for chain in SIDE:
            for i, n in enumerate(chain):
                if i and n in CENTRE:
                    a, b = guess[n] - guess[chain[i - 1]], guess[chain[i + 1]] - guess[n] if i + 1 < len(chain) else Vector()
                    if not b.length:
                        b = guess['HandMiddle1'] - guess['Hand']
                    guess[n] = centred(tree, guess[n], a.normalized() + b.normalized(), CENTRE[n])
        for n, p in guess.items():
            at[('Ear' + side + n[3:]) if n.startswith('Ear') else side + n] = p
    return at


def skeleton(at):
    data = bpy.data.armatures.new('Werewolf_Rig')
    rig = bpy.data.objects.new('Werewolf_Rig', data)
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    bones = data.edit_bones
    chains = [list(c) for c in CHAINS]
    for side in ('Left', 'Right'):
        for c in SIDE:
            chains.append([n if n in MID else ('Ear' + side + n[3:]) if n.startswith('Ear') else side + n for n in c])
    for c in chains:
        for i, n in enumerate(c[:-1]):
            if n in bones:
                continue
            b = bones.new(n)
            b.head, b.tail = at[n], at[c[i + 1]]
            if i:
                b.parent = bones[c[i - 1]]
    for side in ('Left', 'Right'):
        bones[side + 'Hand'].parent = bones[side + 'ForeArm']
    for name, line in CLOTH.items():
        for i in range(3):
            b = bones.new(f'{name}_{i}')
            b.head, b.tail = line[i], line[i + 1]
            b.parent = bones[f'{name}_{i - 1}'] if i else bones['Hips']
    for b in bones:
        # ось сгиба X — поперёк тела: колено, локоть и челюсть гнутся вокруг неё
        b.align_roll(Vector((0, -1, 0)) if abs((b.tail - b.head).normalized().y) < 0.9 else Vector((0, 0, 1)))
        if not b.name.startswith(('Skirt', 'Jaw', 'Ear')):
            b.name = P + b.name
    bpy.ops.object.mode_set(mode='OBJECT')
    data.display_type = 'STICK'
    return rig


def smooth(x, a, b):
    k = np.clip((x - a) / (b - a), 0, 1)
    return k * k * (3 - 2 * k)


def heat(block, rig):
    """Веса сплошной копии: тепло от костей. Челюсть и тряпки — не отсюда."""
    for b in rig.data.bones:
        b.use_deform = not b.name.startswith(('Jaw', 'Skirt'))
    bpy.ops.object.select_all(action='DESELECT')
    block.select_set(True)
    rig.select_set(True)
    bpy.context.view_layer.objects.active = rig
    big = Matrix.Scale(BIG, 4)                     # на модели ростом 1 тепло не сходится: считаем на увеличенной
    block.data.transform(big)
    rig.data.transform(big)
    bpy.ops.object.parent_set(type='ARMATURE_AUTO')
    block.data.transform(big.inverted())
    rig.data.transform(big.inverted())
    for b in rig.data.bones:
        b.use_deform = True
    names = [b.name for b in rig.data.bones]
    col = {g.index: names.index(g.name) for g in block.vertex_groups}
    w = np.zeros((len(block.data.vertices), len(names)))
    for v in block.data.vertices:
        for g in v.groups:
            w[v.index, col[g.group]] = g.weight
    empty = w.sum(1) < 1e-4
    print('ТЕПЛО без весов', int(empty.sum()), 'из', len(w))
    return names, w, ~empty


def jaw_share(p):
    """Доля нижней челюсти: ниже щели рта, по щеке и горлу — веером вокруг сустава под ухом (иначе челюсть складывается у угла рта и уходит в горло)."""
    y, z = p[:, 1], p[:, 2]
    line = np.array([(-0.09, 0.84), (-0.120, 0.826), (-0.146, 0.812), (-0.172, 0.797), (-0.2, 0.775), (-0.206, 0.735)])
    best, sign = np.full(len(p), 9.0), np.ones(len(p))
    for a, b in zip(line[:-1], line[1:]):
        d = b - a
        k = np.clip(((y - a[0]) * d[0] + (z - a[1]) * d[1]) / (d @ d), 0, 1)
        away = np.hypot(y - a[0] - k * d[0], z - a[1] - k * d[1])
        side = np.sign((z - a[1]) * d[0] - (y - a[0]) * d[1])
        near = away < best
        best[near], sign[near] = away[near], side[near]
    far = best * sign                                  # больше нуля — под щелью
    soft = 0.0015 + 0.018 * smooth(y, -0.178, -0.145)  # у зубов — резко, по щеке — мягко
    low = smooth(far, -soft, soft)
    turn = np.degrees(np.arctan2(HINGE[1] - z, HINGE[0] - y))  # 0 — вперёд от сустава, 90 — вниз
    return low * (1 - smooth(turn, *THROAT)) * (1 - smooth(np.abs(p[:, 0]), 0.045, 0.075)) * smooth(z, 0.7, 0.74) * (1 - smooth(y, -0.1, -0.07))


def flap(at, same, edges, seed, ceiling):
    """Висячая тряпка: от кончика вверх по рёбрам, пока не дойдём до пояса."""
    ok = ceiling(at)
    count = same.max() + 1
    good, hit = np.zeros(count, bool), np.zeros(count, bool)
    good[same[ok]] = True
    hit[same[seed(at) & ok]] = True
    e = same[edges]
    e = e[good[e].all(1)]
    while True:
        grow = hit.copy()
        grow[e[hit[e[:, 0]], 1]] = True
        grow[e[hit[e[:, 1]], 0]] = True
        if (grow == hit).all():
            return hit[same]
        hit = grow


def bind(body, block, rig, at, same, part, size):
    names, heatw, good = heat(block, rig)
    spots = np.array([v.co for v in block.data.vertices])
    tree = KDTree(int(good.sum()))
    index = np.flatnonzero(good)
    for i in index:
        tree.insert(spots[i], i)
    tree.balance()
    w = np.zeros((len(at), len(names)))
    for i, p in enumerate(at):
        for _, j, d in tree.find_n(p, 4):
            w[i] += heatw[j] / (d + 1e-4)
    w /= w.sum(1, keepdims=True)
    edges = np.array([e.vertices for e in body.data.edges])
    main = part == size.argmax()
    # Челюсть — из головы и шеи
    col = {n: k for k, n in enumerate(names)}
    low = jaw_share(at)
    skull = (1 - smooth(at[:, 1], -0.1, -0.03)) * smooth(at[:, 2], 0.79, 0.83) * (1 - smooth(np.abs(at[:, 0]), 0.085, 0.11))  # череп твёрдый: иначе лицо тянется за шеей и глаз съезжает из глазницы
    w *= (1 - skull)[:, None]
    w[:, col[P + 'Head']] += skull
    mouth = at[:, 1] < MOUTH                            # впереди угла рта верх и низ не соединены: что растёт от подбородка — челюсть
    chin = flap(at, same, edges, lambda p: (p[:, 2] < 0.765) & (p[:, 1] < -0.18), lambda p: (p[:, 1] < MOUTH) & (p[:, 2] < 0.83) & (np.abs(p[:, 0]) < 0.05)) & main
    print('ЧЕЛЮСТЬ', int(chin.sum()), 'z до', at[chin][:, 2].max().round(3), 'морда', int((mouth & main & ~chin).sum()))
    low = np.where(mouth, chin.astype(float), low)
    w[mouth] = np.eye(len(names))[col[P + 'Head']]
    w *= (1 - low)[:, None]
    w[:, col['Jaw']] += low
    # Тряпка на поясе: своя цепочка, сверху — таз
    for name, seed, ceiling in (('Skirt_0', lambda p: (np.abs(p[:, 0]) < 0.03) & (p[:, 2] < 0.34) & (p[:, 1] < 0.06), lambda p: (p[:, 2] < 0.535) & (np.abs(p[:, 0]) < 0.075) & (p[:, 1] < 0.06)),
                                ('Skirt_1', lambda p: (np.abs(p[:, 0]) < 0.06) & (p[:, 2] < 0.36) & (p[:, 1] > 0.18), lambda p: (p[:, 2] < 0.56) & (np.abs(p[:, 0]) < 0.11) & (p[:, 1] > 0.17))):
        cloth = flap(at, same, edges, seed, ceiling) & main
        z = at[cloth][:, 2]
        line = [q[2] for q in CLOTH[name]]
        print('ТРЯПКА', name, int(cloth.sum()), 'x', at[cloth][:, 0].min().round(3), at[cloth][:, 0].max().round(3), 'z', z.min().round(3), z.max().round(3))
        own = np.zeros((int(cloth.sum()), len(names)))
        down = [1 - smooth(z, line[k] - 0.035, line[k] + 0.02) for k in range(3)]
        own[:, col[P + 'Hips']] = 1 - down[0]
        for k in range(3):
            own[:, col[f'{name}_{k}']] = down[k] * (1 - (down[k + 1] if k < 2 else 0))
        w[cloth] = own
    # Сгладить по сетке: шов развёртки — одна точка
    count = same.max() + 1
    welded = np.zeros((count, len(names)))
    np.add.at(welded, same, w)
    welded /= np.bincount(same, minlength=count)[:, None]
    e = np.unique(np.sort(same[edges[main[edges[:, 0]]]], axis=1), axis=0)
    e = e[e[:, 0] != e[:, 1]]
    degree = np.bincount(e.ravel(), minlength=count)[:, None]
    hold = np.zeros(count)
    hold[same] = np.where(at[:, 1] < MOUTH + 0.003, 1.0, 0.0)              # губы и зубы не смешивать
    for _ in range(SMOOTH):
        s = np.zeros_like(welded)
        np.add.at(s, e[:, 0], welded[e[:, 1]])
        np.add.at(s, e[:, 1], welded[e[:, 0]])
        k = 0.5 * (degree[:, 0] > 0) * (1 - hold)
        welded = welded * (1 - k)[:, None] + s / np.maximum(degree, 1) * k[:, None]
    w = welded[same]
    # Прядь, коготь, зуб — целиком на корне: там, где часть ближе всего к телу
    roots = KDTree(int(main.sum()))
    for i in np.flatnonzero(main):
        roots.insert(at[i], i)
    roots.balance()
    order = np.argsort(part, kind='stable')
    for group in np.split(order, np.flatnonzero(np.diff(part[order])) + 1):
        if main[group[0]]:
            continue
        near = min(((roots.find(at[i])[2], i) for i in group), key=lambda t: t[0])[1]
        jaw = jaw_share(at[group].mean(0)[None])[0] if at[group][:, 1].mean() < -0.165 and len(group) else None
        share = w[roots.find(at[near])[1]].copy()
        if jaw is not None:
            share[:] = 0
            share[col['Jaw' if jaw > 0.5 else P + 'Head']] = 1
        w[group] = share
    top = np.sort(w, axis=1)[:, -4][:, None]
    w = np.where((w >= top) & (w > 0.004), w, 0)
    w /= w.sum(1, keepdims=True)
    jaw = w[:, col['Jaw']] > 0.01
    print('НА ЧЕЛЮСТИ', int(jaw.sum()), 'y', at[jaw][:, 1].min().round(3), at[jaw][:, 1].max().round(3), 'z', at[jaw][:, 2].min().round(3), at[jaw][:, 2].max().round(3))
    body.vertex_groups.clear()
    for k, n in enumerate(names):
        g = body.vertex_groups.new(name=n)
        for i in np.flatnonzero(w[:, k]):
            g.add([int(i)], float(w[i, k]), 'REPLACE')
    body.parent = rig
    body.modifiers.new('Armature', 'ARMATURE').object = rig
    return w


if __name__ == '__main__':
    args = sys.argv[sys.argv.index('--') + 1:]
    body = load()
    at, same, part, size = islands(body.data)
    main = size[part] > 60
    block = solid(body, main)
    print('ТЕЛО', len(at), 'частей', len(size), 'сплошная копия', len(block.data.vertices))
    tree = BVHTree.FromObject(block, bpy.context.evaluated_depsgraph_get())
    spots = joints(tree)
    for n in ('ForeArm', 'Hand', 'Leg', 'Foot', 'ToeBase'):
        print('СУСТАВ', n, [round(x, 3) for x in spots['Left' + n]], [round(x, 3) for x in spots['Right' + n]])
    rig = skeleton(spots)
    bind(body, block, rig, at, same, part, size)
    bpy.data.objects.remove(block)
    bpy.ops.wm.save_as_mainfile(filepath=args[0])
    if len(args) > 1:
        bpy.ops.object.select_all(action='SELECT')
        bpy.ops.export_scene.gltf(filepath=args[1], export_format='GLB', use_selection=True, export_animations=False, export_yup=True)
