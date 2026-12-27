r"""Переход в блок и обратно: движение ролика → клип игры, концы — точно игровые позы.

  "$MS_BLENDER" -b <начало.blend> --python block_clip.py -- <движение.npz> <reader.npz> <конец.blend> <с кадра> <по кадр> <время, с> <Имя> <out.glb> [out.blend]

начало и конец — сцены build_start.py (idle, guard). Тело — из подгонки, поправка к точным концам растекается по всему движению.
Меч в игре висит на кисти жёстко, а поворот кисти по ролику не читается: направление клинка берётся из точек меча
в двух видах, кисть встаёт под него; проворот вокруг клинка — между хватами начала и конца. Пальцы — тоже между ними."""
import json
import math
import pathlib
import sys

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

motion, reader, end_blend, f0, f1, time, name, out, *save = sys.argv[sys.argv.index('--') + 1:]
f0, f1, time = float(f0), float(f1), float(time)
FPS = 60
FINGERS = ('index', 'middle', 'ring', 'pinky', 'thumb')

arm = bpy.data.objects['Hero_Rig']
pb = arm.pose.bones
update = bpy.context.view_layer.update


# Руки и ноги: из ролика — только куда смотрит кость, проворот вокруг неё — от начальной позы к конечной (подгонка его путает).
LIMBS = [(f'{a}_{s}', f'{b}_{s}') for s in 'rl' for a, b in (('upperarm', 'lowerarm'), ('lowerarm', 'hand'), ('thigh', 'calf'), ('calf', 'foot'), ('foot', 'ball'))]


def basis(rig):
    """Повороты костей, место таза, направления и повороты рук и ног в пространстве."""
    p = rig.pose.bones
    return ({b.name: b.matrix_basis.to_quaternion() for b in p}, p['pelvis'].matrix_basis.translation.copy(),
            {a: (p[b].head - p[a].head).normalized() for a, b in LIMBS}, {a: p[a].matrix.to_quaternion() for a, _ in LIMBS})


update()
start = basis(arm)
sword = bpy.data.objects['Sword']
blade_in_hand = pb['hand_r'].matrix.to_3x3().inverted() @ sword.matrix_world.to_3x3().col[1].normalized()
with bpy.data.libraries.load(end_blend) as (src, dst):
    dst.objects = ['Hero_Rig']
other = dst.objects[0]
bpy.context.scene.collection.objects.link(other)
update()
end = basis(other)
bpy.data.objects.remove(other)
for b in pb:
    b.rotation_mode = 'QUATERNION'

d = np.load(motion)
bones = [str(n) for n in d['bones']]
times = (d['times'] - d['times'][0]) * 24
ease = lambda u: u * u * (3 - 2 * u)


def fitted(f):
    i = int(np.clip(np.searchsorted(times, f) - 1, 0, len(times) - 2))
    w = float(np.clip((f - times[i]) / (times[i + 1] - times[i]), 0, 1))
    q = {n: Quaternion(d['quaternions'][i, k]).slerp(Quaternion(d['quaternions'][i + 1, k]), w) for k, n in enumerate(bones)}
    return q, Vector(d['root_location'][i] * (1 - w) + d['root_location'][i + 1] * w)


# Клинок по чтению: вид спереди даёт x и высоту, вид сбоку — y и высоту.
r = np.load(reader, allow_pickle=True)
labels, views = [str(n) for n in r['labels']], [str(v) for v in r['views']]
cams = {c['name']: c for c in json.loads((pathlib.Path(reader).parents[2] / 'start/cameras.json').read_text())['views']}
# Концы меча читатель путает местами: остриё — тот, что дальше от середины сетки (она у гарды).
e1, e2, mid = (labels.index('Sword.' + n) for n in ('end1', 'end2', 'mid'))
way, sure = {}, {}
for i, v in enumerate(views):
    key = next(k for k in cams if k in v)
    side = Vector(cams[key]['right'])
    axis = 0 if abs(side.x) > 0.5 else 1
    uv = r['uv'][:, i].astype(float)
    flip = np.linalg.norm(uv[:, e1] - uv[:, mid], axis=1) > np.linalg.norm(uv[:, e2] - uv[:, mid], axis=1)
    line = (uv[:, e2] - uv[:, e1]) * np.where(flip, -1, 1)[:, None]
    way[axis] = line[:, 0] * side[axis], -line[:, 1]
    sure[axis] = np.minimum(r['conf'][:, i, e1], r['conf'][:, i, e2]).astype(float).clip(0.02, 1)
up = (way[0][1] * sure[0] + way[1][1] * sure[1]) / (sure[0] + sure[1])
read = np.stack([way[0][0], way[1][0], up], 1)
first = (arm.matrix_world.to_3x3() @ pb['hand_r'].matrix.to_3x3() @ blade_in_hand)
read /= np.linalg.norm(read, axis=1)[:, None]
near = np.exp(-0.5 * ((np.arange(len(read))[:, None] - np.arange(len(read))[None]) / 0.9) ** 2) * (sure[0] * sure[1])[None]
read = near @ read / near.sum(1)[:, None]
print('КЛИНОК на первом кадре мимо на', round(math.degrees(Vector(read[0]).angle(first)), 1), '°')


def pose(q, at, *_):
    for n, turn in q.items():
        pb[n].rotation_quaternion = turn
    pb['pelvis'].location = at
    update()


pose(*end)
last = pb['hand_r'].matrix.to_3x3() @ blade_in_hand
swing = lambda f: Vector([np.interp(f, np.arange(len(read)), read[:, c]) for c in range(3)]).normalized()
print('КЛИНОК на последнем кадре мимо на', round(math.degrees(swing(f1).angle(last)), 1), '°')
fixes = [q.rotation_difference(want) for q, want in ((swing(f0), first), (swing(f1), last))]

(q0, at0), (q1, at1) = fitted(f0), fitted(f1)
far = lambda q, want: sorted(((round(math.degrees(q[n].rotation_difference(want[n]).angle) if q[n].dot(want[n]) > 0 else math.degrees(q[n].rotation_difference(-want[n]).angle)), n) for n in q if not n.startswith(FINGERS)), reverse=True)[:5]
print('КОНЦЫ мимо, °:', far(q0, start[0]), far(q1, end[0]), 'таз', round((at0 - start[1]).length, 3), round((at1 - end[1]).length, 3))


def near_turn(q, want):
    t = q.inverted() @ want
    return -t if t.w < 0 else t


def limbs(f):
    pose(*fitted(f))
    return {a: (pb[b].head - pb[a].head).normalized() for a, b in LIMBS}


way0, way1 = limbs(f0), limbs(f1)
turn0 = {a: way0[a].rotation_difference(start[2][a]) for a in way0}
turn1 = {a: way1[a].rotation_difference(end[2][a]) for a in way1}
print('РУКИ И НОГИ мимо концов, °:', {a: (round(math.degrees(turn0[a].angle)), round(math.degrees(turn1[a].angle))) for a in way0})
sc = bpy.context.scene
sc.render.fps = FPS
arm.animation_data_create()
action = arm.animation_data.action = bpy.data.actions.new(name)
count = round(time * FPS)
bends = []
for k in range(count + 1):
    p = k / count
    f = f0 + (f1 - f0) * p
    w = ease(p)
    q, at = fitted(f)
    one = Quaternion()
    done = {}
    for n in start[0]:
        if n.startswith(FINGERS) or n not in q:
            done[n] = start[0][n].slerp(end[0][n], w)
        else:
            done[n] = q[n] @ one.slerp(near_turn(q0[n], start[0][n]), 1 - w) @ one.slerp(near_turn(q1[n], end[0][n]), w)
    ways = limbs(f)
    for n in ('hand_r', 'hand_l', 'ball_r', 'ball_l'):
        done[n] = start[0][n].slerp(end[0][n], w)
    pose(done, at + (start[1] - at0) * (1 - w) + (end[1] - at1) * w)
    for n, child in LIMBS:
        base = start[3][n].slerp(end[3][n], w)
        now = base @ (start[3][n].inverted() @ start[2][n])
        goal = one.slerp(turn0[n], 1 - w) @ one.slerp(turn1[n], w) @ ways[n]
        pb[n].matrix = Matrix.Translation(pb[n].head.copy()) @ (now.rotation_difference(goal) @ base).to_matrix().to_4x4()
        update()
    want = one.slerp(fixes[0], 1 - w) @ one.slerp(fixes[1], w) @ swing(f)
    hand = pb['hand_r']
    turn = (hand.matrix.to_3x3() @ blade_in_hand).rotation_difference(want)
    hand.matrix = Matrix.Translation(hand.head.copy()) @ (turn.to_matrix() @ hand.matrix.to_3x3()).to_4x4()
    update()
    fore = pb['hand_r'].head - pb['lowerarm_r'].head
    bends.append(round(math.degrees(fore.angle(pb['middle_01_r'].head - pb['hand_r'].head))))
    for b in pb:
        b.keyframe_insert('rotation_quaternion', frame=k)
    pb['pelvis'].keyframe_insert('location', frame=k)
print('ЗАПЯСТЬЕ излом по кадрам, °:', bends)
# соседние ключи — в одном полушарии, иначе между ними кость крутится лишний круг
curves = [c for layer in action.layers for strip in layer.strips for bag in strip.channelbags for c in bag.fcurves]
for path in {c.data_path for c in curves if 'quaternion' in c.data_path}:
    four = sorted((c for c in curves if c.data_path == path), key=lambda c: c.array_index)
    for k in range(1, count + 1):
        if sum(c.keyframe_points[k].co.y * c.keyframe_points[k - 1].co.y for c in four) < 0:
            for c in four:
                c.keyframe_points[k].co.y *= -1
for c in curves:
    for key in c.keyframe_points:
        key.interpolation = 'LINEAR'
sc.frame_start, sc.frame_end = 0, count
if save:
    bpy.context.view_layer.objects.active = arm
    con = sword.constraints.new('CHILD_OF')
    con.target, con.subtarget = arm, 'hand_r'
    sc.frame_set(0)
    update()
    con.inverse_matrix = (arm.matrix_world @ pb['hand_r'].matrix).inverted()
    bpy.ops.wm.save_as_mainfile(filepath=save[0], copy=True)
arm.animation_data.action = None
track = arm.animation_data.nla_tracks.new()
track.name = name
track.strips.new(name, 0, action)
for o in list(bpy.data.objects):
    if o != arm:
        bpy.data.objects.remove(o)
bpy.ops.object.select_all(action='DESELECT')
arm.select_set(True)
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_animations=True, export_animation_mode='NLA_TRACKS',
                          export_force_sampling=True, export_optimize_animation_size=False, export_skins=True, export_yup=True)
print('CLIP', out)
