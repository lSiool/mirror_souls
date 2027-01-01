r"""Травница для video2rig: модель игры в позе первого кадра.
  "$MS_BLENDER" -b --factory-startup --python build_start.py -- <herbalist.glb> <garden|tale> <out.blend> [rig] [look=<папка>]
garden — на коленях за грядкой, в фартуке, деревянная лопатка в правой руке; tale — стоит без фартука, рука на поясе, другая начинает рассказ.
rig — без грядки и лопатки (export_rig и обучению читателя нужен только персонаж). look — быстрые снимки позы спереди, сбоку и в три четверти.
Потом: blender/render_start.py -- --out <проект>/start --margin 1.3
"""
import math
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
if scene == 'tale':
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


low = ground()
if scene == 'garden':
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
    rotate('Neck', (1, 0, 0), math.radians(2))
    rotate('Head', (1, 0, 0), math.radians(2))
    soil = low + 0.43
    edge = min(bone('LeftLeg').head.y, bone('RightLeg').head.y) - 0.13     # ближний борт грядки
    wood = material('wood', (0.34, 0.21, 0.11), 0.8)
    at = Vector((-0.10, edge - 0.20, soil + 0.02))                         # остриё лопатки в земле
    reach('Right', (-0.19, edge - 0.02, soil + 0.20), (-1, 0.35, -0.5))
    _, _, n = hand('Right', (0.35, -0.8, -0.35), (0.75, 0.15, -0.6))
    curl('Right', n, (52, 62, 40), 22)
    update()
    g = (bone('RightHandIndex2').head + bone('RightHandRing2').head) / 2 + n * 0.024
    way = (at - g).normalized()
    reach('Left', (0.17, edge - 0.06, soil + 0.13), (1, 0.35, -0.5))
    _, _, n = hand('Left', (-0.45, -0.75, -0.45), (-0.35, 0.1, -1))
    curl('Left', n, (22, 28, 18), 8)
    if 'rig' not in args:
        rod('TrowelGrip', g - way * 0.06, g + way * 0.07, 0.014, wood, 0.012)
        r = rod('TrowelBlade', g + way * 0.06, at + way * 0.03, 0.034, wood, 0.012)
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath='assets/props/village/prop_herbbed.glb')
        for o in [o for o in set(bpy.data.objects) - before if o.type == 'MESH']:
            o.data.transform(o.matrix_world)
            o.parent = None
            # для съёмки грядка уже, чем в игре: иначе закрыла бы её до пояса
            o.matrix_world = Matrix.Translation((0, edge - 0.72 * 0.42, low)) @ Matrix.Diagonal((0.62, 0.42, BED, 1))
            o.name = 'Bed'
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
    s.camera.data.type, s.camera.data.ortho_scale = 'ORTHO', 1.5 if scene == 'garden' else 1.9
    s.collection.objects.link(s.camera)
    for name, g, up in (('front', 0, 0), ('side', 90, 0), ('tq', 40, 0.25)):
        r = math.radians(g)
        d = Vector((math.sin(r), -math.cos(r), up)).normalized()
        s.camera.location = Vector((0, 0, low + (0.6 if scene == 'garden' else 0.86))) + d * 4
        s.camera.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
        s.render.filepath = f'{look}/{scene}_{name}.png'
        bpy.ops.render.render(write_still=True)
