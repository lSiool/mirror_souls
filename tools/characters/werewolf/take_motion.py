r"""Движение из video2rig — на рабочий риг оборотня (рост 1): дальше paws.py, пасть и сборка.

  "$MS_BLENDER" -b --factory-startup --python tools/characters/werewolf/take_motion.py -- <motion.npz> <выход.blend> [кадров/с=24]

Съёмочная сцена — wolf_stand.blend из start_scene(): тот же риг ростом 2 м. Повороты переносятся как есть, путь таза — вполовину.
"""
import pathlib
import subprocess
import sys

import bpy

ROOT = pathlib.Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools'))
import paths  # noqa: E402

TALL = 2.0


def main():
    motion, out, *more = sys.argv[sys.argv.index('--') + 1:]
    fps = int(more[0]) if more else 24
    kit = pathlib.Path(paths.AI) / 'video2rig'
    scene = pathlib.Path(motion).resolve().parents[1]
    scene = scene / f'{scene.name}.blend'
    raw = pathlib.Path(out).with_suffix('.raw.blend')
    bpy.ops.wm.open_mainfile(filepath=str(scene))
    bpy.context.scene.render.fps = fps
    bpy.context.scene.frame_start = 1
    bpy.ops.wm.save_as_mainfile(filepath=str(raw))
    subprocess.run([bpy.app.binary_path, str(raw), '-b', '--python', str(kit / 'blender/import_motion.py'), '--',
                    '--motion', motion, '--armature', 'Werewolf_Rig', '--save', str(raw)], check=True, stdout=subprocess.DEVNULL)
    bpy.ops.wm.open_mainfile(filepath=str(raw))
    sc, rig = bpy.context.scene, bpy.data.objects['Werewolf_Rig']
    pose = []
    end = int(round(rig.animation_data.action.frame_range[1]))
    for f in range(1, end + 1):
        sc.frame_set(f)
        pose.append({b.name: (b.matrix_basis.to_quaternion(), b.location / TALL) for b in rig.pose.bones})
    bpy.ops.wm.open_mainfile(filepath=str(ROOT / 'art/blender/werewolf2.blend'))
    sc, rig = bpy.context.scene, bpy.data.objects['Werewolf_Rig']
    sc.render.fps, sc.frame_start, sc.frame_end = fps, 1, len(pose)
    rig.animation_data_clear()
    last = {}
    for f, p in enumerate(pose, 1):
        for n, (q, at) in p.items():
            b = rig.pose.bones[n]
            b.rotation_mode = 'QUATERNION'
            if n in last and last[n].dot(q) < 0:
                q.negate()
            last[n] = q
            b.rotation_quaternion = q
            b.keyframe_insert('rotation_quaternion', frame=f)
            if not b.parent:
                b.location = at
                b.keyframe_insert('location', frame=f)
    bpy.ops.wm.save_as_mainfile(filepath=out)
    for junk in raw.parent.glob(raw.name + "*"):
        junk.unlink()
    print('ДВИЖЕНИЕ', pathlib.Path(motion).stem, len(pose), 'кадров,', round(len(pose) / fps, 2), 'с')


main()
