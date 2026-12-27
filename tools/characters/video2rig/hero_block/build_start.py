r"""Герой в блоке одноручным мечом для video2rig: модель игры в деревенской одежде, меч — как в игре (sword.tres, model_transform).
  "$MS_BLENDER" -b --factory-startup --python build_start.py -- <guard|idle> <out.blend> [картинка.png]
guard — принятый блок, idle — стойка с мечом из игры (idle.json): первый и последний кадр роликов перехода.
  … -- guard ../../../../assets/characters/hero/clips/hero_sword_guard.glb — клип игры Sword_Guard (WeaponClips.TYPE_BLOCKS)
Клинок вверх, наискосок к телу: остриё — вбок, к левому плечу, на 30° и на себя на 20° (выбор автора, 2026-12-27).
Картинка — вид игры, спереди и на три четверти, для выбора позы."""
import math
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from hero_start import HERO, SCALE, aim, bone, curl, game_pose, hand, reach, rotate, update  # noqa: E402

pose, out = sys.argv[sys.argv.index('--') + 1:][:2]
# кисть правой руки; наклон клинка: вбок (+ к левому плечу) и на себя, градусы; где на клинке левая ладонь (None — свободна)
POSES = {'guard': ((-0.17, -0.48, 1.12), 30, 20, None)}
grip, aside, back, palm_at = POSES.get(pose, POSES['guard'])
blade = (math.tan(math.radians(aside)), math.tan(math.radians(back)), 1.0)
grip, blade = Vector(grip), Vector(blade).normalized()

if pose == 'idle':              # стойка из игры: idle.json рядом
    game_pose(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'idle.json'))
else:
    # Стойка: правая нога впереди, колени согнуты, корпус вполоборота — плечом с мечом к врагу.
    b = bone('pelvis')
    update()
    b.matrix = Matrix.Translation((0, 0.02, -0.10)) @ b.matrix
    rotate('pelvis', (0, 0, 1), math.radians(18))
    rotate('spine_01', (1, 0, 0), math.radians(7))
    rotate('spine_02', (0, 0, 1), math.radians(8))
    rotate('neck_01', (0, 0, 1), math.radians(-22))
    for s, x, y, toe in (('r', -0.12, -0.30, (-0.10, -1, 0)), ('l', 0.17, 0.32, (0.65, -1, 0))):
        reach('thigh_' + s, 'calf_' + s, 'foot_' + s, (x, y, 0.112), (toe[0], -1, 0.1))
        aim('foot_' + s, 'ball_' + s, Vector(toe).normalized() - Vector((0, 0, 0.55)))

# Меч: от кулака — ось клинка +Y, как в Player.sword_pivot.
rows = ((-0.6033, 0.0, -0.5257, -0.0085), (-0.5257, 0.0, 0.6033, 0.3866), (0.0, 0.8002, 0.0, 0.0004), (0, 0, 0, 1))
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=str(HERO.parents[1] / 'props/sword/prop_sword.glb'))
new = set(bpy.data.objects) - before
sword = next(o for o in new if o.type == 'MESH')
to_gltf = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, -1, 0, 0), (0, 0, 0, 1)))
sword.data.transform(Matrix(rows) @ to_gltf @ sword.matrix_world)
sword.parent = None
sword.name = 'Sword'
for o in new - {sword}:
    bpy.data.objects.remove(o)
# Меч в осях кисти (к пальцам; от мизинца к указательному; их произведение) — как в игре: action_snapshot.tscn … grip:<имя>.
HOLD_AT, HOLD_EDGE, HOLD_BLADE = Vector((0.0798, -0.0104, -0.0215)) * 1.0267, Vector((-0.9947, 0.1012, 0.0177)), Vector((0.0986, 0.9888, -0.1121))
FINGER = 0.010          # полпальца, м


def palm_axes():
    update()
    wrist = bone('hand_r').head
    f = (bone('middle_01_r').head - wrist).normalized()
    u = bone('index_01_r').head - bone('pinky_01_r').head
    u = (u - f * u.dot(f)).normalized()
    return Matrix((f, u, f.cross(u))).transposed()


def hold(roll):
    """Кисть — на рукоять меча, повёрнутого вокруг клинка на roll; возвращает излом запястья."""
    ahead = Vector((0, -1, 0))
    edge = Matrix.Rotation(roll, 3, blade) @ -(ahead - blade * ahead.dot(blade)).normalized()
    sword_axes = Matrix((edge, blade, edge.cross(blade))).transposed()
    local = Matrix((HOLD_EDGE, HOLD_BLADE, HOLD_EDGE.cross(HOLD_BLADE))).transposed()
    want = sword_axes @ local.inverted()
    reach('upperarm_r', 'lowerarm_r', 'hand_r', grip - want @ HOLD_AT, (-0.8, 0.35, -0.9))
    turn = want @ palm_axes().inverted()
    b = bone('hand_r')
    b.matrix = Matrix.Translation(b.head) @ turn.to_4x4() @ Matrix.Translation(-b.head) @ b.matrix
    update()
    sword.matrix_world = Matrix.Translation(grip) @ sword_axes.to_4x4() @ Matrix.Scale(SCALE, 4)
    fore = (bone('hand_r').head - bone('lowerarm_r').head).normalized()
    return math.degrees(fore.angle(want.col[0]))


def to_hilt(a, b):
    """Насколько отрезок a–b близок к оси рукояти."""
    return min(((q := a.lerp(b, k / 6)) - grip - blade * (q - grip).dot(blade)).length for k in range(7))


if pose == 'idle':
    local = Matrix((HOLD_EDGE, HOLD_BLADE, HOLD_EDGE.cross(HOLD_BLADE))).transposed()
    axes = palm_axes()
    grip = bone('hand_r').head + axes @ HOLD_AT
    blade = axes @ HOLD_BLADE
    sword.matrix_world = Matrix.Translation(grip) @ (axes @ local).to_4x4() @ Matrix.Scale(SCALE, 4)
else:
    bends = {r: hold(math.radians(r)) for r in range(-60, 61, 5)}
    roll = min(bends, key=bends.get)
    hold(math.radians(roll))
    # толщина рукояти под кулаком
    hilt = sorted((v.co.xz.length * SCALE for v in sword.data.vertices if abs(v.co.y) < 0.035))
    R = hilt[len(hilt) * 3 // 4]
    print('ХВАТ поворот', roll, 'излом запястья', round(bends[roll]), 'рукоять', round(R, 4))
    into = -palm_axes().col[2]              # куда смотрит ладонь
    for finger in ('index', 'middle', 'ring', 'pinky'):
        normal = into
        chain = [f'{finger}_0{i}_r' for i in (1, 2, 3)] + [f'{finger}_04_leaf_r']
        for i, most in enumerate((85, 105, 75)):
            turned = 0
            while turned < most:
                update()
                here, there = bone(chain[i]).head.copy(), bone(chain[i + 1]).head.copy()
                if turned and to_hilt(here.lerp(there, 0.5), there) <= R + FINGER:
                    break
                d = (there - here).normalized()
                axis = d.cross(normal).normalized()
                rotate(chain[i], axis, math.radians(3))
                normal = Matrix.Rotation(math.radians(3), 3, axis) @ normal
                turned += 3
            if i == 2:
                print('ПАЛЕЦ', chain[i], turned, round(to_hilt(bone(chain[i]).head, bone(chain[i + 1]).head) - R, 3))
    # Большой палец — навстречу остальным, поверх рукояти и ближе к гарде.
    f = palm_axes().col[0]
    tip = grip + into * (R + 0.6 * FINGER) + blade * 0.050 + f * 0.022
    reach('thumb_01_r', 'thumb_02_r', 'thumb_04_leaf_r', tip, into + blade * 0.6)

    if palm_at:         # ладонь сзади на плоскости клинка, пальцы — поперёк него
        at = grip + blade * palm_at
        push = (Vector((0, -1, 0)) + Vector((-0.25, 0, 0))).normalized()
        push = (push - blade * push.dot(blade)).normalized()
        up = blade.cross(push)
        up = up if up.z > 0 else -up
        reach('upperarm_l', 'lowerarm_l', 'hand_l', at - push * 0.03 - up * 0.075, (0.9, 0.3, -0.8))
        curl('l', hand('l', up, push), (10, 14, 10), 4)
    else:               # свободная — у груди, готова подхватить
        reach('upperarm_l', 'lowerarm_l', 'hand_l', (0.20, -0.30, 1.18), (0.8, 0.4, -0.9))
        curl('l', hand('l', (-0.35, -0.65, 0.65), (-0.5, -0.6, -0.4)), (22, 28, 18), 8)
update()
if out.endswith('.glb'):        # клип игры: одна поза, только скелет
    for o in list(bpy.data.objects):
        if o.name != 'Hero_Rig':
            bpy.data.objects.remove(o)
    rig = bpy.data.objects['Hero_Rig']
    basis = {b.name: b.matrix_basis.copy() for b in rig.pose.bones}
    rig.animation_data_create()
    action = rig.animation_data.action = bpy.data.actions.new('Sword_Guard')
    for b in rig.pose.bones:
        b.rotation_mode = 'QUATERNION'
        b.matrix_basis = basis[b.name]
        for frame in (0, 6):
            b.keyframe_insert('rotation_quaternion', frame=frame)
            if b.name == 'pelvis':
                b.keyframe_insert('location', frame=frame)
    rig.animation_data.action = None
    track = rig.animation_data.nla_tracks.new()
    track.name = 'Sword_Guard'
    track.strips.new('Sword_Guard', 0, action)
    bpy.ops.object.select_all(action='DESELECT')
    rig.select_set(True)
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_animations=True, export_animation_mode='NLA_TRACKS',
                              export_force_sampling=True, export_optimize_animation_size=False, export_skins=True, export_yup=True)
    print('CLIP', out)
    sys.exit()
head = (next(p for p in bpy.data.objects['Hero_Rig'].pose.bones if p.name.lower() == 'head').head + Vector((0, 0, 0.09)))
near = min((grip + blade * t / 100 - head).length for t in range(10, 93))
print('ДО ГОЛОВЫ', pose, round(near, 3))
bpy.ops.wm.save_as_mainfile(filepath=out)

if len(sys.argv) > sys.argv.index('--') + 3:
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x, scene.render.resolution_y = 560, 800
    scene.world = bpy.data.worlds.new('W')
    scene.world.use_nodes = True
    scene.world.node_tree.nodes['Background'].inputs[0].default_value = (0.42, 0.42, 0.44, 1)
    sun = bpy.data.objects.new('Sun', bpy.data.lights.new('Sun', 'SUN'))
    sun.data.energy, sun.rotation_euler = 3.0, (0.8, -0.5, -0.4)
    scene.collection.objects.link(sun)
    cam = bpy.data.objects.new('Cam', bpy.data.cameras.new('Cam'))
    cam.data.type, cam.data.ortho_scale = 'ORTHO', 2.35
    scene.collection.objects.link(cam)
    scene.camera = cam
    for name, way in (('side', (-1, 0, 0.05)), ('front', (0, -1, 0.05)), ('turn', (-0.75, -0.8, 0.15)),
                      ('grip_side', (-1, 0, 0.05)), ('grip_front', (0, -1, 0.05)), ('grip_turn', (-0.75, -0.8, 0.15)), ('grip_in', (1, -0.4, 0.3))):
        way = Vector(way).normalized()
        near = name.startswith('grip')
        cam.data.ortho_scale = 0.42 if near else 2.35
        cam.data.clip_start = 0.01
        cam.location = (grip if near else Vector((0, -0.05, 1.05))) + way * (0.45 if near else 6)
        cam.rotation_euler = (-way).to_track_quat('-Z', 'Y').to_euler()
        scene.render.filepath = sys.argv[-1].replace('.png', f'_{name}.png')
        bpy.ops.render.render(write_still=True)
