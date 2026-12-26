r"""Предметы кузнеца в руках: молот, клещи с заготовкой, шлем — твёрдо в кисти, а в конце удара — ровно там, где стоят в начале клипа.

  "$MS_BLENDER" -b <сцена с движением.blend> --python hold_tools.py -- <проект>/rig/rig.json <выход.blend> [near=0.06,0.18] [heat=<heat.npy>] [cut=<кадров>] [feet]

Сцена — *_rig.blend после close_ends.py и import_motion.py (24 к/с); место предметов в первом кадре — в их свойстве start (`START` ниже). Что делает:
1. предмет привязан к кисти по стартовой позе; куда смотрит рукоять, поправляет прочитанный предмет — кисть по ролику видна хуже;
2. стартовая поза клипа — это касание (молот на заготовке или у шлема, заготовка на наковальне, шлем на столе), поэтому
   предмет, подошедший к своему началу ближе near, доводится точно до него: чтение ошибается на сантиметры, а удар должен попадать.
   heat — замер раскалённой заготовки (heat.py): клещи идут по ней, молот бьёт в неё, где бы она ни лежала;
3. feet — стоит на месте: стопы как в стартовой позе, ноги сгибаются под тазом.
   near — с какого расстояния стоит точно и с какого начинает доводиться, м; сдвиг берёт на себя рука, локоть — в своей плоскости.
"""
import json
import math
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

# "$MS_BLENDER" <сцена>_rig.blend -b --python-expr "<START>" --python <video2rig>/blender/import_motion.py -- --motion … --save …
START = '''import bpy
bpy.context.scene.render.fps, bpy.context.scene.frame_start = 24, 0
for o in bpy.data.objects:
    if o.name in ('Hammer', 'Tongs', 'Helmet'): o['start'] = [x for r in o.matrix_world for x in r]'''
a = sys.argv[sys.argv.index('--') + 1:]
rig, out = a[:2]
NEAR = [float(x) for x in next((x[5:] for x in a if x.startswith('near=')), '0.06,0.18').split(',')]
# предмет -> кисть, точка касания (доля высоты предмета в его осях не нужна: берётся центр навершия/предмета)
HELD = {'Tongs': 'Left', 'Helmet': 'Left', 'Hammer': 'Right'}
MAX_TURN = math.radians(150)
HEAT = next((np.load(x[5:]) for x in a if x.startswith('heat=')), None)
CUT = next((int(x[4:]) for x in a if x.startswith('cut=')), None)    # то же число, что у close_ends.py
if CUT and HEAT is not None:
    HEAT = HEAT[:CUT]
PX = 2.3085767 / 640                            # метров в пикселе ролика (start/cameras.json, ortho_width)
BAR = Vector((0.16, -0.58, 0.959)), Vector((-0.14, -0.58, 0.959))    # заготовка в первом кадре: у губок и свободный конец
LEAVE = (0.86, 0.6, 0.32, 0.12)
HIT = 0.63                                      # куда бьёт молот: доля от губок к свободному концу
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
bone = lambda n: arm.pose.bones['mixamorig_' + n]
act = arm.animation_data.action
F0, F1 = (int(round(x)) for x in act.frame_range)
FR = range(F0, F1 + 1)
T = len(FR)
upd = bpy.context.view_layer.update

tools = {n: bpy.data.objects[n] for n in HELD if n in bpy.data.objects}
read = {n: [] for n in tools}
for f in FR:
    sc.frame_set(f)
    for n, o in tools.items():
        read[n].append(o.matrix_world.copy())
for o in tools.values():
    o.animation_data_clear()
arm.animation_data.action = None
start = {n: Matrix(m) for n, m in json.load(open(rig))['start_pose'].items()}
for n, m in start.items():
    arm.pose.bones[n].matrix_basis = m
sc.frame_set(F0)
upd()
info = {n: {} for n in tools}


def pca_axis(o, m):
    p = np.array([m @ v.co for v in o.data.vertices])
    c = p.mean(0)
    w, v = np.linalg.eigh(np.cov((p - c).T))
    return Vector(c), Vector(v[:, 2])


def smooth(x, sigma):
    k = np.exp(-0.5 * (np.arange(-12, 13) / sigma) ** 2)
    k /= k.sum()
    p = np.pad(np.asarray(x, float), ((12, 12), (0, 0)), 'edge')
    return np.stack([np.convolve(p[:, i], k, 'valid') for i in range(p.shape[1])], 1)


ease = lambda t: t * t * (3 - 2 * t)
off, m0s = {}, {}
for n, o in tools.items():
    v = o['start']                             # место в первом кадре: записывает --python-expr перед import_motion.py
    m0 = Matrix([v[i:i + 4] for i in range(0, 16, 4)])
    h = arm.matrix_world @ bone(HELD[n] + 'Hand').matrix
    off[n], m0s[n] = h.inverted() @ m0, m0
    c, ax = pca_axis(o, m0)
    pts = [m0 @ v.co for v in o.data.vertices]
    if n == 'Hammer':                          # навершие: дальний от кисти конец
        far = max(pts, key=lambda p: (p - h.translation).length)
        c = sum((p for p in pts if (p - far).length < 0.12), Vector()) / sum((p - far).length < 0.12 for p in pts)
        near = min(pts, key=lambda p: (p - far).length * -1)
        info[n]['butt'] = m0.inverted() @ near
        ax = (c - near).normalized()
    elif n == 'Tongs':                         # заготовка: дальний конец клещей
        ax = (c - h.translation).normalized()
    info[n].update(axis=m0.to_3x3().inverted() @ ax, tip=m0.inverted() @ c)
arm.animation_data.action = act
arm.animation_data.action_slot = act.slots[0]


def set_limb(side, target, f, names=('Arm', 'ForeArm', 'Hand'), bend=None):
    """Кисть (стопа) — в target (мир); два звена дотягиваются. bend — куда смотрит колено, без него — как в движении."""
    up, fo, ha = (bone(side + n) for n in names)
    t = arm.matrix_world.inverted() @ target
    s, e, w = up.head.copy(), fo.head.copy(), ha.head.copy()
    l1, l2 = (e - s).length, (w - e).length
    d = t.translation - s
    n = min(max(d.length, abs(l1 - l2) * 1.02), (l1 + l2) * 0.995)
    short = d.length - n
    goal = s + d.normalized() * n
    x = (l1 * l1 - l2 * l2 + n * n) / (2 * n)
    pole = Vector(bend) if bend else e - s
    pole = pole - pole.project(d)
    e2 = s + d.normalized() * x + pole.normalized() * math.sqrt(max(l1 * l1 - x * x, 0))
    q = (e - s).rotation_difference(e2 - s).to_matrix()
    m = (q @ up.matrix.to_3x3()).to_4x4()
    m.translation = s
    up.matrix = m
    upd()
    q = (ha.head - fo.head).rotation_difference(goal - e2).to_matrix()
    m = (q @ fo.matrix.to_3x3()).to_4x4()
    m.translation = e2
    fo.matrix = m
    upd()
    m = t.to_3x3().normalized().to_4x4()
    m.translation = goal
    ha.matrix = m
    upd()
    for pb in (up, fo, ha):
        pb.rotation_mode = 'QUATERNION'
        pb.keyframe_insert('rotation_quaternion', frame=f)
    return short


if 'feet' in a:
    arm.animation_data.action = None
    for n, m in start.items():
        arm.pose.bones[n].matrix_basis = m
    upd()
    LEG = ('UpLeg', 'Leg', 'Foot')
    stand = {s: (arm.matrix_world @ bone(s + 'Foot').matrix, bone(s + 'Leg').head - (bone(s + 'UpLeg').head + bone(s + 'Foot').head) / 2) for s in ('Left', 'Right')}
    toes = {s: bone(s + 'ToeBase').matrix_basis.copy() for s in stand}
    arm.animation_data.action = act
    arm.animation_data.action_slot = act.slots[0]
    for f in FR:
        sc.frame_set(f)
        for s, (m, knee) in stand.items():
            set_limb(s, m, f, LEG, knee)
            bone(s + 'ToeBase').matrix_basis = toes[s]
            bone(s + 'ToeBase').keyframe_insert('rotation_quaternion', frame=f)

bar = None
if HEAT is not None:
    h = np.array([[np.interp(k, np.flatnonzero(~np.isnan(c)), c[~np.isnan(c)]) for c in HEAT.T] for k in range(len(HEAT))])
    base = np.median(h[:3], 0)
    # спереди у губок — правый конец, сбоку — ближний к кузнецу (левый); высота — среднее двух видов
    ends = []
    for fx, fy, sx, sy, at in ((2, 3, 5, 6, BAR[0]), (0, 1, 7, 8, BAR[1])):
        z = at.z - ((h[:, fy] - base[fy]) + (h[:, sy] - base[[6, 8]].mean())) / 2 * PX
        side_x = base[5:9:2].mean()             # в начале заготовка сбоку видна торцом
        ends.append(np.stack([at.x + (h[:, fx] - base[fx]) * PX, at.y - (h[:, sx] - side_x) * PX, np.maximum(z, at.z)], 1))
    bar = smooth(np.concatenate(ends, 1), 1.5)
    flat = np.abs(h[:, 8] - h[:, 6]) < 5        # лежит на наковальне — ровно
    bar[flat, 2] = bar[flat, 5] = BAR[0].z
    bar = np.concatenate([bar, np.repeat(bar[-1:], max(T - len(bar), 0), 0)])[:T]
    home = np.array([*BAR[0], *BAR[1]])
    k = np.clip(np.minimum(np.arange(T) / 8, (T - 1 - np.arange(T)) / 18), 0, 1)
    bar = home + (bar - home) * ease(k)[:, None]
    bar = smooth(bar, 1.0)

for n, o in tools.items():
    side, m0 = HELD[n], m0s[n]
    hand = []
    for f in FR:
        sc.frame_set(f)
        hand.append(arm.matrix_world @ bone(side + 'Hand').matrix)
    # 1. поправка направления: от кисти к прочитанному предмету
    fix, sizes, rolls = [], [], []
    for k in range(T):
        have = ((hand[k] @ off[n]).to_3x3() @ info[n]['axis']).normalized()
        want = (read[n][k].to_3x3() @ info[n]['axis']).normalized()
        if n == 'Hammer':                      # концы рукояти чтение путает: навершие — тот, что дальше от кисти
            head, butt = read[n][k] @ info[n]['tip'], read[n][k] @ info[n]['butt']
            if (head - hand[k].translation).length < (butt - hand[k].translation).length:
                want = -want
        q = have.rotation_difference(want)
        ang = min(q.angle, MAX_TURN)
        sizes.append(math.degrees(q.angle))
        fix.append(np.array(q.axis) * ang)
    fix = smooth(fix, 1.5)
    ramp = np.clip(np.minimum(np.arange(T) / 8, (T - 1 - np.arange(T)) / 12), 0, 1)
    fix *= ease(ramp)[:, None]
    # 2. притяжение к началу; у молота место касания едет вместе с заготовкой
    dist, goal, home = [], [], []
    for k in range(T):
        v = Vector(fix[k])
        turn = Matrix.Rotation(v.length, 4, v.normalized()) if v.length > 1e-6 else Matrix()
        p = hand[k].translation
        h = Matrix.Translation(p) @ turn @ Matrix.Translation(-p) @ hand[k]
        m = h @ off[n]
        there = m0
        if bar is not None and n == 'Hammer':
            spot = [Vector(b[:3]).lerp(Vector(b[3:]), HIT) for b in (bar[k], bar[0])]
            there = Matrix.Translation(spot[0] - spot[1]) @ m0
        if bar is not None and n == 'Tongs':   # клещи: заготовка — по замеру, кисть — ближе всего к прочитанной
            a0, b0 = BAR
            a1, b1 = Vector(bar[k][:3]), Vector(bar[k][3:])
            q0 = (b0 - a0).rotation_difference(b1 - a1).to_matrix()
            axis = (b1 - a1).normalized()
            wrist = q0 @ ((m0 @ off[n].inverted()).translation - a0)
            flat_ = lambda v: (v - v.project(axis)).normalized()
            u, v = flat_(wrist), flat_(p - a1)
            roll = math.atan2(u.cross(v).dot(axis), u.dot(v))
            turn = (Matrix.Rotation(roll, 3, axis) @ q0).to_4x4()
            m = there = Matrix.Translation(a1) @ turn @ Matrix.Translation(-a0) @ m0
            rolls.append(roll)
        home.append(there)
        dist.append((m @ info[n]['tip'] - there @ info[n]['tip']).length)
        goal.append(m)
    w = np.array([1 - ease(min(max((d - NEAR[0]) / (NEAR[1] - NEAR[0]), 0), 1)) for d in dist])
    w = np.maximum(w, 1 - ease(ramp))
    lift = np.zeros(T)
    if n == 'Hammer':                          # после удара отходит за LEAVE кадров, а не прыгает; уходит вниз — сперва над железом
        hit = w > 0.98
        for k in range(T):
            for j, part in enumerate(LEAVE):
                if k > j and hit[k - j - 1] and not hit[k - j:k + 1].any() and part > w[k]:
                    lift[k] = 0.10 * (1 - part) if (goal[k] @ info[n]['tip']).z < (home[k] @ info[n]['tip']).z else 0
                    w[k] = part
    short = 0
    for k, f in enumerate(FR):
        m = goal[k].to_quaternion().slerp(home[k].to_quaternion(), w[k]).to_matrix().to_4x4()
        tip = (goal[k] @ info[n]['tip']).lerp(home[k] @ info[n]['tip'], w[k])
        tip.z += lift[k]
        m = m @ Matrix.Diagonal((*m0.to_scale(), 1))
        m.translation = tip - m.to_3x3() @ info[n]['tip']
        sc.frame_set(f)
        short = max(short, set_limb(side, m @ off[n].inverted(), f))
    runs = [(i, j) for i, j in zip(np.flatnonzero(np.diff(np.r_[0, w > 0.98]) == 1), np.flatnonzero(np.diff(np.r_[w > 0.98, 0]) == -1))]
    print(f'{n}: поправка кисти, град., обычно {np.median(sizes):.0f}, до {max(sizes):.0f}; касания, кадры {[(int(i), int(j)) for i, j in runs]}; '
          f'дальше всего {max(dist):.2f} м; не дотянулся, см {short * 100:.1f}')
    if rolls:
        print('   клещи вокруг заготовки, град.:', ' '.join(f'{math.degrees(x):.0f}' for x in rolls[::4]))
    print('   расстояние:', ' '.join(f'{d * 100:.0f}' for d in dist))
    # предмет — жёстко в кисти
    o.matrix_world = m0
    c = o.constraints.new('CHILD_OF')
    c.target, c.subtarget = arm, bone(side + 'Hand').name
    c.inverse_matrix = off[n] @ m0.inverted()
sc.frame_start, sc.frame_end = F0, F1
sc.frame_set(F0)
bpy.ops.wm.save_as_mainfile(filepath=out)
print('OK', out, F0, F1, sc.render.fps)
