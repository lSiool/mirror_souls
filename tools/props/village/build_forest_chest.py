r"""Лесной сундук (§8.9): доски и колючки — модель автора (Tripo), застёжка с кристаллом — с прежней нашей модели.

  "$MS_BLENDER" -b --factory-startup --python tools/props/village/build_forest_chest.py -- <tripo.glb> <наш TRELLIS.glb> assets/props/village/prop_chest_forest.glb 1.25

Исходники: models_src/chest_forest_tripo.glb и ComfyUI/output/3d/prop_chest_forest_00001.glb (папка — MS_AI_ROOT).
У Tripo застёжка, бусины и кристалл — отдельные куски: они сняты, доски под ними целые; сняты и две лишние пластины внутри.
Наша застёжка вырезана по силуэту: светлый металл и кристалл внутри него; край уходит в доски. Крышка и корпус — Lid и Base,
как у split_chest.py: разрез — по шву крышки, бусины остаются на крышке, кристалл — на корпусе.
"""
import math
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

args = sys.argv[sys.argv.index('--') + 1:]
SOURCE, OURS, OUT = args[:3]
HEIGHT = 0.9
WIDTH = float(args[3]) if len(args) > 3 else None       # в игре — 1.25, как у соседних сундуков; None — пропорции модели автора
OLD_SIZE = (1.35, 0.75, 0.9)                            # наша прежняя в игре (sizes.json): форма застёжки — оттуда
CLASP = Vector((-0.02, -0.30, 0.49))                    # где у Tripo стоит застёжка, доли высоты: середина пластины
PROUD = 0.006                                           # м: край пластины над доской
LIFT = 0.012                                            # м: бусины — целиком на крышке
SEAM = 0.481 / 0.824                                    # шов крышки, доля высоты
WOOD_ROUGH = 0.7
BARK = ((0.38, (0.022, 0.015, 0.011)), (0.47, (0.085, 0.06, 0.043)), (0.54, (0.17, 0.13, 0.098)), (0.63, (0.31, 0.26, 0.21)))
LICHEN, TIP = (0.13, 0.145, 0.065), (0.36, 0.29, 0.22)          # цвета — в линейном свете
WOOD = np.array([0.14, 0.14, 0.14])


def load(path, name):
    old = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in old]
    o = next(o for o in new if o.type == 'MESH')
    turn = o.matrix_world.copy()
    o.parent, o.matrix_world, o.name = None, Matrix(), name
    o.data.transform(turn)
    for x in new:
        if x is not o:
            bpy.data.objects.remove(x)
    return o


def coords(me):
    a = np.empty(len(me.vertices) * 3)
    me.vertices.foreach_get('co', a)
    return a.reshape(-1, 3)


def put(me, a):
    me.vertices.foreach_set('co', a.ravel())
    me.update()


def picture(me, slot):
    """Картинка, подключённая к входу материала (color — первая, что ведёт в цвет)."""
    tree = me.materials[0].node_tree
    images = [n.image for n in tree.nodes if n.type == 'TEX_IMAGE']
    direct = [x.from_node.image for x in tree.links if x.from_node.type == 'TEX_IMAGE' and x.to_socket.name == slot]
    return direct[0] if direct else images[0]


def sample(me, img):
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)[:, :, :3]
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers[0].data.foreach_get('uv', uv)
    uv = uv.reshape(-1, 3, 2).mean(1)
    return px[np.clip((uv[:, 1] * h).astype(int), 0, h - 1), np.clip((uv[:, 0] * w).astype(int), 0, w - 1)]


def straighten(me):
    """Tripo ставит вещь углом: повернуть по боковым стенкам, передом к -Y."""
    n = np.array([p.normal[:] for p in me.polygons])
    area = np.array([p.area for p in me.polygons])
    wall = abs(n[:, 2]) < 0.2
    a, w = np.degrees(np.arctan2(n[wall, 1], n[wall, 0])) % 90, area[wall]
    near = (a > 24) & (a < 40)
    for _ in range(20):
        yaw = np.average(a[near], weights=w[near])
        near = abs(a - yaw) < 2.5
    me.transform(Matrix.Rotation(math.radians(-yaw), 4, 'Z'))
    print('поворот', round(float(yaw), 1))


def pieces(me):
    """Куски сетки (швы развёртки не считаются): номера граней, от большого к малому."""
    key = lambda i: tuple(round(c, 5) for c in me.vertices[i].co)
    up = {}

    def root(x):
        while up[x] != x:
            up[x] = up[up[x]]
            x = up[x]
        return x
    for p in me.polygons:
        ks = [key(i) for i in p.vertices]
        for k in ks:
            up.setdefault(k, k)
        for k in ks[1:]:
            up[root(ks[0])] = root(k)
    groups = {}
    for p in me.polygons:
        groups.setdefault(root(key(p.vertices[0])), []).append(p.index)
    return sorted(groups.values(), key=len, reverse=True)


def keep(o, faces):
    bm = bmesh.new()
    bm.from_mesh(o.data)
    bm.faces.ensure_lookup_table()
    chosen = set(faces)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.index not in chosen], context='FACES')
    bm.to_mesh(o.data)
    bm.free()


def grow(mask, n):
    for _ in range(n):
        m = mask.copy()
        m[1:] |= mask[:-1]
        m[:-1] |= mask[1:]
        m[:, 1:] |= mask[:, :-1]
        m[:, :-1] |= mask[:, 1:]
        mask = m
    return mask


def flood(seed, free):
    while True:
        more = grow(seed, 1) & free
        if (more == seed).all():
            return seed
        seed = more


def cut_clasp(o):
    """Наша застёжка: лучами спереди — что металл, что кристалл; силуэт без дыр; грани внутри него."""
    me = o.data
    a = coords(me)
    lo, hi = a.min(0), a.max(0)
    put(me, (a - np.array([(lo[0] + hi[0]) / 2, (lo[1] + hi[1]) / 2, lo[2]])) * np.array(OLD_SIZE) / (hi - lo))
    a = coords(me)
    colour = sample(me, picture(me, 'Base Color'))
    light, chroma = colour.mean(1), colour.max(1) - colour.min(1)
    metal = (light > 0.3) & (chroma < 0.12)
    tree = BVHTree.FromPolygons(a.tolist(), [p.vertices[:] for p in me.polygons])
    step, x0, z0, nx, nz = 0.0015, -0.24, 0.2, 320, 320
    seen = np.full((nz, nx), -1)
    for j in range(nz):
        for i in range(nx):
            hit = tree.ray_cast(Vector((x0 + i * step, -2, z0 + j * step)), Vector((0, 1, 0)))
            if hit[0]:
                seen[j, i] = hit[2]
    bright = grow(metal[seen] & (seen >= 0), 2)
    middle = np.zeros_like(bright)
    middle[int((0.53 - z0) / step) - 4:int((0.53 - z0) / step) + 4, int(-x0 / step) - 20:int(-x0 / step) + 20] = True
    ring = flood(middle & bright, bright)
    edge = np.zeros_like(ring)
    edge[0] = edge[-1] = edge[:, 0] = edge[:, -1] = True
    shape = grow(~flood(edge & ~ring, ~ring), 1)
    shape = ~grow(~shape, 2)
    c = a[np.array([p.vertices[:] for p in me.polygons])].mean(1)
    i, j = np.round((c[:, 0] - x0) / step).astype(int), np.round((c[:, 2] - z0) / step).astype(int)
    inside = (i >= 0) & (i < nx) & (j >= 0) & (j < nz) & (c[:, 1] < -0.2)
    chosen = np.zeros(len(c), bool)
    chosen[inside] = shape[j[inside], i[inside]]
    wide = grow(shape, 2)                               # грань доски, что торчит за силуэт, — не наша
    for q in np.flatnonzero(chosen):
        v = a[list(me.polygons[q].vertices)]
        vi, vj = np.round((v[:, 0] - x0) / step).astype(int), np.round((v[:, 2] - z0) / step).astype(int)
        chosen[q] = wide[np.clip(vj, 0, nz - 1), np.clip(vi, 0, nx - 1)].all()
    blue = chosen & (c[:, 2] < 0.5) & (colour[:, 1:].max(1) - colour[:, 0] > 0.015)        # у металла красного не меньше
    for p in me.polygons:
        p.material_index = int(blue[p.index])
    keep(o, np.flatnonzero(chosen))
    a = coords(me)
    print('застёжка: граней', int(chosen.sum()), 'кристалл', int(blue.sum()), a.min(0).round(3), a.max(0).round(3))


def lay(c, wall):
    """Застёжка ложится на чужие доски: на каждой высоте — свой сдвиг вперёд, чтобы пластина лежала поверх; рельеф цел."""
    rows = np.linspace(c[:, 2].min(), c[:, 2].max(), 40)
    need = np.full(len(rows), -9.0)
    for v in c:
        hit = wall.ray_cast(Vector((v[0], -2, v[2])), Vector((0, 1, 0)))[0]
        if hit:
            q = int(round((v[2] - rows[0]) / (rows[1] - rows[0])))
            need[q] = max(need[q], v[1] - hit.y + PROUD)
    need = np.array([need[max(0, q - 3):q + 4].max() for q in range(len(rows))])
    flat = rows < SEAM * HEIGHT - 0.05                  # кристалл и его оправа — плоские, одним сдвигом
    need[flat] = need[flat].max()
    for _ in range(4):
        need = np.convolve(np.pad(need, 2, 'edge'), np.ones(5) / 5, 'valid')
    print('сдвиг вперёд, м:', need.min().round(3), need.max().round(3))
    return -np.interp(c[:, 2], rows, need)


def sink(me, deep):
    """Открытый край — назад, в доски: щели не видно ни спереди, ни сбоку."""
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    rim = [e for e in bm.edges if e.is_boundary]
    made = bmesh.ops.extrude_edge_only(bm, edges=rim)['geom']
    for v in made:
        if isinstance(v, bmesh.types.BMVert):
            v.co.y += deep
        elif isinstance(v, bmesh.types.BMFace):
            v.material_index = 2                        # торец — тёмное железо
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()


def plain(name, colour, rough, metal=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    s = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    s.inputs['Base Color'].default_value = (*colour, 1)
    s.inputs['Roughness'].default_value, s.inputs['Metallic'].default_value = rough, metal
    return m, s


def own_texture(o, size, tone, shine):
    """Рисунок застёжки — на свою маленькую картинку; металл светлеет до тона колючек, кристалл — в shine раз."""
    me = o.data
    source = picture(me, 'Base Color')
    old = me.uv_layers[0]
    old.name = 'old'
    new = me.uv_layers.new(name='UVMap')
    me.uv_layers.active = new
    bpy.ops.object.select_all(action='DESELECT')
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=1.1, island_margin=0.01)
    bpy.ops.object.mode_set(mode='OBJECT')
    img = bpy.data.images.new('clasp', size, size)
    now = sample(me, source).mean(1)
    kind = np.array([p.material_index for p in me.polygons])
    gain = (tone / float(np.median(now[(kind == 0) & (now > 0.3)]))) ** 2.2             # картинка — sRGB, свет — линейный
    print('тон металла x%.2f' % gain)
    mats = []
    for name, rough, metal, power in (('clasp', 0.42, 0.95, gain), ('crystal', 0.35, 0.0, shine)):
        m, s = plain(name, (1, 1, 1), rough, metal)
        t = m.node_tree
        uv, tex, glow, to = (t.nodes.new(k) for k in ('ShaderNodeUVMap', 'ShaderNodeTexImage', 'ShaderNodeEmission', 'ShaderNodeTexImage'))
        uv.uv_map, tex.image, to.image = 'old', source, img
        t.links.new(uv.outputs[0], tex.inputs[0])
        t.links.new(tex.outputs[0], glow.inputs[0])
        glow.inputs['Strength'].default_value = power
        out = next(n for n in t.nodes if n.type == 'OUTPUT_MATERIAL')
        t.links.new(glow.outputs[0], out.inputs[0])
        t.nodes.active = to
        mats.append((m, s, out, to))
    me.materials.clear()
    for m, *_ in mats:
        me.materials.append(m)
    me.materials.append(plain('clasp_side', (0.03, 0.028, 0.026), 0.6, 0.5)[0])
    me.polygons.foreach_set('material_index', kind)
    sc = bpy.context.scene
    sc.render.engine, sc.cycles.device, sc.cycles.samples = 'CYCLES', 'CPU', 4
    sc.render.bake.margin = 8
    bpy.ops.object.bake(type='EMIT')
    for m, s, out, to in mats:
        m.node_tree.links.new(s.outputs[0], out.inputs[0])
        m.node_tree.links.new(to.outputs[0], s.inputs['Base Color'])
    me.uv_layers.remove(me.uv_layers['old'])
    img.pack()


def wipe(me, faces):
    """Под снятой застёжкой на досках осталась её картинка: светлое и голубое — в цвет доски."""
    img = picture(me, 'Base Color')
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers[0].data.foreach_get('uv', uv)
    uv = uv.reshape(-1, 3, 2) * (w, h)
    done = 0
    for f in faces:
        q = uv[f]
        x0, y0 = np.maximum(np.floor(q.min(0)).astype(int) - 2, 0)
        x1, y1 = np.minimum(np.ceil(q.max(0)).astype(int) + 3, (w, h))
        x, y = np.meshgrid(np.arange(x0, x1) + 0.5, np.arange(y0, y1) + 0.5)
        d = (q[1, 1] - q[2, 1]) * (q[0, 0] - q[2, 0]) + (q[2, 0] - q[1, 0]) * (q[0, 1] - q[2, 1])
        if abs(d) < 1e-9:
            continue
        u = ((q[1, 1] - q[2, 1]) * (x - q[2, 0]) + (q[2, 0] - q[1, 0]) * (y - q[2, 1])) / d
        v = ((q[2, 1] - q[0, 1]) * (x - q[2, 0]) + (q[0, 0] - q[2, 0]) * (y - q[2, 1])) / d
        edge = 2 * np.hypot(*(q.max(0) - q.min(0))) / abs(d)
        part = px[y0:y1, x0:x1]
        old = (u > -edge) & (v > -edge) & (u + v < 1 + edge) & ((part[:, :, :3].mean(2) > 0.26) | (part[:, :, 2] - part[:, :, 0] > 0.05))
        part[old, :3] = WOOD * (0.85 + 0.3 * np.random.default_rng(f).random((int(old.sum()), 1)))
        done += int(old.sum())
    img.pixels = px.ravel()
    img.pack()
    print('закрашено точек', done)


def ramp(tree, stops):
    n = tree.nodes.new('ShaderNodeValToRGB')
    n.color_ramp.elements[0].position, n.color_ramp.elements[1].position = stops[0][0], stops[-1][0]
    for at, _ in stops[1:-1]:
        n.color_ramp.elements.new(at)
    for e, (_, colour) in zip(n.color_ramp.elements, stops):
        e.color = (*colour, 1)
    return n


def bark(o, faces):
    """Колючки — сухое дерево (автор, 2027-01-01): у Tripo они полированный металл. Кора пишется в те же картинки."""
    me = o.data
    colour, rough = picture(me, 'Base Color'), None
    tree = me.materials[0].node_tree
    split = next(x for x in tree.links if x.to_socket.name == 'Roughness').from_node
    rough = next(x for x in tree.links if x.to_node == split).from_node.image
    twig = bpy.data.objects.new('Twig', me.copy())
    bpy.context.collection.objects.link(twig)
    keep(twig, faces)
    m = bpy.data.materials.new('bark')
    m.use_nodes = True
    n, link = m.node_tree.nodes, m.node_tree.links.new
    where, size = n.new('ShaderNodeTexCoord'), n.new('ShaderNodeMapping')
    size.inputs['Scale'].default_value = (1, 1, 0.22)                        # волокно — вдоль ветки: ветки идут вверх
    link(where.outputs['Object'], size.inputs[0])
    grain, patch, shape = n.new('ShaderNodeTexNoise'), n.new('ShaderNodeTexNoise'), n.new('ShaderNodeNewGeometry')
    for node, scale, detail in ((grain, 70, 10), (patch, 9, 3)):
        node.inputs['Scale'].default_value, node.inputs['Detail'].default_value = scale, detail
        link(size.outputs[0], node.inputs['Vector'])
    wood = ramp(m.node_tree, BARK)
    lichen = ramp(m.node_tree, ((0.56, (0, 0, 0)), (0.68, (0.55, 0.55, 0.55))))
    tip = ramp(m.node_tree, ((0.58, (0, 0, 0)), (0.8, (0.7, 0.7, 0.7))))
    link(grain.outputs[0], wood.inputs[0])
    link(patch.outputs[0], lichen.inputs[0])
    link(shape.outputs['Pointiness'], tip.inputs[0])
    last = wood.outputs[0]
    for mask, tone in ((lichen, LICHEN), (tip, TIP)):
        mix = n.new('ShaderNodeMixRGB')
        link(mask.outputs[0], mix.inputs[0])
        link(last, mix.inputs[1])
        mix.inputs[2].default_value = (*tone, 1)
        last = mix.outputs[0]
    glow, to = n.new('ShaderNodeEmission'), n.new('ShaderNodeTexImage')
    link(glow.outputs[0], next(x for x in n if x.type == 'OUTPUT_MATERIAL').inputs[0])
    twig.data.materials.clear()
    twig.data.materials.append(m)
    n.active = to
    bpy.ops.object.select_all(action='DESELECT')
    twig.select_set(True)
    bpy.context.view_layer.objects.active = twig
    sc = bpy.context.scene
    sc.render.engine, sc.cycles.device, sc.cycles.samples = 'CYCLES', 'CPU', 16
    sc.render.bake.margin, sc.render.bake.use_clear = 2, False
    wired = link(last, glow.inputs[0])
    to.image = colour
    bpy.ops.object.bake(type='EMIT')
    m.node_tree.links.remove(wired)
    glow.inputs[0].default_value = (1.0, 0.86, 0.0, 1)                      # затенение, шероховатость, металл
    to.image = rough
    bpy.ops.object.bake(type='EMIT')
    for img in (colour, rough):
        img.pack()
    bpy.data.objects.remove(twig)
    sc.render.bake.use_clear = True


def wood_rough(me):
    """Доски у Tripo блестят как лак: матовее. Металл колючек — как был."""
    tree = me.materials[0].node_tree
    split = next(x for x in tree.links if x.to_socket.name == 'Roughness').from_node
    img = next(x for x in tree.links if x.to_node == split).from_node.image
    px = np.array(img.pixels[:], dtype=np.float32).reshape(-1, 4)
    k = np.clip((0.5 - px[:, 2]) / 0.4, 0, 1)
    px[:, 1] = px[:, 1] * (1 - k) + np.maximum(px[:, 1], WOOD_ROUGH) * k
    img.pixels = px.ravel()
    img.scale(1024, 1024)
    img.name = 'rough'
    img.pack()


def half(body, clasp, name, lid, z, hinge, box):
    parts = []
    for o in (body, clasp):
        m = o.data.copy()
        bm = bmesh.new()
        bm.from_mesh(m)
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, z), plane_no=(0, 0, 1), clear_outer=not lid, clear_inner=lid)
        if o is body:                                   # тёмная заслонка по срезу, чуть внутри стенок
            level = z + (0.006 if lid else -0.006)
            x0, x1, y0, y1 = box
            ring = [bm.verts.new(c) for c in ((x0, y0, level), (x1, y0, level), (x1, y1, level), (x0, y1, level))]
            bm.faces.new(ring[::-1] if lid else ring).material_index = len(m.materials) - 1
        bm.to_mesh(m)
        bm.free()
        p = bpy.data.objects.new(name, m)
        bpy.context.collection.objects.link(p)
        parts.append(p)
    bpy.ops.object.select_all(action='DESELECT')
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    o = parts[0]
    o.name = name
    if lid:
        o.data.transform(Matrix.Translation(-Vector(hinge)))
        o.location = hinge
    return o


bpy.ops.wm.read_factory_settings(use_empty=True)
body, clasp = load(SOURCE, 'Body'), load(OURS, 'Clasp')
me = body.data
straighten(me)
groups = pieces(me)
a = coords(me)
faces = np.array([p.vertices[:] for p in me.polygons])
boxes = [(a[faces[g]].reshape(-1, 3).min(0), a[faces[g]].reshape(-1, 3).max(0)) for g in groups]
top = a[:, 2].max()
# корпус — кусок во всю глубину и высоту; застёжка — всё, что целиком перед его стенкой вокруг CLASP; лишнее — пластины в пару граней
shell = next(i for i, (lo, hi) in enumerate(boxes) if hi[2] - lo[2] > 0.95 * top and hi[1] - lo[1] > 0.6)
front = lambda lo, hi: lo[0] > -0.14 and hi[0] < 0.12 and hi[1] < -0.22 and lo[2] > 0.23 and hi[2] < 0.6
gone = [i for i, (lo, hi) in enumerate(boxes) if front(lo, hi) or len(groups[i]) < 5]
print('сняты куски:', [(i, len(groups[i])) for i in gone], 'корпус', shell)
trunk = boxes[shell]
mid = a[faces].mean(1)
wipe(me, [f for f in groups[shell] if abs(mid[f][0] + 0.01) < 0.2 and 0.2 < mid[f][2] < 0.62 and mid[f][1] < -0.2])

studs = [i for i, (lo, hi) in enumerate(boxes) if (hi - lo).max() < 0.03]          # заклёпки — металл
BARE = [f for i, g in enumerate(groups) if i not in gone and i != shell and i not in studs for f in g]
bark(body, BARE)
keep(body, [f for i, g in enumerate(groups) if i not in gone for f in g])
k = HEIGHT / top
kx = WIDTH / (trunk[1][0] - trunk[0][0]) if WIDTH else k
scale = np.array([kx, k, k])
shift = np.array([(trunk[0][0] + trunk[1][0]) / 2, (trunk[0][1] + trunk[1][1]) / 2, 0.0])
put(me, (coords(me) - shift) * scale)
lo, hi = (trunk[0] - shift) * scale, (trunk[1] - shift) * scale
print('размер корпуса', (hi - lo).round(2), 'с колючками', (coords(me).max(0) - coords(me).min(0)).round(2))

cut_clasp(clasp)
c = coords(clasp.data)
c[:, 0] += (CLASP.x - shift[0]) * kx - (c[:, 0].min() + c[:, 0].max()) / 2
c[:, 2] += LIFT
c[:, 1] += lay(c, BVHTree.FromPolygons(coords(me).tolist(), [p.vertices[:] for p in me.polygons]))
put(clasp.data, c)
print('застёжка стоит', c.min(0).round(3), c.max(0).round(3))
sink(clasp.data, 0.06)
own_texture(clasp, 512, 0.6, 1.35)
wood_rough(me)
for p in me.polygons:
    p.material_index = 0
me.materials[0].name = 'chest_forest'
me.materials.append(plain('inside', (0.012, 0.009, 0.007), 1.0)[0])
for img in bpy.data.images:
    if img.size[0] == 2048 and img == picture(me, 'Base Color'):
        img.name = 'color'
    elif img.size[0] == 2048:
        img.scale(1024, 1024)
        img.name = 'normal'
        img.pack()

z = SEAM * HEIGHT
ring = coords(me)
ring = ring[(abs(ring[:, 2] - z) < 0.04) & (ring[:, 0] >= lo[0]) & (ring[:, 0] <= hi[0]) & (ring[:, 1] >= lo[1]) & (ring[:, 1] <= hi[1])]
box = (lo[0] + 0.05, hi[0] - 0.05, lo[1] + 0.05, hi[1] - 0.05)
hinge = (0.0, float(hi[1]), z)
base, lid = half(body, clasp, 'Base', False, z, hinge, box), half(body, clasp, 'Lid', True, z, hinge, box)
for o in (body, clasp):
    bpy.data.objects.remove(o)
bpy.ops.export_scene.gltf(filepath=OUT, export_format='GLB', export_yup=True, export_image_format='JPEG', export_image_quality=90)
print('CHEST', OUT, [len(o.data.polygons) for o in (base, lid)], 'петля', [round(x, 3) for x in hinge])
