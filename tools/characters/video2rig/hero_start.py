"""Герой для первых кадров video2rig: модель игры в деревенской одежде и сапогах, поза — по точкам, хват — по пальцам.
Сцены — hero_ladder/build_start.py и hero_block/build_start.py. Оси Blender: герой смотрит на −Y, его левая сторона — +X, пол — z = 0, метры."""
import json
import math
import pathlib
import re

import bpy
from mathutils import Matrix, Quaternion, Vector

HERO = pathlib.Path(__file__).resolve().parents[3] / 'assets/characters/hero'
SCALE = 0.98 * 1.83 / 1.73      # HeroModel.HERO_SCALE
HEM = 0.90                      # подол рубахи в покое, м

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


def game_pose(path):
    """Поза из игры (action_snapshot.tscn … grip:<имя> → <имя>.json) — на героя."""
    pose = json.load(open(path))
    names = dict(re.findall(r'bone_map/(\w+) = &"(\w+)"', (HERO.parent / 'mannequin/ue_bone_map.tres').read_text(encoding='utf-8')))
    axes = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))       # модель игры смотрит на +Z, верх +Y
    turns = {names[n]: axes @ Quaternion((q[3], *q[:3])).to_matrix() @ axes.transposed() for n, q in pose.items() if names.get(n)}
    for b in arm.pose.bones:                                # от таза к пальцам: порядок костей — от родителя
        if b.name not in turns:
            continue
        update()
        head = axes @ Vector(pose['at']) * SCALE if b.name == 'pelvis' else b.head.copy()
        b.matrix = Matrix.Translation(head) @ (turns[b.name] @ b.bone.matrix_local.to_3x3()).to_4x4()
    update()
