r"""Точило кузнеца: модель автора из Tripo -> модель для игры (docs/characters/npcs/chapel_smith.md, «Рабочее место»).

  "$MS_BLENDER" -b --factory-startup --python tools/props/smith/build_grindstone.py -- <исходник.glb> <prop_smith_grindstone.glb> [сцена.blend]

Автор (2026-12-26): «сам точильный камень не целый и дерево внутри конструкции». Что делаем:
1. Камень — заново: круг по габаритам исходного, сколы — его же; рисунок снят с исходного лучами, а щель, дыра и отпечатки балок
   закрыты повёрнутыми чистыми участками (камень крутится — отпечатки вылезли бы наружу). Рельеф — картой нормалей.
2. Короб, который проходил сквозь камень между балками, убран; торцевые перекладины — копии нижних.
3. Части отдельно, начало каждой — в её оси: Frame, Wheel (камень, ось, кривошип), Rod (тяга, начало — палец кривошипа), Treadle
   (педаль, начало — петля). Кривошип короче, а тяга длиннее (CRANK): с прежним плечом 24 см педаль встала бы дыбом.
"""
import math
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

src, out = sys.argv[sys.argv.index('--') + 1:][:2]
save = (sys.argv[sys.argv.index('--') + 1:] + [None])[2]
CRANK = 0.10                                    # плечо кривошипа, м
CHIP = 0.014                                    # сколы не глубже
N, SEG = 620, 96
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
o = next(x for x in bpy.data.objects if x.type == 'MESH')
me = o.data
me.transform(o.matrix_world)
co = np.array([v.co for v in me.vertices])
up = list(range(len(co)))


def root(i):
    while up[i] != i:
        up[i] = up[up[i]]
        i = up[i]
    return i


seen = {}
for i, c in enumerate(co):                      # швы развёртки: точки одного места — один кусок
    up[root(i)] = root(seen.setdefault(tuple(c.round(5)), i))
for e in me.edges:
    up[root(e.vertices[0])] = root(e.vertices[1])
part = np.array([root(i) for i in range(len(co))])
faces = {}
for p in me.polygons:
    faces.setdefault(part[p.vertices[0]], []).append(p.index)
order = sorted(faces, key=lambda k: -len(faces[k]))
box = {k: (co[part == k].min(0), co[part == k].max(0)) for k in order}
stone = order[0]
C = (box[stone][0] + box[stone][1]) / 2
R0 = (np.ptp(co[part == stone][:, 0]) + np.ptp(co[part == stone][:, 2])) / 4
Y0, Y1 = box[stone][0][1], box[stone][1][1]
print('камень: центр', C.round(3), 'радиус', round(R0, 3), 'толщина', round(Y1 - Y0, 3))

# --- 1. рисунок камня лучами ---
me.calc_loop_triangles()
keep = [t for t in me.loop_triangles if part[t.vertices[0]] == stone]
tri, loops = np.array([t.vertices for t in keep]), np.array([t.loops for t in keep])
uv = np.empty(len(me.loops) * 2, 'f4')
me.uv_layers.active.data.foreach_get('uv', uv)
uv = uv.reshape(-1, 2)
img = next(i for i in bpy.data.images if i.size[0])
img.name = 'wood_iron'
W, H = img.size
px = np.empty(W * H * 4, 'f4')
img.pixels.foreach_get(px)
px = px.reshape(H, W, 4)[..., :3]
tree = BVHTree.FromPolygons([tuple(c) for c in co], [tuple(map(int, t)) for t in tri])


def shoot(at, way):
    h, _, i, _ = tree.ray_cast(Vector(at), Vector(way))
    if h is None:
        return None
    a, b, c = (co[j] for j in tri[i])
    u, v, w = b - a, c - a, np.array(h) - a
    uu, uv_, vv, wu, wv = u @ u, u @ v, v @ v, w @ u, w @ v
    den = uu * vv - uv_ * uv_ + 1e-20
    s, t = (vv * wu - uv_ * wv) / den, (uu * wv - uv_ * wu) / den
    q = uv[loops[i]]
    q = q[0] * (1 - s - t) + q[1] * s + q[2] * t
    return h, px[min(max(int(q[1] * H), 0), H - 1), min(max(int(q[0] * W), 0), W - 1)]


def soft(mask, r):
    """0 вне маски и у её края, 1 — дальше r точек вглубь."""
    a = np.pad(mask.astype(float), r, 'edge')
    for ax in (0, 1):
        s = np.cumsum(np.insert(a, 0, 0, ax), ax)
        n = 2 * r + 1
        a = (np.take(s, range(n, s.shape[ax]), ax) - np.take(s, range(0, s.shape[ax] - n), ax)) / n
    return np.clip((a - 0.6) / 0.38, 0, 1) * mask


def turned(a, ang):
    """Круг, повёрнутый на ang."""
    g = np.arange(N) - (N - 1) / 2
    x, y = np.meshgrid(g, g)
    c, s = math.cos(ang), math.sin(ang)
    i = np.clip(np.rint(c * y - s * x + (N - 1) / 2).astype(int), 0, N - 1)
    j = np.clip(np.rint(s * y + c * x + (N - 1) / 2).astype(int), 0, N - 1)
    return a[i, j]


g = (np.arange(N) - (N - 1) / 2) / (N / 2) * R0 * 1.02
X, Z = np.meshgrid(g, -g)
RR = np.hypot(X, Z)
discs = []
for side in (-1, 1):
    col, dep = np.zeros((N, N, 3)), np.full((N, N), np.nan)
    for a in range(N):
        for b in range(N):
            if RR[a, b] < R0 * 1.01:
                r = shoot((C[0] + X[a, b], C[1] + side, C[2] + Z[a, b]), (0, -side, 0))
                if r:
                    dep[a, b], col[a, b] = (r[0][1] - C[1]) * side, r[1]
    flat = np.nanmedian(dep)
    chip = np.nan_to_num(np.clip(flat - dep, 0, CHIP) * (flat - dep > 0.004), nan=0)
    ang = np.degrees(np.arctan2(Z, X))
    slit = (side < 0) & (ang > 160) & (ang < 175) & (RR < R0 * 0.93)
    chip[slit | (RR < R0 * 0.72)] = 0
    # чистое: выше балок, без опоры оси, щели и сколов (сколы — только на своём месте)
    ok = (Z > -0.018) & (RR < R0) & ~((np.abs(X) < 0.095) & (Z < 0.05)) & (RR > 0.052) & ~slit
    ok |= (Z < -0.165) & (np.abs(X) > (0.035 if side < 0 else 0)) & (RR < R0)
    own = soft(ok & ~np.isnan(dep), 7)
    spare = ok & (chip < 0.002) & (Z > -0.018) & (RR < R0 * 0.995)
    warm = col[..., 0] - col[..., 2]
    spare &= ~(soft(warm > 0.07, 3) > 0)        # бурые края сколов
    fill = np.ones((N, N, 3)) * np.median(col[spare], 0)
    for a in (100, 260, 80, 280, 130, 230, 150, 210, 180):
        w = soft(turned(spare, math.radians(a)), 9)[..., None]
        fill = fill * (1 - w) + turned(col, math.radians(a)) * w
    col = fill * (1 - own[..., None]) + col * own[..., None]
    discs.append((col, chip, flat))
M, Q = 1900, 130
col, rad = np.zeros((Q, M, 3)), np.full((Q, M), np.nan)
for a in range(Q):
    y = Y0 + (Y1 - Y0) * (a + 0.5) / Q
    for b in range(M):
        d = (math.cos(2 * math.pi * b / M), 0, math.sin(2 * math.pi * b / M))
        r = shoot((C[0] + d[0], y, C[2] + d[2]), (-d[0], 0, -d[2]))
        if r:
            rad[a, b], col[a, b] = math.hypot(r[0][0] - C[0], r[0][2] - C[2]), r[1]
rimchip = np.nan_to_num(np.clip(R0 - rad, 0, CHIP) * (R0 - rad > 0.007), nan=0)
rimchip[:12], rimchip[-12:] = np.maximum(rimchip[:12], 0), np.maximum(rimchip[-12:], 0)
b = np.arange(M)
ok = np.tile((b < 985) | (b > 1860), (Q, 1))
spare = np.tile((b > 390) & (b < 800), (Q, 1))
fill = np.ones((Q, M, 3)) * np.median(col[spare], 0)
for s in (1150, 600, 880, 1330):
    w = soft(np.roll(spare, s, 1), 12)[..., None]
    fill = fill * (1 - w) + np.roll(col, s, 1) * w
w = soft(ok, 12)[..., None]
rim = fill * (1 - w) + col * w

# --- развёртка камня: два круга, под ними обод в две полосы ---
AW, AH, PAD = 1280, 1024, 10
atlas = np.ones((AH, AW, 3)) * np.median(rim.reshape(-1, 3), 0)
for i, (c, _, _) in enumerate(discs):
    inside = (RR < R0)[..., None]
    atlas[PAD:PAD + N, PAD + i * (N + PAD):PAD + i * (N + PAD) + N] = np.where(inside, c, np.median(c[RR < R0], 0))
half = M // 2
TOP = [N + 4 * PAD, N + 4 * PAD + Q + 4 * PAD]
for k, y in enumerate(TOP):
    idx = (np.arange(-PAD, half + PAD) + k * half) % M
    row = rim[:, idx]
    atlas[y - PAD:y + Q + PAD, 0:half + 2 * PAD] = np.pad(row, ((PAD, PAD), (0, 0), (0, 0)), 'edge')
lum = atlas @ np.array([0.3, 0.59, 0.11])


def blur(a, r):
    for ax in (0, 1):
        s = np.cumsum(np.insert(np.pad(a, [(r + (ax == i and 0), r) if ax == i else (0, 0) for i in (0, 1)], 'edge'), 0, 0, ax), ax)
        n = 2 * r + 1
        a = (np.take(s, range(n, s.shape[ax]), ax) - np.take(s, range(0, s.shape[ax] - n), ax)) / n
    return a


bump = blur(lum, 1) - blur(blur(lum, 9), 9)
dy, dx = np.gradient(bump * 9.0)
nrm = np.stack([-dx, dy, np.ones_like(dx)], -1)
nrm = nrm / np.linalg.norm(nrm, axis=-1, keepdims=True) * 0.5 + 0.5


def picture(name, a, space):
    i = bpy.data.images.new(name, a.shape[1], a.shape[0], is_data=space == 'Non-Color')
    i.colorspace_settings.name = space
    i.pixels.foreach_set(np.dstack([a[::-1], np.ones(a.shape[:2])]).astype('f4').ravel())
    i.pack()
    return i


def surface(name, color, rough, metal, normal=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    t, s = m.node_tree, m.node_tree.nodes['Principled BSDF']
    n = t.nodes.new('ShaderNodeTexImage')
    n.image = color
    t.links.new(n.outputs[0], s.inputs['Base Color'])
    s.inputs['Roughness'].default_value, s.inputs['Metallic'].default_value = rough, metal
    if normal:
        n = t.nodes.new('ShaderNodeTexImage')
        n.image = normal
        k = t.nodes.new('ShaderNodeNormalMap')
        t.links.new(n.outputs[0], k.inputs['Color'])
        t.links.new(k.outputs[0], s.inputs['Normal'])
    m.use_backface_culling = True
    return m


STONE = surface('stone', picture('stone', atlas, img.colorspace_settings.name), 0.93, 0.0, picture('stone_n', nrm, 'Non-Color'))
WOOD, IRON = surface('wood', img, 0.85, 0.0), surface('iron_forged', img, 0.6, 0.7)

# --- сетка камня ---
bm = bmesh.new()
lay = bm.loops.layers.uv.new('UVMap')
rings = [0.18, 0.4, 0.6, 0.72, 0.8, 0.87, 0.93, 0.972]
angs = [2 * math.pi * s / SEG for s in range(SEG)]


def chip_at(grid, x, z):
    b_, a_ = (x / (R0 * 1.02) * N / 2 + (N - 1) / 2), (-z / (R0 * 1.02) * N / 2 + (N - 1) / 2)
    a_, b_ = int(round(a_)), int(round(b_))
    return grid[max(a_ - 3, 0):a_ + 4, max(b_ - 3, 0):b_ + 4].mean()


def rim_at(t, th):
    a_, b_ = int(t * (Q - 1)), int(round(th / (2 * math.pi) * M))
    return np.take(rimchip[max(a_ - 3, 0):a_ + 4], range(b_ - 3, b_ + 4), 1, mode='wrap').mean()


def disc_uv(i, x, z):
    u = PAD + i * (N + PAD) + (x / (R0 * 1.02) * N / 2 + N / 2)
    v = PAD + (-z / (R0 * 1.02) * N / 2 + N / 2)
    return u / AW, 1 - v / AH


rows = [0.05, 0.14, 0.27, 0.42, 0.58, 0.73, 0.86, 0.95]
edge = {}
for r_, t in enumerate(rows):
    for s, th in enumerate(angs):
        r = R0 * (0.992 if r_ in (0, len(rows) - 1) else 1) - rim_at(t, th)
        edge[r_, s] = bm.verts.new((r * math.cos(th), (Y0 + (Y1 - Y0) * t) - C[1], r * math.sin(th)))
for r_ in range(len(rows) - 1):
    for s in range(SEG):
        q = [edge[r_, s], edge[r_, (s + 1) % SEG], edge[r_ + 1, (s + 1) % SEG], edge[r_ + 1, s]]
        f = bm.faces.new(q)
        k = 0 if s < SEG // 2 else 1
        for l, (ds, rr) in zip(f.loops, ((0, r_), (1, r_), (1, r_ + 1), (0, r_ + 1))):
            l[lay].uv = ((PAD + (s + ds - k * SEG // 2) / SEG * M) / AW, 1 - (TOP[k] + rows[rr] * Q) / AH)
for i, (_, chip, flat) in enumerate(discs):
    side = -1 if i == 0 else 1
    last = 0 if i == 0 else len(rows) - 1
    mid = bm.verts.new((0, side * flat, 0))
    grid = []
    for k, f_ in enumerate(rings):
        line = []
        for s, th in enumerate(angs):
            r = R0 * f_
            if k == len(rings) - 1:
                r = min(r, edge[last, s].co.xz.length - 0.004)
            x, z = r * math.cos(th), r * math.sin(th)
            line.append(bm.verts.new((x, side * (flat - chip_at(chip, x, z)), z)))
        grid.append(line)
    grid.append([edge[last, s] for s in range(SEG)])

    def face(vs):
        f = bm.faces.new(vs if side < 0 else vs[::-1])
        for l in f.loops:
            l[lay].uv = disc_uv(i, l.vert.co.x, l.vert.co.z)
    for s in range(SEG):
        face([mid, grid[0][s], grid[0][(s + 1) % SEG]])
        for k in range(len(grid) - 1):
            face([grid[k][s], grid[k + 1][s], grid[k + 1][(s + 1) % SEG], grid[k][(s + 1) % SEG]])
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
print('камень: открытых рёбер', sum(e.is_boundary for e in bm.edges), 'граней', len(bm.faces))
sm = bpy.data.meshes.new('Stone')
bm.to_mesh(sm)
sm.materials.append(STONE)
stone_ob = bpy.data.objects.new('Stone', sm)
bpy.context.scene.collection.objects.link(stone_ob)
stone_ob.location = C

# --- 2. и 3. остальные куски по частям ---
AX = Vector((C[0], 0, C[2]))
size = lambda k: box[k][1] - box[k][0]
mid_ = lambda k: (box[k][0] + box[k][1]) / 2
near = lambda k, x, y, z, d: np.abs(mid_(k) - np.array((x, y, z))).max() < d
beam = next(k for k in order if near(k, 0.003, 0.109, 0.553, 0.02) and size(k)[0] > 0.6 and size(k)[1] > 0.25)
crank = next(k for k in order if near(k, 0.004, -0.20, 0.52, 0.03) and size(k)[1] > 0.3)
rod = next(k for k in order if near(k, 0.005, -0.354, 0.23, 0.03) and size(k)[2] > 0.4)
where = {}
for k in order[1:]:
    m = mid_(k)
    if k == beam:
        continue
    if k == rod:
        where[k] = 'Rod'
    elif m[2] < 0.06 and m[1] < -0.15 and size(k)[2] < 0.1:
        where[k] = 'Treadle'
    elif k == crank or (np.hypot(m[0] - C[0], m[2] - C[2]) < 0.02 and np.hypot(size(k)[0], size(k)[2]) < 0.14 and not (size(k)[0] > 0.12)):
        where[k] = 'Wheel'
    else:
        where[k] = 'Frame'
wood = {k for k in where if where[k] == 'Frame' and size(k).max() > 0.17 and len(faces[k]) <= 140}
wood |= {k for k in where if where[k] == 'Treadle' and size(k)[0] > 0.3}
wires = {k for k in where if where[k] == 'Frame' and len(faces[k]) < 60 and sorted(size(k))[1] < 0.02}    # обрезки-проволоки
for k in where:
    print(where[k], 'дерево' if k in wood else 'проволока' if k in wires else 'железо', len(faces[k]), box[k][0].round(3), box[k][1].round(3))


def piece(ks, name, mat):
    c = bpy.data.objects.new(name, me.copy())
    bpy.context.scene.collection.objects.link(c)
    b_ = bmesh.new()
    b_.from_mesh(c.data)
    b_.verts.ensure_lookup_table()
    ks = set(ks)
    bmesh.ops.delete(b_, geom=[b_.verts[i] for i in range(len(co)) if part[i] not in ks], context='VERTS')
    b_.to_mesh(c.data)
    c.data.materials.clear()
    c.data.materials.append(mat)
    return c


groups = {}
for name in ('Frame', 'Wheel', 'Rod', 'Treadle'):
    for mat, test in ((WOOD, True), (IRON, False)):
        ks = [k for k in where if where[k] == name and (k in wood) == test and k not in wires]
        if ks:
            groups.setdefault(name, []).append(piece(ks, name + mat.name, mat))
groups['Wheel'].append(stone_ob)
# торцевые перекладины — нижняя перекладина, уменьшенная на их место
low = min((k for k in wood if where[k] == 'Frame' and size(k)[1] > size(k)[0] and size(k)[1] > 0.2 and size(k)[2] < 0.2), key=lambda k: mid_(k)[2])
for x0, x1 in ((-0.372, -0.312), (0.318, 0.378)):
    c = piece([low], 'End', WOOD)
    a_, b_ = Vector(box[low][0]), Vector(box[low][1])
    s = [(p - q) / (d - e) for p, q, d, e in zip((x1, 0.215, 0.597), (x0, 0.0, 0.512), b_, a_)]
    c.data.transform(Matrix.Translation((x0, 0.0, 0.512)) @ Matrix.Diagonal((*s, 1)) @ Matrix.Translation(-a_))
    groups['Frame'].append(c)
# кривошип: середина трубы ближе к оси, сечение не сплющено
ob = next(x for x in groups['Wheel'] if x.name.startswith('Wheeliron'))
v = co[part == crank]
ys = np.linspace(v[:, 1].min(), v[:, 1].max(), 25)
cz = np.array([(lambda q: (q.min() + q.max()) / 2)(v[np.abs(v[:, 1] - y) < 0.012][:, 2]) for y in ys])
cz = np.maximum.accumulate(cz)
pin = Vector((C[0], mid_(rod)[1], cz[1]))
k_ = CRANK / (C[2] - pin.z)
own = {tuple(c.round(5)) for c in v}
for w_ in ob.data.vertices:
    if tuple(np.array(w_.co).round(5)) in own:
        w_.co.z += (1 - k_) * (C[2] - np.interp(w_.co.y, ys, cz))
lift = C[2] - CRANK - pin.z
foot = 0.03
for w_ in groups['Rod'][0].data.vertices:
    t = min(max((w_.co.z - 0.08) / (pin.z - 0.05 - 0.08), 0), 1)
    w_.co.z += lift * t
print('палец кривошипа был', [round(x, 3) for x in pin], 'плечо', round(C[2] - pin.z, 3), '->', CRANK)
hinge = Vector((-0.418, -0.265, foot))
heart = {'Frame': Vector(), 'Wheel': Vector(C), 'Rod': Vector((C[0], pin.y, C[2] - CRANK)), 'Treadle': hinge}
bpy.data.objects.remove(o)
for name, obs in groups.items():
    bpy.ops.object.select_all(action='DESELECT')
    for x in obs:
        x.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    x = bpy.context.view_layer.objects.active
    x.name = x.data.name = name
    x.data.transform(Matrix.Translation(-heart[name]) @ x.matrix_world)
    x.matrix_world = Matrix.Translation(heart[name])
    for p in x.data.polygons:
        p.use_smooth = True
    x.data.set_sharp_from_angle(angle=0.7)
    print(name, len(x.data.polygons), [round(c, 3) for c in heart[name]])
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_animations=False, export_yup=True, export_image_format='AUTO')
if save:
    bpy.ops.wm.save_as_mainfile(filepath=save)
print('OK', out)
