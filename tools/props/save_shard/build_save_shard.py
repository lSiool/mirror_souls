"""Осколок сохранения (§8.4) в Blender: кристалл строится здесь, пьедестал берётся из TRELLIS.2 + Hi3D.

  "D:\\Blender\\blender.exe" -b --python tools/props/save_shard/build_save_shard.py -- [пьедестал.glb] [--force]

Готовый art/blender/save_shard.blend без --force не перезаписывается: кристалл в нём могли поправить руками.
Правку из .blend в игру выгружает export_save_shard.py.

Пишет:
  assets/props/save_shard/save_shard_crystal.glb   — кристалл: начало координат в центре, Y вверх, лицом к камере игры (+Z)
  assets/props/save_shard/save_shard_pedestal.glb  — пьедестал (если дан .glb): основание на нуле, по центру, в метрах
  art/blender/save_shard.blend                     — обе модели рядом, как в игре (кристалл парит)

Кристалл — кусок толстого стекла: плоские грани, фаски по бокам, контур обведён с концепта (art/concepts/save_shard/). Трещины не в сетке: их рисует шейдер в игре (save_shard_crystal.gdshader).
Повторный запуск с тем же пьедесталом даёт тот же результат.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
OUT_DIR = os.path.join(ROOT, "assets", "props", "save_shard")
BLEND = os.path.join(ROOT, "art", "blender", "save_shard.blend")

# Размеры, м. По концепту: кристалл ~0,95, чаша-пень ~0,7 до края, куча костей ~1,2 в ширину.
CRYSTAL_HEIGHT = 0.95
PEDESTAL_WIDTH = 1.25  # вместе с костями вокруг пня
# Глубина пьедестала сжата: сбоку её не видно, а кости спереди не лезут под ноги герою у осколка.
PEDESTAL_DEPTH_SCALE = 0.75

# Кристалл — кусок толстого стекла (art/concepts/save_shard/save_shard_crystal_ref.jpg): грань спереди и сзади
# плоская, рёбра только по бокам — узкая фаска, стенка, фаска. Контур угловатый, обведён по картинке
# (пиксели 247×570, наклон вправо уже в контуре): длинный прямой левый край, справа сверху — разбитая вершина
# с зубцом, низ — ромб; к нижнему острию фаски сходятся, и оно объёмное, как у ромба-кристалла.
# Третье число — ширина фаски у вершины, м.
CRYSTAL_OUTLINE = [
	(200, 20, 0.035), (209, 100, 0.02), (213, 160, 0.02), (247, 170, 0.012), (211, 204, 0.02), (232, 252, 0.02),
	(224, 345, 0.024), (80, 560, 0.085), (5, 392, 0.024), (92, 178, 0.02),
]
CRYSTAL_HALF_THICK = 0.05   # от середины до плоскости грани
CRYSTAL_WALL = 0.028        # половина высоты боковой стенки между фасками


def _outline() -> tuple[list[Vector], list[float]]:
	ys = [p[1] for p in CRYSTAL_OUTLINE]
	xs = [p[0] for p in CRYSTAL_OUTLINE]
	k = CRYSTAL_HEIGHT / (max(ys) - min(ys))
	cx, cy = (min(xs) + max(xs)) * 0.5, (min(ys) + max(ys)) * 0.5
	return [Vector(((x - cx) * k, 0.0, (cy - y) * k)) for x, y, _w in CRYSTAL_OUTLINE], [w for _x, _y, w in CRYSTAL_OUTLINE]


def _inset(points: list[Vector], widths: list[float]) -> list[Vector]:
	# Знак площади — в какую сторону «внутрь».
	area = sum(points[i].x * points[(i + 1) % len(points)].z - points[(i + 1) % len(points)].x * points[i].z
		for i in range(len(points)))
	turn = 1.0 if area > 0.0 else -1.0
	result = []
	for i, p in enumerate(points):
		a, b = points[i - 1], points[(i + 1) % len(points)]
		n1 = Vector((-(p.z - a.z), 0.0, p.x - a.x)).normalized() * turn
		n2 = Vector((-(b.z - p.z), 0.0, b.x - p.x)).normalized() * turn
		bis = (n1 + n2)
		if bis.length < 1e-6:
			bis = n1
		bis.normalize()
		# Острый угол даёт длинный «ус» — ограничиваем.
		length = min(widths[i] / max(bis.dot(n1), 0.2), widths[i] * 2.5)
		result.append(p + bis * length)
	return result


def build_crystal() -> bpy.types.Object:
	rim, widths = _outline()
	inner = _inset(rim, widths)
	count = len(rim)
	bm = bmesh.new()
	walls = [[bm.verts.new(p + Vector((0.0, side * CRYSTAL_WALL, 0.0))) for p in rim] for side in (-1.0, 1.0)]
	for i in range(count):
		j = (i + 1) % count
		bm.faces.new((walls[0][i], walls[0][j], walls[1][j], walls[1][i]))
	for side, wall in zip((-1.0, 1.0), walls):
		face_v = [bm.verts.new(p + Vector((0.0, side * CRYSTAL_HALF_THICK, 0.0))) for p in inner]
		for i in range(count):
			j = (i + 1) % count
			bm.faces.new((wall[i], wall[j], face_v[j], face_v[i]))
		bm.faces.new(face_v)
	bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
	mesh = bpy.data.meshes.new("SaveShardCrystal")
	bm.to_mesh(mesh)
	bm.free()
	crystal = bpy.data.objects.new("SaveShardCrystal", mesh)
	bpy.context.scene.collection.objects.link(crystal)
	# Начало координат — в центр рамки.
	corners = [v.co for v in mesh.vertices]
	center = Vector([(min(c[i] for c in corners) + max(c[i] for c in corners)) * 0.5 for i in range(3)])
	mesh.transform(Matrix.Translation(-center))
	for poly in mesh.polygons:
		poly.use_smooth = False
	mat = bpy.data.materials.new("SaveShardGlass")
	mat.diffuse_color = (0.78, 0.86, 0.92, 1.0)
	mat.metallic = 0.1
	mat.roughness = 0.15
	mesh.materials.append(mat)
	bpy.context.view_layer.objects.active = crystal
	crystal.select_set(True)
	bpy.ops.object.mode_set(mode="EDIT")
	bpy.ops.mesh.select_all(action="SELECT")
	bpy.ops.uv.smart_project(angle_limit=math.radians(40.0), island_margin=0.02)
	bpy.ops.object.mode_set(mode="OBJECT")
	return crystal


def load_pedestal(path: str) -> bpy.types.Object:
	before = set(bpy.data.objects)
	bpy.ops.import_scene.gltf(filepath=path)
	meshes = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
	for o in bpy.data.objects:
		if o not in before and o.type != "MESH":
			o.select_set(False)
	bpy.ops.object.select_all(action="DESELECT")
	for o in meshes:
		o.select_set(True)
	bpy.context.view_layer.objects.active = meshes[0]
	if len(meshes) > 1:
		bpy.ops.object.join()
	ped = bpy.context.view_layer.objects.active
	ped.parent = None
	bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
	for o in list(bpy.data.objects):
		if o not in before and o != ped:
			bpy.data.objects.remove(o)
	ped.name = "SaveShardPedestal"
	ped.data.name = "SaveShardPedestal"
	corners = [ped.matrix_world @ v.co for v in ped.data.vertices]
	lo = Vector([min(c[i] for c in corners) for i in range(3)])
	hi = Vector([max(c[i] for c in corners) for i in range(3)])
	k = PEDESTAL_WIDTH / (hi.x - lo.x)
	ped.data.transform(Matrix.Diagonal((k, k * PEDESTAL_DEPTH_SCALE, k, 1.0))
		@ Matrix.Translation(Vector((-(lo.x + hi.x) * 0.5, -(lo.y + hi.y) * 0.5, -lo.z))))
	print("пьедестал: высота %.3f" % ((hi.z - lo.z) * k))
	return ped


def export(obj: bpy.types.Object, path: str) -> None:
	bpy.ops.object.select_all(action="DESELECT")
	obj.select_set(True)
	bpy.context.view_layer.objects.active = obj
	saved = obj.location.copy()
	obj.location = (0.0, 0.0, 0.0)
	bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB", export_yup=True,
		export_apply=True, export_materials="EXPORT")
	obj.location = saved
	print("записано:", path)


def main() -> None:
	argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
	force = "--force" in argv
	argv = [a for a in argv if a != "--force"]
	if os.path.exists(BLEND) and not force:
		print("ОСТАНОВЛЕНО: %s уже есть, в нём могли править руками. Заново — с --force; "
			"выгрузить правку в игру — export_save_shard.py" % BLEND)
		return
	bpy.ops.wm.read_factory_settings(use_empty=True)
	os.makedirs(OUT_DIR, exist_ok=True)
	crystal = build_crystal()
	export(crystal, os.path.join(OUT_DIR, "save_shard_crystal.glb"))
	if argv:
		ped = load_pedestal(argv[0])
		export(ped, os.path.join(OUT_DIR, "save_shard_pedestal.glb"))
		crystal.location = (0.06, 0.0, 1.22)  # MirrorShard.CRYSTAL_HOVER
	os.makedirs(os.path.dirname(BLEND), exist_ok=True)
	bpy.ops.wm.save_as_mainfile(filepath=BLEND)
	print("записано:", BLEND)


main()
