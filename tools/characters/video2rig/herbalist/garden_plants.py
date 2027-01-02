r"""То, что растёт в грядке и остаётся после среза: пень срезанной травы и соседний зелёный бутон -> assets/characters/herbalist/clips/garden_plants.glb.

  "$MS_BLENDER" -b <garden.blend> --python garden_plants.py -- <garden_plants.glb>

Сцена — первый кадр клипа (build_start.py garden). Начало — там же, где у клипа: под травницей, на полу.
"""
import sys

import bpy

out = sys.argv[sys.argv.index('--') + 1]
number = lambda n: int(n.split('.')[1]) if '.' in n else 0
kind = lambda n: n.split('.')[0]
# срезанное (garden_items.py, Herb) — стебли 2–6 и листья 2–40
grows = [o for o in bpy.data.objects if kind(o.name) == 'Bud' or kind(o.name) == 'Stem' and not 2 <= number(o.name) <= 6
         or kind(o.name) == 'Leaf' and not 2 <= number(o.name) <= 40]
for o in bpy.data.objects:
    o.select_set(o in grows)
bpy.context.view_layer.objects.active = grows[0]
bpy.ops.object.make_single_user(object=True, obdata=True)
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
bpy.ops.object.join()
bpy.context.object.name = 'GardenPlants'
bpy.ops.export_scene.gltf(filepath=out, use_selection=True, export_animations=False)
print('PLANTS', len(grows))
