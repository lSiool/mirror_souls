r"""Зеркало правды, шаг 3: складень автора из Tripo + решётка створок по картинке + цельное стекло → prop_truth_mirror.glb.

  "$MS_BLENDER" -b --factory-startup --python merge.py -- <tripo.glb> <папка с relief.npz и color.png> <выход.glb>

У Tripo хороши рама, столбики и петли, но прутья в створках порваны, а за розеткой нет стекла. Детали там — отдельные
куски, поэтому прутья створок убираются целиком. Части: Frame, ShutterL, ShutterR (ось — на петле), Glass."""
import math
import sys

import bpy
import bmesh
import numpy as np
from mathutils import Matrix

sys.path.insert(0, __file__.rpartition('\\')[0] or __file__.rpartition('/')[0])
from relief_mesh import mesh, solid  # noqa: E402

source, folder, out = sys.argv[-3:]
data = np.load(folder + '/relief.npz')
IMAGE = (1024, 1216)
TUCK = 33            # сколько пикселей решётки прячется под раму створки
FACES = 14000

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=source)
body = next(o for o in bpy.data.objects if o.type == 'MESH')
body.data.transform(body.matrix_world)
body.parent = None
body.matrix_world = Matrix()
metal = body.data.materials[0]
metal.name = 'metal'
# предмет — текстуры 1024 (docs/ART_PIPELINE.md); имена короткие: Godot кладёт их рядом с моделью
for node, title in zip([n for n in metal.node_tree.nodes if n.type == 'TEX_IMAGE'], ('base', 'rough', 'normal')):
    node.image.name = title
    node.image.scale(1024, 1024)
grille = bpy.data.materials.new('grille')
nodes = grille.node_tree.nodes
tex = nodes.new('ShaderNodeTexImage')
tex.image = bpy.data.images.load(folder + '/color.png')
tex.image.name = 'grille'
grille.node_tree.links.new(tex.outputs['Color'], nodes['Principled BSDF'].inputs['Base Color'])
nodes['Principled BSDF'].inputs['Metallic'].default_value = 0.35
nodes['Principled BSDF'].inputs['Roughness'].default_value = 0.45
glass = bpy.data.materials.new('glass')


def pieces(me):
    """Куски сетки: номера вершин; совпавшие вершины швов — одна."""
    co = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get('co', co)
    co = co.reshape(-1, 3)
    _, same = np.unique(co.round(5), axis=0, return_inverse=True)
    parent = np.arange(same.max() + 1)

    def root(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i
    for a, b in me.edge_keys:
        parent[root(same[a])] = root(same[b])
    label = np.array([root(i) for i in same])
    return co, [np.flatnonzero(label == k) for k in np.unique(label)]


co, parts = pieces(body.data)
frames, drop, wing = {}, [], {'L': [], 'R': []}
for side, sign in (('L', -1), ('R', 1)):
    frames[side] = max((p for p in parts if (co[p][:, 0] * sign).min() > 0.195 and np.ptp(co[p][:, 2]) > 0.7), key=len)
pane = [p for p in parts if abs(co[p][:, 0].mean()) < 0.02 and np.ptp(co[p][:, 0]) > 0.25 and np.ptp(co[p][:, 1]) < 0.012]
print('стекло Tripo:', [(len(p), co[p].min(0).round(3), co[p].max(0).round(3)) for p in pane])
drop += pane

grids = []
for side, sign in (('L', -1), ('R', 1)):
    f = co[frames[side]]
    # плоскость створки: направление ширины в плане — по лицевому и заднему краю
    flat = f[:, :2] - f[:, :2].mean(0)
    axis = np.linalg.svd(flat - 0, full_matrices=False)[2][0]
    axis = axis * np.sign(axis[0]) * sign                      # от петли наружу
    normal = np.array([-axis[1], axis[0]]) * sign              # к зрителю или от него — ниже
    if normal[1] > 0:
        normal = -normal
    along, deep = f[:, :2] @ axis, f[:, :2] @ normal
    a0, a1, middle = along.min(), along.max(), (deep.min() + deep.max()) / 2
    z0, z1 = f[:, 2].min(), f[:, 2].max()
    print('створка', side, 'угол', round(math.degrees(math.atan2(-axis[1], abs(axis[0])))), 'ширина', round(a1 - a0, 3), 'толщина', round(np.ptp(deep), 3))
    for p in parts:
        c = co[p]
        if (c[:, 0] * sign).min() < 0.195:
            continue
        wing[side].append(p)
        u, w = c[:, :2] @ axis, c[:, 2]
        if p is not frames[side] and u.min() > a0 + 0.018 and u.max() < a1 - 0.018 and w.min() > z0 + 0.02:
            drop.append(p)

    name = {'L': 'left', 'R': 'right'}[side]
    h = np.where(data[name + '_edge'] > TUCK, data[name], np.minimum(data[name], data[name + '_edge'] - TUCK - 0.5))
    top = np.flatnonzero((data[name] > 0).any(1))[0]
    height, width = h.shape[0] - 3 - top, h.shape[1] - 1
    p, tri = solid(h)
    q = data[name + '_map'] @ np.stack([p[:, 0], p[:, 1], np.ones(len(p))])
    uv = np.stack([q[0] / q[2] / IMAGE[0], 1 - q[1] / q[2] / IMAGE[1]], 1)
    share = p[:, 0] / width
    share = 1 - share if side == 'L' else share                # от петли наружу
    scale = (z1 - z0) / height
    along = a0 + share * (a1 - a0)
    deep = middle + p[:, 2] * scale
    xy = along[:, None] * axis + deep[:, None] * normal
    grids.append((side, mesh('Grille' + side, np.column_stack([xy, z1 - (p[:, 1] - top) * scale]), tri, uv, grille, FACES)))

# Рама и столбики / створки / лишнее
gone = np.zeros(len(co), bool)
for p in drop:
    gone[p] = True
print('убрано кусков', len(drop), 'вершин', int(gone.sum()))


def part(name, keep):
    ob = body.copy()
    ob.data = body.data.copy()
    ob.name = ob.data.name = name
    bpy.context.scene.collection.objects.link(ob)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not keep[v.index]], context='VERTS')
    bm.to_mesh(ob.data)
    return ob


wings = {}
for side in 'LR':
    wings[side] = np.zeros(len(co), bool)
    for p in wing[side]:
        wings[side][p] = True
part('Frame', ~(wings['L'] | wings['R'] | gone))
for side, sign in (('L', -1), ('R', 1)):
    ob = part('Shutter' + side, wings[side] & ~gone)
    other = next(g for s, g in grids if s == side)
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    other.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.join()
    hinge = Matrix.Translation((sign * 0.187, 0.077, 0))
    ob.data.transform(hinge.inverted())
    ob.matrix_world = hinge
bpy.data.objects.remove(body)

# Стекло: внутренность рамы строками, сразу за решёткой.
inside = data['center_glass']
frame = data['center'] > 0
fy, fx = np.flatnonzero(frame.any(1)), np.flatnonzero(frame.any(0))
span = [(i, np.flatnonzero(r)[0], np.flatnonzero(r)[-1]) for i, r in enumerate(inside) if r.any()]
span = span[::12] + span[-1:]
kx, kz = 0.36 / (fx[-1] - fx[0]), (1 - 0.069) / (fy[-1] - fy[0])
back = min(co[p][:, 1].min() for p in pane) if pane else 0.08
pts = np.array([((e - (fx[0] + fx[-1]) / 2) * kx, back, 1 - (i - fy[0]) * kz) for i, a, b in span for e in (a, b)])
lo, hi = pts.min(0), pts.max(0)
uv = np.stack([(pts[:, 0] - lo[0]) / (hi[0] - lo[0]), (pts[:, 2] - lo[2]) / (hi[2] - lo[2])], 1)
mesh('Glass', pts, [(2 * i, 2 * i + 2, 2 * i + 3, 2 * i + 1) for i in range(len(span) - 1)], uv, glass)
ob = bpy.data.objects['Glass']
if ob.data.polygons[0].normal.y > 0:
    ob.data.flip_normals()
for ob in bpy.data.objects:
    print(ob.name, len(ob.data.polygons), [round(v, 3) for v in ob.dimensions])
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_image_format='JPEG', export_jpeg_quality=92)
