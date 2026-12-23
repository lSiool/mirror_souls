#!/usr/bin/env python3
"""Дубли музыки — автору на выбор: mp3 одной громкости, обзор подряд и обзор «под бой» со звуками игры.

Запуск:
    python -X utf8 tools/sound/music_pack.py _выбор_8 "оборотень-Д" boss_x/organ_01=орган boss_x/doom_03=погребальный
        [--part 6-32] [--under wolf --fight 20]

Дубли — <папка>/<вариант>=<подпись>, в $MS_AI_ROOT/music (фон — ../sound/<папка>/…); первый аргумент — папка для результата там же.
--part — какой отрезок каждого дубля берёт обзор. --under — ещё и обзор под бой: 22 с с секунды --fight, музыка тише,
как в игре (RoomMusic.VOLUME_DB), поверх рык и удары из audio/sfx — слышно, что мешает драться.
"""

import argparse
import re
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import paths  # noqa: E402

MUSIC = paths.AI / "music"
LUFS = -15.0
# Громкость тем боссов в игре (music_loop.py --lufs).
GAME_LUFS = -15.5
UNDER = 22
# Звук, секунда, громкость (как в Sfx.play у врага и героя).
FIGHTS = {
    "wolf": [("beast_notice", 1.0, 0), ("sword_swing", 4.2, 3), ("sword_hit", 4.5, 0), ("sword_swing", 5.6, 3), ("sword_hit", 5.9, 0),
             ("enemy_hurt", 6.0, -2), ("sword_block", 8.6, 3), ("sword_swing", 10.4, 3), ("sword_hit", 10.7, 0), ("beast_roar", 12.8, 0),
             ("sword_block", 16.5, 3), ("sword_swing", 18.0, 3), ("sword_hit", 18.3, 0)],
    "smith": [("sword_swing", 1.5, 4), ("boulder_rumble", 2.1, 0), ("sword_swing", 4.2, 3), ("sword_hit", 4.5, 0), ("sword_swing", 5.6, 3),
              ("sword_hit", 5.9, 0), ("sword_swing", 8.4, 4), ("sword_block", 8.9, 6), ("sword_swing", 12.0, 4), ("boulder_rumble", 12.7, 0),
              ("sword_swing", 15.0, 3), ("sword_hit", 15.3, 0), ("sword_swing", 18.0, 4), ("boulder_rumble", 18.6, 0)],
}


def ffmpeg(*args):
    return subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-y", *map(str, args)], capture_output=True, check=True).stderr.decode("utf-8", "replace")


def loudness(path):
    return float(re.findall(r"I:\s+(-?[\d.]+) LUFS", ffmpeg("-i", path, "-af", "ebur128=framelog=quiet", "-f", "null", "-"))[-1])


def join(files, out, cut="", tail=""):
    parts = "".join(f"[{i}]{cut or 'anull'},apad=pad_dur=0.6[a{i}];" for i in range(len(files)))
    ffmpeg(*[x for f in files for x in ("-i", f)], "-filter_complex",
           parts + "".join(f"[a{i}]" for i in range(len(files))) + f"concat=n={len(files)}:v=0:a=1{tail}", "-b:a", "160k", out)


def under_fight(take, lufs, start, events, out):
    game = float(re.search(r"const VOLUME_DB := (-?[\d.]+)", (ROOT / "systems/music/room_music.gd").read_text(encoding="utf-8"))[1])
    sounds = [sorted((ROOT / "audio/sfx").rglob(f"{name}_[0-9]*.wav"))[0] for name, _, _ in events]
    form = "aformat=sample_rates=48000:channel_layouts=stereo"
    graph = f"[0]atrim={start}:{start + UNDER},asetpts=PTS-STARTPTS,volume={GAME_LUFS - lufs + game}dB,{form}[m];"
    graph += "".join(f"[{i + 1}]{form},volume={db}dB,adelay={int(t * 1000)}:all=1[s{i}];" for i, (_, t, db) in enumerate(events))
    graph += "[m]" + "".join(f"[s{i}]" for i in range(len(events)))
    graph += f"amix=inputs={len(events) + 1}:normalize=0:duration=first,afade=t=out:st={UNDER - 1}:d=1"
    ffmpeg("-i", take, *[x for s in sounds for x in ("-i", s)], "-filter_complex", graph, out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("title")
    ap.add_argument("takes", nargs="+")
    ap.add_argument("--part", default="0-28")
    ap.add_argument("--under", choices=FIGHTS, default="")
    ap.add_argument("--fight", type=float, default=20.0)
    ap.add_argument("--lufs", type=float, default=LUFS, help="громкость mp3; фону — тише, -20")
    a = ap.parse_args()
    out = MUSIC / a.folder
    out.mkdir(exist_ok=True)
    takes = [t.split("=", 1) for t in a.takes]
    files = [MUSIC / f"{t[0]}.flac" for t in takes]
    if gone := [str(f) for f in files if not f.exists()]:
        sys.exit("нет дублей: " + ", ".join(gone))
    names = [out / f"{a.title}_{i}_{t[1] if len(t) > 1 else t[0].replace('/', '-')}.mp3" for i, t in enumerate(takes, 1)]
    with ThreadPoolExecutor(6) as pool, tempfile.TemporaryDirectory() as tmp:
        lufs = list(pool.map(loudness, files))
        limit = "alimiter=limit=0.9:level=false"
        list(pool.map(lambda f, n, v: ffmpeg("-i", f, "-af", f"volume={a.lufs - v}dB,{limit}", "-b:a", "160k", n), files, names, lufs))
        first, last = map(float, a.part.split("-"))
        join(names, out / f"0_обзор_{a.title}.mp3",
             f"atrim={first}:{last},asetpts=PTS-STARTPTS,afade=t=in:d=0.3,afade=t=out:st={last - first - 1}:d=1")
        if a.under:
            mixes = [Path(tmp) / f"{i}.wav" for i in range(len(files))]
            list(pool.map(lambda f, v, m: under_fight(f, v, a.fight, FIGHTS[a.under], m), files, lufs, mixes))
            join(mixes, out / f"0_под-бой_{a.title}.mp3", tail=f",volume=6dB,{limit}")
    for f in sorted(out.glob(f"*{a.title}*.mp3")):
        print(f)


if __name__ == "__main__":
    main()
