#!/usr/bin/env python3
"""Тяжёлый удар из слоёв (docs/SOUND_PLAN.md «Принципы слоёв»): удар, тело, послезвучие — в один звук, и проба «как в бою».

Запуск:
    <python из ComfyUI: в нём numpy> -I -X utf8 tools/sound/hit_mix.py tools/sound/ambience/smith_ram_hits.json _таран_1 [стена] [--fight]

Рецепт: folder — папка дублей в $MS_AI_ROOT/sound; hits — имя → layers: file (дубль без .flac; с папкой — от $MS_AI_ROOT/sound), at — секунда, db — громкость
пика, tune — высота (0.8 — ниже), lowpass/highpass — Гц, length — сколько взять, с;
from — с какой секунды дубля (уже с высотой tune), если нужен не его начальный удар;
soft — вступает за столько мс: без жёсткого щелчка; fade — за сколько секунд затихает (0.25). peak — на at ставится не начало, а самый громкий миг слоя (взмах). Слой {room, db} — общее место: эхо этой длины (с) и громкости на весь звук. Серия шагов — не список слоёв, а at и db шагов и layers, где у слоя files —
дубли по шагам. Начало каждого слоя ставится точно на at:
тишина перед ударом срезается. context — отрезок боя: music (дорожка и секунда), events — звуки игры [событие, секунда, дБ],
hits — [вид, секунда, дБ]: вместо вида подставляется каждый вариант, имя которого с него начинается.
Сначала автор выбирает удар сам по себе, без музыки: каждый вариант — дважды подряд, и общий обзор 0_обзор.mp3. Пробы боя —
только потом, ключом --fight. Второй аргумент — начало имён, какие варианты делать.
Результат — $MS_AI_ROOT/sound/<папка>/<вариант>.wav (моно, 44.1 кГц — готов для Sfx), .mp3 и «…_в-бою.mp3».
"""

import json
import re
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import numpy as np  # noqa: E402
from scene_mix import RATE, ROOT, SOUND, load  # noqa: E402

PEAK = 0.7
# Проба «как в бою» громче игры на столько: больше нельзя, пик удара хрипит.
LOUDER = 4.0
# Герой и враг в 15 м от камеры, у Sfx unit_size 8 — в игре звук тише файла на столько.
CAMERA_DB = 20 * np.log10(8 / 15)


def start(x):
    """Первый миг удара: громче пика минус 26 дБ, с запасом 4 мс."""
    e = np.abs(x).max(1)
    return max(0, int(np.argmax(e > e.max() * 0.05)) - int(0.004 * RATE))


def loudest(x):
    """Самый громкий миг по кускам в 20 мс, в отсчётах."""
    n = int(0.02 * RATE)
    return int((x[:len(x) // n * n, 0].reshape(-1, n) ** 2).mean(1).argmax()) * n + n // 2


def hit(folder, layers):
    total = np.zeros((9 * RATE, 1))
    room = next((v for v in layers if "room" in v), None)
    for v in [w for w in layers if "room" not in w]:
        f = [f"asetrate={int(44100 * v['tune'])},aresample={RATE}"] if "tune" in v else []
        f += [f"{k}=f={v[k]}:p=2" for k in ("lowpass", "highpass") if k in v]
        x = load(v["file"] + ".flac" if "/" in v["file"] else f"{folder}/{v['file']}.flac", ",".join(f)).mean(1, keepdims=True)
        x = x[int(v["from"] * RATE) if "from" in v else start(x):][:int(v.get("length", 5) * RATE)]
        soft = int(v.get("soft", 0) / 1000 * RATE)
        x[:soft] *= np.linspace(0, 1, soft)[:, None] ** 2 if soft else 1
        n = min(len(x), int(v.get("fade", 0.25) * RATE))
        x[-n:] *= np.linspace(1, 0, n)[:, None] ** 2
        x *= 10 ** (v["db"] / 20) / np.abs(x).max()
        a = int(v.get("at", 0) * RATE)
        if v.get("peak"):
            a -= loudest(x)
            # Начало не влезло — обрезано, и вступает снова плавно.
            x, a = x[max(-a, 0):], max(a, 0)
            x[:soft] *= np.linspace(0, 1, len(x[:soft]))[:, None] ** 2 if soft else 1
        part = x[:len(total) - a]
        total[a:a + len(part)] += part
    if room:
        # Одно место на все слои: иначе слышно, что звук составной.
        tail = np.random.default_rng(7).standard_normal(int(room["room"] * RATE)) * np.exp(-np.linspace(0, 6.9, int(room["room"] * RATE)))
        tail = np.convolve(tail, np.ones(12) / 12, "same")
        n = len(total) + len(tail)
        wet = np.fft.irfft(np.fft.rfft(total[:, 0], n) * np.fft.rfft(tail, n), n)[:len(total)]
        total[:, 0] += wet * 10 ** (room["db"] / 20) * np.abs(total).max() / np.abs(wet).max()
    # Пик чуть прижат: удар плотнее, а не просто громче.
    total = np.tanh(total * 1.3)
    end = np.flatnonzero(np.abs(total).max(1) > 0.002)[-1]
    total = total[:end + 1] * PEAK / np.abs(total).max()
    n = min(len(total), int(0.2 * RATE))
    total[-n:] *= np.linspace(1, 0, n)[:, None]
    return total


def walk(v):
    """Несколько шагов подряд: у каждого слоя свой дубль на каждый шаг, громкость шага — db."""
    return [{**{k: w for k, w in one.items() if k != "files"}, "file": one["files"][i % len(one["files"])],
             "at": at + one.get("at", 0), "db": v["db"][i] + one["db"]} for i, at in enumerate(v["at"]) for one in v["layers"]]


def write(x, out, *args):
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", str(x.shape[1]), "-i", "-", *args, str(out)],
                   input=np.clip(x, -1, 1).astype(np.float32).tobytes(), check=True)


def main():
    r = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    out = SOUND / sys.argv[2]
    out.mkdir(parents=True, exist_ok=True)
    names = [a for a in sys.argv[3:] if not a.startswith("--")]
    hits = {k: hit(r["folder"], walk(v) if isinstance(v, dict) else v) for k, v in r["hits"].items()}
    chosen = [k for k in hits if not names or k.startswith(names[0])]
    review = []
    for k in chosen:
        x = hits[k]
        write(x, out / f"{k}.wav", "-ar", "44100", "-c:a", "pcm_s16le")
        twice = np.concatenate([np.zeros((RATE // 4, 1)), x, np.zeros((RATE // 2, 1)), x, np.zeros((RATE // 2, 1))])
        write(twice, out / f"{k}.mp3", "-b:a", "192k")
        review += [twice, np.zeros((RATE, 1))]
        q = int(0.05 * RATE)
        e = 20 * np.log10(np.sqrt((x[:len(x) // q * q].reshape(-1, q) ** 2).mean(1)) + 1e-5)
        print(f"{k}: {len(x) / RATE:.1f} с, по 0,2 с: " + " ".join(f"{v:.0f}" for v in e[::4]), flush=True)
    write(np.concatenate(review), out / "0_обзор.mp3", "-b:a", "192k")
    c = r.get("context")
    if not c or "--fight" not in sys.argv:
        return
    n = int(c["seconds"] * RATE)
    game = float(re.search(r"const VOLUME_DB := (-?[\d.]+)", (ROOT / "systems/music/room_music.gd").read_text(encoding="utf-8"))[1])
    ground = load(f"music/{c['music'][0]}.ogg")[int(c["music"][1] * RATE):][:n] * 10 ** (game / 20)
    for event, at, db in c["events"]:
        f = sorted((ROOT / "audio/sfx").rglob(f"{event}_[0-9]*.wav"))[0]
        add(ground, load(f.relative_to(ROOT / "audio").as_posix()), at, db)
    kind, at, db = c["hits"][0]
    for k in chosen:
        if k.startswith(kind):
            x = ground.copy()
            add(x, hits[k], at, db)
            for other, t, d in c["hits"][1:]:
                add(x, hits[other], t, d)
            write(x * 10 ** (LOUDER / 20), out / f"{k}_в-бою.mp3", "-b:a", "192k")


def add(ground, x, at, db):
    a = int(at * RATE)
    part = x[:len(ground) - a]
    ground[a:a + len(part)] += part * 10 ** ((db + CAMERA_DB) / 20)


if __name__ == "__main__":
    main()
