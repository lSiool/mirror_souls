"""Движение video2rig -> клип .glb на скелете игры (без сетки): кости и, если есть, предмет в руках.

  "$MS_BLENDER" -b <персонаж>.blend --python <video2rig>/blender/import_motion.py -- --motion <клип>.npz --save tmp.blend
  "$MS_BLENDER" -b tmp.blend --python tools/characters/video2rig/export_clip.py -- <out.glb> <ИмяКлипа> [Hammer x,y,z dx,dy,dz]

Предмет: имя объекта, точка конца рукояти и направление вдоль неё в стартовой позе (build_stance.py). В .glb он — узел
<Имя>Grip: начало — на конце рукояти, +Y в Godot — вдоль неё к навершию, как у узла молота Кузнеца.
"""
import sys
import bpy
from mathutils import Matrix, Vector

a = sys.argv[sys.argv.index('--') + 1:]
out, name, prop = a[0], a[1], a[2:]
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
act = arm.animation_data.action
act.name = name
f0, f1 = (int(round(x)) for x in act.frame_range)
sc.frame_start, sc.frame_end = f0, f1
keep = {arm}
if prop:
    ob = bpy.data.objects[prop[0]]
    at, way = (Vector(float(x) for x in s.split(',')) for s in prop[1:3])
    mount = Matrix.Translation(at) @ Vector((0, 0, 1)).rotation_difference(way.normalized()).to_matrix().to_4x4()
    grip = bpy.data.objects.new(prop[0] + 'Grip', None)
    sc.collection.objects.link(grip)
    grip.rotation_mode = 'QUATERNION'
    last = None
    for f in range(f0, f1 + 1):
        sc.frame_set(f)
        loc, q, _ = (ob.matrix_world @ mount).decompose()
        if last and last.dot(q) < 0:
            q.negate()
        last = q.copy()
        grip.location, grip.rotation_quaternion = loc, q
        grip.keyframe_insert('location', frame=f)
        grip.keyframe_insert('rotation_quaternion', frame=f)
    grip.animation_data.action.name = name + '_prop'
    keep.add(grip)
for o in list(bpy.data.objects):
    if o not in keep:
        bpy.data.objects.remove(o)
for o in keep:
    o.select_set(True)
# Один клип на файл: движение костей и предмета вместе (режим SCENE).
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_animations=True,
                          export_animation_mode='SCENE', export_force_sampling=True, export_optimize_animation_size=False,
                          export_skins=True, export_yup=True)
print('CLIP', out, f0, f1, sc.render.fps)
