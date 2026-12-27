"""Разворот Кузнеца из ролика -> игровой клип: поворот тела вынут в таблицу, концы — точно боевая стойка.

  "$MS_BLENDER" -b <движение.blend> --python turn_clip.py -- <smith_rig.blend> <первый,конец разворота,последний кадр ролика> <выход.blend>

Движение.blend — import_motion.py при 72 к/с после prop_fix.py. Тело в игре поворачивает Blacksmith._turn_body по таблице
TURN_YAW (её скрипт печатает), поэтому стопы стоят на полу ровно так же, как в ролике. Дальше — export_clip.py.
После «конца разворота» — хвост: он ставит ногу в стойку уже лицом к герою, если тот дал постоять.
"""
import math
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

rig, span, out = sys.argv[sys.argv.index('--') + 1:]
K = 3                                                      # 72 к/с на кадр ролика
sc = bpy.context.scene
arm, hammer = next(o for o in bpy.data.objects if o.type == 'ARMATURE'), bpy.data.objects['Hammer']
hips, chest = arm.pose.bones['mixamorig_Hips'], arm.pose.bones['mixamorig_Spine2']
with bpy.data.libraries.load(rig) as (src, dst):
    dst.objects = [arm.name, 'Hammer']
stance, held = dst.objects
for o in (stance, held):
    sc.collection.objects.link(o)
bpy.context.view_layer.update()
goal = {pb.name: pb.matrix_basis.to_quaternion() for pb in stance.pose.bones}
goal_hips, goal_chest = (stance.pose.bones[b.name].matrix.copy() for b in (hips, chest))
goal_prop = held.matrix_world.copy()
for o in (stance, held):
    bpy.data.objects.remove(o)

first, turned, last = (int(x) for x in span.split(','))
frames = list(range(sc.frame_start + first * K, sc.frame_start + last * K + 1))
n = len(frames) - 1
m = (turned - first) * K                                   # ключей в самом развороте


def heading(m, rest):
    """Куда повёрнуто тело вокруг вертикали относительно стойки."""
    f = (m.to_3x3() @ rest.to_3x3().inverted()) @ Vector((0, -1, 0))
    return math.atan2(f.x, -f.y)


rows, yaw = [], []
for f in frames:
    sc.frame_set(f)
    rows.append(({pb.name: pb.matrix_basis.to_quaternion() for pb in arm.pose.bones}, hips.matrix.copy(), hammer.matrix_world.copy()))
    a, b = heading(hips.matrix, goal_hips), heading(chest.matrix, goal_chest)
    b = a + (b - a + math.pi) % (2 * math.pi) - math.pi
    y = (a + b) / 2
    if yaw:
        y = yaw[-1] + (y - yaw[-1] + math.pi) % (2 * math.pi) - math.pi
    yaw.append(y)
way = 1 if yaw[-1] > yaw[0] else -1
print('YAW ролика, град:', [round(math.degrees(y)) for y in yaw[::K]])
for _ in range(3):                                         # сгладить дрожь подгонки
    yaw = [sum(yaw[max(i - 3, 0):i + 4]) / len(yaw[max(i - 3, 0):i + 4]) for i in range(n + 1)]
a, b = yaw[0], yaw[m]
yaw = [min((y - a) / (b - a), 1.0) for y in yaw]                     # 0 → 1: ровно полуоборот
for i in range(1, n + 1):
    yaw[i] = max(yaw[i], yaw[i - 1])
ease = lambda x: (lambda u: u * u * (3 - 2 * u))(min(max(x, 0.0), 1.0))
table = lambda x: 1.0 if x >= 1 else next(p[1] + (q[1] - p[1]) * (x - p[0]) / (q[0] - p[0]) for p, q in zip(TABLE, TABLE[1:]) if x <= q[0] + 1e-9)
TABLE = [[round(k / 20, 2), round(yaw[round(k / 20 * m)], 3)] for k in range(21)]
TABLE[0][1], TABLE[-1][1] = 0.0, 1.0

for o in (arm, hammer):                                    # новые ключи — в новые действия
    o.animation_data.action = bpy.data.actions.new('turn_' + o.name)
hammer.rotation_mode = 'QUATERNION'
body = [(Matrix.Rotation(-way * math.pi * table(i / m), 4, 'Z') @ h, Matrix.Rotation(-way * math.pi * table(i / m), 4, 'Z') @ p) for i, (_, h, p) in enumerate(rows)]


def pull(m, i, ends):
    """К стойке у концов: ошибка первого кадра гаснет к четверти клипа, последнего — с трёх четвертей."""
    x, (a, b) = i / n, ends
    for bad, want, w in ((a, want_of[id(ends)], 1 - ease(x / 0.25)), (b, want_of[id(ends)], ease((x - 0.75) / 0.25))):
        if w > 0:
            q = Quaternion().slerp(want.to_quaternion() @ bad.to_quaternion().inverted(), w)
            m = Matrix.Translation(m.translation + (want.translation - bad.translation) * w) @ (q @ m.to_quaternion()).to_matrix().to_4x4()
    return m


ends_h, ends_p = (body[0][0], body[-1][0]), (body[0][1], body[-1][1])
want_of = {id(ends_h): goal_hips, id(ends_p): goal_prop}
last_q = {}
for i in range(n + 1):
    f, x = i + 1, i / n
    for name, q in rows[i][0].items():
        if name == hips.name:
            continue
        for end, w in ((0, 1 - ease(x / 0.25)), (-1, ease((x - 0.75) / 0.25))):
            bad = rows[end][0][name]
            if w > 0:
                q = Quaternion().slerp(goal[name] @ bad.inverted(), w) @ q
        if name in last_q and q.dot(last_q[name]) < 0:
            q.negate()
        last_q[name] = q.copy()
        pb = arm.pose.bones[name]
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_quaternion = q
        pb.keyframe_insert('rotation_quaternion', frame=f)
    hips.rotation_mode = 'QUATERNION'
    hips.matrix = pull(body[i][0], i, ends_h)
    if 'Hips' in last_q and hips.rotation_quaternion.dot(last_q['Hips']) < 0:
        hips.rotation_quaternion.negate()
    last_q['Hips'] = hips.rotation_quaternion.copy()
    hips.keyframe_insert('rotation_quaternion', frame=f)
    hips.keyframe_insert('location', frame=f)
    hammer.matrix_world = pull(body[i][1], i, ends_p)
    if 'prop' in last_q and hammer.rotation_quaternion.dot(last_q['prop']) < 0:
        hammer.rotation_quaternion.negate()
    last_q['prop'] = hammer.rotation_quaternion.copy()
    hammer.keyframe_insert('rotation_quaternion', frame=f)
    hammer.keyframe_insert('location', frame=f)
sc.frame_start, sc.frame_end = 1, n + 1

# Стопы на полу с настоящим поворотом: высота и когда легли — для звука шагов и проверки скольжения.
feet = {}
for i in range(n + 1):
    sc.frame_set(i + 1)
    turn = Matrix.Rotation(way * math.pi * table(i / m), 4, 'Z')
    for s in ('Right', 'Left'):
        feet.setdefault(s, []).append(turn @ arm.pose.bones[f'mixamorig_{s}ToeBase'].head)
for s, p in feet.items():
    print('FOOT', s, 'высота, см:', [round(v.z * 100) for v in p[::K]], 'шаг за кадр, см:', [round((p[j + K] - p[j]).length * 100) for j in range(0, n + 1 - K, K)])
print('WAY', 'левое плечо' if way > 0 else 'правое плечо', 'кадров', n + 1, 'разворот до, с:', round(m / 72, 3), 'длина, с:', round(n / 72, 3))
print('TURN_YAW :=', TABLE)
bpy.ops.wm.save_as_mainfile(filepath=out)
