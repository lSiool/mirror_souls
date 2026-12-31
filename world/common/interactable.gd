class_name Interactable
extends Area3D
## Объект, с которым игрок взаимодействует кнопкой `interact`: сундук, осколок, зеркало.

const LAYER_INTERACTABLE := 1 << 3
const LAYER_PLAYER := 1 << 1

@export var prompt := "Взаимодействовать"

## Побочное действие (рассмотреть хижину): не перебивает разговор и находку рядом, до него листают (PlayerReach.flip).
@export var aside := false

var enabled := true


func _ready() -> void:
	collision_layer = LAYER_INTERACTABLE
	collision_mask = LAYER_PLAYER
	monitorable = false
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func interact(_player: Player) -> void:
	pass


## Где сам объект для выбора ближайшего (PlayerReach): у жителя, который ходит, — он сам.
func reach_point() -> Vector3:
	return global_position


func _on_body_entered(body: Node3D) -> void:
	if body is Player:
		body.add_interactable(self)


func _on_body_exited(body: Node3D) -> void:
	if body is Player:
		body.remove_interactable(self)
