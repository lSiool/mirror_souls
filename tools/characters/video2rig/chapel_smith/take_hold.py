r"""Кузнец берёт инструмент: до касания он лежит там, где лежит в игре, потом едет в руке и к концу клипа приходит в рабочий хват.

  python take_hold.py turn <движение задом наперёд.npz> <проект>/rig/rig_game.json <выход.npz> [сколько кадров оставить]
  "$MS_BLENDER" -b <сцена с движением.blend> --python take_hold.py -- <forge|stump|helmet|grind> <проект> <ролик> <движение из turn.npz> <кадр «до».blend> <выход.blend>

Ролик снят от свободных рук к start.png занятия (vid2rig.py --last), а читается задом наперёд: тогда первый кадр — стартовая поза рига,
которой читатель обучен. turn — сажает последний кадр ровно в стартовую позу и разворачивает движение обратно.
Кадр «до» — build_start.py … take: место инструмента и расслабленные пальцы.
Что делает:
- инструмент стоит на месте до кадра lift; кисть к кадру grab приходит на рукоять, ближе всего к прочитанной;
- дальше кисть идёт по ролику, рукоять смотрит, как в ролике (KEYS — где точки путаются, направление снято глазами);
- проворот кисти вокруг рукояти — подбором (динамическое программирование): рука достаёт, запястье и предплечье не вывернуты; к концу — рабочий хват;
- не дотягивается — плечо, а потом и корпус подаются к предмету; через камень и шлем предмет не проходит;
- вторая рука приходит на шлем или на лезвие и держит;
- у наковальни стопы стоят, где в стартовой позе.
Предметы идут своей дорожкой (в руке проворачиваются), последний кадр — в точности первый кадр занятия, каким оно играется в игре:
<проект>/rig/rig_game.json — rig.json, где start_pose снята с первого кадра принятой сцены (после wrist_fix.py), а moved — на сколько там сдвинут предмет.
Со стартовой позой из rig.json кисти на стыке прыгали на 18–135° (2026-12-27).
"""
import json
import math
import sys

import numpy as np

ease = lambda t: t * t * (3 - 2 * t)

if 'turn' in sys.argv:
    from scipy.spatial.transform import Rotation as R
    src, rig, out, *keep = sys.argv[sys.argv.index('turn') + 1:]
    d = dict(np.load(src, allow_pickle=True))
    full = len(d['quaternions'])
    if keep:                                    # хвост ролика, где он уже замер в рабочей позе, не нужен
        d = {k: v[full - int(keep[0]):] if v.ndim and len(v) == full else v for k, v in d.items()}
    start = {n: np.array(m) for n, m in json.load(open(rig, encoding='utf-8'))['start_pose'].items()}
    names = [str(n) for n in d['bones']]
    q, root, n = d['quaternions'].copy(), d['root_location'].copy(), len(d['quaternions'])
    base = np.stack([np.roll(R.from_matrix(start[b][:3, :3]).as_quat(), 1) if b in start else q[0, i] for i, b in enumerate(names)])
    home = start[str(d['root'])][:3, 3]
    g = np.exp(-0.5 * (np.arange(-5, 6) / 1.5) ** 2)
    for i, b in enumerate(names):               # руки читаются с дрожью
        if any(x in b for x in ('Shoulder', 'Arm', 'Hand')) and 'Hand' not in b[b.index('_') + 1:].replace('LeftHand', '', 1).replace('RightHand', '', 1):
            t = q[:, i].copy()
            for f in range(1, n):
                if t[f] @ t[f - 1] < 0:
                    t[f] *= -1
            t = np.pad(t, ((5, 5), (0, 0)), 'edge')
            t = np.stack([np.convolve(t[:, c], g / g.sum(), 'valid') for c in range(4)], 1)
            q[:, i] = t / np.linalg.norm(t, axis=1, keepdims=True)
    for f in range(10):
        w = ease(f / 10)
        b = np.where((base * q[f]).sum(-1, keepdims=True) < 0, -q[f], q[f])
        m = base * (1 - w) + b * w
        q[f], root[f] = m / np.linalg.norm(m, axis=-1, keepdims=True), home + (root[f] - home) * w
    d['quaternions'], d['root_location'] = q[::-1].copy(), root[::-1].copy()
    if len(d['prop_matrices']) == n:
        d['prop_matrices'] = d['prop_matrices'][::-1].copy()
    q = d['quaternions']
    for f in range(1, n):
        q[f][(q[f] * q[f - 1]).sum(-1) < 0] *= -1
    # часы ролика: у части роликов шаги неравные (каждый четвёртый — двойной); развернуть и их, потом — на ровные кадры
    t = (d['times'][-1] - d['times'][::-1]) * 24
    t -= t[0]
    even = np.arange(int(round(t[-1])) + 1) * (t[-1] / round(t[-1]))
    at = np.interp(even, t, np.arange(n))
    lo = np.minimum(at.astype(int), n - 2)
    w = at - lo
    mix = lambda v: v[lo] * (1 - w).reshape(-1, *[1] * (v.ndim - 1)) + v[lo + 1] * w.reshape(-1, *[1] * (v.ndim - 1))
    d['quaternions'] = mix(q) / np.linalg.norm(mix(q), axis=-1, keepdims=True)
    d['root_location'] = mix(d['root_location'])
    if len(d['prop_matrices']) == n:
        d['prop_matrices'] = mix(d['prop_matrices'])
    d['times'], d['source'] = np.arange(len(at)) / 24, at        # source — номер кадра ролика для каждого кадра клипа
    np.savez_compressed(out, **d)
    print('развёрнуто', n, '->', len(at), 'шаги ролика', np.diff(t).min().round(2), np.diff(t).max().round(2))
    sys.exit()

import bpy  # noqa: E402
from mathutils import Matrix, Quaternion, Vector  # noqa: E402

scene, work, clip, motion, before, out = sys.argv[sys.argv.index('--') + 1:][:6]
PLAN = {                                        # кадры ролика вперёд: коснулся, поднял; join — вторая рука легла (от, до)
    'forge': {'grab': {'Hammer': ('Right', 18, 27), 'Tongs': ('Left', 19, 23)}},
    'stump': {'grab': {'Hammer': ('Right', 28, 33)}, 'join': ('Left', 'Helmet', 58, 76)},
    'helmet': {'grab': {'Hammer': ('Right', 30, 39)}, 'join': ('Left', 'Helmet', 42, 58)},
    'grind': {'grab': {'Sword': ('Right', 24, 31)}, 'join': ('Left', 'Sword', 50, 66)},
}[scene]
KEYS = {                                        # от низа рукояти к бойку (острию): x — вправо от зрителя, y — от зрителя, z — вверх
    'stump': {37: (-0.05, -0.40, -0.91), 40: (0.05, -0.55, -0.83), 43: (0.16, -0.72, -0.68), 46: (0.28, -0.88, -0.38), 49: (0.36, -0.93, -0.02), 52: (0.42, -0.86, 0.28)},
    'grind': {37: (0.24, -0.76, -0.60), 40: (0.52, -0.50, -0.69)},
}.get(scene, {})
TONGS_DOWN = (23, 42)                           # клещи опускаются в рабочее положение вокруг губок
RISE = 8                                        # кадров на плавный отрыв предмета
HOLD = {'Sword': -120}                          # хват лежащего меча, принятый автором: поворот кисти вокруг рукояти от рабочего, град.
WAY = 18                                        # кадров на подход к мечу
ELBOW_BACK = 22                                 # кадров, за которые локоть после подъёма меча возвращается туда, где он в ролике
ELBOW_LOW = 0.08                                # м ниже плеча: выше локоть с мечом не поднимается — взлетал к лицу, кожа плеча растягивалась (автор, 2026-12-27)
TURN_BACK = 16                                  # кадров на проворот рукояти к рабочему хвату

# --- кадр «до»: где лежит инструмент, пальцы
here = bpy.data.filepath
bpy.ops.wm.open_mainfile(filepath=before)
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
FINGERS = ('Thumb', 'Index', 'Middle', 'Ring', 'Pinky')
free = {pb.name: pb.matrix_basis.copy() for pb in arm.pose.bones if any(f in pb.name for f in FINGERS)}
lies = {n: (np.array([bpy.data.objects[n].matrix_world @ v.co for v in bpy.data.objects[n].data.vertices]), bpy.data.objects[n].matrix_world.copy())
        for n in PLAN['grab'] if n in bpy.data.objects}
bpy.ops.wm.open_mainfile(filepath=here)
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
bone = lambda n: arm.pose.bones['mixamorig_' + n]
MW = arm.matrix_world
act = arm.animation_data.action
F0, F1 = (int(round(x)) for x in act.frame_range)
T = F1 - F0 + 1
upd = bpy.context.view_layer.update


def smooth(x, sigma):
    k = np.exp(-0.5 * (np.arange(-12, 13) / sigma) ** 2)
    k /= k.sum()
    x = np.asarray(x, float)
    one = x.ndim == 1
    p = np.pad(x[:, None] if one else x, ((12, 12), (0, 0)), 'edge')
    y = np.stack([np.convolve(p[:, i], k, 'valid') for i in range(p.shape[1])], 1)
    return y[:, 0] if one else y


unit = lambda v: v / np.linalg.norm(v)
rot3 = lambda m: m.to_3x3().normalized()

# --- стартовая поза: рабочий хват
arm.animation_data.action = None
game = json.load(open(work + '/rig/rig_game.json', encoding='utf-8'))
for n, m in game['start_pose'].items():
    arm.pose.bones[n].matrix_basis = Matrix(m)
upd()
SIDES = ('Left', 'Right')
hand0 = {s: MW @ bone(s + 'Hand').matrix for s in SIDES}
grip = {n: arm.pose.bones[n].matrix_basis.copy() for n in free}


def frame(way, pole):
    """Оси предплечья: вдоль и к локтю."""
    x = Vector(way).normalized()
    y = Vector(pole)
    y = (y - x * y.dot(x)).normalized()
    return Matrix((x, y, x.cross(y))).transposed()


rel0, fore0 = {}, {}
for s in SIDES:
    a, e, w = (MW @ bone(s + n).head for n in ('Arm', 'ForeArm', 'Hand'))
    f1 = frame(w - e, e - (a + w) / 2).inverted()
    rel0[s] = f1 @ rot3(hand0[s])
    fore0[s] = f1 @ rot3(MW @ bone(s + 'ForeArm').matrix)
props = {n: bpy.data.objects[n] for n in ('Hammer', 'Tongs', 'Sword', 'Helmet') if n in bpy.data.objects}
m0 = {}
for n, o in props.items():
    o.animation_data_clear()
    m0[n] = Matrix(game['moved'].get(n, Matrix())) @ Matrix([o['start'][i:i + 4] for i in range(0, 16, 4)])

# --- прочитанное движение
arm.animation_data.action = act
arm.animation_data.action_slot = act.slots[0]
read = {s: [] for s in SIDES}
elbow = {s: [] for s in SIDES}
for f in range(F0, F1 + 1):
    sc.frame_set(f)
    for s in SIDES:
        read[s].append(MW @ bone(s + 'Hand').matrix)
        a, e, w = (MW @ bone(s + n).head for n in ('Arm', 'ForeArm', 'Hand'))
        elbow[s].append(np.array(e - (a + w) / 2))
elbow = {s: smooth(v, 2.0) for s, v in elbow.items()}
place = {s: smooth([m.translation for m in v], 1.0) for s, v in read.items()}
r = np.load(f'{work}/work/{clip}/reader.npz', allow_pickle=True)
labels, uv = [str(x) for x in r['labels']], r['uv'].astype(float)[::-1]
at = np.load(motion, allow_pickle=True)['source']
lo = np.minimum(at.astype(int), len(uv) - 2)
uv = uv[lo] * (1 - at + lo)[:, None, None, None] + uv[lo + 1] * (at - lo)[:, None, None, None]


def bvh(o):
    from mathutils.bvhtree import BVHTree
    m = m0[o.name] if o.name in m0 else o.matrix_world
    return BVHTree.FromPolygons([m @ v.co for v in o.data.vertices], [tuple(p.vertices) for p in o.data.polygons])


def bodily(a, b):
    """Поворот и сдвиг, переводящие точки a в b."""
    ca, cb = a.mean(0), b.mean(0)
    u, _, vt = np.linalg.svd((a - ca).T @ (b - cb))
    q = vt.T @ np.diag([1, 1, np.sign(np.linalg.det(vt.T @ u.T))]) @ u.T
    m = Matrix([list(x) for x in q]).to_4x4()
    m.translation = Vector(cb - q @ ca)
    return m


WALLS = [bvh(bpy.data.objects[n]) for n in {'stump': ('Block', 'Helmet'), 'helmet': ('Helmet',), 'grind': ('Wheel',)}.get(scene, ())]
verts = {n: [v.co.copy() for v in o.data.vertices][::11] for n, o in props.items()}


BESIDE = 46 if scene == 'grind' else 0
EDGE = max((bpy.data.objects['Wheel'].matrix_world @ v.co).x for v in bpy.data.objects['Wheel'].data.vertices) if BESIDE else 0


def within(t, p):
    """Точка внутри сетки: по трём лучам, большинством — нормаль ближайшей грани на рёбрах врёт."""
    votes = 0
    for way in (Vector((0.31, 0.2, 0.93)), Vector((-0.9, 0.33, 0.27)), Vector((0.21, -0.88, -0.42))):
        q, n = p.copy(), 0
        for _ in range(60):
            at = t.ray_cast(q, way)[0]
            if at is None:
                break
            q, n = at + way * 1e-4, n + 1
        votes += n % 2
    return votes > 1


def dig(p):
    """Насколько точка внутри препятствия и куда выталкивать."""
    best = (0, None)
    for t in WALLS:
        at, _, _, d = t.find_nearest(p, 0.15)
        if at is not None and d > best[0] and within(t, p):
            best = (d, (at - p) / d)
    return best


def axes(v):
    """Свои оси формы: длинная, широкая, толщина; знак — по перекосу."""
    c = v.mean(0)
    _, _, vt = np.linalg.svd(v - c, full_matrices=False)
    x, y = (a * np.sign(((v - c) @ a).max() + ((v - c) @ a).min()) for a in vt[:2])
    m = Matrix([list(r) for r in np.stack([x, y, np.cross(x, y)], 1)]).to_4x4()
    m.translation = Vector(c)
    return m


pose = {n: [Matrix(m0[n]) for _ in range(T)] for n in props}     # предметы по кадрам
target = {s: [None] * T for s in SIDES}                          # кисть: (матрица, вес)
report = {}


def arm_cost(side, k, h):
    """Как далеко не достаёт и насколько вывернуты запястье и предплечье, град."""
    s0, l1, l2 = links[side][k]
    d = h.translation - s0
    n = min(d.length, (l1 + l2) * 0.985)
    x = (l1 * l1 - l2 * l2 + n * n) / (2 * n)
    pole = Vector(elbow[side][k])
    pole = (pole - pole.project(d)).normalized()
    e = s0 + d.normalized() * x + pole * math.sqrt(max(l1 * l1 - x * x, 0))
    way = h.translation - e
    q = (rot3(h) @ (frame(way, e - (s0 + h.translation) / 2) @ rel0[side]).inverted()).to_quaternion()
    twist = 2 * math.atan2(Vector((q.x, q.y, q.z)).dot(way.normalized()), q.w)
    twist = (twist + math.pi) % (2 * math.pi) - math.pi
    fingers = rot3(h) @ knuckle[side]
    return max(d.length - n, 0), math.degrees(way.angle(fingers)), math.degrees(twist)


links = {s: [] for s in SIDES}
for f in range(F0, F1 + 1):
    sc.frame_set(f)
    for s in SIDES:
        a, e, w = (MW @ bone(s + n).head for n in ('Arm', 'ForeArm', 'Hand'))
        links[s].append((a.copy(), (e - a).length, (w - e).length))
knuckle = {s: bone(s + 'Hand').bone.matrix_local.to_3x3().inverted() @ (bone(s + 'HandMiddle1').bone.head_local - bone(s + 'Hand').bone.head_local).normalized() for s in SIDES}
TURNS = np.radians(np.arange(-180, 181, 6))

for name, (side, grab, lift) in PLAN['grab'].items():

    o = props[name]
    pts = np.array([m0[name] @ v.co for v in o.data.vertices])
    h0 = hand0[side]
    mid = pts.mean(0)
    d0 = np.linalg.svd(pts - mid, full_matrices=False)[2][0]
    if (mid - np.array(h0.translation)) @ d0 < 0:                # от руки — к бойку, острию, губкам
        d0 = -d0
    line = mid
    if name != 'Tongs':                         # рукоять: ось — по дальней от бойка трети
        t = (pts - mid) @ d0
        near = pts[t < np.quantile(t, 0.02) + 0.12]
        line = near.mean(0)
    p0 = Vector(line + d0 * ((np.array(h0.translation) - line) @ d0))
    arm0 = h0.translation - p0                  # запястье от рукояти
    if len(pts) == len(lies[name][0]):
        rest = bodily(pts, lies[name][0])
    else:                                       # у клещей в игре своя сетка той же формы: сажаем по осям
        rest = axes(lies[name][0]) @ axes(pts).inverted()
    if scene == 'grind':
        beam = bvh(bpy.data.objects['Frame'])
        up = 0.0
        while up < 0.06 and sum(within(beam, Matrix.Translation((0, 0, up)) @ rest @ m0[name] @ v) for v in verts[name]) > 1:
            up += 0.004
        rest = Matrix.Translation((0, 0, up)) @ rest
        print(f'   меч лежит выше на {up * 100:.1f} см')
    d0 = Vector(d0)
    dr = (rest.to_3x3() @ d0).normalized()
    way = np.zeros((T, 3))
    guided = name == 'Tongs'
    if guided:
        jaw = Vector(pts[np.argmax((pts - mid) @ np.array(d0))])
        q1 = rest.to_quaternion()
        for k in range(T):
            w = ease(float(np.clip((k - TONGS_DOWN[0]) / (TONGS_DOWN[1] - TONGS_DOWN[0]), 0, 1)))
            q = q1.slerp(Quaternion(), w)
            at = (rest @ jaw).lerp(jaw, w)
            m = q.to_matrix().to_4x4()
            m.translation = at - q @ jaw
            pose[name][k] = m @ m0[name]
            way[k] = (q @ d0).normalized()
    else:
        a, b = (uv[:, :, labels.index(f'{name}.end{i}')] for i in (1, 2))
        for k in range(T):
            j = min(k, len(uv) - 1)
            x, z, y = (b - a)[j, 0, 0], -(b - a)[j, 0, 1], -(b - a)[j, 1, 0]
            if name == 'Sword':                 # сбоку остриё читается плохо: глубина — остаток длины
                y = -math.sqrt(max(325 ** 2 - x * x - z * z, 0))
            else:
                z = -(b - a)[j, :, 1].mean()
            way[k] = unit(np.array((x, y, z)))
        fix = unit(np.cross(way[-1], d0)) * math.acos(np.clip(way[-1] @ np.array(d0), -1, 1))      # постоянная ошибка чтения — к концу ноль
        q = Quaternion(fix, np.linalg.norm(fix)) if np.linalg.norm(fix) > 1e-6 else Quaternion()
        way = np.array([q @ Vector(v) for v in way])
        known = {lift: np.array(dr), **{k: unit(np.array(v)) for k, v in KEYS.items()}}
        ks = sorted(known)
        last = ks[-1] if len(ks) > 1 else lift
        for k in range(T):
            if k <= lift:
                way[k] = dr
            elif k < last:
                i = next(i for i in range(len(ks) - 1) if ks[i] <= k < ks[i + 1])
                u = (k - ks[i]) / (ks[i + 1] - ks[i])
                u = u * u * (2 - u) if i == 0 else u        # отрывается плавно
                way[k] = unit(known[ks[i]] * (1 - u) + known[ks[i + 1]] * u)
            else:
                u = ease(min((k - last) / 6, 1))
                way[k] = unit(known[last] * (1 - u) + way[k] * u)
        end = way[-1].copy()
        soft = smooth(way, 2.4)
        w = ease(np.clip(np.minimum((np.arange(T) - lift) / 5, (T - 1 - np.arange(T)) / 5), 0, 1))[:, None]
        way = way * (1 - w) + soft * w
        way /= np.linalg.norm(way, axis=1, keepdims=True)
    # перенос осей назад от конца: у рабочего хвата проворот — ноль
    carry = [None] * T
    carry[-1] = Quaternion()
    for k in range(T - 2, -1, -1):
        carry[k] = Vector(way[k + 1]).rotation_difference(Vector(way[k])) @ carry[k + 1]
    roll = lambda k, x: (Quaternion(Vector(way[k]), x) @ carry[k]).to_matrix()
    # проворот самого предмета: сколько у лежащего, к рабочему — после подъёма
    q = rest.to_quaternion() @ carry[lift].inverted()
    lying = 2 * math.atan2(Vector((q.x, q.y, q.z)).dot(Vector(way[lift])), q.w)
    lying = (lying + math.pi) % (2 * math.pi) - math.pi
    half = 0.0
    if name == 'Hammer' and abs(lying) > math.pi / 2:            # молот с двух сторон одинаков: лежит другим боком
        half = -math.copysign(math.pi, lying)
        lying += half
    if guided:
        turn_of = np.array([0.0] * T)
        for k in range(T):
            q = pose[name][k].to_quaternion() @ m0[name].to_quaternion().inverted() @ carry[k].inverted()
            turn_of[k] = 2 * math.atan2(Vector((q.x, q.y, q.z)).dot(Vector(way[k])), q.w)
        turn_of = np.unwrap(turn_of)
        turn_of -= round(turn_of[-1] / (2 * math.pi)) * 2 * math.pi
    else:
        turn_of = np.array([lying * (1 - ease(float(np.clip((k - lift) / TURN_BACK, 0, 1)))) for k in range(T)])
    # где взялся: ближе всего к прочитанной кисти
    rp0 = rest @ p0
    hold_at = [place[side][k] for k in range(grab, lift + 1)]
    slide = float(np.median([(Vector(p) - rp0).dot(dr) for p in hold_at]))
    t = (pts - np.array(p0)) @ np.array(d0)
    slide = float(np.clip(slide, t.min() + 0.05, t.min() + (0.24 if name != 'Tongs' else 0.12)))
    slides = np.array([slide * (1 - ease(float(np.clip((k - lift) / 22, 0, 1)))) for k in range(T)])
    # проворот кисти: подбор
    ks = list(range(grab, T))
    drift = [np.zeros(3)] * T

    def hand_at(k, x):
        rr = roll(k, x)
        h = (rr @ rot3(h0)).to_4x4()
        if k <= lift or guided:
            q = rest if k <= lift and not guided else pose[name][k] @ m0[name].inverted()
            h.translation = q @ (p0 + d0 * slides[k]) + rr @ arm0
        else:
            h.translation = Vector(place[side][k]) + Vector(drift[k])
        return h

    def choose():
        cost = np.zeros((len(ks), len(TURNS)))
        bends = np.zeros((len(ks), len(TURNS), 3))
        for i, k in enumerate(ks):
            for j, x in enumerate(TURNS):
                gap, bend, twist = arm_cost(side, k, hand_at(k, x))
                bends[i, j] = gap, bend, twist
                cost[i, j] = (gap / 0.02) ** 2 + (max(bend - 30, 0) / 12) ** 2 + (max(abs(twist) - 60, 0) / 12) ** 2 + (math.degrees(x) / 120) ** 2
        for i, k in enumerate(ks):                  # к концу — рабочий хват, не быстрее трёх градусов за кадр
            cost[i] += (np.degrees(TURNS) / (4 + 3 * (T - 1 - k))) ** 2
        cost[: lift - grab + 1] = cost[: lift - grab + 1].mean(0)    # пока держится за лежащий — не крутится
        if name in HOLD:
            cost[: lift - grab + 1] += (np.degrees(TURNS) - HOLD[name]) ** 2 / 9
        jump = (np.degrees(TURNS)[:, None] - np.degrees(TURNS)[None]) ** 2 / 25
        still = (np.degrees(TURNS)[:, None] - np.degrees(TURNS)[None]) ** 2 * 10
        best, back = cost[0].copy(), []
        for i in range(1, len(ks)):
            flip = np.abs(bends[i - 1, :, 2][:, None] - bends[i, :, 2][None]) > 90      # через полный оборот предплечье не ходит
            al = best[:, None] + (still if ks[i] <= lift else jump + flip * 1e4)
            back.append(al.argmin(0))
            best = al.min(0) + cost[i]
        j = int(best.argmin())
        path = [j]
        for b in reversed(back):
            j = int(b[j])
            path.append(j)
        return float(best.min()), path[::-1], bends

    def swing_elbow(x):
        """Локоть вокруг линии плечо — кисть: у почти прямой руки по ролику его не видно."""
        res = known_elbow.copy()
        for k in range(T):
            w = ease(float(np.clip((k - grab + 12) / 12, 0, 1))) * (1 - ease(float(np.clip((k - lift - 2) / ELBOW_BACK, 0, 1))))
            line = Vector(place[side][k]) - links[side][k][0]
            res[k] = np.array(Quaternion(line.normalized(), x * w) @ Vector(res[k]))
            if name == 'Sword' and k > lift:
                res[k] = np.array(lower(Vector(res[k]), line, *links[side][k][1:]))
        if name == 'Sword':
            res[lift + 1:] = smooth(res, 2.5)[lift + 1:]
        return res

    def lower(out, line, l1, l2):
        """Повернуть локоть вокруг линии плечо — кисть на столько, чтобы он был ниже плеча."""
        n, along = min(line.length, (l1 + l2) * 0.985), line.normalized()
        u = (l1 * l1 - l2 * l2 + n * n) / (2 * n)

        def rise(b):
            q = Quaternion(along, b) @ out
            return (along * u + (q - q.project(line)).normalized() * math.sqrt(max(l1 * l1 - u * u, 0))).z

        return Quaternion(along, min(np.radians(np.arange(-180, 181, 3)), key=lambda b: abs(b) + 30 * max(rise(b) + ELBOW_LOW, 0))) @ out

    known_elbow, tries = elbow[side].copy(), []
    for x in np.radians(np.arange(-180, 180, 30) if name == 'Sword' else [0]):
        elbow[side] = swing_elbow(x)
        c, path, bends = choose()
        tries.append((c + (math.degrees(x) / 45) ** 2, float(x)))
    if name == 'Sword':
        print('   локоть:', ' '.join(f'{math.degrees(x):.0f}:{c:.0f}' for c, x in tries))
    elbow[side] = swing_elbow(min(tries)[1])
    _, path, bends = choose()
    turned = TURNS[path]
    soft = smooth(turned, 2.0)
    w = ease(np.clip(np.minimum((np.array(ks) - lift) / 4, (T - 1 - np.array(ks)) / 4), 0, 1))
    turned = turned * (1 - w) + soft * w
    go = ease(np.clip((np.array(ks) - lift) / RISE, 0, 1))      # с места проворот тоже трогается плавно
    turned = turned[lift - grab] * (1 - go) + turned * go
    turned[-1] = 0
    # поправка пути кисти: в подъёме — от места хвата, в конце — в рабочую точку
    first = hand_at(lift, turned[lift - grab]).translation
    e1 = np.array(first) - place[side][lift]
    e2 = np.array(h0.translation) - place[side][-1]
    drift = [e1 * (1 - ease(float(np.clip((k - lift) / 14, 0, 1)))) + e2 * ease(float(np.clip((k - (T - 1 - 16)) / 16, 0, 1))) for k in range(T)]
    hands = [hand_at(k, turned[i]) for i, k in enumerate(ks)]
    if not guided:                              # поднимает плавно
        at = np.array([h.translation for h in hands])
        soft = smooth(at, 1.8)
        for i, k in enumerate(ks):
            if k > lift:
                w = ease(min((T - 1 - k) / 4, 1))
                go = ease(min((k - lift) / RISE, 1))
                hands[i].translation = Vector((at[i] * (1 - w) + soft[i] * w) * go + at[lift - grab] * (1 - go))
    for i, k in enumerate(ks):
        h = hands[i]
        target[side][k] = (h, 1.0)
        if guided:
            continue
        if k <= lift:
            pose[name][k] = rest @ (Matrix.Translation(p0) @ Matrix.Rotation(half, 4, d0) @ Matrix.Translation(-p0)) @ m0[name]
        else:
            at = h.translation - rot3(h) @ rot3(h0).inverted() @ arm0        # точка рукояти в кулаке
            m = roll(k, turn_of[k]).to_4x4()
            m.translation = at - m.to_3x3() @ (p0 + d0 * slides[k])
            pose[name][k] = m @ m0[name]
    if not guided and WALLS:
        push = np.zeros((T, 3))
        for _ in range(6):
            now = np.zeros((T, 3))
            for k in range(lift + 1, T - 1):
                m = Matrix.Translation(push[k]) @ pose[name][k]
                if k < BESIDE:                  # мимо камня — слева от него, где меч лежал
                    deep = max(((EDGE - (m @ v).x + 0.012, (1, 0, 0)) for v in verts[name] if dig(m @ v)[0] > 0), default=(0, None))
                else:
                    deep = max((dig(m @ v) for v in verts[name]), key=lambda x: x[0])
                if deep[0] > 0.004:
                    now[k] = np.array(deep[1]) * (deep[0] + 0.012)
            if not now.any():
                break
            grow = np.array([max((now[j] * math.exp(-((j - k) / 2.5) ** 2) for j in range(max(k - 5, 0), min(k + 6, T))), key=lambda v: v @ v) for k in range(T)])
            push += smooth(grow, 1.2) * (ease(np.clip((np.arange(T) - lift) / 3, 0, 1)) * ease(np.clip((T - 1 - np.arange(T)) / 7, 0, 1)))[:, None]
        print(f'   обошёл препятствие, см: {np.linalg.norm(push, axis=1).max() * 100:.1f}')
        for k in range(lift + 1, T - 1):
            m = Matrix.Translation(push[k])
            pose[name][k] = m @ pose[name][k]
            target[side][k] = (m @ target[side][k][0], 1.0)
    for k in range(grab):
        if not guided:
            pose[name][k] = pose[name][grab].copy()
        w = ease(float(np.clip((k - (grab - 12)) / 12, 0, 1)))
        h1 = target[side][grab][0]
        if w > 0 and name != 'Sword':
            m = read[side][k].to_quaternion().slerp(h1.to_quaternion(), w).to_matrix().to_4x4()
            m.translation = Vector(place[side][k]) + (h1.translation - Vector(place[side][grab])) * w
            target[side][k] = (m, ease(min(float(k - (grab - 12)) / 6, 1)))
    pick = bends[np.arange(len(ks)), path]
    print(f'{name}: взял за {slide * 100:.0f} см от рабочего места, путь кисти поправлен на {np.linalg.norm(e1) * 100:.0f} и {np.linalg.norm(e2) * 100:.0f} см, '
          f'предмет проворачивается на {math.degrees(lying):.0f}°, повёрнут другим боком {math.degrees(half):.0f}°')
    print('   кисть вокруг рукояти:', ' '.join(f'{math.degrees(x):.0f}' for x in turned[::4]))
    print('   запястье, град.:', ' '.join(f'{x:.0f}' for x in pick[::4, 1]), '| кручение:', ' '.join(f'{x:.0f}' for x in pick[::4, 2]))
    report[name] = [list(x) for x in pose[name][0] @ Matrix()]

if 'join' in PLAN:
    side, name, p, q = PLAN['join']
    off = m0[name].inverted() @ hand0[side]
    for k in range(T):
        w = ease(float(np.clip((k - p) / (q - p), 0, 1)))
        if w > 0:
            h1 = pose[name][k] @ off
            m = read[side][k].to_quaternion().slerp(h1.to_quaternion(), w).to_matrix().to_4x4()
            m.translation = Vector(place[side][k]).lerp(h1.translation, w)
            target[side][k] = (m, ease(min((k - p) / 6, 1)))


def limb(side, goal_m, k, f, weight):
    sh, up, fo, ha = (bone(side + n) for n in ('Shoulder', 'Arm', 'ForeArm', 'Hand'))
    was = [pb.matrix_basis.to_quaternion() for pb in (sh, up, fo, ha)]
    goal = MW.inverted() @ goal_m
    l1, l2 = (fo.head - up.head).length, (ha.head - fo.head).length
    s, u = sh.head.copy(), up.head - sh.head     # рука коротка — плечо подаётся
    axis = u.cross(goal.translation - s).normalized()
    far = lambda x: (goal.translation - s - Matrix.Rotation(x, 3, axis) @ u).length - (l1 + l2) * 0.985
    lean = 0.0
    if far(0.0) > 0:                             # половинным делением: шаг по сетке давал дрожь
        lo, lean = 0.0, math.radians(26)
        if far(lean) < 0:
            for _ in range(18):
                mid_ = (lo + lean) / 2
                lo, lean = (mid_, lean) if far(mid_) > 0 else (lo, mid_)
    if lean > 0:
        m = (Matrix.Rotation(lean, 3, axis) @ sh.matrix.to_3x3()).to_4x4()
        m.translation = s
        sh.matrix = m
        upd()
    s, e, w = up.head.copy(), fo.head.copy(), ha.head.copy()
    d = goal.translation - s
    n = min(d.length, (l1 + l2) * 0.995)
    x = (l1 * l1 - l2 * l2 + n * n) / (2 * n)
    pole = MW.to_3x3().inverted() @ Vector(elbow[side][k])
    pole = (pole - pole.project(d)).normalized()
    e2 = s + d.normalized() * x + pole * math.sqrt(max(l1 * l1 - x * x, 0))
    to = s + d.normalized() * n
    for pb, a0, a1, at in ((up, e - s, e2 - s, s), (fo, None, to - e2, e2)):
        a0 = a0 if a0 is not None else ha.head - fo.head
        m = (a0.rotation_difference(a1).to_matrix() @ pb.matrix.to_3x3()).to_4x4()
        m.translation = at
        pb.matrix = m
        upd()
    along = (MW.to_3x3() @ (to - e2)).normalized()                # кручение кисти делят кисть и предплечье; счёт тот же, что в подборе
    f1 = frame(along, MW.to_3x3() @ (e2 - (s + to) / 2))
    q = (rot3(goal_m) @ (f1 @ rel0[side]).inverted()).to_quaternion()
    tw = 2 * math.atan2(Vector((q.x, q.y, q.z)).dot(along), q.w)
    tw = (tw + math.pi) % (2 * math.pi) - math.pi
    m = (rot3(MW).inverted() @ Matrix.Rotation(tw * 0.55, 3, along) @ f1 @ fore0[side]).to_4x4()
    m.translation = e2
    fo.matrix = m
    upd()
    m = goal.to_3x3().normalized().to_4x4()
    m.translation = to
    ha.matrix = m
    upd()
    for pb, q in zip((sh, up, fo, ha), was):
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = q.slerp(pb.matrix_basis.to_quaternion(), weight)
        pb.keyframe_insert('rotation_quaternion', frame=f)
    return d.length - n


def stand(f):
    """Стоит у наковальни: в ролике стопы не сходят с места, а дальняя сбоку нога читается со сдвигом — стопы из стартовой позы."""
    for side in SIDES:
        up, lo, ft = (bone(side + n) for n in ('UpLeg', 'Leg', 'Foot'))
        s, l1, l2 = up.head.copy(), (lo.head - up.head).length, (ft.head - lo.head).length
        to = feet0[side].translation
        d = to - s
        n = min(d.length, (l1 + l2) * 0.999)
        x = (l1 * l1 - l2 * l2 + n * n) / (2 * n)
        pole = (knee0[side] - knee0[side].project(d)).normalized()
        k2 = s + d.normalized() * x + pole * math.sqrt(max(l1 * l1 - x * x, 0))
        for pb, base, head, end in ((up, legs0[side][0], s, k2), (lo, legs0[side][1], k2, to)):
            m = ((base @ Vector((0, 1, 0))).rotation_difference(end - head).to_matrix() @ base).to_4x4()
            m.translation = head
            pb.matrix = m
            upd()
        ft.matrix = feet0[side]
        upd()
        bone(side + 'ToeBase').matrix_basis = toe0[side]
        for pb in (up, lo, ft, bone(side + 'ToeBase')):
            pb.rotation_mode = 'QUATERNION'
            pb.keyframe_insert('rotation_quaternion', frame=f)


sc.frame_set(F1)                                 # последний кадр — стартовая поза
feet0 = {s: bone(s + 'Foot').matrix.copy() for s in SIDES}
legs0 = {s: [rot3(bone(s + n).matrix) for n in ('UpLeg', 'Leg')] for s in SIDES}
knee0 = {s: bone(s + 'Leg').head - (bone(s + 'UpLeg').head + bone(s + 'Foot').head) / 2 for s in SIDES}
toe0 = {s: bone(s + 'ToeBase').matrix_basis.copy() for s in SIDES}
short = {s: 0 for s in SIDES}
close = {side: (grab - 5, grab + 1) for side, grab, _ in PLAN['grab'].values()}
if 'join' in PLAN:
    close[PLAN['join'][0]] = (PLAN['join'][2], PLAN['join'][3])
def calm(x, sigma):
    """Сгладить кватернионы по кадрам; первый и последний кадр остаются на месте."""
    n = int(4 * sigma) + 1
    g = np.exp(-0.5 * (np.arange(-n, n + 1) / sigma) ** 2)
    x = x.copy()
    for k in range(1, len(x)):
        if x[k] @ x[k - 1] < 0:
            x[k] *= -1
    x = np.concatenate([2 * x[0] - x[n:0:-1], x, 2 * x[-1] - x[-2:-n - 2:-1]])
    x = np.stack([np.convolve(x[:, c], g / g.sum(), 'valid') for c in range(4)], 1)
    return x / np.linalg.norm(x, axis=1, keepdims=True)


# корпус читается с дрожью: сгладить до того, как руки встанут на рукояти
trunk = [bone(n) for n in ('Spine', 'Spine1', 'Spine2', 'Neck', 'Head')]
seen = np.zeros((T, len(trunk), 4))
for k in range(T):
    sc.frame_set(F0 + k)
    for i, pb in enumerate(trunk):
        seen[k, i] = pb.matrix_basis.to_quaternion()
for i, pb in enumerate(trunk):
    pb.rotation_mode = 'QUATERNION'
    for k, q in enumerate(calm(seen[:, i], 2.6)):
        pb.rotation_quaternion = q
        pb.keyframe_insert('rotation_quaternion', frame=F0 + k)

# не дотягивается — подаётся корпусом
lean = np.zeros((T, 3))
torso = bone('Spine1')
for k in range(T - 1):
    sc.frame_set(F0 + k)
    for s in SIDES:
        if target[s][k] and target[s][k][1] > 0.99:
            a, e, w, c = (MW @ bone(s + n).head for n in ('Arm', 'ForeArm', 'Hand', 'Shoulder'))
            to = target[s][k][0].translation - a
            lack = to.length - ((e - a).length + (w - e).length) * 0.95 - 0.02
            if lack > 0:
                arm_ = a - MW @ torso.head
                axis = arm_.cross(to).normalized()
                lean[k] += np.array(axis) * min(lack / max(arm_.length * arm_.normalized().cross(to.normalized()).length, 0.1), 0.45)
if lean.any():
    lean = np.array([max((lean[j] * math.exp(-((j - k) / 5) ** 2) for j in range(max(k - 10, 0), min(k + 11, T))), key=lambda v: v @ v) for k in range(T)])
    lean = smooth(lean, 2.5) * ease(np.clip((T - 1 - np.arange(T)) / 6, 0, 1))[:, None]
    print(f'наклон корпуса, град.: {math.degrees(np.linalg.norm(lean, axis=1).max()):.0f}')
    for k in range(T):
        sc.frame_set(F0 + k)
        v = MW.to_3x3().inverted() @ Vector(lean[k])
        if v.length > 1e-5:
            m = (Quaternion(v.normalized(), v.length).to_matrix() @ rot3(torso.matrix)).to_4x4()
            m.translation = torso.head
            torso.matrix = m
            upd()
        torso.rotation_mode = 'QUATERNION'
        torso.keyframe_insert('rotation_quaternion', frame=F0 + k)
for k in range(T - 1):
    f = F0 + k
    sc.frame_set(f)
    if scene == 'forge':
        stand(f)
    for s in SIDES:
        if target[s][k]:
            short[s] = max(short[s], limb(s, target[s][k][0], k, f, target[s][k][1]))
if 'Sword' in PLAN['grab']:                      # локоть переставлен — подход к рукояти суставами, а не по пути кисти
    side, grab, _ = PLAN['grab']['Sword']
    chain = [bone(side + n) for n in ('Shoulder', 'Arm', 'ForeArm', 'Hand')]
    sc.frame_set(F0 + grab)
    there = [np.array(pb.matrix_basis.to_quaternion()) for pb in chain]
    seen = []
    for k in range(grab - WAY, grab):
        sc.frame_set(F0 + k)
        seen.append([np.array(pb.matrix_basis.to_quaternion()) for pb in chain])
    seen = np.array(seen)
    for k in range(1, WAY):
        seen[k][(seen[k] * seen[k - 1]).sum(-1) < 0] *= -1
    for i, pb in enumerate(chain):              # в какую сторону повернуть — одна на весь подход: по кадрам короткая сторона менялась, и кисть дёргалась
        q = there[i] if seen[WAY // 2, i] @ there[i] > 0 else -there[i]
        pb.rotation_mode = 'QUATERNION'
        for k in range(WAY):
            w, a = ease(k / WAY), math.acos(np.clip(seen[k, i] @ q, -1, 1))
            m = (seen[k, i] * math.sin((1 - w) * a) + q * math.sin(w * a)) / math.sin(a) if a > 1e-4 else q
            pb.rotation_quaternion = m
            pb.keyframe_insert('rotation_quaternion', frame=F0 + grab - WAY + k)
for k in range(T):
    for n in free:
        s = 'Left' if 'Left' in n else 'Right'
        w = ease(float(np.clip((k - close[s][0]) / (close[s][1] - close[s][0]), 0, 1)))
        pb = arm.pose.bones[n]
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = free[n].to_quaternion().slerp(grip[n].to_quaternion(), w)
        pb.keyframe_insert('rotation_quaternion', frame=F0 + k)

# чистовой проход: ключи только на целых кадрах (от ролика остаются дробные — между ними тело дрожит),
# кватернионы без перескока знака (иначе кисть делает оборот за полкадра), руки сглажены, предмет — за кистью
SMOOTH = [bone(s + n).name for s in SIDES for n in ('Shoulder', 'Arm', 'ForeArm', 'Hand')] + [torso.name]
bones = list(arm.pose.bones)
turns, moves = np.zeros((T, len(bones), 4)), np.zeros((T, len(bones), 3))
for k in range(T):
    sc.frame_set(F0 + k)
    for i, pb in enumerate(bones):
        turns[k, i], moves[k, i] = pb.matrix_basis.to_quaternion(), pb.matrix_basis.to_translation()
for k in range(1, T):
    turns[k][(turns[k] * turns[k - 1]).sum(-1) < 0] *= -1
for i, pb in enumerate(bones):
    if pb.name in SMOOTH:
        x, y = turns[:, i], calm(turns[:, i], 1.6)
        # пока держится за лежащий предмет — точно на рукояти, без сглаживания
        part = np.ones(T)
        for side, grab, lift in PLAN['grab'].values():
            if side in pb.name or pb is torso:
                away = np.maximum(np.maximum(grab - np.arange(T), np.arange(T) - lift), 0)
                part = np.minimum(part, ease(np.clip(away / 5, 0, 1)))
        x = x * (1 - part)[:, None] + y * part[:, None]
        turns[:, i] = x / np.linalg.norm(x, axis=1, keepdims=True)
layer = act.layers[0].strips[0].channelbag(act.slots[0]) if hasattr(act, 'layers') and act.layers else act
for c in list(layer.fcurves):
    layer.fcurves.remove(c)
for k in range(T):
    for i, pb in enumerate(bones):
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = turns[k, i]
        pb.keyframe_insert('rotation_quaternion', frame=F0 + k)
        if np.ptp(moves[:, i], axis=0).max() > 1e-6 or np.abs(moves[0, i]).max() > 1e-6:
            pb.location = moves[k, i]
            pb.keyframe_insert('location', frame=F0 + k)
for c in layer.fcurves:
    for key in c.keyframe_points:
        key.interpolation = 'LINEAR'
held = {}
for name, (side, grab, lift) in PLAN['grab'].items():
    held[name] = side, lift
last = {}
for k in range(T):
    sc.frame_set(F0 + k)
    for n, o in props.items():
        m = pose[n][k]
        if n in held and k > held[n][1] and k < T - 1:
            side, lift = held[n]
            h = MW @ bone(side + 'Hand').matrix
            by = rot3(h).to_4x4()
            by.translation = h.translation
            was = rot3(target[side][k][0]).to_4x4()
            was.translation = target[side][k][0].translation
            m2 = by @ was.inverted() @ m
            w = ease(min((k - lift) / 2, (T - 1 - k) / 6, 1))
            q = m.to_quaternion().slerp(m2.to_quaternion(), w)
            m = Matrix.LocRotScale(m.translation.lerp(m2.translation, w), q, m.to_scale())
        o.rotation_mode = 'QUATERNION'
        o.matrix_world = m
        q = o.rotation_quaternion.copy()
        if n in last and q.dot(last[n]) < 0:
            q.negate()
        o.rotation_quaternion = last[n] = q
        for c in ('location', 'rotation_quaternion'):
            o.keyframe_insert(c, frame=F0 + k)
gap = {s: 0.0 for s in SIDES}
for k in range(T):
    sc.frame_set(F0 + k)
    for s in SIDES:
        if target[s][k] and target[s][k][1] > 0.99:
            on = next((n for n, (h, _) in held.items() if h == s), PLAN.get('join', ('', ''))[1])
            want = props[on].matrix_world @ pose[on][k].inverted() @ target[s][k][0].translation
            gap[s] = max(gap[s], (MW @ bone(s + 'Hand').head - want).length)
print('кисть от своего места на предмете, см:', {s: round(v * 100, 1) for s, v in gap.items()})
print('рука не достаёт, см:', {s: round(v * 100, 1) for s, v in short.items()})
sc['rest'] = json.dumps(report)
sc.frame_start, sc.frame_end = F0, F1
sc.frame_set(F0)
bpy.ops.wm.save_as_mainfile(filepath=out)
print('OK', out, F0, F1)
