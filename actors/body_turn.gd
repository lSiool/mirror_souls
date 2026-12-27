class_name BodyTurn
extends RefCounted
## Плавный разворот вида (§6): тело поворачивается лицом к камере, а не перещёлкивается за кадр.
## Логика о нём не знает: `facing` меняется сразу, зона удара всё это время стоит по `facing`.

## За сколько секунд доворачивается герой. Управление не ждёт: бежит и бьёт он сразу.
static var hero_time := 0.15
## За сколько доворачивается враг, если повернулся без своей паузы (начало удара, отброс).
const FOE_TIME := 0.12

var _visual: Node3D
var _hitbox: Node3D
var _hitbox_rest: Transform3D
## 0 — вид смотрит вправо, 1 — влево; −1 — ещё не ставили.
var _share := -1.0
## Разворот своим клипом (Кузнец): на сколько вид уже повёрнут сверх `facing`; клип сбили — остаток доворачивается.
var _extra := 0.0
var _by_clip := false


func _init(visual: Node3D, hitbox: Node3D) -> void:
	_visual = visual
	_hitbox = hitbox
	_hitbox_rest = hitbox.transform


## Каждый такт физики. `time` 0 — сразу. `lead` — доля разворота, который враг ещё только делает (`turn_time`); −1 — не делает.
func update(facing: float, time: float, delta: float, lead := -1.0) -> void:
	if _share < 0.0:
		snap(facing)
		return
	var goal := 0.0 if facing > 0.0 else 1.0
	if lead >= 0.0:
		goal = lerpf(goal, 1.0 - goal, clampf(lead, 0.0, 1.0))
	if _by_clip:
		# Клип кончился (facing уже новый) или его сбили на полпути.
		_by_clip = false
		_extra = wrapf(_visual.rotation.y + PI * goal, -PI, PI)
		_share = goal
	if _share == goal and _extra == 0.0:
		return
	if time <= 0.0:
		snap(facing)
		return
	_extra = move_toward(_extra, 0.0, PI * delta / time)
	_share = move_toward(_share, goal, delta / time)
	_apply(facing)


## Ведёт клип разворота: вид повёрнут на `yaw` (рад) от прежнего `facing`.
func lead(facing: float, yaw: float) -> void:
	_by_clip = true
	_share = 0.0 if facing > 0.0 else 1.0
	_extra = yaw
	_apply(facing)


## Сразу лицом куда надо: подъём из засады, лестница, начало сцены.
func snap(facing: float) -> void:
	_share = 0.0 if facing > 0.0 else 1.0
	_extra = 0.0
	_by_clip = false
	_apply(facing)
	_visual.reset_physics_interpolation()


func _apply(facing: float) -> void:
	# Через камеру (−90°), а не через затылок: видно лицо.
	var yaw := -PI * smoothstep(0.0, 1.0, _share) + _extra
	_visual.rotation.y = yaw
	var aim := (0.0 if facing > 0.0 else -PI) - yaw
	_hitbox.transform = Transform3D(Basis(Vector3.UP, aim), Vector3.ZERO) * _hitbox_rest
