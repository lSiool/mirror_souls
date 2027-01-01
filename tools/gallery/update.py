r"""Страница всех моделей — одной командой: что нового в assets, то и добавится (tools/gallery/README.md).

  python -X utf8 tools/gallery/update.py          обновить art/gallery
  python -X utf8 tools/gallery/update.py open     ещё и открыть в браузере (то же — start.bat)
"""
import functools
import http.server
import os
import subprocess
import sys
import webbrowser
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import paths

OUT, JOBS, PORT = 'art/gallery', 4, 8770
os.chdir(paths.REPO)
os.makedirs(OUT + '/add', exist_ok=True)
env = dict(os.environ, MS_AI_ROOT=str(paths.AI))
here = 'tools/gallery/'
subprocess.run([sys.executable, '-X', 'utf8', here + 'build_gallery.py'], check=True, env=env)
runs = [subprocess.Popen([str(paths.BLENDER), '-b', '--factory-startup', '--python-exit-code', '1', '--python', here + 'export_previews.py', '--', OUT, str(i), str(JOBS)],
                         stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding='utf-8', errors='replace') for i in range(JOBS)]
for r in runs:
    text = r.communicate()[0]
    print(''.join(line + '\n' for line in text.splitlines() if line.startswith('PREVIEW')), end='')
    if r.returncode:
        sys.exit('Blender не справился:\n' + text[-2000:])
subprocess.run([str(paths.COMFY / 'python_embeded' / 'python.exe'), '-I', '-X', 'utf8', here + 'pack.py', OUT], check=True)
if sys.argv[1:] == ['open']:
    class Quiet(http.server.SimpleHTTPRequestHandler):
        def log_message(self, *a):
            pass

        def end_headers(self):                       # иначе браузер держит старую модель после обновления
            self.send_header('Cache-Control', 'no-cache')
            super().end_headers()
    server = http.server.ThreadingHTTPServer(('127.0.0.1', PORT), functools.partial(Quiet, directory=OUT))
    print(f'Страница: http://127.0.0.1:{PORT}  — закрыть это окно, когда закончишь')
    webbrowser.open(f'http://127.0.0.1:{PORT}')
    server.serve_forever()
