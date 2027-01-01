r"""Склеп над катакомбами (§8.13): полая модель -> внутри площадка, лестница вниз под сводом, на проёме — кованая решётка из двух створок.

  "$MS_BLENDER" -b --factory-startup --python tools/props/village/crypt_inside.py

Правит assets/props/village/prop_crypt2.glb на месте, после build_village_props.py (он пишет пустую коробку). Модель в метрах, низ в нуле,
вход к +Z. Части: Inside (стены, свод, ступени), GateL и GateR (петли — в начале координат узла), Lock (замок на цепи).
Створки открывает world/common/crypt_gate.gd, огни ставит build_forest.py (SCONCES ниже — те же места).
"""
import math
import os

import bpy
from mathutils import Vector

GLB = 'assets/props/village/prop_crypt2.glb'
HALF, SILL, FRONT = 0.83, 0.35, -2.90             # проём: полуширина, порог, плоскость створок (в Blender вход — к -Y)
ARCH = [(0.0, 3.12), (0.2, 3.03), (0.4, 2.9), (0.6, 2.7), (0.75, 2.48), (0.83, 2.2)]
SIDE, START, LAND, STEP, DROP, COUNT = 1.0, -2.62, -1.8, 0.32, 0.2, 12
SCONCES = ((-0.9, -1.35, 1.95), (0.9, 0.0, 1.2))  # полки под свечи на стенах: x, y, z


def material(name, color, rough, metal=0.0, picture=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    shader = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    shader.inputs['Base Color'].default_value = (*color, 1)
    shader.inputs['Roughness'].default_value = rough
    shader.inputs['Metallic'].default_value = metal
    if picture:
        t = m.node_tree.nodes.new('ShaderNodeTexImage')
        t.image = bpy.data.images.load(os.path.abspath(picture))
        t.image.scale(1024, 1024)
        m.node_tree.links.new(t.outputs['Color'], shader.inputs['Base Color'])
    return m


class Mesh:
    def __init__(self):
        self.v, self.f, self.uv = [], [], []

    def quad(self, pts, tile=1.7):
        """Грань с развёрткой по самой большой проекции: одна плитка — tile метров."""
        p = [Vector(q) for q in pts]
        n = (p[1] - p[0]).cross(p[-1] - p[0])
        k = max(range(3), key=lambda i: abs(n[i]))
        a, b = [(1, 2), (0, 2), (0, 1)][k]
        i = len(self.v)
        self.v += p
        self.f.append(tuple(range(i, i + len(p))))
        self.uv += [(q[a] / tile, q[b] / tile) for q in p]

    def box(self, lo, hi):
        (x0, y0, z0), (x1, y1, z1) = lo, hi
        for q in (((x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)), ((x1, y1, z0), (x0, y1, z0), (x0, y1, z1), (x1, y1, z1)),
                  ((x0, y1, z0), (x0, y0, z0), (x0, y0, z1), (x0, y1, z1)), ((x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)),
                  ((x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)), ((x0, y1, z0), (x1, y1, z0), (x1, y0, z0), (x0, y0, z0))):
            self.quad(q)

    def bar(self, a, b, r, sides=6):
        a, b = Vector(a), Vector(b)
        d = (b - a).normalized()
        u = d.cross(Vector((0, 1, 0)))
        u = (u if u.length > 1e-3 else d.cross(Vector((1, 0, 0)))).normalized()
        w = d.cross(u)
        ring = [(u * math.cos(t) + w * math.sin(t)) * r for t in (2 * math.pi * i / sides for i in range(sides))]
        for i in range(sides):
            p, q = ring[i], ring[(i + 1) % sides]
            self.quad((a + p, a + q, b + q, b + p), 0.5)

    def object(self, name, mats, at=(0, 0, 0), index=None):
        m = bpy.data.meshes.new(name)
        m.from_pydata([v - Vector(at) for v in self.v], [], self.f)
        layer = m.uv_layers.new(name='UVMap')
        for loop in m.loops:
            layer.data[loop.index].uv = self.uv[loop.vertex_index]
        for mat in mats:
            m.materials.append(mat)
        if index:
            m.polygons.foreach_set('material_index', index)
        o = bpy.data.objects.new(name, m)
        o.location = at
        bpy.context.collection.objects.link(o)
        return o


def floor_at(y):
    return SILL - DROP * max(0.0, (y - LAND) / STEP)


def inside(stone, dark):
    s = Mesh()
    end = LAND + STEP * COUNT
    s.box((-SIDE, START - 0.25, SILL - 0.3), (SIDE, LAND, SILL))                       # площадка за порогом
    for i in range(COUNT):
        z = SILL - DROP * (i + 1)
        s.box((-SIDE, LAND + STEP * i, z - 0.3), (SIDE, LAND + STEP * (i + 1), z))
    # стены и свод полосами вдоль спуска: свод опускается вместе со ступенями, через полосу — каменное ребро
    ys = [START] + [LAND + 0.64 * i for i in range(7)]
    for k, (a, b) in enumerate(zip(ys, ys[1:])):
        for rib in (False, True):
            y0, y1 = (b - 0.16, b) if rib else (a, b)
            t = 0.1 if rib else 0.0
            z0, z1 = floor_at(a), floor_at(a)
            low = floor_at(b) - 0.3
            prof = [(SIDE - t, low), (SIDE - t, z0 + 1.75), ((SIDE - t) * 0.86, z0 + 2.3), ((SIDE - t) * 0.5, z0 + 2.75 - t), (0.0, z0 + 3.0 - t)]
            prof += [(-x, z) for x, z in prof[-2::-1]]
            for (xa, za), (xb, zb) in zip(prof, prof[1:]):
                s.quad(((xa, y0, za), (xa, y1, za), (xb, y1, zb), (xb, y0, zb)))
                if rib:                                                                # торец ребра к входу
                    s.quad(((xa, y0, za), (xb, y0, zb), (xb * 1.14, y0, zb + 0.1), (xa * 1.14, y0, za + 0.1)))
            if k:                                                                      # уступ свода: торец над следующей полосой
                up = floor_at(ys[k - 1]) - z0
                top = [(x, z) for x, z in prof[1:-1]]
                for (xa, za), (xb, zb) in zip(top, top[1:]):
                    s.quad(((xa, a, za), (xb, a, zb), (xb, a, zb + up), (xa, a, za + up)))
    s.quad(((-SIDE, end, floor_at(end) - 0.3), (SIDE, end, floor_at(end) - 0.3), (SIDE, end, 3.2), (-SIDE, end, 3.2)))
    for x in (-1, 1):                                                                  # косой плинтус вдоль ступеней: видно, что спуск
        a, b = (x * (SIDE - 0.09), LAND), (x * (SIDE - 0.09), end)
        za, zb = SILL + 0.3, floor_at(end) + 0.3
        s.quad(((a[0], a[1], za), (b[0], b[1], zb), (b[0], b[1], zb - 0.5), (a[0], a[1], za - 0.5)))
        s.quad(((a[0], a[1], za), (x * SIDE, a[1], za), (x * SIDE, b[1], zb), (b[0], b[1], zb)))
    for x, y, z in SCONCES:
        w = 0.16
        s.box((min(x, x + math.copysign(w, x) * 0.7), y - 0.1, z - 0.08), (max(x, x + math.copysign(w, x) * 0.7), y + 0.1, z))
        s.box((x - 0.05, y - 0.1, z - 0.08), (x + 0.05, y + 0.1, z))
    lit = len(s.f)
    # тёмные щиты: за фасадом и у задней арки — сквозь щели не видно неба; боковые окна закрыты стенами спуска
    for y, (x0, x1, z0, z1) in ((-2.66, (-1.6, 1.6, 3.3, 3.75)), (-2.66, (-1.0, 1.0, 3.75, 4.3)), (2.66, (-1.8, 1.8, 0.0, 3.5)), (2.66, (-1.0, 1.0, 3.5, 4.3))):
        s.quad(((x0, y, z0), (x1, y, z0), (x1, y, z1), (x0, y, z1)))
    for x in (-SIDE - 0.35, SIDE + 0.35):
        s.quad(((x, -2.6, 0.0), (x, 2.6, 0.0), (x, 2.6, 4.0), (x, -2.6, 4.0)))
    s.object('Inside', [stone, dark], index=[0] * lit + [1] * (len(s.f) - lit))


def leaf(side, iron):
    """Створка: рама по арке и косая решётка, обрезанная рамой."""
    g = Mesh()
    gap = 0.012
    edge = [(gap, SILL + 0.05)] + [(max(x - 0.02, gap), z - 0.03) for x, z in ARCH] + [(HALF - 0.02, SILL + 0.05)]
    for a, b in zip(edge, edge[1:] + edge[:1]):
        g.bar((a[0] * side, FRONT, a[1]), (b[0] * side, FRONT, b[1]), 0.024)
    for z in (1.0, 2.1):                                                               # поперечины
        g.bar((gap * side, FRONT, z), ((HALF - 0.02) * side, FRONT, z), 0.02)

    def clip(p, d):
        lo, hi = -9.0, 9.0
        for (ax, az), (bx, bz) in zip(edge, edge[1:] + edge[:1]):
            nx, nz = bz - az, ax - bx                                                  # наружу: рама обходится от замка через верх к петлям
            n = (p[0] - ax) * nx + (p[1] - az) * nz
            k = d[0] * nx + d[1] * nz
            n, k = -n, -k
            if abs(k) < 1e-9:
                if n > 0:
                    return None
                continue
            t = -n / k
            lo, hi = (lo, min(hi, t)) if k > 0 else (max(lo, t), hi)
        return (lo, hi) if hi - lo > 0.03 else None

    d = (math.cos(math.radians(58)), math.sin(math.radians(58)))
    for s in (1, -1):
        for i in range(-20, 40):
            p, q = (i * 0.19, SILL), (d[0] * s, d[1])
            t = clip(p, q)
            if t:
                y = FRONT + 0.008 * s
                g.bar(((p[0] + q[0] * t[0]) * side, y, p[1] + q[1] * t[0]), ((p[0] + q[0] * t[1]) * side, y, p[1] + q[1] * t[1]), 0.011, 5)
    g.object('GateL' if side < 0 else 'GateR', [iron], (HALF * side, FRONT, 0.0))


def lock(iron):
    g = Mesh()
    g.box((-0.075, FRONT - 0.075, 1.22), (0.075, FRONT - 0.03, 1.4))
    ring = [(0.05 * math.cos(t), FRONT - 0.05, 1.4 + 0.085 * math.sin(t)) for t in (math.pi * i / 6 for i in range(7))]
    for a, b in zip(ring, ring[1:]):
        g.bar(a, b, 0.012)
    for z in (1.43, 1.5):                                                              # цепь вокруг стоек
        loop = [(0.13 * math.cos(t), FRONT + 0.045 * math.sin(t), z + 0.02 * math.cos(3 * t)) for t in (2 * math.pi * i / 14 for i in range(15))]
        for a, b in zip(loop, loop[1:]):
            g.bar(a, b, 0.013)
    g.object('Lock', [iron], (0, FRONT, 1.45))


bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=GLB)
for o in list(bpy.data.objects):
    if o.name.split('.')[0] in ('Inside', 'GateL', 'GateR', 'Lock'):
        bpy.data.objects.remove(o)
stone = material('inner', (1, 1, 1), 0.95, picture='assets/surfaces/tile_ashlar.jpg')
dark = material('dark', (0.006, 0.006, 0.008), 1.0)
iron = material('iron', (0.055, 0.04, 0.034), 0.6, 0.7)
inside(stone, dark)
leaf(-1, iron)
leaf(1, iron)
lock(iron)
bpy.ops.export_scene.gltf(filepath=GLB, export_format='GLB', export_yup=True, export_image_format='AUTO')
print('CRYPT', [(o.name, len(o.data.polygons)) for o in bpy.data.objects if o.type == 'MESH'])
