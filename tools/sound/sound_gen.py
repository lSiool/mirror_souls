#!/usr/bin/env python3
"""Фоны и звуки по описанию: дубли местной моделью Stable Audio 3 (ComfyUI) по рецепту.

Запуск:
    python -X utf8 tools/sound/sound_gen.py tools/sound/ambience/room_tone.json [--seeds 3] [--first 1]
        [--only wind,hut] [--models medium,sfx]

Рецепт — JSON: name, duration (с), captions (имя → описание по-английски или
{text, duration, want}), want — что должно быть слышно, для ambience_check.py и sound_rank.py.
Модели: medium — большая, до 380 с; sfx — маленькая, только звуковые эффекты, до 120 с. Отрицаний («без музыки»)
в описании не писать: модель работает без отрицательной подсказки и слышит само слово.
Результат — $MS_AI_ROOT/sound/<name>/<модель>_<описание>_<NN>.flac и рядом .json. Готовые дубли пропускаются.
Модели — comfy_tools/get_ambience_models.py, лицензия — docs/LICENSES.md.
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

SOUND = paths.AI / "sound"
MODELS = {"medium": "stable_audio_3_medium.safetensors", "sfx": "stable_audio_3_small_sfx.safetensors"}


def node(cls, **inputs):
    return {"class_type": cls, "inputs": inputs}


def graph(model, caption, seed, seconds, prefix):
    """Официальная схема: 8 шагов lcm, cfg 1."""
    return {
        "ckpt": node("CheckpointLoaderSimple", ckpt_name=MODELS[model]),
        "clip": node("CLIPLoader", clip_name="t5gemma_b_b_ul2.safetensors", type="stable_audio", device="default"),
        "pos": node("CLIPTextEncode", clip=["clip", 0], text=caption),
        "neg": node("CLIPTextEncode", clip=["clip", 0], text=""),
        "latent": node("EmptyLatentAudio", seconds=seconds, batch_size=1),
        "ks": node("KSampler", model=["ckpt", 0], positive=["pos", 0], negative=["neg", 0], latent_image=["latent", 0],
                   seed=seed, steps=8, cfg=1.0, sampler_name="lcm", scheduler="simple", denoise=1.0),
        "audio": node("VAEDecodeAudio", samples=["ks", 0], vae=["ckpt", 2]),
        "save": node("SaveAudio", audio=["audio", 0], filename_prefix=prefix),
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("recipe", type=Path)
    ap.add_argument("--seeds", type=int, default=3, help="дублей на каждое описание и модель")
    ap.add_argument("--first", type=int, default=1, help="номер первого дубля (он же сид)")
    ap.add_argument("--only", default="", help="описания через запятую")
    ap.add_argument("--models", default="medium,sfx")
    a = ap.parse_args()
    r = json.loads(a.recipe.read_text(encoding="utf-8"))
    out = SOUND / r["name"]
    out.mkdir(parents=True, exist_ok=True)
    ensure_server()
    jobs = []
    for model in a.models.split(","):
        for cap, c in r["captions"].items():
            if a.only and cap not in a.only.split(","):
                continue
            text, seconds = (c["text"], c.get("duration", r["duration"])) if isinstance(c, dict) else (c, r["duration"])
            for seed in range(a.first, a.first + a.seeds):
                name = f"{model}_{cap}_{seed:02d}"
                if (out / f"{name}.json").exists():
                    continue
                info = {"model": MODELS[model], "seed": seed, "caption": text, "duration": seconds}
                jobs.append((name, info, queue(graph(model, text, seed, seconds, f"sound/{r['name']}/{name}"))))
    print(f"в очереди {len(jobs)}", flush=True)
    failed = 0
    for name, info, pid in jobs:
        while pid not in (h := api(f"/history/{pid}", timeout=60)):
            time.sleep(0.5)
        entry = h[pid]
        if entry["status"]["status_str"] != "success":
            failed += 1
            print(f"{name}: ОШИБКА {[m[1].get('exception_message', '') for m in entry['status']['messages'] if m[0] == 'execution_error']}", flush=True)
            continue
        f = entry["outputs"]["save"]["audio"][0]
        shutil.move(paths.COMFY / "ComfyUI/output" / f["subfolder"] / f["filename"], out / f"{name}.flac")
        info["time"] = round(duration(entry), 1)
        (out / f"{name}.json").write_text(json.dumps(info, ensure_ascii=False, indent=1), encoding="utf-8")
        print(f"{name}: {info['time']} с", flush=True)
    print("ГОТОВО" if not failed else f"С ОШИБКАМИ: {failed}")
    sys.exit(bool(failed))


if __name__ == "__main__":
    main()
