class_name VillageNav
extends Node3D
## Где в комнате можно ходить жителям (§8.3 «Живая деревня»): навигационное полотно Godot на своей карте.
## Собирается при загрузке из самой раскладки: земля — полосы strips, препятствия — всё, что стоит на ней в Decor,
## Geometry и Objects. Передвинули бочку в генераторе — пути обошли её сами, размечать ничего не надо.
## Жители ходят в глубине кадра, за плоскостью героя; перед прилавками путь выгибается к ней.

## Полосы земли: {"x": от–до, "z": от–до, "y": высота у левого и правого края}. Соседние — встык.
@export var strips: Array[Dictionary] = []

const CELL := 0.1
const CELL_HEIGHT := 0.125
const RADIUS := 0.3
const HEIGHT := 1.75
## Ниже этого над землёй — не препятствие (зола, порог), выше этого — проходят под ним (навес, верёвка).
const STEP := 0.25
const HEAD := 1.9
const CONTAINERS: Array[NodePath] = [^"Geometry", ^"Decor", ^"Objects", ^"AfterFire"]
## Модели с кроной или перекладиной: мешает только ствол — его радиус, м.
const TRUNKS := {
	"res://assets/props/deadtree/prop_deadtree.glb": 0.55,
	"res://assets/props/lanternpost/prop_lanternpost.glb": 0.2,
}

## Навесы: под ними стоят и ходят, мешают только четыре столба по углам — их радиус, м.
const CANOPIES := {
	"res://assets/props/village/prop_awning.glb": 0.12,
}

var map: RID
## Препятствия на полосах: прямоугольники в плане (X, Z). Для тестов и отладки.
var blocks: Array[Rect2] = []

var _region: RID
var _mesh: NavigationMesh


## Собрать полотно комнаты. Зовёт VillageLife, когда вся раскладка уже встала (FlagShown убрал лишнее).
func build(room: Node3D) -> void:
	blocks.clear()
	for path in CONTAINERS:
		var container := room.get_node_or_null(path)
		if container:
			_collect(container)
	var ground := NavigationMeshSourceGeometryData3D.new()
	var faces := PackedVector3Array()
	for strip in strips:
		var x: Vector2 = strip.x
		var z: Vector2 = strip.z
		var y: Vector2 = strip.y
		var a := Vector3(x.x, y.x, z.x)
		var b := Vector3(x.y, y.y, z.x)
		var c := Vector3(x.y, y.y, z.y)
		var d := Vector3(x.x, y.x, z.y)
		faces.append_array([a, b, c, a, c, d])
	ground.add_faces(faces, Transform3D.IDENTITY)
	for block in blocks:
		var low := block.position
		var high := block.end
		ground.add_projected_obstruction(PackedVector3Array([Vector3(low.x, 0.0, low.y), Vector3(high.x, 0.0, low.y),
			Vector3(high.x, 0.0, high.y), Vector3(low.x, 0.0, high.y)]), -10.0, 30.0, false)
	_mesh = NavigationMesh.new()
	_mesh.cell_size = CELL
	_mesh.cell_height = CELL_HEIGHT
	_mesh.agent_radius = RADIUS
	_mesh.agent_height = HEIGHT
	_mesh.agent_max_climb = STEP
	NavigationServer3D.bake_from_source_geometry_data(_mesh, ground)
	map = NavigationServer3D.map_create()
	NavigationServer3D.map_set_cell_size(map, CELL)
	NavigationServer3D.map_set_cell_height(map, CELL_HEIGHT)
	NavigationServer3D.map_set_use_async_iterations(map, false)
	NavigationServer3D.map_set_active(map, true)
	_region = NavigationServer3D.region_create()
	NavigationServer3D.region_set_use_async_iterations(_region, false)
	NavigationServer3D.region_set_map(_region, map)
	NavigationServer3D.region_set_navigation_mesh(_region, _mesh)


func _exit_tree() -> void:
	if map.is_valid():
		NavigationServer3D.free_rid(_region)
		NavigationServer3D.free_rid(map)
		map = RID()


## Карта ожила: первый кадр физики после сборки прошёл.
func is_ready() -> bool:
	return map.is_valid() and NavigationServer3D.map_get_iteration_id(map) > 0


## Земля под точкой.
func ground_at(x: float) -> float:
	for strip in strips:
		if x >= strip.x.x and x <= strip.x.y:
			return lerpf(strip.y.x, strip.y.y, inverse_lerp(strip.x.x, strip.x.y, x))
	return strips[0].y.x if x < strips[0].x.x else strips[-1].y.y


## Ближайшее место, где можно стоять.
func on_ground(at: Vector3) -> Vector3:
	var near := NavigationServer3D.map_get_closest_point(map, at)
	near.y = ground_at(near.x)
	return near


## Путь между точками и доходит ли он до конца.
func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(map, from, to, true)


func reaches(from: Vector3, to: Vector3, within := 0.6) -> bool:
	var way := path(from, to)
	var end := way[-1] if not way.is_empty() else from
	return Vector2(end.x - to.x, end.z - to.z).length() <= within


## Всё, что стоит на полосах: в плане — прямоугольник его габаритов.
func _collect(node: Node) -> void:
	# Жители, спрятанные куски и то, что удалится в конце кадра (FlagShown), — не препятствие.
	if node.is_queued_for_deletion() or node is Npc and (node as Npc).is_figure() or node is VillageLife or node is Player \
			or node is Node3D and not (node as Node3D).visible:
		return
	if TRUNKS.has(node.scene_file_path):
		var whole := AABB()
		for part: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			var box := part.global_transform * part.get_aabb()
			whole = box if whole.size == Vector3.ZERO else whole.merge(box)
		var r: float = TRUNKS[node.scene_file_path]
		var c := whole.get_center()
		_block(AABB(Vector3(c.x - r, whole.position.y, c.z - r), Vector3(r * 2.0, whole.size.y, r * 2.0)))
		return
	if CANOPIES.has(node.scene_file_path):
		var post: float = CANOPIES[node.scene_file_path]
		for part: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
			var top := part.global_transform * part.get_aabb()
			for x: float in [top.position.x, top.end.x - post * 2.0]:
				for z: float in [top.position.z, top.end.z - post * 2.0]:
					_block(AABB(Vector3(x, top.position.y, z), Vector3(post * 2.0, top.size.y, post * 2.0)))
		return
	if node is Node3D:
		var size := _bounds(node as Node3D)
		if size.size != Vector3.ZERO:
			_block((node as Node3D).global_transform * size)
	for child in node.get_children():
		_collect(child)


func _bounds(node: Node3D) -> AABB:
	if node is CSGBox3D:
		return AABB(-node.size * 0.5, node.size)
	if node is CSGCylinder3D:
		return AABB(Vector3(-node.radius, -node.height * 0.5, -node.radius), Vector3(node.radius * 2.0, node.height, node.radius * 2.0))
	if node is CSGSphere3D:
		return AABB(Vector3.ONE * -node.radius, Vector3.ONE * node.radius * 2.0)
	return (node as MeshInstance3D).get_aabb() if node is MeshInstance3D else AABB()


func _block(box: AABB) -> void:
	# Высота земли — под всем предметом: у наклонной земли (Ramp) верх габарита выше её нижнего края.
	var left := ground_at(box.position.x)
	var right := ground_at(box.end.x)
	if box.end.y < maxf(left, right) + STEP or box.position.y > minf(left, right) + HEAD:
		return
	for strip in strips:
		var plan := Rect2(strip.x.x, strip.z.x, strip.x.y - strip.x.x, strip.z.y - strip.z.x)
		var part := plan.intersection(Rect2(box.position.x, box.position.z, box.size.x, box.size.z))
		if part.has_area():
			blocks.append(part)
