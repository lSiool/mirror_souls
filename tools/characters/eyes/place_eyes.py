"""Вставить пару глаз из набора art/blender/kit_eyes.blend в сцену рига персонажа.

  "/d/Blender/blender.exe" -b --python tools/characters/eyes/place_eyes.py -- <rig.blend> <вид> x_l x_r z y диаметр [имя_объекта] [утопить]

вид — объект Eye_<вид> в наборе: wolf, human_blue/brown/green, cat, reptile, dragon, goat, evil, demon, undead, mystic (Eye Kit, eyekit_render.py), human, slit (свои). x_l, x_r — центры глазниц по X, z — высота,
y — передняя точка глазницы (замер лучом спереди), диаметр — м. Глаз ставится так, что его передняя точка
выступает из глазницы на долю `утопить` диаметра (по умолчанию 0.3), смотрит вперёд (−Y).
Объект <имя_объекта> (по умолчанию <Персонаж>_Eyes → для волка Werewolf_Eyes) — одна сетка из двух глаз,
вес 100 % на mixamorig_Head, родитель — Werewolf_Rig. Игра ищет «*_Eyes» и сама включает свечение.
Где глазницы: оранжевые/светлые пиксели текстуры в голове + лучи спереди (см. tools/characters/rig/README.md).
"""
import bpy, os, sys
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
path, kind = argv[0], argv[1]
xl, xr, z, y, dia = map(float, argv[2:7])
name = argv[7] if len(argv) > 7 else "Werewolf_Eyes"
sink = float(argv[8]) if len(argv) > 8 else 0.3
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
kit = os.path.join(ROOT, "art", "blender", "kit_eyes.blend")

bpy.ops.wm.open_mainfile(filepath=path)
rig = bpy.data.objects["Werewolf_Rig"]
old = bpy.data.objects.get(name)
if old:
    bpy.data.objects.remove(old)
with bpy.data.libraries.load(kit) as (src, dst):
    dst.objects = [f"Eye_{kind}"]
src_ob = dst.objects[0]
if src_ob is None:
    sys.exit(f"нет глаза Eye_{kind} в {kit}")
me = src_ob.data.copy(); me.name = name
cy = y + dia * (0.5 - sink)  # центр: передняя точка глаза на sink·диаметр впереди глазницы
verts, faces, uvs = [], [], []
base = list(me.vertices)
uv_src = me.uv_layers[0].data
import bmesh
bm = bmesh.new()
uvl = bm.loops.layers.uv.new("UVMap")
for x in (xl, xr):
    m = Matrix.Translation((x, cy, z)) @ Matrix.Scale(dia, 4)
    vm = [bm.verts.new(m @ v.co) for v in me.vertices]
    for p in me.polygons:
        f = bm.faces.new([vm[i] for i in p.vertices]); f.smooth = True
        for l, li in zip(f.loops, p.loop_indices):
            l[uvl].uv = uv_src[li].uv
eye_me = bpy.data.meshes.new(name); bm.to_mesh(eye_me); bm.free()
eye_me.materials.append(me.materials[0])
eyes = bpy.data.objects.new(name, eye_me); bpy.context.scene.collection.objects.link(eyes)
g = eyes.vertex_groups.new(name="mixamorig_Head"); g.add(list(range(len(eye_me.vertices))), 1.0, "REPLACE")
eyes.parent = rig; eyes.matrix_parent_inverse = rig.matrix_world.inverted()
mod = eyes.modifiers.new("Armature", "ARMATURE"); mod.object = rig; mod.use_vertex_groups = True
bpy.data.meshes.remove(me)
src_me = src_ob.data
bpy.data.objects.remove(src_ob)          # объект-источник из набора не оставлять в файле
if src_me.users == 0:
    bpy.data.meshes.remove(src_me)
for stale in [o for o in bpy.data.objects if o.name.startswith("Eye_") and not o.users_scene]:
    bpy.data.objects.remove(stale)        # хвосты прошлых запусков
bpy.ops.wm.save_mainfile()
print("EYES", kind, name, [round(v, 4) for v in (xl, xr, z, cy, dia)])
