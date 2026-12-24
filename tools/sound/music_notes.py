#!/usr/bin/env python3
"""Правка нот (ABC) готового варианта музыки: убрать голос и, если нужно, вставить одну фразу из другого варианта.

Запуск:
    python -X utf8 tools/sound/music_notes.py boss_blacksmith/forge_03 boss_blacksmith/iron_a
    python -X utf8 tools/sound/music_notes.py boss_blacksmith/forge_03 boss_blacksmith/iron_b
        --phrase boss_blacksmith/forge_04:62-65 --at 57
    python -X utf8 tools/sound/music_notes.py boss_werewolf/piano_01 wolf_notes/six --opening tools/sound/music/boss_werewolf_opening.abc

Первый — чьи ноты берём, второй — куда записать (json рядом с вариантами, для music_gen.py --notes).
Партия голоса становится паузами; где играл только голос, его мелодию берут инструменты. --phrase — такты
(с 1) чужого варианта, оба голоса целиком; --at — с какого такта поставить. Размер и тональность должны совпадать.
--opening — такты вступления из файла (строки V: и такты, L:1/16) перед нотами: появление босса и бой играются
одним куском, без склейки звука; длина трека растёт на них сама.
--skip — сколько тактов отбросить с начала (вторая фаза вступает сразу риффом); --bpm — другой темп: длина трека меняется с ним.
"""

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import paths  # noqa: E402

MUSIC = paths.AI / "music"


def notes_in(bar):
    return re.search(r"[A-Ga-g]", re.sub(r'"[^"]*"', "", bar)) is not None


def read(name):
    info = json.loads((MUSIC / f"{name}.json").read_text(encoding="utf-8"))
    head, bars, marks, voice = [], {"Vocal": [], "Ins": []}, {}, None
    for line in info["abc"].splitlines():
        if line.startswith("%"):
            marks[len(bars["Vocal"])] = line
        elif m := re.match(r"V: (Vocal|Ins)\s*$", line):
            voice = m[1]
        elif voice is None:
            head.append(line)
        else:
            for bar in filter(str.strip, line.split("|")):
                rest = re.fullmatch(r"\s*Z(\d*)\s*", bar)
                bars[voice] += ["Z"] * int(rest[1] or 1) if rest else [bar]
    if len(bars["Vocal"]) != len(bars["Ins"]):
        sys.exit(f"{name}: у голоса {len(bars['Vocal'])} тактов, у инструментов {len(bars['Ins'])}")
    return info, head, bars, marks


def write(head, bars, marks):
    out, total = list(head), len(bars["Vocal"])
    cuts = sorted(set(marks) | {0, total})
    for a, b in zip(cuts, cuts[1:]):
        if a in marks:
            out.append(marks[a])
        for i in range(a, b, 4):
            for voice in ("Vocal", "Ins"):
                out += [f"V: {voice}", "|".join(bars[voice][i:min(i + 4, b)]) + "|"]
    return "\n".join(out) + "\n"


def opening(path, unit):
    """Такты вступления; длины нот — под шаг L:1/unit основных нот."""
    bars, voice = {"Vocal": [], "Ins": []}, None
    for line in Path(path).read_text(encoding="utf-8").splitlines():
        if m := re.match(r"V: (Vocal|Ins)\s*$", line):
            voice = m[1]
        elif voice and not line.startswith("%"):
            bars[voice] += filter(str.strip, line.split("|"))
    k = unit // 16
    longer = lambda m: m[0] if m[1] else m[2] + str(int(m[3] or 1) * k).removesuffix("1" if int(m[3] or 1) * k == 1 else "?")
    return {v: [re.sub(r"(\"[^\"]*\")|([_^=]*[A-Ga-gz][,']*)(\d*)", longer, b) for b in bs] for v, bs in bars.items()}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("source")
    ap.add_argument("target")
    ap.add_argument("--phrase", default="")
    ap.add_argument("--at", type=int, default=0)
    ap.add_argument("--opening", default="")
    ap.add_argument("--skip", type=int, default=0)
    ap.add_argument("--bpm", type=int, default=0)
    a = ap.parse_args()
    info, head, bars, marks = read(a.source)
    size = int(re.search(r"(?m)^M:(\d+)/(\d+)", info["abc"])[1]) * int(re.search(r"(?m)^L:1/(\d+)", info["abc"])[1]) \
        // int(re.search(r"(?m)^M:(\d+)/(\d+)", info["abc"])[2])
    for i, bar in enumerate(bars["Vocal"]):
        if notes_in(bar):
            if not notes_in(bars["Ins"][i]):
                bars["Ins"][i] = re.sub(r'"[^"]*"', "", bar)
            chord = re.match(r'\s*("[^"]*")', bar)
            bars["Vocal"][i] = (chord[1] if chord else "") + f"z{size}"
    if a.phrase:
        name, span = a.phrase.split(":")
        first, last = map(int, span.split("-"))
        other, other_head, theirs, _ = read(name)
        same = [[x for x in h if x[:2] in ("M:", "L:", "K:")] for h in (head, other_head)]
        if same[0] != same[1]:
            sys.exit(f"размер, шаг или тональность разные: {same}")
        for voice in bars:
            bars[voice][a.at - 1:a.at - 1 + last - first + 1] = theirs[voice][first - 1:last]
    if a.skip:
        bars = {v: b[a.skip:] for v, b in bars.items()}
        marks = {0: "% verse"} | {i - a.skip: m for i, m in marks.items() if i > a.skip}
    if a.bpm:
        head = [re.sub(r"^Q:1/4=\d+", f"Q:1/4={a.bpm}", x) for x in head]
        info["abc"] = re.sub(r"(?m)^Q:1/4=\d+", f"Q:1/4={a.bpm}", info["abc"])
        info["plan_head"] = {**info["plan_head"], "bpm": a.bpm}
    if a.skip or a.bpm:
        meter = int(re.search(r"(?m)^M:(\d+)/4", info["abc"])[1])
        info["duration"] = round(len(bars["Ins"]) * meter * 60 / info["plan_head"]["bpm"])
    if a.opening:
        first = opening(a.opening, int(re.search(r"(?m)^L:1/(\d+)", info["abc"])[1]))
        n = len(first["Ins"])
        if len(first["Vocal"]) != n:
            sys.exit(f"вступление: у голоса {len(first['Vocal'])} тактов, у инструментов {n}")
        while not any(notes_in(bars[v][0]) for v in bars):  # пустые такты в начале боя стали бы дырой после вступления
            bars = {v: b[1:] for v, b in bars.items()}
            marks = {max(0, i - 1): m for i, m in marks.items()}
        marks = {0: "% intro"} | {i + n: "% verse" if i == 0 else m for i, m in marks.items()}
        bars = {v: first[v] + bars[v] for v in bars}
        beats, tempo = int(re.search(r"(?m)^M:(\d+)/4", info["abc"])[1]), float(re.search(r"(?m)^Q:1/4=(\d+)", info["abc"])[1])
        info["duration"] = round(info["duration"] + n * beats * 60 / tempo)
        print(f"вступление {n * beats * 60 / tempo:.1f} с, трек {info['duration']} с")
    info["abc"] = write(head, bars, marks)
    info["edited_from"] = " ".join(sys.argv[1:])
    (MUSIC / f"{a.target}.json").write_text(json.dumps(info, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"{a.target}: {len(bars['Vocal'])} тактов, голос в тактах {[i + 1 for i, b in enumerate(bars['Vocal']) if notes_in(b)]}")


if __name__ == "__main__":
    main()
