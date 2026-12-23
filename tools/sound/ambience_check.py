#!/usr/bin/env python3
"""Проверка дублей фона (тон комнаты, воздух отражения) перед отправкой автору: нет ли голоса, музыки, рывков.

Запуск (Python из ComfyUI — в нём torch):
    "$MS_AI_ROOT/ComfyUI_windows_portable/python_embeded/python.exe" -I -X utf8 tools/sound/ambience_check.py
        tools/sound/ambience/room_tone.json

Дубли — $MS_AI_ROOT/sound/<name рецепта>. Сходство — «это минус просто ветер», ×100, самое большее по отрезкам в 4 с;
сравнивать дубли между собой. Ровный фон: размах мал, рывков нет. Слушает и выбирает автор.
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

PLAIN = ["Wind blows.", "Quiet ambient background noise."]
ODD = {"голос": ["A person speaks.", "A person sings.", "People talk in the distance."],
       "музыка": ["Music plays.", "A melody is played on an instrument."],
       "машины": ["An engine runs.", "Traffic passes by.", "An electric fan hums."],
       "вода": ["Water flows.", "Rain falls.", "Ocean waves crash."]}


def bands(x):
    """Доля энергии ниже 150 Гц и выше 5 кГц, %."""
    p = np.abs(np.fft.rfft(x)) ** 2
    f = np.fft.rfftfreq(len(x), 1 / RATE)
    return 100 * p[(f > 20) & (f < 150)].sum() / p.sum(), 100 * p[f > 5000].sum() / p.sum()


def whistle(x):
    """Самая сильная узкая полоса: (Гц, доля энергии, %). Много на высокой частоте — писк, на петле надоест."""
    size = 8192
    n = len(x) // size
    p = (np.abs(np.fft.rfft(x[:n * size].reshape(n, size) * np.hanning(size))) ** 2).mean(0)
    f = np.fft.rfftfreq(size, 1 / RATE)
    p[f < 200] = 0
    i = int(p.argmax())
    return f[i], 100 * p[max(0, i - 4):i + 5].sum() / p.sum()


def main():
    r = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
    files = sorted((paths.AI / "sound" / r["name"]).glob("*.flac"))
    if not files:
        sys.exit("дублей не нашлось")
    dev = "cuda" if torch.cuda.is_available() else "cpu"
    name = f"local-dir:{CLAP}"
    model, prep = open_clip.create_model_from_pretrained(name)
    model, prep, words = model.to(dev).eval(), prep(), open_clip.get_tokenizer(name)
    print("дубль | нужное | " + " | ".join(ODD) + " | размах дБ | рывков | громкость дБ | низ % | верх % | писк: Гц (доля выше 200 Гц, %)")
    with torch.inference_mode(), ThreadPoolExecutor(6) as pool:
        def text(lines):
            return model.encode_text(words(lines).to(dev), normalize=True).float().mean(0).cpu()
        plain, want, odd = text(PLAIN), text([r["want"]]), {k: text(v) for k, v in ODD.items()}
        for f, x in zip(files, pool.map(load, files)):
            e = torch.stack([model.encode_audio({k: v[None].to(dev) for k, v in
                             prep((torch.from_numpy(x[s * RATE:(s + WINDOW) * RATE]), RATE)).items()}, normalize=True)[0].float().cpu()
                             for s in range(0, len(x) // RATE - WINDOW + 1, WINDOW)])
            q = levels(x)[4:-8]
            low, high = bands(x)
            print(" | ".join([f.stem, f"{100 * (e @ want).mean():.0f}", *(f"{100 * (e @ (t - plain)).max():+.0f}" for t in odd.values()),
                              f"{np.percentile(q, 95) - np.percentile(q, 5):.1f}", f"{(np.diff(q) > 6).sum()}", f"{np.median(q):.0f}",
                              f"{low:.0f}", f"{high:.1f}", "{:.0f} ({:.0f})".format(*whistle(x))]), flush=True)


if __name__ == "__main__":
    main()
