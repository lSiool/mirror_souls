"""Лист поз для проверки рига глазами (Blender, без окна).

  "/d/Blender/blender.exe" -b --python tools/characters/rig/pose_sheet.py -- <blend> <out_prefix>

Позы: покой, голова вниз/поворот, руки вверх/вперёд, шаг ногой. Каждая — спереди-сбоку (¾) и крупно голова.
Объекты: Werewolf_Young (сетка), Werewolf_Rig (скелет, кости mixamorig_*).
"""
import bpy, sys, math
from mathutils import Vector, Euler

argv = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.open_mainfile(filepath=argv[0])
out = argv[1]
sc = bpy.context.scene
rig = bpy.data.objects["Werewolf_Rig"]
POSES = {
    "rest": {},
    "head": {"mixamorig_Head": (35, 0, 25), "mixamorig_Neck": (10, 0, 0)},
    "arms": {"mixamorig_LeftArm": (0, 0, 70), "mixamorig_RightArm": (0, 0, -70),
             "mixamorig_LeftForeArm": (0, 0, 40), "mixamorig_RightForeArm": (0, 0, -40)},
    "fwd": {"mixamorig_LeftArm": (-70, 0, 0), "mixamorig_RightArm": (-70, 0, 0)},
    "step": {"mixamorig_LeftUpLeg": (-50, 0, 0), "mixamorig_LeftLeg": (60, 0, 0), "mixamorig_RightUpLeg": (25, 0, 0)},
}
sc.render.engine = "BLENDER_WORKBENCH"
sh = sc.display.shading; sh.light = "STUDIO"; sh.color_type = "TEXTURE"; sh.show_cavity = True
sc.render.resolution_x = sc.render.resolution_y = 600
cam = bpy.data.objects.new("pose_cam", bpy.data.cameras.new("pose_cam")); sc.collection.objects.link(cam)
cam.data.type = "ORTHO"; sc.camera = cam
for o in sc.objects:
    if o.type == "LIGHT":
        o.hide_render = True
for name, rot in POSES.items():
    for pb in rig.pose.bones:
        pb.rotation_mode = "XYZ"; pb.rotation_euler = (0, 0, 0); pb.location = (0, 0, 0)
    for b, (x, y, z) in rot.items():
        rig.pose.bones[b].rotation_euler = Euler((math.radians(x), math.radians(y), math.radians(z)))
    bpy.context.view_layer.update()
    for shot, (c, d, size) in {"body": (Vector((0, 0, 1.0)), Vector((0.8, -1, 0.15)), 2.4),
                               "head": (Vector((0, -0.1, 1.68)), Vector((0.6, -1, 0.05)), 0.6)}.items():
        cam.data.ortho_scale = size; cam.location = c + d.normalized() * 5
        cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = f"{out}_{name}_{shot}.png"
        bpy.ops.render.render(write_still=True)
print("POSES", list(POSES))
