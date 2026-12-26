r"""Заточка меча: меч — по точкам ролика, на камне лежит плашмя точно по кругу; руки держат меч, правая нога качает педаль, колесо крутится.

  "$MS_BLENDER" -b <сцена с движением.blend> --python grind_hold.py -- <проект> <ролик> <выход.blend> [look=<наклон>]

Сцена — grind_rig.blend после seat_hold.py, close_ends.py и import_motion.py (24 к/с). Что делает:
- меч: концы (рукоять и остриё) из reader.npz в двух видах, сдвиг от первого кадра; рядом с кругом — касательно к нему и на его поверхности;
  глубина концов — по кистям (сбоку остриё читается плохо: меч виден с торца); поднятый меч повёрнут плоскостью к герою, look — насколько она смотрит вверх, град.;
- правая кисть на рукояти, левая — у острия, как в первом кадре; локти — по точкам ролика; кисть проворачивается вокруг меча (grip_turns), где жёсткий хват
  вывернул бы запястье; рука коротка — плечо подаётся вперёд; кручение кисти наполовину берёт предплечье;
- оборот круга: нижние и верхние точки правой стопы в ролике — половины оборота; стопа едет на педали, колесо, тяга и педаль — как Grindstone в игре.
Поворот круга по кадрам пишется в свойство turn сцены-объекта Wheel — его берёт game_clips.py.
"""
import json
import math
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

a = sys.argv[sys.argv.index('--') + 1:]
work, clip, out = a[:3]
opt = lambda k, d: next((float(x[len(k) + 1:]) for x in a if x.startswith(k + '=')), d)
LOOK = math.radians(opt('look', 12))
AXIS = Vector((0.0, -0.68, 0.644))              # ось круга (build_start.py: wheel)
NEAR = (0.02, 0.09)                             # насколько меч над камнем: ближе — лежит на нём, дальше — в руках
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
bone = lambda n: arm.pose.bones['mixamorig_' + n]
MW = arm.matrix_world
act = arm.animation_data.action
F0, F1 = (int(round(x)) for x in act.frame_range)
T = F1 - F0 + 1
upd = bpy.context.view_layer.update
ease = lambda t: t * t * (3 - 2 * t)


def smooth(x, sigma):
    k = np.exp(-0.5 * (np.arange(-12, 13) / sigma) ** 2)
    k /= k.sum()
    x = np.asarray(x, float)
    one = x.ndim == 1
    p = np.pad(x[:, None] if one else x, ((12, 12), (0, 0)), 'edge')
    y = np.stack([np.convolve(p[:, i], k, 'valid') for i in range(p.shape[1])], 1)
    return y[:, 0] if one else y


# --- стартовая поза: где меч в кистях и стопа на педали
arm.animation_data.action = None
for n, m in json.load(open(work + '/rig/rig.json'))['start_pose'].items():
    arm.pose.bones[n].matrix_basis = Matrix(m)
upd()
sword = bpy.data.objects['Sword']
sword.animation_data_clear()
S0 = Matrix([sword['start'][i:i + 4] for i in range(0, 16, 4)])
hand0 = {s: MW @ bone(s + 'Hand').matrix for s in ('Left', 'Right')}
elbow0 = {s: np.array(MW @ bone(s + 'ForeArm').head) for s in hand0}
foot0 = MW @ bone('RightFoot').matrix
knee0 = bone('RightLeg').head - (bone('RightUpLeg').head + bone('RightFoot').head) / 2
toe0 = bone('RightToeBase').matrix_basis.copy()
pts = np.array([S0 @ v.co for v in sword.data.vertices])
mid = pts.mean(0)
way = np.linalg.svd(pts - mid, full_matrices=False)[2][0]
if way[0] < 0:                                  # остриё — к левой руке
    way = -way
run = (pts - mid) @ way
butt0, tip0 = mid + way * run.min(), mid + way * run.max()
long = run.max() - run.min()

# --- концы меча по ролику
r = np.load(f'{work}/work/{clip}/reader.npz', allow_pickle=True)
names, uv = [str(x) for x in r['labels']], r['uv'].astype(float)
views = json.load(open(work + '/start/cameras.json'))['views']
PX = views[0]['ortho_width'] / 640
right = [np.array(v['right']) for v in views]
flat = np.linalg.inv(np.array([right[0][:2], right[1][:2]]))
ends = [uv[:, :, names.index(f'Sword.end{i}')] for i in (1, 2)]
if ends[0][0, 0, 0] > ends[1][0, 0, 0]:         # рукоять в первом кадре — левее (вид спереди)
    ends.reverse()


def moved(p):
    """Сдвиг точки от первого кадра, м."""
    base = np.median(p[:3], 0)
    d = (p - base) * PX
    xy = np.stack([d[:, 0, 0], d[:, 1, 0]], 1) @ flat.T
    return np.concatenate([xy, -d[:, :, 1].mean(1, keepdims=True)], 1)


def clean(d):
    """Одиночные выбросы — по соседям."""
    for _ in range(2):
        med = np.stack([np.median(d[max(k - 3, 0):k + 4], 0) for k in range(len(d))])
        bad = np.linalg.norm(d - med, axis=1) > 0.03
        d = np.where(bad[:, None], med, d)
    return d


track = lambda n: clean(moved(uv[:, :, names.index('mixamorig_' + n)]))
shift = []
for p, side in zip(ends, ('Right', 'Left')):
    front = np.stack([p[:, 0], p[:, 0]], 1)      # высота — по виду спереди, там меч виден целиком
    front[:, 1, 0] = uv[:, 1, names.index(f'mixamorig_{side}Hand'), 0]
    shift.append(clean(moved(front)))
elbows = {s: track(s + 'ForeArm') for s in ('Left', 'Right')}
print('меч: рукоять уходит до %.2f м, остриё до %.2f м; длина в ролике гуляет, см: %.1f' % (
    np.linalg.norm(shift[0], axis=1).max(), np.linalg.norm(shift[1], axis=1).max(),
    np.ptp(np.linalg.norm((tip0 + shift[1]) - (butt0 + shift[0]), axis=1)) * 100))
back = lambda d: np.concatenate([d, d[-1:] * (1 - ease(np.linspace(0, 1, T - len(d) + 1)[1:]))[:, None]])[:T] if T > len(d) else d[:T]
start_in = ease(np.clip(np.arange(T) / 6, 0, 1))[:, None]
path = [smooth(back(d) * start_in, 1.4) * np.minimum(1, np.minimum(np.arange(T), T - 1 - np.arange(T)) / 3)[:, None] for d in shift]
rows, over = [], []
R0 = None
for k in range(-1, T):
    b, t = (butt0, tip0) if k < 0 else (butt0 + path[0][k], tip0 + path[1][k])
    b, t = Vector(b), Vector(t)
    d = (t - b).normalized()
    c = (b + t) / 2                             # длина меча — своя
    b = c - d * long / 2
    at = b + d * ((AXIS.x - b.x) / d.x)         # где меч пересекает плоскость круга
    out_way = at - AXIS
    out_way.x = 0
    if k < 0:
        R0, n0, d0, b0 = out_way.length, out_way.normalized(), d.copy(), b.copy()
        continue
    rows.append((b, d, at, out_way))
    over.append(out_way.length - R0)
over = np.array(over)
on = 1 - ease(np.clip((over - NEAR[0]) / (NEAR[1] - NEAR[0]), 0, 1))
on = np.maximum(smooth(on, 1.0), (np.minimum(np.arange(T), T - 1 - np.arange(T)) < 2) * 1.0)
print('меч над камнем, см:', ' '.join(f'{x * 100:.0f}' for x in over[::4]))


def basis(d, n):
    n = (n - d * n.dot(d)).normalized()
    return Matrix((d, n, d.cross(n))).transposed()


B0 = basis(d0, n0)
S = []
for k, (b, d, at, w) in enumerate(rows):
    n = w.normalized()
    lying = b + n * (R0 - w.length) * on[k]      # на камне — ровно на поверхности
    looking = Vector((0, math.cos(LOOK), -math.sin(LOOK)))      # поднял — плоскостью к себе и к герою
    q_on, q_up = basis(d, n).to_quaternion(), basis(d, looking).to_quaternion()
    q = q_on.slerp(q_up, 1 - on[k]) @ B0.to_quaternion().inverted()
    m = q.to_matrix().to_4x4()
    S.append(Matrix.Translation(lying) @ m @ Matrix.Translation(-b0) @ S0)

# --- оборот круга по стопе
foot = uv[:, :, names.index('mixamorig_RightFoot')][:, :, 1].mean(1)
h = smooth(-(foot - np.median(foot[:3])) * PX, 2.0)
marks, level, rising = [0], h.max() * 0.5, True
seq = h > level
k = 0
runs = []
while k < len(h):                               # промежутки «педаль наверху»: вершина — верхняя мёртвая точка
    if seq[k]:
        j = k
        while j < len(h) and seq[j]:
            j += 1
        runs.append((k, j))
        k = j
    k += 1
tops = [int(p + np.argmax(h[p:q])) for p, q in runs]
lows = [int(p + np.argmin(h[p:q])) for p, q in zip(tops, tops[1:])]
rise = next(k for k in range(len(h)) if h[k] > 0.012)
rest = next((k for k in range(tops[-1], len(h)) if h[k] < 0.012), len(h) - 1)
keys = [(max(rise - 5, 0), 0.0)]
for i, t in enumerate(tops):
    keys.append((t, (2 * i + 1) * math.pi))
    keys.append((lows[i] if i < len(lows) else rest + 5, (2 * i + 2) * math.pi))
print('педаль: наверху', tops, 'внизу', lows, 'встала', rest, 'ход стопы, см: %.0f' % (h.max() * 100))
kx, ky = np.array(keys, float).T
m = np.zeros(len(kx))                           # монотонная кубика: круг не идёт назад
s = np.diff(ky) / np.diff(kx)
m[1:-1] = 2 / (1 / s[:-1] + 1 / s[1:])
turn = []
for f in range(T):
    i = int(np.clip(np.searchsorted(kx, f, 'right') - 1, 0, len(kx) - 2))
    u = np.clip((f - kx[i]) / (kx[i + 1] - kx[i]), 0, 1)
    w = kx[i + 1] - kx[i]
    turn.append(ky[i] * (2 * u ** 3 - 3 * u ** 2 + 1) + m[i] * w * (u ** 3 - 2 * u ** 2 + u) + ky[i + 1] * (3 * u ** 2 - 2 * u ** 3) + m[i + 1] * w * (u ** 3 - u ** 2))

# --- точило: как Grindstone._pose(), плоскость колеса — в осях модели (x, высота)
wheel, rod, tread = (bpy.data.objects[n] for n in ('Wheel', 'Rod', 'Treadle'))
root = Matrix.Translation((-0.07, AXIS.y, 0)) @ Matrix.Rotation(math.radians(-90), 4, 'Z')
base = {o: root.inverted() @ o.matrix_world for o in (wheel, rod, tread)}
flat2 = lambda o: np.array((base[o].translation.x, base[o].translation.z))
axis, hinge, pin0 = flat2(wheel), flat2(tread), flat2(rod)
crank, arm_, rod_l = axis[1] - pin0[1], axis[0] - hinge[0], pin0[1] - hinge[1]


def spin(o, ang, at=None):
    m = base[o].copy()
    p = m.translation.copy()
    m.translation = (0, 0, 0)
    m = Matrix.Rotation(ang, 4, (0, -1, 0)) @ m
    m.translation = p if at is None else Vector((at[0], p.y, at[1]))
    return root @ m


def gear(t):
    pin = axis - np.array((math.sin(t), math.cos(t))) * crank
    w = pin - hinge
    al = (arm_ ** 2 - rod_l ** 2 + w @ w) / (2 * np.linalg.norm(w))
    u = w / np.linalg.norm(w)
    f = hinge + u * al + np.array((u[1], -u[0])) * math.sqrt(max(arm_ ** 2 - al ** 2, 0))
    lean = pin - f
    return {wheel: spin(wheel, -t), tread: spin(tread, math.atan2(*(f - hinge)[::-1])), rod: spin(rod, math.atan2(lean[1], lean[0]) - math.pi / 2, pin)}


still = gear(0.0)
print('педаль в начале, расхождение, см: %.2f' % ((still[tread].translation - tread.matrix_world.translation).length * 100))

# --- конечности
arm.animation_data.action = act
arm.animation_data.action_slot = act.slots[0]


def lean(side, target, f, most=math.radians(24)):
    """Плечо подаётся за рукой, если она коротка."""
    sh, up_, fo, ha = (bone(side + n) for n in ('Shoulder', 'Arm', 'ForeArm', 'Hand'))
    goal = MW.inverted() @ target.translation
    reach = ((fo.head - up_.head).length + (ha.head - fo.head).length) * 0.985
    s, u = sh.head.copy(), up_.head - sh.head
    axis = u.cross(goal - s).normalized()
    ang = next((x for x in np.linspace(0, most, 49) if (goal - s - Matrix.Rotation(x, 3, axis) @ u).length <= reach), most)
    return s, axis, ang


def lean_set(side, axis, ang, f):
    sh = bone(side + 'Shoulder')
    m = (Matrix.Rotation(ang, 3, axis) @ sh.matrix.to_3x3()).to_4x4()
    m.translation = sh.head.copy()
    sh.matrix = m
    upd()
    sh.rotation_mode = 'QUATERNION'
    sh.keyframe_insert('rotation_quaternion', frame=f)


def limb(side, target, f, names, pole, rel=None):
    up_, fo, ha = (bone(side + n) for n in names)
    t = MW.inverted() @ target
    s, e, w = up_.head.copy(), fo.head.copy(), ha.head.copy()
    l1, l2 = (e - s).length, (w - e).length
    d = t.translation - s
    n = min(max(d.length, abs(l1 - l2) * 1.02), (l1 + l2) * 0.995)
    x = (l1 * l1 - l2 * l2 + n * n) / (2 * n)
    pole = pole - pole.project(d)
    e2 = s + d.normalized() * x + pole.normalized() * math.sqrt(max(l1 * l1 - x * x, 0))
    goal = s + d.normalized() * n
    for pb, a0, a1, at in ((up_, e - s, e2 - s, s), (fo, None, goal - e2, e2)):
        a0 = a0 if a0 is not None else ha.head - fo.head
        m = (a0.rotation_difference(a1).to_matrix() @ pb.matrix.to_3x3()).to_4x4()
        m.translation = at
        pb.matrix = m
        upd()
    if rel is not None:                         # кручение кисти делят кисть и предплечье
        along = (goal - e2).normalized()
        q = t.to_3x3().normalized().to_quaternion() @ (fo.matrix.to_3x3().normalized().to_quaternion() @ rel).inverted()
        tw = 2 * math.atan2(Vector((q.x, q.y, q.z)).dot(along), q.w)
        tw = (tw + math.pi) % (2 * math.pi) - math.pi
        m = (Matrix.Rotation(tw * 0.55, 3, along) @ fo.matrix.to_3x3()).to_4x4()
        m.translation = e2
        fo.matrix = m
        upd()
    m = t.to_3x3().normalized().to_4x4()
    m.translation = goal
    ha.matrix = m
    upd()
    for pb in (up_, fo, ha):
        pb.rotation_mode = 'QUATERNION'
        pb.keyframe_insert('rotation_quaternion', frame=f)
    return d.length - n


joint = {s: elbow0[s] + smooth(back(e) * start_in, 3.0) * np.minimum(1, np.minimum(np.arange(T), T - 1 - np.arange(T)) / 6)[:, None] for s, e in elbows.items()}
off = {s: S0.inverted() @ hand0[s] for s in hand0}
short = {'Left': 0, 'Right': 0, 'Foot': 0}
for o in (wheel, rod, tread, sword):
    o.rotation_mode = 'QUATERNION'
TURNS = np.radians(np.arange(-100, 101, 5))
REST = {'Right': 38, 'Left': 17}                # проворот в начале и конце петли, один на оба дубля: в стартовой позе запястье согнуто на 84°


slide = {s: np.zeros(T) for s in hand0}         # левая рука коротка — кисть сдвигается по лезвию к рукояти, м


def held(side, k, turned):
    """Где кисть, если она провёрнута вокруг меча на turned."""
    m = S[k] @ S0.inverted()
    c, d = m @ Vector(butt0), (m.to_3x3() @ d0).normalized()
    return Matrix.Translation(c - d * slide[side][k]) @ Matrix.Rotation(turned, 4, d) @ Matrix.Translation(-c) @ S[k] @ off[side]


def grip_turns(side):
    """Проворот кисти по кадрам: рука достаёт, запястье не вывернуто, без рывков (динамическое программирование)."""
    up_, fo, ha = (bone(side + n) for n in ('Arm', 'ForeArm', 'Hand'))
    fingers = ha.bone.matrix_local.to_3x3().inverted() @ (bone(side + 'HandMiddle1').bone.head_local - ha.bone.head_local).normalized()
    cost = np.zeros((T, len(TURNS)))
    for k in range(T):
        sc.frame_set(F0 + k)
        s0 = MW @ up_.head
        l1, l2 = (fo.head - up_.head).length, (ha.head - fo.head).length
        for i, x in enumerate(TURNS):
            t = held(side, k, x)
            d = t.translation - s0
            n = min(d.length, (l1 + l2) * 0.985)
            q = (l1 * l1 - l2 * l2 + n * n) / (2 * n)
            pole = Vector(joint[side][k]) - (s0 + t.translation) / 2
            pole = (pole - pole.project(d)).normalized()
            e = s0 + d.normalized() * q + pole * math.sqrt(max(l1 * l1 - q * q, 0))
            bend = math.degrees((t.translation - e).angle(t.to_3x3().normalized() @ fingers))
            cost[k, i] = (max(d.length - n, 0) / 0.02) ** 2 + (max(bend - 25, 0) / 12) ** 2 + (math.degrees(x) / 45) ** 2
    edge = np.array([0, T - 1])
    cost[edge] += ((np.degrees(TURNS) - REST[side]) / 2) ** 2                                   # петля: концы одинаковые
    jump = (np.degrees(TURNS)[:, None] - np.degrees(TURNS)[None]) ** 2 / 12
    best, back_ = cost[0].copy(), []
    for k in range(1, T):
        all_ = best[:, None] + jump
        back_.append(all_.argmin(0))
        best = all_.min(0) + cost[k]
    i = int(best.argmin())
    way_ = [i]
    for b in reversed(back_):
        i = int(b[i])
        way_.append(i)
    x = smooth(TURNS[way_[::-1]], 2.0)
    w = np.minimum(1, np.minimum(np.arange(T), T - 1 - np.arange(T)) / 4)
    return x * w + math.radians(REST[side]) * (1 - w)


rel0 = {}
arm.animation_data.action = None
for n, m in json.load(open(work + '/rig/rig.json'))['start_pose'].items():
    arm.pose.bones[n].matrix_basis = Matrix(m)
upd()
for s in hand0:
    rel0[s] = bone(s + 'ForeArm').matrix.to_3x3().normalized().to_quaternion().inverted() @ bone(s + 'Hand').matrix.to_3x3().normalized().to_quaternion()
arm.animation_data.action = act
arm.animation_data.action_slot = act.slots[0]
turns = {s: grip_turns(s) for s in hand0}


def bow_set(ang, f):
    """Корпус вперёд, к камню; голова смотрит как смотрела."""
    sp, hd = bone('Spine'), bone('Head')
    look = hd.matrix.to_3x3()
    axis = (MW.to_3x3().inverted() @ Vector((1, 0, 0))).normalized()
    at = sp.head.copy()
    m = (Matrix.Rotation(ang, 3, axis) @ sp.matrix.to_3x3()).to_4x4()
    m.translation = at
    sp.matrix = m
    upd()
    m = look.to_4x4()
    m.translation = hd.head.copy()
    hd.matrix = m
    upd()
    if f is not None:
        for pb in (sp, hd):
            pb.rotation_mode = 'QUATERNION'
            pb.keyframe_insert('rotation_quaternion', frame=f)


def lacks():
    """Больше всего не хватает руке, м; 4,5 см отдаёт плечо."""
    out_ = 0
    for s in hand0:
        up_, fo, ha = (bone(s + n) for n in ('Arm', 'ForeArm', 'Hand'))
        l = (fo.head - up_.head).length + (ha.head - fo.head).length
        out_ = max(out_, (held(s, k, turns[s][k]).translation - MW @ up_.head).length - l * 0.97 - 0.045)
    return out_


BOW = 10                                        # больше — сгибается ниже, чем в ролике
bow = np.zeros(T)
for k in range(T):
    for x in range(0, BOW + 1):
        sc.frame_set(F0 + k)
        if x:
            bow_set(math.radians(x), None)
        if lacks() <= 0:
            break
    bow[k] = x
bow = smooth(np.array([bow[max(k - 3, 0):k + 4].max() for k in range(T)]), 2.5) * np.minimum(1, np.minimum(np.arange(T), T - 1 - np.arange(T)) / 6)
print('проворот: корпус вперёд, град.:', ' '.join(f'{x:.0f}' for x in bow[::6]))
for k in range(T):
    sc.frame_set(F0 + k)
    bow_set(math.radians(bow[k]), F0 + k)
turns = {s: grip_turns(s) for s in hand0}
leans = {s: [] for s in hand0}
for k in range(T):
    sc.frame_set(F0 + k)
    for s in leans:
        _, ax, ang = lean(s, held(s, k, turns[s][k]), F0 + k)
        leans[s].append((*ax, ang))
for s, x in leans.items():
    x = np.array(x)
    leans[s] = (x[:, :3], smooth(np.array([x[max(k - 4, 0):k + 5, 3].max() for k in range(T)]), 2.5))
    if s == 'Left':
        need = []
        for k in range(T):
            sc.frame_set(F0 + k)
            lean_set(s, Vector(leans[s][0][k]), leans[s][1][k], F0 + k)
            sh, l = MW @ bone(s + 'Arm').head, (bone(s + 'ForeArm').head - bone(s + 'Arm').head).length + (bone(s + 'Hand').head - bone(s + 'ForeArm').head).length
            t, d = held(s, k, turns[s][k]).translation, (S[k].to_3x3() @ S0.to_3x3().inverted() @ d0).normalized()
            need.append(next((x for x in np.linspace(0, 0.12, 25) if (t - d * x - sh).length < l * 0.99), 0.12))
        need = np.array(need)
        slide[s] = smooth(np.array([need[max(k - 4, 0):k + 5].max() for k in range(T)]), 2.5) * np.minimum(1, np.minimum(np.arange(T), T - 1 - np.arange(T)) / 4)
        print('левая кисть сдвинута по лезвию, см: до %.1f' % (slide[s].max() * 100))
    print(s, 'проворот хвата, град.:', ' '.join(f'{math.degrees(v):.0f}' for v in turns[s][::6]), '| плечо:', ' '.join(f'{math.degrees(v):.0f}' for v in leans[s][1][::6]))
last = {}
for k in range(T):
    f = F0 + k
    sc.frame_set(f)
    g = gear(turn[k])
    for s in ('Right', 'Left'):
        t = held(s, k, turns[s][k])
        if s == 'Right':                        # левое плечо уже поставлено выше
            lean_set(s, Vector(leans[s][0][k]), leans[s][1][k], f)
        short[s] = max(short[s], limb(s, t, f, ('Arm', 'ForeArm', 'Hand'),
                                      MW.inverted() @ Vector(joint[s][k]) - (bone(s + 'Arm').head + MW.inverted() @ t.translation) / 2, rel0[s]))
    t = g[tread] @ still[tread].inverted() @ foot0
    short['Foot'] = max(short['Foot'], limb('Right', t, f, ('UpLeg', 'Leg', 'Foot'), knee0))
    bone('RightToeBase').matrix_basis = toe0
    bone('RightToeBase').keyframe_insert('rotation_quaternion', frame=f)
    for o, m in (*g.items(), (sword, S[k])):
        o.matrix_world = m
        q = o.rotation_quaternion.copy()
        if o in last and last[o].dot(q) < 0:
            o.rotation_quaternion = -q
        last[o] = o.rotation_quaternion.copy()
        o.keyframe_insert('location', frame=f)
        o.keyframe_insert('rotation_quaternion', frame=f)
    wheel['turn'] = float(turn[k])
    wheel.keyframe_insert('["turn"]', frame=f)
print('не дотянулись, см:', {s: round(x * 100, 1) for s, x in short.items()})
sc.frame_start, sc.frame_end = F0, F1
sc.frame_set(F0)
bpy.ops.wm.save_as_mainfile(filepath=out)
print('OK', out, F0, F1)
