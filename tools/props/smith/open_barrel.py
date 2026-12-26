r"""Бочка кузнеца: наша бочка без крышки — в ней стоит оружие.
  "$MS_BLENDER" -b --factory-startup --python tools/props/smith/open_barrel.py -- <prop_barrel.glb> <выход.glb>
Обод бочки кончается на высоте RIM (единицы файла, бочка — 1 м с крышкой): всё, что выше, — приоткрытая крышка. Сзади
крышка лежит на самом ободе, поэтому задняя половина — отражение чистой передней."""
import sys

import bmesh
import bpy

RIM = 0.281
src, out = sys.argv[-2:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
o = next(o for o in bpy.data.objects if o.type == 'MESH')
bpy.context.view_layer.objects.active = o
o.select_set(True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bm = bmesh.new()
bm.from_mesh(o.data)
bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, RIM), plane_no=(0, 0, 1), clear_outer=True)
bmesh.ops.symmetrize(bm, input=bm.verts[:] + bm.edges[:] + bm.faces[:], direction='-Y', dist=0.0005)
bm.to_mesh(o.data)
bm.free()
bpy.ops.export_scene.gltf(filepath=out, export_format='GLB', export_tangents=False)
print('граней:', len(o.data.polygons))
