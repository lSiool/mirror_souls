class_name SayLine
extends Area3D
## Реплика героя, когда он входит в зону: один раз за заход в комнату и только пока
## не стоит until_flag; с unarmed_only — только безоружному (на выходе из хижины и в доме с крысами, §8.9).

const LAYER_PLAYER := 1 << 1

@export_multiline var text := ""
## Когда этот флаг поставлен, реплика больше не звучит. Пусто — звучит всегда.
@export var until_flag: StringName
## Звучит, только пока у героя нет никакого оружия: ополченец с мечом её не услышит.
@export var unarmed_only := false
## Флаг, который реплика ставит: герой увидел и понял (пустой столб казни, §8.13). Пусто — не ставит.
@export var sets_flag: StringName
@export var size := Vector3(3.0, 3.0, 3.0)

var _said := false


func _ready() -> void:
	collision_layer = 0
	collision_mask = LAYER_PLAYER
	monitorable = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y * 0.5
	add_child(shape)
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node3D) -> void:
	if _said or not body is Player:
		return
	if until_flag != &"" and GameState.has_flag(until_flag):
		return
	if unarmed_only and (body as Player).weapon != null:
		return
	_said = true
	Events.message.emit(text)
	if sets_flag != &"":
		GameState.set_flag(sets_flag)
