r"""Материалы по зонам для персонажа с ригом: ткань, кожа и железо вместо сплошного «лака» TRELLIS.

glb_materials.py (docs/ART_PIPELINE.md, «Материалы после TRELLIS») берёт модель с одним материалом и картой ORM, а у
персонажа — скелет, глаза и одна карта цвета. Развёртка у копии та же, поэтому карту потом кладём обратно:

  "$MS_BLENDER" -b --python tools/characters/rig/body_materials.py -- split <модель.glb> <тело.glb>
  <python ComfyUI> -I glb_materials.py zones <тело.glb> <папка> --k 10      # разметить recipe.json по снимкам
  <python ComfyUI> -I glb_materials.py apply <тело.glb> <рецепт.json> <тело_м.glb>
  "$MS_BLENDER" -b --python tools/characters/rig/body_materials.py -- join <модель.glb> <тело_м.glb> <выход.glb>

Рецепт лежит рядом с моделью: assets/characters/<имя>/<имя>_materials.json.
"""
import sys

import bpy

SIZE = 1024     # карта материалов: зоны крупные, 2048 разницы не даёт


def load(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before and o.type == 'MESH']
    return max(new, key=lambda o: len(o.data.vertices))


def shader(ob):
    tree = ob.data.materials[0].node_tree
    return tree, next(n for n in tree.nodes if n.type == 'BSDF_PRINCIPLED')


def set_orm(ob, image):
    tree, bsdf = shader(ob)
    tex = tree.nodes.new('ShaderNodeTexImage')
    tex.image = image
    split = tree.nodes.new('ShaderNodeSeparateColor')
    tree.links.new(tex.outputs[0], split.inputs[0])
    tree.links.new(split.outputs[1], bsdf.inputs['Roughness'])
    tree.links.new(split.outputs[2], bsdf.inputs['Metallic'])


mode, *a = sys.argv[sys.argv.index('--') + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
body = load(a[0])
if mode == 'split':
    place = body.matrix_world.copy()
    body.parent = None
    body.matrix_world = place
    body.modifiers.clear()
    body.vertex_groups.clear()
    for o in list(bpy.data.objects):
        if o != body:
            bpy.data.objects.remove(o)
    size = next(i for i in bpy.data.images if i.size[0] > 1).size
    image = bpy.data.images.new('orm', *size)
    image.generated_color = (1, 0.55, 1, 1)
    image.colorspace_settings.name = 'Non-Color'
    image.pack()
    set_orm(body, image)
else:
    keep = set(bpy.data.objects)
    done = load(a[1])
    tree, bsdf = shader(done)
    image = bsdf.inputs['Metallic'].links[0].from_node.inputs[0].links[0].from_node.image
    image.name = 'materials'
    image.scale(SIZE, SIZE)
    image.pack()
    for o in list(bpy.data.objects):
        if o not in keep:
            bpy.data.objects.remove(o)
    set_orm(body, image)
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=a[-1], export_format='GLB', export_animations=False, export_yup=True, export_skins=True,
                          export_def_bones=False)
print('BODY', mode, '->', a[-1])
