#!/usr/bin/env python3
"""Проверка дублей музыки боя перед отправкой автору: где голос, нет ли крика, ровно ли, есть ли место ударам.

Запуск (Python из ComfyUI — в нём torch):
    "$MS_AI_ROOT/ComfyUI_windows_portable/python_embeded/python.exe" -I -X utf8 tools/sound/music_check.py
        boss_werewolf_cold_five "boss_werewolf_cold/organ_*" [--opening 14] [--sound "A pipe organ plays."] [--beats 11-18]

Дубли — папка или маска внутри $MS_AI_ROOT/music. --opening — сколько секунд длится появление босса (0 — его нет).
--sound — насколько слышен нужный инструмент (описание по-английски). --beats — сильные доли на отрезке: искать, где
начинается бой (fight в RoomMusic.BOSSES). Числа сходства — «это минус просто оркестр», ×100; сравнивать дубли между
собой и с уже принятым треком, а не с нулём. Орган CLAP иногда принимает за хор. Слушает и выбирает автор.
"""

import argparse
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import paths  # noqa: E402

MUSIC = paths.AI / "music"
CLAP = MUSIC / "clap2m"
sys.path.append(str(MUSIC / "pylib"))
import numpy as np  # noqa: E402
import open_clip  # noqa: E402
import torch  # noqa: E402

RATE, WINDOW, STEP = 32000, 4, 4
PLAIN = ["An instrumental orchestra.", "Strings and brass play."]
CHOIR = ["A choir sings.", "A choir chants."]
SCREAM = ["A person screams.", "A loud human scream."]


def load(path):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", str(path), "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()


def levels(x):
    """Громкость по четвертям секунды, дБ."""
    q = RATE // 4
    n = len(x) // q
    return 10 * np.log10((x[:n * q].reshape(n, q) ** 2).mean(1) + 1e-9)


def beats(x, first, last):
    """Самые сильные доли на отрезке: (секунда, прирост спектра)."""
    size, hop = 2048, 400
    part = x[int(first * RATE):int(last * RATE) + size]
    window = np.hanning(size)
    spec = np.log1p(10 * np.array([np.abs(np.fft.rfft(part[i:i + size] * window)) for i in range(0, len(part) - size, hop)]))
    rise = np.maximum(0, np.diff(spec, axis=0)).sum(1)
    out = []
    for i in np.argsort(-rise):
        t = first + ((i + 1) * hop + size / 2) / RATE
        if all(abs(t - o) > 0.12 for o, _ in out):
            out.append((float(t), float(rise[i])))
        if len(out) == 8:
            break
    return sorted(out)


def middle(x):
    """Доля энергии 700–4000 Гц, %: чем меньше, тем свободнее удары и рык."""
    p = np.abs(np.fft.rfft(x)) ** 2
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    return 100 * p[(f > 700) & (f < 4000)].sum() / p.sum()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("takes", nargs="+")
    ap.add_argument("--opening", type=float, default=14.0)
    ap.add_argument("--sound", default="")
    ap.add_argument("--beats", default="")
    a = ap.parse_args()
    files = [f for t in a.takes for f in sorted(MUSIC.glob(f"{t}/*.flac") if (MUSIC / t).is_dir() else MUSIC.glob(f"{t}.flac"))]
    if not files:
        sys.exit("дублей не нашлось")
    dev = "cuda" if torch.cuda.is_available() else "cpu"
    name = f"local-dir:{CLAP}"
    model, prep = open_clip.create_model_from_pretrained(name)
    model, prep, words = model.to(dev).eval(), prep(), open_clip.get_tokenizer(name)
    print("дубль | хор: появление / бой (самое большее, с) | крик (с)" + (" | звук" if a.sound else "")
          + " | середина % | размах дБ | скачков/мин | провал у начала боя")
    with torch.inference_mode(), ThreadPoolExecutor(6) as pool:
        def text(lines):
            return model.encode_text(words(lines).to(dev), normalize=True).float().mean(0).cpu()
        plain, choir, scream = text(PLAIN), text(CHOIR), text(SCREAM)
        want = text([a.sound]) if a.sound else None
        for f, x in zip(files, pool.map(load, files)):
            at = list(range(0, int(len(x) / RATE) - WINDOW - 4, STEP))
            e = torch.stack([model.encode_audio({k: v[None].to(dev) for k, v in
                             prep((torch.from_numpy(x[s * RATE:(s + WINDOW) * RATE]), RATE)).items()}, normalize=True)[0].float().cpu() for s in at])
            like = lambda t: (100 * (e @ (t - plain))).numpy()  # noqa: E731
            fight = np.array([s >= a.opening for s in at])
            voice, cry = like(choir), like(scream)
            loud = int(np.where(fight, voice, -99).argmax())
            q = levels(x)
            body = q[int(a.opening * 4) + 8:-16]
            smooth = np.convolve(body, np.ones(8) / 8, "valid")
            hole = q[max(0, int(a.opening * 4) - 12):int(a.opening * 4) + 16].min() - np.median(q)
            row = [f"{f.parent.name}/{f.stem}",
                   (f"{voice[~fight].mean():+.0f}" if (~fight).any() else "—") + f" / {voice[fight].mean():+.0f} ({voice[loud]:+.0f} на {at[loud]})",
                   f"{cry.max():+.0f} ({at[int(cry.argmax())]})"]
            if want is not None:
                row.append(f"{like(want)[fight].mean():+.1f}")
            row += [f"{middle(x[int(a.opening * RATE):]):.0f}", f"{np.percentile(smooth, 95) - np.percentile(smooth, 5):.1f}",
                    f"{(np.diff(body) > 6).sum() / (len(body) / 240):.0f}", f"{hole:+.0f}"]
            print(" | ".join(row), flush=True)
            if a.beats:
                print("   сильные доли:", " ".join(f"{t:.2f} ({v:.0f})" for t, v in beats(x, *map(float, a.beats.split("-")))))


if __name__ == "__main__":
    main()
