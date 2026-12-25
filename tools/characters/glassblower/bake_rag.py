"""Тряпка стекольщика: точки ткани из hold_flask.py (…_rag.npz) -> сырые кадры для bake_rag.gd.

  <python с numpy> bake_rag.py <движение_rag.npz> <пол, м> <выход.bin>

Кадр — строка, точка — столбец, место — в метрах от начала фигуры (Y вверх); пол — число «пол» из game_clips.py.
"""
import sys

import numpy as np

d = np.load(sys.argv[1])
p = d['cloth']
q = np.stack([p[..., 0], p[..., 2] - float(sys.argv[2]), -p[..., 1], np.ones(p.shape[:2])], -1).astype('<f2')
with open(sys.argv[3], 'wb') as f:
    f.write(np.array([q.shape[1], q.shape[0]], '<i4').tobytes() + q.tobytes())
print('тряпка', q.shape, 'первый и последний кадр расходятся на, мм', round(float(np.abs(p[0] - p[-1]).max() * 1000), 1))
