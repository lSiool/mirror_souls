r"""Склянки стекольщика: тела вращения по контуру с картинки (TRELLIS тонкое стекло портит), рисунок — с неё же.
  1) <python ComfyUI> -I -X utf8 build_flasks.py cut <картинка.png> <папка>       — вырезать склянки, снять контур
  2) "$MS_BLENDER" -b --factory-startup --python build_flasks.py -- <папка> <выход.glb>
Шесть отдельных узлов Flask1…6, дно в нуле. Стекло и пробка — разные материалы: стекло в игре прозрачное.
CORK — доля высоты сверху, занятая пробкой; BUMP — что торчит сбоку (печать), в контур не идёт."""
import json
import os
import sys

CORK = {3: 0.13, 6: 0.115}
BUMP = {6}
HEIGHT = 0.26           # самая высокая склянка, м
RINGS, SIDES = 28, 20


def cut(image, out):
    import numpy as np
    from PIL import Image
    from scipy import ndimage as nd
    os.makedirs(out, exist_ok=True)
    img = Image.open(image).convert('RGB')
    a = np.asarray(img).astype(float)
    bg = np.median(np.concatenate([a[:60].reshape(-1, 3), a[-60:].reshape(-1, 3)]), axis=0)
    mask = np.abs(a - bg).max(axis=2) > 16
    mask = nd.binary_fill_holes(nd.binary_closing(mask, iterations=3))
    mask = nd.binary_opening(mask, iterations=2)
    lab, n = nd.label(mask)
    boxes = [(s, i + 1) for i, s in enumerate(nd.find_objects(lab)) if (lab[s] == i + 1).sum() > 4000]
    boxes.sort(key=lambda b: b[0][1].start)
    tall = max(s[0].stop - s[0].start for s, _ in boxes)
    data = []
    for k, (s, i) in enumerate(boxes, 1):
        m = lab[s] == i
        h, w = m.shape
        left = np.array([np.argmax(r) if r.any() else w / 2 for r in m], float)
        right = np.array([w - np.argmax(r[::-1]) if r.any() else w / 2 for r in m], float)
        axis = float(np.median((left + right)[:h] / 2)) if k not in BUMP else float(np.median((left + right)[: h // 6] / 2))
        r = axis - left if k in BUMP else (right - left) / 2
        r = nd.gaussian_filter1d(r, 1.5, mode='nearest')
        # рисунок: цвет краёв растянут наружу, чтобы фон не попал на бока
        rgb = a[s].copy()
        ys, xs = np.mgrid[0:h, 0:w]
        core = nd.binary_erosion(m, iterations=4)
        idx = nd.distance_transform_edt(~core, return_distances=False, return_indices=True)
        rgb = rgb[idx[0], idx[1]]
        Image.fromarray(rgb.astype('uint8')).resize((256, 512), 3).save(f'{out}/flask{k}.png')
        data.append({'k': k, 'h': h / tall, 'w': w / tall, 'axis': axis / w, 'r': (r / tall).tolist()})
        print(k, 'высота', h, 'ширина', w, 'ось', round(axis / w, 3))
    json.dump(data, open(f'{out}/flasks.json', 'w'))


def build(src, out):
    import math
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    x = 0.0
    for f in json.load(open(f'{src}/flasks.json')):
        k, h, prof = f['k'], f['h'] * HEIGHT, [r * HEIGHT for r in f['r']]
        n = len(prof)
        # колец больше там, где контур меняется быстрее
        w = [1.0 + 260 * abs(prof[min(i + 2, n - 1)] - prof[max(i - 2, 0)]) / HEIGHT for i in range(n)]
        total, acc, want, rows = sum(w), 0.0, 0, []
        for i in range(n):
            acc += w[i]
            while want <= RINGS and acc >= total * want / RINGS:
                rows.append(i)
                want += 1
        rows = sorted(set([0] + rows + [n - 1]))
        cork = CORK.get(k)
        verts, faces, uvs = [], [], []
        for i in rows:
            v = 1 - i / (n - 1)
            r = max(prof[i], 0.0005)
            for s in range(SIDES):
                a = 2 * math.pi * s / SIDES
                verts.append((r * math.cos(a), r * math.sin(a), v * h))
                # рисунок спереди и зеркально сзади; наполовину по углу — иначе на боках он размазан
                turn = 1 - 2 * (a if a <= math.pi else 2 * math.pi - a) / math.pi
                uvs.append((f['axis'] + r * (0.5 * math.cos(a) + 0.5 * turn) / (f['w'] * HEIGHT) * 0.97, v))
        for j in range(len(rows) - 1):
            for s in range(SIDES):
                t = (s + 1) % SIDES
                faces.append((j * SIDES + s, (j + 1) * SIDES + s, (j + 1) * SIDES + t, j * SIDES + t))
        faces.append(tuple(range(SIDES)))
        faces.append(tuple((len(rows) - 1) * SIDES + s for s in reversed(range(SIDES))))
        mesh = bpy.data.meshes.new(f'Flask{k}')
        mesh.from_pydata(verts, [], faces)
        layer = mesh.uv_layers.new()
        img = bpy.data.images.load(os.path.abspath(f'{src}/flask{k}.png'))
        for name in ('glass', 'cork') if cork else ('glass',):
            m = bpy.data.materials.new(f'{name}{k}')
            m.use_nodes = True
            b = next(q for q in m.node_tree.nodes if q.type == 'BSDF_PRINCIPLED')
            t = m.node_tree.nodes.new('ShaderNodeTexImage')
            t.image = img
            m.node_tree.links.new(t.outputs['Color'], b.inputs['Base Color'])
            b.inputs['Roughness'].default_value = 0.12 if name == 'glass' else 0.9
            b.inputs['Metallic'].default_value = 0.0
            mesh.materials.append(m)
        for p in mesh.polygons:
            for li in p.loop_indices:
                layer.data[li].uv = uvs[mesh.loops[li].vertex_index]
            p.use_smooth = len(p.vertices) == 4
            if cork and p.center.z > h * (1 - cork):
                p.material_index = 1
        mesh.validate()
        o = bpy.data.objects.new(f'Flask{k}', mesh)
        bpy.context.scene.collection.objects.link(o)
        o.location.x = x + f['w'] * HEIGHT / 2
        x += f['w'] * HEIGHT + 0.03
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    print('граней', sum(len(o.data.polygons) for o in bpy.data.objects))
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB')


if '--' in sys.argv:
    build(*sys.argv[sys.argv.index('--') + 1:])
elif sys.argv[1] == 'cut':
    cut(*sys.argv[2:4])
