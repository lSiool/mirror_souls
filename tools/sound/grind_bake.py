#!/usr/bin/env python3
"""Точило кузнеца (docs/SOUND_PLAN.md «Точило»): слои из дублей — в игру, audio/ambience/grind_*.ogg.

Запуск:
    <python из ComfyUI: в нём numpy> -I -X utf8 tools/sound/grind_bake.py <набор из ambience/smith_grind_sets.json>

Слой набора: loop — петля из ровного куска (from, length — секунды; ровнее громкость, хвост сведён в начало); cuts — отдельные скрипы,
сами находятся в дубле, берутся count самых громких; tail — затихающий звон (soft — вступает за столько мс, чтобы не было щелчка).
Петли — громкости LOOP_LUFS, одиночные — пик ONCE_PEAK; громкость в игре — GrindSound.
"""

import json
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import numpy as np  # noqa: E402
from scene_mix import RATE, ROOT, load, lufs  # noqa: E402

SEAM, LOOP_LUFS, ONCE_PEAK = 0.7, -24.0, 0.35
OUT = ROOT / "audio/ambience"


def write(x, name):
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "2", "-i", "-", "-ac", "1", "-ar", "44100",
                    "-c:a", "libvorbis", "-q:a", "5", "-fflags", "+bitexact", "-serial_offset", "1", str(OUT / f"{name}.ogg")],
                   input=np.clip(x, -1, 1).astype(np.float32).tobytes(), check=True)


def envelope(x, seconds):
    k = np.hanning(int(seconds * RATE))
    return np.sqrt(np.convolve((x ** 2).mean(1), k / k.sum(), "same") + 1e-12)


def edges(x, start_ms, end_ms):
    a, b = int(start_ms * RATE / 1000), int(end_ms * RATE / 1000)
    x = x.copy()
    x[:a] *= np.linspace(0, 1, a)[:, None] ** 2
    x[-b:] *= np.linspace(1, 0, b)[:, None] ** 2
    return x


def loop(x, b):
    x = x[int(b["from"] * RATE):int((b["from"] + b["length"]) * RATE)]
    e = envelope(x, 0.25)
    x = x * ((np.median(e) / e) ** 0.8)[:, None]
    c = int(SEAM * RATE)
    t = np.linspace(0, np.pi / 2, c)[:, None]
    out = x[:-c].copy()
    out[:c] = out[:c] * np.sin(t) + x[-c:] * np.cos(t)
    return out * 10 ** ((LOOP_LUFS - lufs(np.tile(out, (3, 1)))) / 20)


def cuts(x, count):
    e = 20 * np.log10(envelope(x, 0.08))
    on = np.flatnonzero(np.diff(np.r_[0, e > e.max() - 22, 0]))
    parts = [(a, b) for a, b in on.reshape(-1, 2) if 0.15 * RATE < b - a]
    parts = sorted(parts, key=lambda p: -(x[p[0]:p[1]] ** 2).sum())[:count]
    return [edges(x[a:min(b, a + int(1.0 * RATE))], 8, 60) for a, b in sorted(parts)]


def main():
    r = json.loads((ROOT / "tools/sound/ambience/smith_grind_sets.json").read_text(encoding="utf-8"))
    for old in OUT.glob("grind_*.ogg"):
        old.unlink()
    for name, b in r["sets"][sys.argv[1]].items():
        f = ",".join([f"highpass=f={b['highpass']}:p=2"] + ([f"lowpass=f={b['lowpass']}:p=2"] if "lowpass" in b else []))
        if "loop" in b:
            x = loop(load(f"{r['folder']}/{b['loop']}.flac", f), b)
            write(x, name)
            print(name, "петля", round(len(x) / RATE, 2), "с")
            continue
        once = cuts(load(f"{r['folder']}/{b['cuts']}.flac", f), b["count"]) if "cuts" in b else \
            [edges(load(f"{r['folder']}/{t}.flac", f)[:int(2.2 * RATE)], b["soft"], 900) for t in b["tail"]]
        for i, x in enumerate(once):
            write(x * ONCE_PEAK / np.abs(x).max(), f"{name}_{i + 1:02d}")
            print(name, i + 1, round(len(x) / RATE, 2), "с")


main()
