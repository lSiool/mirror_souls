#!/usr/bin/env python3
"""Критик ударов: как отбор музыки (music_rank.py), только кругами. Слушает дубли, оставляет лучшую четверть, из них
сводит много вариантов на основе удара, который автору нравится, и бракует те, что хуже его. Выбирает автор.

Запуск (Python из ComfyUI — в нём torch):
    <python> -I -X utf8 tools/sound/hit_critic.py tools/sound/ambience/smith_slam_critic.json <папка> [--rounds 6] [--count 60] [--need 6]

Рецепт: hits — рецепт hit_mix.py и base — имя удара-образца в нём; want и avoid — каким звук должен и не должен быть (по-английски),
rejected — папки уже отклонённых автором ударов (от $MS_AI_ROOT/sound); vary — номер слоя образца → takes (описания дублей),
tune, db, highpass — от и до; tail — за сколько секунд после пика удар стихает на 30 дБ, самое большее; kinds — разные идеи:
имя → add (номер слоя → прибавка, дБ), short (во сколько раз короче слои), vary (свои правила слоя поверх общих).
Удар проходит, если он не хуже образца: сходство с want, каждое из avoid, качество записи (PQ), один удар, хвост,
середина 200–800 Гц без перекоса («дерево») и не похож на отклонённые больше, чем образец. Неотличимый от образца — тоже
брак (разница рисунка звука меньше DIFFERENT дБ). Из каждой идеи берётся лучший. Не хватило — печатается, на чём бракует: дальше новые дубли
(sound_gen.py --first …) и ещё раз.
"""

import argparse
import json
import sys
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from hit_mix import SOUND, hit, write  # noqa: E402
from scene_mix import RATE as MIX_RATE, load as load_mix  # noqa: E402
from music_rank import CLAP, RATE, heads  # noqa: E402
import numpy as np  # noqa: E402
import open_clip  # noqa: E402
import torch  # noqa: E402

PLAIN = ["White noise.", "Quiet background noise."]
STEP = 0.01
# На сколько дБ в среднем вариант должен отличаться от образца, чтобы это было слышно.
DIFFERENT = 3.0


def shape(x):
    """Хвост (с после пика до −30 дБ), второй удар (дБ к пику позже 0,15 с) и доли полос: 0–80, 80–200, 200–800, 800–2000, выше."""
    n = int(STEP * MIX_RATE)
    e = 20 * np.log10(np.sqrt((x[:len(x) // n * n].reshape(-1, n) ** 2).mean(1)) + 1e-6)
    top = int(e.argmax())
    rise = [e[i] for i in range(top + 15, len(e)) if e[i] > e[max(0, i - 6):i].min() + 9]
    p = np.abs(np.fft.rfft(x[:, 0])) ** 2
    f = np.fft.rfftfreq(len(x), 1 / MIX_RATE)
    bands = np.histogram(f, [0, 80, 200, 800, 2000, 20000], weights=p)[0]
    loud = np.flatnonzero(e > e[top] - 30)
    return (loud[-1] - top) * STEP, max(rise, default=-99) - e[top], bands / bands.sum()


def picture(x):
    """Рисунок звука: 16 полос по 20 мс за первые 0,6 с после начала, дБ к самому громкому."""
    n = int(0.02 * MIX_RATE)
    y = x[int(np.argmax(np.abs(x[:, 0]) > 0.05)):, 0][:n * 30]
    y = np.pad(y, (0, n * 30 - len(y))).reshape(30, n) * np.hanning(n)
    p = np.abs(np.fft.rfft(y, 4 * n)) ** 2
    band = np.digitize(np.fft.rfftfreq(4 * n, 1 / MIX_RATE), np.geomspace(40, 10000, 17))
    e = 10 * np.log10(np.stack([p[:, band == b].sum(1) for b in range(1, 17)]) + 1e-9)
    return np.maximum(e - e.max(), -45)


class Critic:
    def __init__(self, r):
        name = f"local-dir:{CLAP}"
        self.dev = "cuda" if torch.cuda.is_available() else "cpu"
        model, prep = open_clip.create_model_from_pretrained(name)
        self.model, self.prep, self.pq, words = model.to(self.dev).eval(), prep(), heads()["PQ"], open_clip.get_tokenizer(name)

        def text(lines):
            return model.encode_text(words(lines).to(self.dev), normalize=True).float().mean(0).cpu()
        plain = text(PLAIN)
        self.want, self.avoid = text(r["want"]) - plain, {k: text(v) - plain for k, v in r["avoid"].items()}

    def hear(self, x):
        import torchaudio.functional as F
        y = F.resample(torch.from_numpy(x[:, 0].astype(np.float32)), MIX_RATE, RATE)
        raw = self.model.encode_audio({k: v[None].to(self.dev) for k, v in self.prep((y, RATE)).items()}).float().cpu()
        e = torch.nn.functional.normalize(raw, dim=-1)[0]
        tail, second, bands = shape(x)
        return {"e": e, "want": 100 * float(e @ self.want), "avoid": {k: 100 * float(e @ v) for k, v in self.avoid.items()},
                "pq": float(self.pq(raw)), "tail": tail, "second": second, "bands": bands}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("recipe", type=Path)
    ap.add_argument("out")
    ap.add_argument("--rounds", type=int, default=6)
    ap.add_argument("--count", type=int, default=60)
    ap.add_argument("--need", type=int, default=6, help="сколько прошедших нужно у каждой идеи")
    ap.add_argument("--first", type=int, default=1, help="номер первого варианта")
    a = ap.parse_args()
    r = json.loads(a.recipe.read_text(encoding="utf-8"))
    mix = json.loads((a.recipe.parent / r["hits"]).read_text(encoding="utf-8"))
    base, rng = mix["hits"][r["base"]], np.random.default_rng(1)
    with torch.inference_mode(), ThreadPoolExecutor(6) as pool:
        critic = Critic(r)
        sample = hit(mix["folder"], base)
        ref, look = critic.hear(sample), picture(sample)
        bad = [critic.hear(load_mix(str(f.relative_to(SOUND)).replace("\\", "/")).mean(1, keepdims=True))["e"]
               for d in r["rejected"] for f in sorted((SOUND / d).glob("Удар*.wav"))]
        near = float(torch.stack([ref["e"] @ b for b in bad]).max())
        print(f"образец {r['base']}: нужное {ref['want']:+.1f}, PQ {ref['pq']:.2f}, хвост {ref['tail']:.2f} с, на отклонённые {near:.2f}, "
              + ", ".join(f"{k} {v:+.1f}" for k, v in ref["avoid"].items()), flush=True)

        # Круг дублей: каждый сырой дубль — сам по себе, дальше идёт лучшая четверть.
        good = {}
        for slot, v in r["vary"].items():
            names = [f"{mix['folder']}/{f.stem}" for c in v["takes"] for f in sorted((SOUND / mix["folder"]).glob(f"*_{c}_[0-9]*.flac"))]
            heard = [critic.hear(x) for x in pool.map(lambda n: load_mix(n + ".flac").mean(1, keepdims=True), names)]
            marks = [h["want"] - max(h["avoid"].values()) + 2 * h["pq"] - (100 if h["second"] > -10 else 0) for h in heard]
            keep = [names[i] for i in np.argsort(marks)[::-1][:max(8, len(names) // 4)]]
            good[slot] = keep
            print(f"слой {slot} ({', '.join(v['takes'])}): дублей {len(names)}, прошло {len(keep)}", flush=True)

        take = []
        for kind, idea in r["kinds"].items():
            vary = {slot: v | idea.get("vary", {}).get(slot, {}) for slot, v in r["vary"].items()}
            passed, why, total = [], Counter(), 0
            for _ in range(a.rounds):
                plans = []
                for _ in range(a.count):
                    layers = [dict(v) for v in base]
                    for slot, v in vary.items():
                        layers[int(slot)]["file"] = str(rng.choice(good[slot]))
                        layers[int(slot)] |= {k: round(float(rng.uniform(*v[k])), 2) for k in ("tune", "db", "highpass") if k in v}
                    for slot, db in idea.get("add", {}).items():
                        layers[int(slot)]["db"] = round(layers[int(slot)]["db"] + db, 2)
                    for one in layers:
                        one["length"] = round(one["length"] * idea.get("short", 1), 2)
                    plans.append(layers)
                total += len(plans)
                for layers, x in zip(plans, pool.map(lambda p: hit(mix["folder"], p), plans)):
                    h = critic.hear(x)
                    h["new"] = float(np.abs(picture(x) - look).mean())
                    fault = [t for t, c in (
                        ("меньше похож на нужное", h["want"] < ref["want"] - 0.2),
                        *((k, h["avoid"][k] > max(ref["avoid"][k] + 0.5, r.get("quiet", -4))) for k in ref["avoid"]),
                        ("запись хуже", h["pq"] < ref["pq"] - 0.1), ("хвост", h["tail"] > r["tail"]), ("второй удар", h["second"] > -10),
                        ("гулкая середина", h["bands"][2] > 0.3 or h["bands"][2] > 4 * (h["bands"][3] + h["bands"][4])),
                        ("нет низа", h["bands"][:2].sum() < 0.5), ("неотличим от образца", h["new"] < DIFFERENT),
                        ("как отклонённые", max(float(h["e"] @ b) for b in bad) > near + 0.005)) if c]
                    why.update(fault)
                    if not fault:
                        passed.append((h["want"] - max(h["avoid"].values()) + 2 * h["pq"], layers, x, h))
                if len(passed) >= a.need:
                    break
            print(f"{kind}: сведено {total}, прошло {len(passed)}; брак: " + ", ".join(f"{k} {n}" for k, n in why.most_common(5)), flush=True)
            if passed:
                take.append((kind, *max(passed, key=lambda w: w[0])))
    out = SOUND / a.out
    out.mkdir(parents=True, exist_ok=True)
    write(sample, out / f"{r['base']}.wav", "-ar", "44100", "-c:a", "pcm_s16le")
    chosen = {f"Удар_{a.first + i}_{kind}": layers for i, (kind, _, layers, _, _) in enumerate(take)}
    for (name, layers), (_, score, _, x, h) in zip(chosen.items(), take):
        write(x, out / f"{name}.wav", "-ar", "44100", "-c:a", "pcm_s16le")
        new = [f"{layers[int(s)]['file'].split('/')[-1]} ×{layers[int(s)].get('tune', 1)} {layers[int(s)]['db']:+.0f} дБ" for s in r["vary"]]
        print(f"{name}: балл {score:.1f}, нужное {h['want']:+.1f}, PQ {h['pq']:.2f}, хвост {h['tail']:.2f} с, разница с образцом {h['new']:.1f} дБ, "
              f"полосы {'/'.join(f'{100 * b:.0f}' for b in h['bands'])} | {'; '.join(new)}")
    (out / "hits.json").write_text(json.dumps({"folder": mix["folder"], "hits": chosen}, ensure_ascii=False, indent=1), encoding="utf-8")


if __name__ == "__main__":
    main()
