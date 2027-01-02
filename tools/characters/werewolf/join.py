r"""Собрать движение из кусков: серия из двух дублей, вырезанная пауза, возврат в стойку. Рост 1, до paws.py.

  "$MS_BLENDER" -b --factory-startup --python tools/characters/werewolf/join.py -- <выход.blend> <клип.blend:с-по[:stick][:x1.5][:back]> [fade=8:Left <клип.blend:с-по> …] [settle=64-92[:legs] | pair=52-60:Right | free=14]

Кадры — как в ролике, с нуля. fade=N:нога — последние N кадров куска переходят в первые N кадров следующего; следующий сдвигается вперёд-назад
так, чтобы эта нога осталась на месте. stick — в ролике герой «едет» назад на стоящих ногах: вернуть этот сдвиг ходом вперёд.
back — развернуть кусок спиной (стойка после разворота). с больше по — кадры задом наперёд; x1.5 — во столько раз дольше (x0.7 — быстрее). Стойка — stance.blend (stance.py), любой кадр.
Стопы в роликах шаркают и плывут: здесь каждая либо стоит на месте, либо переступает с подъёмом (walked);
в прыжке, пока обе в воздухе, — как в ролике.
settle=с-по — кадры готового движения: после удара корпус, голова и руки одним ходом приходят в конечную позу, без качания туда-сюда из ролика;
стопы переступают как переступали, хвост после «по» отрезан; legs — и наклон ног тоже, когда обе стопы уже стоят.
free=N — с этого кадра он падает: стопы как в ролике, без шагов.
pair=с-по:Right — с этих кадров правую стопу ведёт левая: в ролике она закрыта и прочитана неверно (приземление прыжка).
"""
import math
import pathlib
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from limbs import reach  # noqa: E402

P = 'mixamorig_'
SIDES = ('Left', 'Right')
MOVING = 0.012                                          # доли роста за кадр: быстрее — стопа идёт, медленнее — стоит (moving=… первым словом — галоп)
GAP = 3                                                 # стоянка короче — не стоянка


def ease(x):
    x = max(0.0, min(1.0, x))
    return x * x * (3 - 2 * x)


def read(spec):
    """Кадры куска: повороты костей, место таза и стоп."""
    drive, path, span, *flags = spec.split(':') if spec[1] == ':' else ('', *spec.split(':'))
    bpy.ops.wm.open_mainfile(filepath=f'{drive}:{path}' if drive else path)
    sc, rig = bpy.context.scene, bpy.data.objects['Werewolf_Rig']
    a, b = (int(x) for x in span.split('-'))
    pose = []
    slow = next((float(x[1:]) for x in flags if x[0] == 'x'), 1.0)
    count = round(abs(b - a) * slow) + 1
    for i in range(count):
        at = a + (b - a) * i / max(count - 1, 1) + 1
        sc.frame_set(int(at), subframe=at % 1)
        pose.append(dict(turn={x.name: x.matrix_basis.to_quaternion() for x in rig.pose.bones},
                         hips=rig.pose.bones[P + 'Hips'].matrix.translation.copy(),
                         feet={s: rig.pose.bones[P + s + 'ToeBase'].matrix.translation.copy() for s in SIDES}))
    if 'back' in flags:
        half = Matrix.Rotation(math.pi, 3, 'Z')
        hip = rig.pose.bones[P + 'Hips'].bone.matrix_local.to_3x3()
        for p in pose:
            p['turn'][P + 'Hips'] = (hip.inverted() @ half @ hip @ p['turn'][P + 'Hips'].to_matrix()).to_quaternion()
            p['hips'] = half @ p['hips']
            p['feet'] = {s: half @ v for s, v in p['feet'].items()}
    if 'stick' in flags:
        speed = [0.0]
        for p, q in zip(pose, pose[1:]):
            steps = [q['feet'][s].y - p['feet'][s].y for s in SIDES if max(p['feet'][s].z, q['feet'][s].z) < 0.06]
            speed.append(min(steps, key=abs, default=0.0))
        speed = [sum(speed[max(0, i - 2):i + 3]) / len(speed[max(0, i - 2):i + 3]) for i in range(len(speed))]
        gone = 0.0
        for p, v in zip(pose, speed):
            gone += max(v, 0.0) if v < 0.03 else 0.0
            shift(p, -gone)
        print('ШАГ', path.split('/')[-1], 'вперёд на', round(gone, 3))
    return pose


def shift(p, y):
    for v in (p['hips'], *p['feet'].values()):
        v.y += y


def walked(line, s, floor, air):
    """Путь стопы — стоянки и шаги между ними: стоит — ни с места, идёт — с подъёмом."""
    spots = [p['feet'][s].copy() for p in line]
    n = len(spots)
    speed = [(spots[min(i + 1, n - 1)] - spots[max(i - 1, 0)]).xy.length / 2 for i in range(n)]
    go, spans = [v > MOVING or up for v, up in zip(speed, air)], []
    for i in range(n):
        if go[i]:
            if spans and i - spans[-1][1] <= GAP:
                spans[-1][1] = i
            else:
                spans.append([i, i])
    for x in list(spans):                               # приземлился — прыжок кончен, дальше стопа стоит или переступает
        up = [i for i in range(x[0], x[1] + 1) if air[i]]
        down = next((i for i in range(up[-1], x[1]) if spots[i].z < floor + 0.02), None) if up else None
        if down:
            spans.insert(spans.index(x) + 1, [down + 2, x[1]])
            x[1] = down
    spans = [x for x in spans if x[1] - x[0] > 2 and (spots[x[1]] - spots[x[0]]).xy.length > 0.08]
    edges = [0, *(e for x in spans for e in x), n - 1]
    rests = []
    for a, b in zip(edges[::2], edges[1::2]):
        on = spots[a:b + 1]
        rests.append(Vector((*(sorted(p[k] for p in on)[len(on) // 2] for k in (0, 1)), floor)))
    if GAP > 1:                                          # приём: начало и конец — ровно стойка, разница уходит в шаг
        rests[-1].xy = spots[n - 1].xy
        rests[0].xy = spots[0].xy
    for (a, b), here in zip(zip(edges[::2], edges[1::2]), rests):
        for i in range(a, b + 1):
            line[i]['feet'][s] = here.copy()
    for (a, b), p, q in zip(spans, rests, rests[1:]):
        far = (q - p).length
        if any(air[a:b + 1]):                           # прыжок: путь стопы — из ролика, к месту толчка и приземления сходится
            off, land = p - spots[a], q - spots[b]
            for i in range(a, b + 1):
                at = spots[i] + off * (1 - ease((i - a) / 5)) + land * (1 - ease((b - i) / 5))
                at.z = max(at.z, floor)
                line[i]['feet'][s] = at
            print('ПРЫЖОК', s, a, '-', b)
            continue
        high = min(max(far * 0.3, 0.05), 0.11)
        for i in range(a, b + 1):
            t = (i - a) / (b - a)
            at = p.lerp(q, ease(t))
            at.z = max(floor + high * math.sin(math.pi * t) ** 0.8, spots[i].z if 0.2 < t < 0.8 else 0)
            line[i]['feet'][s] = at
        print('ПЕРЕСТУПИЛ', s, a, '-', b, 'на', round(far, 2))


def settled(line, a, b, legs):
    """Возврат одним ходом: от позы a к последней позе; руки чуть отстают от корпуса."""
    first, last = line[a], line[-1]
    for i in range(a, len(line)):
        t, p = (i - a) / (b - a), line[i]
        for n, q in p['turn'].items():
            if not legs and ('Leg' in n or 'Foot' in n or 'Toe' in n):
                continue
            c, w = last['turn'][n], ease((t - 0.1) / 0.9 if 'Arm' in n or 'Hand' in n else t / 0.9)
            p['turn'][n] = first['turn'][n].slerp(c if first['turn'][n].dot(c) >= 0 else -c, w)
        p['hips'] = first['hips'].lerp(last['hips'], ease(t / 0.9))
    del line[b + 4:]


def paired(line, a, b, s, floor, rest):
    """Закрытую в ролике ногу ведёт соседняя: тот же путь кадром позже, место — своё, как в последней позе."""
    o = SIDES[1 - SIDES.index(s)]
    apart = line[-1]['feet'][s].y - line[-1]['feet'][o].y
    way = [p['feet'][o].copy() for p in line]
    flip, bones = Matrix.Diagonal((-1, 1, 1)), ('UpLeg', 'Leg', 'Foot', 'ToeBase')
    mine, other = ([rest[P + side + n].matrix_local.to_3x3() for n in bones] for side in (s, o))
    twin = [[(r.inverted() @ flip @ q @ p['turn'][P + o + n].to_matrix() @ q.inverted() @ flip @ r).to_quaternion() for n, r, q in zip(bones, mine, other)] for p in line]
    for i in range(a, len(line)):
        w, p = ease((i - a) / (b - a)), line[i]['feet'][s]
        lead = way[i - 1]
        p.y += (lead.y + apart - p.y) * w
        p.z += (lead.z - floor[o] + floor[s] - p.z) * w
        p.x += (line[-1]['feet'][s].x - p.x) * w
        for n, q in zip(bones, twin[i - 1]):
            was = line[i]['turn'][P + s + n]
            line[i]['turn'][P + s + n] = was.slerp(q if was.dot(q) >= 0 else -q, w)


def main():
    global MOVING, GAP
    out, *parts = sys.argv[sys.argv.index('--') + 1:]
    if parts[0].startswith('moving='):
        MOVING, GAP = float(parts.pop(0)[7:]), 1
    calm = parts.pop()[7:].split(':') if parts[-1].startswith('settle=') else None
    pair = parts.pop()[5:].split(':') if parts[-1].startswith('pair=') else None
    free = int(parts.pop()[5:]) if parts[-1].startswith('free=') else None
    line, fade, move = [], None, 0.0
    for x in parts:
        if x.startswith('fade='):
            n, foot = x[5:].split(':')
            fade = int(n), foot
            continue
        pose = read(x)
        if fade:
            n, foot = fade
            k = n // 2
            move = line[k - n]['feet'][foot].y - pose[k]['feet'][foot].y
            for p in pose:
                shift(p, move)
            if ':back' in x:                             # лицом назад стойка сдвинута и вбок
                aside = line[k - n]['feet'][foot].x - pose[k]['feet'][foot].x
                for p in pose:
                    for v in (p['hips'], *p['feet'].values()):
                        v.x += aside
            for i in range(n):
                p, q, w = line[i - n], pose[i], ease((i + 1) / (n + 1))
                for b, a in p['turn'].items():
                    c = q['turn'][b]
                    p['turn'][b] = a.slerp(c if a.dot(c) >= 0 else -c, w)
                p['hips'] = p['hips'].lerp(q['hips'], w)
                p['feet'] = {s: p['feet'][s].lerp(q['feet'][s], w) for s in SIDES}
            print('СТЫК кадры', len(line) - n, '-', len(line) - 1, 'сдвиг', round(move, 3))
            pose = pose[n:]
            fade = None
        elif line:                                      # встык: кусок того же ролика, сдвиг у него общий с прежним
            for p in pose:
                shift(p, move)
        line += pose
    rig, sc = bpy.data.objects['Werewolf_Rig'], bpy.context.scene
    floor = {s: rig.data.bones[P + s + 'ToeBase'].head_local.z for s in SIDES}
    if pair:
        paired(line, *map(int, pair[0].split('-')), pair[1], floor, rig.data.bones)
    air = [all(p['feet'][s].z > floor[s] + 0.05 for s in SIDES) for p in line]
    own = [{s: p['feet'][s].copy() for s in SIDES} for p in line]
    for s in SIDES:
        walked(line[:free], s, floor[s], air[:free])
        for i in range(free or 0, len(line)) if free else ():
            line[i]['feet'][s] = own[i][s] + (line[free - 1]['feet'][s] - own[free - 1][s]) * (1 - ease((i - free) / 6))
    if calm:
        settled(line, *map(int, calm[0].split('-')), 'legs' in calm)
    sc.frame_start, sc.frame_end = 1, len(line)
    rig.animation_data_clear()
    update = bpy.context.view_layer.update
    last = {}
    for f, p in enumerate(line, 1):
        for n, q in p['turn'].items():
            b = rig.pose.bones[n]
            b.rotation_mode = 'QUATERNION'
            b.rotation_quaternion = q
        update()
        hips = rig.pose.bones[P + 'Hips']
        hips.matrix = Matrix.Translation(p['hips'] - hips.matrix.translation) @ hips.matrix
        update()
        # Стопы — на своих местах: смесь поворотов их сдвигает
        for s in SIDES:
            goal = p['feet'][s]
            up, low, hock, ball = (rig.pose.bones[P + s + x] for x in ('UpLeg', 'Leg', 'Foot', 'ToeBase'))
            reach(up, low, hock, hock.head + goal - ball.head)
        for b in rig.pose.bones:
            if b.name in last and last[b.name].dot(b.rotation_quaternion) < 0:
                b.rotation_quaternion.negate()
            last[b.name] = b.rotation_quaternion.copy()
            b.keyframe_insert('rotation_quaternion', frame=f)
        hips.keyframe_insert('location', frame=f)
    bpy.ops.wm.save_as_mainfile(filepath=out)
    print('СОБРАНО', len(line), 'кадров,', round(len(line) / sc.render.fps, 2), 'с')


main()
