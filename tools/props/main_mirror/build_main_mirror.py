r"""Главное Зеркало (§8.4): рама автора из Tripo + живое стекло из двадцати осколков → prop_main_mirror.glb.

  "$MS_BLENDER" -b --factory-startup --python tools/props/main_mirror/build_main_mirror.py -- <tripo.glb> assets/props/main_mirror/prop_main_mirror.glb

Стекло у Tripo — нарисованная чёрная плёнка: она вынута, а проём измерен по её краю. Части: Frame; Back — мгла за осколками;
Pane0…Pane19 — осколки, снизу вверх: у каждого свой наклон (UV2.y) и фаска (UV2.x = 1 на краю).
Задняя половина модели — выдумка Tripo: она срезана, остаток уходит в стену.
Высота модели — 1, низ — в нуле, лицом к -Y (в Godot — к +Z)."""
import math
import random
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.geometry import delaunay_2d_cdt

source, out = sys.argv[-2:]
MIDDLE = (0.0, 0.462)        # проём: овал по внутреннему краю тернового венца рамы, чуть глубже него
REACH = (0.147, 0.335)
PLANE = -0.057               # глубина стекла: сразу за венцом
GAP, BEVEL, DEEP = 0.0007, 0.0042, 0.0022
# Удар пришёлся сюда (доли полуосей), отсюда разошлись трещины: угол, градусы, и на сколько кусков расколот клин до следующей.
HIT = (0.1, 0.12)
RAYS = ((5, 2), (55, 3), (86, 3), (122, 2), (180, 2), (238, 3), (270, 3), (305, 2))
BACK = 0.06                  # дальше этого вглубь — в стене

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=source)
body = next(o for o in bpy.data.objects if o.type == 'MESH')
body.data.transform(body.matrix_world)
body.parent = None
body.matrix_world = Matrix()
body.name = body.data.name = 'Frame'
metal = body.data.materials[0]
metal.name = 'frame'
for node, title in zip([n for n in metal.node_tree.nodes if n.type == 'TEX_IMAGE'], ('base', 'rough', 'normal')):
    node.image.name = title
rng = random.Random(7)

# --- вынуть плёнку: от середины по соседним пологим граням
bm = bmesh.new()
bm.from_mesh(body.data)
bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
bm.normal_update()


def inside(c):
    return ((c.x - MIDDLE[0]) / REACH[0]) ** 2 + ((c.z - MIDDLE[1]) / REACH[1]) ** 2 < 1


seeds = [f for f in bm.faces if abs(f.calc_center_median().x) < 0.05 and abs(f.calc_center_median().z - MIDDLE[1]) < 0.1
         and -0.07 < f.calc_center_median().y < -0.035 and f.normal.y < -0.9]
film, queue = set(seeds), list(seeds)
while queue:
    f = queue.pop()
    for e in f.edges:
        for g in e.link_faces:
            if g not in film and g.normal.y < -0.8 and any(inside(v.co) for v in g.verts) and g.normal.angle(f.normal, 9) < math.radians(24):
                film.add(g)
                queue.append(g)
edge = np.array([v.co[:] for f in film for v in f.verts if inside(v.co)])
print('FILM граней', len(film), edge.min(0).round(3), edge.max(0).round(3))
bmesh.ops.delete(bm, geom=list(film), context='FACES')
bmesh.ops.delete(bm, geom=[f for f in bm.faces if min(v.co.y for v in f.verts) > BACK], context='FACES')
bm.to_mesh(body.data)
bm.free()

# --- проём
N = 96
turn = np.linspace(0, 2 * np.pi, N, endpoint=False)
hole = np.stack([MIDDLE[0] + np.cos(turn) * REACH[0], MIDDLE[1] + np.sin(turn) * REACH[1]], 1)
lo, hi = hole.min(0), hole.max(0)
half = (hi - lo) / 2
plane = PLANE
print('HOLE', lo.round(3), hi.round(3), 'plane', round(plane, 4))


def rough(a, b, steps, jag):
    """Ломаная от a к b: трещина не бывает прямой."""
    a, b = np.array(a), np.array(b)
    side = np.array([-(b - a)[1], (b - a)[0]])
    return [a + (b - a) * (i / steps) + (side * rng.uniform(-jag, jag) if 0 < i < steps else 0) for i in range(steps + 1)]


def to_rim(deg):
    """Путь от места удара до края проёма в эту сторону, м модели, и само направление."""
    d = np.array([math.cos(math.radians(deg)), math.sin(math.radians(deg))])
    far = next(t for t in np.arange(0, 2, 0.001) if not within(hit + d * t))
    return d, far


def within(c):
    return ((c[0] - MIDDLE[0]) / REACH[0]) ** 2 + ((c[1] - MIDDLE[1]) / REACH[1]) ** 2 < 1


hit = (lo + hi) / 2 + np.array(HIT) * half
rays = []
for deg, _ in RAYS:
    d, far = to_rim(deg)
    line = rough(hit, hit + d * far, 6, 0.045)
    rays.append(line + [hit + d * (far + 0.02)])
bare, lines = [list(line) for line in rays], list(rays)
for k, (_, cells) in enumerate(RAYS):
    one, two = rays[k], rays[(k + 1) % len(rays)]
    for c in range(1, cells):
        ends = []
        for line, clean in ((one, bare[k]), (two, bare[(k + 1) % len(rays)])):
            s = (c / cells + rng.uniform(-0.09, 0.09)) * 6
            p = clean[int(s)] + (clean[int(s) + 1] - clean[int(s)]) * (s - int(s))
            line.insert(next(i for i, q in enumerate(line) if math.dist(q, hit) > math.dist(p, hit)), p)      # узел на самой трещине: сетка сойдётся
            ends.append(p)
        lines.append(rough(ends[0], ends[1], 3, 0.06))

points, edges = [Vector(p) for p in hole], [(i, (i + 1) % N) for i in range(N)]
for line in lines:
    base = len(points)
    points += [Vector(p) for p in line]
    edges += [(base + i, base + i + 1) for i in range(len(line) - 1)]
vs, es, fs, ov, oe, of = delaunay_2d_cdt(points, edges, [], 0, 1e-7)
vs = np.array([v[:] for v in vs])
hard = {tuple(sorted(e)) for e, src in zip(es, oe) if src}
near = {}
for i, f in enumerate(fs):
    for a, b in zip(f, f[1:] + f[:1]):
        near.setdefault(tuple(sorted((a, b))), []).append(i)


label = [-1] * len(fs)
count = 0
for i in range(len(fs)):
    if label[i] >= 0 or not within(vs[fs[i]].mean(0)):
        continue
    label[i], stack = count, [i]
    while stack:
        j = stack.pop()
        f = fs[j]
        for a, b in zip(f, f[1:] + f[:1]):
            key = tuple(sorted((a, b)))
            for k in near[key]:
                if key not in hard and label[k] < 0 and within(vs[fs[k]].mean(0)):
                    label[k] = count
                    stack.append(k)
    count += 1


def outline(faces):
    """Контур обломка против часовой стрелки."""
    step = {}
    for i in faces:
        f = fs[i]
        if np.cross(vs[f[1]] - vs[f[0]], vs[f[2]] - vs[f[0]]) < 0:
            f = f[::-1]
        for a, b in zip(f, f[1:] + f[:1]):
            step[(a, b)] = True
    loop = {a: b for a, b in step if (b, a) not in step}
    start = at = next(iter(loop))
    path = []
    while True:
        path.append(at)
        at = loop[at]
        if at == start:
            return vs[path]


def inset(p, d):
    """Контур внутрь на d; острые углы не вылетают."""
    a, b = p - np.roll(p, 1, 0), np.roll(p, -1, 0) - p
    na, nb = (np.stack([-e[:, 1], e[:, 0]], 1) / np.maximum(np.hypot(*e.T), 1e-9)[:, None] for e in (a, b))
    m = na + nb
    m /= np.maximum((m ** 2).sum(1) / 2, 0.35)[:, None]
    return p + m * d


glass, dark = bpy.data.materials.new('glass'), bpy.data.materials.new('void')
panes = []
for c in range(count):
    faces = [i for i in range(len(fs)) if label[i] == c]
    p = outline(faces)
    area = 0.5 * abs(np.dot(p[:, 0], np.roll(p[:, 1], -1)) - np.dot(p[:, 1], np.roll(p[:, 0], -1)))
    if area < 2e-5:
        continue
    panes.append((p.mean(0)[1], area, p))                       # номера — снизу вверх: картина собирается от земли к луне
panes.sort(key=lambda t: t[0])


def make(name, mat):
    me = bpy.data.meshes.new(name)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(mat)
    return me


for k, (_, area, p) in enumerate(panes):
    b = bmesh.new()
    uv, extra = b.loops.layers.uv.new('UVMap'), b.loops.layers.uv.new('Edge')
    own = rng.random()
    lean = [rng.uniform(-0.01, 0.01) for _ in range(2)]
    rings = []
    for d, deep in ((GAP, DEEP), (BEVEL, 0.0)):
        q = inset(p, d)
        rings.append([b.verts.new((x, plane + deep + w, z)) for (x, z), w in zip(q, (q - p.mean(0)) @ lean)])
    n = len(p)
    b.faces.new(rings[1])
    for i in range(n):
        b.faces.new([rings[0][i], rings[0][(i + 1) % n], rings[1][(i + 1) % n], rings[1][i]])
    outer = set(rings[0])
    for f in b.faces:
        for loop in f.loops:
            x, _, z = loop.vert.co
            loop[uv].uv = ((x - lo[0]) / (hi[0] - lo[0]), (z - lo[1]) / (hi[1] - lo[1]))
            loop[extra].uv = (1.0 if loop.vert in outer else 0.0, own)
    bmesh.ops.triangulate(b, faces=b.faces, ngon_method='EAR_CLIP')
    b.normal_update()
    if sum(f.normal.y * f.calc_area() for f in b.faces) > 0:
        bmesh.ops.reverse_faces(b, faces=b.faces)
    me = make(f'Pane{k}', glass)
    b.to_mesh(me)
print('PANES', len(panes), 'площадь, %:', [round(a / (math.pi * half[0] * half[1]) * 100, 1) for _, a, _ in panes])

me = make('Back', dark)
b = bmesh.new()
uv = b.loops.layers.uv.new('UVMap')
f = b.faces.new([b.verts.new((x, plane + 0.006, z)) for x, z in hole])
for loop in f.loops:
    x, _, z = loop.vert.co
    loop[uv].uv = ((x - lo[0]) / (hi[0] - lo[0]), (z - lo[1]) / (hi[1] - lo[1]))
b.normal_update()
if f.normal.y > 0:
    f.normal_flip()
bmesh.ops.triangulate(b, faces=b.faces)
b.to_mesh(me)

for o in bpy.data.objects:
    print('PART', o.name, len(o.data.polygons), [round(v, 3) for v in o.dimensions])
bpy.ops.export_scene.gltf(filepath=bpy.path.abspath(out), export_format='GLB', export_image_format='JPEG', export_jpeg_quality=92)
