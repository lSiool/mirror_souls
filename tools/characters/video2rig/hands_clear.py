r"""Кисти — снаружи одежды: рука, ушедшая в юбку, выходит из неё кратчайшим путём, локоть при этом сзади, как у человека.

  "$MS_BLENDER" -b <движение.blend> --python hands_clear.py -- <выход.blend> [с-по] [elbow=Right:<с>-<по>] [knee=Left:<с>-<по>]
      [hold=Right:<с>-<по>] [lay=Right:<с>-<по>] [hang=Right:<с>-<по>] [over=Right:<с>-<по>] [brush=Right:<с>-<по>] …

Ролик подгоняется по телу, а юбка модели шире, чем в ролике, и на поднятом колене лежит выше — кисти остаются внутри. На каждом кадре от кисти
наружу (вбок, вперёд, вверх) пускаются лучи: упёрлись в ткань — кисть под ней, и на сколько, столько её и сдвигаем. Путь сглаживается, плечо и
предплечье ставятся под новое место кисти. elbow — кадры, где локоть по ролику встал впереди руки: его сторона берётся от тела (назад, вниз, чуть вбок).
knee — кадры, где ладонь опирается на своё колено: ложится на ткань над ним, пальцы вдоль бедра. hold — ладонь лежит сверху на другом запястье (растирает),
lay — на платье поверх своего бедра, сбоку-спереди, hang — рука висит: кисть продолжает предплечье, ладонь к платью. Читатель video2rig не видит, куда
повёрнута ладонь, поэтому без этих ключей кисть стоит как попало. У такой руки запястье гнётся не больше BEND, пальцы распрямлены на RELAX.
brush — отряхивает платье: ладонь идёт по ткани сверху вниз и к боку, назад — на весу, взмах — STROKE кадров. over — рука ложится на другую и уходит с неё поверху, а не насквозь (ставить во второй запуск, когда обе кисти уже повёрнуты).
Повёрнутую кисть ещё раз вывести из ткани — запустить второй раз только с кадрами. Ставить после skirt_over.py, до elbow_hinge.py. Персонаж лицом к −Y.
"""
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

out, *opt = sys.argv[sys.argv.index('--') + 1:]
GAP = 0.012                 # зазор до ткани, м
FAR = 0.45                  # откуда смотрим на кисть
STANDS = 0.75               # таз выше — стоит: руки уходят только вбок и вперёд
SMOOTH = 2.5                # кадров
BEND = 28                   # градусов: сильнее запястье не гнём
RELAX = {'hold': .3, 'lay': .6, 'hang': .55, 'brush': .6, 'knee': .45}    # доля, на которую пальцы распрямляются
STROKE = 15                 # кадров на взмах, когда отряхивает платье
SKIN = 0.006                # зазор между руками, м
ENTER = 12                  # за сколько кадров ладонь приходит на колено и уходит с него
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
sc = bpy.context.scene
f0, f1 = (int(round(x)) for x in arm.animation_data.action.frame_range)
first, last, elbows, overs, rests = f0, f1, {}, {}, []          # rests: (рука, где лежит, с, по)
for x in opt:
    if '=' in x:
        kind, span = x.split('=')
        side, span = span.split(':')
        span = [min(int(v), f1) for v in span.split('-')]
        if kind in ('elbow', 'over'):
            (elbows if kind == 'elbow' else overs)[side] = span
        else:
            rests.append((side, kind, *span))
    else:
        first, last = (min(int(v), f1) for v in x.split('-'))
update = bpy.context.view_layer.update
bone = lambda s, n: arm.pose.bones[f'mixamorig_{s}{n}']
W = arm.matrix_world
body = max((o for o in bpy.data.objects if o.type == 'MESH' and o.find_armature() == arm and not o.hide_render), key=lambda o: len(o.data.vertices))
names = {g.index: g.name for g in body.vertex_groups}
main = [names[max(v.groups, key=lambda g: g.weight).group] if v.groups else '' for v in body.data.vertices]
cloth = {i for i, n in enumerate(main) if n.startswith('Skirt') or n == 'mixamorig_Hips'}
faces = [tuple(p.vertices) for p in body.data.polygons if all(i in cloth for i in p.vertices)]
hands = {s: [i for i, n in enumerate(main) if n.startswith(f'mixamorig_{s}Hand')][::6] for s in ('Left', 'Right')}

sleeves = {s: [tuple(p.vertices) for p in body.data.polygons if all(main[i].startswith(f'mixamorig_{s}Hand') or main[i] == f'mixamorig_{s}ForeArm' for i in p.vertices)]
           for s in hands}


def verts():
    o = body.evaluated_get(bpy.context.evaluated_depsgraph_get())
    m = o.to_mesh()
    co = np.empty(len(m.vertices) * 3)
    m.vertices.foreach_get('co', co)
    o.to_mesh_clear()
    M = np.array(o.matrix_world)
    return co.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3]


def ways(side, stands):
    o, f, u = Vector((1 if side == 'Left' else -1, 0, 0)), Vector((0, -1, 0)), Vector((0, 0, 1))
    got = [o, o + f * .5, o + f] if stands else [o, o + f, f, f + u, u, o + u, o + f + u]
    return [w.normalized() for w in got]


def depth(tree, points, way, gap=GAP):
    """Насколько надо сдвинуть кисть по way, чтобы вся она была снаружи."""
    most = 0
    for p in points:
        hit = tree.ray_cast(p + way * FAR, -way, FAR + gap)
        if hit[0] is not None:
            most = max(most, FAR - hit[3] + gap)
    return most


frames = list(range(f0, f1 + 1))
cloths, points, rig, arms = [], {'Left': [], 'Right': []}, [], {'Left': [], 'Right': []}
for f in frames:
    sc.frame_set(f)
    v = verts()
    cloths.append(BVHTree.FromPolygons(v.tolist(), faces))
    for s in points:
        points[s].append([Vector(x) for x in v[hands[s]]])
        arms[s].append(BVHTree.FromPolygons(v.tolist(), sleeves[s]) if overs else None)
    rig.append(((W @ arm.pose.bones['mixamorig_Hips'].head).z, {s: (W @ bone(s, 'ForeArm').head, W @ bone(s, 'Hand').head, bone(s, 'Hand').matrix.copy()) for s in points}))
w = np.exp(-np.arange(-8, 9) ** 2 / (2 * SMOOTH ** 2))
w /= w.sum()
ease = lambda x: (lambda c: c * c * (3 - 2 * c))(min(max(x, 0), 1))
inside = np.array([ease((f - first + 6) / 6) * (1 if last >= f1 else ease((last + 6 - f) / 6)) for f in frames])
shift = {}
for s in points:
    way = np.zeros((len(frames), 3))
    for turn in range(7):
        need = np.zeros_like(way)
        left = 0
        for i, f in enumerate(frames):
            if not first <= f <= last:
                continue
            here = Vector(way[i])
            moved = [p + here for p in points[s][i]]
            best = min(((depth(cloths[i], moved, x), k, x) for k, x in enumerate(ways(s, rig[i][0] > STANDS))), key=lambda b: b[0])
            left = max(left, best[0])
            need[i] = np.array(best[2]) * best[0]
        if turn == 0:
            start = left
        if turn == 6:
            break
        pad = np.pad(need, ((8, 8), (0, 0)), mode='edge')
        way += np.stack([sum(pad[i + k] * w[k] for k in range(17)) for i in range(len(frames))]) * (1.35 if turn < 4 else 1.0)
    shift[s] = way * inside[:, None]
    print(f'CLEAR {s}: было внутри до {start * 100:.1f} см, осталось {max(left - GAP, 0) * 100:.1f} см, сдвиг до {np.linalg.norm(shift[s], axis=1).max() * 100:.1f} см')
for s, (a, b) in overs.items():
    o = 'Right' if s == 'Left' else 'Left'
    side = 1 if s == 'Left' else -1
    way = np.zeros((len(frames), 3))
    for turn in range(13):
        need = np.zeros_like(way)
        left = 0
        for i, f in enumerate(frames):
            if not a <= f <= b:
                continue
            along = (rig[i][1][o][1] - rig[i][1][o][0]).normalized()
            up = Vector((0, -.6, 1))
            up = (up - along * up.dot(along)).normalized()
            here = Vector(shift[s][i]) + Vector(way[i]) - Vector(shift[o][i])
            moved = [p + here for p in points[s][i]]
            best = min(((depth(arms[o][i], moved, x, SKIN), k, x) for k, x in enumerate((up, (up + Vector((side * .8, 0, 0))).normalized()))), key=lambda b: b[0])
            left = max(left, best[0])
            need[i] = np.array(best[2]) * best[0]
        if turn == 0:
            start = left
        if turn == 12:
            break
        pad = np.pad(need, ((8, 8), (0, 0)), mode='edge')
        way += np.stack([sum(pad[i + k] * w[k] for k in range(17)) for i in range(len(frames))]) * 1.3
    shift[s] = shift[s] + way
    print(f'CLEAR {s} над другой рукой: было до {start * 100:.1f} см, осталось {max(left - SKIN, 0) * 100:.1f} см, подъём до {np.linalg.norm(way, axis=1).max() * 100:.1f} см')
inv = W.inverted()


def palm(s, y, n):
    """Поворот кисти: пальцы вдоль y, тыльной стороной к n."""
    hand, tip, first_, last_ = (bone(s, x) for x in ('Hand', 'HandMiddle1', 'HandIndex1', 'HandPinky1'))
    R = hand.matrix.to_3x3().inverted()
    fy = (R @ (tip.head - hand.head)).normalized()                                # пальцы и тыльная сторона в осях кисти
    fx = R @ (first_.head - last_.head)
    fn = fy.cross(fx).normalized() * (1 if s == 'Right' else -1)
    n = (n - y * n.dot(y)).normalized()
    a, b = Matrix((fy, fn, fy.cross(fn))).transposed(), Matrix((y, n, y.cross(n))).transposed()
    return (inv.to_3x3() @ b @ a.transposed()).to_quaternion()


def place_on(kind, s, i, a=0):
    """Где запястье и как повёрнута кисть, когда ладонь лежит."""
    side = 1 if s == 'Left' else -1
    if kind == 'hold':
        o = 'Right' if s == 'Left' else 'Left'
        wrist = W @ bone(o, 'Hand').head
        along = (wrist - W @ bone(o, 'ForeArm').head).normalized()
        n = Vector((0, -.6, 1))
        n = (n - along * n.dot(along)).normalized()
        y = n.cross(along).normalized()
        y = (y * (1 if y.x * -side > 0 else -1) + along * .35).normalized()
        return wrist - along * 0.03 + n * 0.05 - y * 0.085, palm(s, y, n)
    hip, knee = W @ bone(s, 'UpLeg').head, W @ bone(s, 'Leg').head
    along = (knee - hip).normalized()
    high = 0
    if kind == 'knee':
        spot, n = knee - along * 0.05, Vector((0, 0, 1))
    elif kind == 'brush':
        part = ((frames[i] - a) % STROKE) / STROKE
        down = ease(part / .55) if part < .55 else 1 - ease((part - .55) / .45)
        high = 0 if part < .55 else np.sin(np.pi * (part - .55) / .45) * .08
        # слева спереди висит мешочек: левая идёт сбоку от него
        spot, n = hip + (knee - hip) * (.6 * down), Vector((side * ((0 if s == 'Right' else .55) + .65 * down), -.8, .1))
    else:
        spot, n = hip + (knee - hip) * 0.5, Vector((side * .75, -.65, .1))
        n = (n - along * n.dot(along)).normalized()
    hit = cloths[i].ray_cast(spot + n * .6, -n)
    if hit[0] is None:
        return None, None
    flat = hit[1] if hit[1].dot(n) > 0 else -hit[1]
    n = (flat + n).normalized()
    y = (along - n * along.dot(n)).normalized()
    return hit[0] + n * (0.045 + high) - y * 0.085, palm(s, y, n)


def calm(x, soft=3):
    w = np.exp(-np.arange(-8, 9) ** 2 / (2 * soft ** 2))
    w /= w.sum()
    return np.stack([np.convolve(np.pad(x[:, c], 8, mode='edge'), w, 'valid') for c in range(x.shape[1])], 1)


def path(s, kind, a, b):
    """Место и поворот по кадрам вместе с подходом и уходом: вне своих кадров — ближайшее место с опорой."""
    run = range(max(a - ENTER, f0), min(b + ENTER, f1) + 1)
    got = {}
    for f in run:
        if a <= f <= b:
            sc.frame_set(f)
            place, turn = place_on(kind, s, f - f0, a)
            if place is not None:
                got[f] = (place, turn)
    near = [got[min(got, key=lambda g: abs(g - f))] for f in run]
    P, Q = np.array([x[0][:] for x in near]), np.array([x[1][:] for x in near])
    for k in range(1, len(Q)):
        Q[k] *= np.sign(Q[k] @ Q[k - 1]) or 1
    P, Q = (calm(x, 1 if kind == 'brush' else 3) for x in (P, Q))
    return {f: (Vector(P[k]), Quaternion(Q[k]).normalized()) for k, f in enumerate(run)}


near_to = lambda q, to: q if q.dot(to) >= 0 else -q
FINGERS = [f'Hand{n}{k}' for n in ('Index', 'Middle', 'Ring', 'Pinky') for k in (1, 2, 3)]
# рука, которая держится за другую, ставится второй: другая к этому времени уже на месте
for s in sorted(points, key=lambda s: any(x[0] == s and x[1] == 'hold' for x in rests)):
    mine = [(kind, a, b, None if kind == 'hang' else path(s, kind, a, b)) for o, kind, a, b in rests if o == s]
    side = 1 if s == 'Left' else -1
    for i, f in enumerate(frames):
        sc.frame_set(f)
        natural = 0.0
        if s in elbows:
            a, b = elbows[s]
            natural = ease((f - a + 8) / 8) * (1 if b >= f1 else ease((b + 8 - f) / 8))
        weigh = [(kind, ease((f - a + ENTER) / ENTER) * (1 if b >= f1 else ease((b + ENTER - f) / ENTER)), where) for kind, a, b, where in mine]
        go = Vector(shift[s][i])
        if go.length < 1e-4 and natural == 0 and not any(x[1] for x in weigh):
            continue
        up, fore, hand = (bone(s, n) for n in ('Arm', 'ForeArm', 'Hand'))
        elbow, wrist, held = rig[i][1][s]
        turn = held.to_quaternion()
        for kind, much, where in weigh:
            if much > 0 and where:
                place, flat = where[f]
                go = go.lerp(place - wrist, much)
                turn = turn.slerp(near_to(flat, turn), much)
        a = W @ up.head
        long, low = (W @ fore.head - a).length, (W @ hand.head - W @ fore.head).length
        way = wrist + go - a
        d = min(way.length, (long + low) * 0.985)
        way.normalize()
        pole = (elbow + go * .5 - a)
        pole = (pole - way * pole.dot(way)).normalized()
        back = Vector((side * .45, .85, -.3))
        back = (back - way * back.dot(way)).normalized()
        pole = pole.lerp(back, natural).normalized()
        k = (long * long + d * d - low * low) / (2 * d)
        for b, tip, to in ((up, fore, a + way * k + pole * max(long * long - k * k, 0) ** .5), (fore, hand, a + way * d)):
            m = b.matrix.copy()
            to = inv @ to
            b.rotation_mode = 'QUATERNION'
            b.matrix = Matrix.LocRotScale(m.translation, (tip.head - m.translation).rotation_difference(to - m.translation) @ m.to_quaternion(), m.to_scale())
            update()
        line = (W @ hand.head - W @ fore.head).normalized()
        for kind, much, where in weigh:
            if kind == 'hang' and much > 0:
                turn = turn.slerp(near_to(palm(s, (line + Vector((0, -.1, 0))).normalized(), Vector((side, -.3, 0))), turn), much)
        put = lambda q: setattr(hand, 'matrix', Matrix.LocRotScale(hand.matrix.translation, q, hand.matrix.to_scale()))
        put(turn)
        update()
        loose = max((much for kind, much, where in weigh if kind != 'knee'), default=0)
        points_to = (W @ bone(s, 'HandMiddle1').head - W @ hand.head).normalized()
        bend = points_to.angle(line)
        if loose > 0 and bend > np.radians(BEND):
            fix = Quaternion(points_to.cross(line).normalized(), (bend - np.radians(BEND)) * loose)
            put((inv.to_quaternion() @ fix @ W.to_quaternion()) @ turn)
            update()
        for b in (up, fore, hand):
            b.keyframe_insert('rotation_quaternion', frame=f)
        easy = max((much * RELAX[kind] for kind, much, where in weigh), default=0)
        if easy > 0:
            for n in FINGERS:
                b = arm.pose.bones.get(f'mixamorig_{s}{n}')
                if b:
                    b.rotation_mode = 'QUATERNION'
                    b.rotation_quaternion = near_to(b.rotation_quaternion, Quaternion()).slerp(Quaternion(), easy)
                    b.keyframe_insert('rotation_quaternion', frame=f)
bpy.ops.wm.save_as_mainfile(filepath=out)
