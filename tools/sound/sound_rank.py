#!/usr/bin/env python3
"""Отбор дублей звуковых слоёв: насколько слышно нужное и нет ли лишнего (птиц, голосов, музыки).

Запуск (Python из ComfyUI — в нём torch):
    "$MS_AI_ROOT/ComfyUI_windows_portable/python_embeded/python.exe" -I -X utf8 tools/sound/sound_rank.py
        tools/sound/ambience/village_layers.json [описание,описание]

Дубли — $MS_AI_ROOT/sound/<name рецепта>/<модель>_<описание>_<NN>.flac, у описания в рецепте — want.
«Нужное» и лишнее — сходство CLAP «это минус просто шум», ×100: нужное — среднее, лишнее — самое большее по отрезкам.
Для коротких звуков важны начало (с) и хвост: громкость последней половины секунды ниже пика, дБ (мало — обрезан).
Своё лишнее (у удара — дерево, барабан) — в рецепте: odd, имя → фразы. Лучшие сверху; слушает и выбирает автор.
"""

import json
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from music_check import CLAP, RATE, WINDOW, levels, load  # noqa: E402
import numpy as np  # noqa: E402
import open_clip  # noqa: E402
import paths  # noqa: E402
import torch  # noqa: E402

PLAIN = ["White noise.", "Quiet background noise."]
ODD = {"птицы": ["Birds sing.", "A bird chirps."], "сверчки": ["Crickets chirp at night."], "голос": ["A person speaks.", "A person screams."],
       "музыка": ["Music plays.", "A synthesizer plays."], "машины": ["An engine runs.", "Traffic passes by."]}


def main():
    r = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    only = sys.argv[2].split(",") if len(sys.argv) > 2 else list(r["captions"])
    dev = "cuda" if torch.cuda.is_available() else "cpu"
    name = f"local-dir:{CLAP}"
    model, prep = open_clip.create_model_from_pretrained(name)
    model, prep, words = model.to(dev).eval(), prep(), open_clip.get_tokenizer(name)
    with torch.inference_mode(), ThreadPoolExecutor(6) as pool:
        def text(lines):
            return model.encode_text(words(lines).to(dev), normalize=True).float().mean(0).cpu()

        def hear(x):
            size = min(len(x), WINDOW * RATE)
            return torch.stack([model.encode_audio({k: v[None].to(dev) for k, v in prep((torch.from_numpy(x[s:s + size]), RATE)).items()},
                                                   normalize=True)[0].float().cpu() for s in range(0, len(x) - size + 1, size)])
        plain, odd = text(PLAIN), {k: text(v) for k, v in r.get("odd", ODD).items()}
        for cap in only:
            files = sorted((paths.AI / "sound" / r["name"]).glob(f"*_{cap}_[0-9]*.flac"))
            want, rows = text([r["captions"][cap]["want"]]), []
            for f, x in zip(files, pool.map(load, files)):
                e, q = hear(x), levels(x)
                bad = {k: float(100 * (e @ (t - plain)).max()) for k, t in odd.items()}
                loud = np.flatnonzero(q > q.max() - 25)
                rows.append((float(100 * (e @ (want - plain)).mean()), f.stem, bad, np.percentile(q, 95) - np.percentile(q, 5),
                             loud[0] / 4 if len(loud) else 0, q[-2:].mean() - q.max(), q.max()))
            print(f"\n{cap}: дубль | нужное | {' | '.join(odd)} | размах дБ | начало с | хвост дБ | пик дБ")
            for s, n, bad, span, at, tail, top in sorted(rows, reverse=True):
                print(" | ".join([n, f"{s:+.0f}", *(f"{v:+.0f}" for v in bad.values()), f"{span:.0f}", f"{at:.1f}", f"{tail:.0f}", f"{top:.0f}"]))


if __name__ == "__main__":
    main()
