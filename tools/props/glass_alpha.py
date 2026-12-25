"""Полупрозрачное стекло предмета: материал в .glb становится просвечивающим.

  python tools/props/glass_alpha.py <модель.glb> <материал> <плотность 0…1> [свечение r,g,b]

Плотность 1 — непрозрачный. Материал стекла отделяет split_glass.py. Задняя сторона не рисуется: у толстого листа она
просвечивала бы сквозь переднюю пятнами.
"""
import json
import struct
import sys

path, name, alpha = sys.argv[1], sys.argv[2], float(sys.argv[3])
raw = open(path, 'rb').read()
n = struct.unpack('<I', raw[12:16])[0]
doc, rest = json.loads(raw[20:20 + n]), raw[20 + n:]
m = next(m for m in doc['materials'] if m.get('name') == name)
m['alphaMode'] = 'BLEND' if alpha < 1 else 'OPAQUE'
m['doubleSided'] = alpha >= 1
color = m['pbrMetallicRoughness'].get('baseColorFactor', [1, 1, 1, 1])
m['pbrMetallicRoughness']['baseColorFactor'] = color[:3] + [alpha]
if len(sys.argv) > 4:
    m['emissiveFactor'] = [float(x) for x in sys.argv[4].split(',')]
text = json.dumps(doc, separators=(',', ':'), ensure_ascii=False).encode()
text += b' ' * (-len(text) % 4)
with open(path, 'wb') as f:
    f.write(struct.pack('<4sII', b'glTF', 2, 20 + len(text) + len(rest)) + struct.pack('<I4s', len(text), b'JSON') + text + rest)
print(name, 'плотность', alpha, m.get('emissiveFactor'))
