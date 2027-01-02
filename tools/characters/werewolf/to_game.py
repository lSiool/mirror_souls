"""Готовые приёмы оборотня (moves.sh) -> файлы игры: модель и клипы на месте. Из корня игры:

  "$MS_BLENDER" -b --factory-startup --python tools/characters/werewolf/to_game.py -- [model] [swipe low …]

Без имён — модель и все клипы. Клипы — 72 кадра/с, рост модели 1 (в игре ×2 — EnemyModel.SIZE).
Вперёд зверя несёт игра, поэтому из клипа вынут весь сдвиг: каждый начинается и кончается тазом в одной точке — своей у
стойки и у четверенек (между ними — как в клипе drop, где стопы стоят). Сдвиг снимается там, где зверь его делает (MOVES).
Разворот: поворот тела вынут в таблицу TURN_YAW (печатается), его делает Werewolf._turn_body.
"""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[3]
SRC = ROOT / 'art/blender/werewolf_moves'
OUT = ROOT / 'assets/characters/werewolf_young'
K = 3                                                      # 72 к/с на кадр ролика
# Приём: поза в начале, поза в конце (пусто — падает, где падает), кадры (с 1), между которыми снимается сдвиг.
MOVES = {
    'swipe': ('stance', 'stance', 1, 96), 'low': ('stance', 'stance', 1, 62), 'bite': ('stance', 'stance', 16, 50),
    'combo': ('stance', 'stance', 1, 124), 'leap': ('stance', 'stance', 31, 66), 'leap_fours': ('fours', 'fours', 15, 49),
    'drop': ('stance', 'fours', 1, 22), 'rise': ('fours', 'stance', 1, 28), 'turn': ('stance', 'stance', 7, 31),
    'idle': ('stance', 'stance', 1, 124), 'roar': ('stance', 'stance', 1, 107), 'hit': ('stance', 'stance', 1, 79),
    'dodge': ('stance', 'fours', 14, 31), 'death': ('stance', '', 1, 99), 'maul': ('fours', 'fours', 1, 96),
    'run': ('fours', 'fours', 0, 0), 'stalk': ('fours', 'fours', 0, 0),
}
TURN_END = 34                                              # кадр, где зверь уже смотрит назад


def rig():
    return next(o for o in bpy.data.objects if o.type == 'ARMATURE')


def load(path):
    bpy.ops.wm.open_mainfile(filepath=str(path))
    return rig()


def export(path, clip):
    bpy.ops.export_scene.gltf(filepath=str(path), export_format='GLB', use_selection=True, export_animations=clip,
                              export_animation_mode='SCENE', export_force_sampling=True, export_optimize_animation_size=False,
                              export_skins=True, export_yup=True, export_image_format='AUTO')


def heading(m, rest):
    f = (m.to_3x3() @ rest.to_3x3().inverted()) @ Vector((0, -1, 0))
    return math.atan2(f.x, -f.y)


def spots():
    """Где таз в стойке и на четвереньках (вбок и вперёд): концы клипа drop."""
    arm = load(SRC / 'm_drop.blend')
    sc, hips, out = bpy.context.scene, arm.pose.bones['mixamorig_Hips'], {}
    for name, f in (('stance', 1), ('fours', 22)):
        sc.frame_set(f)
        p = hips.matrix.translation
        out[name] = Vector((p.x, p.y, 0))
    return out


def model():
    arm = load(SRC / 'm_swipe.blend')                  # глаза ставятся на последнем шаге (mouth.py)
    arm.animation_data_clear()
    for pb in arm.pose.bones:
        pb.matrix_basis = Matrix()
    for o in bpy.data.objects:
        o.select_set(o is arm or o.parent is arm)
    for image in bpy.data.images:
        if image.name.startswith('tripo_image'):
            image.name = 'fur'
    export(OUT / 'werewolf_young.glb', False)
    print('МОДЕЛЬ', [o.name for o in bpy.data.objects if o.select_get()])


def clip(name, spot):
    arm = load(SRC / f'm_{name}.blend')
    sc, hips = bpy.context.scene, arm.pose.bones['mixamorig_Hips']
    act = arm.animation_data.action
    f0, f1 = (int(round(x)) for x in act.frame_range)
    n = (f1 - f0) * K
    rest = hips.bone.matrix_local
    rows, yaw = [], []
    for i in range(n + 1):
        sc.frame_set(f0 + i // K, subframe=(i % K) / K)
        rows.append(({pb.name: pb.matrix_basis.copy() for pb in arm.pose.bones}, hips.matrix.copy()))
        y = heading(hips.matrix, rest)
        yaw.append(y if not yaw else yaw[-1] + (y - yaw[-1] + math.pi) % (2 * math.pi) - math.pi)
    a, b, c0, c1 = MOVES[name]
    body = [h for _, h in rows]
    if name == 'turn':
        for _ in range(3):
            yaw = [sum(yaw[max(i - 4, 0):i + 5]) / len(yaw[max(i - 4, 0):i + 5]) for i in range(n + 1)]
        m = (TURN_END - f0) * K
        share = [min(max((y - yaw[0]) / (yaw[m] - yaw[0]), 0), 1) for y in yaw]
        for i in range(1, n + 1):
            share[i] = 1.0 if i >= m else max(share[i], share[i - 1])
        table = [round(share[round(k / 20 * m)], 3) for k in range(21)]
        table[0], table[-1] = 0.0, 1.0
        at = lambda i: 1.0 if i >= m else table[int(i / m * 20)] + (table[int(i / m * 20) + 1] - table[int(i / m * 20)]) * (i / m * 20 % 1)
        body = [Matrix.Rotation(-math.pi * at(i), 4, 'Z') @ h for i, h in enumerate(body)]
        print('TURN_YAW :=', [[round(k / 20, 2), v] for k, v in enumerate(table)], 'конец, с:', m / 72, 'из', n / 72)
    flat = lambda v: Vector((v.x, v.y, 0))
    first = spot[a] - flat(body[0].translation)
    last = spot[b] - flat(body[-1].translation) if b else first
    if c1 == 0:                                            # круг: таз в среднем — на месте четверенек
        mid = sum((flat(h.translation) for h in body[:-1]), Vector()) / n
        first = last = spot[a] - mid
    ease = lambda x: (lambda u: u * u * (3 - 2 * u))(min(max(x, 0.0), 1.0))
    sc.render.fps = 24 * K
    arm.animation_data.action = bpy.data.actions.new(name)
    prev = {}
    for i, (pose, _) in enumerate(rows):
        w = ease((i / K + f0 - c0) / (c1 - c0)) if c1 else 0.0
        for bone, m in pose.items():
            pb = arm.pose.bones[bone]
            if pb == hips:
                pb.matrix = Matrix.Translation(first.lerp(last, w)) @ body[i]
            else:
                pb.matrix_basis = m
            pb.rotation_mode = 'QUATERNION'
            if pb == hips:
                pb.matrix = Matrix.Translation(first.lerp(last, w)) @ body[i]
            q = pb.rotation_quaternion
            if bone in prev and q.dot(prev[bone]) < 0:
                q = -q
                pb.rotation_quaternion = q
            prev[bone] = q.copy()
            pb.keyframe_insert('rotation_quaternion', frame=i + 1)
        hips.keyframe_insert('location', frame=i + 1)
    sc.frame_start, sc.frame_end = 1, n + 1
    for o in list(bpy.data.objects):
        if o is not arm:
            bpy.data.objects.remove(o)
    arm.select_set(True)
    export(OUT / 'clips' / f'wolf_{name}.glb', True)
    print('КЛИП', name, 'с:', round(n / 72, 3), 'сдвиг снят, ростов: начало', [round(x, 2) for x in first[:2]], 'конец', [round(x, 2) for x in last[:2]])


asked = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
(OUT / 'clips').mkdir(exist_ok=True)
if not asked or 'model' in asked:
    model()
where = spots()
for name in MOVES:
    if not asked or name in asked:
        clip(name, where)
