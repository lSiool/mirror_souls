"""Собрать набор глаз art/blender/kit_eyes.blend из текстур art/eyes/eye_<имя>.png.

  "/d/Blender/blender.exe" -b --python tools/characters/eyes/build_eye_kit.py

Каждый глаз — объект Eye_<имя>: глазное яблоко диаметром 1 (масштаб ставит place_eyes.py), центр в нуле,
смотрит в −Y (вперёд, как персонажи). Развёртка — проекция спереди: центр текстуры = зрачок.
Материал: цвет из текстуры (упакована в .blend), шероховатость 0.25, без свечения — свечение делает игра.
Объекты помечены как ассеты (теги eye, <имя>).
"""
import bpy, bmesh, glob, os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
bpy.ops.wm.read_factory_settings(use_empty=True)
made = []
for i, path in enumerate(sorted(glob.glob(os.path.join(ROOT, "art", "eyes", "eye_*.png")))):
    name = os.path.splitext(os.path.basename(path))[0][4:]
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=16, radius=0.5)
    uv = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        for l in f.loops:
            co = l.vert.co
            l[uv].uv = (co.x + 0.5, co.z + 0.5)
    me = bpy.data.meshes.new(f"Eye_{name}"); bm.to_mesh(me); bm.free()
    for p in me.polygons:
        p.use_smooth = True
    img = bpy.data.images.load(path); img.pack()
    mat = bpy.data.materials.new(f"Eye_{name}"); mat.use_nodes = True
    nt = mat.node_tree; bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tex = nt.nodes.new("ShaderNodeTexImage"); tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.25
    me.materials.append(mat)
    ob = bpy.data.objects.new(f"Eye_{name}", me); ob.location = (i * 1.5, 0, 0)
    bpy.context.scene.collection.objects.link(ob)
    ob.asset_mark(); ob.asset_data.tags.new("eye"); ob.asset_data.tags.new(name)
    ob.asset_data.description = f"Глаз «{name}»: диаметр 1, смотрит в −Y, текстура art/eyes/eye_{name}.png. Вставка — place_eyes.py."
    made.append(ob.name)
out = os.path.join(ROOT, "art", "blender", "kit_eyes.blend")
bpy.ops.wm.save_as_mainfile(filepath=out)
print("KIT", made, "->", out)
