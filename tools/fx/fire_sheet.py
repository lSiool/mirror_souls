"""Ролик огня на чёрном → лист кадров для игры (effects/fire/sheets/<имя>.webp): одна серая картинка-таблица,
где яркость — жар. Цвет даёт шейдер (Flame), поэтому тот же огонь бывает оранжевым и фиолетовым.

    <python ComfyUI> -I -X utf8 tools/fx/fire_sheet.py <ролик.mp4> <имя> --crop 160,0,960,636 [--cell 256x192]
        [--grid 8x8] [--floor 0.1] [--start -1] [--preview лист.png]

--crop — x,y,ширина,высота в точках ролика: низ — линия, откуда растёт огонь. Петля: конец ролика плавно переходит
в кадры перед началом; начало (--start -1) ищется само — где эти кадры больше всего похожи.
"""
import argparse
import os
import shutil
import subprocess

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "effects", "fire", "sheets")
BLEND = 14


def ffmpeg() -> str:
    return os.environ.get("V2R_FFMPEG") or shutil.which("ffmpeg") or "ffmpeg"


def read(path: str, crop, cell) -> np.ndarray:
    """Кадры жара 0…1 в размере клетки. Веса каналов: красные кончики — слабый жар, жёлтая сердцевина — сильный."""
    x, y, w, h = crop
    raw = subprocess.run([ffmpeg(), "-v", "error", "-i", path, "-vf", f"crop={w}:{h}:{x}:{y},scale={cell[0]}:{cell[1]}:flags=area",
                          "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], capture_output=True, check=True).stdout
    rgb = np.frombuffer(raw, np.uint8).reshape(-1, cell[1], cell[0], 3).astype(np.float32) / 255.0
    return rgb @ np.array([0.45, 0.4, 0.15], np.float32)


def smooth(a, lo, hi):
    t = np.clip((a - lo) / (hi - lo), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def frame_mask(cell, top, side, foot) -> np.ndarray:
    """Огонь не упирается в края клетки: к верху и бокам тает, у основания короткий мягкий край."""
    w, h = cell
    x = np.minimum(np.arange(w) + 0.5, w - np.arange(w) - 0.5) / w
    y = (np.arange(h) + 0.5) / h
    return np.outer(smooth(y, 0.01, top) * smooth(1.0 - y, 0.0, foot), smooth(x, 0.01, side)).astype(np.float32)


def loop(heat: np.ndarray, count: int, start: int) -> tuple[np.ndarray, int]:
    last = len(heat) - count
    if last < BLEND:
        raise SystemExit(f"в ролике {len(heat)} кадров, для петли нужно {count + BLEND}")
    if start < 0:
        small = heat[:, ::4, ::4]
        start = min(range(BLEND, last + 1), key=lambda s: float(np.abs(small[s - BLEND:s] - small[s + count - BLEND:s + count]).mean()))
    out = heat[start:start + count].copy()
    for i in range(BLEND):
        k = (i + 1) / (BLEND + 1)
        out[count - BLEND + i] = out[count - BLEND + i] * (1 - k) + heat[start - BLEND + i] * k
    return out, start


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("clip")
    ap.add_argument("name")
    ap.add_argument("--crop", required=True)
    ap.add_argument("--cell", default="256x192")
    ap.add_argument("--grid", default="8x8")
    ap.add_argument("--floor", type=float, default=0.1)
    ap.add_argument("--top", type=float, default=0.3)
    ap.add_argument("--side", type=float, default=0.12)
    ap.add_argument("--foot", type=float, default=0.04)
    ap.add_argument("--start", type=int, default=-1)
    ap.add_argument("--preview")
    a = ap.parse_args()
    cell = tuple(int(v) for v in a.cell.split("x"))
    cols, rows = (int(v) for v in a.grid.split("x"))
    heat = read(a.clip, [int(v) for v in a.crop.split(",")], cell)
    top = float(np.percentile(heat, 99.7))
    heat = np.clip((heat - a.floor) / (top - a.floor), 0.0, 1.0)
    # Полуподставка и угли неподвижны и тусклы: вычесть то, что в точке горит всегда, но слабо.
    still = np.percentile(heat, 10, axis=0)
    heat = np.clip(heat - still * (1.0 - smooth(still, 0.08, 0.25)), 0.0, 1.0) * frame_mask(cell, a.top, a.side, a.foot)
    frames, start = loop(heat, cols * rows, a.start)
    sheet = frames.reshape(rows, cols, cell[1], cell[0]).swapaxes(1, 2).reshape(rows * cell[1], cols * cell[0])
    os.makedirs(OUT, exist_ok=True)
    path = os.path.normpath(os.path.join(OUT, a.name + ".webp"))
    Image.fromarray((sheet * 255).astype(np.uint8)).convert("RGB").save(path, quality=88, method=6)
    seam = float(np.abs(frames[0] - frames[-1]).mean())
    step = float(np.abs(np.diff(frames, axis=0)).mean())
    print(f"{a.name}: кадры {start}…{start + len(frames) - 1}, лист {sheet.shape[1]}×{sheet.shape[0]}, "
          f"{os.path.getsize(path) // 1024} КБ, стык {seam:.4f} против обычного шага {step:.4f}")
    if a.preview:
        Image.fromarray((sheet[: cell[1] * 3] * 255).astype(np.uint8)).save(a.preview)


if __name__ == "__main__":
    main()
