"""Костяная рука духа Кузнеца: модель TRELLIS.2 -> скелет -> .glb для игры (§6.3, SpiritHand).

  "$MS_BLENDER" -b --python tools/characters/spirit_hand/rig_hand.py -- <модель.glb> assets/characters/spirit_hand/spirit_hand.glb

Картинка: gen3 --ref <кадр ролика H3 h3_bones_s1, 2,25 с>, FLUX 3 Klein, сид 12 (описание — prop_spirit_hand/r02_meta.json), модель — to3d.py
spirit_hand_2 --texture 2048. Суставы сняты глазами с вида спереди (JOINTS, px вида 1200x2000, масштаб 1.08 на высоту).
Кости руки жёсткие: точка целиком принадлежит ближайшей кости пальца; предплечье с корнями гнётся плавно (три звена).
Ось X каждой кости — ось сгиба: поворот вокруг неё сжимает пальцы к одной стороне. Высота модели 1, низ — в нуле.
"""
import sys

import bpy
from mathutils import Vector

src, out = sys.argv[sys.argv.index('--') + 1:][:2]
PX = 1.08 / 2000
JOINTS = {
    'Little': [(318, 608), (243, 478), (180, 375), (60, 232)],
    'Ring': [(390, 550), (362, 402), (325, 255), (270, 57)],
    'Middle': [(484, 568), (489, 400), (503, 250), (505, 27)],
    'Index': [(584, 592), (605, 445), (640, 300), (684, 108)],
    'Thumb': [(600, 880), (755, 725), (935, 613)],
}
# Пястные кости и запястье — одна кость «Hand»: точки, по которым ищется ближайшая.
PALM = [((490, 920), (318, 640)), ((490, 920), (390, 590)), ((490, 920), (484, 600)), ((490, 920), (584, 625))]
WRIST = (490, 920)
ARM = [0.0, 0.17, 0.34]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
mesh = next(o for o in bpy.data.objects if o.type == 'MESH')
bpy.context.view_layer.objects.active = mesh
mesh.select_set(True)
bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
low = min(v.co.z for v in mesh.data.vertices)
for v in mesh.data.vertices:
    v.co.z -= low
mesh.name = 'SpiritHand'


def at(p, y=None):
    x, z = (p[0] - 500) * PX, (950 - p[1]) * PX - low
    if y is None:
        near = [v.co.y for v in mesh.data.vertices if (v.co.x - x) ** 2 + (v.co.z - z) ** 2 < 0.02 ** 2]
        y = sum(near) / len(near) if near else 0.0
    return Vector((x, y, z))


data = bpy.data.armatures.new('Rig')
rig = bpy.data.objects.new('Rig', data)
bpy.context.scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode='EDIT')
FRONT = Vector((0, -1, 0))
segments = []   # (кость, начало, конец)


def bone(name, a, b, parent):
    e = data.edit_bones.new(name)
    e.head, e.tail = a, b
    e.align_roll(FRONT)
    if parent:
        e.parent = data.edit_bones[parent]
    return e


wrist = at(WRIST)
centre = [Vector((wrist.x * h / wrist.z, wrist.y, h)) for h in ARM] + [wrist]
for i in range(3):
    bone(f'Arm{i + 1}', centre[i], centre[i + 1], f'Arm{i}' if i else None)
bone('Hand', wrist, at((484, 600)), 'Arm3')
for a, b in PALM:
    segments.append(('Hand', at(a), at(b)))
for finger, points in JOINTS.items():
    joints = [at(p) for p in points]
    parent = 'Hand'
    for k in range(len(joints) - 1):
        bone(f'{finger}{k + 1}', joints[k], joints[k + 1], parent)
        parent = f'{finger}{k + 1}'
        segments.append((parent, joints[k], joints[k + 1]))
bpy.ops.object.mode_set(mode='OBJECT')
groups = {b.name: mesh.vertex_groups.new(name=b.name) for b in data.bones}


def far(p, a, b):
    d = b - a
    return (p - a - d * max(0.0, min(1.0, (p - a).dot(d) / d.length_squared))).length


for v in mesh.data.vertices:
    p = v.co
    if p.z < wrist.z:
        # Предплечье: между серединами звеньев вес перетекает.
        mids = [(centre[i].z + centre[i + 1].z) / 2 for i in range(3)]
        if p.z <= mids[0]:
            w = [1, 0, 0]
        elif p.z >= mids[2]:
            w = [0, 0, 1]
        else:
            i = 0 if p.z < mids[1] else 1
            t = (p.z - mids[i]) / (mids[i + 1] - mids[i])
            t = t * t * (3 - 2 * t)
            w = [0, 0, 0]
            w[i], w[i + 1] = 1 - t, t
        for i in range(3):
            if w[i] > 0.0:
                groups[f'Arm{i + 1}'].add([v.index], w[i], 'REPLACE')
        continue
    best = min(segments, key=lambda s: far(p, s[1], s[2]))
    groups[best[0]].add([v.index], 1.0, 'REPLACE')
mesh.parent = rig
mesh.modifiers.new('Rig', 'ARMATURE').object = rig
for image in bpy.data.images:
    if image.size[0] > 1024:
        image.scale(1024, 1024)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_animations=False, export_image_format='WEBP', export_image_quality=88)
print('HAND', out, 'костей', len(data.bones), 'точек', len(mesh.data.vertices), 'запястье на', round(wrist.z, 3))
