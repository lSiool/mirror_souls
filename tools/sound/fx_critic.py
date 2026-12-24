#!/usr/bin/env python3
"""Критик звуков без образца: слушает дубли, сводит много вариантов по описанию и бракует не подошедшие с причиной.
Есть удар, который автору уже нравится, — hit_critic.py. Выбирает автор.

Запуск (Python из ComfyUI — в нём torch):
    <python> -I -X utf8 tools/sound/fx_critic.py tools/sound/ambience/smith_moves_mix.json <звук> <папка> [--count 120] [--first 1]

Рецепт: folder — папка дублей; sounds — звук → want и avoid (по-английски), length — длина с, peak — [от, до], когда должно быть громче
всего, с; rise — самое меньшее нарастание до пика, с (взмах, а не щелчок); high — самая большая доля выше 2 кГц (свист); layers — слой → takes (описания дублей;
с папкой — готовые файлы от $MS_AI_ROOT/sound), want — своё для отбора дублей, tune, db, at — от и до, остальное — как в hit_mix.py; kinds — идеи: имя → свои
правила слоёв (only — только эти описания), no — без каких слоёв.
Проходит вариант, который внутри своей идеи не хуже половины по want, качеству записи и каждому из avoid и держит измеримые правила.
Из каждой идеи берётся лучший, но не ближе DIFFERENT дБ к уже взятым.
"""

import argparse
import json
import sys
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from hit_critic import DIFFERENT, Critic, open_clip, picture, torch  # noqa: E402
from hit_mix import SOUND, hit, loudest, write  # noqa: E402
from music_rank import CLAP  # noqa: E402
from scene_mix import RATE, load  # noqa: E402
import numpy as np  # noqa: E402

DSP = ("highpass", "lowpass", "length", "fade", "soft", "peak", "from")


def rise(x):
    """За сколько секунд звук вырастает от −20 дБ до самого громкого места."""
    n = int(0.01 * RATE)
    e = 20 * np.log10(np.sqrt((x[:len(x) // n * n, 0].reshape(-1, n) ** 2).mean(1)) + 1e-6)
    top = int(e.argmax())
    quiet = np.flatnonzero(e[:top + 1] < e[top] - 20)
    return (top - (quiet[-1] if len(quiet) else 0)) * 0.01


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("recipe", type=Path)
    ap.add_argument("sound")
    ap.add_argument("out")
    ap.add_argument("--count", type=int, default=120, help="вариантов на идею")
    ap.add_argument("--first", type=int, default=1)
    a = ap.parse_args()
    r = json.loads(a.recipe.read_text(encoding="utf-8"))
    s, folder, rng = r["sounds"][a.sound], r["folder"], np.random.default_rng(1)
    out = SOUND / a.out
    out.mkdir(parents=True, exist_ok=True)
    hits, taken = {}, []
    with torch.inference_mode(), ThreadPoolExecutor(4) as pool:
        critic, words = Critic(s), open_clip.get_tokenizer(f"local-dir:{CLAP}")
        good = {}
        for slot, v in s["layers"].items():
            if "/" in v["takes"][0]:
                good[slot] = [t for t in v["takes"]]
                continue
            groups = [[f"{folder}/{f.stem}" for f in sorted((SOUND / folder).glob(f"*_{c}_[0-9]*.flac"))] for c in v["takes"]]
            names = sum(groups, [])
            own = critic.model.encode_text(words([v["want"]]).to(critic.dev), normalize=True).float()[0].cpu()
            heard = [critic.hear(x) for x in pool.map(lambda n: load(n + ".flac").mean(1, keepdims=True), names)]
            marks = [100 * float(h["e"] @ own) + 2 * h["pq"] - max(h["avoid"].values()) / 2 for h in heard]
            # Лучшая треть — у каждого описания своя: иначе одно вытеснит другое.
            mark = dict(zip(names, marks))
            good[slot] = sum((sorted(g, key=lambda n: -mark[n])[:max(5, len(g) // 3)] for g in groups), [])
            print(f"слой {slot}: дублей {len(names)}, дальше {len(good[slot])}", flush=True)
        for number, (kind, idea) in enumerate(s["kinds"].items(), a.first):
            rules = {k: v | idea.get(k, {}) for k, v in s["layers"].items() if k not in idea.get("no", [])}
            plans = []
            for _ in range(a.count):
                plans.append([{"file": str(rng.choice([n for n in good[k] if not v.get("only") or any(o in n for o in v["only"])])),
                               **{q: round(float(rng.uniform(*v[q])), 3) for q in ("tune", "db", "at")}, **{q: v[q] for q in DSP if q in v}}
                              for k, v in rules.items()])
            sounds = list(pool.map(lambda p: hit(folder, p)[:int(s["length"] * RATE)], plans))
            heard = [critic.hear(x) for x in sounds]
            half = {k: np.median([h["avoid"][k] for h in heard]) for k in s["avoid"]}
            want, pq = np.median([h["want"] for h in heard]), np.median([h["pq"] for h in heard])
            why, passed = Counter(), []
            for p, x, h in zip(plans, sounds, heard):
                at = loudest(x) / RATE
                fault = [t for t, c in (("не похож на описание", h["want"] < want), ("запись хуже", h["pq"] < pq - 0.05),
                                        *((k, h["avoid"][k] > max(half[k], -4) + 0.5) for k in half),
                                        ("громче всего не там", not s["peak"][0] <= at <= s["peak"][1]), ("щелчок", rise(x) < s.get("rise", 0)),
                                        ("свист", h["bands"][4] > s.get("high", 1)),
                                        ("как уже взятый", any(np.abs(picture(x[int(max(0, s['peak'][0] - 0.05) * RATE):]) - t).mean() < DIFFERENT for t in taken))) if c]
                why.update(fault)
                if not fault:
                    passed.append((h["want"] - max(h["avoid"].values()) + 2 * h["pq"], p, x, h, at))
            print(f"{kind}: сведено {len(plans)}, прошло {len(passed)}; брак: " + ", ".join(f"{k} {n}" for k, n in why.most_common(5)), flush=True)
            if not passed:
                continue
            _, p, x, h, at = max(passed, key=lambda w: w[0])
            taken.append(picture(x[int(max(0, s['peak'][0] - 0.05) * RATE):]))
            name = f"{a.sound}_{number}_{kind}"
            hits[name] = p
            write(x, out / f"{name}.wav", "-ar", "44100", "-c:a", "pcm_s16le")
            print(f"   {name}: нужное {h['want']:+.1f}, PQ {h['pq']:.2f}, громче всего на {at:.2f} с, нарастает {rise(x):.2f} с, полосы "
                  + "/".join(f"{100 * b:.0f}" for b in h["bands"]) + " | " + "; ".join(f"{v['file'].split('/')[-1]} {v['db']:+.0f}" for v in p), flush=True)
    (out / f"{a.sound}.json").write_text(json.dumps({"folder": folder, "hits": hits}, ensure_ascii=False, indent=1), encoding="utf-8")


if __name__ == "__main__":
    main()
