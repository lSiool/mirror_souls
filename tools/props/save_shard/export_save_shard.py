"""Осколок сохранения (§8.4): выгрузить модели из art/blender/save_shard.blend в игру — после ручной правки.

  "D:\Blender\blender.exe" -b art/blender/save_shard.blend --python tools/props/save_shard/export_save_shard.py

Берёт объекты SaveShardCrystal и SaveShardPedestal как есть (с их поворотом и масштабом). Кристаллу начало
координат ставится в центр рамки: от него считаются подъём над чашей и касание ладонью (MirrorShard).
Спереди в игре — сторона −Y Blender (вид «Front»). Затем в Godot: --import.
"""
import os

import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
OUT_DIR = os.path.join(ROOT, "assets", "props", "save_shard")


def export(name: str, file_name: str, center: bool) -> None:
	obj = bpy.data.objects.get(name)
	if obj is None or obj.type != "MESH":
		print("нет объекта", name)
		return
	mesh = obj.data.copy()
	# Поворот и масштаб — в вершины; положение в сцене не важно.
	mesh.transform(obj.matrix_world.to_3x3().to_4x4())
	if center:
		corners = [v.co for v in mesh.vertices]
		mid = Vector([(min(c[i] for c in corners) + max(c[i] for c in corners)) * 0.5 for i in range(3)])
		mesh.transform(Matrix.Translation(-mid))
	obj.name = name + "_src"
	obj.data.name = name + "_src"
	mesh.name = name
	tmp = bpy.data.objects.new(name, mesh)
	bpy.context.scene.collection.objects.link(tmp)
	bpy.ops.object.select_all(action="DESELECT")
	tmp.select_set(True)
	bpy.context.view_layer.objects.active = tmp
	path = os.path.join(OUT_DIR, file_name)
	bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_yup=True,
		export_apply=True, export_materials="EXPORT")
	print("записано:", path)


export("SaveShardCrystal", "save_shard_crystal.glb", True)
export("SaveShardPedestal", "save_shard_pedestal.glb", False)
