"""Сравнение тел героя (этап B): MPFB против нашей генерации — одна сцена .blend и снимки при одном свете.

  "D:\\Blender\\blender.exe" -b --python tools/characters/hero/compare_shots.py -- \\
      <out.blend> <png_prefix> <hero_mpfb.blend> <gen16.glb> <gen22.glb>

В сцене слева направо: MPFB 16, генерация 16, MPFB 22, генерация 22. MPFB берётся из hero_mpfb.blend целиком
(скелет, ключи формы, слои одежды), генерация — .glb, приведённый к росту MPFB того же возраста.
Снимки — каждая модель отдельно, потом в ряд: <prefix>_<вид>_<clay|color>.png, виды front, tq, side, head.
Глина — Workbench (форма), цвет — EEVEE с одинаковым светом (мир + солнце)."""
import bpy, sys, os, math
import numpy as np
from mathutils import Vector, Matrix

args = sys.argv[sys.argv.index("--") + 1:]
OUT_BLEND, PREFIX, MPFB_BLEND, GEN16, GEN22 = args[:5]
SPACING = 1.0
ORDER = [("MPFB_16", None), ("GEN_16", GEN16), ("MPFB_22", None), ("GEN_22", GEN22)]

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene


def bbox(objs):
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    pts = []
    for o in objs:
        if o.type != "MESH" or o.hide_render:
            continue
        ev = o.evaluated_get(dg)
        me = ev.to_mesh()
        mw = ev.matrix_world
        pts += [mw @ v.co for v in me.vertices]
        ev.to_mesh_clear()
    lo = Vector([min(p[i] for p in pts) for i in range(3)])
    hi = Vector([max(p[i] for p in pts) for i in range(3)])
    return lo, hi


def roots(objs):
    return [o for o in objs if o.parent is None or o.parent not in objs]


groups = {}
with bpy.data.libraries.load(MPFB_BLEND, link=False) as (src, dst):
    dst.collections = [c for c in src.collections if c in ("MPFB_16", "MPFB_22")]
for col in dst.collections:
    sc.collection.children.link(col)
    groups[col.name] = list(col.all_objects)

heights = {}
for name in ("MPFB_16", "MPFB_22"):
    objs = groups[name]
    for r in roots(objs):
        r.location.x = 0
    lo, hi = bbox(objs)
    heights[name[-2:]] = hi.z - lo.z

for name, path in ORDER:
    if path is None:
        continue
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    objs = [o for o in bpy.data.objects if o not in before]
    lo, hi = bbox(objs)
    s = heights[name[-2:]] / (hi.z - lo.z)
    for r in roots(objs):
        r.matrix_world = Matrix.Scale(s, 4) @ Matrix.Translation(-Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))) @ r.matrix_world
    col = bpy.data.collections.new(name)
    sc.collection.children.link(col)
    for o in objs:
        for c in list(o.users_collection):
            c.objects.unlink(o)
        col.objects.link(o)
    groups[name] = objs

for i, (name, _) in enumerate(ORDER):
    for r in roots(groups[name]):
        r.location.x += (i - 1.5) * SPACING
bpy.context.view_layer.update()

# Свет EEVEE: ровный мир + мягкое солнце спереди-сбоку — одинаковый для всех.
world = bpy.data.worlds.new("compare_world"); sc.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.55, 0.57, 1)
world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy = 2.5; sun.data.angle = math.radians(20)
sun.rotation_euler = (math.radians(55), 0, math.radians(30))
sc.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam)
cam.data.type = "ORTHO"; sc.camera = cam
bpy.ops.wm.save_as_mainfile(filepath=OUT_BLEND)
print("SAVED", OUT_BLEND)

VIEWS = {  # вид: (направление камеры от модели, центр по высоте в долях роста, кадр в долях роста, w, h)
    "front": (Vector((0, -1, 0)), 0.5, 1.08, 630, 900),
    "tq": (Vector((0.7, -1, 0.1)), 0.5, 1.08, 630, 900),
    "side": (Vector((1, 0, 0)), 0.5, 1.08, 450, 900),
    "head": (Vector((0.35, -1, 0.05)), 0.925, 0.17, 450, 450),
}


def shot(path, engine):
    sc.render.engine = engine
    if engine == "BLENDER_WORKBENCH":
        sh = sc.display.shading
        sh.light = "STUDIO"; sh.color_type = "SINGLE"; sh.single_color = (0.75, 0.75, 0.75); sh.show_cavity = True
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


def stitch(paths, out):
    imgs = []
    for p in paths:
        im = bpy.data.images.load(p)
        a = np.array(im.pixels[:], dtype=np.float32).reshape(im.size[1], im.size[0], 4)
        imgs.append(a); bpy.data.images.remove(im)
    gap = np.ones((imgs[0].shape[0], 12, 4), dtype=np.float32)
    row = np.concatenate(sum([[a, gap] for a in imgs], [])[:-1], axis=1)
    im = bpy.data.images.new("row", row.shape[1], row.shape[0], alpha=True)
    im.pixels = row.ravel(); im.filepath_raw = out; im.file_format = "PNG"; im.save()
    for p in paths:
        os.remove(p)


eevee = "BLENDER_EEVEE" if "BLENDER_EEVEE" in {e.identifier for e in bpy.types.RenderSettings.bl_rna.properties["engine"].enum_items} else "BLENDER_EEVEE_NEXT"
sc.render.film_transparent = False
boxes = {name: bbox(groups[name]) for name, _ in ORDER}
for view, (d, zc, size, w, h) in VIEWS.items():
    sc.render.resolution_x, sc.render.resolution_y = w, h
    for mode, engine in (("clay", "BLENDER_WORKBENCH"), ("color", eevee)):
        tiles = []
        for name, _ in ORDER:
            for n2, _ in ORDER:
                for o in groups[n2]:
                    o.hide_render = n2 != name if o.type == "MESH" else o.hide_render
            lo, hi = boxes[name]
            H = hi.z - lo.z
            c = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z + zc * H))
            cam.data.ortho_scale = size * H * (1 if h >= w else 1)
            cam.location = c + d.normalized() * 4
            cam.rotation_euler = (c - cam.location).to_track_quat("-Z", "Y").to_euler()
            p = f"{PREFIX}_{view}_{mode}_{name}.png"
            shot(p, engine)
            tiles.append(p)
        stitch(tiles, f"{PREFIX}_{view}_{mode}.png")
        print("PNG", f"{PREFIX}_{view}_{mode}.png")
