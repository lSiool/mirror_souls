"""Гибрид → игра: материал из нашей модели, экспорт .glb (сетка + скелет, без анимаций)."""
import bpy, sys, os
argv = sys.argv[sys.argv.index("--") + 1:]
hybrid, ours, out = argv
bpy.ops.wm.open_mainfile(filepath=hybrid)
ob = bpy.data.objects["Werewolf_Young"]; rig = bpy.data.objects["Werewolf_Rig"]
if ours != "-":
    # материал из нашей модели (у гибрида); «-» — оставить материал из FBX Mixamo
    with bpy.data.libraries.load(ours) as (src, dst):
        dst.objects = ["Werewolf_Young"]
    ref = dst.objects[0]
    # слот 0 — материал нашей модели; остальные слоты (зубы и т. п., teeth_material.py) остаются как есть
    if len(ob.data.materials):
        ob.data.materials[0] = ref.data.materials[0]
    else:
        ob.data.materials.append(ref.data.materials[0])
print("UV", [uv.name for uv in ob.data.uv_layers], "MAT", [m.name for m in ob.data.materials])
mod = next((m for m in ob.modifiers if m.type == "ARMATURE"), None)
print("ARMMOD", mod and mod.object and mod.object.name, mod and mod.use_vertex_groups)
for pb in rig.pose.bones:
    pb.rotation_quaternion = (1, 0, 0, 0); pb.location = (0, 0, 0); pb.scale = (1, 1, 1)
bpy.ops.wm.save_mainfile()
# скрытый объект не выделяется — без этого скрытый в файле скелет молча выпадает из .glb (оборотень, 2026-11-29)
for o in (ob, rig):
    o.hide_viewport = False; o.hide_set(False)
# сетка, скелет и всё, что к нему привязано (глаза Smith_Eyes и т. п.)
for o in bpy.context.view_layer.objects: o.select_set(o in (ob, rig) or (o.parent == rig and o.type == "MESH" and o.visible_get()))
bpy.context.view_layer.objects.active = rig
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_animations=False, export_skins=True, export_yup=True, export_apply=False)
print("EXPORTED", out, os.path.getsize(out), "objects:", [o.name for o in bpy.context.selected_objects])
assert rig.select_get(), "скелет не попал в выгрузку"
