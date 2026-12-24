#!/usr/bin/env python3
"""Фон отражения: порывы ветра, которые раскачивают стеклянные ноты, — глухо и глубоко, как с той стороны зеркала.

Запуск:
    <python из ComfyUI: в нём numpy> -I -X utf8 tools/sound/mirror_wind.py [вариант,вариант]

Варианты — tools/sound/ambience/mirror_wind.json. Ветер — готовая запись (wind, на диске $MS_AI_ROOT/sound), замедленная в
slow раз: ниже и тяжелее. Порывы (gusts, секунды вершин; sizes — их сила; rise и fall — подъём и спад; reverse — доля порывов задом наперёд:
долго растёт и обрывается) — огибающая. Ноты — тот же ветер через очень узкие полосы (width, Гц) на нотах chords: сколько ветра,
столько и звона, поэтому они дышат вместе. high — громкость тех же нот двумя октавами выше, дБ. Всё — в долгом эхе
(echo, с). bed — тихая подложка. Уровни wind_db, notes_db, bed_db — дБ. Звук сразу замкнут в петлю: всё считается по кругу.
Результат — $MS_AI_ROOT/sound/mirror_wind/<вариант>.flac.
"""

import json
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import numpy as np  # noqa: E402
from scene_mix import RATE, ROOT, SOUND, load, seamless  # noqa: E402

NAMES = {n: i for i, n in enumerate("C C# D D# E F F# G G# A A# B".split())}


def hz(note):
    return 440.0 * 2 ** ((NAMES[note[:-1]] + 12 * (int(note[-1]) + 1) - 69) / 12)


def level(x, db):
    """Громкость по самым громким местам."""
    q = RATE // 2
    e = np.sqrt((x[:len(x) // q * q].reshape(-1, q, 2) ** 2).mean((1, 2)))
    return x * 10 ** (db / 20) / np.percentile(e, 95)


def source(name, slow, n):
    """Запись, замедленная в slow раз (ниже и тяжелее), по кругу до n отсчётов."""
    x = load(name, f"highpass=f=60,asetrate={int(RATE / slow)},aresample={RATE}")
    x = seamless(x[RATE:-RATE])
    return np.resize(x, (n, 2)) if len(x) >= n else np.concatenate([x] * (n // len(x) + 1))[:n]


def around(x, size):
    """Скользящее среднее по кругу."""
    s = np.cumsum(np.concatenate([x[-size:], x, x[:size]]))
    h = size // 2
    return (s[size + h:size + h + len(x)] - s[h:h + len(x)]) / size


def flat(x):
    """Убирает у записи свои порывы: дышит только огибающая."""
    e = np.sqrt(np.maximum(around((x ** 2).mean(1), RATE), 0))
    return x / np.maximum(e, np.percentile(e, 20))[:, None]


def swell(v, n, lag=0.0, longer=1.0):
    """Огибающая порывов по кругу."""
    t = np.arange(n) / RATE
    size, out = n / RATE, np.full(n, v["calm"])
    for i, at in enumerate(v["gusts"]):
        size_now = v["sizes"][i % len(v["sizes"])]
        # Слабый порыв и короче.
        rise, fall = v["rise"] * (0.5 + 0.5 * size_now), v["fall"] * longer * (0.5 + 0.5 * size_now)
        if i in v.get("reverse", []):
            rise, fall = fall, 0.35 * longer
        d = (t - at - lag + size / 2) % size - size / 2
        out += np.where(d < 0, np.exp(-(d / rise * 1.7) ** 2), np.exp(-(d / fall * 1.7) ** 2)) * size_now
    return np.minimum(out, 1.2)[:, None]


def ring(spec, f, notes, width):
    """Узкие полосы на нотах и слабых стеклянных призвуках."""
    gain = np.zeros(len(f))
    for note in notes:
        for part, amp in ((1.0, 1.0), (2.0, 0.25), (2.76, 0.2), (5.4, 0.08)):
            c = hz(note) * part
            gain += amp / (1 + ((f - c) / width) ** 2) * (hz("D3") / c) ** 0.5
    # Сам ветер к верхам слабеет — ноты выравниваются по его уровню вокруг.
    size = max(1, int(40 * len(f) / f[-1]))
    base = np.sqrt(np.maximum(around((np.abs(spec) ** 2).mean(1), size), 0))
    return spec * (gain / (base + base.max() * 1e-7))[:, None]


def deep(x, seconds, rng, wet, dark):
    """Долгое тёмное эхо по кругу: верх гаснет быстрее низа."""
    n = len(x)
    m = min(n, int(seconds * 1.6 * RATE))
    t = np.arange(m) / RATE
    noise = rng.standard_normal((m, 2))
    f = np.fft.rfftfreq(m, 1 / RATE)
    low = np.fft.irfft(np.fft.rfft(noise, axis=0) / (1 + (f / dark) ** 2)[:, None], m, axis=0)
    tail = (low / low.std() * np.exp(-6.9 * t / seconds)[:, None] + 0.25 * noise * np.exp(-6.9 * t / (seconds * 0.35))[:, None])
    tail *= np.minimum(1, t / 0.06)[:, None]
    tail /= np.sqrt((tail ** 2).sum(0))
    far = np.fft.irfft(np.fft.rfft(x, axis=0) * np.fft.rfft(tail, n, axis=0), n, axis=0)
    return (1 - wet) * x + wet * far


def build(v):
    n = int(v["seconds"] * RATE)
    rng = np.random.default_rng(v.get("seed", 1))
    wind = flat(source(v["wind"], v["slow"], n))
    f = np.fft.rfftfreq(n, 1 / RATE)
    body = np.fft.irfft(np.fft.rfft(wind, axis=0) / (1 + (f / v["dark"]) ** 4)[:, None] ** 0.5, n, axis=0)
    out = level(body * swell(v, n), v["wind_db"])
    # Свой ветер для каждого аккорда: у порывов по очереди разные ноты.
    spec = np.fft.rfft(wind, axis=0)
    notes = np.zeros((n, 2))
    for i, chord in enumerate(v["chords"]):
        mine = {**v, "gusts": v["gusts"][i::len(v["chords"])], "sizes": (v["sizes"] * 9)[:len(v["gusts"])][i::len(v["chords"])], "reverse": [k // len(v["chords"]) for k in v.get("reverse", []) if k % len(v["chords"]) == i], "calm": 0.0}
        x = np.fft.irfft(ring(spec, f, chord, v["width"]), n, axis=0)
        up = np.fft.irfft(ring(spec, f, [c[:-1] + str(int(c[-1]) + 2) for c in chord], v["width"] * 2), n, axis=0)
        x = x / x.std() + 10 ** (v["high"] / 20) * up / up.std()
        notes += x * swell(mine, n, lag=0.8, longer=1.5)
    out += level(notes, v["notes_db"])
    out = deep(out, v["echo"], rng, v["wet"], v["dark"] * 2)
    if "bed" in v:
        out += level(source(v["bed"], v.get("bed_slow", 1.0), n), v["bed_db"])
    return level(out, -20.0)


def main():
    recipe = json.loads((ROOT / "tools/sound/ambience/mirror_wind.json").read_text(encoding="utf-8"))
    out = SOUND / "mirror_wind"
    out.mkdir(exist_ok=True)
    for name in sys.argv[1].split(",") if len(sys.argv) > 1 else list(recipe["variants"]):
        x = build({**recipe["common"], **recipe["variants"][name]})
        peak = np.abs(x).max()
        subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "2", "-i", "-", str(out / f"{name}.flac")],
                       input=(x * min(1, 0.95 / peak)).astype(np.float32).tobytes(), check=True)
        print(f"{name}: {len(x) / RATE:.0f} с, пик {20 * np.log10(peak):.0f} дБ", flush=True)


if __name__ == "__main__":
    main()
