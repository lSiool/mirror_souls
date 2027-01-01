class_name CryptGate
extends Node3D
## Решётка склепа (§8.13): две створки и замок на цепи у модели рядом (узлы GateL, GateR, Lock — tools/props/village/crypt_inside.py).
## Закрыта, пока герой не спустился в первый раз; отпер — замок падает, створки расходятся и остаются открытыми.

## Модель склепа со створками.
@export var model_path: NodePath
## Дверь, которую закрывает решётка: куда она ведёт и заперта ли.
@export var door_path: NodePath
## Насколько створка отходит наружу, радианы.
@export var swing := 1.75

const TIME := 0.9

var _opened := false


func _ready() -> void:
	var door := get_node(door_path) as RoomDoor
	if GameState.visited_rooms.has(door.target_room):
		_pose(1.0)
		return
	Events.door_used.connect(func(used: RoomDoor) -> void:
		if used == door:
			open())


func is_open() -> bool:
	return _opened


func open() -> void:
	if _opened:
		return
	_opened = true
	create_tween().tween_method(_pose, 0.0, 1.0, TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _pose(k: float) -> void:
	_opened = true
	var model := get_node(model_path)
	(model.find_child("Lock") as Node3D).visible = false
	(model.find_child("GateL") as Node3D).rotation.y = -swing * k
	(model.find_child("GateR") as Node3D).rotation.y = swing * k
