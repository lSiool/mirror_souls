r"""Кадр другой позы той же сцены — теми же камерами, что уже снятый start.png: первый кадр ролика, у которого последний — start.png.

  "$MS_BLENDER" <сцена.blend> -b --python render_same.py -- <проект>/start/cameras.json <выход.png> [сэмплов]
"""
import json
import pathlib
import sys

import bpy
import numpy as np
from mathutils import Vector

ROOT = pathlib.Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools'))
import paths  # noqa: E402

cams, out, *more = sys.argv[sys.argv.index('--') + 1:]
code = (pathlib.Path(paths.AI) / 'video2rig/blender/render_start.py').read_text(encoding='utf-8')
kit = {'__name__': 'render_start'}
exec(compile(code[:code.rindex('main()')], 'render_start.py', 'exec'), kit)     # студия и камеры — её же
spec = json.load(open(cams))
sc = bpy.context.scene
lo, hi = kit['bounds']([o for o in sc.objects if o.type == 'MESH'])
v = spec['views'][0]
lo.z = v['location'][2] - v['ortho_height'] * (0.5 - 0.12)
kit['studio'](lo, hi, int(more[0]) if more else 24, 'CYCLES')
panels = []
for v in spec['views']:
    look = Vector(v['forward'])
    cam, _ = kit['camera'](v['name'], look, Vector(v['location']) + look * 30.0, v['ortho_height'], v['width_px'], v['height_px'])
    sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = v['width_px'], v['height_px'], 100
    sc.render.filepath = f'{out}.{v["name"]}.png'
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(sc.render.filepath)
    panels.append(np.array(img.pixels[:], np.float32).reshape(img.size[1], img.size[0], 4))
    pathlib.Path(sc.render.filepath).unlink()
full = np.concatenate(panels, 1)
x = spec['views'][0]['width_px']
full[:, x - 2:x + 2, :3] = 0.03
img = bpy.data.images.new('same', full.shape[1], full.shape[0], alpha=True)
img.pixels.foreach_set(full.ravel())
img.filepath_raw, img.file_format = out, 'PNG'
img.save()
print('SAME', out)
