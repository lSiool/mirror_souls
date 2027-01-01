"""Готика из кривых для Blender: стрельчатые арки, профильные тяги, пучки колонок, точёные детали.
Общее для алтаря часовни (chapel/build_altar.py) и рамы Главного Зеркала. Ось вверх — Z, лицом к -Y, метры."""
import math

import bpy
import numpy as np


class Stone:
    """Копит грани по материалам и отдаёт одну сетку."""

    def __init__(self):
        self.verts, self.faces, self.mats, self.names, self.soft = [], [], [], [], []

    def add(self, points, faces, mat, smooth=True):
        base = len(self.verts)
        if mat not in self.names:
            self.names.append(mat)
        self.verts += [tuple(float(v) for v in p) for p in points]
        self.faces += [tuple(i + base for i in f) for f in faces]
        self.mats += [self.names.index(mat)] * len(faces)
        self.soft += [smooth] * len(faces)

    def grid(self, rows, mat, smooth=True, ring=False, flip=False):
        """Ряды точек одинаковой длины -> полоса граней; ring — ряд замкнут."""
        rows = np.asarray(rows, float)
        n, m = rows.shape[:2]
        faces = []
        for i in range(n - 1):
            for j in range(m if ring else m - 1):
                f = (i * m + j, i * m + (j + 1) % m, (i + 1) * m + (j + 1) % m, (i + 1) * m + j)
                faces.append(f[::-1] if flip else f)
        self.add(rows.reshape(-1, 3), faces, mat, smooth)

    def box(self, lo, hi, mat):
        (a, b, c), (d, e, f) = lo, hi
        p = [(a, b, c), (d, b, c), (d, e, c), (a, e, c), (a, b, f), (d, b, f), (d, e, f), (a, e, f)]
        self.add(p, [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], mat, False)

    def prism(self, plan, z0, z1, mat, top=True):
        """Столб по плану (x, y) против часовой стрелки сверху."""
        n = len(plan)
        self.add([(x, y, z0) for x, y in plan] + [(x, y, z1) for x, y in plan],
                 [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + ([tuple(range(n, 2 * n))] if top else []), mat, False)

    def lathe(self, profile, at, mat, sides=12, turn=0.0, smooth=True):
        """Точёная деталь: profile — (радиус, высота) снизу вверх."""
        a = np.linspace(0, 2 * np.pi, sides, endpoint=False) + turn
        self.grid([[(at[0] + r * math.cos(t), at[1] + r * math.sin(t), at[2] + z) for t in a] for r, z in profile], mat, smooth, True)

    def tube(self, path, radius, mat, sides=8, caps=True):
        """Жгут вдоль кривой; radius — число или по точкам."""
        p = np.asarray(path, float)
        r = np.broadcast_to(radius, len(p))
        t = np.gradient(p, axis=0)
        t /= np.linalg.norm(t, axis=1, keepdims=True)
        up = np.array([0.0, 1.0, 0.0]) if abs(t[0][1]) < 0.9 else np.array([1.0, 0.0, 0.0])
        rows = []
        for q, d, k in zip(p, t, r):
            side = np.cross(d, up)
            side /= np.linalg.norm(side)
            up = np.cross(side, d)
            rows.append([q + k * (math.cos(a) * side + math.sin(a) * up) for a in np.linspace(0, 2 * np.pi, sides, endpoint=False)])
        self.grid(rows, mat, True, True)
        if caps:
            for row, back in ((rows[0], True), (rows[-1], False)):
                self.add(row, [tuple(range(sides))[::-1 if back else 1]], mat, False)

    def moulding(self, path, profile, mat, smooth=False):
        """Тяга: профиль (наружу от проёма, глубина y) вдоль плоской кривой (x, z); на изломе — ус."""
        p = np.asarray(path, float)
        d = np.diff(p, axis=0)
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        n = np.stack([-d[:, 1], d[:, 0]], 1)                       # слева от хода
        m = np.vstack([n[:1], n[:-1] + n[1:], n[-1:]])
        m /= np.maximum((m ** 2).sum(1, keepdims=True), 0.3) / np.where(np.arange(len(m))[:, None] % (len(m) - 1) == 0, 1, 2)
        self.grid([[(q[0] + k[0] * out, y, q[1] + k[1] * out) for out, y in profile] for q, k in zip(p, m)], mat, smooth, False, True)

    def build(self, name, angle=35):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.verts, [], self.faces)
        for title in self.names:
            me.materials.append(bpy.data.materials.get(title) or bpy.data.materials.new(title))
        me.polygons.foreach_set('material_index', self.mats)
        me.polygons.foreach_set('use_smooth', self.soft)
        me.update()
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(angle)) if any(self.soft) else None
        ob.select_set(False)
        return ob


def arch(half, spring, reach, n=14, foot=0.0):
    """Стрельчатая арка от левой пяты через вершину к правой: точки (x, z). reach — радиус дуг (больше пролёта — острее)."""
    c = reach - half
    end = math.acos(c / reach)
    right = [(reach * math.cos(a) - c, spring + reach * math.sin(a)) for a in np.linspace(0, end, n)]
    return [(-half, foot)] * (foot < spring) + [(-x, z) for x, z in right] + [(x, z) for x, z in right[-2::-1]] + [(half, foot)] * (foot < spring)


def roll(out, y, r, n=7, a0=-200, a1=20):
    """Валик профиля: дуга с центром (out, y)."""
    return [(out + r * math.cos(math.radians(a)), y + r * math.sin(math.radians(a))) for a in np.linspace(a0, a1, n)]


CAPITAL = [(1.0, 0), (1.25, 0.1), (1.05, 0.22), (1.15, 0.7), (1.6, 1.25), (1.9, 1.4), (1.9, 1.6), (1.75, 1.7)]
BASE = [(2.0, 0), (2.0, 0.5), (1.7, 0.65), (1.75, 0.9), (1.35, 1.05), (1.45, 1.3), (1.0, 1.5)]


def shaft(stone, at, r, height, mat, sides=12):
    """Колонка с базой и капителью; при height капитель кончается."""
    stone.lathe([(k * r, z * r) for k, z in BASE], at, mat, sides)
    top = height - 1.7 * r
    stone.lathe([(r, 1.5 * r), (r, top)], at, mat, sides)
    stone.lathe([(k * r, top + z * r) for k, z in CAPITAL], at, mat, sides)
