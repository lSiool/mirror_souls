#!/usr/bin/env python3
"""Нарезка настоящих записей земли на отдельные шаги (docs/SOUND_PLAN.md «Топот перед тараном»): дубли для hit_mix.py.

Запуск: <python> tools/sound/ground_cuts.py
Записи (все CC0) — $MS_DOWNLOADS/ground_steps/, откуда они — в SOUND_PLAN, там же.
Результат — $MS_AI_ROOT/sound/ground_real/<имя>.flac.
"""

import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import paths  # noqa: E402

SOURCE = Path(paths.DOWNLOADS) / "ground_steps"
OUT = Path(paths.AI) / "sound" / "ground_real"
# Лопата в землю: секунды втыканий в записи.
SHOVEL = (0.03, 1.46, 2.83, 4.0, 5.16, 6.28, 7.39, 8.5, 9.37)
MUD = (3, 5, 14, 17, 18, 24)


def cut(source, name, *args):
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", *args, "-i", str(source), "-ac", "1", "-ar", "44100", "-af", "volume=-6dB", str(OUT / f"{name}.flac")], check=True)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    shovel = next((SOURCE / "shovel").glob("*.ogg"))
    for i, at in enumerate(SHOVEL, 1):
        cut(shovel, f"shovel_{i:02}", "-ss", str(at), "-t", "0.5")
    for n in MUD:
        cut(SOURCE / "mud/files" / f"mud_{n:02}.ogg", f"mud_{n:02}")
    for f in ("gravel", "mud02", "leaves01", "wood01", "wood02", "wood03"):
        cut(SOURCE / "kdd/files" / f"{f}.ogg", f"kdd_{f}")
    print(len(list(OUT.glob("*.flac"))), "дублей:", OUT)


if __name__ == "__main__":
    main()
