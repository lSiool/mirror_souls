"""Видео с человеком → клип на скелете SOMA (.fbx): RGB MoCap + NVIDIA GEM-X без окна программы.

  python tools/characters/mocap_video.py <видео> <имя> [начало конец]      секунды, до 60 с за раз
  python tools/characters/mocap_video.py --export <имя>                     только выгрузить готовое ещё раз

Как снимать — docs/ANIMATION_PIPELINE.md. Снятое и разобранное — $MS_AI_ROOT/mocap/<имя>/ (видео, поза, время и видеопамять в
run.json), клип — assets/characters/anims/mocap/<имя>.fbx (не в git). Дальше: импорт Godot → python tools/characters/setup_soma.py
"SourceAnimation/Skeleton3D" → импорт ещё раз → витрина character_gallery.tscn, клипы Mc_<имя>.

Программу могли перенести с другого диска: окружение GEM-X помнит старый путь к Python — он поправляется сам (pyvenv.cfg).
"""
import json
import os
import subprocess
import sys
import threading
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from paths import AI, REPO  # noqa: E402

TOOL = AI / 'RGBMocap'
SEEN = 0.9                                   # меньше — предупредить: снять иначе (свет, фон, расстояние)
CLIPS = REPO / 'assets' / 'characters' / 'anims' / 'mocap'


def moved() -> None:
    """Путь к базовому Python в окружениях GEM-X — здешний."""
    base = TOOL / 'runtime_exmr'
    for cfg in (TOOL / 'runtime_gemx').glob('*/pyvenv.cfg'):
        text = cfg.read_text(encoding='utf-8')
        home = next(line.partition('=')[2].strip() for line in text.splitlines() if line.startswith('home'))
        if Path(home) != base:
            cfg.with_suffix('.cfg.bak').write_text(text, encoding='utf-8')
            cfg.write_text(text.replace(str(Path(home).parent), str(TOOL)), encoding='utf-8')
            print(f'окружение {cfg.parent.name}: путь {home} -> {base}')


class Memory(threading.Thread):
    """Пик занятой видеопамяти, ГБ (вместе с тем, что занято другими программами)."""
    peak = 0.0
    on = True

    def run(self) -> None:
        while self.on:
            out = subprocess.run(['nvidia-smi', '--query-gpu=memory.used', '--format=csv,noheader,nounits'], capture_output=True, text=True).stdout
            if out.strip():
                self.peak = max(self.peak, float(out.split()[0]) / 1024)
            time.sleep(1.0)


def reconstruct(root: Path, video: Path, start: float, end: float) -> Path:
    from mocap.gemx_runtime import command
    root.mkdir(parents=True, exist_ok=True)
    request = root / 'request.json'
    request.write_text(json.dumps({'version': 1, 'root': str(root), 'video': str(video), 'start': start, 'end': end}), encoding='utf-8')
    memory = Memory(daemon=True)
    memory.start()
    began = time.time()
    done, last = None, ''
    with (root / 'gemx.log').open('w', encoding='utf-8') as log:
        run = subprocess.Popen(command('gemx_reconstruct', ['--request', str(request)]), cwd=TOOL, stdout=subprocess.PIPE,
                               stderr=subprocess.STDOUT, text=True, encoding='utf-8', errors='replace')
        for line in run.stdout:
            log.write(line)
            if not line.startswith('@@MOCAP@@'):
                continue
            event = json.loads(line[len('@@MOCAP@@'):])
            if event.get('type') == 'gemx_ready':
                done = Path(event['project'])
            message = event.get('message', '')
            if message and message != last:
                last = message
                print(f'{time.time() - began:6.0f} с  {message}', flush=True)
        run.wait()
    memory.on = False
    if run.returncode or done is None:
        sys.exit(f'GEM-X не справился (код {run.returncode}), журнал — {root / "gemx.log"}')
    took = {'video': str(video), 'start': start, 'end': end, 'seconds': round(time.time() - began), 'peak_vram_gb': round(memory.peak, 1),
            'seen': round(seen(done), 2), 'project': str(done)}
    (root / 'run.json').write_text(json.dumps(took, ensure_ascii=False, indent=1), encoding='utf-8')
    print(f'ГОТОВО: {end - start:.1f} с видео за {took["seconds"]} с, видеопамять до {took["peak_vram_gb"]} ГБ')
    if took['seen'] < SEEN:
        print(f'ВНИМАНИЕ: человек найден только в {took["seen"]:.0%} кадров, в остальных рамка угадана — поза там ненадёжна')
    return done


def seen(project: Path) -> float:
    """Доля кадров, где программа сама нашла человека (в остальных рамка — по соседним кадрам)."""
    import numpy as np
    boxes = project / 'gemx_face_boxes.npz'
    return float(np.load(boxes)['observed'].mean()) if boxes.is_file() else 0.0


def export(project: Path, name: str) -> None:
    from mocap.gemx_skeleton_export import write
    from mocap.motion_tools import selected_export
    CLIPS.mkdir(parents=True, exist_ok=True)
    out = CLIPS / f'{name}.fbx'
    out.unlink(missing_ok=True)
    write(out, {'project': str(project), 'kind': 'initial'}, selected_export(project.resolve(), 'initial'), {out.resolve()}, 'fbx', lambda *a: None)()
    print('клип', out)


if __name__ == '__main__':
    python = TOOL / 'runtime' / 'python.exe'
    if Path(sys.executable).resolve() != python.resolve():
        # Модули программы живут в её Python.
        moved()
        sys.exit(subprocess.run([str(python), '-X', 'utf8', __file__, *sys.argv[1:]], env={**os.environ, 'PYTHONIOENCODING': 'utf-8'}).returncode)
    sys.path.insert(0, str(TOOL))
    args = sys.argv[1:]
    if args[0] == '--export':
        name = args[1]
        ready = Path(json.loads((AI / 'mocap' / name / 'run.json').read_text(encoding='utf-8'))['project'])
    else:
        from mocap.video import probe
        source, name = Path(args[0]).resolve(), args[1]
        first, last = (float(args[2]), float(args[3])) if len(args) > 3 else (0.0, min(probe(source)['duration'], 60.0))
        ready = reconstruct(AI / 'mocap' / name, source, first, last)
    export(ready, name)
