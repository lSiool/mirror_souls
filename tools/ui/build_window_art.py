"""Графика окон в духе Souls (§8.12, автор 2026-12-31: «B, без рамы»): линия под заголовком, блюдце ячейки, значки
меню паузы и места, которые видно в зеркале выбранного пункта.

Исходники — art/ui_source/windows/ (нарисованы FLUX 3 Klein по нашему HUD, ART_PIPELINE):
- rule.png — кованая линия с шипами; слева на ней ткань, поэтому правая половина отражается налево;
- plate.png — блюдце под предметом;
- pause_relic.png, pause_iron.png — два набора значков паузы, по шесть на листе (3 × 2, порядок — ICONS). В игре
  «Реликвия»; «Железо» лежит рядом про запас (PausePanel.ICONS).
Места — наши концепты art/concepts/locations/.
Пишет assets/ui/menu/{rule,plate}.png, assets/ui/menu/pause_<набор>/*.png, assets/ui/menu/places/*.jpg.
Повторный запуск даёт те же файлы. Нужны PIL, numpy и scipy — они есть в питоне ComfyUI:
"$MS_AI_ROOT/ComfyUI_windows_portable/python_embeded/python.exe" tools/ui/build_window_art.py
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageOps
from scipy import ndimage as nd

SOURCE = Path("art/ui_source/windows")
PLACES = Path("art/concepts/locations")
OUT = Path("assets/ui/menu")
ICONS = ["equipment", "items", "status", "map", "settings", "exit"]
ICON_SIZE = 256
# Яркость набора: железо на листе темнее.
GAIN = {"relic": 1.15, "iron": 1.45}
# Места зеркала: разные биомы, чтобы каждый раз — «совсем другое место».
SEEN = ["inferno_river", "forest_02_hut_abyss", "crypts_belltower", "mines_drift", "inferno_obsidian",
        "chapel_glassworks", "mines_wheel", "crypts_quarter", "forest_05_swamp_knight"]


def read(name):
    return np.asarray(Image.open(SOURCE / f"{name}.png").convert("RGB")).astype(float)


def rgba(colour, alpha):
    return Image.fromarray(np.dstack([colour, alpha * 255]).clip(0, 255).astype(np.uint8), "RGBA")


def trim(picture, least=0.4):
    alpha = np.asarray(picture)[..., 3]
    return picture.crop(Image.fromarray(((alpha > least * 255) * 255).astype(np.uint8)).getbbox())


def outside(light, level):
    """Чернота, соединённая с краем картинки."""
    parts, _ = nd.label(light < level)
    edge = set(np.r_[parts[0], parts[-1], parts[:, 0], parts[:, -1]]) - {0}
    return np.isin(parts, list(edge))


def rule():
    a = read("rule")
    light = nd.gaussian_filter(a.max(2), 0.6)
    alpha = np.clip((light - 12) / 34, 0, 1)
    made = trim(rgba(a * 1.15 / np.maximum(alpha[..., None], 0.5), alpha), 0.35)
    half = made.crop((made.width - made.width // 2, 0, made.width, made.height))
    whole = Image.new("RGBA", (half.width * 2, half.height))
    whole.paste(ImageOps.mirror(half), (0, 0))
    whole.paste(half, (half.width, 0))
    whole = trim(whole, 0.35)
    whole.save(OUT / "rule.png", optimize=True)
    print("rule", whole.size)


def plate():
    a = read("plate")
    alpha = nd.gaussian_filter((~outside(nd.gaussian_filter(a.max(2), 1), 14)).astype(float), 1)
    made = trim(rgba(a * 1.1, alpha)).resize((420, 129), Image.LANCZOS)
    made.save(OUT / "plate.png", optimize=True)


def icon(a, gain):
    """Один предмет с листа: фон и чёрные просветы внутри — прозрачные."""
    light = nd.gaussian_filter(a.max(2), 1.0)
    base = np.median(np.r_[light[0], light[-1]])
    thing = ~outside(light, base + 9)
    parts, count = nd.label(nd.binary_dilation(thing, iterations=9))
    biggest = np.argmax(nd.sum(thing, parts, range(1, count + 1))) + 1
    thing &= parts == biggest
    holes = nd.binary_opening(thing & (light < base + 7), iterations=3)
    alpha = nd.gaussian_filter((thing & ~holes).astype(float), 0.9)
    made = trim(rgba(255 * (a / 255) ** (1 / gain) * 1.06, alpha))
    room = ICON_SIZE - 8
    made = ImageOps.contain(made, (room, room), Image.LANCZOS)
    whole = Image.new("RGBA", (ICON_SIZE, ICON_SIZE))
    whole.alpha_composite(made, ((ICON_SIZE - made.width) // 2, (ICON_SIZE - made.height) // 2))
    return whole


def icons(name):
    a = read(f"pause_{name}")
    high, wide = a.shape[:2]
    # Границы сетки — самые тёмные столбцы и строка между предметами.
    columns = nd.gaussian_filter1d(a.max(2).sum(0), 6)
    rows = nd.gaussian_filter1d(a.max(2).sum(1), 6)

    def darkest(line, size, start, end):
        return int(size * start) + int(np.argmin(line[int(size * start):int(size * end)]))

    xs = [0, darkest(columns, wide, 0.25, 0.42), darkest(columns, wide, 0.60, 0.74), wide]
    ys = [0, darkest(rows, high, 0.40, 0.60), high]
    folder = OUT / f"pause_{name}"
    folder.mkdir(parents=True, exist_ok=True)
    for i, which in enumerate(ICONS):
        row, column = divmod(i, 3)
        cell = a[ys[row]:ys[row + 1], xs[column]:xs[column + 1]]
        icon(cell, GAIN[name]).save(folder / f"{which}.png", optimize=True)


def places():
    folder = OUT / "places"
    folder.mkdir(parents=True, exist_ok=True)
    for name in SEEN:
        picture = Image.open(PLACES / f"{name}.png").convert("RGB")
        ImageOps.fit(picture, (1024, 512), Image.LANCZOS).save(folder / f"{name}.jpg", quality=86)


if __name__ == "__main__":
    rule()
    plate()
    for one in GAIN:
        icons(one)
    places()
    print("окна: готово")
