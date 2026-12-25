class_name ArenaWalls
extends Node3D
## Туманные стены по краям места боя: встают (close), растворяются (lower), а героя, оказавшегося
## за стеной, пока она стоит, туман сразу переносит внутрь. Общая часть арены босса (BossArena)
## и комнаты-западни (TrapRoom, §8.14). Узел стоит на полу; стены — на left_x и right_x (мир).

## Куда туман ставит героя — на столько внутрь от стены.
const PULL_IN := 1.0
const PULL_TINT := Color(0.55, 0.5, 0.85)

var left_x := -12.0
var right_x := 12.0
var height := 8.0
## Цвет стен — по боссу или месту.
var tint := FogGate.TINT
var bright := FogGate.BRIGHT

var gates: Array[FogGate] = []
var closed := false


func is_closed() -> bool:
	return not gates.is_empty() and gates[0].is_up()


## Поставить стены. Повторный вызов ничего не делает: стены ставятся один раз.
func close() -> void:
	if not gates.is_empty():
		return
	for x in [left_x, right_x]:
		var gate := FogGate.new()
		gate.height = height
		gate.tint = tint
		gate.bright = bright
		gate.inward = 1.0 if x == left_x else -1.0
		add_child(gate)
		gate.global_position = Vector3(x, global_position.y, 0.0)
		gate.rise()
		gates.append(gate)
	closed = true


func lower() -> void:
	closed = false
	for gate in gates:
		if is_instance_valid(gate):
			gate.dissolve()


func flare() -> void:
	for gate in gates:
		gate.flare()


## За стеной: туман переносит внутрь. sparks_to — куда сыпать искры (комната).
func pull_inside(hero: Player, sparks_to: Node) -> void:
	var x := hero.global_position.x
	if x >= left_x and x <= right_x:
		return
	var inside := left_x + PULL_IN if x < left_x else right_x - PULL_IN
	hero.teleport(Vector3(inside, hero.global_position.y, 0.0))
	HitSpark.spawn(sparks_to, hero.global_position + Vector3(0.0, 1.0, 0.3), PULL_TINT, 18)
