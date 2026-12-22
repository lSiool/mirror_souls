"""Silent Smith for video2rig: the game's own .glb in a two-handed stance, the hammer as a rigid prop.
    blender --background --factory-startup --python build_stance.py -- <mirror_souls> <out.blend>"""
import sys
import bpy
from math import radians
from mathutils import Matrix, Vector

game, out = sys.argv[-2:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=game + '/assets/characters/silent_smith/silent_smith.glb')
if 'Icosphere' in bpy.data.objects:                                   # the importer's bone shape
    bpy.data.objects.remove(bpy.data.objects['Icosphere'])
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
arm.name = 'Smith_Rig'
for pb in arm.pose.bones:
    pb.custom_shape = None
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=game + '/assets/props/hammer_smith/prop_hammer_smith.glb')
new = set(bpy.data.objects) - before
ham = next(o for o in new if o.type == 'MESH' and len(o.data.vertices) > 1000)
mw = ham.matrix_world.copy()
ham.parent = None
ham.name = 'Hammer'
for o in new - {ham}:
    bpy.data.objects.remove(o)

LEN = 2.674 / 1.6                                                    # build_enemies.HAMMER_MODEL over the Smith's x1.6
pommel, s = Vector((.32, -.28, 1.0)), Vector((-.85, -.08, .45)).normalized()
q = Vector((0, 0, 1)).rotation_difference(s)
ham.data.transform(Matrix.Translation(pommel) @ q.to_matrix().to_4x4() @ Matrix.Scale(LEN, 4) @ mw)
ham.matrix_world = Matrix()

B = lambda n: arm.pose.bones['mixamorig_' + n]
upd = bpy.context.view_layer.update


def frame(side):
    """The rest hand as (fingers, thumb side, palm normal)."""
    hand, mid = B(side + 'Hand').head, B(side + 'HandMiddle1').head
    f = (mid - hand).normalized()
    u = B(side + 'HandIndex1').head - B(side + 'HandPinky1').head
    u = (u - f * u.dot(f)).normalized()
    return f, u, (u.cross(f) if side == 'Right' else f.cross(u))


def cols(a, b, c):
    return Matrix((a, b, c)).transposed()


for side, t in (('Right', .80), ('Left', .24)):
    f, u, n = frame(side)
    F = Vector((.15 if side == 'Right' else -.25, -1, 0))
    F = (F - s * F.dot(s)).normalized()
    N = s.cross(F) if side == 'Right' else F.cross(s)
    R = cols(F, s, N) @ cols(f, u, n).inverted()
    wrist = pommel + s * t - F * .055 - N * .048
    hand, fore = B(side + 'Hand'), B(side + 'ForeArm')
    rest = hand.matrix.to_3x3()
    tgt = bpy.data.objects.new('t', None); pole = bpy.data.objects.new('p', None)
    for o in (tgt, pole):
        bpy.context.scene.collection.objects.link(o)
    tgt.location = wrist
    x = -1 if side == 'Right' else 1
    pole.location = B(side + 'Arm').head + Vector((x * .9, .1, -.9))
    best = None
    for ang in range(-180, 180, 15):                                  # the pole angle that puts the elbow nearest to it
        c = fore.constraints.new('IK')
        c.target, c.pole_target, c.chain_count, c.pole_angle = tgt, pole, 2, radians(ang)
        upd()
        d = (fore.head - pole.location).length
        if best is None or d < best[0]:
            best = d, B(side + 'Arm').matrix.copy(), fore.matrix.copy()
        fore.constraints.remove(c)
    B(side + 'Arm').matrix = best[1]; upd()
    fore.matrix = best[2]; upd()
    print('STANCE', side, 'wrist miss cm', round((fore.tail - wrist).length * 100, 2))
    hand.matrix = Matrix.Translation(hand.head) @ (R @ rest).to_4x4(); upd()
    axis = F.cross(N)
    for finger, degs in (("Index", (40, 60, 50)), ("Middle", (40, 60, 50)), ("Ring", (40, 60, 50)), ("Pinky", (40, 60, 50)), ("Thumb", (5, 10, 25))):
        for k, deg in zip((1, 2, 3), degs):
            pb = B(f'{side}Hand{finger}{k}')
            h = pb.head.copy()
            pb.matrix = Matrix.Translation(h) @ Matrix.Rotation(radians(deg), 4, axis) @ Matrix.Translation(-h) @ pb.matrix
            upd()
    for o in (tgt, pole):
        bpy.data.objects.remove(o)
bpy.ops.file.pack_all()
bpy.ops.wm.save_as_mainfile(filepath=out)
print('STANCE saved', [(o.name, o.type) for o in bpy.data.objects])
