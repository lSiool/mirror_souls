#!/usr/bin/env python3
"""Звуковая сцена целиком — автору на прослушивание: основа, редкие звуки и музыка с громкостью, как в игре.

Запуск:
    <python из ComfyUI: в нём numpy> -I -X utf8 tools/sound/scene_mix.py _сцены_1 [сцена,сцена]

Сцены — tools/sound/ambience/scenes.json. У сцены: title, seconds, music (дорожка audio/music, громкость RoomMusic.VOLUME_DB),
base — петли (file, lufs; highpass/lowpass — Гц), rare — редкие звуки (files по кругу, at — секунды, db — самое громкое
место, дБ; pan −1…1; far — издалека: глухо и с эхом;
soft — вступает и уходит за 0,6 с, если в записи есть свой шум). loop — запись уже замкнута в петлю; filter — ещё фильтры ffmpeg (areverse — задом наперёд),
music_filter — то же для музыки. Файл — из audio/ проекта или из $MS_AI_ROOT/sound.
Результат — $MS_AI_ROOT/sound/<папка>/<title>.mp3 и «…_без-музыки.mp3»; обе громче игры на одно и то же число дБ.
Нужны numpy и ffmpeg.
"""

import json
import re
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import paths  # noqa: E402

SOUND = paths.AI / "sound"
RATE = 48000
# Насколько прослушивание громче игры: в игре музыка около −31 LUFS.
LOUDER = 14.0
SEAM = 3.0
# Насколько пики громче самого слоя (дБ): выше — прижаты.
BASE_PEAK, RARE_PEAK = 20.0, 15.0


def find(name):
    for f in (ROOT / "audio" / name, SOUND / name):
        if f.exists():
            return f
    sys.exit(f"нет файла {name}")


def load(name, filters=""):
    cmd = ["ffmpeg", "-loglevel", "error", "-i", str(find(name)), *(["-af", filters] if filters else []),
           "-ac", "2", "-ar", str(RATE), "-f", "f32le", "-"]
    return np.frombuffer(subprocess.run(cmd, capture_output=True, check=True).stdout, dtype=np.float32).reshape(-1, 2).astype(np.float64)


def lufs(x):
    log = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-f", "f32le", "-ar", str(RATE), "-ac", "2", "-i", "-", "-af",
                          "ebur128=framelog=quiet", "-f", "null", "-"], input=x.astype(np.float32).tobytes(), capture_output=True, check=True)
    return float(re.findall(r"I:\s+(-?[\d.]+) LUFS", log.stderr.decode("utf-8", "replace"))[-1])


def soften(x, top_db):
    """Щелчки огня и дерева на десятки дБ громче самого фона: мягко прижимает всё, что выше top_db."""
    top = 10 ** (top_db / 20)
    return top * np.tanh(x / top)


def loop(x, n):
    """Повторяет запись до n отсчётов, стык сведён с равной мощностью."""
    c = min(int(SEAM * RATE), len(x) // 4)
    t = np.linspace(0, np.pi / 2, c)[:, None]
    out = x
    while len(out) < n:
        out = np.concatenate([out[:-c], out[-c:] * np.cos(t) + x[:c] * np.sin(t), x[c:]])
    return out[:n]


def seamless(x):
    """Кусок для петли в игре: хвост сведён в начало."""
    c = int(SEAM * RATE)
    t = np.linspace(0, np.pi / 2, c)[:, None]
    out = x[:-c].copy()
    out[:c] = out[:c] * np.sin(t) + x[-c:] * np.cos(t)
    return out


def layer(b):
    f = [f"highpass=f={b['highpass']}:p=2"] if "highpass" in b else []
    f += [f"lowpass=f={b['lowpass']}:p=2"] if "lowpass" in b else []
    x = load(b["file"], ",".join(f + ([b["filter"]] if "filter" in b else [])))
    if b.get("far"):
        x = echo(x, np.random.default_rng(1))[:len(x)]
    # У маленькой модели края дубля затихают.
    x = x[int(1.5 * RATE):-int(1.5 * RATE)] if len(x) > 20 * RATE and not b.get("loop") else x
    for _ in range(2):
        x = soften(x * 10 ** ((b["lufs"] - lufs(x)) / 20), b["lufs"] + BASE_PEAK)
    return x


def echo(x, rng):
    """Издалека: эхо открытого места, 2 с."""
    n = 2 * RATE
    tail = rng.standard_normal((n, 2)) * np.exp(-np.arange(n) / (0.45 * RATE))[:, None]
    tail /= np.sqrt((tail ** 2).sum(0))
    size = len(x) + n
    wet = np.fft.irfft(np.fft.rfft(x, size, axis=0) * np.fft.rfft(tail, size, axis=0), size, axis=0)
    wet[:len(x)] += x
    return wet


def one(r, i, rng):
    """Редкий звук номер i: обработан, громкость самого громкого места — r["db"]."""
    name = r["files"][i % len(r["files"])]
    x = load(name, f"highpass=f={r.get('highpass', 90)}:p=2" + (",lowpass=f=2600:p=2" if r.get("far") else "")
             + (f",{r['filter']}" if "filter" in r else ""))
    # У дальних записей свой тихий шум: без вступления слышно, как он включился.
    a = int((0.6 if r.get("soft") else 0.01) * RATE)
    x[:a] *= np.linspace(0, 1, a)[:, None]
    if r.get("soft"):
        end = int(np.flatnonzero(np.abs(x).max(1) > np.abs(x).max() * 0.003)[-1])
        x = x[:end]
        x[-a:] *= np.linspace(1, 0, a)[:, None]
    x = echo(x, rng) if r.get("far") else x
    x[-int(0.3 * RATE):] *= np.linspace(1, 0, int(0.3 * RATE))[:, None]
    q = int(0.4 * RATE)
    top = max(np.sqrt((x[s:s + q] ** 2).mean()) for s in range(0, len(x), q // 2))
    x = soften(x * 10 ** (r["db"] / 20) / top, r["db"] + RARE_PEAK)
    pan = (r.get("pan", 0) if i % 2 == 0 else -r.get("pan", 0)) * np.pi / 4
    return x * np.array([np.cos(np.pi / 4 + pan), np.sin(np.pi / 4 + pan)]) * np.sqrt(2)


def rare(r, n, rng):
    out = np.zeros((n, 2))
    for i, at in enumerate(r["at"]):
        x = one(r, i, rng)
        first = int(at * RATE)
        part = x[:max(0, n - first)]
        out[first:first + len(part)] += part
    return out


def save(x, out):
    n = len(x)
    fade = np.minimum(1, np.minimum(np.arange(n), np.arange(n)[::-1]) / RATE)[:, None]
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "2", "-i", "-", "-af",
                    f"volume={LOUDER}dB,alimiter=limit=0.9:level=false", "-b:a", "192k", str(out)],
                   input=(x * fade).astype(np.float32).tobytes(), check=True)


def heard(r, x, rest):
    """Насколько редкий звук громче всего остального в своей самой заметной полосе (треть октавы), дБ, по разам."""
    out = []
    for at in r["at"]:
        a = int(at * RATE)
        size = min(4 * RATE, len(x) - a)
        p, q = ((np.abs(np.fft.rfft(y[a:a + size].mean(1))) ** 2) for y in (x, rest))
        f = np.geomspace(150, 9000, 19) * size / RATE
        out.append(max(10 * np.log10(p[int(l):int(h)].sum() / q[int(l):int(h)].sum()) for l, h in zip(f, f[1:])))
    return "/".join(f"{v:+.0f}" for v in out)


def mix(scene, out):
    n = int(scene["seconds"] * RATE)
    rng = np.random.default_rng(1)
    layers = [(b["file"], loop(layer(b), n)) for b in scene["base"]] + [(r["files"][0], rare(r, n, rng)) for r in scene["rare"]]
    game = float(re.search(r"const VOLUME_DB := (-?[\d.]+)", (ROOT / "systems/music/room_music.gd").read_text(encoding="utf-8"))[1])
    music = load(f"music/{scene['music']}.ogg", scene.get("music_filter", ""))[int(scene.get("music_from", 0) * RATE):][:n] * 10 ** (game / 20)
    music = np.pad(music, ((n - len(music), 0), (0, 0)))
    total = sum(x for _, x in layers)
    save(total + music, out / f"{scene['title']}.mp3")
    save(total, out / f"{scene['title']}_без-музыки.mp3")
    return [f"{scene['title']}: фон {lufs(total):.1f}, музыка {lufs(music):.1f} LUFS"] + [
        f"   {name}: громче всего {20 * np.log10(np.abs(x).max() + 1e-9):.0f} дБ" for name, x in layers] + [
        f"   {r['files'][0]}: над остальным {heard(r, x, total + music - x)} дБ" for r, (_, x) in zip(scene["rare"], layers[len(scene["base"]):])]


def main():
    out = SOUND / sys.argv[1]
    out.mkdir(parents=True, exist_ok=True)
    scenes = json.loads((ROOT / "tools/sound/ambience/scenes.json").read_text(encoding="utf-8"))
    names = sys.argv[2].split(",") if len(sys.argv) > 2 else list(scenes)
    with ThreadPoolExecutor(4) as pool:
        for lines in pool.map(lambda k: mix(scenes[k], out), names):
            print("\n".join(lines), flush=True)


if __name__ == "__main__":
    main()
