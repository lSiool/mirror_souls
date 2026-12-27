r"""Часовня: модель автора из Tripo -> закрытая со всех сторон, со статуями в нишах.

  "$MS_BLENDER" -b --python fix_chapel.py -- <chapel_tripo.glb> <выход.glb> <витраж ниши.png> [<статуя слева.glb> <статуя справа.glb>]

У модели стены — листы без толщины, и между ними щели: справа от входа, под коньком, под навесами, верхний этаж сзади.
Внутрь ставится подкладка — каменные стены и чердак вплотную за щелями: облик снаружи тот же, неба насквозь не видно.
Камень подкладки — кусок задней стены самой модели (снимается без света и зеркально повторяется).
Материал двусторонний: изнанка листов видна как стена, а не как дыра.
Меры — в единицах файла: высота модели 1, низ 0, перед — −Y.
"""
import math
import os
import sys
import tempfile

import bpy
import bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

a = sys.argv[sys.argv.index('--') + 1:]
src, out, window, statues = a[0], a[1], a[2], a[3:5]
STATUE_FACES = 5000
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
sc = bpy.context.scene
body = next(o for o in bpy.data.objects if o.type == 'MESH')
bpy.context.view_layer.objects.active = body
body.select_set(True)
bpy.ops.object.parent_clear(type='CLEAR_KEEP_TRANSFORM')
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
main = body.data.materials[0]


def stone_tile(size=512):
    """Кладка задней стены: снимок без света -> плитка."""
    nt = main.node_tree
    bsdf = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    end = next(n for n in nt.nodes if n.type == 'OUTPUT_MATERIAL')
    paint = bsdf.inputs['Base Color'].links[0].from_socket
    glow = nt.nodes.new('ShaderNodeEmission')
    nt.links.new(paint, glow.inputs[0])
    was = end.inputs[0].links[0].from_socket
    nt.links.new(glow.outputs[0], end.inputs[0])
    cam = bpy.data.objects.new('c', bpy.data.cameras.new('c'))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type, cam.data.ortho_scale = 'ORTHO', 0.16
    cam.location, cam.rotation_euler = (0.09, 1, 0.13), (math.pi / 2, 0, math.pi)
    sc.render.engine = 'BLENDER_EEVEE'
    sc.render.resolution_x = sc.render.resolution_y = size
    sc.view_settings.view_transform = 'Standard'
    path = os.path.join(tempfile.mkdtemp(), 'chapel_stone.png')
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    nt.links.new(was, end.inputs[0])
    nt.nodes.remove(glow)
    bpy.data.objects.remove(cam)
    im = bpy.data.images.load(path)
    im.pack()
    return im


stone = bpy.data.materials.new('chapel_stone')
stone.use_nodes = True
nt = stone.node_tree
tex = nt.nodes.new('ShaderNodeTexImage')
tex.image = stone_tile()
bs = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
nt.links.new(tex.outputs[0], bs.inputs['Base Color'])
bs.inputs['Roughness'].default_value, bs.inputs['Metallic'].default_value = 0.95, 0.0
main.use_backface_culling = stone.use_backface_culling = False
TILE = 0.16

bm = bmesh.new()
uv = bm.loops.layers.uv.new('UVMap')


def prism(profile, axis, a0, a1):
    """Призма: profile — точки сечения, axis — вдоль чего вытянута ('x', 'y', 'z')."""
    put = {'z': lambda p, t: (p[0], p[1], t), 'y': lambda p, t: (p[0], t, p[1]), 'x': lambda p, t: (t, p[0], p[1])}[axis]
    lo, hi = ([bm.verts.new(put(p, t)) for p in profile] for t in (a0, a1))
    n = len(profile)
    faces = [bm.faces.new(lo), bm.faces.new(hi)] + [bm.faces.new((lo[i], lo[(i + 1) % n], hi[(i + 1) % n], hi[i])) for i in range(n)]
    bmesh.ops.recalc_face_normals(bm, faces=faces)


# щель справа от входа: стена между порталом и правым крылом
prism([(0.040, -0.168), (0.100, -0.168), (0.100, -0.150), (0.040, -0.150)], 'z', 0.0, 0.44)
# низ: за дверной нишей, до задней стены
prism([(-0.215, -0.060), (0.236, -0.060), (0.242, 0.150), (0.150, 0.205), (0.050, 0.205), (-0.045, 0.185), (-0.215, 0.105)], 'z', 0.0, 0.262)
# второй ярус под правым скатом и навесом
prism([(-0.040, 0.26), (0.212, 0.26), (0.222, 0.345), (0.137, 0.475), (-0.040, 0.475)], 'y', -0.135, 0.165)
# под левой крышей
prism([(-0.215, 0.26), (-0.040, 0.26), (-0.040, 0.430), (-0.215, 0.430)], 'y', -0.030, 0.012)
# верхний этаж
prism([(-0.046, -0.142), (0.132, -0.142), (0.132, 0.112), (-0.046, 0.112)], 'z', 0.30, 0.697)
# левая башенка под свесом крыши
prism([(-0.126, -0.184), (-0.072, -0.184), (-0.072, -0.130), (-0.126, -0.130)], 'z', 0.684, 0.708)
# чердак: только торцы за фронтонами, вплотную к скатам изнутри (крыша посередине просела, сплошной проступал сквозь черепицу)
roof = BVHTree.FromPolygons([v.co for v in body.data.vertices], [tuple(p.vertices) for p in body.data.polygons])


def slope(side, y, z):
    """Полуширина чердака изнутри на высоте z: первый скат, а не случайная балка на полпути."""
    q, least = Vector((0.035, y, z)), 0.29 * (0.9555 - z)
    while True:
        hit = roof.ray_cast(q, Vector((side, 0, 0)))[0]
        if hit is None or abs(hit.x - 0.035) > least:
            return abs(hit.x - 0.035) if hit else least
        q = hit + Vector((side * 1e-5, 0, 0))


for y0, y1 in ((-0.1455, -0.1435), (0.0835, 0.0855)):
    sides = {-1: [], 1: []}
    for z in [0.702 + 0.012 * i for i in range(20)]:
        for side, row in sides.items():
            row.append((0.035 + side * (min(slope(side, y0, z), slope(side, y1, z)) - 0.0003), z))
    prism(sides[1] + sides[-1][::-1], 'y', y0, y1)
for f in bm.faces:
    n = f.normal
    k = max(range(3), key=lambda i: abs(n[i]))
    f.material_index = 1
    for lp in f.loops:
        p = lp.vert.co
        u, v = ((p.y, p.z), (p.x, p.z), (p.x, p.y))[k]
        lp[uv].uv = (u / TILE + 0.13 * k, v / TILE)
me = bpy.data.meshes.new('lining')
bm.to_mesh(me)
lining = bpy.data.objects.new('lining', me)
sc.collection.objects.link(lining)
me.materials.append(main)
me.materials.append(stone)

# Ниши: у модели они есть, со ступенькой и фигуркой внутри, но спереди закрыты листом стены с нарисованной статуей.
# Лист вырезается по арке, фигурка заменяется объёмной статуей.
NICHES = [
    {'glass': True, 'sheet': -0.1722, 'x': (-0.1862, -0.1388), 'z': (0.1400, 0.2900), 'top': 0.3330, 'at': (-0.1625, -0.1530), 'tall': (0.1440, 0.2690), 'old': ((-0.1715, -0.1515), (0.1525, 0.2505)), 'back': -0.1469},
    {'sheet': -0.1575, 'x': (0.1190, 0.1545), 'z': (0.1395, 0.2230), 'top': 0.2500, 'at': (0.1368, -0.1470), 'tall': (0.1405, 0.2330), 'old': ((0.1285, 0.1445), (0.1435, 0.2215)), 'back': -0.1355},
]


body.data.materials.append(stone)
amber = bpy.data.materials.new('chapel_amber')
amber.use_nodes = True
pane = amber.node_tree.nodes.new('ShaderNodeTexImage')
pane.image = bpy.data.images.load(window)
pane.image.scale(256, 768)
pane.image.pack()
bs = next(n for n in amber.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
for slot in ('Base Color', 'Emission Color'):
    amber.node_tree.links.new(pane.outputs[0], bs.inputs[slot])
bs.inputs['Emission Strength'].default_value, bs.inputs['Roughness'].default_value = 0.6, 0.6


def open_niche(n):
    b = bmesh.new()
    b.from_mesh(body.data)
    (x0, x1), (z0, z1), mid = n['x'], n['z'], (n['x'][0] + n['x'][1]) / 2
    arch = [(x0, z0), (x1, z0), (x1, z1)] + [(mid + (x1 - mid) * math.cos(t), z1 + (n['top'] - z1) * math.sin(t) ** 0.8) for t in (0.4, 0.8, 1.2)] + [(mid, n['top'])]
    arch += [(2 * mid - x, z) for x, z in arch[5:1:-1]]
    sheet = {f for f in b.faces if all(abs(v.co.y - n['sheet']) < 6e-4 for v in f.verts)
             and min(v.co.x for v in f.verts) < x1 and max(v.co.x for v in f.verts) > x0 and min(v.co.z for v in f.verts) < n['top'] and max(v.co.z for v in f.verts) > z0}
    for (ax, az), (bx, bz) in zip(arch, arch[1:] + arch[:1]):
        geom = [f for f in sheet if f.is_valid]
        geom += list({e for f in geom for e in f.edges}) + list({v for f in geom for v in f.verts})
        cut = bmesh.ops.bisect_plane(b, geom=geom, plane_co=Vector((ax, 0, az)), plane_no=Vector((bz - az, 0, ax - bx)))
        sheet = {g for g in cut['geom'] if isinstance(g, bmesh.types.BMFace)}
    inside = lambda p: all((bx - ax) * (p.z - az) - (bz - az) * (p.x - ax) > -1e-7 for (ax, az), (bx, bz) in zip(arch, arch[1:] + arch[:1]))
    gone = [f for f in sheet if f.is_valid and inside(f.calc_center_median())]
    (ox0, ox1), (oz0, oz1) = n['old']
    gone += [f for f in b.faces if f not in set(gone) and all(ox0 <= v.co.x <= ox1 and oz0 <= v.co.z <= oz1 and -0.1555 <= v.co.y <= -0.1355 for v in f.verts)]
    print('НИША', round(mid, 3), 'вырезано граней', len(gone))
    bmesh.ops.delete(b, geom=gone, context='FACES')
    # стенки ниши — тот же камень: своя развёртка у них случайная (правая была голубой)
    layer = b.loops.layers.uv.active
    b.faces.ensure_lookup_table()
    tree, seen = BVHTree.FromBMesh(b), set()
    for z in [z0 + (n['top'] - z0) * i / 60 for i in range(1, 60)]:
        for y in (n['sheet'] + 0.004, n['sheet'] + 0.012, n['sheet'] + 0.022):
            for t in range(-10, 191, 5):
                hit = tree.ray_cast(Vector((mid, y, z)), Vector((math.cos(math.radians(t)), math.sin(math.radians(t)), 0)), 0.06)
                seen.add(hit[2])
    for f in b.faces:
        if f.index in seen and all(x0 - 0.02 < v.co.x < x1 + 0.02 and -0.17 - 0.008 < v.co.y < -0.12 for v in f.verts):
            f.material_index = 1
            k = max(range(3), key=lambda i: abs(f.normal[i]))
            for lp in f.loops:
                q = lp.vert.co
                lp[layer].uv = [c / TILE for c in ((q.y, q.z), (q.x, q.z), (q.x, q.y))[k]]
    b.to_mesh(body.data)
    b.free()
    # задняя стенка: у левой — тёплый витраж, у правой — камень
    y = n['back'] - 0.0008
    wall = bpy.data.meshes.new('niche')
    wall.from_pydata([(x, y, z) for x, z in arch], [], [tuple(range(len(arch)))])
    wall.materials.append(main if not n.get('glass') else amber)
    wall.materials.append(stone)
    wall.polygons[0].material_index = 0 if n.get('glass') else 1
    lay = wall.uv_layers.new(name='UVMap')
    for lp in wall.loops:
        x, _, z = wall.vertices[lp.vertex_index].co
        lay.data[lp.index].uv = ((x - x0) / (x1 - x0), (z - z0) / (n['top'] - z0)) if n.get('glass') else (x / TILE + 0.4, z / TILE)
    o = bpy.data.objects.new('niche', wall)
    sc.collection.objects.link(o)
    parts.append(o)


parts = [body, lining]
for n in NICHES:
    open_niche(n)
for path, n in zip(statues, NICHES):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    fig = next(o for o in bpy.data.objects if o not in before and o.type == 'MESH')
    pts = [fig.matrix_world @ v.co for v in fig.data.vertices]
    lo, hi = (Vector([f(p[i] for p in pts) for i in range(3)]) for f in (min, max))
    size = (n['tall'][1] - n['tall'][0]) / (hi.z - lo.z)
    mid = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    fig.data.transform(Matrix.Translation((*n['at'], n['tall'][0])) @ Matrix.Scale(size, 4) @ Matrix.Translation(-mid) @ fig.matrix_world)
    weld = bmesh.new()                          # швы развёртки режут сетку: без склейки упрощение раскрывает щели
    weld.from_mesh(fig.data)
    bmesh.ops.remove_doubles(weld, verts=weld.verts, dist=1e-5 * (hi.z - lo.z))
    weld.to_mesh(fig.data)
    weld.free()
    thin = fig.modifiers.new('d', 'DECIMATE')
    thin.ratio = min(1.0, STATUE_FACES / len(fig.data.polygons))
    fig.parent = None
    fig.matrix_world = Matrix()
    bpy.context.view_layer.objects.active = fig
    bpy.ops.object.modifier_apply(modifier='d')
    print('СТАТУЯ', os.path.basename(path), 'ширина', round((hi.x - lo.x) * size, 4), 'глубина', round((hi.y - lo.y) * size, 4), 'граней', len(fig.data.polygons))
    parts.append(fig)
bpy.ops.object.select_all(action='DESELECT')
for o in parts:
    for layer in o.data.uv_layers[:1]:
        layer.name = 'UVMap'
    o.select_set(True)
bpy.context.view_layer.objects.active = body
bpy.ops.object.join()
body.name = 'Chapel'
# короткие имена: Godot выкладывает картинки рядом с моделью; статуям в полтора метра хватает 512
for slot, who in zip(body.data.materials, ('wall', 'stone', 'amber', 'statue_left', 'statue_right')):
    slot.name = who
    for node in slot.node_tree.nodes:
        if node.type == 'TEX_IMAGE' and node.image:
            to = {l.to_socket.name for l in node.outputs[0].links}
            kind = 'color' if to & {'Base Color', 'Emission Color'} else 'normal' if any(l.to_node.type == 'NORMAL_MAP' for l in node.outputs[0].links) else 'rough'
            node.image.name = f'{who}_{kind}'
            if who.startswith('statue') and node.image.size[0] > 512:
                node.image.scale(512, 512)
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_image_format='WEBP', export_image_quality=88, export_animations=False, export_yup=True)
print('OK', out, len(body.data.polygons), [m.name for m in body.data.materials])
