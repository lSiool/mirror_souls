#!/usr/bin/env python3
"""Принятые звуковые сцены — в игру: петли основы и редкие звуки из ambience/scenes.json в audio/ambience/.

Запуск:
    <python из ComfyUI: в нём numpy> -I -X utf8 tools/sound/scene_bake.py fire,after,yard

Берёт слои, у которых есть "as" — имя в игре: петля — <имя>.ogg, редкий звук — <имя>_01.ogg, _02… ("spot": true — моно,
звучит из точки комнаты). Обработка — та же, что в scene_mix.py. Все файлы пишутся с одной громкостью FILE_DB, а громкость
из сцены печатается для таблицы RoomAmbience.SCENES (db). Сид эха постоянный: повтор даёт те же файлы.
"""

import json
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import numpy as np  # noqa: E402
from scene_mix import RATE, ROOT, layer, one, seamless  # noqa: E402

FILE_DB = -24.0
OUT = ROOT / "audio/ambience"


def write(x, name, mono):
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "2", "-i", "-", "-ac", "1" if mono else "2",
                    "-ar", "44100", "-c:a", "libvorbis", "-q:a", "5", "-fflags", "+bitexact", "-serial_offset", "1", str(OUT / f"{name}.ogg")],
                   input=np.clip(x, -1, 1).astype(np.float32).tobytes(), check=True)


def main():
    OUT.mkdir(exist_ok=True)
    scenes = json.loads((ROOT / "tools/sound/ambience/scenes.json").read_text(encoding="utf-8"))
    for key in sys.argv[1].split(","):
        for b in scenes[key]["base"]:
            if "as" in b:
                x = layer({**b, "lufs": FILE_DB})
                x = x if b.get("loop") else seamless(x)
                write(x, b["as"], b.get("spot"))
                print(f"{key}: {b['as']}  петля {len(x) / RATE:.0f} с, db {b['lufs'] - FILE_DB:+.0f}")
        for r in scenes[key]["rare"]:
            if "as" in r:
                for i in range(len(r["files"])):
                    write(one({**r, "db": FILE_DB}, i, np.random.default_rng(1)), f"{r['as']}_{i + 1:02d}", r.get("spot"))
                print(f"{key}: {r['as']}  вариантов {len(r['files'])}, db {r['db'] - FILE_DB:+.0f}")


if __name__ == "__main__":
    main()
