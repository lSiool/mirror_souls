# Сводка по чужой модели персонажа или вещи (glb, fbx или blend): сетки, вершины, грани, ключи формы, материалы, скелет и кости,
# габариты и поза покоя рук. Нужна, чтобы решить, годится ли модель под скелет героя (UAL, 65 костей).
#   "D:\Blender\blender.exe" -b --factory-startup --python tools/characters/hero/inspect_model.py -- <файл> [<снимок.png>]
import sys
import bpy
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
path = args[0]
if path.lower().endswith(".blend"):
	bpy.ops.wm.open_mainfile(filepath=path)
	for ob in list(bpy.context.scene.objects):
		if ob.type in ("CAMERA", "LIGHT"):
			bpy.data.objects.remove(ob)
elif path.lower().endswith(".fbx"):
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.fbx(filepath=path)
else:
	bpy.ops.wm.read_factory_settings(use_empty=True)
	bpy.ops.import_scene.gltf(filepath=path)

low = Vector((1e9, 1e9, 1e9))
high = -low
for ob in bpy.context.scene.objects:
	line = f"{ob.type:9} {ob.name}"
	if ob.type == "MESH":
		me = ob.data
		keys = [k.name for k in me.shape_keys.key_blocks] if me.shape_keys else []
		groups = len(ob.vertex_groups)
		tris = sum(len(p.vertices) - 2 for p in me.polygons)
		quads = sum(1 for p in me.polygons if len(p.vertices) == 4)
		line += f"  verts {len(me.vertices)}  faces {len(me.polygons)} (quads {quads}, tris-equiv {tris})"
		line += f"  groups {groups}  keys {keys}  mats {[m.name for m in me.materials if m]}"
		line += f"  uv {[u.name for u in me.uv_layers]}"
		arm = ob.find_armature()
		line += f"  armature {arm.name if arm else None}"
		for corner in ob.bound_box:
			world = ob.matrix_world @ Vector(corner)
			low = Vector(map(min, low, world))
			high = Vector(map(max, high, world))
	print(line)
	if ob.type == "ARMATURE":
		bones = ob.data.bones
		print(f"  bones {len(bones)}:")
		print("  " + ", ".join(b.name for b in bones))
		for name in bones.keys():
			if any(s in name.lower() for s in ("upperarm", "arm_l", "leftarm", "l_upperarm", "shoulder")):
				b = bones[name]
				d = (ob.matrix_world.to_3x3() @ (b.tail_local - b.head_local)).normalized()
				print(f"  {name}: dir {tuple(round(x, 2) for x in d)}")
print("bounds", tuple(round(x, 3) for x in low), tuple(round(x, 3) for x in high), "height", round(high.z - low.z, 3))

if len(args) > 1:
	scene = bpy.context.scene
	cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
	scene.collection.objects.link(cam)
	centre = (low + high) / 2
	size = max(high - low)
	cam.location = centre + Vector((0.0, -size * 2.2, 0.0))
	cam.rotation_euler = (1.5708, 0.0, 0.0)
	cam.data.lens = 50
	scene.camera = cam
	sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
	sun.rotation_euler = (0.8, 0.2, 0.4)
	scene.collection.objects.link(sun)
	scene.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items.keys() else "BLENDER_EEVEE"
	scene.render.resolution_x = 800
	scene.render.resolution_y = 1000
	# Спереди и сбоку: снимок <имя>.png и <имя>_side.png.
	for view, offset, turn in (("", Vector((0.0, -size * 2.2, 0.0)), 0.0), ("_side", Vector((size * 2.2, 0.0, 0.0)), 1.5708)):
		cam.location = centre + offset
		cam.rotation_euler = (1.5708, 0.0, turn)
		scene.render.filepath = args[1].replace(".png", view + ".png")
		bpy.ops.render.render(write_still=True)
