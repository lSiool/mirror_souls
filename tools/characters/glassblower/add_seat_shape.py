r"""Фартук на коленях: ключ формы seat в модели стекольщика (docs/characters/npcs/glassblower.md).

  "$MS_BLENDER" -b --python tools/characters/glassblower/add_seat_shape.py -- <сидит.blend> <сидит_риг.blend> <glassblower.glb>

Обе сцены — video2rig/glassblower/build_start.py … figure: в первой подол уже уложен на бёдра (drape), вторая — то же с
ключом rig, без укладки. Разница переводится из сидячей позы в позу покоя, поэтому ключ верен, пока он сидит.
Повторный запуск заменяет прежний ключ.
"""
import json
import struct
import sys

import bpy
import numpy as np

draped, rigged, glb = sys.argv[sys.argv.index('--') + 1:][:3]
mesh_of = lambda: max((o for o in bpy.data.objects if o.type == 'MESH'), key=lambda o: len(o.data.vertices))


def points(me):
    co, no = np.empty(len(me.vertices) * 3, 'f4'), np.empty(len(me.vertices) * 3, 'f4')
    me.vertices.foreach_get('co', co)
    me.vertices.foreach_get('normal', no)
    return co.reshape(-1, 3).astype(float), no.reshape(-1, 3).astype(float)


bpy.ops.wm.open_mainfile(filepath=draped)
goal, goal_n = points(mesh_of().data)
bpy.ops.wm.open_mainfile(filepath=rigged)
body = mesh_of()
rest, _ = points(body.data)
dg = bpy.context.evaluated_depsgraph_get()
seat, seat_n = points(body.evaluated_get(dg).data)
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
skin = {g.index: np.array(arm.pose.bones[g.name].matrix @ arm.data.bones[g.name].matrix_local.inverted())
        for g in body.vertex_groups if g.name in arm.pose.bones}
moved = np.linalg.norm(goal - seat, axis=1) > 1e-4
print('сдвинуто точек', moved.sum(), 'из', len(rest), 'до, см', round(np.linalg.norm(goal - seat, axis=1).max() * 100, 1))
delta, delta_n = np.zeros_like(rest), np.zeros_like(rest)
worst = 0
for i in np.nonzero(moved)[0]:
    v = body.data.vertices[i]
    w = [(g.weight, skin[g.group]) for g in v.groups if g.group in skin]
    m = sum(a * b for a, b in w) / sum(a for a, _ in w)
    worst = max(worst, np.abs(m[:3, :3] @ rest[i] + m[:3, 3] - seat[i]).max())
    inv = np.linalg.inv(m[:3, :3])
    delta[i] = inv @ (goal[i] - m[:3, 3]) - rest[i]
    a, b = inv @ goal_n[i], inv @ seat_n[i]
    delta_n[i] = a / np.linalg.norm(a) - b / np.linalg.norm(b)
print('сверка скелета, мм', round(worst * 1000, 2), 'ключ до, см', round(np.linalg.norm(delta, axis=1).max() * 100, 1))

# --- в .glb: точки ищутся по месту (на швах их по две) ---
raw = open(glb, 'rb').read()
n = struct.unpack('<I', raw[12:16])[0]
doc, data = json.loads(raw[20:20 + n]), bytearray(raw[28 + n:])
prims = doc['meshes'][0]['primitives']
if 'targets' in prims[0]:                       # прежний ключ — последние два куска файла
    ids = sorted({x for p in prims for x in p.pop('targets')[0].values()})
    views = sorted(doc['accessors'][i]['bufferView'] for i in ids)
    assert ids == list(range(len(doc['accessors']) - len(ids), len(doc['accessors'])))
    data = data[:doc['bufferViews'][views[0]]['byteOffset']]
    del doc['accessors'][ids[0]:], doc['bufferViews'][views[0]:]
acc = doc['accessors'][prims[0]['attributes']['POSITION']]
view = doc['bufferViews'][acc['bufferView']]
assert view.get('byteStride', 12) == 12
pos = np.frombuffer(bytes(data), 'f4', acc['count'] * 3, view.get('byteOffset', 0) + acc.get('byteOffset', 0)).reshape(-1, 3)
up = lambda a: np.stack([a[:, 0], a[:, 2], -a[:, 1]], 1)
k = np.ptp(rest[:, 2]) / np.ptp(pos[:, 1])
from mathutils.kdtree import KDTree
tree = KDTree(len(rest))
for i, p in enumerate(up(rest) / k):
    tree.insert(p, i)
tree.balance()
at, off = zip(*[tree.find(p)[1:] for p in pos])
print('масштаб', round(k, 4), 'расхождение точек, мм', round(max(off) * 1000, 3))
assert max(off) < 1e-3
ids = {}
for name, arr in (('POSITION', up(delta)[list(at)] / k), ('NORMAL', up(delta_n)[list(at)])):
    while len(data) % 4:
        data.append(0)
    a = arr.astype('<f4')
    doc['bufferViews'].append({'buffer': 0, 'byteOffset': len(data), 'byteLength': a.nbytes, 'target': 34962})
    doc['accessors'].append({'bufferView': len(doc['bufferViews']) - 1, 'componentType': 5126, 'count': len(a), 'type': 'VEC3',
                             'min': a.min(0).tolist(), 'max': a.max(0).tolist()})
    ids[name] = len(doc['accessors']) - 1
    data += a.tobytes()
for p in prims:
    p['targets'] = [dict(ids)]
doc['meshes'][0]['weights'] = [0.0]
doc['meshes'][0]['extras'] = {'targetNames': ['seat']}
doc['buffers'][0]['byteLength'] = len(data)
text = json.dumps(doc, separators=(',', ':')).encode()
text += b' ' * (-len(text) % 4)
data += b'\0' * (-len(data) % 4)
with open(glb, 'wb') as f:
    f.write(struct.pack('<4sII', b'glTF', 2, 28 + len(text) + len(data)) + struct.pack('<I4s', len(text), b'JSON') + text)
    f.write(struct.pack('<I4s', len(data), b'BIN\0') + data)
print('OK', glb, round((len(text) + len(data)) / 1e6, 1), 'МБ')
