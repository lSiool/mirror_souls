class_name Villager
extends Npc
## Крестьянин (§8.3 «Живая деревня»): ходит по полотну комнаты (VillageNav), занимает места (VillageSpot), носит вёдра
## и дрова, болтает с соседями, здоровается с героем и шарахается от его меча. Что делать дальше, решает сам:
## по распорядку (VillagerData.plan) и тому, что рядом. Разговор с героем — как у любого Npc.
## Создаёт и ведёт его VillageLife; облик — VillagerBody (пока капсула с именем клипа).

enum State { ACT, WALK, CHAT, TALK, STARTLED, HIDDEN }

const RUN := 2.0
## Глубже этого с ним не заговорить: слишком далеко от дорожки героя.
const TALK_DEPTH := 4.2
## Кивнул — столько секунд не здоровается снова, с разбросом.
const GREET_EVERY := Vector2(45.0, 80.0)
const GREET_RANGE := 3.4
const GREET_TIME := 1.6
const MUTTER_EVERY := Vector2(22.0, 50.0)
const EAR := 9.0
const CHAT_EVERY := Vector2(35.0, 80.0)
## Испуг: взмах рядом — единица, на трёх убегает; остывает за секунду на столько.
const FRIGHT_FLEE := 3.0
const FRIGHT_COOL := 0.09
const FLINCH_TIME := 1.1
## Мальчишка увязывается за героем: на сколько и как часто.
const TRAIL_TIME := 10.0
const TRAIL_EVERY := 60.0
const TRAIL_RANGE := 4.5
## Не сдвинулся за столько секунд — упёрся: сперва идёт напролом, потом бросает затею.
const STUCK_CHECK := 1.2
const STUCK_THROUGH := 2
const STUCK_GIVE_UP := 6

var data: VillagerData
var life: VillageLife
var body: VillagerBody

var state := State.ACT
## Строка распорядка, по которой живёт сейчас.
var block := 0
## Место, где он или куда идёт. Занято им с выбора до ухода.
var spot: VillageSpot
## Дверь, к которой идёт или за которой он сейчас.
var door: VillageDoor
var act := &"loiter"
## Ноша (VillagerActs.LOADS).
var burden := &""
## Бежит прятаться; вернётся, когда всё стихнет.
var hiding := false
var trailing := false
## Сколько ещё ждать до следующей болтовни и его ли сейчас реплика.
var chat_wait := 0.0
var speaking := false

var _was := State.ACT
var _left := 0.0
var _notice := 0.0
var _notice_clip := &"greet"
var _notice_at := Vector3.ZERO
var _greet_wait := 0.0
var _mutter_wait := 0.0
var _fright := 0.0
var _trail_left := 0.0
var _trail_wait := 0.0
var _back := Vector3.ZERO
var _last_spot: VillageSpot
var _agent: NavigationAgent3D
var _stuck := 0
var _stuck_wait := 0.0
var _stuck_from := Vector3.ZERO


## Все данные — от VillagerData; звать до добавления в дерево.
func setup(who: VillagerData, where: VillageLife) -> void:
	data = who
	life = where
	name = String(who.id).to_pascal_case()
	npc_name = who.title
	lines = who.lines
	chapters = who.chapters
	# Фигуру рисует VillagerBody, а не Npc.
	look_placed = true
	look_depth = 0.0


func _ready() -> void:
	super()
	body = VillagerBody.new()
	body.setup(data)
	add_child(body)
	_agent = NavigationAgent3D.new()
	_agent.radius = VillageNav.RADIUS
	_agent.height = VillageNav.HEIGHT
	_agent.path_desired_distance = 0.3
	_agent.target_desired_distance = 0.15
	_agent.avoidance_enabled = true
	_agent.neighbor_distance = 3.0
	_agent.max_neighbors = 6
	_agent.time_horizon_agents = 1.2
	_agent.max_speed = data.pace * RUN
	add_child(_agent)
	_agent.set_navigation_map(life.nav.map)
	_agent.velocity_computed.connect(_step)
	_greet_wait = life.rng.randf_range(0.0, 6.0)
	_mutter_wait = life.rng.randf_range(4.0, MUTTER_EVERY.y)
	chat_wait = life.rng.randf_range(2.0, 20.0)
	_trail_wait = life.rng.randf_range(3.0, 15.0)


# --- Появление -------------------------------------------------------------

## Герой вошёл, а он здесь давно: уже занят делом (или сидит дома).
func be_here(at_block: int) -> void:
	block = at_block
	var plan := data.plan[block]
	if plan.has("home"):
		door = life.house(plan.home)
		_hide()
		return
	var place := life.pick_spot(self, plan.do)
	if place == null:
		global_position = life.nav.on_ground(life.anywhere())
		_loiter()
		return
	_take(place)
	global_position = life.nav.on_ground(place.global_position)
	_start_act()
	_left *= life.rng.randf_range(0.2, 1.0)
	body.face(_yaw_there())


## Вошёл на глазах: из соседней комнаты или из дома.
func come_from(where: VillageDoor, at_block: int) -> void:
	block = at_block
	global_position = life.nav.on_ground(where.global_position if where else life.anywhere())
	_next()


## Распорядок сменился: дело бросает не сразу, а как закончит движение.
func follow_plan(at_block: int) -> void:
	if at_block == block:
		return
	block = at_block
	if state == State.ACT or state == State.CHAT and _was == State.ACT:
		_left = minf(_left, life.rng.randf_range(0.5, 4.0))
	elif state == State.WALK and not hiding and not trailing:
		_next()


# --- Что дальше ------------------------------------------------------------

func _next() -> void:
	_leave_spot()
	trailing = false
	door = null
	if hiding:
		_head_to_door(life.nearest_door(global_position))
		return
	var plan := data.plan[block]
	if plan.room != life.room_id:
		_head_to_door(life.door_to(plan.room))
	elif plan.has("home"):
		_head_to_door(life.house(plan.home))
	else:
		var place := life.pick_spot(self, plan.do)
		if place == null:
			_loiter()
			return
		_take(place)
		_head_to(place.global_position)


func _head_to_door(where: VillageDoor) -> void:
	if where == null:
		life.gone(self)
		return
	door = where
	_head_to(where.global_position)


func _head_to(at: Vector3) -> void:
	state = State.WALK
	_stuck = 0
	_stuck_wait = STUCK_CHECK
	_stuck_from = global_position
	_agent.avoidance_enabled = true
	_agent.avoidance_priority = 0.5
	_agent.target_position = life.nav.on_ground(at)


func _arrive() -> void:
	if trailing:
		return
	if door:
		if hiding or data.plan[block].room == life.room_id:
			_hide()
		else:
			life.gone(self)
		return
	_start_act()


func _start_act() -> void:
	state = State.ACT
	act = spot.act if spot else &"loiter"
	var what: Dictionary = VillagerActs.ACTS[act]
	if what.has("takes"):
		burden = &""
	_left = life.rng.randf_range(what.time.x, what.time.y)
	_agent.avoidance_priority = 1.0
	_agent.velocity = Vector3.ZERO


func _end_act() -> void:
	burden = VillagerActs.ACTS[act].get("gives", burden)
	_next()


## Все места заняты или делать нечего: постоял и попробовал снова.
func _loiter() -> void:
	spot = null
	_start_act()


func _take(place: VillageSpot) -> void:
	spot = place
	place.taken_by = self


func _leave_spot() -> void:
	if spot:
		_last_spot = spot
		spot.taken_by = null
		spot = null


func was_at(place: VillageSpot) -> bool:
	return place == _last_spot


## За дверью: дома или прячется.
func _hide() -> void:
	state = State.HIDDEN
	visible = false
	enabled = false
	burden = &""
	body.hush()
	_agent.avoidance_enabled = false
	if door:
		global_position = life.nav.on_ground(door.global_position)
		door.inside += 1


func _come_out() -> void:
	visible = true
	if door:
		door.inside -= 1
	_next()


func _exit_tree() -> void:
	_leave_spot()
	if state == State.HIDDEN and door:
		door.inside -= 1


# --- Соседи и герой --------------------------------------------------------

func can_chat() -> bool:
	if chat_wait > 0.0 or hiding or trailing or _notice > 0.0:
		return false
	return state == State.WALK or state == State.ACT and VillagerActs.ACTS[act].get("social", false)


## Встретились: стоят лицом друг к другу (сидящий — сидит), реплики раздаёт VillageLife.
func start_chat(with: Villager) -> void:
	_was = state
	state = State.CHAT
	_notice_at = with.global_position
	_agent.velocity = Vector3.ZERO


func end_chat() -> void:
	chat_wait = life.rng.randf_range(CHAT_EVERY.x, CHAT_EVERY.y)
	speaking = false
	if state == State.CHAT:
		state = _was


## Реплика над головой, если герой достаточно близко, чтобы её прочесть.
func say(text: String) -> void:
	if text != "" and life.hero_near(global_position, EAR) and not Story.busy:
		body.say(text)


## Рядом махнули оружием: отшатнулся; в третий раз подряд — бежит прятаться. Смелый — ругается.
func startle(from: Vector3) -> void:
	if state in [State.HIDDEN, State.TALK] or hiding:
		return
	_fright += 1.0
	life.break_chat(self)
	if not data.brave and _fright >= FRIGHT_FLEE:
		flee()
		return
	if state != State.STARTLED:
		_was = state
		_say_startled()
	state = State.STARTLED
	_left = FLINCH_TIME
	_notice_at = from
	var away := signf(global_position.x - from.x)
	_back = life.nav.on_ground(global_position + Vector3(0.0 if data.brave else away * 0.7, 0.0, 0.0))
	_agent.velocity = Vector3.ZERO


func flee() -> void:
	if state in [State.HIDDEN, State.TALK] or hiding:
		return
	life.break_chat(self)
	hiding = true
	burden = &""
	_say_startled()
	_next()


## Шум неподалёку: замер и слушает, дело не бросает.
func prick_up(at: Vector3) -> void:
	if state in [State.ACT, State.WALK] and not hiding:
		_glance(&"look_round", at)


func _say_startled() -> void:
	if not data.startled.is_empty():
		say(data.startled[life.rng.randi() % data.startled.size()])


func _glance(clip: StringName, at: Vector3) -> void:
	_notice = GREET_TIME
	_notice_clip = clip
	_notice_at = at


func _greet() -> void:
	_greet_wait = life.rng.randf_range(GREET_EVERY.x, GREET_EVERY.y)
	var words := data.greetings()
	if words.is_empty():
		return
	life.greeted()
	_glance(&"greet", life.hero.global_position)
	say(words[life.rng.randi() % words.size()])


# --- Разговор с героем (Npc) -----------------------------------------------

func reach_point() -> Vector3:
	return global_position


func is_figure() -> bool:
	return true


func _converse(talk: Callable, _tale := &"") -> bool:
	life.break_chat(self)
	# Испуганный помнит, чем был занят до испуга.
	if state not in [State.TALK, State.STARTLED]:
		_was = state
	state = State.TALK
	body.hush()
	_agent.velocity = Vector3.ZERO
	var heard: bool = await talk.call()
	if not is_inside_tree():
		return heard
	state = _was
	_greet_wait = maxf(_greet_wait, GREET_EVERY.x)
	return heard


## Услышанное помнится за человеком, в какой бы комнате ни говорили.
func _heard_flag(chapter: Dictionary, index: int) -> StringName:
	return StringName("heard_villager_%s_%s_%d" % [data.id, chapter.flag, index])


# --- Кадр ------------------------------------------------------------------

func _process(delta: float) -> void:
	_fright = maxf(_fright - FRIGHT_COOL * delta, 0.0)
	_greet_wait -= delta
	_mutter_wait -= delta
	chat_wait -= delta
	_trail_wait -= delta
	_notice = maxf(_notice - delta, 0.0)
	enabled = state in [State.ACT, State.WALK, State.CHAT, State.TALK] and not hiding and global_position.z > -TALK_DEPTH
	# Зона — у дорожки героя, как бы глубоко он ни стоял.
	_zone.position.z = -global_position.z
	match state:
		State.ACT:
			_left -= delta
			if _notice <= 0.0 and _left <= 0.0:
				_end_act()
			else:
				_idle_talk()
		State.WALK:
			_idle_talk()
		State.STARTLED:
			_left -= delta
			if _left <= 0.0:
				state = _was
		State.HIDDEN:
			_wait_inside()
	_show(delta)


func _wait_inside() -> void:
	if hiding:
		if not life.is_calm():
			return
		hiding = false
	var plan := data.plan[block]
	if door == null or plan.room != life.room_id or not plan.has("home") or door != life.house(plan.home):
		_come_out()


## Мимоходом: кивнуть герою, увязаться за ним, пробормотать за делом.
func _idle_talk() -> void:
	if hiding or trailing or Story.busy:
		return
	if data.curious and _trail_wait <= 0.0 and life.hero_walks_by(global_position, TRAIL_RANGE) and not (state == State.WALK and door):
		_start_trail()
	elif _greet_wait <= 0.0 and life.may_greet() and life.hero_near(global_position, GREET_RANGE):
		_greet()
	elif _mutter_wait <= 0.0 and state == State.ACT:
		_mutter_wait = life.rng.randf_range(MUTTER_EVERY.x, MUTTER_EVERY.y)
		if not data.mutters.is_empty() and life.is_quiet():
			say(data.mutters[life.rng.randi() % data.mutters.size()])


func _start_trail() -> void:
	_leave_spot()
	burden = &""
	trailing = true
	_trail_left = TRAIL_TIME
	_head_to(life.behind_hero())


func _physics_process(delta: float) -> void:
	match state:
		State.WALK:
			_walk(delta)
		State.ACT:
			# Последние сантиметры до места, которые полотно не покрывает (у прилавка, у костра).
			if spot:
				_slide(spot.global_position, data.pace * delta)
		State.STARTLED:
			_slide(_back, data.pace * delta)


func _walk(delta: float) -> void:
	if _notice > 0.0 and _notice_clip == &"look_round":
		_agent.velocity = Vector3.ZERO
		return
	if trailing:
		_trail_left -= delta
		if _trail_left <= 0.0 or not life.hero_near(global_position, EAR):
			_trail_wait = TRAIL_EVERY
			_next()
			return
		var behind := life.behind_hero()
		if behind.distance_to(_agent.target_position) > 0.5:
			_agent.target_position = behind
	if _agent.is_navigation_finished():
		_agent.velocity = Vector3.ZERO
		_arrive()
		return
	var way := _agent.get_next_path_position() - global_position
	way.y = 0.0
	var speed := data.pace * (RUN if hiding or trailing else 1.0)
	_check_stuck(delta)
	if state != State.WALK:
		return
	if _agent.avoidance_enabled:
		_agent.velocity = way.normalized() * speed
	else:
		_step(way.normalized() * speed)


## Шаг: скорость уже поправлена, чтобы разойтись с соседями и героем (RVO).
func _step(velocity: Vector3) -> void:
	if state != State.WALK or velocity.length_squared() < 0.0004:
		return
	var step := velocity * get_physics_process_delta_time()
	global_position = life.nav.on_ground(global_position + Vector3(step.x, 0.0, step.z))
	if _notice <= 0.0 or _notice_clip != &"greet":
		body.face(atan2(velocity.x, velocity.z), get_physics_process_delta_time())


func _slide(to: Vector3, step: float) -> void:
	var at := global_position.move_toward(Vector3(to.x, global_position.y, to.z), step)
	global_position = Vector3(at.x, life.nav.ground_at(at.x), at.z)


func _check_stuck(delta: float) -> void:
	_stuck_wait -= delta
	if _stuck_wait > 0.0:
		return
	_stuck_wait = STUCK_CHECK
	if global_position.distance_to(_stuck_from) > 0.25 or trailing:
		_stuck = 0
		_agent.avoidance_enabled = true
	else:
		_stuck += 1
		if _stuck >= STUCK_GIVE_UP:
			_next()
		elif _stuck >= STUCK_THROUGH:
			_agent.avoidance_enabled = false
	_stuck_from = global_position


## Клип, вещь в руках, посадка и поворот — по состоянию.
func _show(delta: float) -> void:
	var what: Dictionary = VillagerActs.ACTS[act]
	var busy := state == State.ACT or state in [State.CHAT, State.TALK, State.STARTLED] and _was == State.ACT
	body.sit(busy and what.get("sit", false) and state != State.STARTLED)
	var prop: StringName = VillagerActs.LOADS[burden].prop if burden != &"" else &""
	if prop == &"" and state == State.ACT:
		prop = what.get("prop", &"")
	body.hold(prop)
	var to_face := _notice_at - global_position
	match state:
		State.ACT:
			body.play(_notice_clip if _notice > 0.0 else act)
			body.face(atan2(to_face.x, to_face.z) if _notice > 0.0 else _yaw_there(), delta)
		State.WALK:
			body.play(_notice_clip if _notice > 0.0 else _walk_clip())
			if _notice > 0.0:
				body.face(atan2(to_face.x, to_face.z), delta)
		State.CHAT:
			body.play(&"chat" if speaking else &"listen")
			body.face(atan2(to_face.x, to_face.z), delta)
		State.TALK:
			var to_hero := life.hero.global_position - global_position
			body.play(&"talk")
			body.face(atan2(to_hero.x, to_hero.z), delta)
		State.STARTLED:
			body.play(&"scold" if data.brave else &"flinch")
			body.face(atan2(to_face.x, to_face.z), delta)


func _walk_clip() -> StringName:
	if hiding:
		return &"run"
	if trailing:
		return &"trail"
	return VillagerActs.LOADS[burden].walk if burden != &"" else &"walk"


func _yaw_there() -> float:
	return spot.global_rotation.y if spot else body.yaw
