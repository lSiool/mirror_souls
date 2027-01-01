r"""Два вида ролика идут не в такт (бег: вид спереди опережает вид сбоку) — задержать вид спереди на N кадров.

  cd <video2rig>; .venv/Scripts/python.exe <репозиторий>/tools/characters/video2rig/view_shift.py work/wolf_run h3b_run_s2 3

Признак: check пишет «the panels disagree», а по кадрам та же поза в видах приходит в разное время. Пишет ролик <клип>x и его чтение
work/<клип>x/reader.npz; дальше — leg_fix.py и reader.fit --reading по <клип>x.
"""
import shutil
import subprocess
import sys

import numpy as np

sys.path.insert(0, '.')
from video2rig.common import Project

root, clip, late = sys.argv[1], sys.argv[2], int(sys.argv[3])
pr = Project(root)
clips, old, new = pr.root / 'clips', pr.work(clip), pr.work(clip + 'x')
subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', str(clips / f'{clip}.mp4'), '-filter_complex',
                f'[0]split[a][b];[a]crop=iw/2:ih:0:0,tpad=start={late}:start_mode=clone[f];[b]crop=iw/2:ih:iw/2:0[s];[f][s]hstack=shortest=1',
                '-c:v', 'libx264', '-crf', '12', str(clips / f'{clip}x.mp4')], check=True)
new.mkdir(parents=True, exist_ok=True)
for f in old.iterdir():
    if f.is_file() and f.name.startswith('cameras'):
        shutil.copy(f, new / f.name)
r = dict(np.load(old / 'reader.npz'))
front = next(i for i, v in enumerate(r['views']) if 'front' in str(v))
for k in ('uv', 'conf'):
    r[k][late:, front] = r[k][:-late, front].copy()
    r[k][:late, front] = r[k][0, front]
np.savez(new / 'reader.npz', **r)
print('ВИДЫ', clip, '->', clip + 'x', 'вид спереди позже на', late)
