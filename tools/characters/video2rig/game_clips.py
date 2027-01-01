r"""Занятие жителя (стекольщик, кузнец) -> клип для игры: кости и предметы в руках (узлы <Имя>Grip), отдельно — сами предметы.

  "$MS_BLENDER" -b <сцена с движением.blend> --python game_clips.py -- <проект>/rig/rig.json <клип.glb> <Имя> [предметы.glb] [x,y] [Hammer=HelmetHammer] [only=BigLeaf]

Сцена: для склянки — после hold_flask.py, у кузнеца — после hold_tools.py, для остальных — после import_motion.py (24 к/с). x,y — сдвиг всей фигуры по полу
(таз сидящего — над табуретом игры). Меч точила (FREE) и всё в клипе «берёт инструмент» идёт своей дорожкой (в игре NpcModel пересчитает её к кисти), поворот колеса — узел TurnGrip. Имя=Новое — узел хвата под другим именем: у места свой молот. Предметы.glb — сетки с началом в точке хвата, как у узлов Grip; only — в файл только этот предмет (остальные уже выгружены).
"""
import json
import sys

import bpy
from mathutils import Matrix, Vector

a = sys.argv[sys.argv.index('--') + 1:]
rig, out, name = a[:3]
props = next((x for x in a[3:] if x.endswith('.glb')), None)
shift = Vector([float(x) for x in next((x for x in a[3:] if ',' in x), '0,0').split(',')] + [0])
NEW = dict(x.split('=') for x in a[3:] if '=' in x)
ONLY = NEW.pop('only', None)
SETS = {'Flask': ('LeftHand', ('Flask', 'FlaskNeck', 'FlaskLip')),
        'Rod': ('LeftHand', ('Rod', 'FigureBody', 'FigureHead', 'FigureTail', 'FigureHot')),
        'Tweezers': ('RightHand', ('Tweezers0', 'Tweezers1')),
        'Hammer': ('RightHand', ('Hammer',)), 'Tongs': ('LeftHand', ('Tongs',)), 'Helmet': ('LeftHand', ('Helmet',)), 'Sword': ('RightHand', ('Sword',)),
        'Sickle': ('RightHand', ('Sickle',)), 'Herb': ('LeftHand', ('Herb',)), 'BigLeaf': ('LeftHand', ('BigLeaf',))}
OWN = ('Sickle', 'Herb', 'BigLeaf')            # вещи у грядки (garden_items.py): дорожка — сам предмет со своим началом и размером, одна сетка на все клипы
FREE = ('Sword',)                               # проворачивается в кулаке: дорожка — по самому предмету, а не по кисти
HAVE = {'Hammer': ('smith/prop_smith_hammer.glb', 0.55), 'Helmet': ('smith/prop_smith_helmet.glb', 0.37), 'Sword': ('smith/prop_smith_sword.glb', 0.95)}    # сетка уже есть в игре: печатается, где она относительно узла Grip
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
body = max((o for o in bpy.data.objects if o.type == 'MESH' and o.find_armature()), key=lambda o: len(o.data.vertices))
bone = lambda n: next(b for b in arm.pose.bones if b.name.endswith('_' + n))
act = arm.animation_data.action
f0, f1 = (int(round(x)) for x in act.frame_range)
take = 'rest' in sc                             # «берёт инструмент» (take_hold.py): до касания предмет лежит — дорожка у каждого своя, а рабочий хват — в последнем кадре
if take:
    sc.frame_set(f1)
arm.animation_data.action = None
for n, m in json.load(open(rig))['start_pose'].items():
    arm.pose.bones[n].matrix_basis = Matrix(m)
bpy.context.view_layer.update()
dg = bpy.context.evaluated_depsgraph_get()
floor = min((body.matrix_world @ v.co).z for v in body.evaluated_get(dg).data.vertices)
move = Matrix.Translation(shift - Vector((0, 0, floor)))
print('пол', round(floor, 3), 'таз', [round(x, 3) for x in move @ (arm.matrix_world @ bone('Hips').head)])
grips = []
for key, (hand, parts) in SETS.items():
    if any(p not in bpy.data.objects for p in parts):   # Rod есть и у точила
        continue
    h0 = arm.matrix_world @ bone(hand).matrix
    # точка хвата в стартовой позе; предметы сцены стоят по ней (у склянки — привязаны к кисти в той же позе)
    obs = [bpy.data.objects[p] for p in parts]
    mats = [o.evaluated_get(dg).matrix_world.copy() for o in obs]
    pts = [m @ v.co for o, m in zip(obs[:1], mats) for v in o.data.vertices]
    t0 = Matrix.Translation(sum(pts, Vector()) / len(pts))
    if key in OWN:
        t0, mats = Matrix(), [Matrix()]
    grips.append((key, hand, h0.inverted() @ t0, t0, obs, mats))
    print('начало', key, [round(x, 4) for x in move @ t0.translation])
arm.animation_data.action = act
arm.animation_data.action_slot = act.slots[0]
act.name = name

if props:
    made = []
    for key, _, _, t0, obs, mats in grips:
        if key in HAVE or ONLY and key != ONLY:
            continue
        parts = []
        for o, m in zip(obs, mats):
            c = bpy.data.objects.new(o.name + '_x', o.data.copy())
            sc.collection.objects.link(c)
            c.data.transform(t0.inverted() @ m)
            parts.append(c)
        bpy.ops.object.select_all(action='DESELECT')
        for c in parts:
            c.select_set(True)
        bpy.context.view_layer.objects.active = parts[0]
        bpy.ops.object.join()
        parts[0].name = key + 'Mesh'
        made.append(parts[0])
    if 'Lamp' in bpy.data.objects:              # горелка: стоит на столе, начало — на столешнице
        lamp, flame = bpy.data.objects['Lamp'], bpy.data.objects['Flame']
        pts = [lamp.matrix_world @ v.co for v in lamp.data.vertices]
        at = Vector((sum(p.x for p in pts) / len(pts), sum(p.y for p in pts) / len(pts), min(p.z for p in pts)))
        print('горелка стоит в', [round(x, 3) for x in move @ at])
        for o in (lamp, flame):
            c = bpy.data.objects.new(o.name + '_x', o.data.copy())
            sc.collection.objects.link(c)
            c.data.transform(Matrix.Translation(-at) @ o.matrix_world)
            c.name = 'Burner' + o.name
            made.append(c)
    bpy.ops.object.select_all(action='DESELECT')
    for o in made:
        for p in o.data.polygons:
            p.use_smooth = True
        o.data.set_sharp_from_angle(angle=0.7)
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=props, export_format='GLB', use_selection=True, export_animations=False, export_yup=True)

empties = []
for key, *_ in grips:
    e = bpy.data.objects.new(NEW.get(key, key) + 'Grip', None)
    sc.collection.objects.link(e)
    e.rotation_mode = 'QUATERNION'
    empties.append(e)
# точило (grind_hold.py): поворот колеса — в x узла TurnGrip, его берёт Grindstone.turn
wheel = next((o for o in bpy.data.objects if 'turn' in o), None)
if wheel:
    spin = bpy.data.objects.new('TurnGrip', None)
    sc.collection.objects.link(spin)
hips = bone('Hips')
rows = []
for f in range(f0, f1 + 1):
    sc.frame_set(f)
    rows.append((hips.matrix.copy(), [obs[0].matrix_world @ mats[0].inverted() @ t0 if take or key in FREE or key in OWN else arm.matrix_world @ bone(h).matrix @ off
                                      for key, h, off, t0, obs, mats in grips]))
    if wheel:
        spin.location = (wheel['turn'], 0, 0)
        spin.keyframe_insert('location', frame=f)
if wheel:
    empties.append(spin)
last = [None] * len(grips)
for f, (h, gs) in zip(range(f0, f1 + 1), rows):
    sc.frame_set(f)
    hips.matrix = move @ h                      # скелет — в начале координат, без поворота
    hips.keyframe_insert('location', frame=f)
    for i, (e, g) in enumerate(zip(empties, gs)):
        loc, q, size = (move @ g).decompose()
        if grips and i < len(grips) and grips[i][0] in OWN:
            e.scale = size
            e.keyframe_insert('scale', frame=f)
        if last[i] and last[i].dot(q) < 0:
            q.negate()
        last[i] = q.copy()
        e.location, e.rotation_quaternion = loc, q
        e.keyframe_insert('location', frame=f)
        e.keyframe_insert('rotation_quaternion', frame=f)
for e in empties:
    e.animation_data.action.name = name + '_' + e.name
keep = {arm, *empties}
for o in list(bpy.data.objects):
    if o not in keep:
        bpy.data.objects.remove(o)
for o in keep:
    o.select_set(True)
sc.frame_start, sc.frame_end = f0, f1
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_animations=True,
                          export_animation_mode='SCENE', export_force_sampling=True, export_optimize_animation_size=False,
                          export_optimize_animation_keep_anim_object=bool(any(key in OWN for key, *_ in grips)),       # лист растёт на месте: его дорожка неподвижна, но нужна
                          export_skins=True, export_yup=True)
print('CLIP', out, f0, f1, sc.render.fps)
