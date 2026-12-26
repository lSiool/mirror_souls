"""Общее для сборки персонажей из моделей Tripo с ригом (.glb -> .glb): карты, развёртка, цвет, запись файла.

Сами правки у каждого персонажа свои: tools/characters/glassblower/, tools/characters/chapel_smith/.
"""
import io
import json
import struct

import numpy as np
from PIL import Image

from cloth_fit import TYPES, WIDTH, accessor

SIZE = 2048


def picture(doc, data, texture):
    v = doc['bufferViews'][doc['images'][doc['textures'][texture]['source']]['bufferView']]
    start = v.get('byteOffset', 0)
    img = Image.open(io.BytesIO(data[start:start + v['byteLength']])).convert('RGB')
    return np.asarray(img.resize((SIZE, SIZE), Image.BOX)).astype(np.float32) / 255


def raster(uv, faces):
    """Какая грань в каком пикселе развёртки и где в ней точка."""
    face = np.full((SIZE, SIZE), -1, np.int32)
    bary = np.zeros((SIZE, SIZE, 3), np.float32)
    t = uv[faces] * SIZE - 0.5
    lo = np.clip(np.floor(t.min(1)).astype(int), 0, SIZE - 1)
    hi = np.clip(np.ceil(t.max(1)).astype(int), 0, SIZE - 1)
    for i, (a, b, c) in enumerate(t):
        det = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(det) < 1e-9:
            continue
        x, y = np.meshgrid(np.arange(lo[i, 0], hi[i, 0] + 1), np.arange(lo[i, 1], hi[i, 1] + 1))
        v = ((x - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (y - a[1])) / det
        w = ((b[0] - a[0]) * (y - a[1]) - (x - a[0]) * (b[1] - a[1])) / det
        m = (v >= -0.02) & (w >= -0.02) & (v + w <= 1.02)
        face[y[m], x[m]] = i
        bary[y[m], x[m]] = np.stack([1 - v[m] - w[m], v[m], w[m]], 1)
    return face, bary


M = np.array([[0.4124, 0.3576, 0.1805], [0.2126, 0.7152, 0.0722], [0.0193, 0.1192, 0.9505]])
WHITE = M.sum(1)


def to_lab(c):
    lin = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    f = np.cbrt(np.maximum(lin @ M.T / WHITE, 1e-6))
    return np.stack([116 * f[:, 1] - 16, 500 * (f[:, 0] - f[:, 1]), 200 * (f[:, 1] - f[:, 2])], 1)


def from_lab(lab):
    y = (lab[:, 0] + 16) / 116
    f = np.stack([y + lab[:, 1] / 500, y, y - lab[:, 2] / 200], 1)
    lin = np.clip((f ** 3 * WHITE) @ np.linalg.inv(M).T, 0, 1)
    return np.where(lin <= 0.0031308, lin * 12.92, 1.055 * lin ** (1 / 2.4) - 0.055)


def save(dst, doc, data, at, faces, surface, names, maps, name, double=lambda n: n != 'skin', binds=None, own=()):
    """Записать модель: скелет и узлы как были, вершины — только нужные. surface — имя материала каждой грани, maps — (имя, карта 0…1);
    binds — привязки костей, если кости добавляли (volume_bones.py); own — материал → свои три карты вместо общих."""
    used = np.unique(faces)
    remap = np.zeros(len(at['POSITION']), int)
    remap[used] = np.arange(len(used))
    blob, views, accs = bytearray(), [], []

    def add(raw, **extra):
        while len(blob) % 4:
            blob.append(0)
        views.append({'buffer': 0, 'byteOffset': len(blob), 'byteLength': len(raw), **extra})
        blob.extend(raw)
        return len(views) - 1

    def add_accessor(arr, kind, target=None, **extra):
        code = next(k for k, t in TYPES.items() if t == arr.dtype.type)
        accs.append({'bufferView': add(arr.tobytes(), **({'target': target} if target else {})), 'componentType': code,
                     'count': arr.size // WIDTH[kind], 'type': kind, **extra})
        return len(accs) - 1

    shape = {'POSITION': 'VEC3', 'NORMAL': 'VEC3', 'TEXCOORD_0': 'VEC2', 'JOINTS_0': 'VEC4', 'WEIGHTS_0': 'VEC4'}
    attributes = {k: add_accessor(a[used], shape[k], 34962, **({'min': a[used].min(0).tolist(), 'max': a[used].max(0).tolist()} if k == 'POSITION' else {}))
                  for k, a in at.items()}
    prims = [{'attributes': attributes, 'indices': add_accessor(remap[faces[surface == n]].astype(np.uint32).ravel(), 'SCALAR', 34963), 'material': i, 'mode': 4}
             for i, n in enumerate(names)]
    binds = add_accessor(accessor(doc, data, doc['skins'][0]['inverseBindMatrices']) if binds is None else
                         binds.transpose(0, 2, 1).reshape(-1, 16).astype(np.float32), 'MAT4')
    own = dict(own)
    first = {n: 3 * (1 + i) for i, n in enumerate(own)}
    images = []
    for title, arr in [*maps, *(m for three in own.values() for m in three)]:
        buf = io.BytesIO()
        Image.fromarray((np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8)).save(buf, 'PNG', optimize=True)
        images.append({'name': title, 'mimeType': 'image/png', 'bufferView': add(buf.getvalue())})
    doc.update(accessors=accs, bufferViews=views, buffers=[{'byteLength': len(blob)}], images=images, samplers=[{'magFilter': 9729, 'minFilter': 9987}],
               textures=[{'source': i, 'sampler': 0} for i in range(len(images))],
               materials=[{'name': n, 'pbrMetallicRoughness': {'baseColorTexture': {'index': first.get(n, 0)}, 'metallicRoughnessTexture': {'index': first.get(n, 0) + 1}},
                           'normalTexture': {'index': first.get(n, 0) + 2}, 'doubleSided': double(n)} for n in names])
    doc['meshes'] = [{'name': name, 'primitives': prims}]
    doc['skins'][0]['inverseBindMatrices'] = binds
    for node in doc['nodes']:
        if 'mesh' in node:
            node['name'] = name
    text = json.dumps(doc, separators=(',', ':')).encode()
    text += b' ' * (-len(text) % 4)
    while len(blob) % 4:
        blob.append(0)
    with open(dst, 'wb') as f:
        f.write(struct.pack('<4sII', b'glTF', 2, 28 + len(text) + len(blob)) + struct.pack('<I4s', len(text), b'JSON') + text)
        f.write(struct.pack('<I4s', len(blob), b'BIN\0') + blob)
    print('Граней:', len(faces), 'вершин:', len(used), 'МБ:', round((len(blob) + len(text)) / 1e6, 1))
