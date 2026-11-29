"""Creep (CGTrader, andriichykrii, Royalty Free no AI) → .glb для Godot со всеми анимациями.

  "/d/Blender/blender.exe" -b --factory-startup --disable-autoexec <rig.blend> --python tools/characters/rig/creep_prepare.py -- \
      <tex_dir> <out.glb> [размер_текстур=2048]

У рига автора кисти и стопы — корневые кости (цели IK), колени и локти — по полюсам KneeIK/ElbowIK. Гуманоидная
карта костей Godot ждёт иерархию человека (кисть — дочь предплечья, стопа — дочь голени), иначе клипы манекена
не двигают кисти вместе с рукой. Поэтому:
  1. каждое действие проигрывается с IK, поза всех костей (в пространстве скелета) записывается покадрово;
  2. кисть → дочь Arm2, стопа → дочь Leg3, кости-полюса (без весов) удаляются, ограничения IK снимаются;
  3. записанная поза переводится в локальные ключи новой иерархии — движение то же, IK больше не нужен.
Сетка — Body_lod0 (8 тыс. вершин); материал из текстур автора (цвет, шероховатость, нормали OpenGL), уменьшенных
до размер_текстур. Масштаб не меняется (рост 5.5) — его задаёт импорт Godot (nodes/root_scale).
Файл не сохраняется: rig.blend автора не меняется.
"""
import bpy, sys, os
from mathutils import Matrix

argv = sys.argv[sys.argv.index("--") + 1:]
tex_dir, out = argv[0], argv[1]
TEX = int(argv[2]) if len(argv) > 2 else 2048

sc = bpy.context.scene
arm = bpy.data.objects["Creep"]
body = bpy.data.objects["Body_lod0"]
for o in list(bpy.data.objects):
    if o not in (arm, body):
        bpy.data.objects.remove(o)

# 1. Запись поз с IK
actions = [a for a in bpy.data.actions if a.name.endswith("_Action")]
rec = {}
arm.animation_data_create()
for a in actions:
    arm.animation_data.action = a
    if a.slots:
        arm.animation_data.action_slot = a.slots[0]
    f0, f1 = int(a.frame_range[0]), int(a.frame_range[1])
    frames = {}
    for f in range(f0, f1 + 1):
        sc.frame_set(f)
        frames[f] = {pb.name: pb.matrix.copy() for pb in arm.pose.bones}
    rec[a.name] = frames
    print("REC", a.name, f1 - f0 + 1)
arm.animation_data.action = None
for pb in arm.pose.bones:
    for c in list(pb.constraints):
        pb.constraints.remove(c)
    pb.matrix_basis.identity()
    pb.rotation_mode = "QUATERNION"

# 2. Иерархия человека
bpy.context.view_layer.objects.active = arm
for o in bpy.context.view_layer.objects:
    o.select_set(o == arm)
bpy.ops.object.mode_set(mode="EDIT")
eb = arm.data.edit_bones
for side in ("L", "R"):
    eb[f"Hand.{side}"].parent = eb[f"Arm2.{side}"]; eb[f"Hand.{side}"].use_connect = False
    eb[f"Foot.{side}"].parent = eb[f"Leg3.{side}"]; eb[f"Foot.{side}"].use_connect = False
    for pole in (f"KneeIK.{side}", f"ElbowIK.{side}"):
        eb.remove(eb[pole])
bpy.ops.object.mode_set(mode="OBJECT")
for vg in list(body.vertex_groups):
    if vg.name not in arm.data.bones:
        body.vertex_groups.remove(vg)
print("SIDE CHECK Hand.L x =", round(arm.data.bones["Hand.L"].head_local.x, 3), "(+ — левая рука персонажа при взгляде в −Y)")

# 3. Локальные ключи
bones = [b for b in arm.data.bones]
order = []
def walk(b):
    order.append(b)
    for c in b.children:
        walk(c)
for b in bones:
    if b.parent is None:
        walk(b)
rest = {b.name: b.matrix_local.copy() for b in bones}
for a in actions:
    frames = rec[a.name]
    name = a.name.removesuffix("_Action")
    bpy.data.actions.remove(a)
    new = bpy.data.actions.new(name)
    new.use_fake_user = True
    slot = new.slots.new(id_type="OBJECT", name="Creep")
    arm.animation_data.action = new
    arm.animation_data.action_slot = slot
    fs = sorted(frames)
    keys = {b.name: ([], [], []) for b in bones}
    prev = {}
    for f in fs:
        pose = frames[f]
        for b in order:
            M = pose[b.name]
            if b.parent:
                local_rest = rest[b.parent.name].inverted() @ rest[b.name]
                basis = local_rest.inverted() @ pose[b.parent.name].inverted() @ M
            else:
                basis = rest[b.name].inverted() @ M
            loc, rot, scl = basis.decompose()
            if b.name in prev and prev[b.name].dot(rot) < 0:
                rot.negate()
            prev[b.name] = rot
            k = keys[b.name]
            k[0].append(loc); k[1].append(rot); k[2].append(scl)
    for b in bones:
        dp = f'pose.bones["{b.name}"]'
        for prop, idx_n, vals in (("location", 3, keys[b.name][0]), ("rotation_quaternion", 4, keys[b.name][1]), ("scale", 3, keys[b.name][2])):
            for i in range(idx_n):
                fc = new.fcurve_ensure_for_datablock(arm, f"{dp}.{prop}", index=i, group_name=b.name)
                fc.keyframe_points.add(len(fs))
                co = []
                for f, v in zip(fs, vals):
                    co += [f, v[i]]
                fc.keyframe_points.foreach_set("co", co)
                for kp in fc.keyframe_points:
                    kp.interpolation = "LINEAR"
                fc.update()
    print("BAKED", name, len(fs))
arm.animation_data.action = bpy.data.actions["Idle1"]
arm.animation_data.action_slot = bpy.data.actions["Idle1"].slots[0]

# Сверка: поза после переноса совпадает с записанной (кадр 30 Punch)
arm.animation_data.action = bpy.data.actions["Punch"]; arm.animation_data.action_slot = bpy.data.actions["Punch"].slots[0]
sc.frame_set(30)
err = max((arm.pose.bones[b.name].matrix.translation - rec["Punch_Action"][30][b.name].translation).length for b in bones)
print("CHECK max bone drift (Punch f30):", round(err, 5))

# 4. Материал
mat = bpy.data.materials.new("Creep"); mat.use_nodes = True
nt = mat.node_tree; bsdf = nt.nodes["Principled BSDF"]
def tex(fn, noncolor=False):
    im = bpy.data.images.load(os.path.join(tex_dir, fn))
    if im.size[0] > TEX:
        im.scale(TEX, TEX)
    if noncolor:
        im.colorspace_settings.name = "Non-Color"
    n = nt.nodes.new("ShaderNodeTexImage"); n.image = im
    return n
nt.links.new(tex("Creep_BaseColor.png").outputs["Color"], bsdf.inputs["Base Color"])
nt.links.new(tex("Creep_Roughness.png", True).outputs["Color"], bsdf.inputs["Roughness"])
bsdf.inputs["Metallic"].default_value = 0.0
nm = nt.nodes.new("ShaderNodeNormalMap")
nt.links.new(tex("Creep_Normal_OpenGL.png", True).outputs["Color"], nm.inputs["Color"])
nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
body.data.materials.clear(); body.data.materials.append(mat)

# 5. Экспорт
os.makedirs(os.path.dirname(out), exist_ok=True)
for o in bpy.context.view_layer.objects:
    o.hide_set(False); o.select_set(o in (arm, body))
bpy.context.view_layer.objects.active = arm
sc.render.fps = 25
bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", use_selection=True, export_animations=True,
                          export_animation_mode="ACTIONS", export_force_sampling=True, export_skins=True,
                          export_yup=True, export_apply=False, export_image_format="JPEG", export_image_quality=90)
print("EXPORTED", out, os.path.getsize(out))
