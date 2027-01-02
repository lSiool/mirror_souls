r"""Кисть приходит ровно к лежащему серпику, и хват получается тот же, что потом в работе.

  "$MS_BLENDER" -b <движение.blend> --python take_grip.py -- <garden.blend> <stand.blend> <выход.blend> <с> <взяла> <держит до> <по>

garden.blend — серпик в руке (поза последнего кадра движения), stand.blend — он же на борту грядки. Путь кисти сдвигается плавно: с кадра «с» — к серпику,
до «держит до» — на нём, к «по» — снова как в ролике. Локоть остаётся, где был, насколько пускает рука. Потом — garden_items.py (grab = «взяла»).
"""
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

held, lying, out, *t = sys.argv[sys.argv.index('--') + 1:]
a, take, keep, b = (int(x) for x in t)
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
f0, f1 = (int(round(x)) for x in arm.animation_data.action.frame_range)
update = bpy.context.view_layer.update


def verts(path):
    with bpy.data.libraries.load(path) as (have, get):
        get.objects = [n for n in have.objects if n.split('.')[0] in ('KnifeBlade', 'KnifeGrip')]
    for o in get.objects:
        sc.collection.objects.link(o)
    update()
    got = np.array([(o.matrix_world @ v.co)[:] for o in sorted(get.objects, key=lambda o: o.name) for v in o.data.vertices])
    for o in get.objects:
        bpy.data.objects.remove(o)
    return got


P, Q = verts(held), verts(lying)
p, q = P.mean(0), Q.mean(0)
U, _, Vt = np.linalg.svd((P - p).T @ (Q - q))
turn = Vt.T @ np.diag([1, 1, np.sign(np.linalg.det(Vt.T @ U.T))]) @ U.T
move = Matrix(turn.tolist()).to_4x4()
move.translation = Vector((q - turn @ p).tolist())
print('GRIP серпик из руки на борт: ошибка', round(float(np.abs((P - p) @ turn.T + q - Q).max()), 4))
up, fore, hand = (arm.pose.bones[f'mixamorig_Right{n}'] for n in ('Arm', 'ForeArm', 'Hand'))
W = arm.matrix_world
sc.frame_set(f1)
goal = W.inverted() @ move @ W @ hand.matrix
sc.frame_set(take)
at, rot = goal.translation - hand.matrix.translation, goal.to_quaternion() @ hand.matrix.to_quaternion().inverted()
rot = rot if rot.w > 0 else -rot
print(f'GRIP кадр {take}: кисть мимо на {at.length * 100:.1f} см, {np.degrees(rot.angle):.0f}°')
was = {}
for f in range(a, b + 1):
    sc.frame_set(f)
    was[f] = (fore.head.copy(), hand.matrix.copy())
ease = lambda x: (lambda c: c * c * (3 - 2 * c))(min(max(x, 0), 1))
far = 0
for f, (elbow, m) in was.items():
    sc.frame_set(f)
    w = ease((f - a) / (take - a)) * ease((b - f) / (b - keep))
    hold = ease((f - take + 3) / 3) * ease((keep + 3 - f) / 3)         # пока держится за лежащий — ровно на месте
    to = (m.translation + at * w).lerp(goal.translation, hold)
    look = (Quaternion().slerp(rot, w) @ m.to_quaternion()).slerp(goal.to_quaternion(), hold)
    s = up.head.copy()
    long, low = (fore.head - up.head).length, (hand.head - fore.head).length
    way = to - s
    d = min(way.length, (long + low) * 0.985)
    far = max(far, way.length - d)
    way.normalize()
    pole = elbow + at * w * .5 - s
    pole = (pole - way * pole.dot(way)).normalized()
    k = (long * long + d * d - low * low) / (2 * d)
    for bone, tip, spot in ((up, fore, s + way * k + pole * max(long * long - k * k, 0) ** .5), (fore, hand, s + way * d)):
        x = bone.matrix.copy()
        bone.matrix = Matrix.LocRotScale(x.translation, (tip.head - x.translation).rotation_difference(spot - x.translation) @ x.to_quaternion(), x.to_scale())
        update()
    hand.matrix = Matrix.LocRotScale(hand.matrix.translation, look, hand.matrix.to_scale())
    update()
    for bone in (up, fore, hand):
        bone.keyframe_insert('rotation_quaternion', frame=f)
print(f'GRIP не дотянулась до {far * 100:.1f} см')
bpy.ops.wm.save_as_mainfile(filepath=out)
