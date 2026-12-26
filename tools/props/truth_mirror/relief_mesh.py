"""Рельеф с картинки → сетка: общее для сборки зеркала правды."""
import bpy
import numpy as np


def solid(h, back=None):
    """Тело толщиной ±h над картинкой, сшитое по краю h = 0; back — предел толщины сзади. x, y картинки, z — к зрителю (пиксели)."""
    h = np.pad(h, 1, constant_values=-3.0)
    rows, cols = h.shape
    y, x = np.mgrid[:rows, :cols]
    count = rows * cols
    corner = np.arange(count).reshape(rows, cols)
    spots = [np.stack([x, y, h], 2).reshape(-1, 3), np.stack([x, y, -h if back is None else -np.minimum(h, back)], 2).reshape(-1, 3)]

    def crossing(h0, h1, dx, dy):
        t = np.clip(h0 / np.where(h0 == h1, 1, h0 - h1), 0, 1)
        yy, xx = np.mgrid[:h0.shape[0], :h0.shape[1]]
        spots.append(np.stack([xx + t * dx, yy + t * dy, np.zeros_like(t)], 2).reshape(-1, 3))
        return (sum(len(s) for s in spots[:-1]) + np.arange(h0.size)).reshape(h0.shape)

    across = crossing(h[:, :-1], h[:, 1:], 1, 0)
    down = crossing(h[:-1], h[1:], 0, 1)
    ring = [corner[:-1, :-1], across[:-1], corner[:-1, 1:], down[:, 1:], corner[1:, 1:], across[1:], corner[1:, :-1], down[:, :-1]]
    inside = h > 0
    on = [inside[:-1, :-1], inside[:-1, 1:], inside[1:, 1:], inside[1:, :-1]]
    case = sum(o.astype(int) << i for i, o in enumerate(on))
    tris = []
    for c in range(1, 16):
        at = case == c
        if not at.any():
            continue
        loop = []
        for i in range(4):
            if c >> i & 1:
                loop.append((ring[2 * i][at], True))
            if (c >> i & 1) != (c >> (i + 1) % 4 & 1):
                loop.append((ring[2 * i + 1][at], False))
        for k in range(1, len(loop) - 1):
            for shift, order in ((0, (0, k + 1, k)), (count, (0, k, k + 1))):
                tris.append(np.stack([loop[i][0] + (shift if loop[i][1] else 0) for i in order], 1))
    tris = np.vstack(tris)
    used, tris = np.unique(tris, return_inverse=True)
    return np.vstack(spots)[used] - np.array([1, 1, 0]), tris.reshape(-1, 3)


def mesh(name, p, faces, uv, material, faces_left=None):
    """p — вершины; faces — массив граней с равным числом углов; uv — по вершинам."""
    faces = np.asarray(faces)
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(p))
    me.vertices.foreach_set('co', p.ravel())
    me.loops.add(faces.size)
    me.loops.foreach_set('vertex_index', faces.ravel())
    me.polygons.add(len(faces))
    me.polygons.foreach_set('loop_start', np.arange(len(faces)) * faces.shape[1])
    me.uv_layers.new().data.foreach_set('uv', uv[faces.ravel()].ravel())
    me.update(calc_edges=True)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    if faces_left:
        mod = ob.modifiers.new('d', 'DECIMATE')
        mod.ratio = min(1.0, faces_left / len(faces))
        bpy.ops.object.modifier_apply(modifier='d')
    me.materials.append(material)
    me.shade_smooth()
    print(name, len(faces), '→', len(me.polygons), flush=True)
    return ob
