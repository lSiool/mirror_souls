#!/usr/bin/env python3
"""Петля из трека по музыке: ищет два похожих места (гармония и тембр), сводит их и ставит громкость.

Запуск:
    "$MS_AI_ROOT/ComfyUI_windows_portable/python_embeded/python.exe" -I -X utf8 tools/sound/music_loop.py <трек.flac> <выход.ogg> [--lufs=-17.5] [--min=100] [--xfade=1.5] [--demo=стык.mp3] [--from=0.8]
        [--intro=<трек.flac> --intro-cut=2.185,14.045 --intro-pitch=2]

make_loop.py режет по часам — для гула этого хватает, а мелодию стык рвёт посреди такта. Здесь начало и конец
петли выбираются так, чтобы 6 с вокруг них звучали одинаково (ноты и громкость), а сдвиг уточняется по самой волне.
Петля — не короче --min секунд; несколько чисел через запятую (--min=60,75,90,105) — пробует все, печатает и берёт
лучший стык (сходство мест плюс половина сходства волн); не нравится на слух — назвать другое число одно. --demo — 10 с до стыка и 10 с после, чтобы послушать только его.
--from — оставить вступление с этой секунды: файл играет от него до конца петли и дальше возвращается не в начало,
а к месту loop_offset (печатается; для темы босса — в таблицу RoomMusic.BOSSES).
--intro — поставить перед этим кусок другого трека (появление босса): --intro-cut — с какой по какую секунду,
--intro-pitch — сдвиг в полутонах под тональность боя. Печатается, где в файле начинается бой.
Громкость — как у прежней музыки комнат (-17.5 LUFS). Нужны ffmpeg в PATH и numpy (есть в Python из ComfyUI).
"""

import re
import subprocess
import sys

import numpy as np

RATE, HOP, SIZE = 44100, 2048, 8192
BEFORE, AFTER = 2.0, 4.0


def load(path, effect="anull"):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-ac", "2", "-ar", str(RATE), "-af", effect, "-f", "f32le", "-"],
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


def find(mono, f, level, shortest):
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
    if not scores:
        return -9.0, 0.0, 0, 0, 0.0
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


def opening(opts, lufs):
    """Появление босса: кусок другого трека той же громкости, края сглажены (начало 5 мс, конец 50 мс)."""
    first, last = (int(float(v) * RATE) for v in opts["intro-cut"].split(","))
    pitch = 2 ** (float(opts.get("intro-pitch", 0)) / 12)
    x = load(opts["intro"], f"rubberband=pitch={pitch:.6f}")[first:last].copy()
    x *= 10 ** ((lufs - loudness(x)) / 20)
    x[:RATE // 200] *= np.linspace(0, 1, RATE // 200)[:, None]
    x[-RATE // 20:] *= np.linspace(1, 0, RATE // 20)[:, None]
    return x


def main():
    src, out = sys.argv[1], sys.argv[2]
    opts = dict(a[2:].split("=", 1) for a in sys.argv[3:] if a.startswith("--"))
    x = load(src)
    mono = x.mean(1)
    f, level = features(mono)
    found = []
    for shortest in map(float, opts.get("min", "100").split(",")):
        if (best := find(mono, f, level, shortest))[0] > 0:
            found.append(best)
            print(f"--min={shortest:g}: петля {found[-1][2] / RATE:.1f}–{found[-1][3] / RATE:.1f} с, сходство мест {found[-1][0]:.3f}, волны {found[-1][4]:.2f}")
    if not found:
        sys.exit("трек короче петли")
    score, usual, s, e, corr = max(found, key=lambda v: v[0] + v[4] / 2)
    c = min(int(float(opts.get("xfade", 1.5)) * RATE), len(x) - e)
    loop = x[s:e].copy()
    # Похожие волны складываются громче, разные — тише: доля равной мощности — по измеренному сходству.
    t = np.linspace(0, 1, c)[:, None]
    up, down = t, 1 - t
    norm = np.sqrt(up ** 2 + down ** 2 + 2 * max(corr, 0) * up * down)
    loop[:c] = (loop[:c] * up + x[e:e + c] * down) / norm
    offset = 0.0
    if "from" in opts:
        # Стык сводится в конце файла: к концу звучит уже то, что перед началом петли.
        first = int(float(opts["from"]) * RATE)
        c = min(c, s - first)
        t = np.linspace(0, 1, c)[:, None]
        norm = np.sqrt(t ** 2 + (1 - t) ** 2 + 2 * max(corr, 0) * t * (1 - t))
        loop = x[first:e].copy()
        loop[-c:] = (loop[-c:] * (1 - t) + x[s - c:s] * t) / norm
        loop[:240] *= np.linspace(0, 1, 240)[:, None]
        offset = (s - first) / RATE
    loop *= 10 ** ((float(opts.get("lufs", -17.5)) - loudness(loop)) / 20)
    peak = np.abs(loop).max()
    if peak > 0.95:
        loop *= 0.95 / peak
    if "intro" in opts:
        start = opening(opts, float(opts.get("lufs", -17.5)))
        start *= min(1.0, 0.95 / np.abs(start).max())
        loop = np.concatenate([start, loop])
        offset += len(start) / RATE
        print(f"бой начинается с {len(start) / RATE:.4f} с")
    save(loop, out, "-c:a", "libvorbis", "-q:a", "5")
    if "demo" in opts:
        save(np.concatenate([loop[-10 * RATE:], loop[(k := int(offset * RATE)):k + 10 * RATE]]), opts["demo"], "-b:a", "160k")
    print(f"{out}: {len(loop) / RATE:.1f} с, от {s / RATE:.1f} до {e / RATE:.1f} с; сходство мест {score:.3f} "
          f"(loop_offset={offset:.4f}; обычно лучшее на сдвиг {usual:.3f}), волны {corr:.2f}, пик {np.abs(loop).max():.2f}")


if __name__ == "__main__":
    main()
