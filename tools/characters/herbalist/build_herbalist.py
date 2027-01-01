r"""Травница: две модели Tripo без рига -> одна модель для игры: тело в платье, съёмный фартук, скелет Mixamo и кости подола.

  "$MS_BLENDER" -b --factory-startup --python tools/characters/herbalist/build_herbalist.py -- shots <папка>        снимки лица для face.py
  "$MS_BLENDER" -b --factory-startup --python tools/characters/herbalist/build_herbalist.py -- build <папка> <выход.glb>

Исходники — $MS_AI_ROOT/models_src/herbalist: plain.glb (без фартука, внутри целые штаны — это тело) и apron.glb (из неё берём только фартук и лямки:
под ним у неё пусто). Части: Body (материалы cloth и face — лицо в своей развёртке «спереди»), Apron (снимается: Body целое и без него).
Скелет расставлен по модели, веса — по месту: рука по длине, корпус по высоте, пальцы по ближайшей кости. Подол висит на восьми цепочках
Skirt_<i>_<0..2> от таза: их качает игра (SpringBoneSimulator3D, ноги — капсулы), в клипах их нет.
Оси Blender: вход -Y — лицо, +X — её левая рука, рост 1.
"""
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

SRC = os.path.join(os.environ.get('MS_AI_ROOT', 'C:/Users/stasn/D/AI'), 'models_src', 'herbalist')
WINDOW, CENTER = 0.16, 0.925                    # окно снимка лица: размер и высота середины
FACE_LOW = 0.858                                 # ниже кончается снимок: шея остаётся со своей картой
APRON = (3, 16, 17, 20, 21, 31, 38, 39, 40, 46, 50, 51, 52, 55, 56, 60, 62)     # части apron.glb: фартук, лямки, их пряжки и кольца
WAIST, HEM, CHAINS = 0.612, 0.19, 8

L = {  # её левая сторона; правая — зеркально
    'Shoulder': (0.022, 0.012, 0.795), 'Arm': (0.098, 0.03, 0.782), 'ForeArm': (0.228, 0.034, 0.757), 'Hand': (0.36, 0.024, 0.747),
    'UpLeg': (0.05, 0.0, 0.508), 'Leg': (0.071, 0.0, 0.283), 'Foot': (0.082, 0.02, 0.062), 'ToeBase': (0.094, -0.05, 0.02), 'Toe_End': (0.098, -0.1, 0.018)}
MID = [('Hips', (0, 0, 0.535)), ('Spine', (0, 0, 0.59)), ('Spine1', (0, 0, 0.65)), ('Spine2', (0, 0.006, 0.715)), ('Neck', (0, 0.018, 0.815)),
       ('Head', (0, 0.008, 0.868)), ('HeadTop_End', (0, 0.008, 1.0))]
FINGERS = {'Thumb': ((0.378, 0.0, 0.742), (0.412, -0.027, 0.729)), 'Index': ((0.4025, 0.0035, 0.748), (0.4565, 0.0025, 0.748)),
           'Middle': ((0.4025, 0.013, 0.751), (0.463, 0.013, 0.747)), 'Ring': ((0.401, 0.0238, 0.75), (0.4625, 0.0238, 0.747)),
           'Pinky': ((0.401, 0.036, 0.746), (0.449, 0.035, 0.744))}
JOINTS = (0.0, 0.42, 0.73, 1.0)


# Стройнее (автор, 2027-01-01): доля ширины и глубины по высоте. Голова, кисти, сапоги и рост — как были.
SLIM = np.array([(0.0, 1, 1), (0.17, 1, 1), (0.2, 0.92, 0.92), (0.35, 0.875, 0.88), (0.5, 0.83, 0.86), (0.58, 0.81, 0.84), (0.645, 0.8, 0.84),
                 (0.7, 0.85, 0.87), (0.76, 0.9, 0.92), (0.82, 0.96, 0.97), (0.86, 1, 1), (1.1, 1, 1)])
SLEEVE, ARM_FROM = 0.82, 0.09
BUST, BUST_AT, BUST_SIZE = 0.014, (0.036, 0.728), (0.027, 0.034)      # чуть больше грудь (автор): вынос вперёд, место (x, z), размах


def smooth(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def slim(points):
    """Корпус сжимается к оси; рука от плеча наружу сдвигается целиком, рукав тоньше вокруг своей кости."""
    p = np.array(points, float).reshape(-1, 3)
    x, y, z = p.T
    ax, kx, ky = np.abs(x), np.interp(z, SLIM[:, 0], SLIM[:, 1]), np.interp(z, SLIM[:, 0], SLIM[:, 2])
    arm = smooth(ax, ARM_FROM, 0.15) * (z > 0.66)
    shift = np.where((z > 0.69) & (ax > ARM_FROM), ARM_FROM * (1 - np.where(ax > 0.13, np.interp(0.76, SLIM[:, 0], SLIM[:, 1]), kx)), ax * (1 - kx))
    bone = [np.interp(ax, (0.098, 0.228, 0.36), c) for c in ((0.03, 0.034, 0.024), (0.782, 0.757, 0.747))]
    thin = 1 - (1 - SLEEVE) * arm * (1 - smooth(ax, 0.335, 0.365))
    q = np.stack([np.sign(x) * (ax - shift),
                  np.where(arm > 0, bone[0] + (y - bone[0]) * thin, y) * 1.0,
                  np.where(arm > 0, bone[1] + (z - bone[1]) * thin, z)], 1)
    q[:, 1] = q[:, 1] * arm + (0.005 + (q[:, 1] - 0.005) * ky) * (1 - arm)
    return q


def bust(p):
    """Платье, пелерина и фартук отходят вперёд вместе: сдвиг зависит только от места."""
    x, y, z = p.T
    near = np.exp(-((np.abs(x) - BUST_AT[0]) / BUST_SIZE[0]) ** 2 / 2 - ((z - BUST_AT[1]) / np.where(z > BUST_AT[1], BUST_SIZE[1], BUST_SIZE[1] * 0.75)) ** 2 / 2)
    p[:, 1] -= BUST * near * smooth(-y, 0.0, 0.05)
    return p


def reshape(o):
    o.data.vertices.foreach_set('co', bust(slim([v.co for v in o.data.vertices])).ravel())
    o.data.update()


def load(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    for o in new:
        if o.type == 'MESH':
            o.data.transform(o.matrix_world)
            o.parent = None
            o.matrix_world.identity()
    meshes = [o for o in new if o.type == 'MESH']
    for o in [o for o in new if o.type != 'MESH']:
        bpy.data.objects.remove(o)
    return meshes


def islands(mesh):
    """Номер куска у каждой вершины; вершины на швах развёртки склеены по месту."""
    key, same = {}, []
    for v in mesh.vertices:
        same.append(key.setdefault(tuple(round(c, 5) for c in v.co), len(key)))
    top = list(range(len(key)))

    def root(i):
        while top[i] != i:
            top[i] = top[top[i]]
            i = top[i]
        return i
    for e in mesh.edges:
        top[root(same[e.vertices[0]])] = root(same[e.vertices[1]])
    return np.array([root(s) for s in same])


def parts(body):
    """Куски тела по месту: кожа головы, волосы, штаны, подол."""
    p = np.array([v.co for v in body.data.vertices])
    isl = islands(body.data)
    found = {}
    for i in np.unique(isl):
        q = p[isl == i]
        found[i] = (len(q), q.min(0), q.max(0))
    big = sorted(found, key=lambda i: -found[i][0])
    head = next(i for i in big if found[i][1][2] < 0.83 and found[i][2][2] > 0.97)
    legs = next(i for i in big if 0.18 < found[i][1][2] < 0.23 and 0.58 < found[i][2][2] < 0.62 and found[i][2][0] < 0.11 and found[i][1][0] < -0.09)
    skirt = next(i for i in big if found[i][2][0] - found[i][1][0] > 0.3 and found[i][2][2] < 0.66)
    return p, isl, head, legs, skirt


def shots(folder):
    body = load(os.path.join(SRC, 'plain.glb'))[0]
    _, isl, head, _, _ = parts(body)
    s = bpy.context.scene
    s.render.engine = 'BLENDER_EEVEE'
    s.view_settings.view_transform = 'Standard'
    s.render.resolution_x = s.render.resolution_y = 1024
    s.world = bpy.data.worlds.new('w')
    s.world.use_nodes = True
    s.world.node_tree.nodes['Background'].inputs[0].default_value = (0.5, 0.5, 0.5, 1)
    t = body.data.materials[0].node_tree
    shader = next(n for n in t.nodes if n.type == 'BSDF_PRINCIPLED')
    flat = t.nodes.new('ShaderNodeEmission')
    t.links.new(shader.inputs['Base Color'].links[0].from_socket, flat.inputs[0])
    t.links.new(flat.outputs[0], next(n for n in t.nodes if n.type == 'OUTPUT_MATERIAL').inputs[0])
    cam = bpy.data.objects.new('c', bpy.data.cameras.new('c'))
    cam.data.type, cam.data.ortho_scale = 'ORTHO', WINDOW
    cam.location, cam.rotation_euler = (0, -2, CENTER), (math.pi / 2, 0, 0)
    s.collection.objects.link(cam)
    s.camera = cam
    for name in ('full', 'skin'):
        if name == 'skin':
            bm = bmesh.new()
            bm.from_mesh(body.data)
            bm.verts.ensure_lookup_table()
            bmesh.ops.delete(bm, geom=[bm.verts[i] for i in np.flatnonzero(isl != head)], context='VERTS')
            bm.to_mesh(body.data)
        s.render.filepath = os.path.join(folder, name + '.png')
        bpy.ops.render.render(write_still=True)


def face_material(body, isl, head, picture):
    """Передние грани кожи головы — свой материал, развёртка «спереди» по окну снимка."""
    m = bpy.data.materials.new('face')
    m.use_nodes = True
    shader = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    shader.inputs['Roughness'].default_value = 0.55
    t = m.node_tree.nodes.new('ShaderNodeTexImage')
    t.image = bpy.data.images.load(os.path.abspath(picture))
    m.node_tree.links.new(t.outputs['Color'], shader.inputs['Base Color'])
    body.data.materials.append(m)
    uv = body.data.uv_layers.active.data
    count = 0
    for f in body.data.polygons:
        if isl[f.vertices[0]] == head and f.normal.y < -0.28 and f.center.z > FACE_LOW:
            f.material_index = len(body.data.materials) - 1
            count += 1
            for i in f.loop_indices:
                c = body.data.vertices[body.data.loops[i].vertex_index].co
                uv[i].uv = (c.x / WINDOW + 0.5, (c.z - CENTER) / WINDOW + 0.5)
    print('FACE граней', count)


def nearest(points, ask, n):
    """Расстояния и номера n ближайших точек."""
    tree = KDTree(len(points))
    for i, p in enumerate(points):
        tree.insert(p, i)
    tree.balance()
    found = [tree.find_n(q, n) for q in ask]
    return np.array([[f[2] for f in row] for row in found]), np.array([[f[1] for f in row] for row in found])


def repaint(tree, image, pixels, path):
    """Правленая картинка — новым файлом: выгрузка берёт файл, а не правки в памяти."""
    image.pixels.foreach_set(pixels.ravel())
    image.update()
    image.filepath_raw, image.file_format = os.path.abspath(path), 'JPEG' if path.endswith('jpg') else 'PNG'
    image.save(quality=94)
    fresh = bpy.data.images.load(os.path.abspath(path))
    fresh.colorspace_settings.name = image.colorspace_settings.name
    for n in tree.nodes:
        if n.type == 'TEX_IMAGE' and n.image == image:
            n.image = fresh
    bpy.data.images.remove(image)


def clean_cheeks(body, isl, head, folder):
    """Кожа вокруг снимка «спереди» осталась на карте Tripo: на боках щёк — земля и нарисованные пряди, по краю — зубцы из треугольников.
    Щёки — ровный цвет соседней чистой кожи; остальной край (нос, челюсть, шея) плавно переходит в цвет снимка."""
    me = body.data
    uv = me.uv_layers.active.data
    images, pixels = {}, {}
    for k, m in enumerate(me.materials[:2]):
        shader = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
        images[k] = shader.inputs['Base Color'].links[0].from_node.image
        w, h = images[k].size
        a = np.empty(w * h * 4, np.float32)
        images[k].pixels.foreach_get(a)
        pixels[k] = a.reshape(h, w, 4)
    me.calc_loop_triangles()
    spots, colors, own = [], [], []
    for t in me.loop_triangles:
        if isl[t.vertices[0]] != head:
            continue
        p = np.array([me.vertices[i].co for i in t.vertices])
        c = p.mean(0)
        if not (0.825 < c[2] < 0.965 and c[1] < 0.03):
            continue
        k = t.material_index
        h, w = pixels[k].shape[:2]
        q = np.array([uv[i].uv for i in t.loops]) * (w, h) - 0.5
        lo, hi = np.floor(q.min(0)).astype(int) - 1, np.ceil(q.max(0)).astype(int) + 2
        x, y = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
        e1, e2 = q[1] - q[0], q[2] - q[0]
        area = e1[0] * e2[1] - e1[1] * e2[0]
        if abs(area) < 1e-6:
            continue
        dx, dy = x - q[0, 0], y - q[0, 1]
        u, v = (dx * e2[1] - dy * e2[0]) / area, (dy * e1[0] - dx * e1[1]) / area
        slack = 1.5 / max(np.sqrt(abs(area)), 1.5)                                # запас за край куска развёртки: шов не просвечивает
        ok = (u > -slack) & (v > -slack) & (u + v < 1 + slack) & (x >= 0) & (x < w) & (y >= 0) & (y < h)
        x, y, u, v = x[ok], y[ok], u[ok], v[ok]
        spots.append(p[0] + u[:, None] * (p[1] - p[0]) + v[:, None] * (p[2] - p[0]))
        colors.append(pixels[k][y, x, :3])
        own.append(np.stack([np.full(len(x), k), y, x], 1))
    spots, colors, own = map(np.concatenate, (spots, colors, own))
    light = colors @ (0.3, 0.59, 0.11)
    x, y, z = spots.T
    cheek = smooth(-y, 0.004, 0.012) * smooth(z, 0.866, 0.876) * (1 - smooth(z, 0.928, 0.942)) * smooth(np.abs(x), 0.02, 0.03)
    photo = own[:, 0] == 1
    take = photo & (np.abs(x) < 0.03)
    for side in (x > 0, x <= 0):                                                    # сбоку под волосами на снимке тоже тёмные пряди — их не брать
        near = side & photo & (np.abs(x) >= 0.03)
        take |= near & (light > np.percentile(light[near], 25))
        rest = side & ~photo & (cheek == 0) & (np.abs(x) > 0.02) & (z < 0.9) & (y > -0.02)
        take |= rest & (light > np.percentile(light[rest], 45)) & (y > -0.006)
    rng = np.random.default_rng(1)
    src = np.flatnonzero(take)
    src = rng.choice(src, min(len(src), 50000), replace=False)
    todo = np.flatnonzero(~photo)
    far = nearest(spots[photo][::3], spots[todo], 1)[0][:, 0]
    edge = np.maximum(cheek[todo], 1 - smooth(far, 0.002, 0.011))
    keep = edge > 0.003
    todo, edge = todo[keep], edge[keep]
    d, at = nearest(spots[src], spots[todo], 40)
    g = 1 / (d ** 2 + 0.0012 ** 2)
    flat = (g[..., None] * colors[src][at]).sum(1) / g.sum(1, keepdims=True)
    pixels[0][own[todo, 1], own[todo, 2], :3] = colors[todo] + (flat - colors[todo]) * edge[:, None]
    tree = me.materials[0].node_tree
    shader = next(n for n in tree.nodes if n.type == 'BSDF_PRINCIPLED')
    repaint(tree, images[0], pixels[0], os.path.join(folder, 'cloth.jpg'))
    # рельеф и блеск земли — туда же: ровная кожа, как у материала face
    relief = shader.inputs['Normal'].links[0].from_node.inputs['Color'].links[0].from_node.image
    gloss = shader.inputs['Roughness'].links[0].from_node.inputs[0].links[0].from_node.image
    y, x = own[todo, 1] / pixels[0].shape[0], own[todo, 2] / pixels[0].shape[1]
    for image, name, value in ((relief, 'relief.png', (0.5, 0.5, 1)), (gloss, 'gloss_rough.png', (1, 0.55, 0))):
        w, h = image.size
        a = np.empty(w * h * 4, np.float32)
        image.pixels.foreach_get(a)
        a = a.reshape(h, w, 4)
        at = (y * h).astype(int), (x * w).astype(int)
        a[at[0], at[1], :3] += (np.array(value) - a[at[0], at[1], :3]) * edge[:, None]
        repaint(tree, image, a, os.path.join(folder, name))
    print('CHEEKS точек', len(todo), 'образцов', len(src))


def even_skin(body, isl, head):
    """Мелкие бугры кожи — долой: сглаживание без усадки (вперёд-назад). Глаза, губы, ноздри и уши остаются резкими."""
    me = body.data
    spot, same = {}, {}
    for v in me.vertices:
        if isl[v.index] == head:
            same[v.index] = spot.setdefault(tuple(round(c, 5) for c in v.co), len(spot))
    p = np.array(list(spot))
    links = {(same[a], same[c]) for e in me.edges if e.vertices[0] in same for a, c in (e.vertices, reversed(e.vertices)) if same[a] != same[c]}
    a, c = np.array(sorted(links)).T
    count = np.maximum(np.bincount(a, minlength=len(p)), 1)[:, None]
    x, y, z = p.T
    eye = np.hypot((np.abs(x) - 0.0185) / 1.3, z - 0.9275)
    lips = np.hypot(x / 2.2, z - 0.897)
    nostril = np.linalg.norm(p - (0, -0.06, 0.9045), axis=1)
    free = (smooth(eye, 0.008, 0.014) * smooth(lips, 0.008, 0.013) * smooth(nostril, 0.008, 0.014) * smooth(-y, 0.0, 0.01) * smooth(z, 0.84, 0.855))[:, None]
    q = p.copy()
    for step in range(24):
        mean = np.zeros_like(q)
        np.add.at(mean, a, q[c])
        q += (mean / count - q) * free * (0.5 if step % 2 == 0 else -0.52)
    for i, k in same.items():
        me.vertices[i].co = q[k]
    me.update()
    print('SKIN сдвиг до', round(float(np.linalg.norm(q - p, axis=1).max()) * 1680, 2), 'мм')


def even_light(body, isl, head):
    """Кожа головы светится как одна поверхность: нормаль — средняя по всем граням вокруг точки, и через швы развёртки тоже."""
    me = body.data
    total = {}
    key = [tuple(round(c, 5) for c in v.co) for v in me.vertices]
    faces = [f for f in me.polygons if isl[f.vertices[0]] == head]
    for f in faces:
        f.use_smooth = True
        p = [me.vertices[i].co for i in f.vertices]
        for k, i in enumerate(f.vertices):
            a, c = p[k - 1] - p[k], p[(k + 1) % len(p)] - p[k]
            total.setdefault(key[i], []).append((f.normal.copy(), a.angle(c, 0.0)))
    normals = [n.vector.copy() for n in me.corner_normals]
    for f in faces:
        for c, i in zip(f.loop_indices, f.vertices):
            n = sum((m * w for m, w in total[key[i]] if m.dot(f.normal) > 0.1), Vector())     # веки и губы загибаются внутрь: их изнанка не в счёт
            if n.length > 1e-6:
                normals[c] = n.normalized()
    me.normals_split_custom_set(normals)


def fit_apron(pieces, body, under):
    """Фартук — поверх платья другой модели: точка отходит от оси тела ровно настолько, чтобы лежать над платьем; сдвиг сглажен по ткани."""
    bpy.ops.object.select_all(action='DESELECT')
    for o in pieces:
        o.select_set(True)
    bpy.context.view_layer.objects.active = pieces[0]
    bpy.ops.object.join()
    o = pieces[0]
    o.name = o.data.name = 'Apron'
    tree = BVHTree.FromPolygons([v.co for v in body.data.vertices], [tuple(f.vertices) for f in body.data.polygons if under[f.vertices[0]]])
    p = np.array([v.co for v in o.data.vertices])
    isl = islands(o.data)
    sheet = np.isin(isl, [i for i in np.unique(isl) if (isl == i).sum() > 400])
    axis = np.stack([np.zeros(len(p)), np.full(len(p), 0.005), p[:, 2]], 1)
    way = p - axis
    far = np.linalg.norm(way, axis=1)
    way /= np.maximum(far, 1e-6)[:, None]
    need, tuck = np.zeros(len(p)), np.zeros(len(p))
    for i in range(len(p)):
        if p[i, 2] > 0.765:                                                     # лямки через плечо: над тканью сверху
            continue
        hit = tree.ray_cast(Vector(axis[i] + way[i] * 0.4), Vector(-way[i]), 0.4)
        if hit[0]:
            cloth = (Vector(hit[0]) - Vector(axis[i])).length
            need[i] = max(0.0, cloth + 0.0045 - far[i])
            belt = 1 - smooth(np.array(abs(p[i, 2] - 0.643)), 0.014, 0.024)          # на поясе кожа прижата: сверху лежит ремень
            tuck[i] = belt * (cloth + 0.0012 - far[i])
    near = [[] for _ in p]
    for e in o.data.edges:
        a, b = e.vertices
        near[a].append(b)
        near[b].append(a)
    twin = {}
    for i, q in enumerate(p):
        twin.setdefault(tuple(q.round(5)), []).append(i)
    move = need.copy()
    for _ in range(25):
        move = np.maximum(need, np.array([np.mean(move[n]) if n else move[i] for i, n in enumerate(near)]))
        for group in twin.values():
            move[group] = move[group].max()
    hold = 1 - smooth(np.abs(p[:, 2] - 0.643), 0.014, 0.024)
    p += way * (move * (1 - hold) + tuck)[:, None]
    # лямки на плечах — вверх по нормали к ближайшему месту платья
    for i in np.flatnonzero(p[:, 2] > 0.765):
        at, normal, _, _ = tree.find_nearest(Vector(p[i]))
        gap = (Vector(p[i]) - at).dot(normal)
        if gap < 0.003:
            p[i] += np.array(normal) * (0.003 - gap)
    o.data.vertices.foreach_set('co', p.ravel())
    o.data.update()
    print('APRON точек', len(p), 'сдвинуто до', round(float(move.max()), 3), 'лист', int(sheet.sum()))
    return o


def lift_pouch(body, apron, pouch):
    """Мешочек висит поверх фартука: весь кусок отходит вперёд, пока задняя стенка не выйдет из кожи."""
    tree = BVHTree.FromPolygons([v.co for v in apron.data.vertices], [tuple(f.vertices) for f in apron.data.polygons])
    gone = 0.0
    low = [v for v, k in zip(body.data.vertices, pouch) if k and v.co.z < 0.6]
    back = sorted(low, key=lambda v: -v.co.y)[:len(low) // 5]
    for v in back:
        hit = tree.ray_cast(Vector((v.co.x, -0.4, v.co.z)), Vector((0, 1, 0)))
        if hit[0]:
            gone = max(gone, v.co.y - hit[0].y)
    gone = min(gone, 0.02)
    for v, k in zip(body.data.vertices, pouch):
        if k:
            v.co.y -= gone * (1 - min(1.0, max(0.0, (v.co.z - 0.6) / 0.04)))
    print('POUCH вперёд на', round(gone, 4))


def skeleton():
    arm = bpy.data.objects.new('Armature', bpy.data.armatures.new('Armature'))
    bpy.context.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='EDIT')
    E = arm.data.edit_bones

    def bone(name, head, tail, parent, prefix='mixamorig:'):
        b = E.new(prefix + name)
        b.head, b.tail = head, tail
        b.parent = E.get(parent if parent is None or parent.startswith('Skirt') else 'mixamorig:' + parent) if parent else None
        return b
    for k, (name, at) in enumerate(MID):
        top = MID[k + 1][1] if k + 1 < len(MID) else (0, 0.008, 1.05)
        bone(name, at, top, MID[k - 1][0] if k else None)
    for side, m in (('Left', 1), ('Right', -1)):
        def at(key):
            x, y, z = slim(L[key])[0]
            return (x * m, y, z)
        for names, parent in ((('Shoulder', 'Arm', 'ForeArm', 'Hand'), 'Spine2'), (('UpLeg', 'Leg', 'Foot', 'ToeBase', 'Toe_End'), 'Hips')):
            for k, n in enumerate(names):
                if k + 1 < len(names):
                    tail = at(names[k + 1])
                else:
                    x, y, z = at(n)
                    tail = (x + 0.03 * m, y, z) if n == 'Hand' else (x, y - 0.02, z)
                bone(side + n, at(n), tail, parent if k == 0 else side + names[k - 1])
        for f, (a, b) in FINGERS.items():
            a, b = (Vector((q[0] * m, *q[1:])) for q in slim([a, b]))
            spots = [a.lerp(b, t) for t in JOINTS] + [a.lerp(b, 1.15)]
            for k in range(4):
                bone(f'{side}Hand{f}{k + 1}', spots[k], spots[k + 1], f'{side}Hand' if k == 0 else f'{side}Hand{f}{k}')
    return arm, E, bone


def skirt_bones(bone, p_skirt):
    """Восемь цепочек по кругу, от пояса к кайме, на поверхности подола."""
    levels = (WAIST, 0.47, 0.33, HEM)
    for i in range(CHAINS):
        a = 2 * math.pi * i / CHAINS
        d = np.array([math.sin(a), -math.cos(a)])
        spots = []
        for z in levels:
            q = p_skirt[np.abs(p_skirt[:, 2] - max(z, HEM + 0.012)) < 0.02][:, :2] - [0, 0.0]
            k = q @ d / np.maximum(np.linalg.norm(q, axis=1), 1e-6)
            r = np.linalg.norm(q[k > 0.94], axis=1)
            spots.append((d[0] * (r.mean() if len(r) else 0.08), d[1] * (r.mean() if len(r) else 0.08), z))
        for k in range(3):
            bone(f'Skirt_{i}_{k}', spots[k], spots[k + 1], 'Hips' if k == 0 else f'Skirt_{i}_{k - 1}', '')


def weights(p, kind):
    """kind: body, legs, boots, skirt, head, pouch -> {кость: веса}."""
    n = len(p)
    w = {}

    def add(name, v):
        w[name] = w.get(name, np.zeros(n)) + v
    x, y, z = p.T
    ax = np.abs(x)
    side = smooth(x, -0.014, 0.014)
    if kind == 'pouch':
        add('Hips', np.ones(n))
        return w
    if kind == 'head':
        k = smooth(z, 0.845, 0.875)
        c = smooth(z, 0.795, 0.825)
        add('Head', k)
        add('Neck', (1 - k) * c)
        add('Spine2', (1 - k) * (1 - c))
        return w
    if kind in ('legs', 'boots'):
        for s, v in (('Left', side), ('Right', 1 - side)):
            thigh = smooth(-z, -0.56, -0.47) if kind == 'legs' else np.ones(n)
            knee = smooth(-z, -0.315, -0.25)
            foot = smooth(-z, -0.085, -0.045)
            toe = smooth(-y, 0.035, 0.065) * smooth(-z, -0.07, -0.05)
            add(s + 'UpLeg', v * thigh * (1 - knee))
            add(s + 'Leg', v * thigh * knee * (1 - foot))
            add(s + 'Foot', v * thigh * knee * foot * (1 - toe))
            add(s + 'ToeBase', v * thigh * knee * foot * toe)
            add('Hips', v * (1 - thigh))
        return w
    if kind == 'skirt':
        a = np.arctan2(x, -y) % (2 * math.pi) / (2 * math.pi) * CHAINS
        i = np.floor(a).astype(int) % CHAINS
        f = a - np.floor(a)
        f = f * f * (3 - 2 * f)
        down = np.clip((WAIST - z) / (WAIST - HEM), 0, 1) * 3 - 0.5                  # середины звеньев — 0, 1, 2
        hips = smooth(-z, -WAIST, -(WAIST - 0.07))
        for c in range(CHAINS):
            at = np.where(i == c, 1 - f, 0) + np.where((i + 1) % CHAINS == c, f, 0)
            for k in range(3):
                add(f'Skirt_{c}_{k}', hips * at * np.clip(1 - np.abs(np.clip(down, 0, 2) - k), 0, 1))
        add('Hips', 1 - hips)
        return w
    # платье, рукава, кисти, пелерина, ремень, лямки
    arm = smooth(ax, 0.075, 0.125) * smooth(z, 0.66, 0.715)
    if kind == 'cape':                                                               # пелерина лежит на плечах: за рукой идёт только край
        arm = 0.75 * smooth(ax, 0.07, 0.15)
    fore, hand = smooth(ax, 0.2, 0.256), smooth(ax, 0.345, 0.372)
    for s, v in (('Left', x > 0), ('Right', x <= 0)):
        v = v.astype(float) * arm
        add(s + 'Arm', v * (1 - fore))
        add(s + 'ForeArm', v * fore * (1 - hand))
        m = 1 if s == 'Left' else -1
        own = v * fore * hand
        q = np.stack([x * m, y, z], 1)
        best, name = np.full(n, 9.0), np.full(n, -1)
        along = np.zeros(n)
        for k, (a, b) in enumerate(FINGERS.values()):
            a, b = np.array(a), np.array(b)
            d = b - a
            t = np.clip((q - a) @ d / (d @ d), 0, 1)
            r = np.linalg.norm(q - a - t[:, None] * d, axis=1)
            near = r < best
            best, name, along = np.where(near, r, best), np.where(near, k, name), np.where(near, (q - a) @ d / (d @ d), along)
        for k, f in enumerate(FINGERS):
            u = own * (name == k)
            g = [smooth(along, j - 0.13, j + 0.13) for j in JOINTS[:3]]
            add(s + 'Hand', u * (1 - g[0]))
            add(f'{s}Hand{f}1', u * g[0] * (1 - g[1]))
            add(f'{s}Hand{f}2', u * g[0] * g[1] * (1 - g[2]))
            add(f'{s}Hand{f}3', u * g[0] * g[1] * g[2])
    rest = 1 - arm
    clav = rest * smooth(ax, 0.03, 0.09) * smooth(z, 0.73, 0.775) * 0.6
    add('LeftShoulder', clav * (x > 0))
    add('RightShoulder', clav * (x <= 0))
    rest = rest - clav
    s0, s1, s2, nk = (smooth(z, a, b) for a, b in ((0.565, 0.615), (0.625, 0.675), (0.685, 0.745), (0.82, 0.85)))
    add('Hips', rest * (1 - s0))
    add('Spine', rest * s0 * (1 - s1))
    add('Spine1', rest * s0 * s1 * (1 - s2))
    add('Spine2', rest * s0 * s1 * s2 * (1 - nk))
    add('Neck', rest * s0 * s1 * s2 * nk)
    return w


def skin(o, arm, kinds, p=None):
    if p is None:
        p = np.array([v.co for v in o.data.vertices])
    total = {}
    for kind in set(kinds):
        at = np.flatnonzero(kinds == kind)
        for name, v in weights(p[at], kind).items():
            full = name if name.startswith('Skirt') else 'mixamorig:' + name
            total.setdefault(full, np.zeros(len(p)))[at] += v
    names = list(total)
    m = np.stack([total[n] for n in names], 1)
    low = np.sort(m, axis=1)[:, -4][:, None]
    m = np.where(m >= low, m, 0)
    m /= m.sum(1, keepdims=True)
    for j, n in enumerate(names):
        g = o.vertex_groups.new(name=n)
        for i in np.flatnonzero(m[:, j] > 0.004):
            g.add([int(i)], float(m[i, j]), 'REPLACE')
    o.parent = arm
    o.modifiers.new('Armature', 'ARMATURE').object = arm


def build(folder, out):
    body = load(os.path.join(SRC, 'plain.glb'))[0]
    body.name = body.data.name = 'Body'
    body.data.materials[0].name = 'cloth'
    p, isl, head, legs, skirt = parts(body)                                          # куски и веса — по исходному месту, до похудения
    face_material(body, isl, head, os.path.join(folder, 'face.png'))
    clean_cheeks(body, isl, head, folder)
    kinds = np.full(len(p), 'body', object)
    for i in np.unique(isl):
        q = p[isl == i]
        lo, hi = q.min(0), q.max(0)
        if i == skirt:
            k = 'skirt'
        elif i == legs:
            k = 'legs'
        elif hi[2] < 0.25:
            k = 'boots'
        elif i == head or lo[2] > 0.86:
            k = 'head'
        elif lo[0] > 0.02 and lo[2] > 0.5 and hi[2] < 0.66 and hi[1] < 0.02 and lo[1] < -0.06:
            k = 'pouch'
        elif lo[2] > 0.62 and hi[2] < 0.665:
            k = 'belt'
        elif lo[0] < -0.14 and hi[0] > 0.14 and lo[2] > 0.72:
            k = 'cape'
        elif hi[2] < 0.645 and lo[2] < 0.5:
            k = 'skirt'
        else:
            k = 'body'
        kinds[isl == i] = k
        if len(q) > 250 or k == 'pouch':
            print('PART', k, len(q), lo.round(3), hi.round(3))
    want = {f'tripo_part_{i}' for i in APRON}
    pieces = load(os.path.join(SRC, 'apron.glb'))
    for o in [o for o in pieces if o.name not in want]:
        pieces.remove(o)
        bpy.data.objects.remove(o)
    reshape(body)
    for o in pieces:
        reshape(o)
    even_skin(body, isl, head)
    even_light(body, isl, head)
    for v, k in zip(body.data.vertices, kinds):                                      # бёдра под подолом тоньше: на широком шаге не протыкают ткань
        if k == 'legs':
            side = 1 if v.co.x > 0 else -1
            thin = 0.3 * float(smooth(np.array(v.co.z), 0.27, 0.34))
            v.co.x += (side * np.interp(v.co.z, (0.28, 0.5), (0.062, 0.042)) - v.co.x) * thin
            v.co.y += (0.002 - v.co.y) * thin
    apron = fit_apron(pieces, body, np.isin(kinds, ('body', 'skirt', 'cape')))
    lift_pouch(body, apron, kinds == 'pouch')
    q = np.array([v.co for v in apron.data.vertices])
    ak = np.where(q[:, 2] < WAIST, 'skirt', 'body').astype(object)
    arm, _, bone = skeleton()
    skirt_bones(bone, slim(p[isl == skirt]))
    bpy.ops.object.mode_set(mode='OBJECT')
    skin(body, arm, kinds, p)
    skin(apron, arm, ak)
    for im in bpy.data.images:
        if im.size[0] > 1024 and 'rough' in im.name:
            im.scale(1024, 1024)
    bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_yup=True, export_skins=True, export_image_format='AUTO')
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(folder, 'herbalist.blend'))
    print('DONE', os.path.getsize(out) // 1024, 'КБ, костей', len(arm.data.bones))


args = sys.argv[sys.argv.index('--') + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
shots(args[1]) if args[0] == 'shots' else build(args[1], args[2])
