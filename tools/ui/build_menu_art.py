"""Графика главного меню и настроек (§8.12): рама окна, ползунок, линии, логотип Mirror Souls.

Исходники — art/ui_source/menu/:
- settings_window.png — левая половина окна с картинки автора (№ 3). Кромка обведена по точкам и уточнена
  водоразделом, правая половина — зеркало левой: справа на картинке рама сливается с фоном. Надписи убраны;
- divider.png, tabline.png, knob.png — детали с картинки автора (№ 2);
- *_mask.png — буквы белым по чёрному: mirror_souls (формы букв — mirror_souls.svg), oskolki — запасной русский
  логотип, settings_title и load_title — заголовки «Настройки» и «Загрузить» (Constantia, снимок страницы).
Пишет assets/ui/menu/*.png и art/ui_source/menu/oskolki_logo.png (в игру пока не идёт).
Повторный запуск даёт те же файлы. Нужны PIL, numpy и scipy — они есть в питоне ComfyUI:
"$MS_AI_ROOT/ComfyUI_windows_portable/python_embeded/python.exe" tools/ui/build_menu_art.py
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as nd

SOURCE = Path("art/ui_source/menu")
OUT = Path("assets/ui/menu")
FRAME_SIZE = (2080, 1330)

# Кромка рамы на картинке: слева сверху вниз, потом низ и верх до оси симметрии (x = AXIS).
AXIS = 628
LEFT = [(17.5, 33), (22.5, 49), (26, 75), (30.5, 95), (29.5, 120), (24.5, 157), (28, 180), (27, 205), (21, 226), (26, 242),
        (32, 257), (32.5, 277), (32, 315), (24.5, 322), (32, 332), (35, 362), (36.5, 395), (36, 400), (34, 455), (37, 485),
        (35, 512), (37, 555), (35, 580), (37.5, 615), (35, 645), (37.5, 680), (35.5, 742), (30, 767), (30, 777), (14, 799),
        (25, 821), (29.5, 830), (28.7, 852), (22.5, 861), (29, 866), (27.5, 902), (32.5, 935), (30, 985), (32.5, 1022),
        (31, 1055), (25.7, 1065), (32.5, 1082), (35, 1160), (33, 1200), (30, 1230), (28, 1265), (28.7, 1315), (23.7, 1347),
        (26, 1370), (27, 1415), (27.5, 1450), (22.5, 1480), (15, 1507)]
BOTTOM = [(53, 1498), (110, 1490), (143, 1486.7), (173, 1490), (220, 1493), (283, 1491), (297, 1484), (337, 1482.7),
          (433, 1483), (500, 1487.7), (567, 1498), (600, 1506), (628, 1509)]
TOP = [(17.5, 33), (50, 42.7), (120, 53), (131.7, 59), (143, 55), (200, 54), (208, 51.7), (217, 57), (240, 60.7), (267, 59),
       (278, 55), (290, 59), (320, 60), (330, 65.7), (367, 65.7), (400, 61.7), (405, 64), (467, 63), (490, 59), (500, 61),
       (547, 55), (562, 47.7), (573, 50.7), (600, 45), (612, 43), (622.7, 36.7), (625, 25), (627.7, 14), (628, 14)]
INNER = [(192, 101), (586, 101), (604, 118), (640, 118), (640, 1424), (604, 1424), (586, 1437), (192, 1437), (82, 1312), (82, 218)]
DIAMOND = [(640, 10), (627, 12), (621, 34), (600, 54), (577, 69), (600, 88), (617, 106), (627, 113), (640, 113)]
DIAMOND_FLIP = 1482 + 71.7


def save(pixels: np.ndarray, path: Path, size: tuple[int, int] | None = None) -> None:
    image = Image.fromarray((np.clip(pixels, 0, 1) * 255).round().astype("uint8"), "RGBA")
    if size:
        image = image.resize(size, Image.LANCZOS)
    image.save(path, optimize=True)
    print(path.as_posix(), image.size, path.stat().st_size // 1024, "КБ")


def load(name: str) -> np.ndarray:
    return np.asarray(Image.open(SOURCE / name).convert("RGB"), float) / 255


# ---------------------------------------------------------------- Рама окна

def polygon(points: list, width: int, height: int, scale: int = 1) -> np.ndarray:
    image = Image.new("L", (width * scale, height * scale), 0)
    ImageDraw.Draw(image).polygon([(x * scale, y * scale) for x, y in points], fill=255)
    return np.asarray(image.resize((width, height), Image.LANCZOS) if scale > 1 else image, float) / 255


def widen(a: np.ndarray, by: int) -> np.ndarray:
    return np.pad(a, ((0, 0), (0, by)), mode="edge")


def half_frame() -> np.ndarray:
    """Левая половина рамы с прозрачностью и ровным тёмным нутром."""
    source = load("settings_window.png")
    source = np.concatenate([source, np.repeat(source[-1:], 1546 - source.shape[0], 0)], 0)[:, :AXIS]
    height, width = source.shape[:2]
    drawn = polygon(LEFT + BOTTOM + TOP[::-1], width, height, 4) > 0.5
    away = nd.distance_transform_edt(drawn) - nd.distance_transform_edt(~drawn)
    # Кромка — где перепад яркости сильнее всего, но не дальше нескольких пикселей от обводки.
    smooth = nd.gaussian_filter(source, (0.7, 0.7, 0))
    edge = np.sqrt(sum(nd.sobel(smooth[..., c], 0) ** 2 + nd.sobel(smooth[..., c], 1) ** 2 for c in range(3)))
    edge = np.clip(edge / np.percentile(edge[np.abs(away) < 6], 96), 0, 1)
    cost = np.clip(edge * (1 - np.abs(away + 0.5) / 9), 0, 1)
    band = np.where(np.arange(height) > 1240, 2.2, 4.0)[:, None]
    seeds = np.zeros((height, width), np.int16)
    seeds[away > band] = 1
    seeds[away < -band] = 2
    seeds[:, -1] = np.where(drawn[:, -1], 1, 2)
    inside = nd.watershed_ift((cost * 255).astype(np.uint8), seeds, structure=np.ones((3, 3))) == 1
    inside = np.pad(inside, 8, mode="edge")
    inside = nd.binary_closing(nd.binary_opening(inside) | (np.pad(away, 8, mode="edge") > 3.5), iterations=2)[8:-8, 8:-8]
    alpha = np.clip((nd.gaussian_filter(widen(inside.astype(float), 6), 1.3)[:, :width] - 0.52) / 0.34 + 0.5, 0, 1)
    # Цвет кромки — изнутри рамы, чтобы по краю не тянулся фон картинки.
    core = nd.binary_erosion(widen(inside, 6))[:, :width]
    near = nd.distance_transform_edt(~core, return_indices=True)[1]
    color = np.where(core[..., None], source, source[near[0], near[1]])
    inner = nd.gaussian_filter(widen(polygon(INNER, width, height), 40), 7)[:, :width]
    dark = np.ones((height, width, 3)) * np.median(color[(inner > 0.9) & (color.max(2) < 0.10)], 0) * 0.95
    dark += nd.gaussian_filter(np.random.default_rng(2).standard_normal((height, width)), 0.9)[..., None] * 0.006
    frame = np.dstack([color * (1 - inner[..., None]) + dark * inner[..., None], alpha])
    # Нижний ромб — перевёрнутый верхний: внизу на картинке его закрывает надпись.
    gem = nd.gaussian_filter(widen(polygon(DIAMOND, width, height), 8), 0.8)[:, :width]
    for y in range(8, 118):
        to = int(round(DIAMOND_FLIP - y))
        if 0 <= to < height:
            a = (gem[y] * frame[y, :, 3])[:, None]
            frame[to] = np.concatenate([frame[to, :, :3] * (1 - a) + frame[y, :, :3] * a, np.maximum(frame[to, :, 3:], a)], 1)
    return frame


def stretch(part: np.ndarray, axis: int, length: int) -> np.ndarray:
    """Растянуть кусок рамы: туда-обратно-туда, чтобы узор не тянулся и не было шва."""
    count = max(1, round(length / part.shape[axis]))
    count += count % 2 == 0
    tiled = np.concatenate([part if i % 2 == 0 else np.flip(part, axis) for i in range(count)], axis)
    size = (length, tiled.shape[0]) if axis == 1 else (tiled.shape[1], length)
    return np.dstack([np.asarray(Image.fromarray((np.clip(tiled[..., c], 0, 1) * 65535).astype("uint16")).convert("F")
                                 .resize(size, Image.LANCZOS), float) / 65535 for c in range(4)])


def build_frame() -> None:
    half = half_frame()
    width, height = FRAME_SIZE
    row = np.concatenate([half[:, :176], stretch(half[:, 176:520], 1, width // 2 - 176 - (AXIS - 520)), half[:, 520:]], 1)
    rest = height - 176 - 160 - (half.shape[0] - 1300)
    upper = rest // 2
    left = np.concatenate([row[:176], stretch(row[176:700], 0, upper), row[700:860],
                           stretch(row[860:1300], 0, rest - upper), row[1300:]], 0)
    frame = np.concatenate([left, left[:, ::-1]], 1)
    y, x = np.mgrid[0:height, 0:width]
    glow = 1.35 - 0.75 * np.clip(np.hypot((x - width / 2) / (width * 0.56), (y - height * 0.4) / (height * 0.62)), 0, 1) ** 1.6
    inset = np.clip(np.minimum(np.minimum(x - 90, width - 90 - x), np.minimum(y - 110, height - 120 - y)) / 60, 0, 1)
    frame[..., :3] *= (1 + (glow - 1) * inset)[..., None]
    dither = np.random.default_rng(1).random(frame.shape[:2] + (3,)) + np.random.default_rng(4).random(frame.shape[:2] + (3,)) - 1
    # Тёплые царапины рамы тлеют в игре (effects/ui/smoulder.gdshader): здесь — где они лежат.
    warm = np.clip((frame[..., 0] - frame[..., 2] * 1.05 - 0.012) * 11, 0, 1) * (frame[..., 3] > 0.5)
    frame[..., :3] += dither / 255
    save(frame, OUT / "panel.png")
    warm = nd.gaussian_filter(warm, 0.6)
    save(np.dstack([np.ones_like(warm)] * 3 + [warm]), OUT / "panel_ember.png")


# ---------------------------------------------------------------- Детали

def line_from_light(name: str, gain: float) -> np.ndarray:
    """Светлая деталь на тёмном фоне → цвет и прозрачность по яркости."""
    color = load(name)
    top = color.max(2, keepdims=True)
    return np.dstack([np.clip(color / np.maximum(top, 0.05) * np.maximum(top, 0.35), 0, 1),
                      np.clip((top - 0.07) * gain, 0, 1)])


def build_parts() -> None:
    save(line_from_light("divider.png", 2.2), OUT / "divider.png")
    line = line_from_light("tabline.png", 1.6)
    # Края гаснут совсем, иначе вокруг свечения виден прямоугольник.
    line[..., 3] = np.clip((line[..., 3] - 60 / 255) * 1.35, 0, 1)
    save(line, OUT / "tabline.png")
    knob = load("knob.png")
    height, width = knob.shape[:2]
    save(np.dstack([knob, polygon([(28, 3), (54, 29), (28, 57), (3, 29)], width, height, 4)]), OUT / "knob.png")


# ---------------------------------------------------------------- Старое серебро (вариант A)

def cracks(width: int, height: int, count: int, spread: float) -> np.ndarray:
    rng = np.random.default_rng(3)
    image = Image.new("L", (width, height), 0)
    draw = ImageDraw.Draw(image)
    for _ in range(count):
        x, y = rng.uniform(0, width), rng.uniform(0, height)
        angle = rng.uniform(0, 6.28)
        for _ in range(rng.integers(3, 8)):
            step = rng.uniform(14, spread)
            to = (x + np.cos(angle) * step, y + np.sin(angle) * step)
            draw.line([(x, y), to], fill=int(rng.uniform(120, 255)), width=int(rng.integers(1, 2)))
            x, y = to
            angle += rng.uniform(-0.8, 0.8)
    return np.asarray(image.filter(ImageFilter.GaussianBlur(0.7)), float) / 255


def old_silver(name: str, out: Path, width_out: int, gain: float = 1.0) -> None:
    """Буквы из маски — кованое старое серебро: скос к краю, рваная кромка, царапины и раковины."""
    rng = np.random.default_rng(11)
    mask = Image.open(SOURCE / name).convert("L")
    mask = np.asarray(mask.resize((mask.width * 2 // 3, mask.height * 2 // 3), Image.LANCZOS), float) / 255
    height, width = mask.shape

    def noise(sx: float, sy: float) -> np.ndarray:
        n = nd.gaussian_filter(rng.standard_normal((height, width)), (sy, sx), mode="wrap")
        return n / n.std()

    def light(gx: np.ndarray, gy: np.ndarray, to: tuple, power: float = 1.0) -> np.ndarray:
        lit = (-gx * to[0] - gy * to[1] + 0.35 ** 0.5 * to[2]) / np.sqrt(gx ** 2 + gy ** 2 + 0.35)
        return np.clip(lit, 0, 1) ** power

    dx = noise(9, 9) * 0.9 + noise(1.6, 1.6) * 0.35
    dy = noise(9, 9) * 0.9 + noise(1.6, 1.6) * 0.35
    yy, xx = np.mgrid[0:height, 0:width].astype(float)
    alpha = np.clip(nd.map_coordinates(mask, [yy + dy, xx + dx], order=1), 0, 1)
    depth = nd.distance_transform_edt(alpha > 0.5)
    gy, gx = np.gradient(nd.gaussian_filter(np.minimum(depth, 60), 1.1) * 1.15)
    grain = noise(0.7, 14) * 0.7 + noise(1.2, 1.2) * 0.3
    pits = np.clip(noise(1.1, 2.2) - 1.75, 0, 1.5)
    patch = nd.gaussian_filter(noise(28, 28), 6)
    patch /= patch.std()
    scratch = cracks(width, height, 300, 40) * (alpha > 0.5)
    gx = gx + nd.sobel(grain, 1) * 0.006
    gy = gy + nd.sobel(grain, 0) * 0.006
    key = light(gx, gy, (-0.55, -0.7, 0.45))
    rim = light(gx, gy, (0.7, 0.6, 0.15), 2)
    edge = np.exp(-depth / 2.2) * (alpha > 0.5)
    value = 0.13 + 0.95 * key ** 1.25 + 0.045 * grain - 0.25 * pits - 0.45 * scratch + 0.35 * edge * (0.3 + key)
    tone = np.clip(patch * 0.45 + 0.35, 0, 1)[..., None]
    color = value[..., None] * (np.array([0.86, 0.87, 0.88]) * (1 - tone) + np.array([0.70, 0.66, 0.59]) * tone)
    color += rim[..., None] * np.array([0.10, 0.13, 0.18])
    save(np.dstack([np.clip(color * gain, 0, 1), alpha]), out, (width_out, round(width_out * height / width)))


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    build_frame()
    build_parts()
    old_silver("mirror_souls_mask.png", OUT / "logo_mirror_souls.png", 1032)
    old_silver("settings_title_mask.png", OUT / "title_settings.png", 1040, 1.45)
    old_silver("load_title_mask.png", OUT / "title_load.png", 1040, 1.45)
    old_silver("oskolki_mask.png", SOURCE / "oskolki_logo.png", 1240)
