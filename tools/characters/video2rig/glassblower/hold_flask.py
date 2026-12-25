"""Склянка и тряпка в руках (движения «протирает склянку»): склянка не входит в лицо, рука и тряпка — поверх стекла.

  "$MS_BLENDER" -b <сцена с движением.blend> --python hold_flask.py -- <проект>/rig/rig.json <выход.blend>

Сцена — wipe.blend после import_motion.py (24 к/с). Что делает:
1. предметы привязываются к кистям по стартовой позе;
2. левая рука отводит склянку от лица, пока зазор меньше FACE; правая ходит по поверхности стекла (зазор — толщина тряпки);
   сдвиги сглажены по времени, поворот кистей не меняется, локоть остаётся в своей плоскости;
3. тряпка — ткань, зажатая в кулаке: ложится на склянку и кисти сама.
"""
import json
import math
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

rig, out = sys.argv[sys.argv.index('--') + 1:][:2]
FACE = 0.03                                     # от стекла до лица, м
PAD = 0.012                                     # от стекла до перчатки: тряпка
R_BODY, R_NECK = 0.056, 0.022
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
body = max((o for o in bpy.data.objects if o.type == 'MESH' and o.find_armature()), key=lambda o: len(o.data.vertices))
bone = lambda n: next(b for b in arm.pose.bones if b.name.endswith('_' + n) or b.name == n)
act = arm.animation_data.action
arm.animation_data.action = None
for n, m in json.load(open(rig))['start_pose'].items():
    arm.pose.bones[n].matrix_basis = Matrix(m)
bpy.context.view_layer.update()
for hand, names in (('LeftHand', ('Flask', 'FlaskNeck', 'FlaskLip')), ('RightHand', ('Rag', 'RagCloth'))):
    for n in names:
        o = bpy.data.objects[n]
        w = o.matrix_world.copy()
        c = o.constraints.new('CHILD_OF')
        c.target, c.subtarget = arm, bone(hand).name
        c.inverse_matrix = (arm.matrix_world @ bone(hand).matrix).inverted()
        o.matrix_world = w
arm.animation_data.action = act
arm.animation_data.action_slot = act.slots[0]
F0, F1 = (int(round(x)) for x in act.frame_range)
FR = range(F0, F1 + 1)


def verts_of(test, limit=0.5):
    ids = {g.index for g in body.vertex_groups if test(g.name.split('_')[-1])}
    return [v.index for v in body.data.vertices if sum(g.weight for g in v.groups if g.group in ids) > limit]


HEAD = set(verts_of(lambda n: n == 'Head'))
HEAD_F = [p.vertices[:] for p in body.data.polygons if all(v in HEAD for v in p.vertices)]
# край вырезанной головы (шея): там «внутри или снаружи» по нормали не определить
EDGE = {}
for q in HEAD_F:
    for i in range(len(q)):
        k = tuple(sorted((q[i], q[i - 1])))
        EDGE[k] = EDGE.get(k, 0) + 1
EDGE = {v for k, n in EDGE.items() if n == 1 for v in k}
RIM = {i for i, q in enumerate(HEAD_F) if any(v in EDGE for v in q)}
RIGHT = verts_of(lambda n: n.startswith('RightHand'))


def points(name, dg):
    o = bpy.data.objects[name].evaluated_get(dg)
    return np.array([o.matrix_world @ v.co for v in o.data.vertices])


def state(f):
    sc.frame_set(f)
    dg = bpy.context.evaluated_depsgraph_get()
    e = body.evaluated_get(dg)
    co = [e.matrix_world @ v.co for v in e.data.vertices]
    flask = np.concatenate([points(n, dg) for n in ('Flask', 'FlaskNeck', 'FlaskLip')])
    c, lip = points('Flask', dg).mean(0), points('FlaskLip', dg).mean(0)
    return co, flask, c, lip, points('Rag', dg)


def smooth(x, wide, sigma):
    """Сдвиг начинается заранее и нигде не меньше нужного."""
    x = np.asarray(x, float)
    pad = np.concatenate([x[-31:-1], x, x[1:31]])      # клип замкнут (close_ends.py): последний кадр = первый
    if wide:
        pad = np.array([pad[max(0, i - wide):i + wide + 1].max(0) for i in range(len(pad))])
    k = np.exp(-0.5 * (np.arange(-20, 21) / sigma) ** 2)
    k /= k.sum()
    f = lambda a: np.convolve(a, k, mode='same')
    pad = f(pad) if pad.ndim == 1 else np.stack([f(pad[:, i]) for i in range(pad.shape[1])], 1)
    return pad[30:-30]


def move_hand(side, f, off):
    """Кисть сдвинута на off (мир), плечо и предплечье дотягиваются."""
    if off.length < 1e-5:
        return
    up, fo, ha = (bone(side + n) for n in ('Arm', 'ForeArm', 'Hand'))
    keep = ha.matrix.copy()
    off = arm.matrix_world.to_3x3().inverted() @ off
    s, e, w = up.head.copy(), fo.head.copy(), ha.head.copy()
    a, b = (e - s).length, (w - e).length
    t = w + off
    d = t - s
    n = min(max(d.length, abs(a - b) * 1.02), (a + b) * 0.995)
    t = s + d.normalized() * n
    x = (a * a - b * b + n * n) / (2 * n)
    pole = (e - s) - (e - s).project(d)
    e2 = s + d.normalized() * x + pole.normalized() * math.sqrt(max(a * a - x * x, 0))
    for pb, old, new, at in ((up, e - s, e2 - s, s), (fo, None, t - e2, e2)):
        if old is None:
            old = ha.head - fo.head
        q = old.rotation_difference(new).to_matrix()
        m = (q @ pb.matrix.to_3x3()).to_4x4()
        m.translation = at
        pb.matrix = m
        bpy.context.view_layer.update()
    keep.translation = t
    ha.matrix = keep
    bpy.context.view_layer.update()
    for pb in (up, fo, ha):
        pb.keyframe_insert('rotation_quaternion', frame=f)


# 1. склянка и лицо
for turn in range(4):
    need, way = [], []
    for f in FR:
        co, flask, c, lip, rag = state(f)
        tree = BVHTree.FromPolygons(co, HEAD_F)
        low, spot = 9, None
        for p in flask[::2]:
            p = Vector(p)
            h, n, i, d = tree.find_nearest(p)
            s = d if (p - h).dot(n) > 0 or i in RIM or d > 0.08 else -d
            if s < low:
                low, spot = s, (f, [round(x, 3) for x in p - Vector(c)], [round(x, 3) for x in h])
        head = np.mean([co[i] for i in HEAD], 0)
        v = c - head
        v[2] *= 0.3
        need.append(max(FACE - low, 0))
        if need[-1] == max(need):
            worst = spot
        way.append(v / np.linalg.norm(v))
    print('ЛИЦО проход', turn, 'не хватает зазора, см', round(max(need) * 100, 1), 'кадров', sum(x > 0 for x in need), worst)
    if max(need) < 0.004:
        break
    t, way = smooth(need, 5, 3), smooth(way, 0, 3)
    for f, s, w in zip(FR, t, way):
        sc.frame_set(f)
        move_hand('Left', f, Vector(w) * float(s) * 1.05)

# 2. рука с тряпкой и стекло
def glass_depth(v, c, lip, pad):
    """Насколько точки v глубже поверхности склянки, отнесённой на pad."""
    ax = (lip - c) / np.linalg.norm(lip - c)
    m = v - c
    z = m @ ax
    ball = R_BODY + pad - np.linalg.norm(m, axis=1)
    side = np.linalg.norm(m - z[:, None] * ax, axis=1)
    neck = np.where((z > 0) & (z < np.linalg.norm(lip - c) + 0.012), R_NECK + pad - side, -1)
    return np.maximum(ball, neck)


for turn in range(8):
    need, way = [], []
    for f in FR:
        co, flask, c, lip, rag = state(f)
        hand = np.array([co[i] for i in RIGHT])
        m = hand.mean(0) - c
        way.append(m / np.linalg.norm(m))
        need.append(max(glass_depth(hand, c, lip, PAD).max(), 0))
    print('СТЕКЛО проход', turn, 'перчатка внутри, см', round(max(need) * 100, 1), 'кадров', sum(x > 0.001 for x in need))
    if max(need) < 0.003:
        break
    way = smooth(way, 0, 4)
    way /= np.linalg.norm(way, axis=1)[:, None]
    t = smooth(need, 2, 2)
    for f, s, w in zip(FR, t, way):
        sc.frame_set(f)
        move_hand('Right', f, Vector(w) * float(s) * 1.25)

# рука, повисшая рядом со стеклом, прижимается к нему: протирает, а не машет рядом
for turn in range(2):
    gaps, way = [], []
    for f in FR:
        co, flask, c, lip, rag = state(f)
        hand = np.array([co[i] for i in RIGHT])
        m = hand.mean(0) - c
        way.append(m / np.linalg.norm(m))
        gaps.append(-glass_depth(hand, c, lip, 0).max())
    gaps = np.array(gaps)
    pull = np.where(gaps < 0.065, np.maximum(gaps - PAD, 0), 0) * np.clip((0.065 - gaps) / 0.02, 0, 1)
    print('ПРИЖАТЬ проход', turn, 'зазор у стекла, см', round(gaps[gaps < 0.065].mean() * 100, 1))
    pull = np.minimum(smooth(pull, 0, 1.5), np.maximum(gaps - PAD * 0.7, 0))
    for f, s, w in zip(FR, pull, way):
        sc.frame_set(f)
        move_hand('Right', f, Vector(w) * -float(s) * 0.9)

# 3. тряпка: полотно N x N, середина — под пальцами
N, HALF = 15, 0.095
grid = np.stack(np.meshgrid(np.linspace(-1, 1, N), np.linspace(-1, 1, N), indexing='ij'), -1).reshape(-1, 2) * HALF
rho, phi = np.linalg.norm(grid, axis=1), np.arctan2(grid[:, 1], grid[:, 0])
FOLD = np.cos(phi * 5 + 0.6) * 0.6 + np.cos(phi * 3 - 1.1) * 0.4
STEP = 0.006


def wrap(c, lip, n, turn_x):
    """Полотно на склянке: от точки под ладонью расходится по стеклу, ниже середины — отвисает."""
    ax = (lip - c) / np.linalg.norm(lip - c)
    u = turn_x - (turn_x @ n) * n
    u /= np.linalg.norm(u)
    v = np.cross(n, u)
    r0 = R_BODY + 0.005
    res = np.zeros((len(grid), 3))
    for i in range(len(grid)):
        r = r0 + 0.004 * max(FOLD[i], 0) * rho[i] / HALF
        d = math.cos(phi[i]) * u + math.sin(phi[i]) * v
        p, left, th = c + n * r, rho[i], 0.0
        free = False
        while left > 1e-6:
            s = min(STEP, left)
            left -= s
            if not free:
                th += s / r
                q = c + (n * math.cos(th) + d * math.sin(th)) * r
                nz = (q - c)[2] / r
                if nz < -0.15 and q[2] < p[2]:
                    free = True
                else:
                    p = q
                    continue
            out = p - c
            out[2] = 0
            p = p + (np.array([0, 0, -1.0]) + 0.10 * FOLD[i] * out / (np.linalg.norm(out) + 1e-6)) * s
        m = p - c                                   # горлышко обходит сбоку
        z = m @ ax
        side = m - z * ax
        k = np.linalg.norm(side)
        if 0 < z < np.linalg.norm(lip - c) + 0.02 and k < R_NECK + 0.006:
            p = c + z * ax + side / (k + 1e-6) * (R_NECK + 0.006)
        res[i] = p
    return res


def hang(h, turn_x):
    """Полотно, зажатое серединой в кулаке."""
    x = np.array([turn_x[0], turn_x[1], 0]) + 1e-6
    x /= np.linalg.norm(x)
    y = np.array([-x[1], x[0], 0])
    k = rho / HALF
    wide = 0.006 + 0.032 * k * (1 + 0.55 * FOLD)
    return h + (np.cos(phi) * wide)[:, None] * x + (np.sin(phi) * wide)[:, None] * y * 0.75 - np.array([0, 0, 1.0]) * (rho * 0.93)[:, None]


raw, info = [], []
for f in FR:
    co, flask, c, lip, rag = state(f)
    hand = np.array([co[i] for i in RIGHT])
    gap = -glass_depth(hand, c, lip, 0).max()
    grip = np.array(sum(((arm.matrix_world @ bone('RightHand' + n).head) for n in ('Middle2', 'Index2', 'Thumb3')), Vector()) / 3)
    m = grip - c
    x = np.array(arm.matrix_world.to_3x3() @ (bone('RightHandIndex1').head - bone('RightHandPinky1').head))
    info.append((c, lip, m / np.linalg.norm(m), x / np.linalg.norm(x), grip, gap))
way = smooth([i[2] for i in info], 0, 1.5)
way /= np.linalg.norm(way, axis=1)[:, None]
gap = np.array([i[5] for i in info])
near = np.clip((0.075 - gap) / 0.05, 0, 1)
near = smooth(near * near * (3 - 2 * near), 0, 1.5)
swing = np.stack([i[4] for i in info])
late = smooth(swing, 0, 2.5)                        # край полотна чуть отстаёт от кулака
print('ТРЯПКА на стекле кадров', int((near > 0.9).sum()), 'в кулаке', int((near < 0.1).sum()))
HANDS = set(verts_of(lambda n: 'Hand' in n))
HANDS_F = [p.vertices[:] for p in body.data.polygons if all(v in HANDS for v in p.vertices)]
cloth = []
for k, f in enumerate(FR):
    c, lip, _, x, grip, _ = info[k]
    a = wrap(c, lip, way[k], x)
    pinch = np.exp(-(rho / 0.022) ** 2)[:, None]        # середину держат пальцы, вокруг — складка к стеклу
    a = a * (1 - pinch) + (grip - way[k] * 0.004) * pinch
    b = hang(grip, x) + (late[k] - grip) * (rho / HALF)[:, None]
    cloth.append(a * near[k] + b * (1 - near[k]))
cloth = np.array(cloth)


def relax(p, keep):
    """Соседние точки не расползаются: ткань не резина."""
    q = p.reshape(N, N, 3)
    s = np.copy(q)
    s[1:-1, 1:-1] = (q[:-2, 1:-1] + q[2:, 1:-1] + q[1:-1, :-2] + q[1:-1, 2:]) / 4
    return (q * keep + s * (1 - keep)).reshape(-1, 3)


def outside(p, c, lip, gap=0.004):
    """Точки ткани — всегда снаружи стекла."""
    ax = (lip - c) / np.linalg.norm(lip - c)
    m = p - c
    L = np.linalg.norm(m, axis=1)
    deep = L < R_BODY + gap
    p[deep] = c + m[deep] / L[deep, None] * (R_BODY + gap)
    m = p - c
    z = m @ ax
    side = m - z[:, None] * ax
    w = np.linalg.norm(side, axis=1)
    deep = (z > R_BODY * 0.8) & (z < np.linalg.norm(lip - c) + 0.012) & (w < R_NECK + gap)
    p[deep] += (side[deep] / w[deep, None]) * (R_NECK + gap - w[deep])[:, None]
    return p


for k, f in enumerate(FR):
    co, flask, c, lip, rag = state(f)
    tree = BVHTree.FromPolygons(co, HANDS_F)
    p = relax(cloth[k], 0.6)
    for turn in range(4):
        if turn:
            p = relax(p, 0.7)
        for i in range(len(p)):
            h, n, _, d = tree.find_nearest(Vector(p[i]))
            if d < 0.03 and rho[i] > 0.02:          # снаружи перчаток; середина зажата пальцами
                s = d if (Vector(p[i]) - h).dot(n) > 0 else -d
                if s < 0.003:
                    p[i] = np.array(h + n * 0.003)
        p = outside(p, c, lip)
    cloth[k] = p
# края не дёргаются: сглажено по времени относительно склянки, у пальцев — почти как есть; и снова наружу из стекла
mid = np.stack([i[0] for i in info])[:, None]
rel = cloth - mid
soft = np.clip((rho - 0.015) / 0.03, 0, 1)[:, None]
flat = rel.reshape(len(rel), -1)
calm, near_hand = smooth(flat, 0, 2.6).reshape(rel.shape), smooth(flat, 0, 0.8).reshape(rel.shape)
cloth = mid + calm * soft + near_hand * (1 - soft)
for turn in range(3):
    for k in range(len(cloth)):
        cloth[k] = outside(cloth[k], info[k][0], info[k][1])
    cloth = mid + smooth((cloth - mid).reshape(len(cloth), -1), 0, 1.2).reshape(cloth.shape)
worst = 0
for k in range(len(cloth)):
    cloth[k] = outside(cloth[k], info[k][0], info[k][1])
    worst = max(worst, glass_depth(cloth[k], info[k][0], info[k][1], 0).max())
step = np.linalg.norm(np.diff(cloth, 2, axis=0), axis=-1).max(1)
print('ТРЯПКА глубже стекла, мм', round(worst * 1000, 1), 'рывок края, мм', round(step.max() * 1000), 'обычно', round(np.median(step) * 1000))

mat = bpy.data.objects['Rag'].data.materials[0]
for n in ('Rag', 'RagCloth'):
    bpy.data.objects.remove(bpy.data.objects[n])
quads = [(i * N + j, i * N + j + 1, (i + 1) * N + j + 1, (i + 1) * N + j) for i in range(N - 1) for j in range(N - 1)]
mesh = bpy.data.meshes.new('RagSheet')
mesh.from_pydata([tuple(p) for p in cloth[0]], [], quads)
mesh.materials.append(mat)
for q in mesh.polygons:
    q.use_smooth = True
rag = bpy.data.objects.new('RagSheet', mesh)
sc.collection.objects.link(rag)
rag.shape_key_add(name='Basis')
rag.data.shape_keys.use_relative = False
for k, f in enumerate(FR):
    s = rag.shape_key_add(name=f'f{f}')
    s.data.foreach_set('co', cloth[k].ravel())
sk = rag.data.shape_keys
for k, f in enumerate(FR):
    sk.eval_time = sk.key_blocks[k + 1].frame
    sk.keyframe_insert('eval_time', frame=f)
rag.modifiers.new('thick', 'SOLIDIFY').thickness = 0.002
inv = np.array(arm.matrix_world.inverted())
local = cloth @ inv[:3, :3].T + inv[:3, 3]
np.savez_compressed(out.replace('.blend', '_rag.npz'), cloth=local.astype('f4'), n=N, fps=sc.render.fps)
bpy.ops.wm.save_as_mainfile(filepath=out)
