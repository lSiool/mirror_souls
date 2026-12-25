r"""Стекольщик для video2rig: модель игры в позе первого кадра, предметы — в руках.
  "$MS_BLENDER" -b --factory-startup --python build_start.py -- <glassblower.glb> <wipe|figure|mirror> <out.blend> [rig]
wipe — склянка и тряпка, figure — сидит на табурете, стеклянная фигурка на пруте и пинцет над горелкой, mirror — пустые руки.
rig — без укладки подола: она запекает сетку, а export_rig и обучению читателя нужен живой скелет.
Потом: blender/render_start.py -- --out <проект>/start --margin 1.3 (одинаково у всех трёх)."""
import math
import pathlib
import sys

import bpy
from mathutils import Matrix, Vector

glb, scene, out = sys.argv[sys.argv.index('--') + 1:][:3]
HEIGHT = 1.75
STOOL = str(pathlib.Path(__file__).resolve().parents[4] / 'assets/props/stool/prop_stool.glb')
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=glb)
if 'Icosphere' in bpy.data.objects:     # форма костей от импорта
    bpy.data.objects.remove(bpy.data.objects['Icosphere'])
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
body = next(o for o in bpy.data.objects if o.type == 'MESH')
arm.name = 'Glassblower_Rig'
for pb in arm.pose.bones:
    pb.custom_shape = None
    pb.name = pb.name.replace(':', '_')
for o in (arm, body):
    o.data.transform(Matrix.Scale(HEIGHT, 4) @ o.matrix_world)
    o.parent = None
    o.matrix_world = Matrix()
body.parent = arm
bone = lambda n: arm.pose.bones['mixamorig_' + n]
update = bpy.context.view_layer.update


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


SEAT = 0.46                     # табурет в игре (build_village.py)
TABLE = 0.78                    # и столешница
if scene == 'figure':           # сидит на табурете: бёдра вперёд, голени вниз, таз — чтобы подошвы стояли на полу
    foot = min((body.matrix_world @ v.co).z for v in body.data.vertices)
    ankle = bone('LeftFoot').head.z - foot
    for s, k in (('Left', 1), ('Right', -1)):
        aim(s + 'UpLeg', s + 'Leg', (k * 0.30, -1, -0.10))
        aim(s + 'Leg', s + 'Foot', (k * 0.04, 0.06, -1))
        aim(s + 'Foot', s + 'ToeBase', (k * 0.18, -1, -0.62))
    update()
    b = bone('Hips')
    b.matrix = Matrix.Translation((0, 0.12, ankle + foot - bone('LeftFoot').head.z)) @ b.matrix
    update()
    print('таз на высоте', round(b.head.z, 3), 'сиденье', SEAT)
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=STOOL)
    st = next(o for o in set(bpy.data.objects) - before if o.type == 'MESH')
    st.name = 'Stool'
    st.data.transform(st.matrix_world)
    st.matrix_world = Matrix()
    zs = [v.co.z for v in st.data.vertices]
    k = SEAT / (max(zs) - min(zs))
    st.data.transform(Matrix.Translation((0, bone('Hips').head.y + 0.02, foot)) @ Matrix.Scale(k, 4) @ Matrix.Translation((0, 0, -min(zs))))
def drape():
    """Подол фартука ложится на колени: по верху бёдер, между коленями провис, за коленями свисает."""
    leather = [m.name.startswith('leather') for m in body.data.materials]
    own = set()
    for p in body.data.polygons:
        if leather[p.material_index]:
            own.update(p.vertices)
    z = REST
    skirt = {i for i in own if 0.40 < z[i][2] < 0.93 and abs(z[i][0]) < 0.34}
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
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z > bone('Hips').head.z + 0.16], context='VERTS')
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
            if h and h.z > bone('Hips').head.z - 0.02:
                top[a, b] = h.z
        good = ~np.isnan(top[a])
        if good.sum() > 1:
            f = np.interp(xs, xs[good], top[a][good])
            gap = np.interp(xs, xs[good], np.zeros(good.sum()))
            run = np.zeros(len(xs))
            for b in range(len(xs)):        # расстояние до ближайшего бедра — глубина провиса
                run[b] = np.abs(xs[good] - xs[b]).min()
            top[a] = f - np.where(good, 0, np.minimum(run * 0.45, 0.05))
    for a in range(len(ys)):
        if np.isnan(top[a]).any():
            top[a] = top[a - 1] if a else np.nanmax(top)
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
        w = min(max((0.88 - z[i][2]) / 0.12, 0), 1)
        w = w * w * (3 - 2 * w)
        over = max(ys[0] - c.y, 0)          # что за коленями — свисает по дуге
        bend = min(over, 0.06)
        n = Vector((c.x, max(c.y, ys[0]) - 0.04 * math.sin(bend / 0.06 * math.pi / 2) - (thick if over else 0),
                    lie(c.x, max(c.y, ys[0])) + thick * (1 - bend / 0.06) - 0.035 * (1 - math.cos(bend / 0.06 * math.pi / 2)) - max(over - 0.06, 0)))
        posed.vertices[i].co = c.lerp(n, w)
    body.modifiers.clear()
    body.data = posed


REST = [tuple(v.co) for v in body.data.vertices]
for s, k in (('Left', 1), ('Right', -1)) if scene != 'figure' else ():       # ноги чуть уже, чем в развороте
    aim(s + 'UpLeg', s + 'Leg', (k * 0.05, -0.02, -1))
    aim(s + 'Leg', s + 'Foot', (k * 0.05, 0.05, -1))
low = min((body.matrix_world @ v.co).z for v in body.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.vertices)

if scene == 'mirror':
    for s, k in (('Left', 1), ('Right', -1)):
        aim(s + 'Arm', s + 'ForeArm', (k * 0.24, 0.02, -1))
        aim(s + 'ForeArm', s + 'Hand', (k * 0.12, -0.2, -1))
        _, _, n = hand(s, (k * 0.05, -0.15, -1), (-k, 0.1, 0))
        curl(s, n, (15, 20, 15))
elif scene == 'wipe':
    glass, rag = material('glass', (0.16, 0.42, 0.30), 0.08), material('rag', (0.42, 0.33, 0.24), 0.95)
    reach('Left', (0.13, -0.36, 1.18), (0.8, 0.3, -1))
    _, _, n = hand('Left', (-0.75, -0.55, 0.25), (-0.2, 0.5, 1))
    curl('Left', n, (28, 38, 25), 12)
    update()
    c = (bone('LeftHandMiddle2').head + bone('LeftHandThumb3').head) / 2 + Vector((-0.005, -0.005, 0.045))
    ball('Flask', c, (0.052, 0.052, 0.055), glass)
    rod('FlaskNeck', c + Vector((0, 0, 0.045)), c + Vector((0, 0, 0.12)), 0.017, glass, 0.014)
    rod('FlaskLip', c + Vector((0, 0, 0.118)), c + Vector((0, 0, 0.13)), 0.022, glass)
    reach('Right', (-0.19, -0.34, 1.22), (-0.9, 0.3, -1))
    _, _, n = hand('Right', (0.85, -0.45, 0.05), (0.25, 0.5, -0.6))
    curl('Right', n, (30, 40, 25), 12)
    update()
    r = (bone('RightHandMiddle2').head + bone('RightHandThumb3').head) / 2
    ball('Rag', r + Vector((0.01, -0.005, -0.01)), (0.05, 0.035, 0.035), rag)
    # свисающий край тряпки: полотно в складках, собранное в кулаке
    rows, cols = 16, 24
    verts = []
    for i in range(rows + 1):
        d = i / rows
        for j in range(cols + 1):
            s = j / cols - 0.5
            wide = 0.05 + 0.13 * d
            verts.append(r + Vector((s * wide, -0.01 + 0.018 * math.sin(s * 21 + d * 2) * (0.3 + d), 0.01 - d * (0.17 - 0.05 * abs(s) * 2))))
    mesh = bpy.data.meshes.new('RagCloth')
    mesh.from_pydata(verts, [], [(i * (cols + 1) + j, i * (cols + 1) + j + 1, (i + 1) * (cols + 1) + j + 1, (i + 1) * (cols + 1) + j)
                                 for i in range(rows) for j in range(cols)])
    cloth = bpy.data.objects.new('RagCloth', mesh)
    bpy.context.scene.collection.objects.link(cloth)
    mesh.materials.append(rag)
    for f in mesh.polygons:
        f.use_smooth = True
    cloth.modifiers.new('thick', 'SOLIDIFY').thickness = 0.003
    rotate('Head', (1, 0, 0), math.radians(14))
elif scene == 'figure':
    iron, brass = material('iron', (0.10, 0.10, 0.11), 0.45, 1), material('brass', (0.55, 0.38, 0.13), 0.35, 1)
    glass, hot = material('glass', (0.35, 0.62, 0.55), 0.06), material('hot', (1.0, 0.33, 0.06), 0.4, 0, 3)
    flame = material('flame', (0.25, 0.45, 1.0), 0.5, 0, 6)
    rotate('Spine', (1, 0, 0), math.radians(9))
    rotate('Head', (1, 0, 0), math.radians(16))
    y = bone('Hips').head.y - 0.50              # горелка на краю стола, перед коленями
    top = low + TABLE
    tip = Vector((0.0, y, top + 0.235))
    reach('Left', (0.21, y + 0.13, top + 0.13), (0.9, 0.3, -1))
    _, _, n = hand('Left', (-0.55, -0.8, 0.1), (-0.5, 0.5, 0.6))
    curl('Left', n, (48, 60, 35), 18)
    update()
    g = (bone('LeftHandIndex2').head + bone('LeftHandRing2').head) / 2 + n * 0.028
    way = (tip - g).normalized()
    rod('Rod', g - way * 0.13, tip, 0.006, iron)
    ball('FigureBody', tip + way * 0.02, (0.024, 0.032, 0.022), glass)
    ball('FigureHead', tip + Vector((-0.028, -0.004, 0.022)), (0.014, 0.014, 0.013), glass)
    rod('FigureTail', tip + Vector((0.012, 0, 0.012)), tip + Vector((0.03, 0, 0.05)), 0.006, glass, 0.002)
    ball('FigureHot', tip + Vector((-0.045, -0.004, 0.02)), (0.008, 0.008, 0.008), hot)
    reach('Right', (-0.23, y + 0.13, top + 0.19), (-0.9, 0.3, -1))
    _, _, n = hand('Right', (0.7, -0.65, 0.1), (0.5, 0.45, -0.4))
    curl('Right', n, (42, 45, 25), 18)
    update()
    p = (bone('RightHandIndex3').head + bone('RightHandThumb3').head) / 2
    goal = tip + Vector((-0.05, -0.004, 0.022))
    for i, k in enumerate((-1, 1)):
        rod(f'Tweezers{i}', p - (goal - p).normalized() * 0.07, goal + Vector((0, 0, 0.007 * k)), 0.004, iron, 0.002)
    base = Vector((0.0, y, low))                # вместо стола — тонкая стойка той же высоты: стол закрыл бы ноги
    rod('StandFoot', base, base + Vector((0, 0, 0.03)), 0.12, iron, 0.10)
    rod('Stand', base + Vector((0, 0, 0.03)), base + Vector((0, 0, TABLE)), 0.013, iron)
    rod('Lamp', base + Vector((0, 0, TABLE)), base + Vector((0, 0, TABLE + 0.08)), 0.045, brass, 0.02)
    ball('Flame', base + Vector((0, 0, TABLE + 0.125)), (0.011, 0.011, 0.045), flame)
    st.data.transform(Matrix.Translation((0, 0, low - foot)))
    if 'rig' not in sys.argv:
        drape()
bpy.ops.wm.save_as_mainfile(filepath=out)
