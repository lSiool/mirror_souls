r"""Разовое движение у лестницы (вход, выход, прыжок) → клип игры, 60 кадров/с.

  "$MS_BLENDER" -b hero_rig.blend --python once_clip.py -- <движение.npz> <с кадра> <по кадр> <Имя> <out.glb> [place] [mirror] [open=<кадр>] [palms=<кадр>-<кадр>] [floor=<м>] [path=<м>] [warp=<кадр>:<с>,…] [--save x.blend]

place — на месте: стопы на нуле высоты, ход назад вычтен (падает и отходит герой игры). Без него движение — от точки, где герой висел:
ноль — в REACH от лестницы, на полу ролика (как у подъёма). open — с этого кадра кулаки расслаблены (до него — хват стартовой позы) и кисти лежат
естественно: поворот кисти по ролику не читается, подгонка держит её в хвате и выворачивает. palms — ладони плашмя на площадке.
path — вычесть путь через край: столько вперёд и floor вверх, той же кривой, что ведёт героя (Player._over_point);
floor — высота площадки, на которой он стоит в конце; warp — в какую секунду клипа попадает кадр ролика (темп по частям);
mirror — вторым клипом то же с другой ноги (<Имя>_M)."""
import pathlib
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from motion import Motion  # noqa: E402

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
    pelvis = m.pb['pelvis']
    if 'place' in argv:
        go = min(max((np.interp(k, range(count + 1), feet_y) - feet_y[0]) / (end_y - feet_y[0]), 0), 1)
        move = Vector((0, -(start.y + (end_y - start.y) * go), -low()))
    else:
        # к концу — ровно на площадку: чтение ошибается по высоте на пару сантиметров
        on = min(max((k / count - 0.45) / 0.3, 0), 1)
        move = Vector((0, 0, (float(opts['floor']) - end_low) * on * on * (3 - 2 * on) if 'floor' in opts else 0))
        if 'path' in opts:
            p = k / count
            move += Vector((0, float(opts['path']) * ease(p, 0.4, 0.95), -float(opts['floor']) * ease(p, 0.0, 0.6)))
    pelvis.matrix = Matrix.Translation(pelvis.head + move) @ pelvis.matrix.to_quaternion().to_matrix().to_4x4()
    loose = natural(f)
    for b, c in curled.items():
        m.pb[b].rotation_quaternion = c.slerp(Quaternion(), loose)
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
