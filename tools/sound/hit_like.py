#!/usr/bin/env python3
"""Удар «как вот этот», но из своих звуков: подбирает слои и их высоту, громкость и миг так, чтобы рисунок звука
(громкость каждой полосы по времени) совпал с образцом. Нужен, когда автору нравится звук, который в игру нельзя
(ролики MiniMax H3 — лицензия, docs/LICENSES.md): сам образец в удар не попадает.

Запуск (Python из ComfyUI — в нём numpy):
    <python> -I -X utf8 tools/sound/hit_like.py tools/sound/ambience/smith_slam_like.json <папка> [--first 11] [--seconds 50] [--only идея]

Рецепт: like — образец (wav от $MS_AI_ROOT/sound, удар на 0,35 с); layers — слой → takes (маски дублей «папка/маска»), tune, db, at (от и до),
highpass, lowpass, length, fade; kinds — разные ответы: имя → свои правила слоёв поверх общих, no — какие слои убрать.
Поиск: случайные сочетания, потом мелкие сдвиги лучшего. Печатает расхождение с образцом (дБ в среднем); рецепт слоёв — hits.json.
"""

import argparse
import fnmatch
import json
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import numpy as np  # noqa: E402
from hit_mix import SOUND, hit, start, write  # noqa: E402
from scene_mix import RATE, load  # noqa: E402

AT, SECONDS, STEP = 0.35, 1.1, 0.04
EDGES = np.array([22, 32, 45, 63, 90, 130, 200, 320, 500, 900, 1800, 4000, 9000])


def picture(x):
    """Полосы × куски по 40 мс от удара, дБ к самому громкому; тише −40 — всё равно."""
    n = int(STEP * RATE)
    y = x[int(AT * RATE):][:int(SECONDS * RATE)]
    y = np.pad(y, (n * 2, int(SECONDS * RATE) + n * 4 - len(y)))
    # Окно длиннее куска: низ 22 Гц иначе не разобрать.
    win = np.hanning(n * 3)
    parts = np.stack([y[i * n:i * n + n * 3] * win for i in range(int(SECONDS / STEP))])
    p = np.abs(np.fft.rfft(parts, 8192)) ** 2
    band = np.digitize(np.fft.rfftfreq(8192, 1 / RATE), EDGES)
    e = 10 * np.log10(np.stack([p[:, band == b].sum(1) for b in range(1, len(EDGES))]) + 1e-12)
    return np.maximum(e - e.max(), -40)


def away(x, goal):
    """Расхождение: громкие места образца важнее тихих."""
    return float((np.abs(picture(x) - goal) * (goal + 45)).sum() / (goal + 45).sum())


class Takes:
    def __init__(self):
        self.kept = {}

    def get(self, name, tune, high, low):
        """Дубль с высотой и срезом, от своего удара; те же настройки не считаются дважды."""
        key = (name, round(tune, 2), high, low)
        if key not in self.kept:
            if (name,) not in self.kept:
                self.kept[(name,)] = load(name + ".flac").mean(1)
            x = self.kept[(name,)]
            x = np.interp(np.arange(0, len(x) - 1, key[1]), np.arange(len(x)), x)
            f = np.fft.rfftfreq(len(x), 1 / RATE)
            gain = 1 / np.sqrt(1 + (high / np.maximum(f, 1)) ** 4) / np.sqrt(1 + (f / low) ** 4)
            x = np.fft.irfft(np.fft.rfft(x) * gain, len(x))
            self.kept[key] = x[start(x[:, None]):] / np.abs(x).max()
        return self.kept[key]


def draft(plan, takes):
    total = np.zeros(int((AT + SECONDS + 0.4) * RATE))
    for v in plan:
        x = takes.get(v["file"], v["tune"], v["highpass"], v["lowpass"])[:int(v["length"] * RATE)].copy()
        n = min(len(x), int(v["fade"] * RATE))
        x[-n:] *= np.linspace(1, 0, n) ** 2
        a = int(v["at"] * RATE)
        x = x[:len(total) - a]
        total[a:a + len(x)] += x * 10 ** (v["db"] / 20)
    return np.tanh(total * 1.3)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("recipe", type=Path)
    ap.add_argument("out")
    ap.add_argument("--first", type=int, default=1)
    ap.add_argument("--seconds", type=float, default=50, help="на весь поиск")
    ap.add_argument("--only", default="", help="одна идея: можно считать все сразу, каждую своим процессом")
    a = ap.parse_args()
    r = json.loads(a.recipe.read_text(encoding="utf-8"))
    goal, rng, takes = picture(load(r["like"]).mean(1)), np.random.default_rng(1), Takes()
    every = [f.relative_to(SOUND).as_posix()[:-5] for d in {t.split("/")[0] for v in r["layers"].values() for t in v["takes"]} for f in sorted((SOUND / d).glob("*.flac"))]
    out, hits = SOUND / a.out, {}
    out.mkdir(parents=True, exist_ok=True)
    for number, (kind, own) in enumerate(r["kinds"].items(), a.first):
        if a.only and kind != a.only:
            continue
        rules = {k: v | own.get(k, {}) for k, v in r["layers"].items() if k not in own.get("no", [])}
        pool = {k: [n for n in every if any(fnmatch.fnmatch(n, t) for t in v["takes"])] for k, v in rules.items()}

        def fresh(k):
            v = rules[k]
            return {"file": str(rng.choice(pool[k])), **{q: float(rng.uniform(*v[q])) for q in ("tune", "db", "at")},
                    "highpass": v.get("highpass", 20), "lowpass": v.get("lowpass", 18000), "length": v["length"], "fade": v["fade"]}
        until, best, plan, tried = time.time() + a.seconds / (1 if a.only else len(r["kinds"])), 1e9, None, 0
        half = time.time() + a.seconds / (1 if a.only else len(r["kinds"])) / 2
        while time.time() < until:
            if time.time() < half or plan is None:
                new = {k: fresh(k) for k in rules}
            else:
                new = {k: dict(v) for k, v in plan.items()}
                k = str(rng.choice(list(rules)))
                if rng.random() < 0.3:
                    new[k] = fresh(k)
                else:
                    for q in ("tune", "db", "at"):
                        lo, hi = rules[k][q]
                        new[k][q] = float(np.clip(new[k][q] + rng.normal(0, (hi - lo) / 8), lo, hi))
            tried += 1
            miss = away(draft(new.values(), takes), goal)
            if miss < best:
                best, plan = miss, new
        layers = [{k: round(w, 3) if isinstance(w, float) else w for k, w in v.items()} | {"soft": 3} for v in plan.values()]
        name = f"Удар_{number}_{kind}"
        hits[name] = layers
        x = hit("", layers)
        write(x, out / f"{name}.wav", "-ar", "44100", "-c:a", "pcm_s16le")
        print(f"{name}: проб {tried}, расхождение {best:.1f} дБ, готовый звук {away(x.mean(1), goal):.1f} дБ | "
              + "; ".join(f"{k} {v['file'].split('/')[-1]} ×{v['tune']:.2f} {v['db']:+.0f} дБ с {v['at'] - AT:.2f} с" for k, v in plan.items()), flush=True)
    (out / f"hits{'_' * bool(a.only)}{a.only}.json").write_text(json.dumps({"folder": "", "hits": hits}, ensure_ascii=False, indent=1), encoding="utf-8")


if __name__ == "__main__":
    main()
