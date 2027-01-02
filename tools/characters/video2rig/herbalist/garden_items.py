r"""Вещи к движению у грядки: серпик в правой руке, срезанная трава — в левой от среза до мешочка, пень и бутон — в земле.

  "$MS_BLENDER" -b <движение.blend> --python garden_items.py -- <garden.blend|bud.blend> <выход.blend> [cut=49] [pouch=97] [lift=41 drop=53] [grab=66 lie=<stand.blend>]

Берёт вещи из сцены первого кадра (build_start.py). cut — кадр, с которого трава едет за левой рукой; pouch — кадр, когда она скрылась в мешочке.
lift, drop — с какого по какой кадр она приподнимает за край широкий лист; дальше он падает на место.
grab — кадр, когда она берёт серпик; до него он лежит на борту, как в сцене lie (хват — по последнему кадру).
"""
import math
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector

src, out, *rest = sys.argv[sys.argv.index('--') + 1:]
opt = {k: int(v) if v.isdigit() else v for k, v in (x.split('=') for x in rest)}
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
f0, f1 = (int(round(x)) for x in arm.animation_data.action.frame_range)
sc.frame_start, sc.frame_end = f0, f1
with bpy.data.libraries.load(src) as (have, take):
    take.objects = [n for n in have.objects if n.split('.')[0] in ('Bed', 'Bud', 'KnifeBlade', 'KnifeGrip', 'Leaf', 'Stem')]
got = {}
for o in take.objects:
    sc.collection.objects.link(o)
    got[o.name] = o
bpy.context.view_layer.update()
number = lambda n: int(n.split('.')[1]) if '.' in n else 0


def join(name, parts):
    """Вещь одним предметом, начало — в центре."""
    for o in bpy.data.objects:
        o.select_set(o in parts)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.make_single_user(object=True, obdata=True)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    bpy.ops.object.origin_set(type='ORIGIN_GEOMETRY', center='BOUNDS')
    o.name = name
    return o


def follow(o, side, frames, known=None):
    """Предмет жёстко в кисти: на кадре known (без него — на первом) — там, где стоит сейчас."""
    b = arm.pose.bones[f'mixamorig_{side}Hand']
    o.rotation_mode = 'QUATERNION'
    sc.frame_set(frames[0] if known is None else known)
    link = (arm.matrix_world @ b.matrix).inverted() @ o.matrix_world
    last = None
    for f in frames:
        sc.frame_set(f)
        m = arm.matrix_world @ b.matrix @ link
        q = m.to_quaternion()
        if last and q.dot(last) < 0:
            q.negate()
        last = q
        o.location, o.rotation_quaternion = m.translation, q
        o.keyframe_insert('location', frame=f)
        o.keyframe_insert('rotation_quaternion', frame=f)


sickle = join('Sickle', [got['KnifeGrip'], got['KnifeBlade']])
if 'grab' in opt:
    with bpy.data.libraries.load(opt['lie']) as (have, take):
        take.objects = ['KnifeGrip', 'KnifeBlade']
    for o in take.objects:
        sc.collection.objects.link(o)
    bpy.context.view_layer.update()
    there = [o.matrix_world @ v.co for o in take.objects for v in o.data.vertices]
    here = [sickle.matrix_world @ v.co for v in sickle.data.vertices]
    a, b = (sum(p, Vector()) / len(p) for p in (here, there))
    cov = np.array([tuple(p - a) for p in here]).T @ np.array([tuple(p - b) for p in there])       # те же вершины в том же порядке
    u, _, v = np.linalg.svd(cov)
    turn = Matrix((v.T @ np.diag([1, 1, np.sign(np.linalg.det(v.T @ u.T))]) @ u.T).tolist())
    lies = Matrix.Translation(b) @ turn.to_4x4() @ Matrix.Translation(-a) @ sickle.matrix_world
    print('серпик лёг с ошибкой', round(max(((lies @ v.co) - p).length for v, p in zip(sickle.data.vertices, there)), 4))
    for o in take.objects:
        bpy.data.objects.remove(o)
    follow(sickle, 'Right', range(f0, f1 + 1), f1)
    lq, held = lies.to_quaternion(), {}
    for f in range(f0, opt['grab'] + 6):
        sc.frame_set(f)
        held[f] = sickle.location.copy(), sickle.rotation_quaternion.copy()
    for f, (at, q) in held.items():
        t = min(max((f - opt['grab']) / 5, 0), 1)
        t = t * t * (3 - 2 * t)
        sickle.location, sickle.rotation_quaternion = lies.translation.lerp(at, t), (lq if lq.dot(q) > 0 else -lq).slerp(q, t)
        sickle.keyframe_insert('location', frame=f)
        sickle.keyframe_insert('rotation_quaternion', frame=f)
else:
    follow(sickle, 'Right', range(f0, f1 + 1))
if 'cut' in opt:
    top = [o for n, o in got.items() if n.split('.')[0] == 'Stem' and 2 <= number(n) <= 6 or n.split('.')[0] == 'Leaf' and 2 <= number(n) <= 40]
    herb = join('Herb', top)
    sc.frame_set(opt['cut'])
    grip = [arm.matrix_world @ arm.pose.bones[f'mixamorig_LeftHand{f}2'].head for f in ('Index', 'Middle', 'Thumb')]
    sc.cursor.location = sum(grip, Vector()) / 3                                           # начало — где её держат пальцы
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
    follow(herb, 'Left', range(opt['cut'], opt['pouch'] + 1))
    for f, size in ((f0, 1.0), (opt['pouch'] - 9, 1.0), (opt['pouch'], 0.2), (opt['pouch'] + 1, 0.001)):      # сминается в кулаке, пока рука в мешочке
        herb.scale = (size,) * 3
        herb.keyframe_insert('scale', frame=f)
    for f, off in ((f0, False), (opt['pouch'], True)):
        herb.hide_render = off
        herb.keyframe_insert('hide_render', frame=f)
if 'lift' in opt:
    SOIL = 0.43                                             # земля в грядке (build_start.py)
    tip = {}
    for f in range(opt['lift'], opt['drop'] + 1):
        sc.frame_set(f)
        tip[f] = sum((arm.matrix_world @ arm.pose.bones[f'mixamorig_LeftHand{n}4'].head for n in ('Index', 'Middle', 'Thumb')), Vector()) / 3
    spread = lambda x, y: (lambda d: max(d) / min(d))([(t - Vector((x, y, SOIL))).length for t in tip.values()])
    a, b = tip[opt['lift']], tip[opt['drop']]
    spots = [(a.x + i * 0.01, a.y + j * 0.01) for i in range(-16, 17) for j in range(-16, 17)]
    far = lambda s: max((t - Vector((*s, SOIL))).length for t in tip.values())
    root = Vector((*min((s for s in spots if 0.11 < far(s) < 0.17), key=lambda s: spread(*s)), SOIL))
    long = far(root[:2])
    print(f'LEAF от корня до пальцев {long * 100 / spread(*root[:2]):.0f}…{long * 100:.0f} см, корень', [round(c, 2) for c in root])
    points, faces, R, W = [], [], 9, 13                     # круглый лист на коротком черешке, чуть чашей
    for i in range(R):
        t = i / (R - 1)
        half = 0.004 if i < 2 else long * 0.46 * math.sin(math.pi * min(1, (t - 0.1) / 0.94) ** 0.8) ** 0.55
        for j in range(W):
            k = j / (W - 1) * 2 - 1
            points.append((half * k, long * t, 0.10 * long * k * k * math.sin(math.pi * t) - 0.06 * long * math.sin(math.pi * t) + 0.004 * math.sin(9 * k) * t))
    faces = [(i * W + j, i * W + j + 1, (i + 1) * W + j + 1, (i + 1) * W + j) for i in range(R - 1) for j in range(W - 1)]
    me = bpy.data.meshes.new('BigLeaf')
    me.from_pydata(points, [], faces)
    for poly in me.polygons:
        poly.use_smooth = True
    me.materials.append(got['Leaf'].data.materials[0])
    leaf = bpy.data.objects.new('BigLeaf', me)
    sc.collection.objects.link(leaf)
    leaf.location, leaf.rotation_mode = root, 'QUATERNION'

    def aim(way):
        """Лист — вдоль way, лицом вверх или к ней."""
        y = way.normalized()
        z = Vector((0, abs(y.z) + 0.1, 1 - abs(y.z)))      # лежит — лицом вверх, поднят — лицом к ней, изнанкой к нам
        z = (z - y * z.dot(y)).normalized()
        x = y.cross(z)
        return Matrix((x, y, z)).transposed().to_quaternion()

    low = Vector((a.x - root.x, a.y - root.y, 0)).normalized() + Vector((0, 0, 0.22))
    rest_q = aim(low)
    for f in range(f0, f1 + 1):
        if f in tip:
            t = min(1, (f - opt['lift']) / 3)
            q = rest_q.slerp(aim(tip[f] - root), t)
        elif f > opt['drop']:
            t = (f - opt['drop']) / 5                       # падает и чуть качается
            s = 1 - math.cos(min(t, 1) * math.pi / 2) if t < 1 else 1 - 0.10 * math.sin((t - 1) * math.pi) * math.exp(-(t - 1) * 1.5)
            q = aim(tip[opt['drop']] - root).slerp(rest_q, min(s, 1))
        else:
            q = rest_q
        leaf.rotation_quaternion = q
        leaf.keyframe_insert('rotation_quaternion', frame=f)
bpy.ops.wm.save_as_mainfile(filepath=out)
print('ITEMS', out)
