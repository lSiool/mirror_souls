r"""Отделить стекло предмета в свой материал `glass`: в игре у него зелёный просвет, а не тёмная глазурь.
Зоны — из glb_materials.py zones (zones.json рядом с zones.glb, цвет вершины не нужен: берётся текстура зон).
  "$MS_BLENDER" -b --factory-startup --python split_glass.py -- <модель.glb> <zones.glb> <цвета зон через запятую> <выход.glb>
  образец: … -- glass_rack.glb zones.glb green,magenta,cyan out.glb"""
import sys

import bpy
import numpy as np

src, zones, names, out = sys.argv[-4:]
RGB = {'red': (.9, .15, .15), 'green': (.15, .8, .2), 'blue': (.15, .35, .95), 'yellow': (.95, .85, .1), 'magenta': (.85, .2, .85), 'cyan': (.15, .85, .9)}
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=zones)
z = next(o for o in bpy.data.objects if o.type == 'MESH')
img = next(n.image for n in z.data.materials[0].node_tree.nodes if n.type == 'TEX_IMAGE' and n.outputs['Color'].links
           and n.outputs['Color'].links[0].to_socket.name in ('Base Color', 'Color', 'A', 'Color1'))
w, h = img.size
px = np.array(img.pixels[:]).reshape(h, w, 4)[..., :3]
uv = np.empty(len(z.data.loops) * 2)
z.data.uv_layers[0].data.foreach_get('uv', uv)
uv = uv.reshape(-1, 2)
keys = list(RGB)
table = np.array([RGB[k] for k in keys])
pick = {keys.index(k) for k in names.split(',')}
is_glass = []
for p in z.data.polygons:
    c = uv[list(p.loop_indices)].mean(axis=0)
    v = px[int(c[1] * h) % h, int(c[0] * w) % w]
    is_glass.append(int(np.argmin(((table - v) ** 2).sum(axis=1))) in pick)
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)
bpy.ops.import_scene.gltf(filepath=src)
m = next(o for o in bpy.data.objects if o.type == 'MESH')
assert len(m.data.polygons) == len(is_glass), 'модель и зоны — разные сетки'
m.data.materials[0].name = 'solid'
g = m.data.materials[0].copy()
g.name = 'glass'
m.data.materials.append(g)
for p, yes in zip(m.data.polygons, is_glass):
    p.material_index = int(yes)
print('стекла граней', sum(is_glass), 'из', len(is_glass))
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB')
