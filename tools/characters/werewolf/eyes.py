r"""Глаза оборотня: два жёлтых шарика из Tripo убрать, на их место — глаза из набора (art/blender/kit_eyes.blend, tools/characters/eyes).

  "$MS_BLENDER" -b --factory-startup --python tools/characters/werewolf/eyes.py -- <модель.blend> <выход.blend> [beast_amber]

Виды: beast_amber, beast_yellow, beast_ember, beast_slit (beast_eyes.py) и все прежние. Запускать после build_werewolf.py; прежние глаза, если есть, заменяет.
Сетка Werewolf_Eyes целиком на кости головы: игра ищет «*_Eyes» и сама включает свечение.
"""
import math
import pathlib
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

KIT = pathlib.Path(__file__).resolve().parents[3] / 'art/blender/kit_eyes.blend'
SPOT = {1: Vector((0.0245, -0.186, 0.8463)), -1: Vector((-0.0197, -0.1858, 0.8463))}     # середины шариков Tripo
SIZE, OUT, DOWN = 0.0188, 20, 4                 # диаметр; на сколько градусов взгляд наружу и вниз — чтобы зрачок был виден и спереди, и сбоку
SHIFT = Vector((0.001, 0.0005, 0))

src, out, *more = sys.argv[sys.argv.index('--') + 1:]
kind = more[0] if more else 'beast_amber'
bpy.ops.wm.open_mainfile(filepath=src)
rig, body = bpy.data.objects['Werewolf_Rig'], bpy.data.objects['Werewolf']
if 'Werewolf_Eyes' in bpy.data.objects:
    bpy.data.objects.remove(bpy.data.objects['Werewolf_Eyes'])

bm = bmesh.new()
bm.from_mesh(body.data)
same = {}
for v in bm.verts:
    same.setdefault(tuple(round(x, 5) for x in v.co), []).append(v)
seen, gone = set(), []
for first in bm.verts:
    if first.index in seen or min((first.co - c).length for c in SPOT.values()) > 0.02:
        continue
    todo, part = [first], []
    seen.add(first.index)
    while todo:
        v = todo.pop()
        part.append(v)
        for w in [e.other_vert(v) for e in v.link_edges] + same[tuple(round(x, 5) for x in v.co)]:
            if w.index not in seen:
                seen.add(w.index)
                todo.append(w)
    middle = sum((v.co for v in part), Vector()) / len(part)
    if len(part) < 100 and min((middle - c).length for c in SPOT.values()) < 0.004:
        gone += part
bmesh.ops.delete(bm, geom=gone, context='VERTS')
bm.to_mesh(body.data)
bm.free()

with bpy.data.libraries.load(str(KIT)) as (there, here):
    here.objects = ['Eye_' + kind]
ball = here.objects[0]
bm = bmesh.new()
uv = bm.loops.layers.uv.new('UVMap')
for side, at in SPOT.items():
    place = (Matrix.Translation(at + Vector((side * SHIFT.x, SHIFT.y, SHIFT.z))) @ Matrix.Rotation(math.radians(side * OUT), 4, 'Z')
             @ Matrix.Rotation(math.radians(DOWN), 4, 'X') @ Matrix.Scale(SIZE, 4))
    verts = [bm.verts.new(place @ v.co) for v in ball.data.vertices]
    for p in ball.data.polygons:
        face = bm.faces.new([verts[i] for i in p.vertices])
        face.smooth = True
        for loop, i in zip(face.loops, p.loop_indices):
            loop[uv].uv = ball.data.uv_layers[0].data[i].uv
mesh = bpy.data.meshes.new('Werewolf_Eyes')
bm.to_mesh(mesh)
bm.free()
mesh.materials.append(ball.data.materials[0])
eyes = bpy.data.objects.new('Werewolf_Eyes', mesh)
bpy.context.scene.collection.objects.link(eyes)
eyes.vertex_groups.new(name='mixamorig_Head').add(range(len(mesh.vertices)), 1, 'REPLACE')
eyes.parent = rig
eyes.modifiers.new('Armature', 'ARMATURE').object = rig
bpy.data.objects.remove(ball)
bpy.ops.wm.save_as_mainfile(filepath=out)
print('ГЛАЗА', kind, 'убрано точек', len(gone))
