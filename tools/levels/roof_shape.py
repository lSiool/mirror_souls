#!/usr/bin/env python3
"""Сверить крыши домов-моделей с числами HOUSES из build_village.py (по ним FireSpot ставит огонь на скаты).

Картинка: серое — модель, как она стоит в комнате (фронтоном к камере), красное — крыша по числам. Линия должна
лежать на скатах; конёк — верх кровли, а не трубы. Нужны trimesh, numpy и PIL — Python из ComfyUI:

    "$MS_AI_ROOT/ComfyUI_windows_portable/python_embeded/python.exe" -X utf8 tools/levels/roof_shape.py <картинка.png>
"""
import math
import os
import re
import sys

import numpy as np
import trimesh
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))


def table(text, name):
    """Словарь name из текста генератора: сам генератор при импорте переписал бы комнаты."""
    return eval(re.search(r"^%s = (\{.*?^\})" % name, text, re.S | re.M).group(1), {"math": math})


def main():
    with open(os.path.join(HERE, "build_village.py"), encoding="utf-8") as file:
        text = file.read()
    houses = table(text, "HOUSES")
    picture = Image.new("RGB", (600 * len(houses), 700), "white")
    draw = ImageDraw.Draw(picture)
    for i, (key, (rot, eave, ridge, width, _depth, aside)) in enumerate(houses.items()):
        path, bottom, height, cx, cz = eval(re.search(r'"%s": (\("res.*?\))' % key, text).group(1))
        mesh = trimesh.load(os.path.join(ROOT, path[len("res://"):]), force="mesh")
        points, _ = trimesh.sample.sample_surface(mesh, 70000)
        across = (points[:, 0] - cx) * math.cos(rot) + (points[:, 2] - cz) * math.sin(rot)
        up = (points[:, 1] - bottom) / height
        at = lambda x, y: (300 + 600 * i + x * 550, 680 - y * 650)
        for x, y in zip(*at(across, up)):
            if 0 <= x < picture.width and 0 <= y < picture.height:
                picture.putpixel((int(x), int(y)), (70, 70, 70))
        draw.line([at(aside - width / 2, eave), at(aside, ridge), at(aside + width / 2, eave)], fill="red", width=3)
        draw.text(at(-0.4, 1.02), key, fill="black")
    picture.save(sys.argv[1])


if __name__ == "__main__":
    main()
