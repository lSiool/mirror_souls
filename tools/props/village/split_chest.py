r"""Сундук одной сеткой -> корпус и крышка: Base и Lid, петля — у заднего края разреза (GAME_DESIGN §8.9).

  "$MS_BLENDER" -b --factory-startup --python tools/props/village/split_chest.py -- common [castle grave]

Правит assets/props/village/prop_chest_<имя>.glb на месте, после build_village_props.py (он пишет цельный сундук). Модель — уже в метрах, низ в нуле, замок к +Z (build_village_props.py). Срезы закрыты: внутри темно. Крышку открывает world/chest/chest.gd.
Лесной сундук — отдельно: build_forest_chest.py (модель автора с нашей застёжкой).
"""
import sys

import bmesh
import bpy

CUT = {'common': 0.55, 'castle': 0.49, 'grave': 0.66}    # высота разреза, доля высоты


def half(o, name, lid, z, box):
    x0, x1, y0, y1 = box
    hinge = (0.0, y1, z)
    m = o.data.copy()
    p = bpy.data.objects.new(name, m)
    bpy.context.collection.objects.link(p)
    bm = bmesh.new()
    bm.from_mesh(m)
    bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, z), plane_no=(0, 0, 1), clear_outer=not lid, clear_inner=lid)
    # тёмная заслонка по срезу, чуть внутри стенок
    i, j, level = 0.05 * (x1 - x0), 0.07 * (y1 - y0), z + (0.006 if lid else -0.006)
    ring = [bm.verts.new(c) for c in ((x0 + i, y0 + j, level), (x1 - i, y0 + j, level), (x1 - i, y1 - j, level), (x0 + i, y1 - j, level))]
    bm.faces.new(ring[::-1] if lid else ring).material_index = len(m.materials) - 1
    if lid:
        for v in bm.verts:
            v.co.y -= hinge[1]
            v.co.z -= hinge[2]
        p.location = hinge
    bm.to_mesh(m)
    bm.free()


def split(path, cut):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=path)
    o = next(o for o in bpy.data.objects if o.type == 'MESH')
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    dark = bpy.data.materials.new('inside')
    dark.use_nodes = True
    shader = next(n for n in dark.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    shader.inputs['Base Color'].default_value = (0.012, 0.009, 0.007, 1)
    shader.inputs['Roughness'].default_value = 1.0
    o.data.materials.append(dark)
    top = max(v.co.z for v in o.data.vertices)
    z = top * cut
    near = [v.co for v in o.data.vertices if abs(v.co.z - z) < top * 0.04]
    x0, x1 = min(c.x for c in near), max(c.x for c in near)
    y0, y1 = min(c.y for c in near), max(c.y for c in near)          # в Blender назад — это +Y
    half(o, 'Base', False, z, (x0, x1, y0, y1))
    half(o, 'Lid', True, z, (x0, x1, y0, y1))
    bpy.data.objects.remove(o)
    bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', export_yup=True)
    print(f'CHEST {path}: разрез {z:.3f} м, петля сзади {-y1:.3f}')


for name in sys.argv[sys.argv.index('--') + 1:]:
    split(f'assets/props/village/prop_chest_{name}.glb', CUT[name])
