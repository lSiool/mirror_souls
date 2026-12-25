r"""Стеклу модели (материал `glass`) — просвет: цвет светится сам, слабо и зелено, поверхность гладкая. Правится только JSON .glb.
  python glass_glow.py <вход.glb> <выход.glb> [--glow 0.12,0.32,0.24] [--rough 0.15]"""
import argparse
import json
import struct

ap = argparse.ArgumentParser()
ap.add_argument('src')
ap.add_argument('out')
ap.add_argument('--glow', default='0.12,0.32,0.24')
ap.add_argument('--rough', type=float, default=0.15)
a = ap.parse_args()
data = open(a.src, 'rb').read()
n = struct.unpack_from('<I', data, 12)[0]
doc = json.loads(data[20:20 + n])
m = next(m for m in doc['materials'] if m['name'] == 'glass')
pbr = m['pbrMetallicRoughness']
pbr.pop('metallicRoughnessTexture', None)
pbr['metallicFactor'], pbr['roughnessFactor'] = 0, a.rough
m['emissiveTexture'] = dict(pbr['baseColorTexture'])
m['emissiveFactor'] = [float(v) for v in a.glow.split(',')]
js = json.dumps(doc, separators=(',', ':')).encode()
js += b' ' * (-len(js) % 4)
rest = data[20 + n:]
open(a.out, 'wb').write(struct.pack('<4sII', b'glTF', 2, 20 + len(js) + len(rest)) + struct.pack('<I4s', len(js), b'JSON') + js + rest)
