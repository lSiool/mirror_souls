class_name StepUp
extends RefCounted
## Низкий выступ на пути (§3): мостки, порог, ступень. Герой поднимается на него сам, не теряя хода, — шагом, бегом и
## в кувырке. Капсула с круглым низом въезжает только на 0,1 м, поэтому выступ повыше был для неё стеной.
## Выше HEIGHT — уже уступ: прыжок и подтягивание (LedgeProbe). Столько же берут враги (Dummy.climb_height).

const HEIGHT := 0.5
## Ниже — капсула въезжает сама.
const LOW := 0.08
const MIN_SPEED := 0.3
## За сколько секунд до края герой начинает подниматься: на бегу раньше, чтобы не дёргался вверх.
const AHEAD := 0.08
## Насколько за край встать и сколько до края ступни уже должны быть наверху.
const OVER := 0.05
const CLEAR := 0.2

var _active := false
var _dir := 1.0
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _at := Vector3.ZERO


## Шаг вместо move_and_slide: true — герой сейчас поднимается и уже сдвинут.
func move(body: CharacterBody3D, delta: float) -> bool:
	if _active and (body.velocity.x * _dir < MIN_SPEED or body.velocity.y > 0.5 or body.global_position.distance_to(_at) > 0.05):
		_active = false         # передумал, прыгнул или его перенесли
		return false
	if not _active and not _find(body):
		return false
	var x := body.global_position.x + body.velocity.x * delta
	var way := (x - _from.x) / (_to.x - _from.x)
	var up := (x - _from.x) * _dir / maxf(absf(_to.x - _from.x) - OVER - CLEAR, 0.05)
	_at = Vector3(x, lerpf(_from.y, _to.y, smoothstep(0.0, 1.0, up)), 0.0)
	body.global_position = _at
	body.velocity.y = 0.0
	_active = way < 1.0
	return true


func stop() -> void:
	_active = false


func _find(body: CharacterBody3D) -> bool:
	if not body.is_on_floor() or absf(body.velocity.x) < MIN_SPEED or body.velocity.y > 0.5:
		return false
	_dir = signf(body.velocity.x)
	var here := body.global_transform
	var hit := KinematicCollision3D.new()
	if not body.test_move(here.translated(Vector3(0.0, 0.02, 0.0)), Vector3(_dir * (absf(body.velocity.x) * AHEAD + 0.02), 0.0, 0.0), hit):
		return false
	if hit.get_collider() is CharacterBody3D or LedgeProbe._special(hit.get_collider()):
		return false
	# Верх выступа: луч вниз сразу за краем. Плоский — ступень, наклонный — скат, у него свои правила.
	var edge := hit.get_position().x
	var feet := body.global_position
	var beyond := edge + _dir * 0.06
	var top := LedgeProbe._ray(body.get_world_3d().direct_space_state, Vector3(beyond, feet.y + HEIGHT + 0.1, 0.0),
		Vector3(beyond, feet.y + LOW, 0.0), [body.get_rid()] as Array[RID])
	if top.is_empty() or top.normal.y < 0.85:
		return false
	var rise: float = top.position.y - feet.y
	if rise < LOW or rise > HEIGHT:
		return false
	# Над головой и наверху должно быть свободно.
	_from = feet
	_to = Vector3(edge + _dir * OVER, top.position.y + 0.005, 0.0)
	var lift := Vector3(0.0, rise + 0.02, 0.0)
	if body.test_move(here, lift) or body.test_move(here.translated(lift), Vector3(_to.x - feet.x, 0.0, 0.0)):
		return false
	_at = feet
	return true
