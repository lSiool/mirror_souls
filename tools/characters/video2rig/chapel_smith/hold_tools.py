r"""Предметы кузнеца в руках: молот, клещи с заготовкой, шлем — твёрдо в кисти, а в конце удара — ровно там, где стоят в начале клипа.

  "$MS_BLENDER" -b <сцена с движением.blend> --python hold_tools.py -- <проект>/rig/rig.json <выход.blend> [near=0.06,0.18] [heat=<heat.npy>] [path=<path.npy>] [cut=<кадров>] [slow=25-31+2] [show=-42,-15,18] [lean=40,48,78,86:-10,20,25] [hand] [feet]

Сцена — *_rig.blend после close_ends.py и import_motion.py (24 к/с); место предметов в первом кадре — в их свойстве start (`START` ниже). Что делает:
1. предмет привязан к кисти по стартовой позе; куда смотрит рукоять, поправляет прочитанный предмет — кисть по ролику видна хуже;
2. стартовая поза клипа — это касание (молот на заготовке или у шлема, заготовка на наковальне, шлем на столе), поэтому
   предмет, подошедший к своему началу ближе near, доводится точно до него: чтение ошибается на сантиметры, а удар должен попадать.
   heat — замер раскалённой заготовки (heat.py): клещи идут по ней, молот бьёт в неё, где бы она ни лежала;
   path — путь молота по точкам ролика (hammer_path.py): вместо прочитанного предмета, у которого концы путаются;
   на замахе молот держится не ближе CLEAR от головы и волос;
   hand — молот целиком идёт за прочитанной кистью, как у Безмолвного Кузнеца: без пути и без поправки направления;
   show — шлем в поднятой руке повёрнут на столько градусов вокруг Z, X, Y: чтение видит у него одну точку, поворот взят с ролика глазами;
   lean — шлем на чурбаке наклонён рукой: кадры «начал, наклонил, повёл назад, вернул» и градусы вокруг Z, X, Y;
   slow — отрезок клипа растянуть на столько кадров (автор: рука опускалась слишком резко);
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
PATH = next((np.load(x[5:]) for x in a if x.startswith('path=')), None)
if CUT and PATH is not None:
    PATH = PATH[:CUT]
CLEAR = 0.20
SHOW = [float(x) for x in next((x[5:] for x in a if x.startswith('show=')), '').split(',') if x]
LEAN = next((x[5:].split(':') for x in a if x.startswith('lean=')), None)
LEAN = [[float(y) for y in x.split(',')] for x in LEAN] if LEAN else None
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


def strikes(tip):
    """Кадры ударов: боёк летел вниз и встал."""
    v = np.diff(tip[:, 2])
    return [k for k in range(2, len(tip) - 2) if min(v[k - 1], v[k - 2]) < -0.10 and v[k] > -0.03 and v[k - 1] < v[k] - 0.05]


def smooth_between(x, marks, sigma):
    """Сгладить, не размывая удары: каждый кусок между ними — отдельно, концы кусков на месте."""
    x = np.array(x, float)
    edges = [0, *marks, len(x) - 1]
    out = x.copy()
    for p, q in zip(edges, edges[1:]):
        n = q - p + 1
        if n < 4:
            continue
        seg = x[p:q + 1]
        pad = min(12, n - 1)
        big = np.concatenate([2 * seg[0] - seg[pad:0:-1], seg, 2 * seg[-1] - seg[-2:-2 - pad:-1]])
        out[p:q + 1] = smooth(big, sigma)[pad:pad + n]
    return out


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


def lean_shoulder(side, target, f, most=math.radians(28)):
    """Рука коротка — плечо подаётся за ней: иначе кисть не достаёт и тянет предмет за собой в воздух."""
    sh, up, fo, ha = (bone(side + n) for n in ('Shoulder', 'Arm', 'ForeArm', 'Hand'))
    goal = arm.matrix_world.inverted() @ target.translation
    reach = ((fo.head - up.head).length + (ha.head - fo.head).length) * 0.985
    s, u = sh.head.copy(), up.head - sh.head
    axis = u.cross(goal - s).normalized()
    turn = next((x for x in np.linspace(0, most, 57) if (goal - s - Matrix.Rotation(x, 3, axis) @ u).length <= reach), most)
    m = (Matrix.Rotation(turn, 3, axis) @ sh.matrix.to_3x3()).to_4x4()
    m.translation = s
    sh.matrix = m
    upd()
    sh.rotation_mode = 'QUATERNION'
    sh.keyframe_insert('rotation_quaternion', frame=f)
    return math.degrees(turn)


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

# локоть — как в движении, но без дрожи чтения
elbow = {}
for s in ('Left', 'Right'):
    p = []
    for f in FR:
        sc.frame_set(f)
        p.append((bone(s + 'ForeArm').head - (bone(s + 'Arm').head + bone(s + 'Hand').head) / 2).normalized())
    elbow[s] = [Vector(v) for v in smooth(p, 2.0)]

skull = None
if PATH is not None:
    body = max((o for o in bpy.data.objects if o.type == 'MESH' and o.find_armature() == arm or o.parent == arm and o.type == 'MESH'), key=lambda o: len(o.data.vertices))
    group = body.vertex_groups['mixamorig_Head'].index
    skull = [v.index for v in body.data.vertices if any(g.group == group and g.weight > 0.6 for g in v.groups)][::6]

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
    if n == 'Hammer' and 'hand' in a:
        fix *= 0
    led = None
    if PATH is not None and n == 'Hammer':     # кисть и направление — по ролику; крен — кратчайший поворот от начала
        q0, off_inv = m0.to_quaternion(), off[n].inverted()
        way0 = Vector(PATH[0, 3:])
        spots = np.concatenate([PATH, np.repeat(PATH[-1:], max(T - len(PATH), 0), 0)])[:T]
        spots[:, :3] += np.array((m0 @ off_inv).translation) - spots[0, :3]
        back = ease(np.clip((T - 1 - np.arange(T)) / 14, 0, 1))[:, None]
        spots = spots[0] + (spots - spots[0]) * back
        marks = strikes(spots[:, :3] + spots[:, 3:] * 0.43)
        spots = smooth_between(spots, marks, 1.1)
        print('Hammer: удары, кадры', marks)

        def place(p, d):
            q = way0.rotation_difference(Vector(d)) @ q0
            m = Matrix.LocRotScale(Vector(), q, m0.to_scale())
            m.translation = Vector(p) - (m @ off_inv).translation
            return m
        led = [place(p[:3], p[3:]) for p in spots]
        # не ближе CLEAR к голове: сколько не хватает — вправо и вперёд, плавно
        lack = np.zeros(T)
        from mathutils.kdtree import KDTree
        probe = [v.co for v in o.data.vertices][::40]
        for k, f in enumerate(FR):
            sc.frame_set(f)
            ev = body.evaluated_get(bpy.context.evaluated_depsgraph_get())
            tree = KDTree(len(skull))
            for i in skull:
                tree.insert(ev.matrix_world @ ev.data.vertices[i].co, i)
            tree.balance()
            lack[k] = max(0, CLEAR - min(tree.find(led[k] @ v)[2] for v in probe))
        wide = np.array([lack[max(k - 4, 0):k + 5].max() for k in range(T)])
        push = smooth(wide[:, None], 2.0)[:, 0]
        for k in marks:
            push[k:k + 9] *= ease(np.clip((np.arange(len(push[k:k + 9])) - 4) / 5, 0, 1))    # к удару — на место
        print(f'Hammer: ближе {CLEAR} м к голове — кадров {(lack > 0).sum()}, отведён до {push.max() * 100:.0f} см')
        led = [place(p[:3] + np.array((-0.9, -0.45, 0.0)) * push[k], p[3:]) for k, p in enumerate(spots)]
    if n == 'Helmet' and SHOW:
        h0 = m0 @ off[n].inverted()
        z = smooth(np.array([[m.translation.z] for m in hand]), 2.0)[:, 0]
        up = ease(np.clip((z - z[0] - 0.02) / (z.max() - z[0] - 0.04), 0, 1))
        led = []
        for k in range(T):
            q = Quaternion()
            for axis, deg in zip(((0, 0, 1), (1, 0, 0), (0, 1, 0)), SHOW):
                q = q @ Quaternion(axis, math.radians(deg) * up[k])
            m = (q.to_matrix() @ h0.to_3x3()).to_4x4()
            m.translation = hand[k].translation
            led.append(m @ off[n])
    if n == 'Helmet' and LEAN:
        (p0, p1, p2, p3), deg3 = LEAN
        low = min((m0 @ v.co for v in o.data.vertices), key=lambda v: v.z).z
        base = sum((m0 @ v.co for v in o.data.vertices), Vector()) / len(o.data.vertices)
        base.z = low
        led = []
        for k in range(T):
            t = ease(float(np.interp(k, (p0, p1, p2, p3), (0, 1, 1, 0))))
            q = Quaternion()
            for axis, deg in zip(((0, 0, 1), (1, 0, 0), (0, 1, 0)), deg3):
                q = q @ Quaternion(axis, math.radians(deg) * t)
            m = Matrix.Translation(base) @ q.to_matrix().to_4x4() @ Matrix.Translation(-base) @ m0
            m.translation.z += low - min((m @ v.co).z for v in o.data.vertices)      # стоит на чурбаке ребром, а не в нём
            led.append(m)
    # 2. притяжение к началу; у молота место касания едет вместе с заготовкой
    dist, goal, home = [], [], []
    for k in range(T):
        v = Vector(fix[k])
        turn = Matrix.Rotation(v.length, 4, v.normalized()) if v.length > 1e-6 else Matrix()
        p = hand[k].translation
        h = Matrix.Translation(p) @ turn @ Matrix.Translation(-p) @ hand[k]
        m = led[k] if led else h @ off[n]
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
    if n == 'Helmet' and LEAN:
        w[:] = 0
    lift = np.zeros(T)
    if n == 'Hammer':                          # после удара отходит за LEAVE кадров, а не прыгает; уходит вниз — сперва над железом
        hit = w > 0.98
        for k in range(T):
            for j, part in enumerate(LEAVE):
                if k > j and hit[k - j - 1] and not hit[k - j:k + 1].any() and part > w[k]:
                    lift[k] = 0.10 * (1 - part) if (goal[k] @ info[n]['tip']).z < (home[k] @ info[n]['tip']).z else 0
                    w[k] = part
    short, leans = 0, []
    for k, f in enumerate(FR):
        m = goal[k].to_quaternion().slerp(home[k].to_quaternion(), w[k]).to_matrix().to_4x4()
        tip = (goal[k] @ info[n]['tip']).lerp(home[k] @ info[n]['tip'], w[k])
        tip.z += lift[k]
        m = m @ Matrix.Diagonal((*m0.to_scale(), 1))
        m.translation = tip - m.to_3x3() @ info[n]['tip']
        sc.frame_set(f)
        if n == 'Helmet' and LEAN:
            leans.append(lean_shoulder(side, m @ off[n].inverted(), f))
        short = max(short, set_limb(side, m @ off[n].inverted(), f, bend=elbow[side][k]))
    runs = [(i, j) for i, j in zip(np.flatnonzero(np.diff(np.r_[0, w > 0.98]) == 1), np.flatnonzero(np.diff(np.r_[w > 0.98, 0]) == -1))]
    print(f'{n}: поправка кисти, град., обычно {np.median(sizes):.0f}, до {max(sizes):.0f}; касания, кадры {[(int(i), int(j)) for i, j in runs]}; '
          f'дальше всего {max(dist):.2f} м; не дотянулся, см {short * 100:.1f}')
    if leans:
        print('   плечо подаётся, град.:', ' '.join(f'{x:.0f}' for x in leans[::4]))
    if rolls:
        print('   клещи вокруг заготовки, град.:', ' '.join(f'{math.degrees(x):.0f}' for x in rolls[::4]))
    print('   расстояние:', ' '.join(f'{d * 100:.0f}' for d in dist))
    # предмет — жёстко в кисти
    o.matrix_world = m0
    c = o.constraints.new('CHILD_OF')
    c.target, c.subtarget = arm, bone(side + 'Hand').name
    c.inverse_matrix = off[n] @ m0.inverted()
slow = next((x[5:] for x in a if x.startswith('slow=')), None)
if slow:                                        # предметы в кисти жёстко — растягиваются только ключи костей
    span, more = slow.split('+')
    p, q = (int(x) for x in span.split('-'))
    more = int(more)
    when = [*range(F0, p), *np.linspace(p, q, q - p + 1 + more), *range(q + 1, F1 + 1)]
    pose = []
    for t in when:
        sc.frame_set(int(t), subframe=float(t) - int(t))
        pose.append({pb.name: (pb.matrix_basis.to_quaternion(), pb.location.copy()) for pb in arm.pose.bones})
    F1 += more
    for f, frame in zip(range(F0, F1 + 1), pose):
        for pb in arm.pose.bones:
            pb.rotation_mode = 'QUATERNION'
            q0, at = frame[pb.name]
            if f > F0 and q0.dot(pose[f - F0 - 1][pb.name][0]) < 0:
                q0.negate()
            pb.rotation_quaternion, pb.location = q0, at
            pb.keyframe_insert('rotation_quaternion', frame=f)
            if pb.name == 'mixamorig_Hips':
                pb.keyframe_insert('location', frame=f)
sc.frame_start, sc.frame_end = F0, F1
sc.frame_set(F0)
bpy.ops.wm.save_as_mainfile(filepath=out)
print('OK', out, F0, F1, sc.render.fps)
