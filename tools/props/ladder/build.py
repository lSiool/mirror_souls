r"""Лестница, шаг 2: рельеф → куски .glb. "$MS_BLENDER" -b --factory-startup --python build.py -- <папка> <выход.glb> [граней на кусок]

Куски по одной перекладине, просвет 0,4 м, перекладина — на высоте 0: Mid0…Mid5, по кругу. Начало и конец лестницы — один кусок End (автор):
полпросвета голых стоек, стык — на высоте 0, торец — внизу; наверху его переворачивают."""
import pathlib
import sys

import bpy
import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / 'truth_mirror'))
from relief_mesh import mesh, solid  # noqa: E402

STEP, PAD, LAP = 164, 60, 3
src, out = sys.argv[sys.argv.index('--') + 1:][:2]
faces = int(sys.argv[-1]) if sys.argv[-1].isdigit() else 1100
bpy.ops.wm.read_factory_settings(use_empty=True)
z = np.load(src + '/relief.npz')
relief, H = z['relief'], int(z['height'])
rows, cols = relief.shape
m = bpy.data.materials.new(pathlib.Path(out).stem)
m.use_nodes = True
t = m.node_tree
b = next(n for n in t.nodes if n.type == 'BSDF_PRINCIPLED')
b.inputs['Roughness'].default_value = 0.85
for f, kind in (('color', 'sRGB'), ('normal', 'Non-Color')):
    n = t.nodes.new('ShaderNodeTexImage')
    n.image = bpy.data.images.load(f'{src}/{f}.png')
    n.image.colorspace_settings.name = kind
    if f == 'color':
        t.links.new(n.outputs[0], b.inputs['Base Color'])
    else:
        nm = t.nodes.new('ShaderNodeNormalMap')
        t.links.new(n.outputs[0], nm.inputs['Color'])
        t.links.new(nm.outputs[0], b.inputs['Normal'])


def piece(name, y0, y1, rung, end=False):
    """Строки y0…y1; торцы на стыках открыты — их закрывает сосед. end — нижний торец виден, закрыт."""
    p, tri = solid(relief[y0:y1 + 1])
    # solid закрывает края листа скосом в один пиксель — подвинуть его ровно на линию стыка
    p[:, 1] = np.clip(p[:, 1], 0, None if end else y1 - y0)
    y = p[tri, 1]
    tri = tri[~((y == 0).all(1) | (not end and (y == y1 - y0).all(1)))]
    # Развёртка: боковина тянула бы крайний пиксель — сдвинуть её внутрь куска.
    uv = np.stack([(p[:, 0] + .5) / cols, 1 - (p[:, 1] + y0 + .5) / rows], 1)
    q = np.stack([p[:, 0] - (cols - 1) / 2, -p[:, 2], rung - (p[:, 1] + y0)], 1) * (0.4 / STEP)
    mesh(name, q, tri, uv, m, faces)


cut = lambda i: PAD + STEP * i
at = lambda i: cut(i) + STEP / 2
for i in range(1, 6):
    piece(f'Mid{i - 1}', cut(i) - LAP, cut(i + 1) + LAP, at(i))
piece('Mid5', H, H + STEP + 2 * LAP, H + LAP + STEP / 2)
# Между узлами двух перекладин стойки голые: оттуда и берётся конец.
bare = cut(6) + STEP // 2 + 36
piece('End', bare - LAP, bare + STEP // 2, bare, end=True)
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_tangents=True)
