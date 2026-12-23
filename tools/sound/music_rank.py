#!/usr/bin/env python3
"""Отбор вариантов музыки: сходство с описанием (CLAP2-M), оценка качества и простые замеры. Выбирает автор.

Запуск (Python из ComfyUI — в нём torch):
    "$MS_AI_ROOT/ComfyUI_windows_portable/python_embeded/python.exe" -I -X utf8 tools/sound/music_rank.py
        tools/sound/music/village.json [--top 8] [--per 2] [--folder папка]

Смотрит $MS_AI_ROOT/music/<name>/*.flac окнами по 20 с. Балл — сумма трёх z-оценок: want минус avoid из рецепта,
качество записи (PQ) и удовольствие (CE). Отсев: короче 90 с, провал тишины длиннее 3 с, размах громкости
больше 12 LU. Не больше --per вариантов с одним описанием. Итог — rank.json и таблица.
"""

import argparse
import json
import re
import subprocess
import sys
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
from torch import nn  # noqa: E402

RATE, WINDOW = 32000, 20


def load(path):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", str(path), "-ac", "1", "-ar", str(RATE), "-f", "f32le", "-"],
                         capture_output=True, check=True).stdout
    return torch.from_numpy(np.frombuffer(raw, dtype=np.float32).copy())


def measure(path):
    log = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", str(path), "-af",
                          "silencedetect=noise=-50dB:d=3,ebur128=framelog=quiet", "-f", "null", "-"],
                         capture_output=True, text=True, encoding="utf-8", errors="replace", check=True).stderr
    # Тишина в самом конце — просто хвост записи, петля берётся до неё.
    quiet = [float(x) for x in re.findall(r"silence_start: (-?[\d.]+)", log)]
    ends = [float(x) for x in re.findall(r"silence_end: ([\d.]+)", log)]
    return {"lufs": float(re.findall(r"I:\s+(-?[\d.]+) LUFS", log)[-1]), "lra": float(re.findall(r"LRA:\s+([\d.]+) LU", log)[-1]),
            "silence": quiet, "silence_end": ends}


def heads():
    """Оценки PQ, CE, CU, PC поверх CLAP2-M (laion/clap2m-audiobox-aesthetics-distilled, CC-BY 4.0)."""
    ck = torch.load(CLAP / "clap2m_audiobox_per_axis_4x_22k_bf16.pt", map_location="cpu", weights_only=True)
    out = {}
    for ax, state in ck["axis_states"].items():
        net = nn.Sequential(nn.LayerNorm(640), nn.Linear(640, 256), nn.GELU(), nn.Dropout(), nn.Linear(256, 64), nn.GELU(),
                            nn.Dropout(), nn.Linear(64, 1))
        net.load_state_dict({k.removeprefix("net."): v.float() for k, v in state.items()})
        out[ax] = net.eval()
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("recipe", type=Path)
    ap.add_argument("--top", type=int, default=8)
    ap.add_argument("--per", type=int, default=2)
    ap.add_argument("--folder", default="", help="папка вариантов, если не <name> (отражения: village_mirror_cello_10)")
    a = ap.parse_args()
    r = json.loads(a.recipe.read_text(encoding="utf-8"))
    folder = MUSIC / (a.folder or r["name"])
    dev = "cuda" if torch.cuda.is_available() else "cpu"
    name = f"local-dir:{CLAP}"
    model, prep = open_clip.create_model_from_pretrained(name)
    model, prep, axes = model.to(dev).eval(), prep(), heads()
    with torch.inference_mode():
        def text(lines):
            return model.encode_text(open_clip.get_tokenizer(name)(lines).to(dev), normalize=True).float().cpu()
        want, avoid = text(r["want"]), text(r["avoid"])
        rows = []
        for f in sorted(folder.glob("*.flac")):
            x, m = load(f), measure(f)
            length = len(x) / RATE
            end = next((s for s, e in zip(m["silence"], m["silence_end"] + [length] * 9) if e > length - 1), length)
            size = WINDOW * RATE
            parts = [x[i:i + size] for i in range(0, max(1, int(end * RATE) - size + 1), size)]
            raw = torch.cat([model.encode_audio({k: v[None].to(dev) for k, v in prep((p, RATE)).items()}).float().cpu()
                             for p in parts])
            e = nn.functional.normalize(raw, dim=-1)
            no = (e @ avoid.T).mean(0)
            row = {"name": f.stem, "length": round(end, 1), "lufs": m["lufs"], "lra": m["lra"],
                   "match": float((e @ want.T).mean() - no.mean()), "worst": r["avoid"][int(no.argmax())]}
            row |= {ax: float(net(raw).mean()) for ax, net in axes.items()}
            row["bad"] = [t for t, c in (("короткий", end < 90), ("размах громкости", m["lra"] > 12),
                                         ("тишина внутри", any(1 < s < end - 1 for s in m["silence"]))) if c]
            rows.append(row)
    for key in ("match", "PQ", "CE"):
        v = np.array([w[key] for w in rows])
        for w, z in zip(rows, (v - v.mean()) / (v.std() or 1)):
            w["score"] = w.get("score", 0.0) + float(z)
    rows.sort(key=lambda w: (bool(w["bad"]), -w["score"]))
    used = {}
    for w in rows:
        cap = w["name"].rsplit("_", 1)[0]
        w["pick"] = not w["bad"] and used.get(cap, 0) < a.per and sum(used.values()) < a.top
        used[cap] = used.get(cap, 0) + w["pick"]
        print(f"{'*' if w['pick'] else ' '} {w['name']:10} {w['score']:6.2f}  сходство {w['match']:.3f}  PQ {w['PQ']:.2f}  "
              f"CE {w['CE']:.2f}  {w['length']:.0f} с  {w['lufs']:.1f} LUFS  LRA {w['lra']:.1f}  {', '.join(w['bad'])}")
    (folder / "rank.json").write_text(json.dumps(rows, ensure_ascii=False, indent=1), encoding="utf-8")


if __name__ == "__main__":
    main()
