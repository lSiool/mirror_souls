r"""Движение с другого рига (кости Mixamo) — на скелет оборотня. Для проверки рига: свои клипы снимаются на нём самом.

  "$MS_BLENDER" -b --factory-startup --python tools/characters/werewolf/borrow_motion.py -- <rig.blend> <движение.blend> <выход.blend> [с,по]

Движение.blend — чужой персонаж с действием (video2rig: import_motion.py --save). Корпус и голова поворачиваются так же,
как у источника, от своей позы покоя (сутулость остаётся своей), руки — по направлению костей источника, ноги — IK: подушечки
там же, где у источника (шаг — по длине ног), плюсна — с его наклоном. Лапы и кисти не уходят под пол.
"""
import math
import sys

import bpy
from mathutils import Matrix, Quaternion, Vector

P = 'mixamorig_'
SPINE = ('Spine', 'Spine1', 'Spine2', 'Neck', 'Head')
GAZE = math.radians(-12)   # ниже этого не смотрит
HEEL = 0.55                # плюсна стоящей лапы — не положе этого (синус)
HUNCH = 0.35         # какую часть своей сутулости снять, когда источник наклонён: иначе на четвереньках складывается пополам


def turn(a, b):
    return a.normalized().rotation_difference(b.normalized()).to_matrix()


def main():
    args = sys.argv[sys.argv.index('--') + 1:]
    rig_file, src_file, out = args[:3]
    bpy.ops.wm.open_mainfile(filepath=rig_file)
    rig = bpy.data.objects['Werewolf_Rig']
    with bpy.data.libraries.load(src_file) as (have, want):
        want.objects = [n for n in have.objects if n.endswith('_Rig')]
        want.scenes = []
    src = next(o for o in want.objects if o.type == 'ARMATURE')
    bpy.context.scene.collection.objects.link(src)
    with bpy.data.libraries.load(src_file) as (have, want):
        want.scenes = list(have.scenes)
    rate = want.scenes[0].render.fps
    for s in want.scenes:
        bpy.data.scenes.remove(s)
    sc = bpy.context.scene
    sc.render.fps = rate
    f0, f1 = (int(round(x)) for x in src.animation_data.action.frame_range)
    if len(args) > 3:
        f0, f1 = (int(x) for x in args[3].split(','))
    sc.frame_start, sc.frame_end = f0, f1
    world = src.matrix_world.copy()

    def name(b):
        return b if b in ('Jaw',) or b.startswith(('Ear', 'Skirt')) else P + b

    def old(b):
        return next((n for n in (P + b, 'mixamorig:' + b, b) if n in src.data.bones), None)

    rest_s = {b.name: (world @ b.matrix_local) for b in src.data.bones}
    rest_n = {b.name: b.matrix_local.copy() for b in rig.data.bones}
    way_s = {b.name: world.to_3x3() @ (b.tail_local - b.head_local) for b in src.data.bones}
    way_n = {b.name: (b.tail_local - b.head_local) for b in rig.data.bones}
    for side in ('Left', 'Right'):                     # направление — до следующего сустава: хвосты у источника бывают где угодно
        for chain in (('Shoulder', 'Arm', 'ForeArm', 'Hand', 'HandMiddle1'), ('UpLeg', 'Leg', 'Foot', 'ToeBase')):
            for a, b in zip(chain, chain[1:]):
                a, b = old(side + a), old(side + b)
                if a and b:
                    way_s[a] = rest_s[b].translation - rest_s[a].translation

    def legs(rest, n):
        pts = [rest[n('Left' + b)].translation for b in ('UpLeg', 'Leg', 'Foot', 'ToeBase')]
        return sum((b - a).length for a, b in zip(pts, pts[1:]))
    k = legs(rest_n, name) / legs(rest_s, old)
    print('МАСШТАБ', round(k, 3), 'кадры', f0, f1, 'частота', rate)
    order = [b.name for b in rig.data.bones]           # родитель всегда раньше
    last, poles = {}, {}

    def steady(key, bend, to, usual):
        """Куда смотрит колено или локоть: у почти прямой ноги — куда обычно; от кадра к кадру не прыгает."""
        bend = bend + usual * 0.05
        bend = (bend - to * bend.dot(to)).normalized()
        if key in poles:
            bend = poles[key].lerp(bend, 0.3)
            bend = (bend - to * bend.dot(to)).normalized()
        poles[key] = bend
        return bend
    low = 9.0
    for f in range(f0, f1 + 1):
        sc.frame_set(f)
        pose_s = {b.name: world @ b.matrix for b in src.pose.bones}

        def delta(b):
            n = old(b)
            return pose_s[n].to_3x3().normalized() @ rest_s[n].to_3x3().normalized().inverted() if n else None
        pose = {}
        lean = max(0.0, 1 - (delta('Spine2') @ Vector((0, 0, 1))).z)
        for n in order:
            b = n.removeprefix(P)
            bone = rig.data.bones[n]
            at = pose[bone.parent.name] @ rest_n[bone.parent.name].inverted() @ rest_n[n] if bone.parent else rest_n[n].copy()
            d = delta(b)
            turned = at.to_3x3()
            if b == 'Hips':
                at.translation = rest_n[n].translation + (pose_s[old('Hips')].translation - rest_s[old('Hips')].translation) * k
                turned = d @ rest_n[n].to_3x3()
            elif b in SPINE and d:
                up = Matrix.Rotation(HUNCH * lean * {'Spine1': 0.35, 'Spine2': 0.7, 'Neck': 1.2, 'Head': 1.6}.get(b, 0), 3, 'X')
                turned = d @ up.inverted() @ rest_n[n].to_3x3()
                if b in ('Neck', 'Head'):              # морда — вперёд, не в пол: у старого рига сустава у черепа не было
                    look = delta('Head') @ Matrix.Rotation(HUNCH * lean * 1.6, 3, 'X').inverted() @ Vector((0, -1, 0))
                    down = GAZE - math.asin(max(-1, min(1, look.z)))
                    if down > 0:
                        side = Vector((0, 0, 1)).cross(Vector((look.x, look.y, 0))).normalized()
                        turned = Matrix.Rotation(-down * (1 if b == 'Head' else 0.5), 3, side) @ turned
            elif d and not b.startswith(('HandThumb', 'HandIndex', 'HandMiddle', 'HandRing')) and way_s.get(old(b)) is not None:
                turned = d @ turn(way_n[n], way_s[old(b)]) @ rest_n[n].to_3x3()
            pose[n] = Matrix.Translation(at.translation) @ turned.to_4x4()
        # Ноги: подушечки — где у источника
        for side in ('Left', 'Right'):
            hip, knee, hock, ball = (name(side + b) for b in ('UpLeg', 'Leg', 'Foot', 'ToeBase'))
            want_ball = rest_n[ball].translation + (pose_s[old(side + 'ToeBase')].translation - rest_s[old(side + 'ToeBase')].translation) * k
            want_ball.z = max(want_ball.z, rest_n[ball].translation.z)
            foot = pose[hock].to_3x3()
            near = max(0.0, 1 - (want_ball.z - rest_n[ball].translation.z) / 0.15)    # лапа у пола — пятка над ней
            shank = -(foot @ rest_n[hock].to_3x3().inverted() @ way_n[hock]).normalized()
            flat, rise = Vector((shank.x, shank.y, 0)), HEEL * near - (1 - near)
            if shank.z < rise and flat.length > 1e-3:
                foot = turn(shank, flat.normalized() * (1 - rise ** 2) ** 0.5 + Vector((0, 0, rise))) @ foot
            to_ball = rest_n[hock].inverted() @ rest_n[ball].translation
            goal = want_ball - foot @ to_ball
            s = pose[hip].translation
            a, c = (rest_n[knee].translation - rest_n[hip].translation).length, (rest_n[hock].translation - rest_n[knee].translation).length
            gap = goal - s
            r = min(max(gap.length, abs(a - c) + 0.02), (a + c) * 0.985)
            to = gap.normalized()
            bend = steady(side + 'Leg', pose[knee].translation - s, to, pose[P + 'Hips'].to_3x3() @ rest_n[P + 'Hips'].to_3x3().inverted() @ Vector((0, -1, 0)))
            x = (a * a - c * c + r * r) / (2 * r)
            mid = s + to * x + bend * max(a * a - x * x, 0) ** 0.5
            end = s + to * r
            for n, was, now, at in ((hip, way_n[hip], mid - s, s), (knee, way_n[knee], end - mid, mid)):
                here = pose[n].to_3x3() @ rest_n[n].to_3x3().inverted() @ was
                pose[n] = Matrix.Translation(at) @ (turn(here, now) @ pose[n].to_3x3()).to_4x4()
            pose[hock] = Matrix.Translation(end) @ foot.to_4x4()
            pose[ball] = Matrix.Translation(pose[hock] @ to_ball) @ pose[ball].to_3x3().to_4x4()
            tip = pose[ball] @ rest_n[ball].inverted() @ Vector((rest_n[ball].translation.x, rest_n[ball].translation.y - 0.09, 0.0))
            if tip.z < 0:                              # когти — не под пол
                arm = tip - pose[ball].translation
                flat = Vector((arm.x, arm.y, -pose[ball].translation.z))
                pose[ball] = Matrix.Translation(pose[ball].translation) @ (turn(arm, flat) @ pose[ball].to_3x3()).to_4x4()
        # Кисти: запястье не ниже пола — рука сгибается в локте
        for side in ('Left', 'Right'):
            up, fore, hand = (name(side + b) for b in ('Arm', 'ForeArm', 'Hand'))
            grip = pose[hand] @ rest_n[hand].inverted() @ rest_n[name(side + 'HandMiddle3')].translation
            under = max(0.0, 0.02 - min(grip.z, pose[hand].translation.z - 0.03))
            if True:
                s, goal = pose[up].translation, pose[hand].translation + Vector((0, 0, under))
                a, c = way_n[up].length, way_n[fore].length
                r = min(max((goal - s).length, abs(a - c) + 0.01), (a + c) * 0.99)
                to = (goal - s).normalized()
                bend = steady(side + 'Arm', pose[fore].translation - s, to, Vector((0.6 if side == 'Left' else -0.6, 0.7, 0.3)))
                x = (a * a - c * c + r * r) / (2 * r)
                mid, end = s + to * x + bend * max(a * a - x * x, 0) ** 0.5, s + to * r
                for n, was, now, at in ((up, way_n[up], mid - s, s), (fore, way_n[fore], end - mid, mid)):
                    here = pose[n].to_3x3() @ rest_n[n].to_3x3().inverted() @ was
                    pose[n] = Matrix.Translation(at) @ (turn(here, now) @ pose[n].to_3x3()).to_4x4()
                pose[hand] = Matrix.Translation(end) @ pose[hand].to_3x3().to_4x4()
        low = min(low, *(pose[name(s + 'ToeBase')].translation.z for s in ('Left', 'Right')))
        for n in order:
            bone = rig.data.bones[n]
            b = n.removeprefix(P)
            if b.startswith(('HandThumb', 'HandIndex', 'HandMiddle', 'HandRing', 'Ear', 'Skirt')):
                continue
            up = pose[bone.parent.name] @ rest_n[bone.parent.name].inverted() @ rest_n[n] if bone.parent else rest_n[n]
            local = up.inverted() @ pose[n]
            pb = rig.pose.bones[n]
            pb.rotation_mode = 'QUATERNION'
            q = local.to_quaternion()
            if n in last and last[n].dot(q) < 0:
                q.negate()
            last[n] = q.copy()
            pb.rotation_quaternion = q
            pb.keyframe_insert('rotation_quaternion', frame=f)
            if not bone.parent:
                pb.location = local.translation
                pb.keyframe_insert('location', frame=f)
    print('НИЖНЯЯ ПОДУШЕЧКА', round(low, 3), 'покой', round(rest_n[name('LeftToeBase')].translation.z, 3))
    bpy.data.objects.remove(src)
    rig.animation_data.action.name = 'Borrowed'
    bpy.ops.wm.save_as_mainfile(filepath=out)


main()
