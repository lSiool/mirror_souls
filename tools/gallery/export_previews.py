r"""Облегчённые копии моделей и их снимки для страницы «Модели» (tools/gallery/README.md).

Зовёт update.py: <папка> <номер> <из скольких>. Список — <папка>/list.json (его пишет build_gallery.py). На выходе <папка>/m/<id>.glb и <папка>/t/<id>.jpg.
"""
import json
import math
import os
import sys

import bpy
from mathutils import Vector

out, part, parts = os.path.abspath(sys.argv[-3]), int(sys.argv[-2]), int(sys.argv[-1])
items = json.load(open(f'{out}/list.json', encoding='utf-8'))['models']
for d in 'mtr':
    os.makedirs(f'{out}/{d}', exist_ok=True)


def light(scene):
    w = bpy.data.worlds.new('w')
    scene.world = w
    w.use_nodes = True
    w.node_tree.nodes['Background'].inputs[0].default_value = (0.5, 0.52, 0.58, 1)
    w.node_tree.nodes['Background'].inputs[1].default_value = 0.8
    for energy, turn in ((3.0, (50, 0, 35)), (1.2, (65, 0, -70))):
        o = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN'))
        o.data.energy = energy
        o.rotation_euler = [math.radians(a) for a in turn]
        scene.collection.objects.link(o)


for item in items[part::parts]:
    target = f"{out}/m/{item['id']}.glb"
    shot = f"{out}/t/{item['id']}.json"                 # пишется последним: есть он — готово всё
    snap = f"{out}/r/{item['id']}_0.jpg"                # картинки-исходника нет — крупный снимок самой модели
    if (item['refs'] or os.path.exists(snap)) and os.path.exists(shot) and os.path.exists(target) and os.path.getmtime(shot) > os.path.getmtime(item['file']):
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=item['file'])
    meshes = []
    for o in list(bpy.data.objects):
        if o.type != 'MESH' or o.name.startswith('Icosphere') or o.name in item.get('hide', []):
            continue
        for m in list(o.modifiers):
            o.modifiers.remove(m)
        world = o.matrix_world.copy()
        o.parent = None
        o.matrix_world = world
        if o.data.shape_keys:
            o.shape_key_clear()
        meshes.append(o)
    for o in list(bpy.data.objects):
        if o not in meshes:
            bpy.data.objects.remove(o)
    total = sum(len(p.vertices) - 2 for o in meshes for p in o.data.polygons)
    item['faces'] = total
    goal = item.get('goal', 15000)
    for o in meshes:
        bpy.context.view_layer.objects.active = o
        o.vertex_groups.clear()
        weld = o.modifiers.new('weld', 'WELD')
        weld.merge_threshold = 1e-5
        if total > goal:
            d = o.modifiers.new('less', 'DECIMATE')
            d.ratio = goal / total
        with bpy.context.temp_override(object=o, active_object=o, selected_objects=[o]):
            for m in list(o.modifiers):
                bpy.ops.object.modifier_apply(modifier=m.name)
    used = {m for o in meshes for m in o.data.materials if m}
    for m in used:
        shader = next((n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
        for name, size in (('Normal', 512), ('Roughness', 256), ('Metallic', 256), ('Base Color', 1024)):
            todo = [l.from_node for l in shader.inputs[name].links] if shader else []
            while todo:
                n = todo.pop()
                if n.type == 'TEX_IMAGE' and n.image and max(n.image.size) > size:
                    n.image.scale(size, max(1, round(size * n.image.size[1] / n.image.size[0])))
                todo += [l.from_node for i in n.inputs for l in i.links]
    bpy.ops.export_scene.gltf(filepath=target, export_format='GLB', export_image_format='WEBP', export_image_quality=78, export_animations=False, export_skins=False, export_morph=False)
    # снимок
    s = bpy.context.scene
    light(s)
    box = [o.matrix_world @ Vector(c) for o in meshes for c in o.bound_box]
    lo, hi = (Vector([f(p[i] for p in box) for i in range(3)]) for f in (min, max))
    mid, size = (lo + hi) / 2, hi - lo
    cam = bpy.data.objects.new('c', bpy.data.cameras.new('c'))
    s.collection.objects.link(cam)
    s.camera = cam
    a = math.radians(item.get('turn', 25))
    view = Vector((math.sin(a), -math.cos(a), 0.28)).normalized()
    cam.data.type = 'ORTHO'
    wide = abs(size.x * math.cos(a)) + abs(size.y * math.sin(a))
    cam.data.ortho_scale = max(wide, size.z + 0.25 * size.y) * 1.08
    cam.location = mid + view * (size.length * 2 + 1)
    cam.data.clip_end = size.length * 6 + 10
    cam.rotation_euler = (-view).to_track_quat('-Z', 'Y').to_euler()
    s.render.engine = 'BLENDER_EEVEE'
    s.view_settings.view_transform = 'Standard'
    s.render.film_transparent = True
    s.render.resolution_x = s.render.resolution_y = 360
    s.render.image_settings.file_format = 'WEBP'
    s.render.image_settings.color_mode = 'RGBA'
    s.render.image_settings.quality = 80
    s.render.filepath = f"{out}/t/{item['id']}.webp"
    bpy.ops.render.render(write_still=True)
    if not item['refs']:
        s.render.film_transparent = False
        s.world.node_tree.nodes['Background'].inputs[1].default_value = 1.1
        s.render.resolution_x = s.render.resolution_y = 1280
        s.render.image_settings.file_format = 'JPEG'
        s.render.image_settings.color_mode = 'RGB'
        s.render.image_settings.quality = 92
        s.render.filepath = snap
        bpy.ops.render.render(write_still=True)
    json.dump({'faces': total, 'size': [round(v, 2) for v in size]}, open(f"{out}/t/{item['id']}.json", 'w'))
    print('PREVIEW', item['id'], total, os.path.getsize(target) // 1024, 'КБ')
