#!/usr/bin/env python3
"""Музыка комнат: варианты темы местной моделью ACE Music V1 Flash (ComfyUI) по рецепту.

Запуск:
    python -X utf8 tools/sound/music_gen.py tools/sound/music/village.json --count 40 [--only cello,lute] [--first 1]
    python -X utf8 tools/sound/music_gen.py <рецепт> --notes village/cello_03 --count 8

Рецепт — JSON: name, duration (с), captions (имя → text — описание
звука по-английски, bpm, key, time — доли в такте,
lyrics — слова хора, свои; без них — инструментал), want/avoid — для music_rank.py.
Модель сначала пишет ноты (ABC) и план, потом звук. --notes — взять ноты готового варианта и сыграть их
описаниями этого рецепта: так делается отражённая версия темы (§7), мелодия остаётся той же; папка — <name>_<вариант>.
Результат — $MS_AI_ROOT/music/<name>/<описание>_<NN>.flac и рядом .json (сид, описание, ноты, темп, время).
Готовые варианты пропускаются: сид — номер варианта, повтор даёт то же самое. Модели — comfy_tools/get_music_models.py.
"""

import argparse
import json
import shutil
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import paths  # noqa: E402

sys.path.insert(0, str(paths.COMFY_TOOLS))
from gen3 import api, duration, ensure_server, queue  # noqa: E402

MUSIC = paths.AI / "music"
MODEL = "ace_music_v1_flash_int8_convrot.safetensors"


def node(cls, **inputs):
    return {"class_type": cls, "inputs": inputs}


def graph(caption, seed, seconds, prefix, plan, score=None, lyrics=""):
    """Официальная схема: ноты и план → звуковые токены → KSampler (ab3, 15 шагов) → декодер."""
    g = {"ckpt": node("CheckpointLoaderSimple", ckpt_name=MODEL)}
    abc = score or ["abc", 0]
    if not score:
        g["abc"] = node("AceMusicFlashGenerateABC", clip=["ckpt", 1], caption=caption, lyrics=lyrics, duration=seconds,
                        seed=seed, max_abc_tokens=8192, plan_mode="use supplied plan", **{"plan_mode.plan": plan})
        g["abc_text"] = node("PreviewAny", source=["abc", 0])
    g["music"] = node("TextEncodeAceMusicFlash", clip=["ckpt", 1], caption=caption, lyrics=lyrics, duration=seconds, seed=seed,
                      use_abc=False, plan_mode="use supplied plan", abc=abc, **{"plan_mode.plan": plan})
    g["latent"] = node("EmptyAceMusicFlashLatentAudio", seconds=["music", 1], batch_size=1)
    g["ks"] = node("KSampler", model=["ckpt", 0], positive=["music", 0], negative=["music", 0], latent_image=["latent", 0],
                   seed=seed, steps=15, cfg=1.0, sampler_name="ab3", scheduler="simple", denoise=1.0)
    g["audio"] = node("VAEDecodeAudio", samples=["ks", 0], vae=["ckpt", 2])
    g["save"] = node("SaveAudio", audio=["audio", 0], filename_prefix=prefix)
    return g


def make_plan(c, seconds, notes):
    """Свой план вместо сочинённого моделью: сама она меняет инструменты и ведёт музыку к вершине.
    У чужих нот темп, размер и тональность остаются их."""
    head = notes["plan_head"] if notes else {"bpm": c["bpm"], "keyscale": c["key"], "timesignature": c["time"]}
    lines = [f"bpm: {head['bpm']}", "caption: " + json.dumps(" ".join(c["text"].split()), ensure_ascii=False),
             f"duration: {seconds:g}", f"keyscale: {head['keyscale']}", f"language: {c.get('language', 'la') if c.get('lyrics') else 'zxx'}", f"timesignature: {head['timesignature']}"]
    return head, "\n".join(lines)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("recipe", type=Path)
    ap.add_argument("--count", type=int, default=8, help="сколько вариантов всего (поровну на описания)")
    ap.add_argument("--only", default="", help="описания через запятую")
    ap.add_argument("--first", type=int, default=1, help="номер первого варианта (он же сид)")
    ap.add_argument("--notes", default="", help="<тема>/<вариант>: сыграть его ноты")
    a = ap.parse_args()
    r = json.loads(a.recipe.read_text(encoding="utf-8"))
    names = [c for c in r["captions"] if not a.only or c in a.only.split(",")]
    notes = json.loads((MUSIC / f"{a.notes}.json").read_text(encoding="utf-8")) if a.notes else None
    seconds = notes["duration"] if notes else r["duration"]
    theme = r["name"] + ("_" + a.notes.split("/")[-1] if notes else "")
    out = MUSIC / theme
    out.mkdir(parents=True, exist_ok=True)
    ensure_server()
    jobs = []
    for i in range(a.count):
        cap, seed = names[i % len(names)], a.first + i // len(names)
        name = f"{cap}_{seed:02d}"
        if (out / f"{name}.json").exists():
            continue
        caption, score = r["captions"][cap]["text"], notes["abc"] if notes else None
        lyrics = r["captions"][cap].get("lyrics", "")
        head, plan = make_plan(r["captions"][cap], seconds, notes)
        info = {"seed": seed, "caption": caption, "lyrics": lyrics, "duration": seconds, "plan_head": head, "notes_from": a.notes, "abc": score}
        jobs.append((name, info, queue(graph(caption, seed, seconds, f"music/{theme}/{name}", plan, score, lyrics))))
    print(f"в очереди {len(jobs)}", flush=True)
    failed = 0
    for name, info, pid in jobs:
        while pid not in (h := api(f"/history/{pid}", timeout=60)):
            time.sleep(1)
        entry = h[pid]
        outs = entry.get("outputs", {})
        if entry["status"]["status_str"] != "success":
            failed += 1
            err = [m[1].get("exception_message", "") for m in entry["status"]["messages"] if m[0] == "execution_error"]
            print(f"{name}: ОШИБКА {err}", flush=True)
            continue
        f = outs["save"]["audio"][0]
        shutil.move(paths.COMFY / "ComfyUI/output" / f["subfolder"] / f["filename"], out / f"{name}.flac")
        info["abc"] = info["abc"] or outs["abc_text"]["text"][0]
        info["time"] = round(duration(entry), 1)
        (out / f"{name}.json").write_text(json.dumps(info, ensure_ascii=False, indent=1), encoding="utf-8")
        print(f"{name}: {info['time']} с", flush=True)
    print("ГОТОВО" if not failed else f"С ОШИБКАМИ: {failed}")
    sys.exit(bool(failed))


if __name__ == "__main__":
    main()
