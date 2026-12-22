"""Правки точек video2rig: хранение и применение. Одни и те же для редактора (server.py) и командной строки.

  cd <video2rig>; .venv/Scripts/python.exe <репозиторий>/tools/characters/video2rig/points/edits.py work/silent_smith h3_leap_c_s1 [правки.json]

Правки лежат в <проект>/points/<клип>.json (work/ — кэш, его чистят). Кадры — ролика, пиксели — одного вида:
  keys  {"mixamorig_RightFoot|v2r_side": [[кадр, x, y, до следующего], …]} — «до следующего»: line — ровно от ключа к ключу (стоящая
        стопа — два одинаковых ключа), shift — прочитанный путь, сдвинутый на поправку, free — чтение не трогать;
  swap  [{"view", "group": "legs"|"arms", "from", "to"}] — читатель перепутал левую и правую;
  off   [{"point": "метка|вид", "from", "to"}] — точке не верить, место найдёт подгонка.
Порядок: swap, keys, off. Пишет work/<клип>/reader-points.npz — его берёт reader.fit --reading.
"""
import json
import sys
from pathlib import Path

import numpy as np

FADE = 2         # кадров поправка сходит на нет за крайним ключом
FOLLOW = 15.0    # px кадра высотой 720: на столько мелкие точки кости (носок, края) идут за главной; дальше — им не верим
GROUPS = {'legs': ('leg', 'foot', 'toe', 'thigh', 'shin', 'calf', 'hoof', 'paw'), 'arms': ('shoulder', 'clavicle', 'arm', 'hand')}
# Как в скелетах пишут стороны (как в video2rig.reader.TWINS, но верна только пара, которая есть в этом скелете).
SIDES = (('Left', 'Right'), ('left', 'right'), ('.L', '.R'), ('_L', '_R'), ('.l', '.r'), ('_l', '_r'))
EMPTY = {'keys': {}, 'swap': [], 'off': []}


def path(root, clip):
    return Path(root) / 'points' / f'{clip}.json'


def load(root, clip):
    p = path(root, clip)
    e = json.loads(p.read_text(encoding='utf-8')) if p.exists() else {}
    return {k: e.get(k, type(v)()) for k, v in EMPTY.items()}


def save(root, clip, edits):
    p = path(root, clip)
    p.parent.mkdir(exist_ok=True)
    rows = ',\n'.join(f'  {json.dumps(k, ensure_ascii=False)}: {json.dumps(v)}' for k, v in sorted(edits['keys'].items()) if v)
    text = '{\n "keys": {\n' + rows + '\n },\n "swap": ' + json.dumps(edits['swap'], ensure_ascii=False) + \
           ',\n "off": ' + json.dumps(edits['off'], ensure_ascii=False) + '\n}\n'
    tmp = p.with_suffix('.tmp')
    tmp.write_text(text, encoding='utf-8')
    tmp.replace(p)


def reading(work):
    """Исходное чтение: с исправленными сторонами ног (leg_fix.py), если оно есть."""
    p = work / 'reader-legs.npz'
    return p if p.exists() else work / 'reader.npz'


def twin(label, labels):
    """(та же точка с другой стороны, 'L' или 'R' — сторона самой label), или (None, '')."""
    for a, b in SIDES:
        for x, y, side in ((a, b, 'L'), (b, a, 'R')):
            if x in label and label.replace(x, y, 1) in labels:
                return label.replace(x, y, 1), side
    return None, ''


def group(label):
    """'legs', 'arms' или '' — по имени кости."""
    name = label.lower().replace('mixamorig', '').replace('armature', '')
    return next((g for g, parts in GROUPS.items() if any(p in name for p in parts)), '')


def apply(uv, conf, labels, views, edits, scale=1.0):
    """Новые uv (T, V, K, 2) и conf (T, V, K)."""
    uv, conf = np.array(uv, float), np.array(conf, float)
    T = len(uv)
    span = lambda e: slice(max(int(e['from']), 0), min(int(e['to']), T - 1) + 1)
    for e in edits['swap']:
        v, t = views.index(e['view']), span(e)
        for i, n in enumerate(labels):
            other, side = twin(n, labels)
            if side == 'L' and group(n) == e['group']:
                j = labels.index(other)
                for a in (uv, conf):
                    a[t, v, i], a[t, v, j] = a[t, v, j].copy(), a[t, v, i].copy()
    for pid, keys in edits['keys'].items():
        label, view = pid.rsplit('|', 1)
        if label not in labels or view not in views:
            continue
        i, v = labels.index(label), views.index(view)
        keys = sorted((k for k in keys if 0 <= k[0] < T), key=lambda k: k[0])
        if not keys:
            continue
        base = uv[:, v, i].copy()
        out, sure = base.copy(), np.zeros(T, bool)
        for k in keys:
            out[k[0]], sure[k[0]] = k[1:3], True
        for a, b in zip(keys, keys[1:]):
            if a[3] == 'free':
                continue
            t = np.arange(a[0], b[0] + 1)
            u = ((t - a[0]) / max(b[0] - a[0], 1))[:, None]
            pa, pb = np.array(a[1:3], float), np.array(b[1:3], float)
            if a[3] == 'line':
                out[t] = pa + (pb - pa) * u
            else:
                out[t] = base[t] + (pa - base[a[0]]) * (1 - u) + (pb - base[b[0]]) * u
            sure[t] = True
        # За краями правки поправка тает: без ступеньки. Два края рядом — берётся ближний.
        for t in np.nonzero(~sure)[0]:
            near = min((k[0] for k in keys), key=lambda q: abs(q - t))
            if abs(near - t) <= FADE:
                out[t] = base[t] + (out[near] - base[near]) * (1 - abs(near - t) / (FADE + 1))
        uv[:, v, i] = out
        conf[sure, v, i] = 1.0
        move = out - base
        far = np.linalg.norm(move, axis=1) > FOLLOW * scale
        for k, n in enumerate(labels):
            if n.startswith(label + '.'):
                uv[:, v, k] += move
                conf[far & sure, v, k] = 0.0
    for e in edits['off']:
        label, view = e['point'].rsplit('|', 1)
        if label in labels and view in views:
            conf[span(e), views.index(view), labels.index(label)] = 0.0
    return uv, conf


def write(root, clip, edits=None):
    """Чтение с правками -> work/<клип>/reader-points.npz."""
    work = Path(root) / 'work' / clip
    r = dict(np.load(reading(work)))
    labels, views = [str(x) for x in r['labels']], [str(x) for x in r['views']]
    uv, conf = apply(r['uv'], r['conf'], labels, views, edits or load(root, clip))
    r['uv'], r['conf'] = uv.astype(np.float32), conf.astype(np.float32)
    np.savez(work / 'reader-points.npz', **r)
    return work / 'reader-points.npz'


if __name__ == '__main__':
    given = json.loads(Path(sys.argv[3]).read_text(encoding='utf-8')) if len(sys.argv) > 3 else None
    if given:
        given = {k: given.get(k, type(v)()) for k, v in EMPTY.items()}
    print('POINTS', write(sys.argv[1], sys.argv[2], given))
