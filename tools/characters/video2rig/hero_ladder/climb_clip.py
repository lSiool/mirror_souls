r"""Подъём из ролика → клип игры: один круг (две перекладины), ладони и стопы стоят точно на перекладинах.

  "$MS_BLENDER" -b hero_rig.blend --python climb_clip.py -- <движение.npz> <shift.npy> <reader-legs.npz> <круг, с> <не раньше, с> <slide.blend> <out.glb>

Клип крутит высота героя (LadderLimbs), поэтому подъём тела в нём вычтен ровным ходом: 0,8 м за круг. Начало круга — миг,
когда таз на HIPS выше высоты, кратной кругу: тогда в игре ноль высоты над полом — ноль клипа.
Второй клип в файле — поза съезда по стойкам из slide.blend (build_start.py slide … rig)."""
import pathlib
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from motion import FIRST, GAP, LIMBS, PLANE, RUNG_R, Motion  # noqa: E402

motion, shift, legs, turn, after, slide_blend, out = sys.argv[sys.argv.index('--') + 1:][:7]
T, after = float(turn), float(after)
HIPS, KEYS, BLEND = 1.00, 48, 0.30
CYCLE = 2 * GAP
fingers = ('index', 'middle', 'ring', 'pinky', 'thumb')

# хват руки и стопа на перекладине — из стартовой позы: пальцы там сомкнуты вокруг неё
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
bpy.context.view_layer.update()
hold = {n: arm.pose.bones[n].matrix.to_quaternion() for n in LIMBS}
curled = {b.name: b.matrix_basis.to_quaternion() for b in arm.pose.bones if b.name.startswith(fingers)}
m = Motion(motion, shift, legs)

ts = np.arange(after, m.t[-1] - T, 1 / 96)
rel = np.array([(m.pose(t), m.hips(t) - HIPS)[1] for t in ts])
cross = np.flatnonzero(np.diff(np.floor(rel / CYCLE)) > 0)
assert len(cross), rel
t0 = float(ts[cross[0] + 1])
base = CYCLE * np.floor(rel[cross[0] + 1] / CYCLE)
print('КРУГ с', round(t0, 3), 'основание', round(base, 2), 'за круг прошёл', round(rel[min(cross[0] + 1 + int(T * 96), len(rel) - 1)] - rel[cross[0] + 1], 3))


def snapshot(t):
    m.pose(t)
    up = Vector((0, 0, m.drop(t) - base))
    return {b.name: b.matrix_basis.to_quaternion() for b in m.pb}, m.pb['pelvis'].matrix.translation + up, \
        {n: m.pb[n].matrix @ g + up for n, g in m.grip.items()}, {n: m.pb[n].matrix.to_quaternion() for n in LIMBS}


keys = []
for k in range(KEYS):
    f = k / KEYS
    q, hip, at, rot = snapshot(t0 + f * T)
    w = max(0.0, (f - 1 + BLEND) / BLEND)
    if w > 0:                               # конец круга переходит в то, что было перед его началом
        w = w * w * (3 - 2 * w)
        q2, hip2, at2, rot2 = snapshot(t0 + (f - 1) * T)
        up = Vector((0, 0, CYCLE))
        q = {n: a.slerp(q2[n], w) for n, a in q.items()}
        hip = hip.lerp(hip2 + up, w)
        at = {n: p.lerp(at2[n] + up, w) for n, p in at.items()}
        rot = {n: a.slerp(rot2[n], w) for n, a in rot.items()}
    keys.append((q, hip, at, rot))

# Опоры: высота почти не меняется → ближняя перекладина; в переносе поправка перетекает от опоры к опоре.
fixed, planted = {}, {}
for n in LIMBS:
    p = np.array([k[2][n] for k in keys])
    z = p[:, 2]
    ahead = np.r_[z[1:], z[0] + CYCLE] - z
    behind = z - np.r_[z[-1] - CYCLE, z[:-1]]
    still = np.maximum(np.abs(ahead), np.abs(behind)) * KEYS < 0.75
    # самый долгий отрезок покоя по кругу; в круге у каждой конечности одна опора
    best, run = (0, 0), 0
    for i in range(2 * KEYS):
        run = run + 1 if still[i % KEYS] else 0
        if run > best[0]:
            best = (min(run, KEYS), i)
    length, end = best
    idx = [(end - length + 1 + i) for i in range(length)]
    lift = lambda i: z[i % KEYS] + CYCLE * (i // KEYS)
    level = np.median([lift(i) for i in idx])
    off = RUNG_R if n.startswith('foot') else 0.0
    rung = round((level - off - FIRST) / GAP)
    goal_z = FIRST + GAP * rung + off
    x = float(np.clip(abs(np.median(p[[i % KEYS for i in idx], 0])), *((0.15, 0.22) if n.startswith('hand') else (0.09, 0.17)))) * np.sign(np.median(p[:, 0]))
    print('ОПОРА', n, 'кадров', length, 'с', idx[0] % KEYS, 'перекладина', rung, 'на снятом', round((level - off - FIRST) / GAP, 2), 'x', round(x, 2),
          'y', np.round(np.median(p[[i % KEYS for i in idx], 1]), 2))
    assert length >= KEYS // 5, (n, length, np.round(z, 2))
    near = [i for i in range(2 * KEYS) if abs(lift(i) - goal_z) < 0.05 and idx[0] - KEYS < i]
    while idx[-1] + 1 in near:              # опора длится, пока высота та же, хоть тело и качнуло её
        idx.append(idx[-1] + 1)
    while idx[0] - 1 in near:
        idx.insert(0, idx[0] - 1)
    idx = idx[-KEYS:]
    stand = np.zeros(KEYS, bool)
    err = np.zeros((KEYS, 3))
    for i in idx:
        stand[i % KEYS] = True
        err[i % KEYS] = (x, PLANE, goal_z - CYCLE * (i // KEYS))
        err[i % KEYS] -= p[i % KEYS]
    where = np.flatnonzero(stand)
    span = np.r_[where - KEYS, where, where + KEYS]
    fix = np.stack([np.interp(np.arange(KEYS), span, np.tile(err[where, c], 3)) for c in range(3)], 1)
    air = np.array([0 if stand[i] else min(min((i - w) % KEYS, (w - i) % KEYS) for w in where) for i in range(KEYS)])
    planted[n] = np.clip(1 - air / 5, 0, 1)
    fixed[n] = p + fix
    off_plane = PLANE + (0.09 if n.startswith('hand') else 0.03) * (1 - planted[n])     # в переносе — перед лестницей, не сквозь неё
    fixed[n][:, 1] = np.maximum(fixed[n][:, 1], off_plane)


close = np.mean([fixed[n][planted[n] == 1][:, 1].mean() - np.array([k[2][n][1] for k in keys])[planted[n] == 1].mean() for n in LIMBS])
print('тело ближе к лестнице на', round(-float(close), 3))


def spun(pb, rot, head):
    pb.matrix = Matrix.Translation(head) @ rot.to_matrix().to_4x4()
    bpy.context.view_layer.update()


def reach(up, low, end, goal, rot):
    s, e, w = up.matrix.translation.copy(), low.matrix.translation.copy(), end.matrix.translation.copy()
    a, b = (e - s).length, (w - e).length
    far = (goal - s).length - (a + b)
    d = min(max((goal - s).length, abs(a - b) + 1e-3), (a + b) * 0.999)
    to = (goal - s).normalized()
    side = (e - s) - to * (e - s).dot(to)
    along = (a * a - b * b + d * d) / (2 * d)
    joint = s + to * along + side.normalized() * max(a * a - along * along, 0) ** .5
    spun(up, (e - s).rotation_difference(joint - s) @ up.matrix.to_quaternion(), s)
    spun(low, (end.matrix.translation - low.matrix.translation).rotation_difference(s + to * d - joint) @ low.matrix.to_quaternion(), low.matrix.translation.copy())
    spun(end, rot, end.matrix.translation.copy())
    return far


sc = bpy.context.scene
sc.render.fps = KEYS
arm.animation_data_create()


def key(frame, action):
    arm.animation_data.action = action
    for b in m.pb:
        b.keyframe_insert('rotation_quaternion', frame=frame)
    m.pb['pelvis'].keyframe_insert('location', frame=frame)


def body(k):
    q, hip, _, _ = keys[k]
    for n, a in q.items():
        m.pb[n].rotation_quaternion = a
    bpy.context.view_layer.update()
    spun(m.pb['pelvis'], m.pb['pelvis'].matrix.to_quaternion(), hip + Vector((0, close, -CYCLE * k / KEYS)))


def wrist(n, k, tilt):
    """Поворот кисти или стопы (наклон вокруг перекладины) и место её сустава, чтобы хват лёг на перекладину."""
    w = planted[n][k] * (1.0 if n.startswith('hand') else 0.4)
    turn_to = Quaternion((1, 0, 0), tilt) @ keys[k][3][n].slerp(hold[n], w)
    return turn_to, Vector(fixed[n][k]) - Vector((0, 0, CYCLE * k / KEYS)) - turn_to @ m.grip[n]


# Наклон: кисть продолжает руку, пятка поднимается, когда нога вытянута; и чтобы хватило длины.
tilts = {n: np.zeros(KEYS) for n in LIMBS}
options = np.linspace(-1.3, 1.3, 53)
for k in range(KEYS):
    body(k)
    for n, (up, low) in LIMBS.items():
        root = m.pb[up].head
        length = (m.pb[low].head - root).length + (m.pb[n].head - m.pb[low].head).length
        cost = []
        for o in options:
            q, goal = wrist(n, k, o)
            c = 200 * max(0, (goal - root).length - length * 0.985) + 0.3 * o * o
            if n.startswith('hand'):
                c += 0.8 * (goal - root).angle(q @ m.grip[n]) ** 2
            cost.append(c)
        tilts[n][k] = options[int(np.argmin(cost))]
for n, a in tilts.items():
    d = np.abs((np.arange(KEYS)[:, None] - np.arange(KEYS)[None] + KEYS // 2) % KEYS - KEYS // 2)
    g = np.exp(-0.5 * (d / 2.0) ** 2)
    tilts[n] = g @ a / g.sum(1)

climb = bpy.data.actions.new('Ladder_Climb')
worst = {}
for f in range(KEYS + 1):
    k = f % KEYS
    body(k)
    for n, (up, low) in LIMBS.items():
        side = n[-1]
        turn_to, goal = wrist(n, k, tilts[n][k])
        if n.startswith('hand'):            # не хватает длины — поднимается плечо
            blade = m.pb['clavicle_' + side]
        for _ in range(2 if n.startswith('hand') else 0):
            root, length = m.pb[up].head.copy(), (m.pb[low].head - m.pb[up].head).length + (m.pb[n].head - m.pb[low].head).length
            need = (goal - root).length - length * 0.985
            if need > 0:
                arm_way = root - blade.head
                want = arm_way + (goal - root).normalized() * min(need * 1.2, 0.07)
                spun(blade, arm_way.rotation_difference(want) @ blade.matrix.to_quaternion(), blade.head.copy())
        far = reach(m.pb[up], m.pb[low], m.pb[n], goal, turn_to)
        worst[n] = max(worst.get(n, (-9, 0)), (round(far, 3), k))
        if n.startswith('hand'):            # в переносе кулак чуть раскрывается
            for b, c in curled.items():
                if b.endswith('_' + side):
                    m.pb[b].rotation_quaternion = c.slerp(Quaternion(), 0.45 * (1 - planted[n][k]))
    key(f, climb)
print('НЕ ДОСТАЁТ (м, кадр), меньше нуля — запас:', worst)

with bpy.data.libraries.load(slide_blend) as (src, dst):
    dst.objects = [n for n in src.objects if n == 'Hero_Rig']
other = dst.objects[0]
sc.collection.objects.link(other)
bpy.context.view_layer.update()
for b in other.pose.bones:
    b.rotation_mode, turned = 'QUATERNION', b.matrix_basis.to_quaternion()
    m.pb[b.name].rotation_quaternion = turned
m.pb['pelvis'].location = other.pose.bones['pelvis'].matrix_basis.translation
bpy.context.view_layer.update()
low = min(other.pose.bones[n].head.z for n in ('ball_l', 'ball_r'))
spun(m.pb['pelvis'], m.pb['pelvis'].matrix.to_quaternion(), m.pb['pelvis'].matrix.translation - Vector((0, 0, low - 0.05)))
slide = bpy.data.actions.new('Ladder_Slide')
key(0, slide)
key(KEYS // 4, slide)
bpy.data.objects.remove(other)

arm.animation_data.action = None
for a in (climb, slide):
    track = arm.animation_data.nla_tracks.new()
    track.name = a.name
    track.strips.new(a.name, 0, a)
if '--save' in sys.argv:
    bpy.ops.wm.save_as_mainfile(filepath=sys.argv[-1], copy=True)
for o in list(bpy.data.objects):
    if o != arm:
        bpy.data.objects.remove(o)
bpy.ops.object.select_all(action='DESELECT')
arm.select_set(True)
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_animations=True, export_animation_mode='NLA_TRACKS',
                          export_force_sampling=True, export_optimize_animation_size=False, export_skins=True, export_yup=True)
print('CLIP', out)
