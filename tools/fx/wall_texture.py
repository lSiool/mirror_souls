"""Картинка материала → серая текстура стены арены (effects/arena_wall/<имя>.webp). Цвет даёт шейдер по боссу.

    <python ComfyUI> -I -X utf8 tools/fx/wall_texture.py <картинка.png> <имя> [--crop 12,12,744,1512] [--black 0.04] [--white 0.9]

Картинки делает gen3.py (--style none, 768×1536, вид строго спереди, серебро на чёрном); описания и сиды — docs/ART_PIPELINE.md.
"""
import argparse
import os

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "effects", "arena_wall")
SIZE = (640, 1280)

p = argparse.ArgumentParser()
p.add_argument("picture")
p.add_argument("name")
p.add_argument("--crop", default="0,0,768,1536")
p.add_argument("--black", type=float, default=0.03)
p.add_argument("--white", type=float, default=0.95)
a = p.parse_args()
x, y, w, h = map(int, a.crop.split(","))
grey = Image.open(a.picture).convert("L").crop((x, y, x + w, y + h)).resize(SIZE, Image.LANCZOS)
v = np.clip((np.asarray(grey, np.float32) / 255.0 - a.black) / (a.white - a.black), 0.0, 1.0)
os.makedirs(OUT, exist_ok=True)
Image.fromarray((v * 255.0 + 0.5).astype(np.uint8), "L").convert("RGB").save(os.path.join(OUT, a.name + ".webp"), quality=90, method=6)
print(a.name, "средняя яркость %.2f" % v.mean())
