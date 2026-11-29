"""Глаза в модель: две светящиеся сферы в глазницах шлема, привязаны к кости головы.
Аргументы: blend x_left x_right z y_center радиус [имя] [r,g,b] [сила свечения] — м модели (замер глубины лучами спереди).
По умолчанию — Кузнец: Smith_Eyes, фиолетовый, сила 1. Оборотень: Werewolf_Eyes 1.0,0.45,0.08 3."""
import bpy, sys
argv = sys.argv[sys.argv.index("--") + 1:]
path = argv[0]; xl, xr, z, y, r = map(float, argv[1:6])
name = argv[6] if len(argv) > 6 else "Smith_Eyes"
col = tuple(map(float, argv[7].split(","))) + (1.0,) if len(argv) > 7 else (0.3, 0.15, 0.7, 1.0)
power = float(argv[8]) if len(argv) > 8 else 1.0
bpy.ops.wm.open_mainfile(filepath=path)
rig = bpy.data.objects["Werewolf_Rig"]
old = bpy.data.objects.get(name)
if old: bpy.data.objects.remove(old)
parts = []
for x in (xl, xr):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=6, radius=r, location=(x, y, z))
    parts.append(bpy.context.active_object)
for o in bpy.context.view_layer.objects: o.select_set(o in parts)
bpy.context.view_layer.objects.active = parts[0]
bpy.ops.object.join()
eyes = bpy.context.active_object; eyes.name = name; eyes.data.name = name
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
mat = bpy.data.materials.new(name + "_Mat"); mat.use_nodes = True
b = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
b.inputs["Base Color"].default_value = col
b.inputs["Emission Color"].default_value = col
b.inputs["Emission Strength"].default_value = power
eyes.data.materials.append(mat)
g = eyes.vertex_groups.new(name="mixamorig_Head"); g.add(list(range(len(eyes.data.vertices))), 1.0, "REPLACE")
eyes.parent = rig; eyes.matrix_parent_inverse = rig.matrix_world.inverted()
m = eyes.modifiers.new("Armature", "ARMATURE"); m.object = rig; m.use_vertex_groups = True
bpy.ops.wm.save_mainfile()
print("EYES", len(eyes.data.vertices), [round(c, 3) for c in (xl, xr, z, y, r)])
