class_name Creep
extends Dummy
## Ползун (Creep, 2026-11-29): сутулая лысая тварь с длинными руками и звериными ногами — чужая модель с клипами
## автора (EnemyModel.CREEP; CGTrader, Royalty Free no AI). Механика — черновик, места в мире пока нет.
## - До встречи: спит, ест падаль или принюхивается (засада — `idle`). Герой ближе `wake_range` — встаёт и ревёт.
##   Спрыгивает сверху (`idle = DROP`): ждёт над проходом невидимым, герой под ним — падает (клип JumpIn).
## - Лапы: два взмаха подряд, второй с задержкой.
## - Укус: издали бросок вперёд с укусом.
## - Рёв вплотную: если герой прилип и бьёт — отбрасывает.

enum Idle { STAND, SLEEP, EAT, SNIFF, DROP }
enum Move { CLAW, BITE, ROAR }

const BITE_RANGE := 4.0
const BITE_COOLDOWN := 2.5
const ROAR_AFTER_HITS := 3
const ROAR_PUSH := 10.0
## Спрыгнул сверху: клип JumpIn сам опускает тело с этой высоты (6.8 при росте 5.5 модели, × 0.38) на землю
## за столько секунд — сам враг всё время стоит на земле, до прыжка невидим.
const DROP_HEIGHT := 2.6
const DROP_TIME := 1.28

## Чем занят до встречи.
@export var idle := Idle.SLEEP
## Просыпается, когда герой ближе (м по горизонтали).
@export var wake_range := 6.0

var move := Move.CLAW
var _claws := 0
var _bite_wait := 1.0
var _hits_taken := 0
## Просыпается: сколько уже идёт пробуждение и сколько длится (рык / подъём / падение).
var _waking := -1.0
var _wake_time := 1.2


func _init() -> void:
	creature = CreatureKind.Kind.BEAST
	mannequin_look = EnemyModel.CREEP


func _ready() -> void:
	super()
	if model:
		for part in visual.get_children():
			if part != model and part is MeshInstance3D:
				(part as Node3D).visible = false
	if idle == Idle.DROP:
		visual.visible = false
		collision_layer = 0
		hurtbox.set_deferred("monitorable", false)


## Пробуждение: встал (из сна — клип подъёма), ревёт и идёт на героя. Сверху — падает и встаёт.
func _wake_check(delta: float) -> void:
	if _waking >= 0.0:
		_waking += delta
		if _waking >= _wake_time:
			_set_state(State.CHASE)
		return
	_find_player()
	if _player == null:
		return
	var dx := _player.global_position.x - global_position.x
	if absf(dx) > wake_range or absf(_player.global_position.y - global_position.y) > DROP_HEIGHT + 3.0:
		return
	facing = signf(dx) if dx != 0.0 else facing
	visual.rotation.y = 0.0 if facing > 0.0 else PI
	_waking = 0.0
	var clip := &"Creep_Roar"
	match idle:
		Idle.SLEEP:
			clip = &"Creep_Wake"
		Idle.DROP:
			clip = &"Creep_Drop"
			visual.visible = true
			collision_layer = 4
			hurtbox.set_deferred("monitorable", true)
	_wake_time = _clip_length(clip, 1.2) * (0.9 if clip == &"Creep_Roar" else 1.0)
	if idle == Idle.DROP:
		_wake_time = DROP_TIME
	Sfx.play(&"beast_notice", global_position, 1.0)


func _clip_length(clip: StringName, fallback: float) -> float:
	if model and model.hero.anim.has_animation(clip):
		return model.hero.anim.get_animation(clip).length
	return fallback


func _chase(delta: float) -> void:
	_bite_wait -= delta
	if _player and not _player.is_dead():
		var dx := _player.global_position.x - global_position.x
		if _hits_taken >= ROAR_AFTER_HITS and absf(dx) < 2.5:
			_start(Move.ROAR, dx)
			return
		if absf(dx) > attack_range and absf(dx) < BITE_RANGE and _bite_wait <= 0.0 and signf(dx) == facing:
			_bite_wait = BITE_COOLDOWN
			_start(Move.BITE, dx)
			return
	move = Move.CLAW
	_claws = 0
	super(delta)


func _start(next: Move, dx: float) -> void:
	move = next
	facing = signf(dx) if dx != 0.0 else facing
	_turn_t = -1.0
	_set_state(State.WINDUP)


func _set_state(new_state: State) -> void:
	var next := new_state
	var follow := false
	# Лапы: два взмаха подряд — вместо передышки второй замах.
	if next == State.RECOVER and move == Move.CLAW and _claws < 1:
		_claws += 1
		follow = true
		next = State.WINDUP
		if _player:
			facing = signf(_player.global_position.x - global_position.x)
	if next == State.WINDUP:
		_prepare(follow)
	super(next)


func _prepare(follow: bool) -> void:
	attack_hitbox.knockback = 6.0
	match move:
		Move.CLAW:
			windup_time = 0.5 if not follow else 0.55
			attack_time = 0.18
			attack_lunge = 4.0
			recover_time = 0.7
			attack_hitbox.damage = 14.0 if not follow else 18.0
		Move.BITE:
			windup_time = 0.55
			attack_time = 0.3
			attack_lunge = 11.0
			recover_time = 0.9
			attack_hitbox.damage = 22.0
		Move.ROAR:
			windup_time = 0.6
			attack_time = 0.35
			attack_lunge = 0.0
			recover_time = 0.8
			attack_hitbox.damage = 4.0
			attack_hitbox.knockback = ROAR_PUSH


func _on_attack_started() -> void:
	if move == Move.ROAR:
		_hits_taken = 0
		Events.camera_shake_requested.emit(0.35, 0.4)
		Sfx.play(&"beast_roar", global_position, 1.0)
	else:
		Sfx.play(&"sword_swing", global_position, 0.0)


func _on_hurt(hitbox: Hitbox) -> void:
	super(hitbox)
	if _player and absf(_player.global_position.x - global_position.x) < 3.0:
		_hits_taken += 1


## Клип удара по приёму; доли — момент удара (замер в Blender 2026-11-29: лапа дальше всего впереди — 0.3 отрезка,
## голова в укусе — 0.6 отрезка, рёв — пасть раскрыта с 0.3).
func _model_attack() -> Array:
	if model == null or not model.own_clips.has(&"Creep_Punch"):
		return []
	match move:
		Move.BITE:
			return [&"Creep_Bite", 0.6, 0.8]
		Move.ROAR:
			return [&"Creep_Roar", 0.3, 0.6]
	return [&"Creep_Punch", 0.3, 0.6]


## До встречи — сон, еда или принюхивается; пробуждение — подъём, рёв или падение сверху.
func _model_pose() -> StringName:
	if model == null or model.own_clips.is_empty() or state != State.DORMANT:
		return &""
	if _waking >= 0.0:
		match idle:
			Idle.SLEEP:
				return &"Creep_Wake"
			Idle.DROP:
				return &"Creep_Drop"
		return &"Creep_Roar"
	match idle:
		Idle.SLEEP:
			return &"Creep_Sleep"
		Idle.EAT:
			return &"Creep_Eat"
		Idle.SNIFF:
			return &"Creep_Sniff"
	return &""
