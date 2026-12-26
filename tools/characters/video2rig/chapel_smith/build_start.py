r"""Кузнец часовни для video2rig: модель игры в позе первого кадра, предметы кузни — в руках.
  "$MS_BLENDER" -b --factory-startup --python build_start.py -- <chapel_smith.glb> <forge|helmet|knee|stump|grind> <out.blend> [rig]
forge — стоит у наковальни, молот и клещи с раскалённой заготовкой; helmet — сидит, шлем на верстаке, молот сверху;
knee, stump — правит шлем на колене или на низком чурбаке: удар сверху вниз, локоть у тела;
grind — точит меч: круг между колен, правая нога на педали, меч плашмя на камне. Табурет — как в игре (0,49 м).
Вместо чурбака и верстака — тонкие стойки той же высоты: иначе не видно ног. rig — для читателя: риг живой, фартук сидящего — ключом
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
HELMET_X = 0.29         # шлем — слева от него: прямо перед ним шлем и молот закрывали лицо
HAMMER = 0.55           # длина молота
sp.load(glb, 1.8, 'ChapelSmith_Rig')
rest = [tuple(v.co) for v in sp.body.data.vertices]
RIG = 'rig' in sys.argv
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
    if not RIG:
        sp.drape(rest, (0.40, 1.00), 0.36, (0.84, 0.96), front=-0.02, belly=0.07)
if RIG and scene == 'forge':
    parts = [bpy.data.objects[n] for n in ('Tongs0', 'Tongs1', 'TongsJaw0', 'TongsJaw1', 'TongsPin', 'Billet')]
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    parts[0].name = 'Tongs'
bpy.ops.wm.save_as_mainfile(filepath=out)
