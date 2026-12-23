#!/usr/bin/env python3
"""Петля из трека по музыке: ищет два похожих места (гармония и тембр), сводит их и ставит громкость.

Запуск:
    "$MS_AI_ROOT/ComfyUI_windows_portable/python_embeded/python.exe" -I -X utf8 tools/sound/music_loop.py <трек.flac> <выход.ogg> [--lufs=-17.5] [--min=100] [--xfade=1.5] [--demo=стык.mp3]

make_loop.py режет по часам — для гула этого хватает, а мелодию стык рвёт посреди такта. Здесь начало и конец
петли выбираются так, чтобы 6 с вокруг них звучали одинаково (ноты и громкость), а сдвиг уточняется по самой волне.
Петля — не короче --min секунд. --demo — 10 с до стыка и 10 с после, чтобы послушать только его.
Громкость — как у прежней музыки комнат (-17.5 LUFS). Нужны ffmpeg в PATH и numpy (есть в Python из ComfyUI).
"""

import re
import subprocess
import sys

import numpy as np

RATE, HOP, SIZE = 44100, 2048, 8192
BEFORE, AFTER = 2.0, 4.0


def load(path):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-ac", "2", "-ar", str(RATE), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64).reshape(-1, 2)


def features(mono):
    """Кадры по 46 мс: 48 полутонов (65–1000 Гц) и 12 широких полос выше; длина вектора — 1. И громкость, дБ."""
    n = (len(mono) - SIZE) // HOP
    window, freq = np.hanning(SIZE), np.fft.rfftfreq(SIZE, 1 / RATE)
    edges = np.concatenate([65.4 * 2 ** (np.arange(48) / 12), np.geomspace(1100, 9000, 13)])
    band = np.digitize(freq, edges)
    out = np.zeros((n, len(edges) - 1))
    for i in range(n):
        p = np.abs(np.fft.rfft(mono[i * HOP:i * HOP + SIZE] * window)) ** 2
        out[i] = np.bincount(band, p, len(edges) + 1)[1:len(edges)]
    level = 10 * np.log10(out.sum(1) + 1e-9)
    out = np.log1p(out / (out.mean() + 1e-12) * 10)
    return out / (np.linalg.norm(out, axis=1, keepdims=True) + 1e-9), level


def find(x, shortest):
    mono = x.mean(1)
    f, level = features(mono)
    fps = RATE / HOP
    b, a = int(BEFORE * fps), int(AFTER * fps)
    # Затухание в конце не берём: последний кадр не тише медианы больше чем на 12 дБ.
    last = np.nonzero(level > np.median(level) - 12)[0][-1]
    best, scores = (-9.0, 0, 0), []
    for lag in range(int(shortest * fps), last - a - b):
        same = (f[:-lag] * f[lag:]).sum(1) - np.abs(level[:-lag] - level[lag:]) / 25
        run = np.convolve(same, np.ones(a + b) / (a + b), "valid")  # окно начинается в s - b
        run = run[:max(0, last - a - b - lag)]
        if len(run):
            k = int(run.argmax())
            scores.append(run[k])
            best = max(best, (float(run[k]), k + b, k + b + lag))
    score, s, e = best
    s, e = s * HOP, e * HOP
    size, reach = RATE, int(0.06 * RATE)
    ref = mono[s:s + size]
    fits = [(float(np.dot(ref, w := mono[e + d:e + d + size]) / (np.linalg.norm(w) + 1e-9)), d) for d in range(-reach, reach, 4)]
    corr, d = max(fits)
    return score, float(np.median(scores)), s, e + d, corr / (np.linalg.norm(ref) + 1e-9)


def loudness(x):
    log = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-f", "f32le", "-ar", str(RATE), "-ac", "2", "-i", "-",
                          "-af", "ebur128=framelog=quiet", "-f", "null", "-"], input=x.astype(np.float32).tobytes(),
                         capture_output=True, check=True).stderr.decode("utf-8", "replace")
    return float(re.findall(r"I:\s+(-?[\d.]+) LUFS", log)[-1])


def save(x, path, *codec):
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "2", "-i", "-", *codec, path],
                   input=x.astype(np.float32).tobytes(), check=True)


def main():
    src, out = sys.argv[1], sys.argv[2]
    opts = dict(a[2:].split("=", 1) for a in sys.argv[3:] if a.startswith("--"))
    x = load(src)
    score, usual, s, e, corr = find(x, float(opts.get("min", 100)))
    c = min(int(float(opts.get("xfade", 1.5)) * RATE), len(x) - e)
    loop = x[s:e].copy()
    # Похожие волны складываются громче, разные — тише: доля равной мощности — по измеренному сходству.
    t = np.linspace(0, 1, c)[:, None]
    up, down = t, 1 - t
    norm = np.sqrt(up ** 2 + down ** 2 + 2 * max(corr, 0) * up * down)
    loop[:c] = (loop[:c] * up + x[e:e + c] * down) / norm
    loop *= 10 ** ((float(opts.get("lufs", -17.5)) - loudness(loop)) / 20)
    peak = np.abs(loop).max()
    if peak > 0.95:
        loop *= 0.95 / peak
    save(loop, out, "-c:a", "libvorbis", "-q:a", "5")
    if "demo" in opts:
        save(np.concatenate([loop[-10 * RATE:], loop[:10 * RATE]]), opts["demo"], "-b:a", "160k")
    print(f"{out}: {len(loop) / RATE:.1f} с, от {s / RATE:.1f} до {e / RATE:.1f} с; сходство мест {score:.3f} "
          f"(обычно лучшее на сдвиг {usual:.3f}), волны {corr:.2f}, пик {np.abs(loop).max():.2f}")


if __name__ == "__main__":
    main()
