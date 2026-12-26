class_name Grindstone
extends Node3D
## Точило кузнеца (assets/props/smith/prop_smith_grindstone.glb, tools/props/smith/build_grindstone.py): колесо с кривошипом,
## тяга и педаль связаны — задан поворот колеса, остальное встаёт само. Крутит тот, кто за ним работает (NpcModel, по группе grindstone).

## Поворот колеса, рад: 0 — палец кривошипа внизу, педаль нажата.
@export var turn := 0.0:
	set(value):
		turn = value
		_pose()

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
	_pose()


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
