r"""Разовое движение у лестницы (вход, выход, прыжок) → клип игры, 60 кадров/с.

  "$MS_BLENDER" -b hero_rig.blend --python once_clip.py -- <движение.npz> <с кадра> <по кадр> <Имя> <out.glb> [place] [mirror] [open=<кадр>] [palms=<кадр>-<кадр>] [arms=<с>-<по>:<с>-<по>] [land=<с>-<по>:<с>-<по>] [floor=<м>] [path=<м>] [rise=<м>] [grip=<кадр>:<rig.blend>] [step=<м>:<рука>:<левая>:<правая>] [feet=<с>-<по>:<с>-<по>] [warp=<кадр>:<с>,…] [--save x.blend]

place — на месте: стопы на нуле высоты, ход назад вычтен (падает и отходит герой игры). Без него движение — от точки, где герой висел:
ноль — в REACH от лестницы, на полу ролика (как у подъёма). open — с этого кадра кулаки расслаблены (до него — хват стартовой позы) и кисти лежат
естественно: поворот кисти по ролику не читается, подгонка держит её в хвате и выворачивает. palms — ладони плашмя на площадке.
arms — упор руками о край: с какого по какой кадр ладони переходят с лестницы на площадку и когда её отпускают; между ними стоят на месте,
локти смотрят назад (по ролику ладони тонут в полу, а локти выгибаются наружу);
land — шаги на площадку: правая стопа (с какого по какой кадр встаёт), потом левая; встала — стоит. Когда ноги сходятся, чтение путает их местами;
path — вычесть путь через край: столько вперёд и floor вверх, той же кривой, что ведёт героя (Player._over_point);
grip — с этого кадра хват перекладины из стартовой позы другого рига (hero_climb/hero_rig.blend);
step — первая перекладина в игре выше, чем в ролике, на столько: руки, левая и правая нога доходят до неё к своим кадрам,
тело — вместе с правой ногой;
feet — левая и правая стопа: с какого кадра отрывается от пола и к какому встаёт на ступень. Один шаг дугой, дальше стопа стоит: в чтении
ролика она на ступени ёрзает, а колено проваливается;
rise — вход снизу: вычесть подъём героя, той же кривой, что в игре (Player._ladder_mount_step);
floor — высота площадки, на которой он стоит в конце; warp — в какую секунду клипа попадает кадр ролика (темп по частям);
mirror — вторым клипом то же с другой ноги (<Имя>_M)."""
import pathlib
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from motion import LIMBS, Motion  # noqa: E402

argv = sys.argv[sys.argv.index('--') + 1:]
motion, f0, f1, name, out = argv[:5]
f0, f1 = float(f0), float(f1)
opts = dict(a.split('=') for a in argv[5:] if '=' in a)
FPS = 60
fingers = ('index', 'middle', 'ring', 'pinky', 'thumb')

arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
sole = min(arm.data.bones[n].head_local.z for n in ('ball_l', 'ball_r'))      # подушечка стопы над полом в покое
curled = {b.name: b.matrix_basis.to_quaternion() for b in arm.pose.bones if b.name.startswith(fingers)}
m = Motion(motion)
step_by, *step_at = map(float, opts['step'].split(':')) if 'step' in opts else (0.0, 1e9, 1e9, 1e9)


def lifted(f):
    """Суставы конечностей и таз — на step_by выше, каждый к своему кадру; локоть и колено сгибаются в ту же сторону."""
    want = {}
    for n, at in (('hand_l', step_at[0]), ('hand_r', step_at[0]), ('foot_l', step_at[1]), ('foot_r', step_at[2])):
        want[n] = m.pb[n].head + Vector((0, 0, step_by * ease(f, at - 9, at))), m.pb[n].matrix.to_quaternion()
    body = m.pb['pelvis']
    body.matrix = Matrix.Translation(body.head + Vector((0, 0, step_by * ease(f, step_at[2] - 12, step_at[2])))) @ body.matrix.to_quaternion().to_matrix().to_4x4()
    bpy.context.view_layer.update()
    for n, (goal, turned) in want.items():
        joint = m.pb[LIMBS[n][1]].head - m.pb[LIMBS[n][0]].head
        bent(n, goal, joint, turned)


def bent(n, goal, side, turned):
    """Сустав кисти или стопы — в точку goal; side — куда от плеча или бедра смотрит локоть или колено."""
    up, low, end = (m.pb[k] for k in (*LIMBS[n], n))
    root = up.head.copy()
    a, b = (low.head - root).length, (end.head - low.head).length
    to = (goal - root).normalized()
    d = min(max((goal - root).length, abs(a - b) + 0.01), (a + b) * 0.998)
    out = side - to * side.dot(to)
    along = (a * a - b * b + d * d) / (2 * d)
    bend = root + to * along + out.normalized() * max(a * a - along * along, 0) ** 0.5
    for pb, tail, now in ((up, low, bend), (low, end, root + to * d)):
        q = (tail.head - pb.head).rotation_difference(now - pb.head) @ pb.matrix.to_quaternion()
        if n.startswith('foot'):
            # Ось колена — поперёк плоскости ноги. Иначе бедро остаётся перекручено, и переход в клип идёт через разворот.
            way = (now - pb.head).normalized()
            hinge = q @ pb.bone.matrix_local.to_quaternion().inverted() @ Vector((1, 0, 0))
            hinge -= way * hinge.dot(way)
            want = side.cross(to).normalized()
            want -= way * want.dot(way)
            q = Quaternion(way, np.arctan2(way.dot(hinge.cross(want)), hinge.dot(want))) @ q
        pb.matrix = Matrix.Translation(pb.head.copy()) @ q.to_matrix().to_4x4()
        bpy.context.view_layer.update()
    end.matrix = Matrix.Translation(end.head.copy()) @ turned.to_matrix().to_4x4()
    bpy.context.view_layer.update()


steps = {}
KNEE = Vector((0, -1, 0.35))       # колено — к лестнице и вверх


def footing(f):
    """Стопы: стоит на полу → один шаг дугой → стоит на ступени."""
    for n, (a, b, start_at, start_turn, end_at, end_turn) in steps.items():
        u = min(max((f - a) / (b - a), 0), 1)
        go, up = ease(u, 0, 1), ease(u, 0, 0.8)
        arc = np.sin(np.pi * u)
        at = Vector((start_at.x + (end_at.x - start_at.x) * go, start_at.y + (end_at.y - start_at.y) * go + 0.04 * arc,
                     start_at.z + (end_at.z - start_at.z) * up + 0.05 * arc))
        bent(n, at, KNEE, start_turn.slerp(end_turn, go))


PLANT = {'hand_l': Vector((0.24, -0.66, 0.07)), 'hand_r': Vector((-0.24, -0.72, 0.07))}      # запястья над площадкой, край — y −0,46


def leaning(f, k):
    """Руки на краю площадки: точки стоят в мире, а клип идёт за героем — путь героя вычтен и из них."""
    (a, b), (c, d) = (map(float, part.split('-')) for part in opts['arms'].split(':'))
    p, on = k / count, ease(f, a, b)
    for n, spot in PLANT.items():
        elbow, end = m.pb[LIMBS[n][1]], m.pb[n]
        mine = elbow.head - m.pb[LIMBS[n][0]].head
        back = Vector((0.3 if n.endswith('l') else -0.3, 1, -0.15))
        spot = spot + Vector((0, float(opts['path']) * ease(p, 0.4, 0.95), float(opts['floor']) * (1 - ease(p, 0.0, 0.6))))
        w = on * (1 - ease(f, c, d))
        at = end.head.lerp(spot, w) + Vector((0, 0, 0.06 * np.sin(np.pi * on)))
        bent(n, at, mine.normalized().lerp(back.normalized(), on), end.matrix.to_quaternion())


STAND = {'foot_r': Vector((-0.09, -1.06, 0)), 'foot_l': Vector((0.11, -1.24, 0))}      # щиколотки на площадке, как в ролике
left_at = {}


def landing(f, k):
    """Правая стопа с лестницы на площадку, за ней левая одним шагом."""
    p = k / count
    way = Vector((0, float(opts['path']) * ease(p, 0.4, 0.95), float(opts['floor']) * (1 - ease(p, 0.0, 0.6))))
    for n, part in zip(('foot_r', 'foot_l'), opts['land'].split(':')):
        a, b = map(float, part.split('-'))
        if f < a:
            continue
        foot, flat_foot = m.pb[n], arm.data.bones[n]
        # Правая уже идёт верно — довести; левую вести от лестницы самим.
        if n == 'foot_l':
            left_at.setdefault('at', foot.head - way)
            left_at.setdefault('turn', foot.matrix.to_quaternion())
        start = left_at['at'] if n == 'foot_l' else foot.head - way
        turn = left_at['turn'] if n == 'foot_l' else foot.matrix.to_quaternion()
        u = min((f - a) / (b - a), 1)
        at = start.lerp(STAND[n] + Vector((0, 0, flat_foot.head_local.z)), ease(u, 0, 1))
        if n == 'foot_l':
            at.z += 0.17 * np.sin(np.pi * min(u * 1.15, 1) ** 0.8)
        bent(n, at + way, Vector((0, -1, 0.1)), turn.slerp(flat_foot.matrix_local.to_quaternion(), ease(u, 0.35, 0.95)))


grip_at, hold = 1e9, {}
if 'grip' in opts:
    at, blend = opts['grip'].split(':', 1)
    grip_at = float(at)
    with bpy.data.libraries.load(blend) as (src, dst):
        dst.objects = list(src.objects)
    donor = next(o for o in dst.objects if o and o.type == 'ARMATURE')
    bpy.context.scene.collection.objects.link(donor)
    bpy.context.view_layer.update()
    hold = {s: donor.pose.bones['hand_' + s].matrix.to_quaternion() for s in 'lr'}
    fist = {b.name: b.matrix_basis.to_quaternion() for b in donor.pose.bones if b.name.startswith(fingers)}
    for o in dst.objects:
        if o:
            bpy.data.objects.remove(o)
sc = bpy.context.scene
sc.render.fps = FPS
arm.animation_data_create()
action = bpy.data.actions.new(name)
arm.animation_data.action = action
warp = [tuple(map(float, p.split(':'))) for p in opts['warp'].split(',')] if 'warp' in opts else [(f0, 0.0), (f1, (f1 - f0) / 24)]
count = int(round(warp[-1][1] * FPS))
frame_at = lambda k: float(np.interp(k / FPS, [t for _, t in warp], [f for f, _ in warp]))


def low():
    return min(m.pb[n].head.z for n in ('ball_l', 'ball_r')) - sole


def ease(x, a, b):
    u = min(max((x - a) / (b - a), 0), 1)
    return u * u * (3 - 2 * u)


def set_hand(s, fingers_to, palm_to, w):
    """Кисть: куда пальцы и куда ладонь; половину поворота вокруг предплечья берёт предплечье."""
    low, hand = m.pb['lowerarm_' + s], m.pb['hand_' + s]
    bpy.context.view_layer.update()
    f = (m.pb['middle_01_' + s].head - hand.head).normalized()
    u = m.pb['index_01_' + s].head - m.pb['pinky_01_' + s].head
    u = (u - f * u.dot(f)).normalized()
    n = f.cross(u) if s == 'l' else u.cross(f)
    F, N = Vector(fingers_to).normalized(), Vector(palm_to)
    N = (N - F * N.dot(F)).normalized()
    U = N.cross(F) if s == 'l' else F.cross(N)
    q = (Matrix((F, U, N)).transposed() @ Matrix((f, u, n)).transposed().inverted()).to_quaternion()
    goal = hand.matrix.to_quaternion().slerp(q @ hand.matrix.to_quaternion(), w)
    along = (hand.head - low.head).normalized()
    part = goal @ hand.matrix.to_quaternion().inverted()
    twist = 2 * np.arctan2(Vector((part.x, part.y, part.z)).dot(along), part.w)
    twist = (twist + np.pi) % (2 * np.pi) - np.pi
    low.matrix = Matrix.Translation(low.head.copy()) @ (Quaternion(along, twist * 0.5) @ low.matrix.to_quaternion()).to_matrix().to_4x4()
    bpy.context.view_layer.update()
    hand.matrix = Matrix.Translation(hand.head.copy()) @ goal.to_matrix().to_4x4()
    bpy.context.view_layer.update()


def natural(f):
    """Кисти после того, как лестницу отпустили."""
    free = ease(f, float(opts.get('open', 1e9)), float(opts.get('open', 1e9)) + 4)
    p0, p1 = map(float, opts.get('palms', '1e9-1e9').rsplit('-', 1)) if 'palms' in opts else (1e9, 1e9)
    flat = ease(f, p0, p0 + 4) * (1 - ease(f, p1 - 4, p1)) if p0 < 1e9 else 0
    for s, k in (('l', 1), ('r', -1)):
        way = (m.pb['hand_' + s].head - m.pb['lowerarm_' + s].head).normalized()
        inward = Vector((-k, -0.25, -0.45))
        inward = (inward - way * inward.dot(way)).normalized()
        if max(free, flat) > 0:
            set_hand(s, (way + inward * 0.12).lerp(Vector((-k * 0.15, -1, 0)), flat), inward.lerp(Vector((0, 0, -1)), flat), max(free, flat))
    return max(0.65 * free, 0.95 * flat)      # насколько раскрыты пальцы


if 'feet' in opts:
    ends = []
    for f in (f0, f1):
        m.pose(f / 24)
        lifted(f)
        ends.append({n: (m.pb[n].head.copy(), m.pb[n].matrix.to_quaternion()) for n in ('foot_l', 'foot_r')})
    for n, part in zip(('foot_l', 'foot_r'), opts['feet'].split(':')):
        steps[n] = (*map(float, part.split('-')), *ends[0][n], *ends[1][n])

feet_y = []
for k in range(count + 1):
    m.pose(frame_at(k) / 24)
    feet_y.append((m.pb['foot_l'].head.y + m.pb['foot_r'].head.y) / 2)
    if k == 0:
        start = m.pb['pelvis'].head.copy()
end_y = float(np.mean(feet_y[-10:]))
end_low = low()
flat = []
for k in range(count + 1):
    f = frame_at(k)
    m.pose(f / 24)
    if step_by:
        lifted(f)
    footing(f)
    pelvis = m.pb['pelvis']
    if 'place' in argv:
        go = min(max((np.interp(k, range(count + 1), feet_y) - feet_y[0]) / (end_y - feet_y[0]), 0), 1)
        move = Vector((0, -(start.y + (end_y - start.y) * go), -low()))
    else:
        # к концу — ровно на площадку: чтение ошибается по высоте на пару сантиметров
        on = min(max((k / count - 0.45) / 0.3, 0), 1)
        move = Vector((0, 0, (float(opts['floor']) - end_low) * on * on * (3 - 2 * on) if 'floor' in opts else 0))
        if 'rise' in opts:
            move += Vector((0, 0, -float(opts['rise']) * ease(k / count, 0.25, 1.0)))
        if 'path' in opts:
            p = k / count
            move += Vector((0, float(opts['path']) * ease(p, 0.4, 0.95), -float(opts['floor']) * ease(p, 0.0, 0.6)))
    pelvis.matrix = Matrix.Translation(pelvis.head + move) @ pelvis.matrix.to_quaternion().to_matrix().to_4x4()
    loose = natural(f)
    if 'arms' in opts:
        bpy.context.view_layer.update()
        leaning(f, k)
    if 'land' in opts:
        bpy.context.view_layer.update()
        landing(f, k)
    for b, c in curled.items():
        m.pb[b].rotation_quaternion = c.slerp(Quaternion(), loose)
    if hold:
        w = ease(f, grip_at - 5, grip_at)
        bpy.context.view_layer.update()
        for s, q in hold.items():
            hand = m.pb['hand_' + s]
            hand.matrix = Matrix.Translation(hand.head.copy()) @ hand.matrix.to_quaternion().slerp(q, w).to_matrix().to_4x4()
        for b, q in fist.items():
            m.pb[b].rotation_quaternion = m.pb[b].rotation_quaternion.slerp(q, w)
    for b in m.pb:
        b.keyframe_insert('rotation_quaternion', frame=k)
    pelvis.keyframe_insert('location', frame=k)
    bpy.context.view_layer.update()
    flat.append((pelvis.head.copy(), {b.name: b.matrix.to_3x3().normalized() @ b.bone.matrix_local.to_3x3().inverted() for b in m.pb}))
    if k % 15 == 0:
        bpy.context.view_layer.update()
        print('ONCE %d кадр, с %.2f таз %.2f %.2f стопы %.2f' % (f, k / FPS, pelvis.head.y, pelvis.head.z, low()))
actions = [action]
if 'mirror' in argv:
    # Поворот каждой кости от покоя — отражён и отдан кости другой стороны: оси костей слева и справа разные.
    S = Matrix.Diagonal((-1, 1, 1))
    other = lambda n: n[:-2] + '_r' if n.endswith('_l') else n[:-2] + '_l' if n.endswith('_r') else n
    chain = sorted(m.pb, key=lambda b: len(b.parent_recursive))
    actions.append(bpy.data.actions.new(name + '_M'))
    arm.animation_data.action = actions[1]
    for k, (head, spin) in enumerate(flat):
        for b in chain:
            rot = S @ spin[other(b.name)] @ S @ b.bone.matrix_local.to_3x3()
            at = Vector((-head.x, head.y, head.z)) if b.name == 'pelvis' else None
            up = b.parent.matrix.to_3x3().normalized() @ (b.parent.bone.matrix_local.to_3x3().inverted() @ b.bone.matrix_local.to_3x3()) if b.parent else b.bone.matrix_local.to_3x3()
            if at is None:
                b.rotation_quaternion = (up.inverted() @ rot).to_quaternion()
            else:
                b.matrix = Matrix.Translation(at) @ rot.to_4x4()
            bpy.context.view_layer.update()
            b.keyframe_insert('rotation_quaternion', frame=k)
        m.pb['pelvis'].keyframe_insert('location', frame=k)
arm.animation_data.action = None
for a in actions:
    track = arm.animation_data.nla_tracks.new()
    track.name = a.name
    track.strips.new(a.name, 0, a)
if '--save' in argv:
    bpy.ops.wm.save_as_mainfile(filepath=argv[argv.index('--save') + 1], copy=True)
for o in list(bpy.data.objects):
    if o != arm:
        bpy.data.objects.remove(o)
bpy.ops.object.select_all(action='DESELECT')
arm.select_set(True)
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_animations=True, export_animation_mode='NLA_TRACKS',
                          export_force_sampling=True, export_optimize_animation_size=False, export_skins=True, export_yup=True)
print('CLIP', out, round(count / FPS, 2), 'с')
