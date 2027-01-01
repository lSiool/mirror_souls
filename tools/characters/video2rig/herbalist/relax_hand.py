r"""Байка: левая рука не «просит подаяния» ладонью вверх, а опущена, как в обычной стойке, — в начале и в конце ролика (автор, 2027-01-01).

  "$MS_BLENDER" -b <сцена после import_motion.py> --python relax_hand.py -- <выход.blend> in=<до кадра>,<жест> out=<с кадра>,<опущена> [bent=<согнута>,<держит до>]
  … -- look=<папка>     две позы без движения, снимками

in — рука опущена до кадра «до» и к кадру «жест» приходит в позу ролика; out — с кадра «с» уходит из неё и к «опущена» опускается.
bent — по пути вниз: расслаблена, локоть согнут острее, кисть свисает (конец дубля 1, пока смеётся).
Меняется только левая рука от ключицы до пальцев; корпус, голова и правая рука остаются как в ролике.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

args = sys.argv[sys.argv.index('--') + 1:]
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
update = bpy.context.view_layer.update
bone = lambda n: arm.pose.bones['mixamorig_' + n]
FINGERS = [f'LeftHand{f}{i}' for f in ('Thumb', 'Index', 'Middle', 'Ring', 'Pinky') for i in (1, 2, 3)]
ARM = ['LeftShoulder', 'LeftArm', 'LeftForeArm', 'LeftHand']
# Куда смотрят плечо, предплечье, пальцы и ладонь — относительно груди: x — к её левой руке, y — назад, z — вверх.
BENT = dict(arm=(0.34, 0.10, -1), fore=(-0.30, -1, 0.12), fingers=(-0.45, -0.80, -0.62), palm=(-0.45, 0.35, -0.80), curl=(20, 26, 14), thumb=14)
DOWN = dict(arm=(0.20, 0.06, -1), fore=(0.05, -0.30, -1), fingers=(-0.04, -0.20, -1), palm=(-1, 0.10, 0.05), curl=(16, 22, 12), thumb=10)


def turn(name, q):
    b = bone(name)
    b.matrix = Matrix.Translation(b.head) @ q.to_matrix().to_4x4() @ Matrix.Translation(-b.head) @ b.matrix
    update()


def pose(p):
    """Рука в нужной позе на текущем кадре; возвращает повороты костей."""
    for n in ARM + FINGERS:
        bone(n).rotation_mode = 'QUATERNION'
    for n in FINGERS:
        bone(n).rotation_quaternion = Quaternion()
    update()
    chest = (bone('LeftArm').head - bone('RightArm').head).normalized()
    yaw = Quaternion((0, 0, 1), math.atan2(chest.y, chest.x))
    for name, child, way in (('LeftArm', 'LeftForeArm', p['arm']), ('LeftForeArm', 'LeftHand', p['fore'])):
        turn(name, (bone(child).head - bone(name).head).rotation_difference(yaw @ Vector(way)))
    hand = lambda: ((bone('LeftHandMiddle1').head - bone('LeftHand').head).normalized(), bone('LeftHandIndex1').head - bone('LeftHandPinky1').head)
    f, u = hand()
    u = (u - f * u.dot(f)).normalized()
    F = (yaw @ Vector(p['fingers'])).normalized()
    N = yaw @ Vector(p['palm'])
    N = (N - F * N.dot(F)).normalized()
    want, have = Matrix((F, N.cross(F), N)).transposed(), Matrix((f, u, f.cross(u))).transposed()
    turn('LeftHand', (want @ have.inverted()).to_quaternion())
    for finger in ('Index', 'Middle', 'Ring', 'Pinky'):
        normal = N
        for i, a in enumerate(p['curl']):
            name = f'LeftHand{finger}{i + 1}'
            d = (bone(f'LeftHand{finger}{i + 2}').head - bone(name).head).normalized()
            q = Quaternion(d.cross(normal).normalized(), math.radians(a * (1 + 0.12 * ('Index', 'Middle', 'Ring', 'Pinky').index(finger))))
            turn(name, q)
            normal = q @ normal
    for i in (1, 2):
        d = (bone(f'LeftHandThumb{i + 1}').head - bone(f'LeftHandThumb{i}').head).normalized()
        goal = (bone('LeftHandIndex2').head - bone(f'LeftHandThumb{i}').head).normalized()
        turn(f'LeftHandThumb{i}', Quaternion(d.cross(goal).normalized(), math.radians(p['thumb'])))
    return {n: bone(n).rotation_quaternion.copy() for n in ARM + FINGERS}


look = next((a[5:] for a in args if a.startswith('look=')), None)
if look:
    sc.render.engine, sc.cycles.device, sc.cycles.samples = 'CYCLES', 'CPU', 12
    sc.render.threads_mode, sc.render.threads = 'FIXED', 10
    sc.render.resolution_x, sc.render.resolution_y = 560, 760
    sc.world = sc.world or bpy.data.worlds.new('w')
    sc.world.use_nodes = True
    sc.world.node_tree.nodes['Background'].inputs[0].default_value = (0.5, 0.5, 0.5, 1)
    cam = bpy.data.objects.new('look', bpy.data.cameras.new('look'))
    sc.collection.objects.link(cam)
    sc.camera, cam.data.type, cam.data.ortho_scale = cam, 'ORTHO', 1.15
    for k, p in (('bent', BENT), ('down', DOWN)):
        pose(p)
        a, b, c = (bone(n).head for n in ('LeftArm', 'LeftForeArm', 'LeftHand'))
        print('POSE', k, 'локоть', round(math.degrees((a - b).angle(c - b))), 'кисть', [round(v, 2) for v in c])
        for side, deg in (('front', 0), ('left', 75)):
            r = math.radians(deg)
            cam.location = (5 * math.sin(r), -5 * math.cos(r), 1.15)
            cam.rotation_euler = (math.pi / 2, 0, r)
            sc.render.filepath = os.path.join(look, f'{k}_{side}.png')
            bpy.ops.render.render(write_still=True)
    sys.exit()

out = args[0]
opt = {a.split('=')[0]: [int(x) for x in a.split('=')[1].split(',')] for a in args[1:]}
F0, F1 = (int(round(x)) for x in arm.animation_data.action.frame_range)
sc.frame_start, sc.frame_end = F0, F1
names = ARM + FINGERS
was = {}
for f in range(F0, F1 + 1):
    sc.frame_set(f)
    was[f] = {n: bone(n).matrix_basis.to_quaternion() for n in names}


def at(f, p):
    sc.frame_set(f)
    return pose(p)


ease = lambda t: (lambda t: t * t * t * (t * (6 * t - 15) + 10))(min(max(t, 0), 1))
toward = lambda a, b, t: a.slerp(b if a.dot(b) >= 0 else -b, ease(t))
LAG = {'LeftShoulder': 0, 'LeftArm': 0, 'LeftForeArm': 1, 'LeftHand': 3}              # кисть догоняет руку
stay, gesture = opt.get('in', (F0 - 1, F0 - 1))
start, down = opt.get('out', (F1 + 1, F1 + 2))
IN = at(F0, DOWN) if 'in' in opt else None
OUT = at(min(down, F1), DOWN) if 'out' in opt else None
MID = at(opt['bent'][0], BENT) if 'bent' in opt else None
for n in names:
    lag = LAG.get(n, 4)
    b = bone(n)
    b.rotation_mode = 'QUATERNION'
    path, free = [], []
    for f in range(F0, F1 + 1):
        q = was[f][n].copy()
        if IN and f < gesture:
            q = toward(IN[n], was[gesture][n], (f - stay - lag * 0.5) / (gesture - stay - lag * 0.5))    # сразу к жесту, минуя ладонь вверх
        if OUT and f > start:
            q, leave = was[start][n], start
            if MID:
                q, leave = toward(q, MID[n], (f - start + 2 * (lag > 1)) / (opt['bent'][0] - start)), opt['bent'][1]      # кисть поворачивается первой
            q = toward(q, OUT[n], (f - leave - lag) / (down - leave))
        if path and path[-1].dot(q) < 0:
            q = -q
        path.append(q)
        free.append(max(min((gesture + 4 - f) / 4, 1) if IN else 0, min((f - start + 4) / 4, 1) if OUT else 0, 0))
    a = np.array([tuple(q) for q in path])
    soft = a.copy()                                             # стык с роликом — без излома скорости
    k = np.exp(-0.5 * (np.arange(-5, 6) / 1.8) ** 2)
    k /= k.sum()
    for i, w in enumerate(free):
        if w:
            soft[i] = a[i] * (1 - w) + w * sum(k[j + 5] * a[min(max(i + j, 0), len(a) - 1)] for j in range(-5, 6))
    for i, q in enumerate(soft):
        b.rotation_quaternion = Quaternion(q).normalized()
        b.keyframe_insert('rotation_quaternion', frame=F0 + i)
bpy.ops.wm.save_as_mainfile(filepath=out)
print('RELAX', out)
