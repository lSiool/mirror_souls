"""Движение video2rig на скелете героя: поза на любой миг и точки хвата в пространстве лестницы. Нужен открытый hero_rig.blend."""
import json
import pathlib

import bpy
import numpy as np
from mathutils import Matrix, Quaternion, Vector

GAP, FIRST, RUNG_R, PLANE = 0.40, 0.20, 0.028, -0.40
LIMBS = {'hand_r': ('upperarm_r', 'lowerarm_r'), 'hand_l': ('upperarm_l', 'lowerarm_l'), 'foot_r': ('thigh_r', 'calf_r'), 'foot_l': ('thigh_l', 'calf_l')}
START = {'hand_r': 3, 'hand_l': 4, 'foot_r': 1, 'foot_l': 0}      # на каких перекладинах стартовая поза build_start.py


class Motion:
    def __init__(self, motion, shift=None, legs=None):
        self.legs = {}
        self.arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
        self.arm.animation_data_clear()
        self.pb = self.arm.pose.bones
        for b in self.pb:
            b.rotation_mode = 'QUATERNION'
        # точка хвата в своей кости: где перекладина лежит в стартовой позе
        self.grip = {}
        for name in LIMBS:
            z = FIRST + GAP * START[name]
            x = self.pb[name].head.x
            at = Vector((x, PLANE, z)) if name.startswith('hand') else Vector((x, PLANE, z + RUNG_R))
            self.grip[name] = self.pb[name].matrix.inverted() @ at
        d = np.load(motion)
        self.bones = [str(n) for n in d['bones']]
        self.q, self.loc, self.root = d['quaternions'], d['root_location'], str(d['root']) if 'root' in d.files else self.bones[0]
        self.t = d['times'] - d['times'][0]
        self.shift = np.load(shift) if shift else np.zeros(int(self.t[-1] * 24) + 2)
        self.rest = {n: (self.pb['ball_' + n[-1]].head - self.pb[n].head, self.pb[n].matrix.to_quaternion()) for n in ('foot_l', 'foot_r')}
        if legs:
            self.read_legs(legs)
        self.frames = min(int(self.t[-1] * 24), len(self.shift) - 1)

    def read_legs(self, path):
        """Колено, щиколотка и носок прямо из чтения (reader-legs.npz): подгонка застревает на высоко поднятом колене.
        x даёт вид сзади, y — вид сбоку, высоту — оба; камеры — проекта (../../start/cameras.json)."""
        r = np.load(path, allow_pickle=True)
        labels = [str(n) for n in r['labels']]
        views = [str(v) for v in r['views']]
        cams = json.loads((pathlib.Path(path).parents[2] / 'start/cameras.json').read_text())['views']
        a, b = (next(i for i, v in enumerate(views) if k in v) for k in ('front', 'side'))
        cam = {i: next(c for c in cams if c['name'] == views[i]) for i in (a, b)}
        half = 1280 * cam[a]['width_px'] / 1920 / 2
        scale = 720 / cam[a]['ortho_height']
        n = len(r['uv'])
        near = np.exp(-0.5 * ((np.arange(n)[:, None] - np.arange(n)[None]) / 1.1) ** 2)
        for name in ('calf_l', 'calf_r', 'foot_l', 'foot_r', 'ball_l', 'ball_r'):
            k = labels.index(name)
            uv, conf = r['uv'][:, :, k].astype(float), r['conf'][:, :, k].astype(float).clip(0.02, 1) ** 2
            soft = lambda v, w: (near * w[None]) @ v / (near @ w)
            x = cam[a]['location'][0] + soft(uv[:, a, 0] - half, conf[:, a]) / scale * cam[a]['right'][0]
            y = cam[b]['location'][1] + soft(uv[:, b, 0] - half, conf[:, b]) / scale * cam[b]['right'][1]
            both = np.concatenate([uv[:, a, 1], uv[:, b, 1]])
            z = (np.concatenate([near, near], 1) * np.concatenate([conf[:, a], conf[:, b]])[None]) @ both / (near @ (conf[:, a] + conf[:, b]))
            self.legs[name] = np.stack([x, y, cam[a]['location'][2] - (z - 360) / scale], 1)

    def leg(self, side, t):
        at = {k: Vector([np.interp(t * 24, np.arange(len(p)), p[:, c]) for c in range(3)]) for k, p in self.legs.items() if k.endswith(side)}
        thigh, calf, foot = (self.pb[n + side] for n in ('thigh', 'calf', 'foot'))
        hip, ankle, knee = thigh.head.copy(), at['foot' + side], at['calf' + side]
        a, b = (calf.head - thigh.head).length, (foot.head - calf.head).length
        d = min((ankle - hip).length, (a + b) * 0.999)
        to = (ankle - hip).normalized()
        out = (knee - hip) - to * (knee - hip).dot(to)
        along = (a * a - b * b + d * d) / (2 * d)
        joint = hip + to * along + out.normalized() * max(a * a - along * along, 0) ** .5
        for pb, was, now, head in ((thigh, calf.head - thigh.head, joint - hip, None), (calf, None, hip + to * d - joint, None)):
            was = was if was is not None else foot.head - calf.head
            q = was.rotation_difference(now) @ pb.matrix.to_quaternion()
            pb.matrix = Matrix.Translation(pb.head.copy()) @ q.to_matrix().to_4x4()
            bpy.context.view_layer.update()
        way, turned = self.rest['foot' + side]
        q = way.rotation_difference(at['ball' + side] - ankle) @ turned
        foot.matrix = Matrix.Translation(foot.head.copy()) @ q.to_matrix().to_4x4()

    def drop(self, t):
        return float(np.interp(t * 24, np.arange(len(self.shift)), self.shift))

    def pose(self, t):
        i = int(np.clip(np.searchsorted(self.t, t) - 1, 0, len(self.t) - 2))
        w = float(np.clip((t - self.t[i]) / (self.t[i + 1] - self.t[i]), 0, 1))
        for k, n in enumerate(self.bones):
            if n in self.pb:
                self.pb[n].rotation_quaternion = Quaternion(self.q[i, k]).slerp(Quaternion(self.q[i + 1, k]), w)
        self.pb[self.root].location = Vector(self.loc[i] * (1 - w) + self.loc[i + 1] * w)
        bpy.context.view_layer.update()
        for side in ('_l', '_r') if self.legs else ():
            self.leg(side, t)
        bpy.context.view_layer.update()

    def contacts(self, t):
        """Хват каждой конечности: x, y, высота на лестнице."""
        self.pose(t)
        up = Vector((0, 0, self.drop(t)))
        return {n: self.pb[n].matrix @ g + up for n, g in self.grip.items()}

    def hips(self, t):
        return self.pb['pelvis'].head.z + self.drop(t)
