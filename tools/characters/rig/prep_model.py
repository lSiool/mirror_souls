"""Подготовка модели персонажа из конвейера ComfyUI к авторигу.

  "/d/Blender/blender.exe" -b --python tools/characters/rig/prep_model.py -- <model.glb> <out.blend> <рост_м> [имя_объекта]

Импорт .glb → одна сетка с именем (по умолчанию Werewolf_Young — так её ищут остальные скрипты рига) →
рост по высоте, начало координат под ногами по центру, масштаб применён. Морда должна смотреть в −Y (так выходит из TRELLIS).
"""
import bpy, sys
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:]
src, out, height = argv[0], argv[1], float(argv[2])
name = argv[3] if len(argv) > 3 else "Werewolf_Young"
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for o in bpy.context.view_layer.objects:
    o.select_set(o in meshes)
bpy.context.view_layer.objects.active = meshes[0]
if len(meshes) > 1:
    bpy.ops.object.join()
ob = bpy.context.view_layer.objects.active
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
for o in list(bpy.context.scene.objects):
    if o is not ob:
        bpy.data.objects.remove(o)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
vs = [v.co for v in ob.data.vertices]
lo = Vector([min(v[i] for v in vs) for i in range(3)]); hi = Vector([max(v[i] for v in vs) for i in range(3)])
s = height / (hi.z - lo.z)
ob.data.transform(Matrix.Scale(s, 4) @ Matrix.Translation(-Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))))
ob.data.update()
ob.name = ob.data.name = name
# морда — там, куда сдвинута верхняя часть головы относительно центра: проверка, что это −Y
top = [v.co for v in ob.data.vertices if v.co.z > height * 0.9]
snout_y = min(v.y for v in top)
bpy.ops.wm.save_as_mainfile(filepath=out)
print("PREP", name, "faces", len(ob.data.polygons), "scale", round(s, 4),
      "extents", [round(x * s, 3) for x in (hi - lo)], "snout_y", round(snout_y, 3), "->", out)
