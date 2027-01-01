class_name Werewolf
extends Dummy
## Оборотень на площади: конец первой сцены игры (§9.2). Мальчишке с палкой его не одолеть:
## удары не смертельны, а чем кончается бой, решает SquareEvent. Бой ведёт как зверь, по кругу (2027-01-01):
## - догоняет на четвереньках, с STALK_FROM крадётся, пригибается и бросается (POUNCE); попал — прижимает к земле и рвёт;
## - вблизи — серия из трёх-четырёх разных ударов (SERIES), последний сильный и с задержкой: ловит ранний перекат;
## - после серии отскакивает (DODGE) и снова крадётся.
## Герой прилип и бьёт — ревёт (HOWL) и отбрасывает его.
## Стоит зверь то на двух ногах, то на четвереньках (on_fours); движения — EnemyModel.WOLF_*, кадры ролика — 24 в секунду.

## Ближе — крадётся, дальше STALK_UNTIL — снова бежит; ближе POUNCE_MIN не прыгает.
const STALK_FROM := 7.0
const STALK_UNTIL := 8.5
const STALK_SPEED := 1.1
const STALK_MIN := 0.9
const STALK_MAX := 2.0
const POUNCE_MIN := 2.6
const LEAP_UP := 9.0
const LEAP_AIR_TIME := 0.6
const LEAP_MAX_X := 15.0
## Отскок: скорость и подъём дают 4–5 м.
const DODGE_SPEED := 15.5
const DODGE_UP := 4.5
const DODGE_ROOM := 5.0
## Сколько опускается на четвереньки и за сколько разворачивается — стоя (клипом) и на четвереньках.
const DROP_TIME := 0.45
const TURN_UP := 0.55
const TURN_FOURS := 0.22
## Шаг клипов, м/с при темпе 1.
const RUN_STRIDE := 6.27
const STALK_STRIDE := 0.69
## Разворот клипом: сколько секунд клипа и доля поворота по его ходу (to_game.py печатает).
const TURN_CLIP := 1.375
const TURN_YAW := [[0.0, 0.0], [0.05, 0.0], [0.1, 0.006], [0.15, 0.031], [0.2, 0.087], [0.25, 0.176], [0.3, 0.291], [0.35, 0.413],
	[0.4, 0.525], [0.45, 0.625], [0.5, 0.711], [0.55, 0.764], [0.6, 0.811], [0.65, 0.847], [0.7, 0.88], [0.75, 0.912],
	[0.8, 0.941], [0.85, 0.966], [0.9, 0.985], [0.95, 0.995], [1.0, 1.0]]
## Удары серии. frames — кадры клипа: начало замаха, удар пошёл, удар кончился, вернулся в стойку.
const BLOWS := {
	&"right": {"clip": EnemyModel.WOLF_COMBO, "frames": [6, 18, 27, 30], "windup": 0.4, "attack": 0.2, "lunge": 7.0, "damage": 15.0},
	&"left": {"clip": EnemyModel.WOLF_COMBO, "frames": [28, 35, 43, 62], "windup": 0.34, "attack": 0.2, "lunge": 7.0, "damage": 15.0},
	&"low": {"clip": EnemyModel.WOLF_LOW, "frames": [7, 18, 26, 48], "windup": 0.42, "attack": 0.2, "lunge": 6.0, "damage": 16.0},
	&"swipe": {"clip": EnemyModel.WOLF_SWIPE, "frames": [26, 51, 62, 90], "windup": 0.8, "attack": 0.24, "lunge": 8.0, "damage": 24.0},
	&"bite": {"clip": EnemyModel.WOLF_BITE, "frames": [6, 20, 31, 50], "windup": 0.72, "attack": 0.26, "lunge": 8.0, "damage": 24.0},
}
const QUICK: Array[StringName] = [&"right", &"left", &"low"]
const STRONG: Array[StringName] = [&"swipe", &"bite"]
## Рёва пока нет: встаёт на дыбы — начало захвата с укусом, последний кадр держит.
const REAR := [6, 19]
## Встреча: заметил (beast_notice), через ROAR_AFTER_NOTICE поднялся и ревёт (beast_roar), через ROAR_TIME бросается.
const ROAR_TIME := 2.2
## Свечение глаз модели (_eye_glow): оттенок, умножается на текстуру радужки, и сила.
const EYE_TINT := Color(1.0, 0.62, 0.25)
const EYE_GLOW := 1.0
const ROAR_AFTER_NOTICE := 1.0
const PIN_TIME := 1.3
const PIN_BITES := 3
const PIN_BITE := 6.0
## Сколько ударов героя подряд вплотную — и зверь ревёт.
const ROAR_AFTER_HITS := 3
const ROAR_PUSH := 11.0
## Уходит в лес: и вбок, и в глубину кадра.
const FLEE_VELOCITY := Vector3(8.0, 0.0, -9.0)
const FLEE_TIME := 2.0
## Катсцена: сколько пригибается, на каком расстоянии от героя встаёт после прыжка и как высоко
## дуга; сколько ударов когтями, каждый по стольку секунд и урона (не убивает).
const MAUL_CROUCH := 0.55
const MAUL_GAP := 0.5
const MAUL_ARC := 2.6
const MAUL_STRIKES := 4
const MAUL_STRIKE := 0.45
const MAUL_BITE := 5.0
## В какой доле взмаха лапа или пасть достаёт лежачего.
const MAUL_HIT := 0.67

enum Move { SERIES, POUNCE, DODGE, HOWL }

@export var boss_name := "Оборотень"
## Поставлен — зверь уже ушёл из этой комнаты навсегда.
@export var gone_flag: StringName = &"fire_out"
## Стоит ссутулившись, пока герой не подойдёт на это расстояние.
@export var wake_range := 9.0

var move := Move.SERIES
var engaged := false
## Стоит на четвереньках.
var on_fours := false
## Серия: удары по порядку и какой сейчас.
var series: Array[StringName] = []
var _blow := 0
var _stalking := false
var _stalk_left := 0.0
## Опускается на четвереньки: прошло, с; −1 — нет.
var _drop_t := -1.0
var _leap_x := 0.0
var _roar := 0.0
var _called := false
var _fleeing := false
var _flee_t := 0.0
var _hits_taken := 0
## Идёт катсцена конца боя: бой и физику ведёт она.
var in_scene := false
## Отрезок клипа сцены (прыжок на героя, терзает) и номер отрезка — чтобы такой же сыграть заново.
var _scene_span := []
var _span_id := 0


func _init() -> void:
	mannequin_look = EnemyModel.WEREWOLF_YOUNG


func _ready() -> void:
	super()
	# Примитивы остаются для чисел, но не видны.
	for part in visual.get_children():
		if part is MeshInstance3D or part.name in [&"ArmFront", &"ArmBack", &"Head"]:
			(part as Node3D).visible = false
	_eye_glow(EYE_GLOW)
	SkirtSway.attach(model.hero.skeleton)
	if GameState.has_flag(gone_flag):
		queue_free()
		return
	attack_hitbox.hit_landed.connect(_on_hit_hero)
	# Когти иногда пускают кровь — сильнее, чем колья.
	attack_hitbox.wound_chance = 0.2
	attack_hitbox.wound_total = 10.0
	attack_hitbox.wound_time = 5.0


## Глаза модели (Werewolf_Eyes, янтарные — tools/characters/werewolf/eyes.py; на вторую встречу — щель, art/eyes/eye_beast_slit.png):
## светится сама радужка — свечение берётся из той же текстуры, зрачок остаётся чёрным. energy 0 — погасить.
func _eye_glow(energy: float) -> void:
	var eyes_mesh := model.hero.find_child("*_Eyes*", true, false) as MeshInstance3D if model else null
	if eyes_mesh == null or eyes_mesh.mesh == null:
		return
	var src := eyes_mesh.mesh.surface_get_material(0) as StandardMaterial3D
	if src == null:
		return
	var glow := src.duplicate() as StandardMaterial3D
	glow.emission_enabled = energy > 0.0
	glow.emission_texture = src.albedo_texture
	glow.emission = EYE_TINT
	glow.emission_energy_multiplier = energy
	eyes_mesh.material_override = glow


## Конец боя на движке (SquareEvent): зверь пригибается, прыгает на героя, валит и рвёт.
## Дальше — зов из леса (heed_call) и бегство (flee).
func maul(hero: Player) -> void:
	in_scene = true
	attack_hitbox.active = false
	hurtbox.set_deferred("monitorable", false)
	collision_layer = 0
	_set_state(State.DORMANT)
	velocity = Vector3.ZERO
	var dx := hero.global_position.x - global_position.x
	if dx != 0.0:
		facing = signf(dx)
	body_turn.snap(facing)
	# Пригнулся — сейчас прыгнет.
	_play(EnemyModel.WOLF_POUNCE if on_fours else EnemyModel.WOLF_LEAP, 3 if on_fours else 8, 15 if on_fours else 31, MAUL_CROUCH, 0.15)
	Sfx.play_ui(&"heartbeat")
	await get_tree().create_timer(MAUL_CROUCH).timeout
	# Прыжок дугой — встаёт над героем.
	var from := global_position
	var to := Vector3(hero.global_position.x - facing * MAUL_GAP, hero.global_position.y, from.z)
	var air := clampf(absf(to.x - from.x) / 14.0, 0.45, 0.8)
	Sfx.play(&"sword_swing", global_position, 3.0)
	_play(EnemyModel.WOLF_POUNCE if on_fours else EnemyModel.WOLF_LEAP, 15 if on_fours else 31, 47 if on_fours else 65, air, 0.05)
	var leap := create_tween()
	leap.tween_method(func(t: float) -> void:
		global_position = from.lerp(to, t) + Vector3(0.0, sin(t * PI) * MAUL_ARC, 0.0), 0.0, 1.0, air)
	await leap.finished
	# Удар о землю: герой сбит с ног.
	hero.knock_down()
	hero.body.flash(Color(1.0, 0.25, 0.2))
	Events.camera_shake_requested.emit(0.7, 0.45)
	HitStop.stop(0.08)
	Sfx.play(&"sword_block", global_position, 3.0)
	HitSpark.spawn(get_parent(), hero.global_position + Vector3(0.0, 0.2, -0.3), Color(0.35, 0.3, 0.26), 26)
	# Рвёт лапой и зубами, по очереди.
	for i in MAUL_STRIKES:
		_maul_strike(i, MAUL_STRIKE)
		await get_tree().create_timer(MAUL_STRIKE * MAUL_HIT).timeout
		hero.health.take_damage(MAUL_BITE, true)
		hero.body.flash(Color(1.0, 0.25, 0.2))
		HitSpark.spawn(get_parent(), hero.global_position + Vector3(randf_range(-0.3, 0.3), 0.5, 0.3), Color(0.6, 0.02, 0.02), 12)
		Sfx.play(&"enemy_hurt", hero.global_position, -2.0)
		Events.camera_shake_requested.emit(0.3, 0.12)
		await get_tree().create_timer(MAUL_STRIKE * (1.0 - MAUL_HIT)).timeout


## Отрезок клипа сцены: кадры ролика from–to за time секунд.
func _play(clip: StringName, from: int, to: int, time: float, blend: float) -> void:
	_span_id += 1
	_scene_span = _frames(clip, from, to, time, blend)


func _frames(clip: StringName, from: int, to: int, time: float, blend: float) -> Array:
	return [clip, (from - 1) / 24.0, (to - 1) / 24.0, time, blend, _span_id]


## Над лежачим: лапой снизу, потом хватает и кусает.
func _maul_strike(i: int, time: float) -> void:
	if i % 2 == 0:
		_play(EnemyModel.WOLF_LOW, 13, 26, time, 0.12)
	else:
		_play(EnemyModel.WOLF_BITE, 19, 31, time, 0.12)


## Услышал зов: бой окончен, зверь замирает и поднимает морду.
func heed_call() -> void:
	_called = true
	Events.boss_left.emit(self)
	_scene_span = []
	on_fours = false
	hurtbox.set_deferred("monitorable", false)
	collision_layer = 0
	_set_state(State.DORMANT)


func flee() -> void:
	_fleeing = true
	facing = 1.0 if global_position.x < 0.0 else -1.0
	body_turn.snap(facing)


## Круг боя: бежит на четвереньках → крадётся → бросается; герой вплотную — серия ударов, после неё отскок.
func _chase(delta: float) -> void:
	if not _sees_player(detect_range * 1.5, false):
		super(delta)
		return
	var dx := _player.global_position.x - global_position.x
	var gap := absf(dx)
	if _hits_taken >= ROAR_AFTER_HITS and gap < 3.0:
		_start(Move.HOWL, dx)
		return
	if _drop_t >= 0.0:
		_brake(30.0, delta)
		_drop_t += delta
		if _drop_t >= DROP_TIME:
			_drop_t = -1.0
			on_fours = true
		return
	var want := signf(dx) if dx != 0.0 else facing
	if want != facing:
		if _turn_t < 0.0:
			turn_time = TURN_FOURS if on_fours else TURN_UP
		_turn_towards(want, delta)
		_brake(30.0, delta)
		return
	_turn_t = -1.0
	if gap <= attack_range:
		if _may_attack():
			_start(Move.SERIES, dx)
		else:
			_wait_turn(dx, delta)
		return
	if not on_fours:
		_drop_t = 0.0
		return
	if gap > (STALK_UNTIL if _stalking else STALK_FROM):
		_stalking = false
		velocity.x = facing * chase_speed
		_try_climb()
		return
	if not _stalking:
		_stalking = true
		_stalk_left = randf_range(STALK_MIN, STALK_MAX)
	_stalk_left -= delta
	if _stalk_left <= 0.0 and gap >= POUNCE_MIN:
		_start(Move.POUNCE, dx)
		return
	velocity.x = move_toward(velocity.x, facing * STALK_SPEED, 20.0 * delta)
	_try_climb()


func _start(next: Move, dx: float) -> void:
	move = next
	if dx != 0.0:
		facing = signf(dx)
	_turn_t = -1.0
	_drop_t = -1.0
	_stalking = false
	if move == Move.SERIES:
		_blow = 0
		series = _pick_series()
	_set_state(State.WINDUP)


## Два-три быстрых удара, соседние разные, и сильный в конце. С четверенек первый — низом: лапы уже у земли.
func _pick_series() -> Array[StringName]:
	var out: Array[StringName] = []
	for i in randi_range(2, 3):
		var kinds := QUICK.filter(func(k: StringName) -> bool: return out.is_empty() or k != out[-1])
		out.append(&"low" if i == 0 and on_fours else kinds.pick_random())
	out.append(STRONG.pick_random())
	return out


## Хватит ли места отпрыгнуть: за спиной нет стены и есть пол.
func _room_behind() -> bool:
	if not is_on_floor() or test_move(global_transform.translated(Vector3.UP * 0.3), Vector3(-facing * DODGE_ROOM, 0.0, 0.0)):
		return false
	var from := global_position + Vector3(-facing * DODGE_ROOM, 0.5, 0.0)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 1.5, 1)
	return not get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _set_state(new_state: State) -> void:
	var next := new_state
	if next == State.RECOVER and state == State.ATTACK and move == Move.SERIES and _blow < series.size() - 1:
		# Серия: вместо передышки — следующий удар.
		_blow += 1
		next = State.WINDUP
		if _player:
			facing = signf(_player.global_position.x - global_position.x)
	elif next == State.CHASE and state == State.RECOVER and move == Move.SERIES and _room_behind():
		# Серия кончилась — отскочил и снова крадётся.
		move = Move.DODGE
		next = State.WINDUP
	elif next == State.RECOVER and move in [Move.POUNCE, Move.DODGE]:
		on_fours = true
	if next in [State.BLINDED, State.PATROL] or next == State.WINDUP and move == Move.HOWL:
		on_fours = false
	if next not in [State.CHASE, State.PATROL]:
		_drop_t = -1.0
		_stalking = false
	if next == State.WINDUP:
		_prepare()
	_span_id += 1
	super(next)


func _prepare() -> void:
	attack_hitbox.knockback = 7.0
	match move:
		Move.SERIES:
			var blow: Dictionary = BLOWS[series[_blow]]
			windup_time = blow.windup
			attack_time = blow.attack
			attack_lunge = blow.lunge
			recover_time = 0.6
			attack_hitbox.damage = blow.damage
		Move.POUNCE:
			windup_time = 0.65
			attack_time = 1.4
			attack_lunge = 0.0
			recover_time = 0.7
			attack_hitbox.damage = 28.0
		Move.DODGE:
			windup_time = 0.16
			attack_time = 0.34
			attack_lunge = -DODGE_SPEED
			recover_time = 0.15
			attack_hitbox.damage = 0.0
		Move.HOWL:
			windup_time = 0.5
			attack_time = 0.3
			attack_lunge = 0.0
			recover_time = 0.6
			attack_hitbox.damage = 6.0
			attack_hitbox.knockback = ROAR_PUSH


func _on_attack_started() -> void:
	match move:
		Move.POUNCE:
			Sfx.play(&"sword_swing", global_position, 2.0)
			if _player:
				velocity.y = LEAP_UP
				_leap_x = clampf((_player.global_position.x - global_position.x) / LEAP_AIR_TIME, -LEAP_MAX_X, LEAP_MAX_X)
		Move.DODGE:
			attack_hitbox.active = false
			velocity.y = DODGE_UP
		Move.HOWL:
			_hits_taken = 0
			Events.camera_shake_requested.emit(0.45, 0.5)
			Sfx.play_ui(&"distant_howl", -10.0)
		_:
			Sfx.play(&"sword_swing", global_position, 2.0)


## Прыжок попал: зверь прижимает героя к земле и рвёт, потом отбрасывает.
func _on_hit_hero(_hurtbox: Hurtbox) -> void:
	if move != Move.POUNCE or _player == null or _player.is_dead() or _player.health.current <= 1.0:
		return
	_pin()


func _pin() -> void:
	var hero := _player
	hero.knock_down()
	_set_state(State.DORMANT)
	on_fours = true
	var strike := PIN_TIME / PIN_BITES
	for i in PIN_BITES:
		_maul_strike(i, strike)
		for part: float in [MAUL_HIT, 1.0 - MAUL_HIT]:
			await get_tree().create_timer(strike * part).timeout
			if not is_instance_valid(hero) or _called or in_scene:
				return
			if part == MAUL_HIT:
				hero.health.take_damage(PIN_BITE, true)
				hero.body.flash(Color(1.0, 0.25, 0.2))
				Events.camera_shake_requested.emit(0.25, 0.15)
	_scene_span = []
	hero.stand_up()
	hero.velocity = Vector3(facing * 9.0, 4.0, 0.0)
	_set_state(State.RECOVER)


func _on_hurt(hitbox: Hitbox) -> void:
	super(hitbox)
	if _player and absf(_player.global_position.x - global_position.x) < 3.0:
		_hits_taken += 1


## Ослеп: недовольный рёв, руки в стороны (§6.2). Рёв безвредный — это окно для атаки.
func _on_blinded() -> void:
	_hits_taken = 0
	Events.camera_shake_requested.emit(0.25, 0.4)
	Sfx.play_ui(&"distant_howl", -8.0)


## Что играет модель, если это отрезок клипа: сцена, рык, приём, опускается, разворачивается.
func _model_span() -> Array:
	if not _scene_span.is_empty():
		return _scene_span
	match state:
		State.DORMANT:
			if engaged and _roar >= ROAR_AFTER_NOTICE - 0.3 and _roar < ROAR_TIME and not _called:
				return _frames(EnemyModel.WOLF_BITE, REAR[0], REAR[1], 0.45, 0.2)
		State.CHASE:
			if _drop_t >= 0.0:
				return _frames(EnemyModel.WOLF_DROP, 3, 19, DROP_TIME, 0.1)
			if _turn_t >= 0.0 and not on_fours:
				return [EnemyModel.WOLF_TURN, 0.0, TURN_CLIP, turn_time, 0.08, _span_id]
		State.BLINDED:
			return _frames(EnemyModel.WOLF_BITE, REAR[0], REAR[1], 0.35, 0.1)
		State.WINDUP, State.ATTACK, State.RECOVER:
			return _move_span()
	return []


func _move_span() -> Array:
	var phase := [State.WINDUP, State.ATTACK, State.RECOVER].find(state)
	var time: float = [windup_time, attack_time, recover_time][phase]
	match move:
		Move.SERIES:
			var blow: Dictionary = BLOWS[series[_blow]]
			return _frames(blow.clip, blow.frames[phase], blow.frames[phase + 1], time, [0.12, 0.03, 0.06][phase])
		Move.POUNCE:
			return _frames(EnemyModel.WOLF_POUNCE, [3, 15, 45][phase], [15, 45, 56][phase], [time, LEAP_AIR_TIME, 0.5][phase], [0.15, 0.03, 0.05][phase])
		Move.DODGE:
			return _frames(EnemyModel.WOLF_DROP, [3, 8, 19][phase], [8, 19, 21][phase], time, [0.12, 0.03, 0.05][phase])
		Move.HOWL:
			if state == State.RECOVER:
				return _frames(EnemyModel.WOLF_BITE, 40, 54, time, 0.25)
			return _frames(EnemyModel.WOLF_BITE, REAR[0] if state == State.WINDUP else REAR[1] - 1, REAR[1], time, 0.12)
	return []


## Остальное — по кругу: стоит, стоит на четвереньках, крадётся, бежит.
func _model_pose() -> StringName:
	if _fleeing:
		return EnemyModel.WOLF_RUN
	if not on_fours:
		return EnemyModel.WOLF_STAND
	var speed := absf(velocity.x)
	if speed < 0.3:
		return EnemyModel.WOLF_FOURS
	return EnemyModel.WOLF_STALK if _stalking else EnemyModel.WOLF_RUN


func _model_pace() -> float:
	if _fleeing:
		return FLEE_VELOCITY.length() / RUN_STRIDE
	if not on_fours or absf(velocity.x) < 0.3:
		return 1.0
	return absf(velocity.x) / (STALK_STRIDE if _stalking else RUN_STRIDE)


## Стоя разворачивается своим клипом (тело ведёт он), на четвереньках — просто доворачивает.
func _turn_body(delta: float) -> void:
	if _turn_t < 0.0 or on_fours or state != State.CHASE:
		super(delta)
		return
	var x := clampf(_turn_t / turn_time, 0.0, 1.0)
	var share := 1.0
	for i in TURN_YAW.size() - 1:
		if x <= TURN_YAW[i + 1][0]:
			share = remap(x, TURN_YAW[i][0], TURN_YAW[i + 1][0], TURN_YAW[i][1], TURN_YAW[i + 1][1])
			break
	body_turn.lead(facing, PI * share)


func _land() -> void:
	Events.camera_shake_requested.emit(0.5, 0.3)
	HitStop.stop(0.05)
	Sfx.play(&"sword_block", global_position, 3.0)
	HitSpark.spawn(get_parent(), global_position + Vector3(0.0, 0.1, -0.3), Color(0.35, 0.3, 0.26), 24)
	if state == State.ATTACK:
		_set_state(State.RECOVER)


## До боя стоит ссутулившись, один (§9.2); услышал героя — рычит и бросается. После зова уходит.
func _wake_check(delta: float) -> void:
	if _called:
		_after_call(delta)
		return
	if in_scene:
		return
	if engaged and _roar >= ROAR_TIME:
		# Прижал героя к земле: стоит над ним.
		velocity = Vector3.ZERO
		return
	_find_player()
	if _player == null:
		return
	var dx := _player.global_position.x - global_position.x
	if _roar == 0.0 and absf(dx) >= wake_range:
		return
	if _roar == 0.0:
		facing = signf(dx)
		body_turn.snap(facing)
		engaged = true
		Events.boss_engaged.emit(self)
		Events.camera_shake_requested.emit(0.3, 0.5)
		Sfx.play_ui(&"heartbeat")
		# Заметил героя: рык, следом — рёв на него.
		Sfx.play(&"beast_notice", global_position, 2.0)
		get_tree().create_timer(ROAR_AFTER_NOTICE).timeout.connect(func() -> void:
			if is_instance_valid(self) and not _called and not in_scene:
				Sfx.play(&"beast_roar", global_position, 3.0))
	_roar += delta
	if _roar >= ROAR_TIME:
		_set_state(State.CHASE)


func _after_call(delta: float) -> void:
	if not _fleeing:
		if not is_on_floor():
			velocity.y -= gravity * delta
			velocity.x = 0.0
			move_and_slide()
		return
	_flee_t += delta
	global_position += Vector3(FLEE_VELOCITY.x * facing, 0.0, FLEE_VELOCITY.z) * delta
	if _flee_t >= FLEE_TIME:
		queue_free()


func _update_extra(_delta: float) -> void:
	if state == State.ATTACK and move == Move.POUNCE:
		velocity.x = _leap_x
		if is_on_floor() and _state_time > 0.2:
			_land()
