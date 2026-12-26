"""Общее для первых кадров video2rig: модель игры, поза по точкам, хват, простые предметы (образец — chapel_smith/build_start.py).
Оси Blender: персонаж смотрит на −Y, его левая сторона — +X, пол — z = 0, метры."""
import math

import bpy
from mathutils import Matrix, Vector

arm = body = None


def load(glb, height, name):
    """Модель игры (рост 1) — в метрах, без родителей и поворотов, кости с «_» вместо «:»."""
    global arm, body
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=glb)
    if 'Icosphere' in bpy.data.objects:     # форма костей от импорта
        bpy.data.objects.remove(bpy.data.objects['Icosphere'])
    arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
    body = next(o for o in bpy.data.objects if o.type == 'MESH')
    arm.name = name
    for pb in arm.pose.bones:
        pb.custom_shape = None
        pb.name = pb.name.replace(':', '_')
    for o in (arm, body):
        m = Matrix.Scale(height, 4) @ o.matrix_world
        if o is body:
            o.data.transform(m, shape_keys=True)
        else:
            o.data.transform(m)
        o.parent = None
        o.matrix_world = Matrix()
    body.parent = arm
    drop_volume()
    return arm, body


def drop_volume():
    """Кости Volume-… (tools/characters/rig/volume_bones.py) в игре ведёт KeepVolume, здесь их вести некому: вес — обычным двум костям."""
    groups = {g.index: g.name for g in body.vertex_groups}
    extra = [n for n in groups.values() if n.startswith('Volume-')]
    if not extra:
        return
    share = {}
    for n in extra:
        _, target, _, bend = n.split('-')
        side = 'Left' if target.startswith('Left') else 'Right'
        a, b = (side + 'Arm', side + 'ForeArm') if 'Lower' in target else (side + 'Shoulder', side + 'Arm')
        share[n] = (('mixamorig_' + a, 1 - int(bend) / 100), ('mixamorig_' + b, int(bend) / 100))
    for v in body.data.vertices:
        for n, w in [(groups[g.group], g.weight) for g in v.groups]:
            for bone_name, k in share.get(n, ()):
                if w * k > 0:
                    body.vertex_groups[bone_name].add([v.index], w * k, 'ADD')
    for n in extra:
        body.vertex_groups.remove(body.vertex_groups[n])
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='EDIT')
    for n in extra:
        arm.data.edit_bones.remove(arm.data.edit_bones[n])
    bpy.ops.object.mode_set(mode='OBJECT')


def bone(n):
    return arm.pose.bones['mixamorig_' + n]


def update():
    bpy.context.view_layer.update()


def rotate(name, axis, angle):
    b = bone(name)
    update()
    p = b.head.copy()
    b.matrix = Matrix.Translation(p) @ Matrix.Rotation(angle, 4, Vector(axis)) @ Matrix.Translation(-p) @ b.matrix
    update()


def aim(name, child, direction):
    update()
    q = (bone(child).head - bone(name).head).rotation_difference(Vector(direction))
    axis, angle = q.to_axis_angle()
    rotate(name, axis, angle)


def reach(side, wrist, elbow):
    """Плечо и предплечье — так, чтобы кисть пришла в точку; elbow — куда смотрит локоть."""
    update()
    a, b, c = bone(side + 'Arm').head.copy(), bone(side + 'ForeArm').head.copy(), bone(side + 'Hand').head.copy()
    up, low = (b - a).length, (c - b).length
    way = Vector(wrist) - a
    d = min(way.length, (up + low) * 0.995)
    way.normalize()
    side_way = Vector(elbow) - way * Vector(elbow).dot(way)
    side_way.normalize()
    k = (up * up + d * d - low * low) / (2 * d)
    joint = a + way * k + side_way * math.sqrt(max(up * up - k * k, 0))
    aim(side + 'Arm', side + 'ForeArm', joint - a)
    aim(side + 'ForeArm', side + 'Hand', a + way * d - joint)


def hand(side, fingers, palm):
    """Пальцы и ладонь — по направлениям."""
    update()
    f = (bone(side + 'HandMiddle1').head - bone(side + 'Hand').head).normalized()
    u = bone(side + 'HandIndex1').head - bone(side + 'HandPinky1').head
    u = (u - f * u.dot(f)).normalized()
    n = u.cross(f) if side == 'Right' else f.cross(u)
    F = Vector(fingers).normalized()
    N = Vector(palm)
    N = (N - F * N.dot(F)).normalized()
    U = F.cross(N) if side == 'Right' else N.cross(F)
    turn = Matrix((F, U, N)).transposed() @ Matrix((f, u, n)).transposed().inverted()
    b = bone(side + 'Hand')
    b.matrix = Matrix.Translation(b.head) @ turn.to_4x4() @ Matrix.Translation(-b.head) @ b.matrix
    update()
    return F, U, N


def curl(side, n, angles, thumb=0.0):
    """Согнуть пальцы к ладони: ось — поперёк пальца, у рига Tripo оси костей у рук разные."""
    for finger in ('Index', 'Middle', 'Ring', 'Pinky'):
        for i, a in enumerate(angles):
            b = f'{side}Hand{finger}{i + 1}'
            update()
            d = (bone(f'{side}Hand{finger}{i + 2}').head - bone(b).head).normalized()
            normal = n if i == 0 else normal
            axis = d.cross(normal).normalized()
            turn = Matrix.Rotation(math.radians(a), 3, axis)
            rotate(b, axis, math.radians(a))
            normal = turn @ normal
    if thumb:
        for i in (1, 2):
            b = f'{side}HandThumb{i}'
            update()
            d = (bone(f'{side}HandThumb{i + 1}').head - bone(b).head).normalized()
            goal = (bone(f'{side}HandIndex2').head - bone(b).head).normalized()
            rotate(b, d.cross(goal).normalized(), math.radians(thumb))


def material(name, color, rough=0.5, metal=0.0, glow=0.0, alpha=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    s = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    s.inputs['Base Color'].default_value = (*color, 1)
    s.inputs['Roughness'].default_value = rough
    s.inputs['Metallic'].default_value = metal
    s.inputs['Emission Color'].default_value = (*color, 1)
    s.inputs['Emission Strength'].default_value = glow
    return m


def rod(name, a, b, r, mat, r2=None):
    a, b = Vector(a), Vector(b)
    bpy.ops.mesh.primitive_cone_add(vertices=20, radius1=r, radius2=r if r2 is None else r2, depth=(b - a).length)
    o = bpy.context.object
    o.name = name
    o.matrix_world = Matrix.Translation((a + b) / 2) @ Vector((0, 0, 1)).rotation_difference(b - a).to_matrix().to_4x4()
    o.data.materials.append(mat)
    return o


def ball(name, at, size, mat):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=28, ring_count=18, location=at)
    o = bpy.context.object
    o.name, o.scale = name, size
    bpy.ops.object.shade_smooth()
    o.data.materials.append(mat)
    return o


def grip(side, shaft, palm, angles=(52, 62, 38), thumb=20):
    """Кулак на рукояти: рукоять идёт поперёк пальцев, к большому пальцу. Возвращает середину хвата и её направление."""
    u = Vector(shaft).normalized()
    n = Vector(palm)
    n = (n - u * n.dot(u)).normalized()
    _, u, n = hand(side, n.cross(u) if side == 'Right' else u.cross(n), n)
    curl(side, n, angles, thumb)
    update()
    return (bone(side + 'HandIndex1').head + bone(side + 'HandPinky1').head) / 2 + n * 0.035, u


def hold(side, far, length, shaft, palm, elbow):
    """Рука держит рукоять так, что её дальний конец (length от хвата) — в точке far."""
    u = Vector(shaft).normalized()
    wrist = Vector(far) - u * length
    for _ in range(4):
        reach(side, wrist, elbow)
        _, axis, n = hand(side, Vector(palm).cross(u) if side == 'Right' else u.cross(Vector(palm)), palm)
        at = (bone(side + 'HandIndex1').head + bone(side + 'HandPinky1').head) / 2 + n * 0.035
        wrist += Vector(far) - (at + u * length)
    return grip(side, shaft, palm)


def model(name, path, scale, place):
    """Предмет игры: place — матрица, куда встаёт его начало (оси файла — уже Blender)."""
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = set(bpy.data.objects) - before
    o = next(x for x in new if x.type == 'MESH')
    o.data.transform(o.matrix_world)
    o.parent = None
    o.matrix_world = Matrix()
    for x in new - {o}:
        bpy.data.objects.remove(x)
    o.data.transform(place @ Matrix.Scale(scale, 4))
    o.name = name
    return o


def low():
    """Самая нижняя точка тела в позе."""
    update()
    ev = body.evaluated_get(bpy.context.evaluated_depsgraph_get())
    return min((body.matrix_world @ v.co).z for v in ev.data.vertices)


def lift(dz, dy=0.0):
    b = bone('Hips')
    b.matrix = Matrix.Translation((0, dy, dz)) @ b.matrix
    update()


def drape(rest, zone, half, blend, front=9.0, belly=0.16):
    """Подол фартука ложится на колени: по верху бёдер, между коленями провис, за коленями свисает.
    rest — вершины до позы; zone — высоты подола в позе покоя, half — его полуширина, front — только то, что ближе к зрителю;
    blend — на каких высотах подол отделяется от пояса, belly — выше таза на столько уже живот, а не колени. Запекает сетку: только для картинки, не для рига."""
    leather = [m.name.startswith('leather') for m in body.data.materials]
    own = set()
    for p in body.data.polygons:
        if leather[p.material_index]:
            own.update(p.vertices)
    z = rest
    skirt = {i for i in own if zone[0] < z[i][2] < zone[1] and abs(z[i][0]) < half and z[i][1] < front}
    # предметы на поясе — отдельные куски: оставить только самый большой связный кусок подола
    links = {i: [] for i in skirt}
    seen = {}
    for i in skirt:
        key = tuple(round(c, 5) for c in z[i])
        if key in seen:
            links[i].append(seen[key]); links[seen[key]].append(i)
        else:
            seen[key] = i
    for e in body.data.edges:
        a, b = e.vertices
        if a in skirt and b in skirt:
            links[a].append(b); links[b].append(a)
    best, left = set(), set(skirt)
    while left:
        stack, part = [left.pop()], set()
        while stack:
            v = stack.pop()
            part.add(v)
            for w in links[v]:
                if w in left:
                    left.discard(w); stack.append(w)
        if len(part) > len(best):
            best = part
    print('подол: точек', len(best))
    deps = bpy.context.evaluated_depsgraph_get()
    posed = bpy.data.meshes.new_from_object(body.evaluated_get(deps))
    legs = bpy.data.objects.new('LegsHit', posed.copy())
    bpy.context.scene.collection.objects.link(legs)
    import bmesh
    bm = bmesh.new(); bm.from_mesh(legs.data); bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in best], context='VERTS')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z > bone('Hips').head.z + belly], context='VERTS')
    bm.to_mesh(legs.data); bm.free()
    import numpy as np
    from mathutils.bvhtree import BVHTree
    bm = bmesh.new(); bm.from_mesh(legs.data)
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    bpy.data.objects.remove(legs)
    # высота того, на чём лежит подол: лучи сверху, между коленями — провис
    xs = np.arange(-0.42, 0.421, 0.01)
    knee = min(bone('LeftLeg').head.y, bone('RightLeg').head.y) - 0.035
    ys = np.arange(knee, bone('Hips').head.y + 0.05, 0.01)
    top = np.full((len(ys), len(xs)), np.nan)
    for a, y in enumerate(ys):
        for b, x in enumerate(xs):
            h = tree.ray_cast(Vector((x, y, 3)), Vector((0, 0, -1)))[0]
            if h and h.z > min(bone('LeftLeg').head.z, bone('RightLeg').head.z) + 0.02:
                top[a, b] = h.z
        good = ~np.isnan(top[a])
        if good.sum() > 1:
            f = np.interp(xs, xs[good], top[a][good])
            gap = np.interp(xs, xs[good], np.zeros(good.sum()))
            run = np.zeros(len(xs))
            for b in range(len(xs)):        # расстояние до ближайшего бедра — глубина провиса
                run[b] = np.abs(xs[good] - xs[b]).min()
            top[a] = f - np.where(good, 0, np.minimum(run * 0.45, 0.05))
    full = np.nonzero(~np.isnan(top).any(1))[0]
    top = top[full[np.abs(full[None] - np.arange(len(ys))[:, None]).argmin(1)]]     # пустой ряд — как ближайший
    for _ in range(3):
        q = np.pad(top, 1, mode='edge')
        top = np.maximum(top, (q[:-2, 1:-1] + q[2:, 1:-1] + q[1:-1, :-2] + q[1:-1, 2:]) / 4)

    def lie(x, y):
        a = min(max((y - ys[0]) / 0.01, 0), len(ys) - 1.001)
        b = min(max((x - xs[0]) / 0.01, 0), len(xs) - 1.001)
        a0, b0 = int(a), int(b)
        u, v = a - a0, b - b0
        return ((top[a0, b0] * (1 - v) + top[a0, b0 + 1] * v) * (1 - u) + (top[a0 + 1, b0] * (1 - v) + top[a0 + 1, b0 + 1] * v) * u)

    inv = {}
    for i in best:                          # низ листа в каждой клетке: толщина подола сохраняется
        c = posed.vertices[i].co
        key = (round(c.x / 0.03), round(c.y / 0.03))
        inv[key] = min(inv.get(key, 9), c.z)
    for i in best:
        c = posed.vertices[i].co
        key = (round(c.x / 0.03), round(c.y / 0.03))
        thick = min(c.z - inv[key], 0.022) + 0.008
        w = min(max((blend[1] - z[i][2]) / (blend[1] - blend[0]), 0), 1)
        w = w * w * (3 - 2 * w)
        over = max(ys[0] - c.y, 0)          # что за коленями — свисает по дуге
        bend = min(over, 0.06)
        n = Vector((c.x, max(c.y, ys[0]) - 0.04 * math.sin(bend / 0.06 * math.pi / 2) - (thick if over else 0),
                    lie(c.x, max(c.y, ys[0])) + thick * (1 - bend / 0.06) - 0.035 * (1 - math.cos(bend / 0.06 * math.pi / 2)) - max(over - 0.06, 0)))
        posed.vertices[i].co = c.lerp(n, w)
    follow_skirt(rest, best, body.evaluated_get(deps).data, posed, zone)
    body.modifiers.clear()
    body.data = posed


def follow_skirt(rest, skirt, before, posed, zone, near=0.012, small=600):
    """Заклёпки и пряжки на подоле — отдельные куски: едут вместе с ближней точкой подола, иначе висят в воздухе."""
    from mathutils.kdtree import KDTree
    tree = KDTree(len(skirt))
    for i in skirt:
        tree.insert(Vector(rest[i]), i)
    tree.balance()
    up = list(range(len(rest)))

    def root(i):
        while up[i] != i:
            up[i] = up[up[i]]
            i = up[i]
        return i

    seen = {}
    for i, p in enumerate(rest):            # швы развёртки: точки одного места — один кусок
        j = seen.setdefault(tuple(round(c, 5) for c in p), i)
        up[root(i)] = root(j)
    for e in body.data.edges:
        up[root(e.vertices[0])] = root(e.vertices[1])
    parts = {}
    for i in range(len(rest)):
        parts.setdefault(root(i), []).append(i)
    moved = 0
    for part in parts.values():
        if len(part) > small or skirt & set(part) or not zone[0] < rest[part[0]][2] < zone[1]:
            continue
        d, i = min((tree.find(Vector(rest[k]))[2], tree.find(Vector(rest[k]))[1]) for k in part)
        if d > near:
            continue
        shift = posed.vertices[i].co - before.vertices[i].co
        if shift.length > 1e-4:
            moved += 1
            for k in part:
                posed.vertices[k].co = posed.vertices[k].co + shift
    print('кусков вместе с подолом', moved)
