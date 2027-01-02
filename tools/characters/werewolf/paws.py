r"""Лапы оборотня поверх любого клипа: ладони и пальцы на полу, загребающие когти, приземление на носок.

  "$MS_BLENDER" -b --factory-startup --python tools/characters/werewolf/paws.py -- <клип.blend> <выход.blend> [Right=кадр:хват,…] [Left=…] [low=0.34] [lean=0] [front=1] [air=Right] [pin=Right:58-80[:end]] [gait=0.012] [land=5] [split=0.06] [from=поза.json] [to=поза.json] [ease=9] [back=1] [calm=1] [kneel=18-25 lie=72-80] [swing=Right:46,50,55,96[/Left:…]] [loose=Right:15[:1.3:0.55:0][/Left:…]] [pose=поза.json]

В роликах пальцев не разобрать и кисть в ударе смазана, поэтому их ведёт этот скрипт: пальцы — одним веером, ладонь от замаха до конца
удара смотрит туда, куда бьёт (место удара — по ключам хвата: от последнего -1 до загрёба), рука обходит корпус, колено и стопа — в одну сторону. Хват: -1 — ладонь раскрыта, 0 — как в покое, 1 — загрёб когтями.
Кисть у пола встаёт сама (по фото руки автора): ладонь домиком, в пальце каждый сустав ниже прежнего и все в одной плоскости,
пола касается только кончик когтя; пока стоит — не скользит. lean — сдвинуть корпус вперёд над лапами (доли роста);
front — кисти смотрят ровно вперёд, как бы ни был повёрнут корпус. air — эта лапа бьёт низко над полом, но не опирается
(air=Right — всё движение; air=Right:8-54/Left:3-9 — между этими кадрами, в остальное время стоит; третье число — переступает дугой такой высоты). pin — между этими кадрами лапа прижата к полу на одном месте (end — на том, где кончит движение). gait — ходьба
на четвереньках (после gait.py): кисть стоит, пока движется медленнее (доли роста за кадр), иначе переступает с подъёмом. Лапа у пола стоит на
подушечках и пальцах, пятка поднята, колено пола не касается; таз не ниже low (доли роста).
land — за сколько кадров до касания носок идёт вниз: в прыжке мало, иначе стопы готовятся к полу весь полёт; split — развести ноги в полёте (доли роста).
pose — записать первый кадр как исходную позу; from, to — начать и кончить ровно в записанной: тогда приёмы стыкуются без рывка, ease — за сколько кадров к ней приходит; back — кончить в ней же, но спиной вперёд (разворот). loose — рука расслаблена с этого кадра до конца: висит и качается за корпусом, как на пружине (качаний в секунду, затухание 0–1, отведена в сторону), кисть — как в стойке; из ролика она читается рывками. swing — дорога руки: между этими кадрами плечо и предплечье идут одной плавной кривой, как видит их грудь (51@50 — поза кадра 50 на 51-м; 20@a~b~c~d~e~f — своя поза: плечо и предплечье наружу, вперёд, вверх);
на смазе ролик читается рывками, и отвод от корпуса добавляет своих. kneel, lie — смерть: между этими кадрами падает на колени и ложится, дальше ноги и таз — как в ролике, тело на полу. calm — ладони смотрят к бёдрам, как в крайних кадрах: в ролике они вывернуты.
"""
import json
import math
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

P = 'mixamorig_'
FINGERS = ('Index', 'Middle', 'Ring', 'Thumb')
IDLE = -0.35
PRONATE = math.radians(85)                              # дальше предплечье не выкручивается
REACH = 0.955                                           # опорная нога не вытягивается в струну: таз опускается
SPARE = 14                                              # кадры неподвижной позы по краям: сглаживание не тянет стойку в движение
WIDER = 0.05                                            # опорные кисти шире, чем в ролике: мимо колена и из-под груди
ROOM = 0.9                                              # какую долю толщины руки держать над корпусом
CURL = ((-1, (4, 20, 46)), (IDLE, (16, 42, 74)), (0.5, (32, 68, 104)), (1, (44, 86, 126)))   # хват: наклон фаланг к ладони, градусы
SPLAY = {'Index': (-15, -11, -8), 'Middle': (0, 0, 0), 'Ring': (16, 12, 9)}   # веер свободной кисти: градусы вбок по фалангам
THUMB_OPEN, THUMB_CLAW = (-8, -8, -8), (15, 20, 15)
WRIST_OPEN, WRIST_CLAW = 12, 28                         # кисть отгибается в замахе и подворачивается в ударе
PALM_PITCH = math.radians(34)                           # ладонь домиком: запястье выше костяшек, вес на концах пальцев
KNUCKLE = 0.056                                         # костяшки над полом; дальше каждый сустав ниже прежнего, коготь — на полу
FAN = {'Thumb': 62, 'Index': 20, 'Middle': 0, 'Ring': -24}   # веер стоящей кисти: градусы внутрь от её направления
STEEPER = math.radians(8)                               # настолько первая фаланга положе второй
LANDING = 14                                            # за сколько кадров до касания носок уже внизу
HEEL = 0.8                                              # синус наклона плюсны у стоящей лапы


def ease(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)


def turn(a, b):
    return a.normalized().rotation_difference(b.normalized()).to_matrix()


def flat(v):
    return Vector((v.x, v.y, 0))


def blurred(a, r=2):
    return [sum(a[max(0, i - r):i + r + 1]) / len(a[max(0, i - r):i + r + 1]) for i in range(len(a))]


def along(table, x):
    for (a, p), (b, q) in zip(table, table[1:]):
        if x <= b:
            k = max(0.0, (x - a) / (b - a))
            return [u + (v - u) * k for u, v in zip(p, q)]
    return list(table[-1][1])


def angle(a, b, axis):
    """Угол от a к b вокруг axis, со знаком."""
    a, b = a - axis * a.dot(axis), b - axis * b.dot(axis)
    return math.atan2(axis.dot(a.cross(b)), a.dot(b))


def hanging(ways, chests, since, hz, damp, wide):
    """Расслабленная рука: с кадра since плечо и предплечье тянутся к стойке, как грузы на пружине, — отстают от корпуса и качаются. wide — насколько она
    отведена в сторону, мимо бедра (к концу движения сходит на нет). Направления в мире."""
    def yaw(q):
        d = flat(q @ Vector((0, -1, 0)))
        return turn(Vector((0, -1, 0)), d) if d.length > 0.2 else Matrix.Identity(3)

    home = [chests[0].inverted() @ v for v in ways[0]]
    upright = [yaw(chests[0]).inverted() @ v for v in ways[0]]
    out = [[v.copy() for v in w] for w in ways]
    since = max(since, 1)
    now = [v.copy() for v in ways[since - 1]]
    speed = [a - b for a, b in zip(ways[since - 1], ways[max(since - 2, 0)])]
    parts, stiff = 8, (2 * math.pi * hz / 24) ** 2
    for i in range(since, len(ways)):
        aside = chests[i] @ Vector((wide * ease((len(ways) - SPARE - i) / 12), 0, 0))
        for k in (0, 1):
            aim = ((chests[i] @ home[k]).lerp(yaw(chests[i]) @ upright[k], 0.5) + aside).normalized()   # наполовину за корпусом, наполовину отвесно
            for _ in range(parts):
                speed[k] += ((aim - now[k]) * stiff - speed[k] * 2 * damp * stiff ** 0.5) / parts
                now[k] = (now[k] + speed[k] / parts).normalized()
            out[i][k] = now[k].copy()
    return out


def joint(s0, hint, end, a, c):
    """Колено или локоть между s0 и end при длинах a и c, в сторону hint; и досягаемый конец."""
    gap = end - s0
    to, r = gap.normalized(), min(max(gap.length, abs(a - c) + 0.02), (a + c) * 0.985)
    bend = hint - s0
    bend = (bend - to * bend.dot(to)).normalized()
    x = (a * a - c * c + r * r) / (2 * r)
    return s0 + to * x + bend * max(a * a - x * x, 0) ** 0.5, s0 + to * r


def smooth_path(x, y):
    """Плавная кривая через точки без выбросов за них (Фрич — Карлсон)."""
    slope = [(y[i + 1] - y[i]) / (x[i + 1] - x[i]) for i in range(len(x) - 1)]
    lean = [slope[0]] + [0.0 if a * b <= 0 else 3 * (x[i + 2] - x[i]) / ((2 * x[i + 2] - x[i + 1] - x[i]) / a + (x[i + 2] + x[i + 1] - 2 * x[i]) / b)
                         for i, (a, b) in enumerate(zip(slope, slope[1:]))] + [0.0]

    def at(v):
        i = max(k for k in range(len(x) - 1) if x[k] <= v)
        h = x[i + 1] - x[i]
        t = (v - x[i]) / h
        return (y[i] * (1 + 2 * t) * (1 - t) ** 2 + lean[i] * h * t * (1 - t) ** 2
                + y[i + 1] * t * t * (3 - 2 * t) + lean[i + 1] * h * t * t * (t - 1))
    return at


def unwound(angles):
    """Углы без скачка через пол-оборота, ближе к нулю целиком."""
    out = []
    for x in angles:
        out.append(x if not out else out[-1] + (x - out[-1] + math.pi) % (2 * math.pi) - math.pi)
    shift = round(sorted(out)[len(out) // 2] / (2 * math.pi)) * 2 * math.pi
    return [x - shift for x in out]


def planted(spots, w, r=6):
    """Пока лапа стоит, она не скользит: место — середина соседних кадров касания; на входе и выходе — плавно."""
    still = []
    for i, p in enumerate(spots):
        on = [spots[k] for k in range(max(0, i - r), min(len(w), i + r + 1)) if w[k] > 0.5] or [p]
        still.append([sorted(q[a] for q in on)[len(on) // 2] for a in (0, 1)])
    xs, ys = (blurred([q[a] for q in still], 3) for a in (0, 1))
    return [Vector((*flat(p).lerp(Vector((x, y, 0)), k).xy, p.z)) for p, x, y, k in zip(spots, xs, ys, w)]


def stepping(path, floor, slow):
    """Путь кисти в ходьбе: стоянки на одном месте и шаги между ними с подъёмом; второе — насколько она стоит."""
    n = len(path)
    go = [(path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).xy.length / (min(i + 1, n - 1) - max(i - 1, 0)) > slow for i in range(n)]
    spans = []
    for i in range(n):
        if go[i]:
            if spans and i - spans[-1][1] <= 2:
                spans[-1][1] = i
            else:
                spans.append([i, i])
    spans = [x for x in spans if x[1] - x[0] > 2]
    edges, rests = [0, *(e for x in spans for e in x), n - 1], []
    out, on = [None] * n, [1.0] * n
    for a, b in zip(edges[::2], edges[1::2]):
        rests.append(Vector((*(sorted(p[k] for p in path[a:b + 1])[(b - a) // 2] for k in (0, 1)), floor)))
        out[a:b + 1] = [rests[-1].copy() for _ in range(a, b + 1)]
    for (a, b), p, q in zip(spans, rests, rests[1:]):
        for i in range(a, b + 1):
            t = (i - a) / (b - a)
            at = path[i] + (p - path[a]) * (1 - ease((i - a) / 5)) + (q - path[b]) * (1 - ease((b - i) / 5))
            at.z = max(at.z, floor + min(0.06, (q - p).length * 0.12) * math.sin(math.pi * t) ** 0.8)
            out[i], on[i] = at, max(0.0, 1 - min(i - a, b - i) / 3)
    print('ШАГИ КИСТИ', [tuple(x) for x in spans])
    return out, on


def main():
    args = sys.argv[sys.argv.index('--') + 1:]
    keys = {k: v for k, v in (a.split('=') for a in args[2:])}
    low, lean = float(keys.pop('low', 0.34)), float(keys.pop('lean', 0))
    step = float(keys.pop('gait', 0))
    first, final, save, back_turn = (keys.pop(k, '') for k in ('from', 'to', 'pose', 'back'))
    soft = int(keys.pop('ease', 9))
    calm, swing = bool(keys.pop('calm', 0)), dict(x.split(':') for x in keys.pop('swing', '').split('/') if x)
    loose_arm = {x[0]: [float(v) for v in x[1:]] + [1.3, 0.55, 0.0][len(x) - 2:] for x in (y.split(':') for y in keys.pop('loose', '').split('/') if y)}
    landing, split = float(keys.pop('land', LANDING)), float(keys.pop('split', 0))
    front, air = bool(keys.pop('front', 0)), [x.split(':') for x in keys.pop('air', '').split('/') if x]
    pins = [x.split(':') for x in keys.pop('pin', '').split('/') if x]
    fall = [[int(x) for x in keys.pop(k, '9998-9999').split('-')] for k in ('kneel', 'lie')]
    bpy.ops.wm.open_mainfile(filepath=args[0])
    sc, rig = bpy.context.scene, bpy.data.objects['Werewolf_Rig']
    body = bpy.data.objects['Werewolf']
    bones = rig.data.bones
    order = [b.name for b in bones]
    rest = {b.name: b.matrix_local.copy() for b in bones}
    at = {n: m.translation.copy() for n, m in rest.items()}
    way = {b.name: b.tail_local - b.head_local for b in bones}
    spare = 0 if step else SPARE
    frames = list(range(sc.frame_start - spare, sc.frame_end + spare + 1))
    down_, flat_ = ([ease((f - a) / (b - a)) for f in frames] for a, b in fall)   # упал на колени; лежит
    clip = []
    for f in frames:
        sc.frame_set(max(sc.frame_start, min(sc.frame_end, f)))
        clip.append({b.name: b.matrix.copy() for b in rig.pose.bones})
    group = {g.index: g.name for g in body.vertex_groups}

    hands = {}
    for side in ('Left', 'Right'):
        hand = P + side + 'Hand'
        row = at[hand + 'Ring1'] - at[hand + 'Index1']
        ahead = (at[hand + 'Middle1'] - at[hand]).normalized()
        palm = ahead.cross(row).normalized()
        if palm.dot(at[hand + 'Thumb3'] - at[hand]) < 0:
            palm.negate()
        claw = {f: [] for f in FINGERS}                     # кожа последней фаланги — по ней коготь ставится на пол
        for v in body.data.vertices:
            n = group[max(v.groups, key=lambda g: g.weight).group] if len(v.groups) else ''
            if n.startswith(hand) and n.endswith('3'):
                own = max(g.weight for g in v.groups) / sum(g.weight for g in v.groups)
                claw[n.removeprefix(hand)[:-1]].append((v.co - at[n], v.co - at[n[:-1] + '2'], own))
        hinge = {}
        for f in FINGERS:
            d = [way[f'{hand}{f}{i}'].normalized() for i in (1, 2, 3)]
            hinge[f] = (d[0].cross(d[1]) + d[1].cross(d[2])).normalized()
        across = ahead.cross(palm).normalized()            # вокруг неё кисть подворачивается к ладони
        hands[side] = dict(ahead=ahead, palm=palm, lift=KNUCKLE + (at[hand + 'Middle1'] - at[hand]).length * math.sin(PALM_PITCH), claw=claw, hinge=hinge, across=across)
        print('КИСТЬ', side, 'ладонь', [round(x, 2) for x in palm], 'запястье над полом', round(hands[side]['lift'], 3))

    def grip(side, f):
        line = [(-999, IDLE)] + [tuple(float(x) for x in k.split(':')) for k in keys.get(side, '').split(',') if k] + [(9999, IDLE)]
        for (a, x), (b, y) in zip(line, line[1:]):
            if a <= f <= b:
                return y if b > 9000 and a < 0 else (x if b > 9000 else y if a < 0 else x + (y - x) * ease((f - a) / (b - a)))
        return IDLE

    def strikes(side):
        """Удары лапы по ключам: замах с, раскрыта до, загрёб, отпустила."""
        line = [tuple(float(x) for x in k.split(':')) for k in keys.get(side, '').split(',') if k]
        out = []
        for i in range(1, len(line)):
            if line[i - 1][1] <= -0.9 and line[i][1] > -0.9:
                hit = next((k for k in range(i, len(line)) if line[k][1] > 0.25), None)
                if hit is None:
                    continue
                first = next(k for k in range(i - 1, -1, -1) if k == 0 or line[k - 1][1] > -0.9)
                end = next((k for k in range(hit, len(line)) if line[k][1] < 0), len(line) - 1)
                out.append([line[k][0] - frames[0] for k in (max(first - 1, 0), first, i - 1, hit, end)])
        return out

    # Тело, которое рука обходит: кожа торса, головы и ног в каждом кадре, без самих плеч
    shoulders = [at[P + s + 'Arm'] for s in ('Left', 'Right')]
    main_bone = [group[max(v.groups, key=lambda g: g.weight).group] if len(v.groups) else '' for v in body.data.vertices]
    trunk = tuple(P + n for n in ('Hips', 'Spine', 'Spine1', 'Spine2', 'Neck', 'Head', 'LeftUpLeg', 'RightUpLeg', 'LeftLeg', 'RightLeg', 'LeftFoot', 'RightFoot'))
    shell = [i for i, v in enumerate(body.data.vertices) if main_bone[i] in trunk and min((v.co - c).length for c in shoulders) > 0.085]
    number = {i: k for k, i in enumerate(shell)}
    shell_faces = [tuple(number[i] for i in p.vertices) for p in body.data.polygons if all(i in number for i in p.vertices)]
    spot4 = np.array([(*body.data.vertices[i].co, 1) for i in shell])
    share = np.zeros((len(shell), len(order)))
    for k, i in enumerate(shell):
        for g in body.data.vertices[i].groups:
            if group[g.group] in rest:
                share[k, order.index(group[g.group])] = g.weight
    used = [j for j in range(len(order)) if share[:, j].any()]
    share = share[:, used] / share[:, used].sum(1, keepdims=True)
    back = [np.array(rest[order[j]].inverted()) for j in used]

    def skin(m, tree=True):
        moved = sum(share[:, k:k + 1] * (spot4 @ (np.array(m[order[j]]) @ back[k]).T) for k, j in enumerate(used))
        return BVHTree.FromPolygons(moved[:, :3].tolist(), shell_faces) if tree else [Vector(v) for v in moved[:, :3]]

    thick = {}
    for side in ('Left', 'Right'):
        for n in ('Arm', 'ForeArm'):
            b, d = P + side + n, way[P + side + n]
            near_bone = [(v.co - at[b], (v.co - at[b]).dot(d) / d.length_squared) for v, g in zip(body.data.vertices, main_bone) if g == b]
            for t in (0.5, 0.7, 0.9) if n == 'Arm' else (0.1, 0.4, 0.7, 0.95, 1.2):
                r = sorted((p - d * k).length for p, k in near_bone if abs(k - t) < 0.12)
                thick[b, t] = 0.035 if t > 1 else r[int(len(r) * 0.6)] if r else 0.03   # 1.2 — ладонь

    def clear(m, tree, side, elbow, wrist, fixed):
        """Локоть и запястье, при которых рука не входит в корпус: наружу — вперёд или в свою сторону, где ближе."""
        s0, s = m[P + side + 'Arm'].translation, 1 if side == 'Left' else -1
        a, c = (elbow - s0).length, (wrist - elbow).length
        chest = m[P + 'Spine2'].to_3x3() @ rest[P + 'Spine2'].to_3x3().inverted()
        ways_out = [(chest @ Vector(v)).normalized() for v in ((0, -1, 0), (0.7 * s, -0.7, 0), (s, 0, 0), (0.6 * s, 0.8, 0))]
        ways_out, room = (ways_out[2:], 0.35) if fixed else (ways_out, ROOM)   # опорный локоть — в сторону и назад
        for _ in range(16):
            worst = None
            for (b, t), r in thick.items():
                if not b.startswith(P + side):
                    continue
                upper = b.endswith(side + 'Arm')
                p = s0.lerp(elbow, t) if upper else elbow.lerp(wrist, t)
                hit, normal, _, d = tree.find_nearest(p, 0.25)
                if hit is None or d < 1e-6 or abs((p - hit).normalized().dot(normal)) < 0.5:
                    continue
                if (p - hit).dot(normal) < 0:                # внутри: кратчайший выход из разрешённых
                    exits = [(got[3], v) for v in ways_out for got in [tree.ray_cast(p, v)] if got[0] is not None and got[1].dot(v) > 0]
                    deep, out = min(exits, key=lambda e: e[0]) if exits else (d, ways_out[0])
                    deep += r * room
                else:
                    deep, out = r * room - d, normal
                if deep > 0.002 and (worst is None or deep > worst[0]):
                    worst = (deep, out, upper, t)
            if worst is None:
                break
            deep, out, upper, t = worst
            step = out * min(deep, 0.05) * 0.7
            if fixed:
                elbow = joint(s0, elbow + step * (1 / t if upper else 1), wrist, a, c)[0]
            else:
                elbow = s0 + (elbow + step * (1 / t if upper else 1) - s0).normalized() * a
                wrist = elbow + (wrist + step * (1 / t if upper else 1.2) - elbow).normalized() * c
        return elbow, wrist

    # Таз не ложится на пол: ниже порога — мягко
    rise = []
    for m in clip:
        z = m[P + 'Hips'].translation.z
        rise.append(low + 0.05 * math.log1p(math.exp((z - low) / 0.05)) - z)
    sunk = [max(0.0, -min(v.z for v in skin(m, False))) if k else 0.0 for m, k in zip(clip, down_)]   # упавшее тело лежит на полу, а не в нём
    sunk = blurred([max(sunk[max(0, i - 2):i + 3]) for i in range(len(sunk))], 2)
    rise = blurred([r * (1 - k) + u * k for r, k, u in zip(rise, down_, sunk)], 2)
    for m, up in zip(clip, rise):
        for n in order:
            m[n] = Matrix.Translation((0, 0, up)) @ m[n]
    spots, near, toe_first = {}, {}, {}
    for side in ('Left', 'Right'):
        ball, hand = P + side + 'ToeBase', P + side + 'Hand'
        floor = at[ball].z
        feet = [m[ball].translation - Vector((0, 0, up * max(0.0, 1 - (m[ball].translation.z - up - floor) / 0.1))) for m, up in zip(clip, rise)]
        near[ball] = [w * (1 - k) for w, k in zip(blurred([ease(1 - (p.z - floor) / 0.1) for p in feet]), down_)]
        spots[ball] = planted(feet, near[ball])
        # Опускается — носок вниз и пятка вверх ещё в воздухе: касается первым носок
        land = [k for k in range(1, len(feet)) if near[ball][k - 1] < 0.5 <= near[ball][k]]
        toe_first[ball] = [max([w] + [ease(1 - (k - j - min(4, landing * 2 / 7)) / landing) for k in land if k >= j]) for j, w in enumerate(near[ball])]
        toe_first[ball] = [w * (1 - k) for w, k in zip(toe_first[ball], down_)]
        wrist = [m[hand].translation - Vector((0, 0, up)) for m, up in zip(clip, rise)]
        loose = [tuple(int(k) for k in x[1].split('-')) if len(x) > 1 else (-999, 9999) for x in air if x[0] == side]
        held = [0.0 if any(a <= f <= b for a, b in loose) else 1.0 for f in frames]
        near[hand] = [min(1.0, w / 0.9) * k for w, k in zip(blurred([ease((0.28 - p.z) / 0.1) for p in wrist]), held if 0.0 not in held or 1.0 not in held else blurred(held, 2))]
        spots[hand] = planted([m[hand].translation for m in clip], near[hand])
        for who, span, *last in pins if not step else ():   # прижата к полу, где стояла в начале (end — где встанет в конце), хотя в ролике уже поднимается
            if who == side:
                a, b = (int(k) for k in span.split('-'))
                put = spots[hand][-1 if last else frames.index(a)].copy()
                on = blurred([1.0 if a <= f <= b else 0.0 for f in frames], 2)
                near[hand] = [max(w, k) for w, k in zip(near[hand], on)]
                spots[hand] = [p.lerp(put, k) for p, k in zip(spots[hand], on)]
        for x in air:                                    # переступает: дугой над полом
            if x[0] == side and len(x) > 2:
                a, b = (int(k) for k in x[1].split('-'))
                for f, p in zip(frames, spots[hand]):
                    if a - 2 <= f <= b + 2:
                        p.z = max(p.z, hands[side]['lift'] + float(x[2]) * math.sin(math.pi * (f - a + 2) / (b - a + 4)))
        if step:
            spots[hand], near[hand] = stepping([m[hand].translation.copy() for m in clip], hands[side]['lift'], step)
        for n in (ball, hand):
            on = [f for f, w in zip(frames, near[n]) if w > 0.9]
            print('ОПОРА', n.removeprefix(P), on[:1], on[-1:], len(on))

    for m in clip if lean else ():
        ahead = flat(m[P + 'Hips'].to_3x3() @ rest[P + 'Hips'].to_3x3().inverted() @ Vector((0, -1, 0))).normalized()
        for n in order:
            m[n] = Matrix.Translation(ahead * lean) @ m[n]

    poles, lowest, slacks = {}, {}, {}

    def stood(hand, finger, h, lay_to, s, spot):
        """Повороты фаланг стоящего пальца: одна отвесная плоскость, каждая следующая круче, коготь касается пола."""
        names = [f'{hand}{finger}{k}' for k in (1, 2, 3)]
        out = Matrix.Rotation(math.radians(-FAN[finger] * s), 3, 'Z') @ lay_to
        fold = out.cross(Vector((0, 0, -1)))

        def lay(n, angle):
            along = out * math.cos(angle) - Vector((0, 0, math.sin(angle)))
            d = way[n].normalized()
            side = (h['hinge'][finger] - d * h['hinge'][finger].dot(d)).normalized()
            return Matrix((along, fold, along.cross(fold))).transposed() @ Matrix((d, side, d.cross(side)))

        sizes = [way[n].length for n in names]
        mean = math.asin(max(0.05, min(0.95, spot.z / sum(sizes))))
        bent = [lay(names[0], max(mean - STEEPER, 0.05)), lay(names[1], mean)]
        z2 = spot.z + (bent[0] @ way[names[0]]).z
        z = z2 + (bent[1] @ way[names[1]]).z
        a, b = -0.2, math.radians(88)
        for _ in range(14):                                # круче — коготь ниже: ищем, где он касается пола
            mid = (a + b) / 2
            turned = lay(names[2], mid)
            dip = min(k * (z + (turned @ p).z) + (1 - k) * (z2 + (bent[1] @ q).z) for p, q, k in h['claw'][finger])
            a, b = (mid, b) if dip > 0.001 else (a, mid)
        return bent + [lay(names[2], a)]

    def limb(m, key, up, mid, end, goal, usual, own=0.0):
        """Две кости дотягивают end до goal; колено или локоть от кадра к кадру не прыгает."""
        s = m[up].translation.copy()
        a, c = (at[mid] - at[up]).length, (at[end] - at[mid]).length
        gap = goal - s
        to, r = gap.normalized(), min(max(gap.length, abs(a - c) + 0.02), (a + c) * 0.985)
        bend = m[mid].translation - s + usual * 0.12
        bend = (bend - to * bend.dot(to)).normalized()
        if key in poles:
            bend = poles[key].lerp(bend, 0.25)
            bend = (bend - to * bend.dot(to)).normalized()
        poles[key] = bend
        x = (a * a - c * c + r * r) / (2 * r)
        knee, tip = s + to * x + bend * max(a * a - x * x, 0) ** 0.5, s + to * r
        for n, now, where in ((up, knee - s, s), (mid, tip - knee, knee)):
            if 'Leg' in n:                                 # поворот вокруг кости — по плоскости колена, не из ролика: там голень прокручивалась
                fold = (knee - s).cross(tip - knee).normalized()
                flat_rest = way[up].cross(way[mid]).normalized()
                now, old = now.normalized(), way[n].normalized()
                turned = Matrix((now, fold, now.cross(fold))).transposed() @ Matrix((old, flat_rest, old.cross(flat_rest)))
                turned = turned @ rest[n].to_3x3()
                if own:                                    # упал: нога почти прямая, плоскости колена нет — как в ролике
                    here = m[n].to_3x3() @ rest[n].to_3x3().inverted() @ way[n]
                    turned = turned.to_quaternion().slerp((turn(here, now) @ m[n].to_3x3()).to_quaternion(), own).to_matrix()
                m[n] = Matrix.Translation(where) @ turned.to_4x4()
                continue
            here = m[n].to_3x3() @ rest[n].to_3x3().inverted() @ way[n]
            m[n] = Matrix.Translation(where) @ (turn(here, now) @ m[n].to_3x3()).to_4x4()
        return tip

    # Куда смотрит стопа и гнётся колено: одна сторона на всю ногу, пока лапа стоит — не вертится
    ahead = [flat(m[P + 'Hips'].to_3x3() @ rest[P + 'Hips'].to_3x3().inverted() @ Vector((0, -1, k))).normalized() for m, k in zip(clip, down_)]
    toe_way = {}
    for side in ('Left', 'Right'):
        ball, ways = P + side + 'ToeBase', []
        for i, m in enumerate(clip):
            gap = flat(spots[ball][i] - m[P + side + 'UpLeg'].translation)
            k = ease(gap.dot(ahead[i]) / 0.25)
            ways.append(ahead[i] + gap.normalized() * k * 0.8)
        ways = [Vector(v).normalized() for v in zip(*(blurred([w[a] for w in ways], 3) for a in range(3)))]
        i = 0
        while i < len(ways):
            j = i
            while j < len(ways) and near[ball][j] > 0.5:
                j += 1
            if j - i > 2:
                ways[i:j] = [sum(ways[i:j], Vector()).normalized()] * (j - i)
            i = max(j, i + 1)
        toe_way[ball] = [Vector(v).normalized() for v in zip(*(blurred([w[a] for w in ways], 2) for a in range(3)))]

    def hock_goal(i, side):
        """Плюсна: поворот и место пятки над подушечками."""
        m, hock, ball = clip[i], P + side + 'Foot', P + side + 'ToeBase'
        w, goal = near[ball][i], spots[ball][i].copy()
        goal.z = max(goal.z, at[ball].z) * (1 - w) + at[ball].z * w
        rot = m[hock].to_3x3() @ rest[hock].to_3x3().inverted()
        shank = -(rot @ (at[ball] - at[hock])).normalized()
        steep = max(min(shank.z, 0.97), HEEL)
        facing = toe_way[ball][i]
        yaw = turn(Vector((0, -1, 0)), facing)
        flatfoot = -(at[ball] - at[hock]).normalized()       # без скручивания: плюсна и пальцы в одной плоскости
        stand = yaw @ turn(flatfoot, Vector((0, (1 - steep ** 2) ** 0.5, steep)))
        rot = rot.to_quaternion().slerp(stand.to_quaternion(), toe_first[ball][i]).to_matrix()
        heel = goal - rot @ (at[ball] - at[hock])
        trail = up_there[i] * (1 - toe_first[ball][i])
        if trail > 0:                                    # в полёте стопа тянется назад вслед за ногой, а не свисает
            foot = rot @ (at[ball] - at[hock])
            line = (heel - m[P + side + 'UpLeg'].translation).normalized()
            rot = Matrix.Identity(3).to_quaternion().slerp(turn(foot, line).to_quaternion(), 0.75 * trail).to_matrix() @ rot
        return rot, heel

    for side, s in (('Left', 1), ('Right', -1)):
        n = P + side + 'Hand'
        aside = blurred([WIDER * s * w for w in near[n]], 3)
        mean = sum(ahead, Vector()).normalized()
        for p, d in zip(spots[n], aside):
            p += Vector((-mean.y, mean.x, 0)) * d

    up_there = [0.0] * len(clip)
    if split:                                            # в полёте одна нога впереди, другая тянется сзади и выше
        up_there = blurred([ease(1 - 1.5 * max(a, b)) for a, b in zip(near[P + 'LeftToeBase'], near[P + 'RightToeBase'])], 3)
        for side, s, forth, high in (('Left', 1, 1.3, -0.3), ('Right', -1, -0.5, 1.0)):
            for p, w, way_on in zip(spots[P + side + 'ToeBase'], up_there, ahead):
                p += (way_on * forth + Vector((-way_on.y, way_on.x, 0)) * s * 0.4 + Vector((0, 0, high))) * split * w

    drops = []
    for i, m in enumerate(clip):
        need = 0.0
        for side in ('Left', 'Right'):
            hip, knee, hock = (P + side + b for b in ('UpLeg', 'Leg', 'Foot'))
            gap = m[hip].translation - hock_goal(i, side)[1]
            far = REACH * ((at[knee] - at[hip]).length + (at[hock] - at[knee]).length)
            need = max(need, (gap.z - max(far ** 2 - gap.xy.length_squared, 0) ** 0.5) * near[P + side + 'ToeBase'][i])
        drops.append(0.0 if step else min(need, 0.08))
    drops = blurred([max(drops[max(0, i - 2):i + 3]) for i in range(len(drops))], 3)
    print('ТАЗ НИЖЕ на', round(max(drops), 3))
    for i, (m, d) in enumerate(zip(clip, drops)):
        for n in order:
            m[n] = Matrix.Translation((0, 0, -d)) @ m[n]
        for side in ('Left', 'Right'):
            spots[P + side + 'Hand'][i].z -= d * (1 - near[P + side + 'Hand'][i])

    for i, m in enumerate(clip):
        for side, s in (('Left', 1), ('Right', -1)):
            # Нога: подушечки на месте, пятка вверх, пальцы плоско
            hip, knee, hock, ball = (P + side + b for b in ('UpLeg', 'Leg', 'Foot', 'ToeBase'))
            w, down, facing = near[ball][i], toe_first[ball][i], toe_way[ball][i]
            yaw = turn(Vector((0, -1, 0)), facing)
            rot, heel = hock_goal(i, side)
            end = limb(m, side + 'Leg', hip, knee, hock, heel, facing * 3 * (1 - flat_[i]), down_[i])
            m[hock] = Matrix.Translation(end) @ (rot @ rest[hock].to_3x3()).to_4x4()
            ball_at = end + rot @ (at[ball] - at[hock])
            toes_air = rot @ Matrix.Rotation(math.radians(-20 + 65 * up_there[i]), 3, 'X')
            out = Matrix.Rotation(math.radians(8 * s), 3, 'Z')
            toes = toes_air.to_quaternion().slerp((yaw @ out @ Matrix.Rotation(math.radians(25 * (1 - w)), 3, 'X')).to_quaternion(), down).to_matrix()
            level = (yaw @ out).to_quaternion()
            for k in range(6):                                 # носок при шаге не уходит под пол — распрямляется
                now = toes.to_quaternion().slerp(level, k / 5).to_matrix()
                m[ball] = Matrix.Translation(ball_at) @ (now @ rest[ball].to_3x3()).to_4x4()
                tip = m[ball] @ rest[ball].inverted() @ (at[ball] + Vector((0, -0.09, -at[ball].z)))
                if tip.z >= -0.001:
                    break
            lowest['коготь ноги'] = min(lowest.get('коготь ноги', 9), tip.z)
            lowest['колено'] = min(lowest.get('колено', 9), m[knee].translation.z)

    skins = [skin(m) for m in clip]
    for side, s in (('Left', 1), ('Right', -1)):
        h = hands[side]
        up, fore, hand = (P + side + b for b in ('Arm', 'ForeArm', 'Hand'))
        own = Matrix((h['ahead'], h['palm'], h['ahead'].cross(h['palm']))).transposed().inverted()

        def facing_hand(u, palm):
            palm = (palm - u * palm.dot(u)).normalized()
            return Matrix((u, palm, u.cross(palm))).transposed() @ own

        # Сначала вся дорога руки: где локоть и запястье, чтобы не войти в корпус
        elbows, wrists, source, pushed = [], [], [], 0.0
        for i, (f, m) in enumerate(zip(frames, clip)):
            w, goal = near[hand][i], spots[hand][i].copy()
            goal.z = goal.z * (1 - w) + (h['lift'] * (1 - flat_[i]) + 0.03 * flat_[i]) * w
            source.append(m[hand].to_3x3() @ rest[hand].to_3x3().inverted())
            kept = {n: m[n].copy() for n in (up, fore)}
            usual = Vector((0.6 * s, 0.7, 0.3))                # локоть — наружу и назад; в развороте «назад» идёт за телом
            end = limb(m, side + 'Arm', up, fore, hand, goal, turn(Vector((0, -1, 0)), ahead[i]) @ usual if back_turn else usual)
            elbow = m[fore].translation.copy()
            m.update(kept)
            e, q = clear(m, skins[i], side, elbow, end, w > 0.5)
            elbows.append((elbow, e - elbow))
            wrists.append((end, q - end))
            pushed = max(pushed, (e - elbow).length)

        def eased(pairs):
            push = [max((p[1] for p in pairs[max(0, i - 2):i + 3]), key=lambda v: v.length) for i in range(len(pairs))]
            push = [Vector(v) for v in zip(*(blurred([p[a] for p in push], 3) for a in range(3)))]
            return [p[0] + v for p, v in zip(pairs, push)]

        elbows = eased(elbows)
        wrists = [p[0] + (q - p[0]) * (1 - near[hand][i]) for i, (p, q) in enumerate(zip(wrists, eased(wrists)))]   # стоит — не сдвигать
        a, c = (at[fore] - at[up]).length, (at[hand] - at[fore]).length
        for i, m in enumerate(clip):
            s0 = m[up].translation
            elbows[i], wrists[i] = joint(s0, elbows[i], wrists[i], a, c)
        if side in swing:
            chests = [m[P + 'Spine2'].to_quaternion() for m in clip]
            ways = [[c_.inverted() @ (e - m[up].translation).normalized(), c_.inverted() @ (q - e).normalized()] for c_, m, e, q in zip(chests, clip, elbows, wrists)]
            marks, poses_at, chest_rest = [], [], rest[P + 'Spine2'].to_3x3().inverted()
            for key in swing[side].split(','):
                f, _, pose = key.partition('@')
                marks.append(frames.index(int(f)))
                v = [float(x) for x in pose.split('~')] if '~' in pose else None
                poses_at.append([(chest_rest @ Vector((v[k] * s, -v[k + 1], v[k + 2]))).normalized() for k in (0, 3)] if v else
                                [w.copy() for w in ways[frames.index(int(pose or f))]])
            for part in (0, 1):
                curves = [smooth_path(marks, [p[part][x] for p in poses_at]) for x in range(3)]
                for i in range(marks[0], marks[-1] + 1):
                    ways[i][part] = Vector([g(i) for g in curves]).normalized()
            for i in range(marks[0], marks[-1] + 1):
                elbows[i] = clip[i][up].translation + chests[i] @ ways[i][0] * a
                wrists[i] = elbows[i] + chests[i] @ ways[i][1] * c
        slack = [0.0] * len(clip)                            # насколько рука расслаблена: кисть — как в стойке
        if side in loose_arm:
            since, hz, damp, wide = loose_arm[side]
            since = max(0, int(since) - frames[0])
            chests = [m[P + 'Spine2'].to_quaternion() @ rest[P + 'Spine2'].to_quaternion().inverted() for m in clip]
            ways = hanging([[(e - m[up].translation).normalized(), (q - e).normalized()] for m, e, q in zip(clip, elbows, wrists)], chests, since, hz, damp, wide * s)
            for i in range(since, len(clip)):                # отвод от корпуса здесь не нужен: он и мечет руку, а в стойке она рядом с телом
                elbows[i] = clip[i][up].translation + ways[i][0] * a
                wrists[i] = elbows[i] + ways[i][1] * c
            slacks[side] = slack = [ease((i - since) / 12) for i in range(len(clip))]
        # Ладонь: угол вокруг предплечья от «большой палец вверх»; в ударе — по ходу кисти
        planes = [(e - m[up].translation).cross(q - e) * s for m, e, q in zip(clip, elbows, wrists)]
        planes = [Vector(v) for v in zip(*(blurred([p[a] for p in planes], 3) for a in range(3)))]
        bones_way = [(q - e).normalized() for e, q in zip(elbows, wrists)]
        rolls = [angle(n, r @ h['palm'], u) for n, r, u in zip(planes, source, bones_way)]
        swings = [(facing_hand(u, r @ h['palm']).inverted() @ r).to_quaternion() for u, r in zip(bones_way, source)]
        go = [wrists[min(i + 1, len(wrists) - 1)] - wrists[max(i - 1, 0)] for i in range(len(wrists))]
        rolls = [max(-PRONATE, min(PRONATE, r)) for r in unwound(rolls)]
        if calm:
            n = len(rolls) - 1
            turned = [turn(Vector((0, -1, 0)), (d + flat(m[P + 'Spine2'].to_3x3() @ rest[P + 'Spine2'].to_3x3().inverted() @ Vector((0, -1, 0))).normalized()).normalized())
                      for d, m in zip(ahead, clip)]
            inward = turned[0].inverted() @ source[0] @ h['palm']
            rolls = blurred(unwound([angle(p, t @ inward, u) for p, t, u in zip(planes, turned, bones_way)]), 2)
            swings = [swings[0].slerp(swings[n], ease(i / n)) for i in range(n + 1)]
        rolls = [r + (rolls[0] - r) * k for r, k in zip(rolls, slack)]
        drag = blurred([max(-18.0, min(18.0, -math.degrees(g.dot(source[0] @ h['palm'])) * 2.5)) * k for g, k in zip(go, slack)], 3)
        swings = [q.slerp(swings[0], k) for q, k in zip(swings, slack)]
        aim = [0.0] * len(clip)
        for raise_at, ready, last, hit, end in strikes(side):
            raise_at, ready, last, hit, end = (int(max(0, min(len(clip) - 1, x))) for x in (raise_at, ready, last, hit, end))
            ready = max(ready, raise_at + 1)
            start = sum(go[last + 1:max(last + 2, (last + hit) // 2 + 1)], Vector())
            hold, want = (hit + end) // 2, []
            for i in range(raise_at, end + 1):
                t = start if i <= last else sum(go[max(last, i - 1):min(hit, i + 1) + 1], Vector()) if i < hit else None
                if t is not None:
                    raw = angle(planes[i], t, bones_way[i])
                    side_on = (t - bones_way[i] * t.dot(bones_way[i])).length / max(t.length, 1e-6)
                    roll = max(-PRONATE, min(PRONATE, raw))
                    if want and side_on < 0.5:               # рука бьёт вдоль себя — ладонь как была
                        roll = want[-1] + (roll - want[-1]) * side_on
                    print('УДАР', side, frames[i], 'надо', round(math.degrees(raw)), 'есть', round(math.degrees(roll)), 'поперёк', round(side_on, 2)) if (i - raise_at) % 3 == 0 else None
                want.append(roll)
            want = blurred(want, 2)
            for i in range(raise_at, end + 1):
                k = ease((i - raise_at) / (ready - raise_at)) if i < ready else 1 - ease((i - hold) / max(end - hold, 1))
                rolls[i] += (want[i - raise_at] - rolls[i]) * k
                aim[i] = max(aim[i], k)
        rolls = blurred(rolls, 1)
        print('РУКА', side, 'отведена от корпуса до', round(pushed, 3))

        # Свободная кисть не уходит когтями под пол: если уходит — рука поднимается, и кисть ставится заново
        arm = [n for n in order if n in (up, fore) or n.startswith(hand)]
        before = [{n: m[n].copy() for n in arm} for m in clip]
        way_up, way_fore = a, c
        for again in (False, True):
            dips = [0.0] * len(clip)
            for i, (f, m) in enumerate(zip(frames, clip)):
                w, curl, u = near[hand][i], grip(side, f), bones_way[i]
                s0 = m[up].translation.copy()
                for n, now, where in ((up, elbows[i] - s0, s0), (fore, wrists[i] - elbows[i], elbows[i])):
                    here = m[n].to_3x3() @ rest[n].to_3x3().inverted() @ way[n]
                    m[n] = Matrix.Translation(where) @ (turn(here, now) @ m[n].to_3x3()).to_4x4()
                end = wrists[i]
                bend = WRIST_CLAW * max(curl, 0) - WRIST_OPEN * max(-curl + IDLE, 0) / (1 + IDLE)
                flex = Matrix.Rotation(math.radians(bend + drag[i]), 3, h['across'])
                rot = facing_hand(u, Matrix.Rotation(rolls[i], 3, u) @ planes[i]) @ swings[i].slerp(Quaternion(), aim[i]).to_matrix() @ flex
                hips, chest = ahead[i], flat(m[P + 'Spine2'].to_3x3() @ rest[P + 'Spine2'].to_3x3().inverted() @ Vector((0, -1, down_[i]))).normalized()
                lay = Matrix.Rotation(math.radians(8 * s), 3, 'Z') @ (Vector((0, -1, 0)) if front else (hips + chest).normalized())
                pitch = PALM_PITCH * (1 - flat_[i])              # упавшая рука лежит плашмя, вдоль предплечья
                lay = lay.lerp(flat(u).normalized(), flat_[i]).normalized()
                out = lay * math.cos(pitch) - Vector((0, 0, math.sin(pitch)))
                put = facing_hand(out, -(Vector((0, 0, 1)) * math.cos(pitch) + lay * math.sin(pitch)))
                rot = rot.to_quaternion().slerp(put.to_quaternion(), w).to_matrix()
                # Поворот ладони берёт на себя и предплечье, иначе запястье скручивается
                q = (rot @ (m[fore].to_3x3() @ rest[fore].to_3x3().inverted()).inverted()).to_quaternion()
                twist = Quaternion((q.w, *(u * Vector((q.x, q.y, q.z)).dot(u))))
                if twist.magnitude > 1e-4:
                    twist.normalize()
                    part = Quaternion().slerp(twist if twist.w >= 0 else -twist, 0.6).to_matrix()
                    m[fore] = Matrix.Translation(m[fore].translation) @ (part @ m[fore].to_3x3()).to_4x4()
                m[hand] = Matrix.Translation(end) @ (rot @ rest[hand].to_3x3()).to_4x4()
                fwd, inside = rot @ h['ahead'], rot @ h['palm']
                to_index = rot @ h['across']
                if (at[hand + 'Index1'] - at[hand + 'Middle1']).dot(h['across']) < 0:
                    to_index.negate()
                for late, finger in enumerate(('Ring', 'Middle', 'Index', 'Thumb')):
                    c = grip(side, f - late * 0.7)
                    turned_free = rot.copy()
                    spot = m[hand] @ rest[hand].inverted() @ at[f'{hand}{finger}1']
                    laid = stood(hand, finger, h, lay, s, spot) if w > 0.01 else None
                    for k in range(3):
                        n = f'{hand}{finger}{k + 1}'
                        if finger == 'Thumb':
                            deg = THUMB_CLAW[k] * c if c > 0 else -THUMB_OPEN[k] * c
                            turned_free = turned_free @ Matrix.Rotation(math.radians(deg), 3, h['hinge'][finger])
                        else:
                            fan, lean_in = math.radians(-SPLAY[finger][k]), math.radians(along(CURL, c)[k])
                            flat_way = fwd * math.cos(fan) + to_index * math.sin(fan)
                            fold, ray = flat_way.cross(inside), flat_way * math.cos(lean_in) + inside * math.sin(lean_in)
                            d = way[n].normalized()
                            edge = (h['hinge'][finger] - d * h['hinge'][finger].dot(d)).normalized()
                            turned_free = Matrix((ray, fold, ray.cross(fold))).transposed() @ Matrix((d, edge, d.cross(edge)))
                        now = turned_free.to_quaternion().slerp(laid[k].to_quaternion(), w).to_matrix() if laid else turned_free
                        m[n] = Matrix.Translation(spot) @ (now @ rest[n].to_3x3()).to_4x4()
                        spot = spot + now @ way[n]
                    dips[i] = max(dips[i], *(-(spot - now @ way[n] + now @ p).z for p, _, own_ in h['claw'][finger] if own_ > 0.5))
                    if w > 0.9:
                        lowest['коготь руки'] = min(lowest.get('коготь руки', 9), spot.z)
                        lowest['коготь руки выше всего'] = max(lowest.get('коготь руки выше всего', -9), spot.z)
            dips = [d * (1 - w) if d * (1 - w) > 0.002 else 0.0 for d, w in zip(dips, near[hand])]
            if again or not any(dips):
                break
            lift = blurred([max(dips[max(0, i - 1):i + 2]) for i in range(len(dips))], 1)
            print('КОГТИ', side, 'подняты над полом на', round(max(lift), 3))
            for i, m in enumerate(clip):
                m.update(before[i])
                elbows[i], wrists[i] = joint(m[up].translation, elbows[i], wrists[i] + Vector((0, 0, lift[i])), way_up, way_fore)
                bones_way[i] = (wrists[i] - elbows[i]).normalized()
    print('НИЖЕ ВСЕГО', {k: round(v, 3) for k, v in lowest.items()})

    poses = []
    for m in clip:
        local = {}
        for n in order:
            bone = bones[n]
            if not n.startswith(('Skirt', 'Jaw', 'Ear')):
                base = m[bone.parent.name] @ rest[bone.parent.name].inverted() @ rest[n] if bone.parent else rest[n]
                local[n] = (base.inverted() @ m[n]).to_quaternion()
        poses.append([local, m[order[0]].translation.copy()])
    if spare:
        clip, poses, frames = (x[spare:-spare] for x in (clip, poses, frames))
        slacks = {k: v[spare:-spare] for k, v in slacks.items()}

    def feet(m):
        return (m[P + 'LeftToeBase'].translation + m[P + 'RightToeBase'].translation) / 2

    if save:
        root = clip[0][order[0]].translation
        with open(save, 'w', encoding='utf8') as file:
            json.dump(dict(turns={n: list(q) for n, q in poses[0][0].items()}, feet=list(feet(clip[0]) - root), high=root.z), file)
    for path, at_end, span in ((first, False, 6), (final, True, soft)):
        if not path:
            continue
        with open(path, encoding='utf8') as file:
            still = json.load(file)
        edge = -1 if at_end else 0
        for side, slack in slacks.items() if at_end else ():   # кисть расслабленной руки — из стойки, иначе у краёв она доворачивается
            for (turns, _), k in zip(poses, slack):
                for n, part in ((P + side + 'ForeArm', 0.7), (P + side + 'Hand', 0.85)):
                    there = Quaternion(still['turns'][n])
                    turns[n] = turns[n].slerp(there if turns[n].dot(there) >= 0 else -there, k * part)
        if at_end and back_turn:
            half, hip = Matrix.Rotation(math.pi, 3, 'Z'), rest[order[0]].to_3x3()
            still['turns'][order[0]] = list((hip.inverted() @ half @ hip @ Quaternion(still['turns'][order[0]]).to_matrix()).to_quaternion())
            still['feet'] = list(half @ Vector(still['feet']))
        place = feet(clip[edge]) - Vector(still['feet'])
        place.z = still['high']
        shift = place - poses[edge][1]
        def arm_ways(turns, side):
            """Куда смотрят плечо и предплечье в осях ключицы."""
            up, fore, hand = (P + side + b for b in ('Arm', 'ForeArm', 'Hand'))
            link = (rest[up].inverted() @ rest[fore]).to_quaternion()
            a = Quaternion(turns[up]) @ (rest[up].to_3x3().inverted() @ (at[fore] - at[up])).normalized()
            base = Quaternion(turns[up]) @ link
            return up, fore, link, a, base @ Quaternion(turns[fore]) @ (rest[fore].to_3x3().inverted() @ (at[hand] - at[fore])).normalized()

        for k in range(span):
            i, w = (len(poses) - 1 - k if at_end else k), ease(1 - k / span)
            arms = [[u.lerp(v, w).normalized() for u, v in zip(arm_ways(poses[i][0], side)[3:], arm_ways(still['turns'], side)[3:])]
                    for side in ('Left', 'Right') if side in swing and at_end]
            for n, q in poses[i][0].items():
                there = Quaternion(still['turns'][n])
                poses[i][0][n] = q.slerp(there if q.dot(there) >= 0 else -there, w)
            for side, (to_up, to_fore) in zip([x for x in ('Left', 'Right') if x in swing], arms):   # смесь поворотов выпрямляет локоть — рука идёт по направлениям
                turns = poses[i][0]
                up, fore, link, now, _ = arm_ways(turns, side)
                turns[up] = now.rotation_difference(to_up) @ turns[up]
                now = arm_ways(turns, side)[4]
                base = turns[up] @ link
                turns[fore] = base.inverted() @ now.rotation_difference(to_fore) @ base @ turns[fore]
            poses[i][1] += shift * w

    last = {}
    for f, (local, root) in zip(frames, poses):
        for n, q in local.items():
            bone = bones[n]
            if n in last and last[n].dot(q) < 0:
                q.negate()
            last[n] = q.copy()
            pb = rig.pose.bones[n]
            pb.rotation_mode = 'QUATERNION'
            pb.rotation_quaternion = q
            pb.keyframe_insert('rotation_quaternion', frame=f)
            if not bone.parent:
                pb.location = rest[n].inverted() @ root
                pb.keyframe_insert('location', frame=f)
    bpy.ops.wm.save_as_mainfile(filepath=args[1])


main()
