"""Текстуры глаз для набора art/blender/kit_eyes.blend (свои, без сторонних лицензий).

  "$MS_AI_ROOT/ComfyUI_windows_portable/python_embeded/python.exe" -I tools/characters/eyes/make_eye_textures.py [имя r,g,b форма] ...

Без аргументов — набор по умолчанию (PRESETS). Картинки — art/eyes/eye_<имя>.png, 512×512.
Раскладка: глаз «спереди» — центр картинки = центр зрачка; радужка — круг радиусом IRIS доли полуширины,
дальше белок/склера. Развёртку глазного яблока делает build_eye_kit.py (проекция вдоль −Y).
Форма зрачка: round (человек, волк), slit (кошка, змея, ящер), none (нежить — сплошная радужка; свечение — эффектом в игре).
"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", ".."))
OUT = os.path.join(ROOT, "art", "eyes")
SIZE = 512
# имя: (цвет радужки внутри, снаружи), склера, доля радужки, форма зрачка, размер зрачка
PRESETS = {
    "wolf":  ((235, 170, 40), (150, 70, 15), (70, 45, 25), 0.92, "round", 0.30),
    "human": ((120, 150, 165), (55, 75, 90), (225, 215, 205), 0.48, "round", 0.38),
    "slit":  ((200, 190, 60), (90, 110, 20), (60, 55, 25), 0.95, "slit", 0.85),
    "undead": ((185, 205, 225), (95, 115, 140), (40, 40, 48), 0.95, "none", 0.0),
}


def make(name, inner, outer, sclera, iris_r, pupil, pupil_size, seed=7):
    rnd = random.Random(seed)
    img = Image.new("RGB", (SIZE, SIZE), sclera)
    px = img.load()
    c = SIZE / 2
    R = iris_r * c
    fibers = [rnd.uniform(-1, 1) for _ in range(180)]
    for y in range(SIZE):
        for x in range(SIZE):
            dx, dy = x - c, y - c
            r = math.hypot(dx, dy)
            if r > R:
                # склера: лёгкое затемнение к краю (глаз уходит в глазницу)
                k = min(1.0, (r - R) / (c - R + 1e-6))
                px[x, y] = tuple(int(s * (1 - 0.35 * k)) for s in sclera)
                continue
            t = r / R
            a = (math.atan2(dy, dx) + math.pi) / (2 * math.pi)
            f = fibers[int(a * len(fibers)) % len(fibers)]
            col = [inner[i] * (1 - t) + outer[i] * t for i in range(3)]
            shade = 1 + 0.12 * f * (0.3 + t)                     # радиальные волокна
            if t > 0.85:                                          # тёмный ободок радужки (limbal ring)
                shade *= 1 - 0.55 * (t - 0.85) / 0.15
            px[x, y] = tuple(max(0, min(255, int(v * shade))) for v in col)
    d = ImageDraw.Draw(img)
    if pupil == "round":
        pr = pupil_size * R
        d.ellipse([c - pr, c - pr, c + pr, c + pr], fill=(8, 6, 5))
    elif pupil == "slit":
        h, w = pupil_size * R, 0.12 * R
        d.ellipse([c - w, c - h, c + w, c + h], fill=(8, 6, 5))
    img = img.filter(ImageFilter.GaussianBlur(1.2))
    # блик — маленький, чтобы читался «мокрый» глаз и без отражений в движке
    hl = Image.new("L", (SIZE, SIZE), 0)
    ImageDraw.Draw(hl).ellipse([c - 0.42 * R, c - 0.5 * R, c - 0.22 * R, c - 0.3 * R], fill=150)
    hl = hl.filter(ImageFilter.GaussianBlur(5))
    img.paste((255, 250, 240), mask=hl)
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, f"eye_simple_{name}.png")   # запасной путь; основной набор — eyekit_render.py
    img.save(path)
    print("EYE", name, path)


def main():
    args = sys.argv[1:]
    if not args:
        for n, p in PRESETS.items():
            make(n, *p)
        return
    for i in range(0, len(args), 3):  # своё: имя r,g,b форма — радужка одного тона
        n, rgb, shape = args[i:i + 3]
        col = tuple(int(v) for v in rgb.split(","))
        dark = tuple(int(v * 0.55) for v in col)
        make(n, col, dark, (60, 50, 40), 0.92, shape, 0.3 if shape == "round" else 0.85)


if __name__ == "__main__":
    main()
