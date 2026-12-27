r"""Кузнец часовни для video2rig: модель игры в позе первого кадра, предметы кузни — в руках.
  "$MS_BLENDER" -b --factory-startup --python build_start.py -- <chapel_smith.glb> <forge|helmet|knee|stump|grind> <out.blend> [rig]
forge — стоит у наковальни, молот и клещи с раскалённой заготовкой; helmet — сидит, шлем на верстаке, молот сверху;
knee, stump — правит шлем на колене или на низком чурбаке: удар сверху вниз, локоть у тела;
grind — точит меч: круг между колен, правая нога на педали, меч плашмя на камне. Табурет — как в игре (0,49 м).
take — кадр «до»: руки свободны, инструмент лежит на своём месте игры (NpcModel.LOOKS.tools.rest); последним кадром ролика идёт обычный
start.png той же сцены. Камеры — те же: render_same.py. Вместо чурбака и верстака — тонкие стойки той же высоты: иначе не видно ног. rig — для читателя: риг живой, фартук сидящего — ключом
формы seat, клещи с заготовкой — один предмет Tongs. Потом export_rig.py -- --props Hammer,Tongs (сидя — Hammer,Helmet).
Потом: blender/render_start.py -- --out <проект>/start --side right --margin 1.45 (молот в правой руке — вид справа)."""
import math
import pathlib
import sys

import bpy
from mathutils import Matrix, Vector

HERE = pathlib.Path(__file__).resolve()
sys.path.insert(0, str(HERE.parents[1]))
import start_pose as sp  # noqa: E402
from start_pose import aim, ball, bone, grip, hand, curl, hold, material, model, reach, rod, rotate  # noqa: E402

glb, scene, out = sys.argv[sys.argv.index('--') + 1:][:3]
PROPS = HERE.parents[4] / 'assets/props'
SMITHY = str(PROPS / 'smith' / 'prop_smith_%s.glb')
ANVIL = 0.947           # лицо наковальни над полом кузни (build_village.py: чурбак + наковальня)
TABLE = 0.86            # столешница верстака
SEAT = 0.60             # табурет под ним
HELMET_BOARD = -0.50    # середина столешницы по глубине
HELMET_X = 0.29         # шлем — слева от него: прямо перед ним шлем и молот закрывали лицо
HAMMER = 0.55           # длина молота
sp.load(glb, 1.8, 'ChapelSmith_Rig')
rest = [tuple(v.co) for v in sp.body.data.vertices]
RIG = 'rig' in sys.argv
TAKE = 'take' in sys.argv
if sp.body.data.shape_keys:
    seat = [tuple(p.co) for p in sp.body.data.shape_keys.key_blocks['seat'].data]
    sp.body.shape_key_clear()
    if RIG and scene != 'forge':
        for v, co in zip(sp.body.data.vertices, seat):
            v.co = co
iron, hot = material('iron', (0.10, 0.10, 0.11), 0.45, 1), material('hot', (1.0, 0.33, 0.06), 0.4, 0, 3)


def legs(angles):
    for s, k in (('Left', 1), ('Right', -1)):
        up, low, foot = angles
        aim(s + 'UpLeg', s + 'Leg', (k * up[0], *up[1:]))
        aim(s + 'Leg', s + 'Foot', (k * low[0], *low[1:]))
        aim(s + 'Foot', s + 'ToeBase', (k * foot[0], *foot[1:]))


def step(side, ankle, knee, toe):
    """Нога: лодыжка — в точку, колено смотрит вдоль knee, носок — вдоль toe."""
    sp.update()
    a, b, c = (bone(side + n).head.copy() for n in ('UpLeg', 'Leg', 'Foot'))
    up, low = (b - a).length, (c - b).length
    way = Vector(ankle) - a
    d = min(way.length, (up + low) * 0.995)
    way.normalize()
    out_way = (Vector(knee) - way * Vector(knee).dot(way)).normalized()
    k = (up * up + d * d - low * low) / (2 * d)
    joint = a + way * k + out_way * math.sqrt(max(up * up - k * k, 0))
    aim(side + 'UpLeg', side + 'Leg', joint - a)
    aim(side + 'Leg', side + 'Foot', a + way * d - joint)
    aim(side + 'Foot', side + 'ToeBase', toe)


def hammer(at, shaft, face, held):
    """Молот игры: хват в held (доля длины от низа рукояти), боёк смотрит вдоль face."""
    z = Vector(shaft).normalized()                      # рукоять: в файле Y вверх, в Blender — Z
    x = Vector(face)
    x = (x - z * x.dot(z)).normalized()
    turn = Matrix((x, z.cross(x), z)).transposed().to_4x4()
    return model('Hammer', SMITHY % 'hammer', HAMMER, Matrix.Translation(Vector(at) - z * HAMMER * (held - 0.5)) @ turn)


def stand(y, top, plate, x=0.0):
    rod('StandFoot', (x, y, 0), (x, y, 0.03), 0.14, iron, 0.12)
    rod('Stand', (x, y, 0.03), (x, y, top), 0.02, iron)
    rod('StandTop', (x, y, top - 0.02), (x, y, top), plate, iron)


# где предмет лежит в игре: rest @ fit из NpcModel.LOOKS (столбцы и начало), место кузнеца (at)
LIES = {
    'forge': ('hammer', (0.0, -4.43), ((0.5928, 0.7481, 0.2984), (-0.3891, -0.0584, 0.9193), (0.7051, -0.6611, 0.2565), (-0.3752, 1.1088, -3.8495)),
              ((0.1641, 0.5056, 0.1411), (0.3260, -0.2140, 0.3878), (0.4114, -0.0321, -0.3636), (-0.0384, 0.0248, -0.0459))),
    'stump': ('hammer', (-1.81, -3.95), ((0.2657, -0.8577, -0.4400), (0.6764, -0.1593, 0.7191), (-0.6868, -0.4887, 0.5379), (-1.9788, 0.3257, -3.2778)),
              ((-0.1059, 0.5396, 0.0100), (0.3537, 0.0617, 0.4167), (0.4077, 0.0867, -0.3589), (-0.0414, -0.0077, -0.0492))),
    'tongs': ('tongs', (0.0, -4.43), ((-0.2814, 0.7881, 0.5475), (-0.2088, 0.5066, -0.8365), (-0.9366, -0.3498, 0.0220), (0.1891, 1.1626, -3.8619)),
              ((1, 0, 0), (0, 1, 0), (0, 0, 1), (0, 0, 0))),
}
YARD = 0.12             # пол кузни над двором


def lies(name, key):
    file, at, rest_, fit = LIES[key]
    full = lambda c: Matrix([[c[j][i] for j in range(4)] for i in range(3)] + [[0, 0, 0, 1]])
    turn = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))        # оси Godot → Blender
    game = Matrix.Translation((-at[0], -YARD, -at[1])) @ full(rest_) @ full(fit)
    return model(name, SMITHY % file, 1, turn @ game @ turn.inverted())


def free_hands():
    """Кадр «до»: стоя — руки опущены, сидя — ладони на бёдрах; корпус прямее, смотрит на инструмент."""
    for s, k in (('Left', 1), ('Right', -1)):
        for n in ('Thumb', 'Index', 'Middle', 'Ring', 'Pinky'):
            for i in (1, 2, 3):
                bone(f'{s}Hand{n}{i}').matrix_basis = Matrix()
    rotate('Spine', (1, 0, 0), math.radians({'forge': -6, 'grind': -18}.get(scene, -4)))
    for s, k in (('Left', 1), ('Right', -1)):
        if scene == 'forge':
            aim(s + 'Arm', s + 'ForeArm', (k * 0.34, 0.06, -1))
            aim(s + 'ForeArm', s + 'Hand', (k * 0.10, -0.30, -1))
            _, _, n = hand(s, (k * 0.02, -0.18, -1), (-k, 0.25, 0))
            curl(s, n, (22, 28, 18), 6)
            continue
        hip, knee = bone(s + 'UpLeg').head.copy(), bone(s + 'Leg').head.copy()
        along = (knee - hip).normalized()
        reach(s, hip.lerp(knee, 0.50) + Vector((k * 0.02, 0, 0.125)), (k * 0.9, 0.45, -0.25))
        _, _, n = hand(s, along + Vector((-k * 0.25, 0, 0.0)), (0, -0.1, -1))
        curl(s, n, (14, 18, 12), 4)


if scene == 'forge':
    legs(((0.13, -0.10, -1), (0.06, 0.12, -1), (0.25, -1, -0.45)))
    sp.lift(-sp.low())
    rotate('Spine', (1, 0, 0), math.radians(10))
    rotate('Head', (1, 0, 0), math.radians(14))
    y = -0.58
    under = ANVIL - 0.435
    stand(y, under, 0.10)
    model('Anvil', SMITHY % 'anvil', 1.0, Matrix.Translation((0, y, under + 0.216)))
    work = Vector((0.0, y, ANVIL + 0.012))
    rod('Billet', work + Vector((-0.14, 0, 0)), work + Vector((0.16, 0, 0)), 0.014, hot)
    # клещи: губки — на правом от зрителя конце заготовки, ручки — в левой руке
    jaw = work + Vector((0.14, 0, 0.004))
    way = (jaw - Vector((0.36, y + 0.30, ANVIL + 0.13))).normalized()
    at, u = hold('Left', jaw, 0.34, way, (-0.5, 0.35, -0.8), (0.9, 0.4, -0.8))
    side = u.cross(Vector((0, 0, 1))).normalized()
    pivot = jaw - u * 0.09
    for i, k in enumerate((-1, 1)):
        rod(f'Tongs{i}', at - u * 0.10 + side * 0.012 * k, pivot, 0.008, iron)
        rod(f'TongsJaw{i}', pivot, jaw + Vector((0, 0, 0.016 * k)), 0.009, iron)
    ball('TongsPin', pivot, (0.016, 0.016, 0.016), iron)
    # молот: боёк лежит на заготовке
    face = work + Vector((-0.03, 0.0, 0.014 + 0.181 * HAMMER))
    shaft = (face - Vector((-0.40, y + 0.26, ANVIL + 0.22))).normalized()
    held = 0.24
    at, u = hold('Right', face, HAMMER * (0.9 - held), shaft, (0.5, 0.35, -0.75), (-0.9, 0.5, -0.7))
    hammer(at, u, (0, 0, 1), held)
else:
    legs(((0.30, -1, -0.24), (0.04, 0.06, -1), (0.18, -1, -0.45)))
    sp.lift(-sp.low())
    sp.lift(0, 0.12)
    st = model('Stool', str(PROPS / 'stool/prop_stool.glb'), 1, Matrix())
    zs = [v.co.z for v in st.data.vertices]
    top = 0.49 if scene == 'grind' else bone('Hips').head.z - 0.10
    print('таз', round(bone('Hips').head.z, 3), 'сиденье', round(top, 3), 'в игре', SEAT)
    st.data.transform(Matrix.Translation((0, bone('Hips').head.y + (0.08 if scene == 'grind' else 0.02), 0)) @ Matrix.Scale(top / (max(zs) - min(zs)), 4)
                      @ Matrix.Translation((0, 0, -min(zs))))
    rotate('Spine', (1, 0, 0), math.radians(8))
    rotate('Spine1', (0, 0, 1), math.radians(12))
    rotate('Head', (0, 0, 1), math.radians(14))
    rotate('Head', (1, 0, 0), math.radians(16))
    if scene == 'grind':
        rotate('Spine', (1, 0, 0), math.radians(24))
        rotate('Spine1', (0, 0, 1), math.radians(-7))       # корпус прямо к кругу
        rotate('Head', (0, 0, 1), math.radians(-12))
        rotate('Head', (1, 0, 0), math.radians(-6))
        wheel = Vector((0.0, -0.68, 0.644))
        place = Matrix.Translation((-0.07, wheel.y, 0)) @ Matrix.Rotation(math.radians(-90), 4, 'Z')
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=SMITHY % 'grindstone')
        for o in set(bpy.data.objects) - before:
            o.matrix_world = place @ o.matrix_world
        bpy.context.view_layer.update()
        step('Right', (-0.36, -0.40, 0.15), (-0.55, -1, 0.3), (-0.10, -1, -0.42))
        step('Left', (0.40, -0.40, 0.135), (0.55, -1, 0.3), (0.25, -1, -0.45))
        a = math.radians(52)                                # где меч касается круга: градусов над горизонтом, со стороны кузнеца
        out_way, along = Vector((0, math.cos(a), math.sin(a))), Vector((0, -math.sin(a), math.cos(a)))
        tip = Vector((0.98, -0.10, 0.10)).normalized()      # меч: остриё — к левой руке
        flat = (out_way - tip * out_way.dot(tip)).normalized()
        long = 0.95
        middle = wheel + out_way * (0.26 + 0.012 * long) - tip * 0.10 * long
        model('Sword', SMITHY % 'sword', long, Matrix.Translation(middle) @ Matrix((-tip, flat, (-tip).cross(flat))).transposed().to_4x4())
        hold('Right', middle + Vector((0, -0.055, -0.02)), 0.335 * long, tip, (0.0, -0.80, -0.55), (-0.9, 0.5, -0.5))
        spot = middle + tip * 0.37 * long + flat * 0.02
        reach('Left', spot - along * 0.095 + flat * 0.055, (0.9, 0.5, -0.5))
        _, _, n = hand('Left', along, -flat)
        curl('Left', n, (20, 18, 12))
    elif scene == 'helmet':
        x, y = HELMET_X, bone('Hips').head.y - 0.60
        stand(y, TABLE, 0.13, x)
        scale = 0.37
        helm = Matrix.Translation((x, y, TABLE + 0.437 * scale)) @ Matrix.Rotation(math.radians(-22), 4, 'Z')
        model('Helmet', SMITHY % 'helmet', scale, helm)
        reach('Left', (x + 0.20, y + 0.11, TABLE + 0.15), (0.9, 0.5, -0.8))
        _, _, n = hand('Left', (-0.35, -0.85, 0.15), (-0.8, 0.2, -0.4))
        curl('Left', n, (22, 28, 20), 8)
        # удар — в бок купола, сверху и справа: лицо остаётся открытым
        out_way, spot, shaft = Vector((-0.8, 0.0, 0.6)), Vector((x - 0.085, y + 0.01, TABLE + 0.24)), (0.45, -0.68, 0.58)
        held = 0.34
    else:
        # удар сверху вниз, локоть у тела: на столе верх шлема выше плеча, и кисть приходилось выворачивать (автор забраковал)
        knee = scene == 'knee'
        rotate('Spine', (1, 0, 0), math.radians(2 if knee else 9))
        rotate('Head', (1, 0, 0), math.radians(8))
        scale = 0.37
        base = Vector((0.150, -0.235, 0.735)) if knee else Vector((0.06, -0.50, 0.50))
        tilt = Matrix.Rotation(math.radians(-34), 4, 'Y') @ Matrix.Rotation(math.radians(10), 4, 'X') if knee else Matrix.Rotation(math.radians(-8), 4, 'Y')
        helm = Matrix.Translation(base) @ tilt @ Matrix.Translation((0, 0, 0.437 * scale)) @ Matrix.Rotation(math.radians(-12), 4, 'Z')
        h = model('Helmet', SMITHY % 'helmet', scale, helm)
        if not knee:
            b = model('Block', SMITHY % 'block', 1.0, Matrix())
            zs, xs = [v.co.z for v in b.data.vertices], [v.co.x for v in b.data.vertices]
            b.data.transform(Matrix.Translation((base.x, base.y, 0)) @ Matrix.Diagonal((0.30 / (max(xs) - min(xs)),) * 2 + (base.z / (max(zs) - min(zs)), 1))
                             @ Matrix.Translation((0, 0, -min(zs))))
        side = helm.to_3x3() @ Vector((1, 0, 0))
        grab = helm @ Vector((0.115, 0.03, 0.02) if knee else (0.120, 0.05, -0.03))
        reach('Left', grab + side * 0.035 + Vector((0.02, 0.10, 0.03) if knee else (0.01, 0.10, 0.035)), (0.8, 0.5, -0.8))
        _, _, n = hand('Left', (-0.30, -0.85, -0.45) if knee else (-0.12, -0.95, -0.30), -side)
        curl('Left', n, (24, 30, 20), 8)
        # куда бьёт: точка купола справа сверху, боёк — по нормали к железу
        out_way = Vector((-0.42, 0.02, 0.9) if knee else (-0.30, 0.10, 0.95)).normalized()
        bpy.context.view_layer.update()
        middle = helm @ Vector((-0.03, 0, 0.05))
        _, spot, _, _ = h.ray_cast(middle + out_way * 0.6, -out_way)[0], *h.ray_cast(middle + out_way * 0.6, -out_way)[1:]
        shaft = Vector((0.78, -0.52, 0))
        shaft = shaft - out_way * shaft.dot(out_way)
        held = 0.28
    if scene != 'grind':
        face = spot + out_way * (0.181 * HAMMER + 0.004)
        at, u = hold('Right', face, HAMMER * (0.9 - held), shaft, (0.5, 0.35, -0.75), (-0.9, 0.5, -0.7) if scene == 'helmet' else (-0.30, 0.6, -1.0))
        hammer(at, u, out_way, held)
    if scene == 'helmet' and ('take' in sys.argv or 'board' in sys.argv):       # столешница: есть на чём лежать молоту; board — для последнего кадра
        o = rod('Board', (-0.48, HELMET_BOARD, TABLE - 0.012), (0.52, HELMET_BOARD, TABLE - 0.012), 0.2, iron)
        o.data.transform(Matrix.Diagonal((0.06, 1, 1, 1)))
    if TAKE:
        free_hands()
        if scene == 'grind':                            # меч лежит на левой балке станины, рукоятью к кузнецу
            bpy.data.objects.remove(bpy.data.objects['Sword'])
            tip, flat = Vector((0, -1, 0.065)).normalized(), Vector((0, 0.065, 1)).normalized()
            model('Sword', SMITHY % 'sword', 0.95, Matrix.Translation((0.212, -0.745, 0.656)) @ Matrix((-tip, flat, (-tip).cross(flat))).transposed().to_4x4())
        elif scene == 'helmet':                         # молот лежит на верстаке перед ним, рукоятью к правой руке
            bpy.data.objects.remove(bpy.data.objects['Hammer'])
            hammer((-0.13, -0.50, TABLE + 0.045), (0.86, -0.5, 0.03), (0.5, 0.86, 0), 0.5)
        else:
            bpy.data.objects.remove(bpy.data.objects['Hammer'])
            lies('Hammer', scene)
    if not RIG:
        sp.drape(rest, (0.40, 1.00), 0.36, (0.84, 0.96), front=-0.02, belly=0.07)
if TAKE and scene == 'forge':
    free_hands()
    for n in ('Hammer', 'Tongs0', 'Tongs1', 'TongsJaw0', 'TongsJaw1', 'TongsPin', 'Billet'):
        bpy.data.objects.remove(bpy.data.objects[n])
    lies('Hammer', 'forge')
    lies('Tongs', 'tongs')
if RIG and scene == 'forge':
    parts = [bpy.data.objects[n] for n in ('Tongs0', 'Tongs1', 'TongsJaw0', 'TongsJaw1', 'TongsPin', 'Billet')]
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    parts[0].name = 'Tongs'
bpy.ops.wm.save_as_mainfile(filepath=out)
