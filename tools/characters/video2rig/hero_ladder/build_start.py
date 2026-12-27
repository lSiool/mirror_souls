r"""Герой на лестнице для video2rig: модель игры в деревенской одежде, лестница — с игровым просветом.
  "$MS_BLENDER" -b --factory-startup --python build_start.py -- <climb|down|slide|mount|top|drop> <out.blend> [rig]
climb — у низа лестницы, down — та же поза на STEPS перекладин выше, slide — там же, ладони и стопы на стойках.
mount — стоит перед лестницей, top — у верха лестницы, прислонённой к краю этажа, drop — съехал почти до низа.
rig — лестница одним предметом Scenery, длиннее кадра: для export_rig и обучения читателя (render_poses.py её двигает).
Потом: blender/render_start.py -- --out <проект>/start --margin 1.0 --facing=+Y --lead 0
(«front» тогда — вид со спины: спереди героя закрыла бы лестница)."""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from hero_start import SCALE, aim, bone, curl, hand, reach, rotate, update  # noqa: E402

scene, out = sys.argv[sys.argv.index('--') + 1:][:2]
GAP, FIRST, RUNG_R = 0.40, 0.20, 0.028      # просвет один на все лестницы
RAIL_X, RAIL_R, TOP = 0.29, 0.042, 3.7
LADDER_Y = -0.40                # плоскость лестницы перед тазом
EDGE = LADDER_Y - 0.06          # top: край этажа, к которому прислонена лестница
FLOOR = 1.2                     # top: пол этажа; верхняя перекладина на 0,2 ниже, стойки — на 0,35 выше неё
STEPS = 3                       # на сколько перекладин герой поднимается за ролик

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
