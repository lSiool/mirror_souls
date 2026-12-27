"""Длинный предмет в руках (молот) после подгонки video2rig: без кручения вокруг рукояти и без отставания на ударе.

  cd <video2rig>; .venv/Scripts/python.exe <репозиторий>/tools/characters/video2rig/prop_fix.py \
      work/silent_smith h3_overhead_s1 -v30 Hammer .32,-.28,1.0 -.85,-.08,.45 [-fix [0.4,1.0,2.6,3.4]]

Читатель video2rig видит у молота три точки вдоль рукояти, поворот вокруг неё не виден — подгонка ставила навершие
наугад (до 90 градусов за кадр), а сглаживание не пускало быстрый взмах. Здесь тело не трогаем, предмет решаем заново:
  1. рукоять — по прочитанным точкам обоих видов и через ладони (ладонь — где рукоять лежала в руке на стартовой позе);
  2. навершие — длинной стороной всегда в вертикальной плоскости рукояти, бойками вдоль удара, без проворотов.
  3. ключи — 72 в секунду.
Последний параметр — для бокового удара, секунды клипа: с первой по вторую навершие поворачивается на четверть оборота
(боёк идёт по ходу удара, а не плашмя), с третьей по четвёртую — обратно; между ними не крутится.
Рукоять прошла сквозь одежду или навершие ушло в пол — отвести один конец, другой стоит на месте (сколько угодно таких):
  end:68,71,97,104:0.11,-0.07,0.05 — конец рукояти (head — навершие), кадры клипа: с первого по второй уходит, с третьего
  по четвёртый возвращается; сдвиг в метрах (x — его левая сторона, −y — вперёд, z — вверх). Ладони идут за рукоятью.
upright — на старте навершие уже длинной стороной в вертикальной плоскости рукояти (ролик снят из боевой стойки).
Пишет out/<клип><метка>-fix.npz. Импорт в Blender — при 72 кадрах/с (--python-expr, см. export_clip.py).
"""
import json
import sys

import numpy as np
import torch
from scipy.interpolate import PchipInterpolator
from scipy.spatial.transform import Rotation

sys.path.insert(0, '.')
from video2rig.common import Project
from video2rig.reader.fit import KeypointRig, creature_for, projector

nudges = [a.split(':') for a in sys.argv if a.startswith(('end:', 'head:'))]
sys.argv = [a for a in sys.argv if not a.startswith(('end:', 'head:'))]
upright = 'upright' in sys.argv
sys.argv = [a for a in sys.argv if a != 'upright']
root, clip, tag, prop, at, way = sys.argv[1:7]
out_tag = sys.argv[7] if len(sys.argv) > 7 else '-fix'
quarter_at = [float(x) for x in sys.argv[8].split(',')] if len(sys.argv) > 8 else None
P0 = np.array([float(x) for x in at.split(',')])
S0 = np.array([float(x) for x in way.split(',')])
S0 /= np.linalg.norm(S0)
UP = np.array([0.0, 0.0, 1.0])
DENSE = 3
W_ACC, W_GRIP, FRONT_UP = 0.0006, 0.6, 0.25   # сглаживание (в 8 раз слабее, чем у тела), ладони, вес высоты спереди


def between(a, b):
    """Кратчайший поворот a -> b."""
    v, c = np.cross(a, b), float(a @ b)
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / max(1 + c, 1e-9)


pr = Project(root)
work, cfg = pr.work(clip), pr.clip_cfg(clip)
r = np.load(work / 'reader.npz')
kps = [tuple(k) for k in json.loads(str(r['keypoints']))]
labels = [str(x) for x in r['labels']]
cr, _ = creature_for(pr, cfg, kps)
rig, views = cr.rig, cr.views(clip)
P = np.load(work / f'fit{tag}.npz')['params']
T, p_start = len(P), cr.p0(clip)
data = dict(np.load(pr.out() / f'{clip}{tag}.npz'))
A = data['armature_world']
assert np.allclose(A, np.eye(4), atol=1e-5), 'скелет должен стоять в начале координат'

# Точки молота: место вдоль рукояти, м от её конца.
ks = [i for i, k in enumerate(kps) if str(k[1]) == '@' + prop]
along = torch.tensor([(np.array(kps[i][2]) - P0) @ S0 for i in ks])
ends = [i for i, k in enumerate(ks) if '.end' in labels[k]]
px = max(float(v['cam'].h) for v in views) / 720.0
obs = torch.tensor(r['uv'][:T][:, :, ks].astype(float) / px)
conf = torch.tensor(r['conf'][:T][:, :, ks].astype(float).clip(0, 1)) ** 2
axis = torch.ones(len(views), 2, dtype=torch.float64)
for i, v in enumerate(views):
    if 'front' in v['name']:
        axis[i, 1] = FRONT_UP
proj = [projector(v['cam']) for v in views]
k_px = float(np.mean([v['cam'].px_per_unit for v in views])) / px

# Ладони: точка рукояти в системе кисти на стартовой позе -> по кадрам.
palms = []
G0, H0, _ = rig.fk(p_start)
for side in ('RightHand', 'LeftHand'):
    j = rig.names.index('mixamorig_' + side)
    near = P0 + S0 * ((H0[j] - P0) @ S0)
    local = np.asarray(G0[j])[:3, :3].T @ (near - H0[j])
    row = []
    for p in P:
        G, H, _ = rig.fk(p)
        row.append(H[j] + np.asarray(G[j])[:3, :3] @ local)
    palms.append(row)
palms = torch.tensor(np.array(palms))                                     # (2, T, 3)

M0 = data['prop_matrices'][:, [str(x) for x in data['props']].index(prop)]
start = torch.tensor(np.einsum('tij,j->ti', M0[:, :3, :3], P0) + M0[:, :3, 3])
way0 = torch.tensor(np.einsum('tij,j->ti', M0[:, :3, :3], S0))
best = None
for init in ('fit', 'palms'):
    d0 = way0 if init == 'fit' else torch.nn.functional.normalize(palms[0] - palms[1], dim=1)
    base = (start if init == 'fit' else palms[1] - d0 * 0.24).clone().requires_grad_(True)
    turn = d0.clone().requires_grad_(True)
    opt = torch.optim.Adam([base, turn], lr=0.02)
    for it in range(1200):
        scale = 8.0 + 52.0 * max(0.0, 1 - it / 700)
        if it == 900:
            for g in opt.param_groups:
                g['lr'] = 0.004
        d = torch.nn.functional.normalize(turn, dim=1)
        X = base[:, None] + d[:, None] * along[None, :, None]
        pix = torch.stack([f(X) for f in proj], 1) / px
        miss = lambda o: (conf * torch.log1p(((pix - o) ** 2 * axis[None, :, None]).sum(-1) / scale ** 2))
        # Концы похожи: читатель иногда путает их местами во всём виде сразу.
        swap = obs.clone()
        swap[:, :, ends] = obs[:, :, ends[::-1]]
        cost = torch.minimum(miss(obs).sum(-1), miss(swap).sum(-1)).sum()
        acc = ((X[2:] - 2 * X[1:-1] + X[:-2]) ** 2).sum() * k_px ** 2 * W_ACC
        off = palms - base[None]
        off = off - (off * d[None]).sum(-1, keepdim=True) * d[None]
        grip = W_GRIP * torch.log1p((off ** 2).sum(-1) * k_px ** 2 / scale ** 2).sum()
        loss = cost + acc + grip
        opt.zero_grad()
        loss.backward()
        opt.step()
    print(f'  старт {init}: {loss.item():.0f} (точки {cost.item():.0f}, плавность {acc.item():.0f}, ладони {grip.item():.0f})')
    if best is None or loss.item() < best[0]:
        best = (loss.item(), base.detach().numpy(), d.detach().numpy(), off.detach().norm(dim=-1).numpy())
_, base, s, off = best
reach = float(along.max())
for which, when, shift in nudges:
    f = [float(x) for x in when.split(',')]
    w = np.interp(np.arange(T), f, [0, 1, 1, 0])
    move = (w * w * (3 - 2 * w))[:, None] * np.array([float(x) for x in shift.split(',')])
    end, head = base + move * (which == 'end'), base + s * reach + move * (which == 'head')
    base, s = end, (head - end) / np.linalg.norm(head - end, axis=1, keepdims=True)

# Навершие. Перенос без кручения от кадра к кадру, затем плавная поправка к вертикальной плоскости рукояти.
# Навершие симметрично: пол-оборота — то же положение, поэтому поправка считается по модулю 180 градусов.
h0 = UP - S0 * (S0 @ UP) if upright else between(UP, S0) @ np.array([1.0, 0, 0])     # длинная сторона навершия на старте
h0 /= np.linalg.norm(h0)
R = [between(S0, s[0])]
for t in range(1, T):
    R.append(between(s[t - 1], s[t]) @ R[-1])
R = np.array(R)
h = R @ h0
flat = UP - s * (s @ UP)[:, None]                                         # куда должна смотреть длинная сторона
sure = (flat ** 2).sum(1)
err = np.arctan2(np.einsum('ti,ti->t', np.cross(h, flat), s), np.einsum('ti,ti->t', h, flat))
z = sure * np.exp(2j * err)
g = np.exp(-0.5 * (np.arange(-24, 25) / 8.0) ** 2)
fix = np.unwrap(np.angle(np.convolve(np.pad(z, 24, 'edge'), g, 'valid'))) / 2
if quarter_at:
    sec = np.asarray(data['times'][:T], dtype=float) - float(data['times'][0])
    ease = lambda a, b: (lambda u: u * u * (3 - 2 * u))(np.clip((sec - a) / (b - a), 0, 1))
    quarter = np.pi / 2 * (ease(*quarter_at[:2]) - ease(*quarter_at[2:]))
    fix, err = fix + quarter, err + quarter
for t in range(T):
    c, q, v = np.cos(fix[t]), np.sin(fix[t]), s[t]
    K = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    R[t] = (np.eye(3) + q * K + (1 - c) * K @ K) @ R[t]

M = np.tile(np.eye(4), (T, 1, 1))
M[:, :3, :3] = R
M[:, :3, 3] = base - np.einsum('tij,j->ti', R, P0)
assert len(data['props']) == 1, 'рассчитано на один предмет'

# Втрое чаще (72 кадра/с): молот за кадр видео проходит до 30 градусов, и между редкими ключами рука отходила от рукояти.
def slerp(q, x):
    i = np.minimum(x.astype(int), len(q) - 2)
    u = (x - i)[:, None]
    a, b = q[i], q[i + 1]
    dot = (a * b).sum(-1, keepdims=True)
    b, dot = np.where(dot < 0, -b, b), np.clip(np.abs(dot), 0, 1)
    ang = np.arccos(dot)
    near = np.sin(ang) < 1e-5
    ang = np.where(near, 1.0, ang)
    q = np.where(near, a + (b - a) * u, (np.sin((1 - u) * ang) * a + np.sin(u * ang) * b) / np.sin(ang))
    return q / np.linalg.norm(q, axis=-1, keepdims=True)


fine = np.arange((T - 1) * DENSE + 1) / DENSE
place = lambda y: PchipInterpolator(np.arange(T), y, axis=0)(fine)
data['quaternions'] = np.stack([slerp(data['quaternions'][:T, j], fine) for j in range(data['quaternions'].shape[1])], 1)
data['root_location'] = place(data['root_location'][:T])
data['times'] = np.interp(fine, np.arange(T), data['times'][:T])
turns = Rotation.from_quat(slerp(Rotation.from_matrix(R).as_quat(), fine)).as_matrix()
M = np.tile(np.eye(4), (len(fine), 1, 1))
M[:, :3, :3] = turns
M[:, :3, 3] = place(base) - np.einsum('tij,j->ti', turns, P0)
data['prop_matrices'] = M[:, None]
out = pr.out() / f'{clip}{tag}{out_tag}.npz'
np.savez(out, **data)


def spin(rot):
    """Кручение вокруг рукояти за кадр, градусы."""
    a = rot @ S0
    e = [np.array(between(a[t - 1], a[t]) @ rot[t - 1] @ h0) for t in range(1, T)]
    return np.abs([np.degrees(np.arctan2(np.cross(x, rot[t + 1] @ h0) @ a[t + 1], x @ rot[t + 1] @ h0)) for t, x in enumerate(e)])


tilt = np.degrees(np.abs(np.angle(np.exp(2j * (err - fix)))) / 2)[sure > 0.3]
print(f'PROP {clip}: кручение за кадр {spin(M0[:, :3, :3]).max():.0f} -> {spin(R).max():.1f} град; '
      f'навершие от плоскости рукояти до {tilt.max():.0f} град (медиана {np.median(tilt):.0f}); '
      f'ладони до рукояти, см: правая {np.median(off[0]) * 100:.1f} (худшее {off[0].max() * 100:.0f}), '
      f'левая {np.median(off[1]) * 100:.1f} ({off[1].max() * 100:.0f}) -> {out}')
for n, i in zip(('навершие', 'конец', 'середина'), range(len(ks))):
    X = torch.tensor(base + s * float(along[i]))[:, None]
    m = np.array([np.linalg.norm((f(X)[:, 0] / px).numpy() - obs[:, v, i].numpy(), axis=1) for v, f in enumerate(proj)])
    print('  ', labels[ks[i]], 'промах сбоку, px, кадры 40-50:', m[1][40:51].round())
