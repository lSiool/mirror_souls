"""Путь молота по точкам чтения: где кисть и куда от неё смотрит боёк, по кадрам.

  <python ComfyUI> -I -X utf8 hammer_path.py <проект>/work/<ролик>/reader.npz <выход.npy>

Подгонка движения (fit) путает концы молота: на замахе боёк и рукоять менялись местами от кадра к кадру, и модель дёргалась (автор, 2026-12-27).
Сами точки хорошие, поэтому боёк выбирается заново: он идёт непрерывно, в двух видах на одной высоте и всегда на одном расстоянии от кисти.
Сомнительные кадры (смаз, один вид потерян) заполняются поворотом между соседними. Строка на кадр: кисть x y z, направление на боёк x y z (мир, м).
Дальше — hold_tools.py … path=<выход.npy>.
"""
import json
import pathlib
import sys

import numpy as np

PX = json.loads((pathlib.Path(sys.argv[1]).parents[2] / 'start/cameras.json').read_text())['views'][0]['ortho_width'] / 640    # метров в пикселе ролика
MID, HIGH = 366, 360                            # середина вида в точках чтения
r = np.load(sys.argv[1], allow_pickle=True)
names = [str(x) for x in r['labels']]
uv, conf = r['uv'].astype(float), r['conf']
ends = names.index('Hammer.end1'), names.index('Hammer.end2')
hand = uv[:, :, names.index('mixamorig_RightHand')]
T = len(uv)
STATES = [(a, b) for a in (0, 1) for b in (0, 1)]    # какой из концов — боёк: спереди, сбоку


def space(front, side):
    """Точка мира по двум видам."""
    return np.array([0.1674 + (front[0] - MID) * PX, -0.4311 - (side[0] - MID) * PX, 0.9869 - ((front[1] + side[1]) / 2 - HIGH) * PX])


def head(t, s):
    return uv[t, 0, ends[s[0]]], uv[t, 1, ends[s[1]]]


palm = np.array([space(*hand[t]) for t in range(T)])
length = np.median([np.linalg.norm(space(*head(t, (1, 1))) - palm[t]) for t in range(3)])
best, came = np.zeros((T, 4)), np.zeros((T, 4), int)
for t in range(T):
    for j, s in enumerate(STATES):
        f, g = head(t, s)
        own = abs(f[1] - g[1]) / 12 + abs(np.linalg.norm(space(f, g) - palm[t]) - length) / 0.055 - conf[t, 0, ends[s[0]]] - conf[t, 1, ends[s[1]]]
        if t == 0:
            best[t, j] = own + (0 if s == (1, 1) else 50)
            continue
        ways = [best[t - 1, i] + min(sum(np.linalg.norm(p - q) for p, q in zip(head(t - 1, z), (f, g))) / 40, 6) for i, z in enumerate(STATES)]
        came[t, j] = int(np.argmin(ways))
        best[t, j] = min(ways) + own
way = [int(np.argmin(best[-1]))]
for t in range(T - 1, 0, -1):
    way.append(came[t, way[-1]])
way = way[::-1]
out, sure = [], []
for t in range(T):
    f, g = head(t, STATES[way[t]])
    d = space(f, g) - palm[t]
    n = np.linalg.norm(d)
    out.append(d / n)
    sure.append(abs(f[1] - g[1]) < 16 and abs(n - length) < 0.09)
out, sure = np.array(out), np.array(sure)
good = np.flatnonzero(sure)
for t in np.flatnonzero(~sure):                 # поворот между соседними верными кадрами
    a, b = good[good < t], good[good > t]
    if not len(a) or not len(b):
        out[t] = out[a[-1]] if len(a) else out[b[0]]
        continue
    p, q, k = out[a[-1]], out[b[0]], (t - a[-1]) / (b[0] - a[-1])
    w = np.arccos(np.clip(p @ q, -1, 1))
    out[t] = p if w < 1e-3 else (np.sin((1 - k) * w) * p + np.sin(k * w) * q) / np.sin(w)
still = next((x[6:] for x in sys.argv if x.startswith('still=')), None)
if still:                                       # молот лежит неподвижно, а концы путаются: кадры и направление от кисти к бойку, снятое с ролика глазами
    span, way3 = still.split(':')
    p, q = (int(x) for x in span.split('-'))
    v = np.array([float(x) for x in way3.split(',')])
    out[p:q + 1] = v / np.linalg.norm(v)
move = next((x[5:] for x in sys.argv if x.startswith('move=')), None)
if move:                                        # на этих кадрах кисть отведена, м: тело модели толще, чем в ролике, и рукоять уходила в живот
    span, by = move.split(':')
    p, q = (int(x) for x in span.split('-'))
    w = np.clip(np.minimum((np.arange(T) - p + 8) / 8, (q + 8 - np.arange(T)) / 8), 0, 1)
    palm = palm + (w * w * (3 - 2 * w))[:, None] * np.array([float(x) for x in by.split(',')])
print(f'длина от кисти {length:.2f} м; заполнено кадров {(~sure).sum()}: {np.flatnonzero(~sure).tolist()}')
np.save(sys.argv[2], np.concatenate([palm, out], 1))
