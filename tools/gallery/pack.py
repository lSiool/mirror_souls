r"""Папка страницы «Модели»: index.html, models.json с размерами и весом, копии и снимки уже лежат (export_previews.py).

  <python ComfyUI> -I -X utf8 tools/gallery/pack.py <папка>
"""
import json
import os
import shutil
import sys

from PIL import Image

out = sys.argv[1]
data = json.load(open('tools/gallery/models.json', encoding='utf-8'))
for m in data['models']:
    info = json.load(open(f"{out}/t/{m['id']}.json"))
    metres = m['file'].startswith('assets/props/village/')
    w, d, h = info['size']
    m.update(faces=info['faces'], bytes=os.path.getsize(f"{out}/m/{m['id']}.glb"), size=[w, h, d] if metres else None)
    for k in ('file', 'goal', 'hide', 'turn'):
        m.pop(k, None)
    if m['id'].startswith('herbalist') and os.path.exists(f'{out}/herbalist_rig.mp4'):
        m['clip'] = 'herbalist_rig.mp4'
COLS, SIDE = 12, 240                              # миниатюры — одной картинкой: cell — номер клетки
ids = [m['id'] for m in data['models']]
sheet = Image.new('RGBA', (COLS * SIDE, -(-len(ids) // COLS) * SIDE))
for i, m in enumerate(data['models']):
    m['cell'] = i
    sheet.paste(Image.open(f"{out}/t/{m['id']}.webp").convert('RGBA').resize((SIDE, SIDE), Image.LANCZOS), (i % COLS * SIDE, i // COLS * SIDE))
sheet.save(f'{out}/thumbs.webp', quality=80)
data['rows'] = -(-len(ids) // COLS)
with open(f'{out}/models.json', 'w', encoding='utf-8', newline='\n') as f:
    f.write('{"rows":' + str(data['rows']) + ',"places":[\n' + ',\n'.join(json.dumps(p, ensure_ascii=False) for p in data['places']) + '\n],"models":[\n' + ',\n'.join(json.dumps(m, ensure_ascii=False) for m in data['models']) + '\n]}\n')
shutil.copyfile('tools/gallery/index.html', f'{out}/index.html')
print(len(data['models']), 'моделей,', round(sum(m['bytes'] for m in data['models']) / 2 ** 20), 'МБ')
