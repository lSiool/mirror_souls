"""Ладонь — на рукоять: рука, отставшая на быстром ударе, дотягивается до предмета (video2rig).

  cd <video2rig>; .venv/Scripts/python.exe <репозиторий>/tools/characters/video2rig/hand_fix.py \\
      work/silent_smith h3_leap_c_s1 -mix Hammer .32,-.28,1.0 -.85,-.08,.45 Right

Запускать после prop_fix.py: рукоять берётся из out/<клип><метка>-fix.npz. Сглаживание рук (w_vel 30) держит ладонь на
рукояти в спокойных местах, но на ударе рука не успевает. Крутятся только плечо, предплечье и кисть, как можно ближе к
подгонке; ладонь скользит по рукояти плавно. Пишет подгонку с меткой <метка>h — после неё снова prop_fix.py.
"""
import sys

import numpy as np
from scipy.ndimage import gaussian_filter1d
from scipy.optimize import least_squares

sys.path.insert(0, '.')
from video2rig.common import Project
from video2rig.creature import Creature

root, clip, tag, prop, at, way, side = sys.argv[1:8]
P0 = np.array([float(x) for x in at.split(',')])
S0 = np.array([float(x) for x in way.split(',')])
S0 /= np.linalg.norm(S0)
NEAR = 0.05   # тяга к подгонке, м на радиан: меньше — точнее на рукояти, больше — спокойнее рука
ROUNDS = 5     # проходов сглаживания
pr = Project(root)
cr = Creature(pr, pr.clip_cfg(clip))
rig = cr.rig
P = np.load(pr.work(clip) / f'fit{tag}.npz')['params'].copy()
lo, hi, p0 = cr.bounds(clip)
fix = np.load(pr.out() / f'{clip}{tag}-fix.npz')
M = fix['prop_matrices'][::3, [str(x) for x in fix['props']].index(prop)][:len(P)]
base = np.einsum('tij,j->ti', M[:, :3, :3], P0) + M[:, :3, 3]
axis = np.einsum('tij,j->ti', M[:, :3, :3], S0)
j = rig.names.index(f'mixamorig_{side}Hand')
G0, H0, _ = rig.fk(p0)
local = np.asarray(G0[j])[:3, :3].T @ (P0 + S0 * ((H0[j] - P0) @ S0) - H0[j])


def palm(p):
    G, H, _ = rig.fk(p)
    return H[j] + np.asarray(G[j])[:3, :3] @ local


ch = np.array([rig.index(rig.names[b], a) for b, a in rig.channels
               if rig.names[b] in (f'mixamorig_{side}Arm', f'mixamorig_{side}ForeArm', f'mixamorig_{side}Hand')])
off = lambda q, t: (q - base[t]) - ((q - base[t]) @ axis[t]) * axis[t]
was = np.array([palm(p) for p in P])
gap = np.array([np.linalg.norm(off(q, t)) for t, q in enumerate(was)])
# Место на рукояти: там, где ладонь и так лежала; где она отстала, — между надёжными соседями.
at_ = np.einsum('ti,ti->t', was - base, axis)
good = gap < 0.10
at_ = gaussian_filter1d(np.interp(np.arange(len(P)), np.nonzero(good)[0], at_[good]), 2.0)
goal = base + axis * at_[:, None]
own = P[:, ch].copy()


def reach(want, start):
    """По кадрам: ладонь в цель, углы как можно ближе к want."""
    x = start.copy()
    for t in range(len(P)):
        def miss(q):
            p = P[t].copy()
            p[ch] = q
            return np.concatenate([palm(p) - goal[t], NEAR * (q - want[t])])
        x[t] = least_squares(miss, np.clip(start[t], lo[ch] + 1e-6, hi[ch] - 1e-6), bounds=(lo[ch], hi[ch]), max_nfev=12).x
    return x


# Поправка к подгонке сглаживается по времени и решается снова: по кадрам отдельно предплечье проворачивалось рывком.
x = own
for _ in range(ROUNDS):
    x = reach(own + gaussian_filter1d(x - own, 1.5, axis=0), own + gaussian_filter1d(x - own, 1.5, axis=0))
P[:, ch] = x
now = np.array([np.linalg.norm(off(palm(p), t)) for t, p in enumerate(P)])
turn = np.degrees(np.abs(np.diff(P[:, ch], axis=0)).max(1))
cr.save(clip, P, tag + 'h', {'reader': True})
cr.export_motion(clip, P, pr.out() / f'{clip}{tag}h.npz')
print(f'HAND {clip} {side}: до рукояти, см: было {gap.mean() * 100:.1f} (худшее {gap.max() * 100:.0f} на {gap.argmax()}), '
      f'стало {now.mean() * 100:.1f} ({now.max() * 100:.1f} на {now.argmax()}); место на рукояти {at_.min():.2f}..{at_.max():.2f} м; '
      f'самый быстрый поворот {turn.max():.0f} град за кадр на {turn.argmax() + 1}; отставала в кадрах {np.nonzero(~good)[0].tolist()}')
