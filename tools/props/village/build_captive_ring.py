r"""Кольцо в стене хижины разбойников (fallen_giant): к нему привязана травница (автор выбрал из трёх, 2027-01-02).
  "$MS_BLENDER" -b --factory-startup --python tools/props/village/build_captive_ring.py
Пишет assets/props/village/prop_captive_ring.glb (пластина, скоба, кольцо; начало — у стены, на высоте скобы) и
prop_captive_rope.glb (узел и провисшая верёвка; начало то же, конец — у связанных запястий, END).
"""
import math
import os

import bpy
from mathutils import Vector

OUT = os.path.join(os.path.dirname(__file__), '..', '..', '..', 'assets', 'props', 'village')
R = 0.085                                   # кольцо
RING = Vector((0, -0.115, -0.075))          # его середина от стены (в Blender стена — y=0, комната — минус y)
END = Vector((-0.356, -0.42, -0.57))        # запястья пленницы


def material(name, color, rough, metal):
    m = bpy.data.materials.new(name)
    s = m.node_tree.nodes['Principled BSDF']
    s.inputs['Base Color'].default_value = (*color, 1)
    s.inputs['Roughness'].default_value = rough
    s.inputs['Metallic'].default_value = metal
    return m


def tube(name, pts, r, mat, closed=False):
    c = bpy.data.curves.new(name, 'CURVE')
    c.dimensions, c.bevel_depth, c.bevel_resolution = '3D', r, 2
    s = c.splines.new('NURBS')
    s.points.add(len(pts) - 1)
    s.use_cyclic_u, s.use_endpoint_u, s.order_u, s.resolution_u = closed, not closed, 3, 3
    for q, p in zip(s.points, pts):
        q.co = (*p, 1)
    c.materials.append(mat)
    o = bpy.data.objects.new(name, c)
    bpy.context.collection.objects.link(o)


def save(name):
    bpy.ops.object.select_all(action='SELECT')
    bpy.context.view_layer.objects.active = bpy.context.selected_objects[0]
    bpy.ops.object.convert(target='MESH')
    bpy.ops.object.join()
    bpy.context.object.name = name
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, f'prop_{name}.glb'), export_format='GLB', export_apply=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
iron = material('iron', (0.10, 0.095, 0.09), 0.5, 0.8)
bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -0.008, 0.015), scale=(0.10, 0.016, 0.15))
bpy.ops.object.transform_apply(scale=True)
bpy.context.object.modifiers.new('b', 'BEVEL').width = 0.004
bpy.context.object.data.materials.append(iron)
for z in (-0.045, 0.075):                    # шляпки гвоздей
    bpy.ops.mesh.primitive_uv_sphere_add(segments=10, ring_count=6, radius=0.011, location=(0, -0.017, z), scale=(1, 0.6, 1))
    bpy.context.object.data.materials.append(iron)
tube('Staple', [(-0.035, 0, 0), (-0.035, -0.08, 0), (-0.02, -0.125, 0), (0.02, -0.125, 0), (0.035, -0.08, 0), (0.035, 0, 0)], 0.012, iron)
tube('Ring', [RING + Vector((math.cos(a) * R, -0.02 * math.sin(a), math.sin(a) * R)) for a in (2 * math.pi * i / 20 for i in range(20))], 0.0125, iron, True)
save('captive_ring')

bpy.ops.wm.read_factory_settings(use_empty=True)
hemp = material('rope', (0.17, 0.115, 0.06), 0.9, 0)
knot = RING + Vector((-0.03, 0.02, -R))
for k in (-1, 1):                            # две пряди, перевитые, с провисом
    tube(f'Lead{k}', [knot.lerp(END, t / 16) + Vector((0, k * 0.009 * math.cos(t * 1.2), k * 0.006 * math.sin(t * 1.2) - 0.07 * math.sin(math.pi * t / 16))) for t in range(17)], 0.0085, hemp)
for i in range(5):
    tube(f'Knot{i}', [knot + Vector((math.cos(a) * 0.024, math.sin(a) * 0.024, -0.02 + i * 0.016)) for a in (2 * math.pi * j / 10 for j in range(10))], 0.0085, hemp, True)
save('captive_rope')
