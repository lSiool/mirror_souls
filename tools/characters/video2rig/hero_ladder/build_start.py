r"""Герой на лестнице для video2rig: модель игры в деревенской одежде, лестница — с игровым просветом.
  "$MS_BLENDER" -b --factory-startup --python build_start.py -- <climb|down|slide|mount|top|drop> <out.blend> [rig]
climb — у низа лестницы, down — та же поза на STEPS перекладин выше, slide — там же, ладони и стопы на стойках.
mount — стоит перед лестницей, top — у верха лестницы, прислонённой к краю этажа, drop — съехал почти до низа.
rig — лестница одним предметом Scenery, длиннее кадра: для export_rig и обучения читателя (render_poses.py её двигает).
Потом: blender/render_start.py -- --out <проект>/start --margin 1.0 --facing=+Y --lead 0
(«front» тогда — вид со спины: спереди героя закрыла бы лестница)."""
import math
import pathlib
import sys

import bpy
from mathutils import Matrix, Vector

scene, out = sys.argv[sys.argv.index('--') + 1:][:2]
HERO = pathlib.Path(__file__).resolve().parents[4] / 'assets/characters/hero'
SCALE = 0.98 * 1.83 / 1.73      # HeroModel.HERO_SCALE
GAP, FIRST, RUNG_R = 0.40, 0.20, 0.028      # просвет один на все лестницы
RAIL_X, RAIL_R, TOP = 0.29, 0.042, 3.7
LADDER_Y = -0.40                # плоскость лестницы перед тазом
EDGE = LADDER_Y - 0.06          # top: край этажа, к которому прислонена лестница
HEM = 0.90                      # подол рубахи в покое, м
FLOOR = 1.2                     # top: пол этажа; верхняя перекладина на 0,2 ниже, стойки — на 0,35 выше неё
STEPS = 3                       # на сколько перекладин герой поднимается за ролик

bpy.ops.wm.read_factory_settings(use_empty=True)
rigs, meshes = [], []
for f in ('hero.glb', 'wear/armor_village_clothes.glb', 'wear/armor_village_trousers.glb', 'wear/armor_militia_boots.glb'):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=str(HERO / f))
    new = set(bpy.data.objects) - before
    rigs.append(next(o for o in new if o.type == 'ARMATURE'))
    meshes += [o for o in new if o.type == 'MESH' and not o.name.startswith('Icosphere')]
    for o in new:
        if o.name.startswith('Icosphere'):
            bpy.data.objects.remove(o)
arm = rigs[0]
arm.name = 'Hero_Rig'
arm.data.transform(Matrix.Scale(SCALE, 4) @ arm.matrix_world)
for o in meshes:                # вся одежда — на одном скелете
    m = Matrix.Scale(SCALE, 4) @ o.matrix_world
    if o.data.shape_keys:
        o.shape_key_clear()
    o.data.transform(m)
    o.parent, o.matrix_world = arm, Matrix()
    for mod in o.modifiers:
        if mod.type == 'ARMATURE':
            mod.object = arm
arm.matrix_world = Matrix()
for r in rigs[1:]:
    bpy.data.objects.remove(r)
for pb in arm.pose.bones:
    pb.custom_shape = None
body = next(o for o in meshes if o.name == 'hero_body')
hidden = {i for i, m in enumerate(body.data.materials) if m.name in ('skin_thighs', 'skin_shins', 'skin_feet')}
import bmesh
bm = bmesh.new()
bm.from_mesh(body.data)
bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in hidden], context='FACES')
bm.to_mesh(body.data)
bm.free()
for m in body.data.materials:       # кожу красит шейдер игры; здесь — один ровный цвет, чтобы кисти читались
    n = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    for link in list(n.inputs['Base Color'].links):
        m.node_tree.links.remove(link)
    n.inputs['Base Color'].default_value = (0.42, 0.24, 0.16, 1)
shirt = next(o for o in meshes if o.name == 'hero_wear_shirt')
bm = bmesh.new()                    # подол закрывает ноги: для съёмки рубаха — чуть ниже пояса
bm.from_mesh(shirt.data)
bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < HEM], context='VERTS')
bm.to_mesh(shirt.data)
bm.free()
bone = lambda n: arm.pose.bones[n]
update = bpy.context.view_layer.update


def rotate(name, axis, angle):
    b = bone(name)
    update()
    p = b.head.copy()
    b.matrix = Matrix.Translation(p) @ Matrix.Rotation(angle, 4, Vector(axis)) @ Matrix.Translation(-p) @ b.matrix
    update()


def aim(name, child, direction):
    update()
    axis, angle = (bone(child).head - bone(name).head).rotation_difference(Vector(direction)).to_axis_angle()
    rotate(name, axis, angle)


def reach(top, mid, end, goal, bend):
    """Две кости — так, чтобы конец пришёл в точку; bend — куда смотрит локоть или колено."""
    update()
    a, b, c = (bone(n).head.copy() for n in (top, mid, end))
    up, low = (b - a).length, (c - b).length
    way = Vector(goal) - a
    if way.length > up + low:
        print('НЕ ДОТЯНУЛСЯ', end, round(way.length - up - low, 3))
    d = min(way.length, (up + low) * 0.998)
    way.normalize()
    side = Vector(bend) - way * Vector(bend).dot(way)
    side.normalize()
    k = (up * up + d * d - low * low) / (2 * d)
    joint = a + way * k + side * math.sqrt(max(up * up - k * k, 0))
    aim(top, mid, joint - a)
    aim(mid, end, a + way * d - joint)


def hand(s, fingers, palm):
    update()
    f = (bone('middle_01_' + s).head - bone('hand_' + s).head).normalized()
    u = bone('index_01_' + s).head - bone('pinky_01_' + s).head
    u = (u - f * u.dot(f)).normalized()
    turn = lambda F, U: F.cross(U) if s == 'l' else U.cross(F)
    n = turn(f, u)
    F, N = Vector(fingers).normalized(), Vector(palm)
    N = (N - F * N.dot(F)).normalized()
    U = N.cross(F) if s == 'l' else F.cross(N)
    q = Matrix((F, U, N)).transposed() @ Matrix((f, u, n)).transposed().inverted()
    b = bone('hand_' + s)
    b.matrix = Matrix.Translation(b.head) @ q.to_4x4() @ Matrix.Translation(-b.head) @ b.matrix
    update()
    return N


def curl(s, n, angles, thumb):
    tip = {1: '02', 2: '03', 3: '04_leaf'}
    for finger in ('index', 'middle', 'ring', 'pinky'):
        normal = n
        for i, a in enumerate(angles, 1):
            b = f'{finger}_0{i}_{s}'
            update()
            d = (bone(f'{finger}_{tip[i]}_{s}').head - bone(b).head).normalized()
            axis = d.cross(normal).normalized()
            rotate(b, axis, math.radians(a))
            normal = Matrix.Rotation(math.radians(a), 3, axis) @ normal
    for i in (1, 2):
        b = f'thumb_0{i}_{s}'
        update()
        d = (bone(f'thumb_{tip[i]}_{s}').head - bone(b).head).normalized()
        rotate(b, d.cross((bone(f'index_02_{s}').head - bone(b).head).normalized()).normalized(), math.radians(thumb))


rung = lambda i: FIRST + GAP * i
up = {'climb': 0, 'mount': 0, 'top': 0, 'drop': 1}.get(scene, STEPS)
slide = scene in ('slide', 'drop')
if scene == 'top':
    TOP = FLOOR + 0.15
# таз: левая нога почти выпрямлена на своей перекладине
hips = rung(up) + 0.90 * SCALE if scene != 'mount' else bone('pelvis').head.z
b = bone('pelvis')
b.matrix = Matrix.Translation((0, 0, hips - b.head.z)) @ b.matrix
rotate('spine_01', (1, 0, 0), math.radians(5))
rotate('neck_01', (1, 0, 0), math.radians(-14 if scene != 'mount' else -5))         # смотрит вверх, вдоль лестницы
for s, k, step in (('l', 1, 0), ('r', -1, 1)) if scene != 'mount' else ():
    if slide:
        x, z = RAIL_X, rung(up) + 0.10
        aim_foot = (-k * 0.35, -1, -0.15)
    else:
        x, z = 0.13, rung(up + step) + RUNG_R
        aim_foot = (k * 0.12, -1, -0.12)
    # на перекладине лежит подушечка стопы: щиколотка позади и выше
    f = Vector(aim_foot).normalized()
    ankle = Vector((k * x, LADDER_Y, z + 0.012)) - f * 0.15
    ankle.z += 0.075
    reach('thigh_' + s, 'calf_' + s, 'foot_' + s, ankle, (k * (0.9 if slide else 0.35), -1, 0.2))
    aim('foot_' + s, 'ball_' + s, Vector((k * x, LADDER_Y, z + 0.012)) - bone('foot_' + s).head)
for s, k, step in (('l', 1, 4), ('r', -1, 3)):
    if scene == 'mount':
        aim('upperarm_' + s, 'lowerarm_' + s, (k * 0.22, 0.02, -1))
        aim('lowerarm_' + s, 'hand_' + s, (k * 0.10, -0.22, -1))
        curl(s, hand(s, (k * 0.05, -0.15, -1), (-k, 0.1, 0)), (18, 22, 15), 5)
        continue
    if scene == 'top':              # обе ладони — на концах стоек
        wrist, elbow = (k * (RAIL_X + 0.03), LADDER_Y + 0.10, TOP - 0.09), (k, 0.5, -0.6)
        fingers, palm = (-k * 0.3, -1, 0.15), (-k, -0.35, -0.2)
    elif slide:
        wrist, elbow = (k * (RAIL_X + 0.015), LADDER_Y + 0.115, hips + 0.62), (k, 0.3, -0.8)
        fingers, palm = (-k * 0.25, -1, 0.25), (-k, -0.35, 0)
    else:
        z = rung(up + step)
        wrist, elbow = (k * 0.19, LADDER_Y + 0.085, z - 0.03), (k * 0.8, 0.4, -1)
        fingers, palm = (0, -0.55, 0.85), (0, -0.85, -0.55)
    reach('upperarm_' + s, 'lowerarm_' + s, 'hand_' + s, wrist, elbow)
    curl(s, hand(s, fingers, palm), (45, 62, 40) if slide or scene == 'top' else (62, 70, 42), 22)

RIG = 'rig' in sys.argv


def ladder():
    def mat(name, color):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        s = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
        s.inputs['Base Color'].default_value = (*color, 1)
        s.inputs['Roughness'].default_value = 0.85
        return m

    def rod(name, a, b, r, m):
        a, b = Vector(a), Vector(b)
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=r, depth=(b - a).length)
        o = bpy.context.object
        o.name = name
        o.matrix_world = Matrix.Translation((a + b) / 2) @ Vector((0, 0, 1)).rotation_difference(b - a).to_matrix().to_4x4()
        o.data.materials.append(m)
        bpy.ops.object.shade_smooth()

    pole, step_m, rope = mat('pole', (0.12, 0.075, 0.045)), mat('rung', (0.30, 0.20, 0.12)), mat('rope', (0.03, 0.025, 0.02))
    for k in (-1, 1):
        rod('Rail', (k * RAIL_X, LADDER_Y, -1.5 if RIG else 0), (k * RAIL_X, LADDER_Y, TOP + 1.5 * RIG), RAIL_R, pole)
    i = -4 if RIG else 0
    while rung(i) < TOP - 0.05 + 1.5 * RIG:
        rod('Rung', (-RAIL_X - 0.075, LADDER_Y, rung(i)), (RAIL_X + 0.075, LADDER_Y, rung(i)), RUNG_R, step_m)
        for k in (-1, 1):
            rod('Rope', (k * RAIL_X, LADDER_Y, rung(i) - 0.045), (k * RAIL_X, LADDER_Y, rung(i) + 0.045), RAIL_R + 0.012, rope)
        i += 1

    if scene == 'top':
        plank = mat('plank', (0.16, 0.12, 0.09))
        for name, at, size in (('Floor', (0, EDGE - 0.95, FLOOR - 0.06), (1.7, 1.9, 0.12)), ('Post', (0.75, EDGE - 1.8, FLOOR / 2 - 0.06), (0.12, 0.12, FLOOR - 0.12)),
                               ('Post', (-0.75, EDGE - 1.8, FLOOR / 2 - 0.06), (0.12, 0.12, FLOOR - 0.12))):
            bpy.ops.mesh.primitive_cube_add(size=1, location=at)
            bpy.context.object.name, bpy.context.object.scale = name, size
            bpy.context.object.data.materials.append(plank)


ladder()
if RIG:
    parts = [o for o in bpy.data.objects if o.type == 'MESH' and o.name.startswith(('Rail', 'Rung', 'Rope'))]
    bpy.ops.object.select_all(action='DESELECT')
    for o in parts:
        o.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    parts[0].name = 'Scenery_Ladder'
update()
tall = max((o.matrix_world @ v.co).z for o in bpy.data.objects if o.type == 'MESH' for v in o.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.vertices)
print('MARGIN', round(3.7 / tall, 4))      # масштаб кадра у всех роликов один
bpy.ops.wm.save_as_mainfile(filepath=out)
