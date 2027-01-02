r"""Травница для video2rig: модель игры в позе первого кадра.
  "$MS_BLENDER" -b --factory-startup --python build_start.py -- <herbalist.glb> <garden|bud|tale|tied_side|tied_wall|tied_post|stand> <out.blend> [rig] [from=<garden.blend>] [look=<папка>]
garden — на коленях за грядкой, в фартуке: левая держит стебель под головкой (созрел ли), в правой медный серпик у стебля;
bud — то же место после среза: от травы остался стебель, левая трогает соседний зелёный бутон (конец «срезает», начало и конец «осматривает»); tale — стоит без фартука, рука на поясе, другая начинает рассказ.
tied_… — связанная в хижине разбойников, без фартука: side — лежит на боку, руки за спиной; wall — сидит у стены, связанные руки на коленях; post — на коленях у столба, руки за ним.
stand — стоит за грядкой в фартуке, руки опущены, серпик лежит на борту: начало «опускается к грядке» (конец — garden); грядка и растения — из from.
rig — без грядки, растений и серпика (export_rig и обучению читателя нужен только персонаж). look — быстрые снимки позы спереди, сбоку и в три четверти.
Потом: blender/render_start.py -- --out <проект>/start --margin 1.3
"""
import math
import random
import sys

import bpy
from mathutils import Matrix, Vector

args = sys.argv[sys.argv.index('--') + 1:]
glb, scene, out = args[:3]
HEIGHT = 1.68
BED = 0.8                       # грядка в игре (build_village.py): масштаб модели
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
for o in [o for o in bpy.data.objects if o.name.startswith('Icosphere')]:       # форма костей от импорта
    bpy.data.objects.remove(o)
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
body, apron = bpy.data.objects['Body'], bpy.data.objects['Apron']
arm.name = 'Herbalist_Rig'
for pb in arm.pose.bones:
    pb.custom_shape = None
    pb.name = pb.name.replace(':', '_')
for o in (arm, body, apron):
    o.data.transform(Matrix.Scale(HEIGHT, 4) @ o.matrix_world)
    o.parent = None
    o.matrix_world = Matrix()
body.parent = apron.parent = arm
if scene == 'tale' or scene.startswith('tied'):
    bpy.data.objects.remove(apron)
bone = lambda n: arm.pose.bones[n if n.startswith('Skirt') else 'mixamorig_' + n]
update = bpy.context.view_layer.update


def rotate(name, axis, angle):
    b = bone(name)
    update()
    p = b.head.copy()
    b.matrix = Matrix.Translation(p) @ Matrix.Rotation(angle, 4, Vector(axis)) @ Matrix.Translation(-p) @ b.matrix
    update()


def aim(name, child, direction):
    update()
    q = (bone(child).head - bone(name).head).rotation_difference(Vector(direction))
    axis, angle = q.to_axis_angle()
    rotate(name, axis, angle)


def reach(side, wrist, elbow):
    """Плечо и предплечье — так, чтобы кисть пришла в точку; elbow — куда смотрит локоть."""
    update()
    a, b, c = bone(side + 'Arm').head.copy(), bone(side + 'ForeArm').head.copy(), bone(side + 'Hand').head.copy()
    up, low = (b - a).length, (c - b).length
    way = Vector(wrist) - a
    d = min(way.length, (up + low) * 0.995)
    way.normalize()
    side_way = Vector(elbow) - way * Vector(elbow).dot(way)
    side_way.normalize()
    k = (up * up + d * d - low * low) / (2 * d)
    joint = a + way * k + side_way * math.sqrt(max(up * up - k * k, 0))
    aim(side + 'Arm', side + 'ForeArm', joint - a)
    aim(side + 'ForeArm', side + 'Hand', a + way * d - joint)


def hand(side, fingers, palm):
    """Пальцы и ладонь — по направлениям."""
    update()
    f = (bone(side + 'HandMiddle1').head - bone(side + 'Hand').head).normalized()
    u = bone(side + 'HandIndex1').head - bone(side + 'HandPinky1').head
    u = (u - f * u.dot(f)).normalized()
    n = u.cross(f) if side == 'Right' else f.cross(u)
    F = Vector(fingers).normalized()
    N = Vector(palm)
    N = (N - F * N.dot(F)).normalized()
    U = F.cross(N) if side == 'Right' else N.cross(F)
    turn = Matrix((F, U, N)).transposed() @ Matrix((f, u, n)).transposed().inverted()
    b = bone(side + 'Hand')
    b.matrix = Matrix.Translation(b.head) @ turn.to_4x4() @ Matrix.Translation(-b.head) @ b.matrix
    update()
    return F, U, N


def curl(side, n, angles, thumb=0.0):
    """Согнуть пальцы к ладони: ось — поперёк пальца, у рига Tripo оси костей у рук разные."""
    for finger in ('Index', 'Middle', 'Ring', 'Pinky'):
        for i, a in enumerate(angles):
            b = f'{side}Hand{finger}{i + 1}'
            update()
            d = (bone(f'{side}Hand{finger}{i + 2}').head - bone(b).head).normalized()
            normal = n if i == 0 else normal
            axis = d.cross(normal).normalized()
            turn = Matrix.Rotation(math.radians(a), 3, axis)
            rotate(b, axis, math.radians(a))
            normal = turn @ normal
    if thumb:
        for i in (1, 2):
            b = f'{side}HandThumb{i}'
            update()
            d = (bone(f'{side}HandThumb{i + 1}').head - bone(b).head).normalized()
            goal = (bone(f'{side}HandIndex2').head - bone(b).head).normalized()
            rotate(b, d.cross(goal).normalized(), math.radians(thumb))


def material(name, color, rough=0.5, metal=0.0, glow=0.0, alpha=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    s = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    s.inputs['Base Color'].default_value = (*color, 1)
    s.inputs['Roughness'].default_value = rough
    s.inputs['Metallic'].default_value = metal
    s.inputs['Emission Color'].default_value = (*color, 1)
    s.inputs['Emission Strength'].default_value = glow
    return m


def rod(name, a, b, r, mat, r2=None):
    a, b = Vector(a), Vector(b)
    bpy.ops.mesh.primitive_cone_add(vertices=20, radius1=r, radius2=r if r2 is None else r2, depth=(b - a).length)
    o = bpy.context.object
    o.name = name
    o.matrix_world = Matrix.Translation((a + b) / 2) @ Vector((0, 0, 1)).rotation_difference(b - a).to_matrix().to_4x4()
    o.data.materials.append(mat)
    return o


def ball(name, at, size, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=28, ring_count=18, location=at)
    o = bpy.context.object
    o.name, o.scale = name, size
    bpy.ops.object.shade_smooth()
    o.data.materials.append(mat)
    return o


def lay(chain, *ways):
    """Цепочка подола: направление каждого из трёх звеньев."""
    for k, way in enumerate(ways):
        b = bone(f'Skirt_{chain}_{k}')
        update()
        q = (b.tail - b.head).rotation_difference(Vector(way).normalized())
        b.matrix = Matrix.Translation(b.head) @ q.to_matrix().to_4x4() @ Matrix.Translation(-b.head) @ b.matrix
    update()


def ground():
    deps = bpy.context.evaluated_depsgraph_get()
    return min((body.matrix_world @ v.co).z for v in body.evaluated_get(deps).data.vertices)


def sheet(name, rows, mat):
    """Полоса из поперечных рядов точек."""
    w = len(rows[0])
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p) for row in rows for p in row], [], [(i * w + j, i * w + j + 1, (i + 1) * w + j + 1, (i + 1) * w + j) for i in range(len(rows) - 1) for j in range(w - 1)])
    for f in me.polygons:
        f.use_smooth = True
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    me.materials.append(mat)
    return o


def leaf(at, way, long, wide, mat, droop=0.5):
    """Лист: ланцетный, с желобком по жилке и поникшим концом."""
    way = Vector(way).normalized()
    side = way.cross(Vector((0, 0, 1))).normalized()
    up = side.cross(way)
    rows = []
    for i in range(9):
        t = i / 8
        w = wide * math.sin(math.pi * min(1, 0.06 + t * 0.94)) ** 0.8
        c = Vector(at) + way * long * t - Vector((0, 0, 1)) * long * droop * t * t
        rows.append([c + side * w * k + up * abs(k) * w * 0.5 for k in (-0.5, -0.25, 0, 0.25, 0.5)])
    return sheet('Leaf', rows, mat)


BUD = Vector((0.185, -0.19, 0.17))                         # зелёный бутон по соседству: от борта грядки и земли


def herb(root, top, ripe, seed, stump=False):
    """Трава с одним стеблем. ripe — верхние листья и головка налились тёмно-красным; иначе бутон ещё зелёный."""
    rnd = random.Random(seed)
    green, young = material('leaf', (0.055, 0.105, 0.03), 0.55), material('young', (0.11, 0.17, 0.05), 0.55)
    blood, bloom = material('blood', (0.20, 0.014, 0.018), 0.55), material('bloom', (0.24, 0.016, 0.028), 0.6)
    stalk = material('stalk', (0.10, 0.06, 0.03) if ripe else (0.09, 0.13, 0.04), 0.6)
    root, top = Vector(root), Vector(top)
    bend = Vector((rnd.uniform(-0.012, 0.012), rnd.uniform(-0.008, 0.008), 0))
    at = lambda t: root.lerp(top, t) + bend * math.sin(math.pi * t)
    for i in range(2 if stump else 7):
        rod('Stem', at(i / 7), at((i + 1) / 7), 0.0056 - 0.0004 * i, stalk, 0.0052 - 0.0004 * i)
    n = 9
    for i in range(n):
        t = 0.10 + 0.80 * i / (n - 1)
        if 0.28 < t < 0.42 or stump and t > 0.28:                                 # место среза открыто
            continue
        a = i * 2.4 + rnd.uniform(-0.3, 0.3)
        k = 1 - 0.55 * t
        leaf(at(t), (math.cos(a), math.sin(a), 0.55), 0.17 * k, 0.062 * k, blood if ripe and t > 0.45 else green if ripe or t < 0.5 else young, 0.45)
    if stump:
        return
    if not ripe:
        for i in range(7):                                  # бутон
            a, q = i * 2.4, math.sqrt((i + 0.5) / 7) * 0.009
            ball('Bud', top + Vector((math.cos(a) * q, math.sin(a) * q, 0.010 - q * q * 16)), (0.005, 0.005, 0.009), young)
        return
    for i in range(34):                                     # раскрытая головка: узкие лепестки рядами
        a, t = i * 2.4, math.sqrt((i + 0.5) / 34)
        leaf(top + Vector((math.cos(a), math.sin(a), 0)) * 0.005, (math.cos(a) * t, math.sin(a) * t, 1.15 - t), 0.022 + 0.014 * t, 0.010, bloom if i % 3 else blood, 0.25)


def fist(side, *fingers):
    """Середина сжатых пальцев: там проходит рукоять."""
    update()
    p = [bone(f'{side}Hand{f}{i}').head for f in fingers for i in (1, 2, 3, 4)]
    return sum(p, Vector()) / len(p)


def harvest(g, axis, cut, flower, root, soil, edge):
    """Серпик в правой руке: деревянная ручка, медное лезвие заходит за стебель. Спелая трава и рядом неспелая."""
    wood, copper = material('wood', (0.20, 0.115, 0.06), 0.7), material('copper', (0.42, 0.20, 0.095), 0.38, 0.85)
    way = (axis + (cut - g).normalized() * 0.6).normalized()
    side = (way.cross(Vector((0, 0, 1))).normalized() + Vector((0, 0, 0.75))).normalized()      # от неё, за стебель; лезвие с наклоном, чтобы его было видно
    side = (side - way * side.dot(way)).normalized()
    flat = way.cross(side).normalized()
    rod('KnifeGrip', g - way * 0.055, g + way * 0.048, 0.0115, wood, 0.0095)
    start, rows = g + way * 0.046, []
    reach_, deep = (cut - start).dot(way) + 0.026, max((cut - start).dot(side), 0) + 0.040
    for i in range(15):                                     # дуга: вперёд, за стебель и чуть обратно к ней
        t = i / 14
        c = start + way * reach_ * math.sin(t * math.pi * 0.62) + side * deep * (1 - math.cos(t * math.pi * 0.85)) * 0.62
        d = way * math.cos(t * math.pi * 0.62) * reach_ + side * deep * math.sin(t * math.pi * 0.85)
        inner = d.normalized().cross(flat)
        w = 0.016 * (1 - t) ** 0.55 + 0.0012
        z = flat * 0.0016 * (1 - 0.6 * t)
        rows.append([c - inner * w * 0.5 + z * 0.2, c + inner * w * 0.5 + z, c + inner * w * 0.5 - z, c - inner * w * 0.5 - z * 0.2, c - inner * w * 0.5 + z * 0.2])
    sheet('KnifeBlade', rows, copper)
    herb(root, flower, True, 3, scene == 'bud')
    herb((0.165, edge - 0.17, soil - 0.02), BUD + Vector((0, edge, soil)), False, 5)


def turn_body(matrix):
    b = bone('Hips')
    update()
    p = b.head.copy()
    b.matrix = Matrix.Translation(p) @ matrix.to_4x4() @ Matrix.Translation(-p) @ b.matrix
    update()


def settle(lift=0.0):
    """Поставить на пол: самая низкая точка тела — на нём."""
    b = bone('Hips')
    b.matrix = Matrix.Translation((0, 0, low - ground() + lift)) @ b.matrix
    update()


def rope(name, center, axis, wide, turns=4, r=0.0065, flat=None, squash=1.0):
    """Верёвка в несколько витков вокруг оси; squash — насколько петля сплюснута поперёк flat."""
    axis = Vector(axis).normalized()
    u = Vector(flat or (0, 0, 1))
    u = (u - axis * u.dot(axis)).normalized()
    v = axis.cross(u)
    c = bpy.data.curves.new(name, 'CURVE')
    c.dimensions, c.bevel_depth, c.bevel_resolution = '3D', r, 3
    s = c.splines.new('POLY')
    n = turns * 24
    s.points.add(n)
    for i in range(n + 1):
        a = 2 * math.pi * i / 24
        p = Vector(center) + axis * (i / n - 0.5) * turns * r * 2.1 + u * math.cos(a) * wide + v * math.sin(a) * wide * squash
        s.points[i].co = (*p, 1)
    o = bpy.data.objects.new(name, c)
    bpy.context.collection.objects.link(o)
    c.materials.append(material('rope', (0.30, 0.21, 0.11), 0.9))
    return o


def tied(kind):
    """Связанная: поза, потом верёвки на запястьях и щиколотках."""
    mid = lambda a, b, t=0.5: bone(a).head.lerp(bone(b).head, t)
    if kind == 'side':                                      # на правом боку, головой влево, лицом к нам
        turn_body(Matrix.Rotation(math.radians(-90), 3, 'Y'))
        turn_body(Matrix.Rotation(math.radians(-14), 3, 'X'))           # чуть навзничь: лицо и плечи видны
        for s, z, k in (('Left', -0.12, 0.0), ('Right', 0.05, 0.08)):
            aim(s + 'UpLeg', s + 'Leg', (0.60 + k, -0.85, z))
            aim(s + 'Leg', s + 'Foot', (0.80, 0.62, -0.10 if s == 'Left' else 0.0))
            aim(s + 'Foot', s + 'ToeBase', (0.72, -0.55, -0.05))
        rotate('Spine', (0, 0, 1), math.radians(-10))
        rotate('Spine1', (0, 0, 1), math.radians(-10))
        rotate('Neck', (0, 1, 0), math.radians(-16))
        rotate('Head', (0, 1, 0), math.radians(-14))
        rotate('Head', (0, 0, 1), math.radians(-12))
        back = bone('Hips').head + Vector((-0.16, 0.20, 0.0))
        reach('Left', back + Vector((0.0, 0.01, 0.045)), (0.1, 1, 0.5))
        reach('Right', back + Vector((0.0, 0.01, -0.035)), (0.1, 1, -0.3))
        for s, k in (('Left', 1), ('Right', -1)):
            _, _, n = hand(s, (0.95, 0.15, -0.1 * k), (0, 0.35, -k))
            curl(s, n, (28, 36, 24), 10)
        for i in range(8):                                  # подол: по бёдрам, свисает к полу
            a = 2 * math.pi * i / 8
            x, y = math.sin(a), -math.cos(a)
            down = min(x, 0) * 0.02                         # нижние цепочки — по полу, верхние опускаются на ноги
            lay(i, (0.72, -0.62 - 0.25 * max(-y, 0) + 0.3 * max(y, 0), down - 0.10 * max(x, 0)), (0.9, -0.30 + 0.25 * y, down - 0.22 * max(x, 0)), (0.9, 0.35 + 0.15 * y, down - 0.30 * max(x, 0)))
        settle(-0.012)
    elif kind == 'wall':                                    # сидит, спиной к стене, колени подняты, голова опущена
        turn_body(Matrix.Rotation(math.radians(-12), 3, 'X'))
        for s, k in (('Left', 1), ('Right', -1)):
            aim(s + 'UpLeg', s + 'Leg', (-k * 0.02, -0.80, 0.52))
            aim(s + 'Leg', s + 'Foot', (-k * 0.05, -0.30, -1))
            aim(s + 'Foot', s + 'ToeBase', (k * 0.06, -1, -0.55))
        rotate('Spine1', (1, 0, 0), math.radians(14))
        rotate('Neck', (1, 0, 0), math.radians(12))
        rotate('Head', (1, 0, 0), math.radians(8))
        rotate('Head', (0, 1, 0), math.radians(12))
        knees = mid('LeftLeg', 'RightLeg') + Vector((0, -0.02, 0.115))
        reach('Left', knees + Vector((0.045, 0.02, 0.0)), (1, 0.3, -0.5))
        reach('Right', knees + Vector((-0.045, 0.02, 0.005)), (-1, 0.3, -0.5))
        for s, k in (('Left', 1), ('Right', -1)):
            _, _, n = hand(s, (-k * 0.20, -0.75, -0.65), (-k * 0.8, 0.1, -0.5))
            curl(s, n, (24, 34, 22), 10)
        for i in range(8):
            a = 2 * math.pi * i / 8
            x, y = math.sin(a), -math.cos(a)
            if y < 0.3:
                lay(i, (x * 0.3, -0.82, 0.50), (x * 0.20, -0.72, 0.10), (x * 0.1, 0.05, -1))
            else:
                lay(i, (x * 0.5, 0.15, -1), (x * 0.7, -0.5, -0.25), (x * 0.5, -1, -0.05))
        settle(-0.01)
    else:                                                   # на коленях, сидит на пятках, руки за столбом
        for s, k in (('Left', 1), ('Right', -1)):
            aim(s + 'UpLeg', s + 'Leg', (k * 0.22, -1, -0.30))
            aim(s + 'Leg', s + 'Foot', (-k * 0.10, 1, -0.06))
            aim(s + 'Foot', s + 'ToeBase', (k * 0.05, 1, -0.2))
        rotate('Spine1', (1, 0, 0), math.radians(10))
        rotate('Neck', (1, 0, 0), math.radians(16))
        rotate('Head', (1, 0, 0), math.radians(12))
        rotate('Head', (0, 1, 0), math.radians(-8))
        hips = bone('Hips').head.copy()
        reach('Left', hips + Vector((0.055, 0.30, 0.10)), (0.9, 0.6, 0))
        reach('Right', hips + Vector((-0.055, 0.30, 0.10)), (-0.9, 0.6, 0))
        for s, k in (('Left', 1), ('Right', -1)):
            _, _, n = hand(s, (-k * 0.35, 0.35, -0.85), (-k, 0.1, -0.2))
            curl(s, n, (26, 34, 22), 10)
        for i in range(8):
            a = 2 * math.pi * i / 8
            x, y = math.sin(a), -math.cos(a)
            if y < 0.3:
                lay(i, (x * 0.4, -1, -0.20), (x * 0.35, -0.7, -0.7), (x * 0.7, 0.1, -1))
            else:
                lay(i, (x * 0.4, 0.35, -1), (x * 0.5, 0.9, -0.5), (x * 0.5, 1, -0.1))
        settle(-0.01)
        post = bone('Hips').head + Vector((0, 0.215, 0))
        if 'rig' not in args:
            rod('Post', (post.x, post.y, low), (post.x, post.y, low + 2.2), 0.06, material('wood', (0.12, 0.075, 0.04), 0.8))
    if 'rig' in args:
        return
    a, b = (bone(s + 'Hand').head + (bone(s + 'ForeArm').head - bone(s + 'Hand').head).normalized() * 0.035 for s in ('Left', 'Right'))
    along = sum(((bone(s + 'Hand').head - bone(s + 'ForeArm').head).normalized() for s in ('Left', 'Right')), Vector())
    rope('RopeHands', (a + b) / 2, along, (a - b).length / 2 + 0.042, 4, flat=a - b, squash=0.62)
    a, b = (bone(s + 'Foot').head.lerp(bone(s + 'Leg').head, 0.20) for s in ('Left', 'Right'))
    along = sum(((bone(s + 'Foot').head - bone(s + 'Leg').head).normalized() for s in ('Left', 'Right')), Vector())
    if kind != 'post':
        rope('RopeFeet', (a + b) / 2, along, (a - b).length / 2 + 0.058, 5, flat=a - b, squash=0.60)


low = ground()
if scene in ('garden', 'bud'):
    for s, k in (('Left', 1), ('Right', -1)):               # на коленях, таз чуть позади коленей, носки назад
        aim(s + 'UpLeg', s + 'Leg', (k * 0.16, -0.36, -1))
        aim(s + 'Leg', s + 'Foot', (-k * 0.05, 1, 0.02))
        aim(s + 'Foot', s + 'ToeBase', (k * 0.05, 1, -0.28))
        aim(s + 'ToeBase', s + 'Toe_End', (0, 1, 0.0))
    update()
    knee = bone('LeftLeg').head.z
    b = bone('Hips')
    b.matrix = Matrix.Translation((0, 0.10, low + 0.052 - knee)) @ b.matrix
    update()
    for i in range(8):                                      # подол: спереди по бёдрам до земли, сзади — по голеням
        a = 2 * math.pi * i / 8
        x, y = math.sin(a), -math.cos(a)
        if y < -0.5:
            lay(i, (x * 0.35, -0.55, -1), (x * 0.4, 0.05, -1), (x * 1.0, 0.5, -0.25))
        elif y < 0.5:
            lay(i, (x * 0.45, -0.05, -1), (x * 0.3, 0.12, -1), (x * 0.7, 0.6, -0.3))
        else:
            lay(i, (x * 0.2, 0.42, -1), (x * 0.35, 0.75, -0.95), (x * 0.5, 1.0, -0.22))
    rotate('Spine', (1, 0, 0), math.radians(12))
    rotate('Spine1', (1, 0, 0), math.radians(8))
    rotate('Neck', (1, 0, 0), math.radians(7))
    rotate('Head', (1, 0, 0), math.radians(8))
    rotate('Head', (0, 0, 1), math.radians(9 if scene == 'garden' else 24))
    soil = low + 0.43
    edge = min(bone('LeftLeg').head.y, bone('RightLeg').head.y) - 0.13     # ближний борт грядки
    flower = Vector((0.045, edge - 0.155, soil + 0.255))                   # головка, которую она смотрит
    root = Vector((0.03, edge - 0.125, soil - 0.02))
    cut = root.lerp(flower, 0.34)                                          # режет на ладонь выше земли: корень остаётся
    at, goal = Vector((-0.135, edge - 0.045, soil + 0.115)), cut + Vector((-0.112, 0.014, 0.010))
    for k in range(4):                                      # кулак встаёт так, чтобы ручка шла сквозь него к стеблю
        reach('Right', at, (-1, 0.35, -0.35))
        _, _, n = hand('Right', (0.12, -0.95, -0.25), (0.05, -0.20, -1))
        if k == 0:
            curl('Right', n, (58, 74, 46), 26)
        g = fist('Right', 'Index', 'Middle', 'Ring', 'Pinky')
        at += goal - g
    axis = (fist('Right', 'Index') - fist('Right', 'Pinky')).normalized()
    f, p = Vector((-0.62, -0.78, 0.10)).normalized(), Vector((-0.78, 0.62, -0.10)).normalized()
    held = flower - Vector((0, 0, 0.040))
    if scene == 'bud':
        f, p = Vector((-0.30, -0.95, 0.02)).normalized(), Vector((-0.92, 0.30, -0.20)).normalized()
        held = BUD + Vector((0, edge, soil - 0.030))
    reach('Left', held - f * 0.088 - p * 0.030, (1, 0.35, -0.6))
    _, _, n = hand('Left', f, p)                            # за стебель под головкой, большой палец сверху: не ладонью вверх
    curl('Left', n, (34, 44, 26), 20)
    if 'rig' not in args:
        harvest(g, axis, cut, flower, root, soil, edge)
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath='assets/props/village/prop_herbbed.glb')
        for o in [o for o in set(bpy.data.objects) - before if o.type == 'MESH']:
            o.data.transform(o.matrix_world)
            o.parent = None
            # для съёмки грядка уже, чем в игре: иначе закрыла бы её до пояса
            o.matrix_world = Matrix.Translation((0, edge - 0.72 * 0.42, low)) @ Matrix.Diagonal((0.62, 0.42, BED, 1))
            o.name = 'Bed'
elif scene.startswith('tied'):
    tied(scene[5:])
elif scene == 'stand':
    for s, k in (('Left', 1), ('Right', -1)):
        aim(s + 'UpLeg', s + 'Leg', (k * 0.06, -0.02, -1))
        aim(s + 'Leg', s + 'Foot', (k * 0.03, 0.05, -1))
        aim(s + 'Arm', s + 'ForeArm', (k * 0.26, 0.04, -1))
        aim(s + 'ForeArm', s + 'Hand', (k * 0.10, -0.22, -1))
        _, _, n = hand(s, (k * 0.02, -0.18, -1), (-k, -0.15, 0))
        curl(s, n, (18, 26, 18), 8)
    rotate('Neck', (1, 0, 0), math.radians(8))
    rotate('Head', (1, 0, 0), math.radians(10))
    settle()
    bed = next((a[5:] for a in args if a.startswith('from=')), None)
    if bed and 'rig' not in args:
        with bpy.data.libraries.load(bed) as (have, take):
            take.objects = [n for n in have.objects if n.split('.')[0] in ('Bed', 'Bud', 'KnifeBlade', 'KnifeGrip', 'Leaf', 'Stem')]
        knife = []
        for o in take.objects:
            bpy.context.collection.objects.link(o)
            knife += [o] if o.name.startswith('Knife') else []
        update()
        pts = [o.matrix_world @ v.co for o in knife for v in o.data.vertices]
        c = sum(pts, Vector()) / len(pts)
        grip = knife[0] if knife[0].name.startswith('KnifeGrip') else knife[1]
        way = (grip.matrix_world.to_3x3() @ Vector((0, 0, 1))).normalized()
        turn = way.rotation_difference(Vector((0.97, -0.24, 0))).to_matrix().to_4x4()
        for o in knife:                                     # лежит на ближнем к ней борту, справа
            o.matrix_world = Matrix.Translation((-0.27, c.y + 0.02, low + 0.475)) @ turn @ Matrix.Translation(-c) @ o.matrix_world
else:
    for s, k in (('Left', 1), ('Right', -1)):
        aim(s + 'UpLeg', s + 'Leg', (k * 0.10, -0.02 if k > 0 else -0.10, -1))
        aim(s + 'Leg', s + 'Foot', (k * 0.05, 0.06, -1))
    update()
    b = bone('Hips')
    b.matrix = Matrix.Translation((0, 0, low - ground())) @ b.matrix
    update()
    hip = bone('Hips').head
    reach('Right', (-0.190, hip.y + 0.010, hip.z + 0.165), (-1, 0.45, 0.1))  # рука на поясе: слева висит мешочек
    _, _, n = hand('Right', (0.45, -0.80, -0.30), (0.85, 0.45, 0.0))
    curl('Right', n, (16, 26, 18), 8)
    reach('Left', (0.21, -0.27, 1.02), (0.8, 0.5, -1))                      # другая — открытой ладонью вверх: «слушай»
    _, _, n = hand('Left', (0.25, -0.95, 0.02), (-0.25, -0.05, 1))
    curl('Left', n, (10, 16, 10), 0)
    rotate('Head', (0, 1, 0), math.radians(5))
update()
print('низ', round(ground() - low, 3))
bpy.ops.wm.save_as_mainfile(filepath=out)
for look in [a[5:] for a in args if a.startswith('look=')]:
    s = bpy.context.scene
    s.render.engine = 'BLENDER_EEVEE'
    s.view_settings.view_transform = 'Standard'
    s.render.resolution_x = s.render.resolution_y = 700
    s.world = bpy.data.worlds.new('w')
    s.world.use_nodes = True
    s.world.node_tree.nodes['Background'].inputs[0].default_value = (0.42, 0.43, 0.46, 1)
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN'))
    sun.data.energy, sun.rotation_euler = 2.5, (math.radians(50), 0, math.radians(35))
    s.collection.objects.link(sun)
    s.camera = bpy.data.objects.new('c', bpy.data.cameras.new('c'))
    s.camera.data.type, s.camera.data.ortho_scale = 'ORTHO', 1.5 if scene != 'tale' else 1.9
    s.collection.objects.link(s.camera)
    for name, g, up in (('front', 0, 0), ('side', 90, 0), ('tq', 40, 0.25)):
        r = math.radians(g)
        d = Vector((math.sin(r), -math.cos(r), up)).normalized()
        s.camera.location = Vector((0, 0, low + (0.6 if scene != 'tale' else 0.86))) + d * 4
        s.camera.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
        s.render.filepath = f'{look}/{scene}_{name}.png'
        bpy.ops.render.render(write_still=True)
