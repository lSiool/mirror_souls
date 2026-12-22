"""Редактор точек video2rig: посмотреть, что программа прочитала в ролике, сдвинуть точки и сразу увидеть модель.

  points\\start.bat        — открыть в браузере (или: <video2rig>/.venv/Scripts/python.exe points/server.py [--port 8765] [--no-open])

Только этот компьютер (127.0.0.1), интернет не нужен. Проекты — папки <video2rig>/work/* с creature.json и ригом. Правки —
<проект>/points/<клип>.json (edits.py), пересчёт — подгонка с меткой -points: принятые подгонки не трогает.
«Сохранить анимацию» кладёт показанное движение на модель: <проект>/ready/<клип>.glb (export_clip.py).
<проект>/editor.json (необязателен): {"fit": ["feet_share=0.08", …], "prop": ["Hammer", "x,y,z", "dx,dy,dz"], "hands": ["Right"],
"clips": {"<клип>": {"prop_args": ["end:68,71,97,104:0.12,-0.07,0.05"], "ground": "49,67"}}} — настройки reader.fit, prop_fix.py,
hand_fix.py и export_clip.py (hands — кисти доводятся до хвата, как в исходном .blend; ground — кадры прыжка, высота которого вычитается). Новому персонажу хватает папки проекта.
"""
import argparse
import json
import os
import re
import subprocess
import sys
import threading
import time
import traceback
import urllib.request
import webbrowser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlparse

import cv2
import numpy as np

HERE = Path(__file__).resolve().parent
TOOLS = HERE.parent
sys.path.insert(0, str(HERE))
sys.path.insert(0, str(HERE.parents[2]))
import edits as E  # noqa: E402
import paths  # noqa: E402

V2R = Path(os.environ.get('MS_VIDEO2RIG') or paths.AI / 'video2rig')
sys.path.insert(0, str(V2R))
from video2rig import clip as clipmod  # noqa: E402
from video2rig.common import Project  # noqa: E402
from video2rig.reader import KeypointRig  # noqa: E402
from video2rig.reader.fit import creature_for  # noqa: E402
from video2rig.reader.read import panels  # noqa: E402

TAG = '-points'
COMFY = 'http://127.0.0.1:8188'
NAMES = [('toe', 'носок'), ('upleg', 'бедро'), ('thigh', 'бедро'), ('forearm', 'локоть'), ('lowerarm', 'локоть'), ('shoulder', 'ключица'),
         ('clavicle', 'ключица'), ('shin', 'колено'), ('calf', 'колено'), ('leg', 'колено'), ('foot', 'щиколотка'), ('hand', 'кисть'),
         ('arm', 'плечо'), ('hips', 'таз'), ('pelvis', 'таз'), ('spine2', 'грудь'), ('chest', 'грудь'), ('spine1', 'спина'),
         ('spine', 'поясница'), ('neck', 'шея'), ('head', 'голова'), ('jaw', 'челюсть'), ('tail', 'хвост')]
FEMALE = ('ключица', 'щиколотка', 'кисть')
NEUTER = ('бедро', 'колено', 'плечо')


def title(label, labels):
    """Имя точки по-русски; незнакомая кость — своим именем."""
    if '.end' in label or label.endswith('.mid'):
        what, part = label.rsplit('.', 1)
        what = {'Hammer': 'молот'}.get(what, what)
        return f'{what}: ' + {'end1': 'один конец', 'end2': 'другой конец', 'mid': 'середина'}.get(part, part)
    name = label.split(':')[-1].replace('mixamorig_', '')
    ru = next((r for n, r in NAMES if n in name.lower()), None)
    if ru is None:
        return name
    side = E.twin(label, labels)[1]
    if side:
        end = 'ая' if ru in FEMALE else 'ое' if ru in NEUTER else 'ый'
        ru = {'L': 'лев', 'R': 'прав'}[side] + end + ' ' + ru
    return ru + (' (край)' if re.search(r'\.(tip|side)', name) else '')


class Clip:
    """Один ролик: кадры видов, чтение, существо, подгонки."""

    def __init__(self, project, clip):
        self.pr, self.name = project, clip
        self.work = project.root / 'work' / clip
        self.r = dict(np.load(E.reading(self.work)))
        self.labels = [str(x) for x in self.r['labels']]
        self.views = [str(x) for x in self.r['views']]
        self.kps = [tuple(k) for k in json.loads(str(self.r['keypoints']))]
        self.cr, _ = creature_for(project, project.clip_cfg(clip), self.kps)
        self.kr = KeypointRig(self.cr, self.kps)
        by_name = {v['name']: v['cam'] for v in self.cr.views(clip)}
        self.cams = [by_name[n] for n in self.views]
        self.scale = self.cams[0].h / 720.0
        self.T = len(self.r['uv'])
        # Главные точки — суставы; остальные (кончики, края, предметы) — мелкие.
        self.main = [i for i, k in enumerate(self.kps) if k[1] == k[0]]
        self.jpg = {}
        self.fits = {}

    def frames(self):
        if not self.jpg:
            fr = clipmod.read_frames(self.pr.clip_file(self.name))
            cams = json.loads((self.pr.start_dir / 'cameras.json').read_text(encoding='utf-8'))
            for v in panels(fr, cams):
                self.jpg[v['name']] = [cv2.imencode('.jpg', np.ascontiguousarray(v['panel'].cut(f)),
                                                    [cv2.IMWRITE_JPEG_QUALITY, 90])[1].tobytes() for f in fr[:self.T]]
        return self.jpg

    def points(self, edits=None):
        ed = E.EMPTY if edits is None else edits
        return E.apply(self.r['uv'], self.r['conf'], self.labels, self.views, ed, self.scale)

    # ----- подгонки
    def tags(self):
        """Метки подгонок, новые сверху; <метка>h (руки дотянуты) показывается вместе с самой меткой."""
        found = {p.stem[3:]: p.stat().st_mtime for p in self.work.glob('fit*.npz')}
        return sorted((t for t in found if not (t.endswith('h') and t[:-1] in found)), key=lambda t: -found[t])

    def files(self, tag):
        """Подгонка и её движение: с дотянутыми руками и решённым предметом, если они не старше подгонки."""
        fit, hands = self.work / f'fit{tag}.npz', self.work / f'fit{tag}h.npz'
        if hands.exists() and hands.stat().st_mtime >= fit.stat().st_mtime:
            fit = hands
        fixed = self.pr.root / 'out' / f'{self.name}{fit.stem[3:]}-fix.npz'
        return fit, fixed if fixed.exists() and fixed.stat().st_mtime >= fit.stat().st_mtime else None

    def motion(self, tag):
        """Кости (T, B, 3, 4) для сетки, параметры, точки модели на снимках (T, V, K, 2)."""
        fit, fixed = self.files(tag)
        stamp = (fit, fit.stat().st_mtime, fixed and fixed.stat().st_mtime)
        if self.fits.get(tag, (None,))[0] == stamp:
            return self.fits[tag][1]
        rig, P = self.cr.rig, np.load(fit)['params'][:self.T]
        props = [str(x['name']) for x in rig.props]
        B = np.zeros((len(P), rig.nb + len(props), 3, 4))
        px = np.zeros((len(P), len(self.views), len(self.labels), 2))
        for t, p in enumerate(P):
            G, H, _ = rig.fk(p)
            M = np.einsum('nij,nkj->nik', G, rig.rest_rot)
            B[t, :rig.nb, :, :3] = M
            B[t, :rig.nb, :, 3] = H - np.einsum('nij,nj->ni', M, rig.rest_head)
            for k in range(len(props)):
                base, R, c = rig.prop0 + 6 * k, rig.prop_rotation(p, k), rig.prop_centre[k]
                B[t, rig.nb + k, :, :3], B[t, rig.nb + k, :, 3] = R, c + p[base:base + 3] - R @ c
            X = self.kr.points(p)
            for v, cam in enumerate(self.cams):
                px[t, v] = cam.project(X)
        if fixed:
            f = np.load(fixed)
            mats, names = f['prop_matrices'], [str(x) for x in f['props']]
            step = max(int(round((len(mats) - 1) / max(len(P) - 1, 1))), 1)
            for k, n in enumerate(props):
                if n in names and len(mats[::step]) >= len(P):
                    M = mats[::step, names.index(n)][:len(P)]
                    B[:, rig.nb + k] = M[:, :3]
                    # Точки предмета — по решённому предмету, а не по подгонке.
                    for i, kp in enumerate(self.kps):
                        if str(kp[1]) == '@' + n:
                            X = np.einsum('tij,j->ti', M[:, :3, :3], np.array(kp[2], float)) + M[:, :3, 3]
                            for v, cam in enumerate(self.cams):
                                px[:, v, i] = cam.project(X)
        self.fits[tag] = (stamp, (B, px))
        return B, px

    def lift(self, uv, conf):
        """Постоянная разница высот между видами: в обоих видах одна точка на одной высоте."""
        ok = (conf[:, 0] > .5) & (conf[:, 1] > .5)
        d = uv[:, 1, :, 1] - uv[:, 0, :, 1]
        return float(np.median(d[ok])) if ok.any() else 0.0

    def issues(self, uv, conf, tag):
        """Сомнительные места: где модель мимо точки, виды спорят о высоте, точка прыгает или не видна."""
        s, out = self.scale, []
        main = [i for i in self.main if (E.group(self.labels[i]) or i == self.main[0] or 'head' in self.labels[i].lower())
                and not re.search('shoulder|clavicle', self.labels[i], re.I)]
        px = self.motion(tag)[1] if tag is not None else None
        T = min(self.T, len(px)) if px is not None else self.T

        def runs(bad, size, i, v, kind, shortest, hold=2):
            t = np.nonzero(bad)[0]
            if not len(t):
                return
            for part in np.split(t, np.nonzero(np.diff(t) > hold + 1)[0] + 1):
                if len(part) >= shortest:
                    worst = int(part[np.argmax(size[part])])
                    out.append(dict(kind=kind, point=f'{self.labels[i]}|{self.views[v]}', title=title(self.labels[i], self.labels), view=v,
                                    **{'from': int(part[0]), 'to': int(part[-1])}, at=worst, size=round(float(size[worst]) / s, 1),
                                    score=float(size[part].sum()) / s))
        for i in main:
            for v in range(len(self.views)):
                if px is not None:
                    miss = np.linalg.norm(px[:T, v, i] - uv[:T, v, i], axis=1)
                    runs((miss > 16 * s) & (conf[:T, v, i] > .5), miss, i, v, 'miss', 3)
                step = np.linalg.norm(np.diff(uv[:T, v, i], axis=0), axis=1)
                own = np.linalg.norm(np.diff(px[:T, v, i], axis=0), axis=1) if px is not None else np.full(len(step), np.median(step))
                sure = np.minimum(conf[1:T, v, i], conf[:T - 1, v, i]) > .5
                runs(np.r_[False, (step - own > 28 * s) & sure], np.r_[0, step], i, v, 'jump', 1)
            if len(self.views) == 2:
                gap = np.abs(uv[:T, 1, i, 1] - uv[:T, 0, i, 1] - self.lift(uv, conf))
                runs((gap > 16 * s) & (conf[:T, :, i].min(1) > .5), gap, i, 1, 'height', 3)
            blind = conf[:T, :, i].max(1) < .35
            runs(blind, np.where(blind, 6.0 * s, 0), i, 0, 'blind', 6)
        return sorted(out, key=lambda e: -e['score'])[:60]


class Store:
    def __init__(self):
        self.lock, self.clips, self.mesh_bin = threading.RLock(), {}, {}

    def root(self, name):
        root = V2R / 'work' / name
        if not re.fullmatch(r'[\w.\-]+', name or '') or not (root / 'creature.json').exists():
            raise KeyError(f'нет проекта {name}')
        return root

    def clip(self, project, clip):
        with self.lock:
            root = self.root(project)
            if clip not in self.names(root):
                raise KeyError(f'нет ролика {clip}')
            src = E.reading(root / 'work' / clip)
            if not src.exists():
                raise KeyError('ролик ещё не прочитан')
            key, stamp = (project, clip), src.stat().st_mtime
            if key not in self.clips or self.clips[key][0] != stamp:
                self.clips[key] = (stamp, Clip(Project(root), clip))
            return self.clips[key][1]

    @staticmethod
    def names(root):
        return sorted((p.stem for p in (root / 'clips').glob('*.mp4')), key=lambda n: -(root / 'clips' / f'{n}.mp4').stat().st_mtime)

    def projects(self):
        out = []
        for cfg in sorted((V2R / 'work').glob('*/creature.json')):
            root = cfg.parent
            if not (root / 'rig' / 'mesh.npz').exists():
                continue
            rows = []
            for n in self.names(root):
                ed = E.load(root, n)
                rows.append(dict(name=n, read=(root / 'work' / n / 'reader.npz').exists(),
                                 edits=sum(map(len, ed['keys'].values())) + len(ed['swap']) + len(ed['off']),
                                 done=(root / 'work' / n / f'fit{TAG}.npz').exists()))
            if rows:
                out.append(dict(name=root.name, reader=(root / 'reader' / 'reader.pt').exists(), clips=rows))
        return sorted(out, key=lambda p: (not p['reader'], p['name']))

    def mesh(self, project):
        """Сетка для показа: по материалам, на вершину — место 3f, развёртка 2f, кости 4u8, веса 4u8."""
        if project not in self.mesh_bin:
            root = self.root(project)
            cfg = Project(root)
            m = np.load(cfg.rig_dir / 'mesh.npz')
            mats = json.loads((cfg.rig_dir / 'rig.json').read_text(encoding='utf-8'))['materials']
            order = np.argsort(m['tri_material'], kind='stable')
            v = m['tris'][order].reshape(-1)
            rec = np.zeros(len(v), dtype=[('p', '<f4', 3), ('uv', '<f4', 2), ('i', 'u1', 4), ('w', 'u1', 4)])
            w = m['wts'][v]
            rec['p'], rec['uv'], rec['i'] = m['verts'][v], m['tri_uv'][order].reshape(-1, 2), m['idx'][v]
            rec['w'] = np.round(w / np.maximum(w.sum(1, keepdims=True), 1e-9) * 255)
            parts = []
            for k in np.unique(m['tri_material']):
                at = np.nonzero(m['tri_material'][order] == k)[0]
                parts.append(dict(start=int(at[0]) * 3, count=len(at) * 3, **mats[k]))
            self.mesh_bin[project] = (rec.tobytes(), parts, cfg.rig_dir)
        return self.mesh_bin[project]


STORE = Store()


class Job:
    """Пересчёт или чтение: по одному за раз, шаги — отдельными программами."""

    def __init__(self):
        self.lock = threading.Lock()
        self.state = dict(id=0, running=False, step='', done=[], error='', project='', clip='', kind='', started=0)

    def start(self, kind, project, clip, tag=None):
        root = STORE.root(project)
        if clip not in STORE.names(root):
            raise KeyError(f'нет ролика {clip}')
        with self.lock:
            if self.state['running']:
                raise RuntimeError('уже идёт пересчёт')
            if kind == 'read':
                self.gpu_free()
            self.tag = tag
            self.state = dict(id=self.state['id'] + 1, running=True, step='', done=[], error='', project=project, clip=clip,
                              kind=kind, started=time.time())
        threading.Thread(target=self.run, args=(kind, root, clip), daemon=True).start()

    @staticmethod
    def gpu_free():
        """Чтению нужна видеокарта: если ComfyUI сейчас снимает — отказ, если просто держит память — отпустить."""
        try:
            q = json.loads(urllib.request.urlopen(COMFY + '/queue', timeout=3).read())
        except OSError:
            return
        if q.get('queue_running') or q.get('queue_pending'):
            raise RuntimeError('видеокарта занята: ComfyUI сейчас снимает. Попробуй, когда закончит')
        req = urllib.request.Request(COMFY + '/free', json.dumps(dict(unload_models=True, free_memory=True)).encode(),
                                     {'Content-Type': 'application/json'})
        try:
            urllib.request.urlopen(req, timeout=10).read()
        except OSError:
            pass

    def steps(self, kind, root, clip):
        py, own = sys.executable, f'work/{root.name}'
        if kind == 'read':
            yield 'проверяю ролик', [py, '-m', 'video2rig', 'check', own, clip]
            yield 'читаю точки', [py, '-m', 'video2rig', 'run', own, clip]
            r = np.load(root / 'work' / clip / 'reader.npz')
            if 'mixamorig_LeftLeg' in r['labels'] and len(r['views']) == 2 and any('side' in str(v) for v in r['views']):
                yield 'сверяю левую и правую ногу', [py, str(TOOLS / 'leg_fix.py'), own, clip]
            return
        cfg_path = root / 'editor.json'
        cfg = json.loads(cfg_path.read_text(encoding='utf-8')) if cfg_path.exists() else {}
        if kind == 'export':
            fit, fixed = STORE.clip(root.name, clip).files(self.tag)
            motion = fixed or root / 'out' / f'{clip}{fit.stem[3:]}.npz'
            out = root / 'ready' / f"{clip}{'' if self.tag == TAG else self.tag}.glb"
            out.parent.mkdir(exist_ok=True)
            blend = root / json.loads((Project(root).rig_dir / 'rig.json').read_text(encoding='utf-8'))['source']
            tmp = root / 'work' / clip / 'points-export.blend'
            own_cfg = cfg.get('clips', {}).get(clip, {})
            run = [str(paths.BLENDER), '-b', '--python-exit-code', '1']
            yield 'кладу движение на модель', [*run[:2], str(blend), *run[2:], '--python-expr',
                                               'import bpy; bpy.context.scene.render.fps = 72', '--python',
                                               str(V2R / 'blender' / 'import_motion.py'), '--', '--motion', str(motion), '--save', str(tmp)]
            yield 'сохраняю анимацию', [*run[:2], str(tmp), *run[2:], '--python', str(TOOLS / 'export_clip.py'), '--', str(out), clip,
                                        *([*cfg['prop'], *([str(blend)] if cfg.get('hands') else [])] if fixed and cfg.get('prop') else []),
                                        *([f"ground={own_cfg['ground']}"] if 'ground' in own_cfg else [])]
            tmp.unlink(missing_ok=True)
            if not out.exists() or out.stat().st_mtime < self.state['started']:
                raise RuntimeError('анимация не записалась, подробности — work/<ролик>/points-log.txt')
            self.state['file'] = str(out)
            return
        sets = [a for kv in cfg.get('fit', []) for a in ('--set', kv)]
        yield 'подгоняю скелет', [py, '-m', 'video2rig.reader.fit', own, clip, f'--tag={TAG}', '--reading',
                                  f'{own}/work/{clip}/reader-points.npz', *sets]
        if cfg.get('prop'):
            more = cfg.get('clips', {}).get(clip, {}).get('prop_args', [])
            fix = lambda tag: [py, str(TOOLS / 'prop_fix.py'), own, clip, tag, *cfg['prop'], '-fix', *more]
            yield 'сажаю предмет в руки', fix(TAG)
            for side in cfg.get('hands', []):
                yield 'дотягиваю руку', [py, str(TOOLS / 'hand_fix.py'), own, clip, TAG, *cfg['prop'], side]
                yield 'сажаю предмет ещё раз', fix(TAG + 'h')

    def run(self, kind, root, clip):
        try:
            if kind == 'fit':
                E.write(root, clip)
            env = dict(os.environ, PYTHONIOENCODING='utf-8', OMP_NUM_THREADS='2')
            for name, cmd in self.steps(kind, root, clip):
                self.state['step'] = name
                p = subprocess.run(cmd, cwd=V2R, env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=900)
                text = p.stdout.decode('utf-8', 'replace')
                (root / 'work' / clip / 'points-log.txt').write_text(text, encoding='utf-8')
                if p.returncode:
                    lines = [x for x in text.strip().splitlines() if x.strip()]
                    raise RuntimeError(f'{name}: ' + (lines[-1] if lines else f'код {p.returncode}'))
                self.state['done'].append(name)
        except Exception as e:
            self.state['error'] = str(e)
        self.state.update(running=False, step='', took=round(time.time() - self.state['started']))


JOB = Job()


def stale(c, tag):
    """Правки новее показанной подгонки."""
    p = E.path(c.pr.root, c.name)
    return tag is not None and p.exists() and p.stat().st_mtime > (c.work / f'fit{tag}.npz').stat().st_mtime


def clip_info(c, tag):
    tags = c.tags()
    if tag not in tags:
        tag = TAG if TAG in tags else tags[0] if tags else None
    rig = c.cr.rig
    heads = {c.labels[i]: i for i in c.main}
    twins = [E.twin(n, c.labels) for n in c.labels]
    lines = []
    for bone, i in heads.items():
        j = rig.parents[rig.names.index(bone)] if bone in rig.names else -1
        while j >= 0 and rig.names[j] not in heads:
            j = rig.parents[j]
        if j >= 0:
            lines.append([heads[rig.names[j]], i])
    ends = {}
    for i, n in enumerate(c.labels):
        if n.rsplit('.', 1)[-1] in ('end1', 'end2'):
            ends.setdefault(n.rsplit('.', 1)[0], []).append(i)
    lines += [e for e in ends.values() if len(e) == 2]
    views = []
    for n, cam in zip(c.views, c.cams):
        # Снимок -> линейное приближение (у ортокамеры точное): для сетки поверх ролика.
        X = np.array([[0, 0, 0], [1, 0, 0], [0, 1, 0], [0, 0, 1.0]]) + c.cr.rig.rest_head[rig.root]
        p, d = cam.project(X), cam.depth(X)
        A, dep = (p[1:] - p[0]).T, d[1:] - d[0]
        views.append(dict(name=n, title={'front': 'Спереди', 'side': 'Сбоку', 'top': 'Сверху'}.get(n.split('_')[-1], n),
                          w=int(round(cam.w)), h=int(round(cam.h)), A=A.tolist(), b=(p[0] - A @ X[0]).tolist(),
                          D=dep.tolist(), d0=float(d[0] - dep @ X[0])))
    uv, conf = c.points()
    return dict(frames=c.T, scale=c.scale, views=views, lift=c.lift(uv, conf), height=float(c.cr.height), floor=float(c.cr.floor),
                up=np.asarray(c.cr.up, float).tolist(), centre=np.asarray(rig.rest_head[rig.root], float).tolist(), tags=tags, tag=tag,
                bones=rig.nb + len(rig.props), lines=lines, edits=E.load(c.pr.root, c.name), stale=stale(c, tag),
                points=[dict(label=n, title=title(n, c.labels), main=i in c.main or n.rsplit('.', 1)[-1] in ('end1', 'end2'),
                             side='P' if str(c.kps[i][1]).startswith('@') else twins[i][1] or 'C',
                             group=E.group(n),
                             twin=c.labels.index(twins[i][0]) if twins[i][0] else -1)
                        for i, n in enumerate(c.labels)])


class Server(ThreadingHTTPServer):
    allow_reuse_address = False      # на Windows иначе два сервера встают на один порт


class Web(BaseHTTPRequestHandler):
    protocol_version = 'HTTP/1.1'

    def log_message(self, *a):
        pass

    def send(self, body, kind='application/json; charset=utf-8', code=200, cache=False):
        if not isinstance(body, bytes):
            body = json.dumps(body, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header('Content-Type', kind)
        self.send_header('Content-Length', str(len(body)))
        self.send_header('Cache-Control', 'max-age=3600' if cache else 'no-store')
        self.end_headers()
        self.wfile.write(body)

    def local(self):
        """Только своя страница: чужой сайт в том же браузере не должен дотянуться."""
        host = (self.headers.get('Host') or '').rsplit(':', 1)[0]
        origin = self.headers.get('Origin')
        return host in ('127.0.0.1', 'localhost') and (not origin or urlparse(origin).hostname in ('127.0.0.1', 'localhost'))

    def answer(self, work):
        if not self.local():
            return self.send(dict(error='только с этого компьютера'), code=403)
        try:
            work()
        except (KeyError, FileNotFoundError, SystemExit) as e:
            self.send(dict(error=str(e.args[0]) if e.args else str(e)), code=404)
        except RuntimeError as e:
            self.send(dict(error=str(e)), code=409)
        except (ConnectionError, BrokenPipeError):
            pass
        except Exception as e:
            traceback.print_exc()
            self.send(dict(error=f'{type(e).__name__}: {e}'), code=500)

    def do_GET(self):
        self.answer(self.get)

    def do_POST(self):
        self.answer(self.post)

    def get(self):
        url = urlparse(self.path)
        q = {k: v[0] for k, v in parse_qs(url.query, keep_blank_values=True).items()}
        floats = lambda *a: self.send(b''.join(np.asarray(x, '<f4').tobytes() for x in a), 'application/octet-stream')
        if url.path == '/':
            return self.send((HERE / 'index.html').read_bytes(), 'text/html; charset=utf-8')
        if url.path in ('/app.js', '/model.js'):
            return self.send((HERE / url.path[1:]).read_bytes(), 'text/javascript; charset=utf-8')
        if url.path == '/api/projects':
            return self.send(STORE.projects())
        if url.path == '/api/job':
            return self.send(JOB.state)
        if url.path == '/api/mesh':
            return self.send(STORE.mesh(q['p'])[0], 'application/octet-stream', cache=True)
        if url.path == '/api/parts':
            return self.send(STORE.mesh(q['p'])[1])
        if url.path == '/api/texture':
            parts, folder = STORE.mesh(q['p'])[1:]
            if q['f'] not in [x.get('texture') for x in parts]:
                raise KeyError('нет такой текстуры')
            return self.send((folder / q['f']).read_bytes(), 'image/png', cache=True)
        if not url.path.startswith(('/api/', '/frame')):
            raise KeyError('нет такой страницы')
        c = STORE.clip(q['p'], q['c'])
        tag = q.get('fit')
        if tag is not None and tag not in c.tags():
            tag = None
        if url.path == '/api/clip':
            with STORE.lock:
                return self.send(clip_info(c, tag))
        if url.path == '/frame':
            with STORE.lock:
                shots = c.frames()[q['v']]
            return self.send(shots[int(q['t'])], 'image/jpeg', cache=True)
        if url.path == '/api/points':
            uv, conf = c.points(None if q.get('raw') else E.load(c.pr.root, c.name))
            return floats(np.concatenate([uv, conf[..., None]], -1))
        if url.path == '/api/issues':
            with STORE.lock:
                return self.send(c.issues(*c.points(E.load(c.pr.root, c.name)), tag))
        if url.path in ('/api/bones', '/api/model') and tag is not None:
            with STORE.lock:
                B, px = c.motion(tag)
            return floats(B if url.path == '/api/bones' else px)
        raise KeyError('нет такой страницы')

    def post(self):
        d = json.loads(self.rfile.read(int(self.headers.get('Content-Length') or 0)) or b'{}')
        if self.path == '/api/edits':
            c = STORE.clip(d['p'], d['c'])
            ed = {k: d['edits'][k] for k in E.EMPTY}
            uv, conf = c.points(ed)                                         # не применяется — не сохраняем
            E.save(c.pr.root, c.name, ed)
            return self.send(np.concatenate([uv, conf[..., None]], -1).astype('<f4').tobytes(), 'application/octet-stream')
        if self.path == '/api/job':
            if d['kind'] not in ('fit', 'read', 'export'):
                raise KeyError('нет такой работы')
            if d['kind'] == 'export' and d.get('fit') not in STORE.clip(d['p'], d['c']).tags():
                raise KeyError('сначала пересчитай модель')
            JOB.start(d['kind'], d['p'], d['c'], d.get('fit'))
            return self.send(JOB.state)
        raise KeyError('нет такой страницы')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--port', type=int, default=8765)
    ap.add_argument('--no-open', action='store_true')
    a = ap.parse_args()
    url = f'http://127.0.0.1:{a.port}/'
    try:
        srv = Server(('127.0.0.1', a.port), Web)
    except OSError:
        print('Редактор уже запущен:', url)
        if not a.no_open:
            webbrowser.open(url)
        return
    print('Редактор точек:', url, '\nЗакрыть — закрой это окно.', flush=True)
    if not a.no_open:
        threading.Timer(.5, webbrowser.open, (url,)).start()
    srv.serve_forever()


if __name__ == '__main__':
    main()
