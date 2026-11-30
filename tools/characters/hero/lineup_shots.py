"""MPFB-герои в ряд: головы по возрастам (старение лица) или тела по уровням мышц (этап B плана героя).

  "D:\\Blender\\blender.exe" -b <hero_mpfb.blend> --python tools/characters/hero/lineup_shots.py -- <png_prefix>
  "D:\\Blender\\blender.exe" -b <hero_muscle.blend> --python tools/characters/hero/lineup_shots.py -- <png_prefix> --body

Коллекции MUSCLE_<лет>_<уровень> — в порядке создания, иначе MPFB_<лет> по возрастанию. Кадр — по скелету:
голова по кости head, тело целиком (--body). Снимки: <prefix>_<front|tq|side>_<clay|color>.png, каждый — ряд.
Свет как в compare_shots.py: глина — Workbench, цвет — EEVEE (мир + солнце)."""
import bpy, sys, os, math
import numpy as np
from mathutils import Vector

args = sys.argv[sys.argv.index("--") + 1:]
BODY = "--body" in args
PREFIX = [a for a in args if a != "--body"][0]
sc = bpy.context.scene
cols = [c for c in bpy.data.collections if c.name.startswith("MUSCLE_")]
if not cols:
    cols = sorted((c for c in bpy.data.collections if c.name.startswith("MPFB_")), key=lambda c: int(c.name[5:]))

world = bpy.data.worlds.new("w"); sc.world = world; world.use_nodes = True
nt = world.node_tree
bg = next((n for n in nt.nodes if n.type == "BACKGROUND"), None)
if bg is None:  # в открытом файле новый мир бывает без узлов
    bg = nt.nodes.new("ShaderNodeBackground")
    out = next((n for n in nt.nodes if n.type == "OUTPUT_WORLD"), None) or nt.nodes.new("ShaderNodeOutputWorld")
    nt.links.new(bg.outputs[0], out.inputs[0])
bg.inputs["Color"].default_value = (0.55, 0.55, 0.57, 1)
bg.inputs["Strength"].default_value = 0.8
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); sc.collection.objects.link(sun)
sun.data.energy = 2.5; sun.data.angle = math.radians(20); sun.rotation_euler = (math.radians(55), 0, math.radians(30))
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam)
cam.data.type = "ORTHO"; sc.camera = cam
eevee = "BLENDER_EEVEE" if "BLENDER_EEVEE" in {e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items} else "BLENDER_EEVEE_NEXT"
# вид: (направление камеры, ширина и высота кадра в пикселях для тела; голова — квадрат 420)
VIEWS = {"front": (Vector((0, -1, 0)), 560), "tq": (Vector((0.7, -1, 0.05)), 660), "side": (Vector((1, 0, 0)), 380)}


def stitch(paths, out):
    rows = []
    for p in paths:
        im = bpy.data.images.load(p)
        rows.append(np.array(im.pixels[:], dtype=np.float32).reshape(im.size[1], im.size[0], 4)); bpy.data.images.remove(im)
        os.remove(p)
    gap = np.ones((rows[0].shape[0], 10, 4), dtype=np.float32)
    row = np.concatenate(sum([[a, gap] for a in rows], [])[:-1], axis=1)
    im = bpy.data.images.new("row", row.shape[1], row.shape[0], alpha=True)
    im.pixels = row.ravel(); im.filepath_raw = out; im.file_format = "PNG"; im.save()


frames = {}  # коллекция → (центр кадра, размер кадра по высоте)
for c in cols:
    rig = next(o for o in c.all_objects if o is not None and o.type == "ARMATURE")
    pb = rig.pose.bones["head"]
    mw = rig.matrix_world
    if BODY:
        top = (mw @ pb.tail).z + 0.02
        base = mw.translation
        frames[c.name] = (Vector((base.x, base.y, top / 2)), top * 1.1)
    else:
        frames[c.name] = (mw @ (pb.head + (pb.tail - pb.head) * 0.45), 0.36)
for view, (d, w) in VIEWS.items():
    sc.render.resolution_x, sc.render.resolution_y = (w, 900) if BODY else (420, 420)
    for mode, engine in (("clay", "BLENDER_WORKBENCH"), ("color", eevee)):
        sc.render.engine = engine
        if engine == "BLENDER_WORKBENCH":
            sh = sc.display.shading; sh.light = "STUDIO"; sh.color_type = "SINGLE"; sh.single_color = (0.75, 0.75, 0.75); sh.show_cavity = True
        tiles = []
        for c in cols:
            for c2 in cols:
                for o in c2.all_objects:
                    if o is not None and o.type == "MESH":
                        o.hide_render = c2 is not c
            centre, size = frames[c.name]
            cam.data.ortho_scale = size
            cam.location = centre + d.normalized() * 4
            cam.rotation_euler = (centre - cam.location).to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = f"{PREFIX}_{view}_{mode}_{c.name}.png"
            bpy.ops.render.render(write_still=True)
            tiles.append(sc.render.filepath)
        stitch(tiles, f"{PREFIX}_{view}_{mode}.png")
        print("PNG", f"{PREFIX}_{view}_{mode}.png", [c.name for c in cols])
