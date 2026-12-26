"""Где у подъёма опоры: "$MS_BLENDER" -b hero_rig.blend --python climb_look.py -- <движение.npz> <shift.npy> [reader-legs.npz]. Печатает высоту хвата по кадрам."""
import pathlib
import sys

import numpy as np

sys.path.insert(0, str(pathlib.Path(__file__).parent))
from motion import Motion  # noqa: E402

m = Motion(*sys.argv[sys.argv.index('--') + 1:][:3])
for f in range(0, m.frames, 3):
    at = m.contacts(f / 24)
    print('C %3d таз %.2f ' % (f, m.hips(f / 24)), ' '.join('%s x%+.2f y%+.2f n%.2f' % (k, p[0], p[1], (p[2] - 0.2) / 0.4) for k, p in at.items()))
