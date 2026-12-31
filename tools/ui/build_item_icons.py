"""Нарисованные значки предметов (§8.12): вырезает вещь с чёрного фона и кладёт в assets/ui/icons/<id>.png.

Исходники — art/ui_source/icons/<id>.jpg: по одному предмету на чёрном (FLUX 3 Klein, ART_PIPELINE). Свечение и дым
вокруг вещи остаются полупрозрачными. Значок .png ItemCatalog берёт раньше старого .svg.
Без имён — все, с именами — только они. Повторный запуск даёт те же файлы. Нужен питон ComfyUI (PIL, numpy, scipy):
"$MS_AI_ROOT/ComfyUI_windows_portable/python_embeded/python.exe" tools/ui/build_item_icons.py [id …]
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageOps
from scipy import ndimage as nd

SOURCE = Path("art/ui_source/icons")
OUT = Path("assets/ui/icons")
SIZE = 320
# Сквозные вещи: чернота внутри контура (между луком и тетивой, в кольце ключа) — просвет.
HOLLOW = {"bow_guard", "bow_hunter", "has_bow", "chain_hook", "crypt_key", "lantern", "armor_smith_apron"}
# Из одного света: прозрачность — по яркости, без чёрной кромки.
LIGHT = {"echoes", "glint", "boss_smith_echo"}


def cut(name):
    a = np.asarray(Image.open(SOURCE / f"{name}.jpg").convert("RGB")).astype(float)
    light = a.max(2)
    border = np.r_[light[:8].ravel(), light[-8:].ravel(), light[:, :8].ravel(), light[:, -8:].ravel()]
    base = np.median(border)
    dark = nd.gaussian_filter(light, 1.0) < base + 9
    parts, _ = nd.label(dark)
    outside = np.isin(parts, list(set(np.r_[parts[0], parts[-1], parts[:, 0], parts[:, -1]]) - {0}))
    alpha = nd.gaussian_filter((~nd.binary_dilation(outside, iterations=1)).astype(float), 0.8)
    alpha = np.maximum(alpha, np.clip((light - base - 8) / 90, 0, 1) * outside)
    if name in HOLLOW:
        holes = nd.binary_opening(~outside & (nd.gaussian_filter(light, 1.0) < base + 7), iterations=3)
        alpha *= 1 - nd.gaussian_filter(holes.astype(float), 0.9)
    if name in LIGHT:
        alpha = np.clip((light - base - 6) / 80, 0, 1)
        a = a / np.maximum(alpha[..., None], 0.5)
    # Крошки у края картинки — не вещь.
    pieces, count = nd.label(alpha > 0.25)
    sizes = nd.sum(alpha > 0.25, pieces, range(1, count + 1))
    keep = np.isin(pieces, [i + 1 for i, size in enumerate(sizes) if size > 0.004 * max(sizes)])
    alpha *= nd.gaussian_filter(nd.binary_dilation(keep, iterations=14).astype(float), 3) if name not in LIGHT else 1.0
    made = Image.fromarray(np.dstack([np.clip(a * 1.08, 0, 255), alpha * 255]).astype(np.uint8), "RGBA")
    made = made.crop(Image.fromarray(((alpha > 0.25) * 255).astype(np.uint8)).getbbox())
    made = ImageOps.contain(made, (SIZE - 8, SIZE - 8), Image.LANCZOS)
    whole = Image.new("RGBA", (SIZE, SIZE))
    whole.alpha_composite(made, ((SIZE - made.width) // 2, (SIZE - made.height) // 2))
    whole.save(OUT / f"{name}.png", optimize=True)


if __name__ == "__main__":
    names = sys.argv[1:] or sorted(path.stem for path in SOURCE.glob("*.jpg"))
    for one in names:
        cut(one)
    print("значки предметов:", len(names))
