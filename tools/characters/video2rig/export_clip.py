r"""Движение video2rig -> клип .glb на скелете игры (без сетки): кости и, если есть, предмет в руках.

  "$MS_BLENDER" -b <персонаж>.blend --python-expr "import bpy; bpy.context.scene.render.fps = 72" \
      --python <video2rig>/blender/import_motion.py -- --motion <клип>.npz --save tmp.blend
  "$MS_BLENDER" -b tmp.blend --python tools/characters/video2rig/export_clip.py -- <out.glb> <ИмяКлипа> [Hammer x,y,z dx,dy,dz [стойка.blend]]

Стойка.blend — исходный файл персонажа (build_stance.py): по ней руки доводятся до хвата в каждом кадре. Ладонь ложится
на рукоять (вдоль неё может скользить), кисть встаёт к рукояти, как в стойке, локоть остаётся в своей плоскости.

ground=50,67 (последним) — прыжок: в этих кадрах клипа (24 к/с) высота прыжка вычитается, нижняя стопа остаётся на полу —
в игре вверх поднимает физика.

feet=stand (последним) — удар с места: обе стопы весь клип стоят, как в первом кадре, ноги сгибаются под тазом. Для роликов,
где персонаж переступает посреди удара.

Предмет: имя объекта, точка конца рукояти и направление вдоль неё в стартовой позе (build_stance.py). В .glb он — узел
<Имя>Grip: начало — на конце рукояти, +Y в Godot — вдоль неё к навершию, как у узла молота Кузнеца.
"""
import sys
import bpy
from mathutils import Matrix, Vector

a = sys.argv[sys.argv.index('--') + 1:]
feet = a.pop() if a[-1] == 'feet=stand' else None
ground = [float(x) for x in a.pop().split('=')[1].split(',')] if a[-1].startswith('ground=') else None
out, name, prop = a[0], a[1], a[2:]
sc = bpy.context.scene
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
act = arm.animation_data.action
act.name = name
f0, f1 = (int(round(x)) for x in act.frame_range)
sc.frame_start, sc.frame_end = f0, f1


def between(p, q):
    return p.rotation_difference(q).to_matrix()


def spun(pb, rot, head):
    """Кость с поворотом rot и началом head (пространство скелета)."""
    pb.matrix = Matrix.Translation(head) @ rot.to_4x4()
    bpy.context.view_layer.update()


def reach(up, low, end, to_point, end_rot):
    """Две кости (плечо и предплечье, бедро и голень) дотягивают конец end до точки; сустав остаётся в своей плоскости."""
    s, e, w = up.matrix.translation.copy(), low.matrix.translation.copy(), end.matrix.translation.copy()
    a, b = (e - s).length, (w - e).length
    d = min(max((to_point - s).length, abs(a - b) + 1e-3), a + b - 1e-3)
    to = (to_point - s).normalized()
    side_way = (e - s) - to * (e - s).dot(to)
    along = (a * a - b * b + d * d) / (2 * d)
    joint = s + to * along + side_way.normalized() * max(a * a - along * along, 0) ** .5
    r_up = between((e - s).normalized(), (joint - s).normalized()) @ up.matrix.to_3x3()
    r_low = between((w - e).normalized(), (s + to * d - joint).normalized()) @ low.matrix.to_3x3()
    spun(up, r_up, s)
    spun(low, r_low, low.matrix.translation)
    spun(end, end_rot, end.matrix.translation)
    return (to_point - w).length


def stand():
    """Удар с места: стопы и носки весь клип — как в первом кадре."""
    sc.frame_set(f0)
    legs = {s: [arm.pose.bones[f'mixamorig_{s}{n}'] for n in ('UpLeg', 'Leg', 'Foot', 'ToeBase')] for s in ('Left', 'Right')}
    rest = {s: (b[2].matrix.copy(), b[3].rotation_quaternion.copy()) for s, b in legs.items()}
    worst = {}
    for f in range(f0, f1 + 1):
        sc.frame_set(f)
        for s, (up, low, foot, toe) in legs.items():
            spot, toe_turn = rest[s]
            far = reach(up, low, foot, spot.translation, spot.to_3x3())
            worst[s] = max(worst.get(s, (0, 0)), (far, f - f0))
            toe.rotation_quaternion = toe_turn
            for pb in (up, low, foot, toe):
                pb.keyframe_insert('rotation_quaternion', frame=f)
    print('STAND стопа возвращена на место, до м (кадр):', {k: (round(v[0], 3), v[1]) for k, v in worst.items()})


def hold(stance, at, way, ob):
    """Руки — на рукоять: место ладони и наклон рукояти в кисти берутся со стойки. Скелет — в начале координат."""
    with bpy.data.libraries.load(stance) as (src, dst):
        dst.objects = [arm.name, prop[0]]
    ref, held = dst.objects
    for o in (ref, held):
        sc.collection.objects.link(o)
    bpy.context.view_layer.update()
    way = way.normalized()
    # В стойке предмет может стоять повёрнутым (ролик снят из боевой стойки) — рукоять там, где он сам.
    at0, way0 = held.matrix_world @ at, (held.matrix_world.to_3x3() @ way).normalized()
    grips = {}
    for side in ('Right', 'Left'):
        m = ref.pose.bones[f'mixamorig_{side}Hand'].matrix.copy()
        near = at0 + way0 * (m.translation - at0).dot(way0)
        grips[side] = (m.inverted() @ near, m.to_3x3().inverted() @ way0)
    for o in (ref, held):
        bpy.data.objects.remove(o)
    worst = {}
    for f in range(f0, f1 + 1):
        sc.frame_set(f)
        base, axis = ob.matrix_world @ at, (ob.matrix_world.to_3x3() @ way).normalized()
        for side, (palm, lean) in grips.items():
            up, low, hand = (arm.pose.bones[f'mixamorig_{side}{n}'] for n in ('Arm', 'ForeArm', 'Hand'))
            m = hand.matrix.copy()
            rot = between(m.to_3x3() @ lean, axis) @ m.to_3x3()
            spot = m @ palm
            wrist = base + axis * (spot - base).dot(axis) - rot @ palm
            worst[side] = max(worst.get(side, (0, 0)), (reach(up, low, hand, wrist, rot), f))
            for pb in (up, low, hand):
                pb.keyframe_insert('rotation_quaternion', frame=f)
    print('HOLD наибольший сдвиг кисти, м (кадр):', {k: (round(v[0], 3), v[1]) for k, v in worst.items()})


def stay(ob):
    """Прыжок без подъёма: таз и предмет опускаются на высоту нижней стопы."""
    hips = arm.pose.bones['mixamorig_Hips']
    low = lambda: min((arm.matrix_world @ p).z for s in ('Left', 'Right')
                      for p in (arm.pose.bones[f'mixamorig_{s}ToeBase'].head, arm.pose.bones[f'mixamorig_{s}ToeBase'].tail))
    k, rows = sc.render.fps / 24, []
    for f in range(f0, f1 + 1):
        sc.frame_set(f)
        rows.append((f, low(), hips.matrix.copy(), ob.matrix_world.copy() if ob else None))
    floor = min(r[1] for r in rows)
    top = 0
    for f, z, body, thing in rows:
        if not ground[0] * k <= f - f0 <= ground[1] * k:
            continue
        lift = Matrix.Translation((0, 0, floor - z))
        top = max(top, z - floor)
        sc.frame_set(f)
        hips.matrix = lift @ body
        hips.keyframe_insert('location', frame=f)
        if ob:
            ob.matrix_world = lift @ thing
            ob.keyframe_insert('location', frame=f)
    print('GROUND вычтена высота прыжка, м:', round(top, 2))


keep = {arm}
if feet:
    stand()
if ground:
    stay(bpy.data.objects[prop[0]] if prop else None)
if prop:
    ob = bpy.data.objects[prop[0]]
    at, way = (Vector(float(x) for x in s.split(',')) for s in prop[1:3])
    mount = Matrix.Translation(at) @ Vector((0, 0, 1)).rotation_difference(way.normalized()).to_matrix().to_4x4()
    if len(prop) > 3:
        hold(prop[3], at, way, ob)
    grip = bpy.data.objects.new(prop[0] + 'Grip', None)
    sc.collection.objects.link(grip)
    grip.rotation_mode = 'QUATERNION'
    last = None
    for f in range(f0, f1 + 1):
        sc.frame_set(f)
        loc, q, _ = (ob.matrix_world @ mount).decompose()
        if last and last.dot(q) < 0:
            q.negate()
        last = q.copy()
        grip.location, grip.rotation_quaternion = loc, q
        grip.keyframe_insert('location', frame=f)
        grip.keyframe_insert('rotation_quaternion', frame=f)
    grip.animation_data.action.name = name + '_prop'
    keep.add(grip)
for o in list(bpy.data.objects):
    if o not in keep:
        bpy.data.objects.remove(o)
for o in keep:
    o.select_set(True)
# Один клип на файл: движение костей и предмета вместе (режим SCENE).
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', use_selection=True, export_animations=True,
                          export_animation_mode='SCENE', export_force_sampling=True, export_optimize_animation_size=False,
                          export_skins=True, export_yup=True)
print('CLIP', out, f0, f1, sc.render.fps)
