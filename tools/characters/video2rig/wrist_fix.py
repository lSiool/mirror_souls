r"""Запястья в пределах человека: предмет остаётся на своём пути, а хват, поворот кисти вокруг рукояти и локоть подбираются.

  "$MS_BLENDER" -b <сцена>_held.blend --python wrist_fix.py -- <выход.blend> [Hammer=<крен>,<наклон>] [Tongs=<крен>,<наклон>] [free] [arm] [slide=0.05] [hit=0.5:0-28,126-133] [scan]

Сцена — после hold_tools.py: предметы жёстко в кистях (CHILD_OF). Кисть там повёрнута так, как стоит предмет, и запястье выворачивает.
Что можно менять, не трогая сам удар:
- хват, один на весь клип и общий для всех клипов персонажа: крен — кисть повёрнута вокруг рукояти, наклон — рукоять наискось в кулаке, град.;
  scan — напечатать, какой хват во сколько обходится;
- arm — рука (плечо, локоть, запястье) остаётся там, где в ролике, а молот сдвигается вместе с кулаком: для клипов, где молот не бьёт в точку
  (без него запястье уезжало от ролика на 9 см, локоть — на 13, и рука ломалась заново: осмотр шлема, 2026-12-27);
  slide — кулак ближе к бойку на столько метров; hit — на этих кадрах боёк идёт там же, где до правки (иначе удар проходит мимо):
  доля промаха, которую берёт на себя сдвиг запястья, остальное — поворот кисти;
- на каждом кадре: крен молота вместе с кистью вокруг рукояти (в касании — ноль), клещей — вокруг заготовки, и локоть по кругу вокруг линии плечо — кисть.
Путь по кадрам ищется целиком (Витерби), поэтому рука не прыгает между равными позами. Поворот предплечья делится между ним и кистью.
"""
import math
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

a = sys.argv[sys.argv.index('--') + 1:]
out = a[0]
GRIP = {x.split('=')[0]: [float(v) for v in x.split('=')[1].split(',')] for x in a[1:] if x.split('=')[0] in ('Hammer', 'Tongs', 'Helmet')}
HELD = {'Tongs': 'Left', 'Helmet': 'Left', 'Hammer': 'Right'}
SIDE, FLEX, TURN = (22, 36), 45, 65             # градусы без штрафа: вбок (к большому пальцу, к мизинцу), к ладони и назад, поворот предплечья
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
bone = lambda n: arm.pose.bones['mixamorig_' + n]
F0, F1 = sc.frame_start, sc.frame_end
T = F1 - F0 + 1
MW = arm.matrix_world.copy()
norm = lambda v: v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)
A3 = lambda m: np.array(m.to_3x3().normalized())


def turn(axis, ang):
    """Поворот вокруг оси; ang — массив, итог [..., 3, 3]."""
    x, y, z = axis
    K = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    ang = np.asarray(ang)[..., None, None]
    return np.eye(3) + np.sin(ang) * K + (1 - np.cos(ang)) * (K @ K)


def smooth(x, sigma, loop=False):
    k = np.exp(-0.5 * (np.arange(-9, 10) / sigma) ** 2)
    k /= k.sum()
    p = np.pad(np.asarray(x, float), (9, 9), 'edge')
    return np.convolve(p, k, 'valid')


FREE = 'free' in a                              # касание без удара (молот лишь прислонён): крен свободен и в нём


ARM = 'arm' in a
SLIDE = next((float(x[6:]) for x in a if x.startswith('slide=')), 0.0)
HIT = next((x[4:].split(':') for x in a if x.startswith('hit=')), None)


def hit_weight():
    """1 на кадрах удара, за десять кадров от них сходит на нет."""
    t, w = np.arange(T), np.zeros(T)
    for span in HIT[1].split(','):
        p, q = (int(x) for x in span.split('-'))
        w = np.maximum(w, np.clip(1 - np.maximum(p - t, t - q) / 10, 0, 1))
    return w * w * (3 - 2 * w)


def solve(name, crl, tilt, save=None):
    o, side = bpy.data.objects[name], HELD[name]
    s = 1 if side == 'Right' else -1
    D = data[name]
    along, across, palm = D['axes']
    off, Lp, Ld = D['off'], D['point'], D['dir']      # предмет в кисти; рукоять в осях кисти
    # новый хват: предмет в кисти повёрнут вокруг рукояти и чуть наискось
    G = turn(palm, math.radians(tilt)) @ turn(Ld, math.radians(crl))
    free = name != 'Helmet'
    R = np.radians(np.arange(-90, 91, 6.0)) if free else np.zeros(1)
    E = np.radians(np.arange(-70, 71, 7.0))
    r_, e_ = (x.ravel() for x in np.meshgrid(R, E, indexing='ij'))
    N = len(r_)
    step = (np.degrees(r_[:, None] - r_[None]) / (4 if name == 'Hammer' else 9)) ** 2 + (np.degrees(e_[:, None] - e_[None]) / 9) ** 2
    best, back, keep = None, [], []
    for k in range(T):
        H, hp, sh, el = D['hand'][k], D['head'][k], D['shoulder'][k], D['elbow'][k]
        pw = hp + H @ Lp                              # точка хвата в мире
        if name == 'Hammer':
            axis = H @ Ld
            pivot = pw
        elif name == 'Tongs':
            axis, pivot = D['bar'][k]
        else:
            axis, pivot = np.array([0, 0, 1.0]), pw
        Q = turn(axis, r_)
        hand = Q @ H @ G.T
        at = pivot + (Q @ (pw - pivot))
        wrist = at - np.einsum('nij,j->ni', hand, Lp)
        if ARM and name == 'Hammer':
            wrist = np.repeat(hp[None], N, 0)
        d = wrist - sh
        n = np.linalg.norm(d, axis=1)
        l1, l2 = D['len']
        far = np.maximum(n - (l1 + l2) * 0.99, 0)
        nn = np.clip(n, abs(l1 - l2) * 1.02, (l1 + l2) * 0.99)
        u = norm(d)
        x = (l1 * l1 - l2 * l2 + nn * nn) / (2 * nn)
        pole = el - sh
        pole = norm(pole - (pole * u).sum(1, keepdims=True) * u)
        side_ = np.cross(u, pole)
        pole = pole * np.cos(e_)[:, None] + side_ * np.sin(e_)[:, None]
        elbow = sh + u * x[:, None] + pole * np.sqrt(np.maximum(l1 * l1 - x * x, 0))[:, None]
        up, fo = norm(elbow - sh), norm(wrist - elbow)
        al, ac, pa = (np.einsum('nij,j->ni', hand, v) for v in (along, across, palm))
        ulnar = np.degrees(np.arcsin(np.clip((fo * ac).sum(1), -1, 1)))
        flex = np.degrees(np.arctan2(-(fo * pa).sum(1), (fo * al).sum(1)))
        inner = norm(np.cross(up, fo)) * -s           # куда смотрит ладонь при большом пальце вверх
        pp = norm(pa - (pa * fo).sum(1, keepdims=True) * fo)
        tw = np.degrees(np.arctan2((np.cross(inner, pp) * fo).sum(1), (inner * pp).sum(1)))
        over = lambda v, lim, soft: (np.maximum(np.abs(v) - lim, 0) / soft) ** 2
        c = over(ulnar, np.where(ulnar > 0, SIDE[1], SIDE[0]), 8) + (ulnar / 45) ** 2 + over(flex, FLEX, 12) + (flex / 70) ** 2
        c = c + over(tw, TURN, 20) + (tw / 120) ** 2 + (np.degrees(e_) / 25) ** 2 + (far * 100) ** 2 * 4
        c = c + over(np.degrees(np.arcsin(np.clip(up[:, 2], -1, 1))), 10, 10) * (up[:, 2] > 0)       # локоть не выше плеча
        if name == 'Hammer':
            c = c + (np.degrees(r_) / 25) ** 2 + (0 if FREE else D['touch'][k]) * (np.degrees(r_) / 4) ** 2
        if name == 'Tongs':                           # рукояти клещей над железом
            rise = np.degrees(np.arcsin(np.clip(-(np.einsum('nij,j->ni', Q, H @ Ld))[:, 2] * D['out'], -1, 1)))
            c = c + D['touch'][k] * (over(np.minimum(rise - 6, 0), 0, 4) + over(np.maximum(rise - 55, 0), 0, 10))
        # локоть и предплечье — снаружи тела: иначе запястье выпрямляется ценой руки, утонувшей в фартуке
        deep = np.zeros(N)
        for t in (0.0, 0.35):
            for i, p in enumerate(elbow * (1 - t) + wrist * t):
                at_, no, _, dist = D['torso'][k].find_nearest(Vector(p))
                deep[i] = max(deep[i], D['room'][k] - (dist if (Vector(p) - at_).dot(no) > 0 else -dist))
        c = c + (np.maximum(deep, 0) / 0.02) ** 2
        keep.append((ulnar, flex, tw))
        if best is None:
            best = c
            back.append(None)
        else:
            t = best[:, None] + step
            b = t.argmin(0)
            back.append(b)
            best = t[b, np.arange(N)] + c
        if k == 0:
            first = c
    # начало и конец — одна поза: лучшая для первого кадра
    if save is None and 'scan' in a:
        return best.min()
    j = int(best.argmin())
    path = [j]
    for b in back[:0:-1]:
        j = int(b[j])
        path.append(j)
    path = np.array(path[::-1])
    i0 = int(first.argmin())
    ramp = np.clip(np.minimum(np.arange(T) / 10, (T - 1 - np.arange(T)) / 12), 0, 1)
    ramp = ramp * ramp * (3 - 2 * ramp)
    rr, ee = (v[i0] + (smooth(v[path], 2.0) - v[i0]) * ramp for v in (r_, e_))
    if name == 'Hammer' and not FREE:
        wide = np.array([D['touch'][max(k - 2, 0):k + 3].max() for k in range(T)])     # к удару боёк уже ровно
        rr = rr * (1 - np.clip(smooth(wide, 2.0), 0, 1))
    print(f'{name}: крен {crl:.0f}, наклон {tilt:.0f}, цена {best.min():.0f}')
    # предмет в кисти — по новому хвату
    g = np.eye(4)
    g[:3, :3] = G
    g[:3, 3] = Lp - G @ Lp - (Ld * SLIDE if name == 'Hammer' else 0)
    aim = hit_weight() if HIT and name == 'Hammer' else np.zeros(T)
    top = (g @ np.append(D['top'], 1))[:3]        # боёк в осях кисти
    # записать
    res = []
    for k, f in enumerate(range(F0, F1 + 1)):
        H, hp, sh, el = D['hand'][k], D['head'][k], D['shoulder'][k], D['elbow'][k]
        pw = hp + H @ Lp
        axis, pivot = (H @ Ld, pw) if name != 'Tongs' else D['bar'][k]
        Q = turn(axis, rr[k])
        hand = Q @ H @ G.T
        wrist = hp if ARM and name == 'Hammer' else pivot + Q @ (pw - pivot) - hand @ Lp
        if aim[k] > 0:
            wrist = wrist + (D['tip'][k] - wrist - hand @ top) * aim[k] * float(HIT[0])
            have, want = hand @ top, D['tip'][k] - wrist
            q = Vector(have).rotation_difference(Vector(want))
            hand = np.array(Quaternion().slerp(q, aim[k]).to_matrix()) @ hand
        d = wrist - sh
        n = min(np.linalg.norm(d), sum(D['len']) * 0.995)
        u = norm(d)
        goal = sh + u * n
        l1, l2 = D['len']
        x = (l1 * l1 - l2 * l2 + n * n) / (2 * n)
        pole = el - sh
        pole = norm(pole - (pole @ u) * u)
        pole = pole * math.cos(ee[k]) + np.cross(u, pole) * math.sin(ee[k])
        elbow = sh + u * x + pole * math.sqrt(max(l1 * l1 - x * x, 0))
        res.append((sh, elbow, goal, hand))
    write(side, res, D)
    new = Matrix(D['bone']).inverted() @ Matrix(g) @ Matrix(off)
    c = next(x for x in o.constraints if x.type == 'CHILD_OF')
    c.inverse_matrix = new @ o.matrix_basis.inverted()


def write(side, res, D):
    inv = MW.inverted()
    up, fo, ha = (bone(side + n) for n in ('Arm', 'ForeArm', 'Hand'))
    old = {}
    for k, f in enumerate(range(F0, F1 + 1)):
        sc.frame_set(f)
        sh, el, wr, hand = res[k]
        s0, e0, w0 = (Vector(inv @ Vector(p)) for p in (sh, el, wr))
        q = (fo.head - up.head).rotation_difference(e0 - s0)
        m = (q.to_matrix() @ up.matrix.to_3x3()).to_4x4()
        m.translation = up.head.copy()
        up.matrix = m
        bpy.context.view_layer.update()
        axis = (w0 - e0).normalized()
        q = (ha.head - fo.head).rotation_difference(axis)
        m3 = q.to_matrix() @ fo.matrix.to_3x3()
        goal = inv.to_3x3().normalized() @ Matrix(hand)
        # предплечье берёт на себя половину поворота кисти от покоя
        rest = fo.bone.matrix_local.to_3x3().inverted() @ ha.bone.matrix_local.to_3x3()
        dq = (goal @ (m3.normalized() @ rest).inverted()).to_quaternion()
        tw = 2 * math.atan2(Vector((dq.x, dq.y, dq.z)).dot(axis), dq.w)
        tw = (tw + math.pi) % (2 * math.pi) - math.pi
        if k and abs(tw - old['tw']) > math.pi:
            tw += 2 * math.pi * round((old['tw'] - tw) / (2 * math.pi))
        old['tw'] = tw
        m = (Quaternion(axis, tw * 0.5).to_matrix() @ m3).to_4x4()
        m.translation = fo.head.copy()
        fo.matrix = m
        bpy.context.view_layer.update()
        m = goal.to_4x4()
        m.translation = ha.head.copy()
        ha.matrix = m
        bpy.context.view_layer.update()
        for pb in (up, fo, ha):
            pb.rotation_mode = 'QUATERNION'
            q = pb.rotation_quaternion.copy()
            if pb.name in old and old[pb.name].dot(q) < 0:
                pb.rotation_quaternion = -q
                q = -q
            old[pb.name] = q.copy()
            pb.keyframe_insert('rotation_quaternion', frame=f)


body = max((o for o in bpy.data.objects if o.type == 'MESH' and (o.find_armature() == arm or o.parent == arm)), key=lambda o: len(o.data.vertices))
core = {g.index for g in body.vertex_groups if any(n in g.name for n in ('Hips', 'Spine', 'Neck')) and 'Shoulder' not in g.name}
arms = {g.index for g in body.vertex_groups if any(n in g.name for n in ('Arm', 'Hand', 'Shoulder', 'Volume'))}
mine = {v.index for v in body.data.vertices if sum(g.weight for g in v.groups if g.group in core) > 0.6 and not any(g.group in arms and g.weight > 0.15 for g in v.groups)}
faces = [p.vertices[:] for p in body.data.polygons if all(i in mine for i in p.vertices)]
trees = {}


def torso(f):
    if f not in trees:
        ev = body.evaluated_get(bpy.context.evaluated_depsgraph_get())
        co = np.empty(len(ev.data.vertices) * 3, 'f')
        ev.data.vertices.foreach_get('co', co)
        w = np.array(ev.matrix_world)
        co = co.reshape(-1, 3) @ w[:3, :3].T + w[:3, 3]
        trees[f] = BVHTree.FromPolygons([tuple(v) for v in co], faces)
    return trees[f]


data = {}
for name, side in HELD.items():
    if name not in bpy.data.objects:
        continue
    o = bpy.data.objects[name]
    D = {k: [] for k in ('hand', 'head', 'shoulder', 'elbow', 'tip', 'bar', 'torso', 'room')}
    sc.frame_set(F0)
    dg = bpy.context.evaluated_depsgraph_get()
    hm = MW @ bone(side + 'Hand').matrix
    hm = Matrix.Translation(hm.translation) @ hm.to_3x3().normalized().to_4x4()
    world = o.evaluated_get(dg).matrix_world.copy()
    off = (MW @ bone(side + 'Hand').matrix).inverted() @ world
    V = np.array([hm.inverted() @ (world @ v.co) for v in o.data.vertices])      # предмет в осях кисти, метры
    B = lambda n: np.array(hm.inverted() @ (MW @ bone(side + n).head))
    along = norm(B('HandMiddle1') - B('Hand'))
    curl = B('HandMiddle3') - B('HandMiddle1')
    palm = norm(curl - (curl @ along) * along)
    across = np.cross(palm, along)
    if across @ (B('HandIndex1') - B('HandPinky1')) < 0:
        across = -across
    if name == 'Tongs':
        hot = next((i for i, m in enumerate(o.data.materials) if m and 'hot' in m.name.lower()), None)
        ids = {i for p in o.data.polygons if hot is not None and p.material_index == hot for i in p.vertices}
        if not ids:
            print('Tongs: материалы', [m.name for m in o.data.materials if m])
        ed = np.array([e.vertices[:] for e in o.data.edges if e.vertices[0] not in ids and e.vertices[1] not in ids])
        grip = np.concatenate([V[ed[:, 0]] * (1 - t) + V[ed[:, 1]] * t for t in np.linspace(0, 1, 40)])     # у прутьев вершины только на концах
        barv = np.array([V[i] for i in ids])
    else:
        grip = V
    fist = (B('HandMiddle1') + B('HandMiddle3')) / 2
    near = grip[np.linalg.norm(grip - fist, axis=1) < 0.14] if name != 'Helmet' else grip
    c = near.mean(0)
    d = np.linalg.svd(near - c, full_matrices=False)[2][0]
    ends = c + d * ((grip - c) @ d)[:, None]
    head = grip[np.argmax(np.linalg.norm(grip - fist, axis=1))]
    if (head - c) @ d < 0:
        d = -d
    if name == 'Helmet':
        c, d = np.zeros(3), palm
    print(f'{name}: рукоять к пальцам {math.degrees(math.acos(abs(d @ along))):.0f} град., к ладони {math.degrees(math.acos(abs(d @ palm))):.0f}, навершие со стороны {"большого пальца" if d @ across > 0 else "мизинца"}')
    c = c + d * ((fist - c) @ d)
    for f in range(F0, F1 + 1):
        sc.frame_set(f)
        h = MW @ bone(side + 'Hand').matrix
        H = A3(h)
        p = np.array(h.translation)
        D['hand'].append(H)
        D['head'].append(p)
        D['shoulder'].append(np.array(MW @ bone(side + 'Arm').head))
        D['elbow'].append(np.array(MW @ bone(side + 'ForeArm').head))
        D['tip'].append(p + H @ head)
        D['torso'].append(torso(f))
        # запас — толщина руки, но не больше, чем было в самом движении
        gap = []
        for t in (0.0, 0.35):
            e = Vector(D['elbow'][-1] * (1 - t) + p * t)
            at_, no, _, dist = D['torso'][-1].find_nearest(e)
            gap.append(dist if (e - at_).dot(no) > 0 else -dist)
        D['room'].append(min(0.06, max(min(gap), 0.0)))
        if name == 'Tongs':
            bc = barv.mean(0)
            bd = np.linalg.svd(barv - bc, full_matrices=False)[2][0]
            D['bar'].append((H @ bd, p + H @ bc))
    tip = np.array(D['tip'])
    if name == 'Tongs':
        z = np.array([b[1][2] for b in D['bar']])
        D['touch'] = (z < z[0] + 0.05).astype(float)
    else:
        D['touch'] = ((tip[:, 2] < tip[0, 2] + 0.04) & (np.linalg.norm(tip[:, :2] - tip[0, :2], axis=1) < 0.2)).astype(float)
    D['top'] = head if name != 'Hammer' else grip[(grip - c) @ d > ((grip - c) @ d).max() - 0.13].mean(0)
    if name == 'Hammer':
        D['tip'] = [p + h @ D['top'] for p, h in zip(D['head'], D['hand'])]
    D.update(axes=(along, across, palm), off=np.array(off), point=c, dir=d, out=1.0)
    sc.frame_set(F0)
    q = [np.array(MW @ bone(side + n).head) for n in ('Arm', 'ForeArm', 'Hand')]
    D['len'] = np.linalg.norm(q[1] - q[0]), np.linalg.norm(q[2] - q[1])
    # off хранится для кости с её масштабом: поворот хвата — в осях кисти, метры -> единицы кости
    D['off'] = np.array(hm.inverted() @ world)
    D['bone'] = np.array(hm.inverted() @ (MW @ bone(side + 'Hand').matrix))
    data[name] = D

if 'scan' in a:
    for name in data:
        if name == 'Helmet':
            continue
        for tilt in (0, 12, 24, 36) if name == 'Hammer' else (-24, -12, 0, 12, 24):
            print('SCAN', name, tilt, ' '.join(f'{c}:{solve(name, c, tilt):.0f}' for c in range(-180, 180, 30 if not ARM else 20)))
    sys.exit()
for name in data:
    solve(name, *GRIP.get(name, (0, 0)), save=True)
sc.frame_set(F0)
bpy.ops.wm.save_as_mainfile(filepath=out)
print('OK', out, F0, F1)
