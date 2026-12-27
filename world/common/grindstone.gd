class_name Grindstone
extends Node3D
## Точило кузнеца (assets/props/smith/prop_smith_grindstone.glb, tools/props/smith/build_grindstone.py): колесо с кривошипом,
## тяга и педаль связаны — задан поворот колеса, остальное встаёт само. Крутит тот, кто за ним работает (NpcModel, по группе grindstone).
## Искры — только пока клинок (blade) касается крутящегося камня: точка касания считается каждый кадр по самому клинку.

## Медленнее этого (рад/с) камень искры не высекает.
const SPARK_SPIN := 2.0
## Клинок у камня: до поверхности не больше, м.
const TOUCH := 0.012
## Полширины камня, м.
const HALF_WIDTH := 0.056

## Поворот колеса, рад: 0 — палец кривошипа внизу, педаль нажата.
@export var turn := 0.0:
	set(value):
		turn = value
		_pose()

## Клинок, который точат, — узел с началом в точке хвата; null — за точилом никто не точит.
var blade: Node3D:
	set(value):
		if value != blade:
			blade = value
			_edge = _edge_of(blade) if blade else PackedVector3Array()
## Скорость колеса, рад/с; касается ли клинок; где по клинку: 0 — у рукояти, 1 — у острия.
var spin := 0.0
var touching := false
var touch_at := 0.0
var sparks: GrindSparks
var sound: GrindSound

## Край клинка: точки по обеим сторонам, в пространстве его узла.
var _edge := PackedVector3Array()
var _was := 0.0
var _radius := 0.0
var _wheel: Node3D
var _rod: Node3D
var _treadle: Node3D
## Ось колеса, петля педали (плоскость XY модели), плечо кривошипа, длины тяги и педали.
var _axis: Vector2
var _hinge: Vector2
var _crank := 0.0
var _rod_length := 0.0
var _arm := 0.0


func _ready() -> void:
	add_to_group(&"grindstone")
	_wheel = get_node(^"Wheel")
	_rod = get_node(^"Rod")
	_treadle = get_node(^"Treadle")
	_axis = Vector2(_wheel.position.x, _wheel.position.y)
	_hinge = Vector2(_treadle.position.x, _treadle.position.y)
	_crank = _axis.y - _rod.position.y
	_arm = _axis.x - _hinge.x
	_rod_length = _rod.position.y - _hinge.y
	for part: MeshInstance3D in _wheel.find_children("*", "MeshInstance3D", true, false) + [_wheel]:
		_radius = maxf(_radius, part.get_aabb().size.y / 2.0)
	sparks = GrindSparks.new()
	add_child(sparks)
	sound = GrindSound.new()
	sound.stone = self
	add_child(sound)
	_was = turn
	_pose()


## После NpcModel: клинок и колесо в этом кадре уже на своих местах.
func _process(delta: float) -> void:
	var step := turn - _was
	_was = turn
	# клип по кругу возвращает поворот к началу — это не скорость
	spin = lerpf(spin, step / maxf(delta, 0.001) if absf(step) < 1.0 else spin, minf(delta * 20.0, 1.0))
	_find_touch()
	sparks.lit = touching and spin > SPARK_SPIN


## Самая глубокая точка края клинка в камне; искры — на поверхности камня под ней, по ходу камня.
func _find_touch() -> void:
	touching = false
	if blade == null or not blade.is_inside_tree():
		return
	var to := global_transform.affine_inverse() * blade.global_transform
	var best := _radius + TOUCH
	var at := Vector3.ZERO
	for point in _edge:
		var here := to * point - Vector3(_axis.x, _axis.y, 0.0)
		var away := Vector2(here.x, here.y).length()
		if absf(here.z) <= HALF_WIDTH and away < best:
			best = away
			at = here
			touch_at = point.length()
			touching = true
	if not touching:
		return
	touch_at /= _edge[-1].length()
	var out := Vector2(at.x, at.y).normalized()
	var way := Vector3(out.y, -out.x, 0.0)
	sparks.transform = Transform3D(Basis(way, Vector3(out.x, out.y, 0.0), way.cross(Vector3(out.x, out.y, 0.0))),
			Vector3(_axis.x + out.x * _radius, _axis.y + out.y * _radius, at.z))


## Край клинка из его сетки: по длине — 40 мест, в каждом две крайние точки; дальняя от хвата — последней.
func _edge_of(node: Node3D) -> PackedVector3Array:
	var points := PackedVector3Array()
	for part: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		var local := part.transform
		var up := part.get_parent() as Node3D
		while up and up != node:
			local = up.transform * local
			up = up.get_parent() as Node3D
		for i in part.mesh.get_surface_count():
			for point: Vector3 in part.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				points.append(local * point)
	var tip := Vector3.ZERO
	for point in points:
		if point.length_squared() > tip.length_squared():
			tip = point
	var along := tip.normalized()
	# ширина клинка — без гарды: она шире
	var side := Vector3.ZERO
	for point in points:
		var off := point - along * point.dot(along)
		if point.dot(along) > tip.length() * 0.4 and off.length_squared() > side.length_squared():
			side = off
	side = side.normalized()
	var ends := {}
	for point in points:
		var far := point.dot(along)
		if far <= 0.0:
			continue
		var pair: Array = ends.get_or_add(mini(int(far / tip.length() * 40.0), 39), [point, point])
		if point.dot(side) < (pair[0] as Vector3).dot(side):
			pair[0] = point
		if point.dot(side) > (pair[1] as Vector3).dot(side):
			pair[1] = point
	var edge := PackedVector3Array()
	for pair: Array in ends.values():
		edge.append_array([pair[0], pair[1]])
	edge.append(tip)
	return edge


## Конец тяги на педали: пересечение кругов педали (от петли) и тяги (от пальца кривошипа), нижнее.
func _pose() -> void:
	if _wheel == null:
		return
	var pin := _axis - Vector2(sin(turn), cos(turn)) * _crank
	var way := pin - _hinge
	var along := (_arm * _arm - _rod_length * _rod_length + way.length_squared()) / (2.0 * way.length())
	var ahead := way.normalized()
	var foot := _hinge + ahead * along + Vector2(ahead.y, -ahead.x) * sqrt(maxf(_arm * _arm - along * along, 0.0))
	_wheel.rotation.z = -turn
	_treadle.rotation.z = (foot - _hinge).angle()
	_rod.position.x = pin.x
	_rod.position.y = pin.y
	_rod.rotation.z = (pin - foot).angle() - PI / 2.0
