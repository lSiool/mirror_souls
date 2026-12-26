"""Руки деревенского кузнеца: подмышки и внутренняя сторона (для build_chapel_smith.py).

У Tripo рука срослась с курткой: сверху она открыта, край рваный, внутренняя сторона закрашена тёмным. Здесь:
  sockets() — от края руки под куртку идёт кожа: подмышка и бок груди. Начало ходит с рукой, конец — с торсом, поэтому при замахе
              она тянется, как настоящая, а не открывает дыру;
  Pattern   — рисунок мышц для внутренней стороны: берём с наружной стороны левой руки (на правой порез), зеркально от середины.
Оси glTF, рост 1.
"""
import numpy as np
from scipy.sparse import coo_matrix, diags
from scipy.sparse.linalg import spsolve
from scipy.spatial import cKDTree

from cloth_fit import step

HOLE = np.array([0.727, -0.045])        # пройма: середина (y, z)
HOLE_R = np.array([0.0587, 0.0545])     # и полуоси
WALL = 0.078                            # |x| бока груди под курткой
RINGS = 9


def in_hole(p):
    """0 — середина проймы, 1 — её кант."""
    return np.linalg.norm((p[:, 1:] - HOLE) / HOLE_R, axis=1)


def rim(faces, spot):
    """Верхний край руки по порядку, в направлении обхода граней руки."""
    edge = np.concatenate([faces[:, [0, 1]], faces[:, [1, 2]], faces[:, [2, 0]]])
    known = set(map(tuple, edge))
    after = {a: b for a, b in edge if (b, a) not in known and spot[a, 1] > 0.65}
    loop = [next(iter(after))]
    while after[loop[-1]] != loop[0]:
        loop.append(after[loop[-1]])
    assert len(loop) == len(after), 'край руки не один'
    return np.array(loop)


def around(a, times, weight=0.5):
    """Сгладить по кругу."""
    for _ in range(times):
        a = a * (1 - weight) + (np.roll(a, 1, 0) + np.roll(a, -1, 0)) / 2 * weight
    return a


class Socket:
    """Кожа от края руки до бока груди: сетка RINGS × (точек края + 1); первый ряд — сам край."""

    def __init__(self, faces, spot, shell):
        self.loop = loop = rim(faces, spot)
        n = len(loop)
        sign = np.sign(spot[loop, 0].mean())
        self.edge = edge = around(spot[loop], 2)
        # куда смотрит поверхность руки у края: от второго ряда к краю
        near = faces[np.isin(faces, loop).any(1)]
        inner = np.setdiff1d(near, loop)
        inner = np.setdiff1d(faces[np.isin(faces, inner).any(1)], loop)
        d, k = cKDTree(spot[inner]).query(edge, k=6)
        out = edge - spot[inner][k].mean(1)
        out = around(out, 4)
        out /= np.linalg.norm(out, axis=1)[:, None]
        # конец: бок груди, шире проймы, но внутри куртки
        way = (edge[:, 1:] - HOLE) / HOLE_R
        angle = np.unwrap(np.arctan2(way[:, 1], way[:, 0]))
        even = angle[0] + np.sign(angle[-1] - angle[0]) * 2 * np.pi * np.arange(n) / n
        angle = even + around(angle - even, 6)
        radial = np.stack([np.cos(angle), np.sin(angle)], 1)
        end = np.c_[np.full(n, sign * WALL), HOLE + radial * HOLE_R * (1.22 - 0.25 * step(-0.3, 0.6, radial[:, :1]))]
        end[:, 1] = np.minimum(end[:, 1], 0.79)
        for i in range(n):
            z = shell[np.abs(shell[:, 1] - end[i, 1]) < 0.02, 2]
            end[i, 2] = np.clip(end[i, 2], z.min() + 0.008, z.max() - 0.008)
        size = np.linalg.norm(end - edge, axis=1)[:, None]
        t = np.linspace(0, 1, RINGS)[:, None, None]
        stop = np.c_[np.zeros(n), radial * HOLE_R / HOLE_R.mean()]
        grid = ((2 * t ** 3 - 3 * t ** 2 + 1) * edge + (t ** 3 - 2 * t ** 2 + t) * out * size * 0.9
                + (3 * t ** 2 - 2 * t ** 3) * end + (t ** 3 - t ** 2) * stop * size * 1.1)
        self.grid = np.concatenate([grid, grid[:, :1]], 1)
        self.deep = np.repeat(np.linspace(0, 1, RINGS)[:, None], n + 1, 1)
        i, j = np.meshgrid(np.arange(RINGS - 1), np.arange(n), indexing='ij')
        i, j, w = i.ravel(), j.ravel(), n + 1
        self.quads = np.stack([i * w + j + 1, i * w + j, (i + 1) * w + j, (i + 1) * w + j + 1], 1)

    def weights(self, faces, spot, arm, torso, soft=0.05, still=4):
        """Веса без ступеньки: на руке дальше soft от края — как были (arm: точка → веса), от ряда still вглубь — torso, между ними плавно
        по сетке (гармонически). Возвращает номера точек руки, которые изменились, их веса и веса сетки подмышки."""
        used = np.unique(faces)
        spot = spot.copy()
        spot[self.loop] = self.edge
        rows, n = self.deep.shape[0], self.deep.shape[1] - 1
        number = {v: i for i, v in enumerate(used)}
        ring = np.array([number[v] for v in self.loop])
        grid = np.r_[ring[None], len(used) + np.arange((rows - 1) * n).reshape(rows - 1, n)]
        point = np.r_[spot[used], self.grid[1:, :-1].reshape(-1, 3)]
        mesh = np.searchsorted(used, faces)
        side = np.roll(grid, -1, 1)
        edge = np.r_[mesh[:, [0, 1]], mesh[:, [1, 2]], mesh[:, [2, 0]], np.stack([grid, side], 2).reshape(-1, 2),
                     np.stack([grid[:-1], grid[1:]], 2).reshape(-1, 2)]
        value = 1 / (np.linalg.norm(point[edge[:, 0]] - point[edge[:, 1]], axis=1) + 1e-4)
        net = coo_matrix((value, (edge[:, 0], edge[:, 1])), (len(point),) * 2).tocsr()
        net = net.maximum(net.T)
        known = np.r_[arm[used], torso(point[len(used):])]
        far = cKDTree(self.edge).query(spot[used])[0]
        free = np.r_[far < soft, np.ones((rows - 1) * n, bool)]
        free[grid[still:].ravel()] = False
        lap = diags(np.asarray(net.sum(1)).ravel()) - net
        known[free] = spsolve(lap[free][:, free].tocsc(), -(lap[free][:, ~free] @ known[~free]))
        known = np.maximum(known, 0)
        known /= known.sum(1, keepdims=True)
        closed = np.concatenate([grid, grid[:, :1]], 1)
        return used[free[:len(used)]], known[:len(used)][free[:len(used)]], known[closed].reshape(self.deep.size, -1)

    def normals(self):
        p = self.grid.reshape(-1, 3)
        tri = np.concatenate([self.quads[:, [0, 1, 2]], self.quads[:, [0, 2, 3]]])
        flat = np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]])
        total = np.zeros_like(p)
        np.add.at(total, tri.ravel(), np.repeat(flat, 3, 0))
        total = total.reshape(self.grid.shape)
        total[:, 0] = total[:, -1] = total[:, 0] + total[:, -1]
        return total


class Pattern:
    """Цвет кожи по месту на руке: вдоль и вокруг."""

    def __init__(self, a, e, h, place, lab):
        """a, e, h — плечо, локоть, кисть левой руки; place, lab — точки хорошей кожи левой руки."""
        self.bones = a, e, h
        u, v = self.where(place)
        good = np.abs(v) < np.pi / 2 + 0.25
        self.lab = lab[good]
        self.tree = cKDTree(self.key(u[good], v[good]))

    def where(self, p):
        a, e, h = self.bones
        p = p * [1, 1, 1]
        p[:, 0] = np.abs(p[:, 0])
        up = ((p - a) @ (e - a)) / np.linalg.norm(e - a)
        low = ((p - e) @ (h - e)) / np.linalg.norm(h - e)
        length = np.linalg.norm(e - a)
        u = np.where(low > 0, length + low, np.minimum(up, length))
        axis = np.where((low > 0)[:, None], (h - e) / np.linalg.norm(h - e), (e - a) / length)
        r = p - np.where((low > 0)[:, None], e, a)
        r -= (r * axis).sum(1)[:, None] * axis
        side = np.array([1.0, 0, 0]) - axis * axis[:, :1]
        side /= np.linalg.norm(side, axis=1)[:, None]
        front = np.cross(axis, side)
        return u, np.arctan2((r * front).sum(1), (r * side).sum(1))

    @staticmethod
    def key(u, v):
        return np.stack([u, 0.045 * np.cos(v), 0.045 * np.sin(v)], 1)

    def __call__(self, u, v):
        v = np.where(np.abs(v) > np.pi / 2, np.sign(v) * np.pi - v, v)
        d, k = self.tree.query(self.key(np.maximum(u, 0.05 - u * 0.5), v), k=6, workers=-1)
        w = 1 / (d + 1e-4)
        return (self.lab[k] * (w / w.sum(1, keepdims=True))[..., None]).sum(1)
