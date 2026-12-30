class_name VillageLife
extends Node3D
## Жизнь деревни в одной комнате (§8.3 «Живая деревня»). Кто из крестьян сейчас здесь, решает их распорядок
## (VillagerData) по игровому времени: ушёл с площади — появится во дворе, и герой, выйдя следом, застанет его у двери.
## Здесь же общее: свободные места, болтовня соседей, испуг от меча героя и от врагов.
## В комнате: Nav (VillageNav), Spots (VillageSpot) и Doors (VillageDoor); ставит tools/levels/village_life.py.
## В комнате с пожаром узел лежит в AfterFire: пока горит, живых на улице нет.

const TICK := 0.4
## Герой вышел следом за крестьянином: тот ещё у двери, если ушёл не раньше стольких секунд назад.
const JUST_LEFT := 12.0
const CHAT_RANGE := 2.4
const CHAT_CHANCE := 0.45
const CHAT_GAP := 0.5
## Замах героя пугает на таком расстоянии (м); враг, который уже в бою, — на таком.
const SWING_RANGE := 2.8
const FOE_RANGE := 14.0
const CALM_AFTER := 6.0
## Здороваются не хором.
const GREET_GAP := 5.0
const SWINGS: Array[Player.State] = [Player.State.ATTACK, Player.State.PLUNGE]
const QUIET: Array[Dummy.State] = [Dummy.State.DORMANT, Dummy.State.PATROL, Dummy.State.DEAD]

## Кто куда вышел из комнаты: id → [миг, комната]. Нужен одну дверь спустя, в сохранение не идёт.
static var _departed := {}
## Зерно случайности для тестов и съёмки; 0 — каждый раз по-новому.
static var fixed_seed := 0

var room_id: StringName
var hero: Player
var nav: VillageNav
var rng := RandomNumberGenerator.new()
## Кто сейчас в комнате: id → Villager.
var crowd := {}
var spots: Array[VillageSpot] = []
var doors: Array[VillageDoor] = []

var _ready_to_live := false
var _tick := 0.0
var _chats: Array[Dictionary] = []
var _scared := -INF
var _greeted := -INF
var _time := 0.0
var _swinging := false
var _obstacle: NavigationObstacle3D


func _ready() -> void:
	room_id = (owner as Room).room_id
	if fixed_seed != 0:
		rng.seed = fixed_seed
	nav = get_node(^"Nav")
	spots.assign(get_node(^"Spots").get_children())
	doors.assign(get_node(^"Doors").get_children())
	Events.noise_made.connect(_on_noise)
	# Соседние узлы ещё решают, быть ли им (FlagShown): полотно — когда раскладка встала.
	_build.call_deferred()


func _build() -> void:
	if not is_inside_tree():
		return
	hero = get_tree().get_first_node_in_group(&"player") as Player
	nav.build(owner)
	# Героя обходят, как и друг друга.
	_obstacle = NavigationObstacle3D.new()
	_obstacle.radius = 0.5
	_obstacle.height = 1.8
	add_child(_obstacle)
	_obstacle.set_navigation_map(nav.map)


func _process(delta: float) -> void:
	if hero == null:
		return
	if not _ready_to_live:
		if nav.is_ready():
			_ready_to_live = true
			_settle()
		return
	_time += delta
	_obstacle.global_position = hero.global_position
	_obstacle.velocity = hero.velocity
	_watch_swings()
	_run_chats(delta)
	_tick -= delta
	if _tick <= 0.0:
		_tick = TICK
		_watch_foes()
		_call_roll()
		_match_chats()


func is_alive() -> bool:
	return _ready_to_live


# --- Кто здесь -------------------------------------------------------------

## Герой только вошёл: все, кому положено, уже на местах.
func _settle() -> void:
	for who in VillagerData.all():
		var now := who.now(GameState.play_seconds)
		if not who.in_village() or who.plan[now.index].room != room_id:
			continue
		var left: Array = _departed.get(who.id, [-INF, &""])
		var ago: float = GameState.play_seconds - left[0]
		if left[1] == room_id and ago >= 0.0 and ago < JUST_LEFT:
			_add(who).come_from(_came_through(who, now.index), now.index)
		else:
			_add(who).be_here(now.index)


## Перекличка: чей распорядок сменился, кому пора сюда.
func _call_roll() -> void:
	for who in VillagerData.all():
		if not who.in_village():
			continue
		var index: int = who.now(GameState.play_seconds).index
		if crowd.has(who.id):
			(crowd[who.id] as Villager).follow_plan(index)
		elif who.plan[index].room == room_id:
			_add(who).come_from(_came_through(who, index), index)


func _add(who: VillagerData) -> Villager:
	var one := Villager.new()
	one.setup(who, self)
	crowd[who.id] = one
	add_child(one)
	return one


## Вышел из комнаты.
func gone(one: Villager) -> void:
	break_chat(one)
	crowd.erase(one.data.id)
	_departed[one.data.id] = [GameState.play_seconds, one.data.plan[one.block].room]
	one.queue_free()


## Дверь, через которую он вошёл: из комнаты прежней строки распорядка.
func _came_through(who: VillagerData, index: int) -> VillageDoor:
	for back in range(1, who.plan.size()):
		var room: StringName = who.plan[posmod(index - back, who.plan.size())].room
		if room != room_id:
			return door_to(room)
	return null


func door_to(room: StringName) -> VillageDoor:
	for door in doors:
		if door.leads_to == room:
			return door
	return null


func house(id: StringName) -> VillageDoor:
	for door in doors:
		if door.house == id:
			return door
	return null


func nearest_door(from: Vector3) -> VillageDoor:
	var best: VillageDoor = null
	for door in doors:
		if best == null or from.distance_squared_to(door.global_position) < from.distance_squared_to(best.global_position):
			best = door
	return best


# --- Места -----------------------------------------------------------------

## Свободное место для одного из дел: с ношей — где её ждут, иначе — случайное, поближе и не то же, что только что.
func pick_spot(who: Villager, acts: Array) -> VillageSpot:
	var free := spots.filter(func(s: VillageSpot) -> bool: return s.is_open() and StringName(s.act) in acts)
	if who.burden != &"":
		var waiting := free.filter(func(s: VillageSpot) -> bool: return VillagerActs.ACTS[s.act].get("takes", &"") == who.burden)
		if not waiting.is_empty():
			return waiting[rng.randi() % waiting.size()]
		who.burden = &""
	free = free.filter(func(s: VillageSpot) -> bool: return not VillagerActs.ACTS[s.act].has("takes"))
	if free.is_empty():
		return null
	var weights := PackedFloat32Array()
	for s: VillageSpot in free:
		weights.append((0.12 if who.was_at(s) else 1.0) / (1.0 + who.global_position.distance_to(s.global_position) / 15.0))
	return free[rng.rand_weighted(weights)]


## Запасная точка: у какого-нибудь места.
func anywhere() -> Vector3:
	return spots[rng.randi() % spots.size()].global_position + Vector3(rng.randf_range(-1.0, 1.0), 0.0, 0.8)


# --- Герой -----------------------------------------------------------------

func hero_near(at: Vector3, within: float) -> bool:
	return absf(hero.global_position.x - at.x) <= within and absf(hero.global_position.y - at.y) < 3.0


func hero_walks_by(at: Vector3, within: float) -> bool:
	return hero_near(at, within) and hero.state == Player.State.MOVE and absf(hero.velocity.x) > 1.0


## Точка на шаг позади героя и чуть глубже.
func behind_hero() -> Vector3:
	return nav.on_ground(hero.global_position + Vector3(-hero.facing * 1.6, 0.0, -1.0))


func may_greet() -> bool:
	return _time - _greeted >= GREET_GAP and is_quiet()


## Никто ничего не говорит: реплики над головами не накладываются друг на друга.
func is_quiet() -> bool:
	return crowd.values().all(func(one: Villager) -> bool: return not one.body.is_saying())


func greeted() -> void:
	_greeted = _time


## Каждый новый замах рядом — испуг.
func _watch_swings() -> void:
	var swings := hero.state in SWINGS
	if swings and not _swinging:
		for one: Villager in crowd.values():
			if hero_near(one.global_position, SWING_RANGE) and one.global_position.z > -Villager.TALK_DEPTH:
				_scared = _time
				one.startle(hero.global_position)
	_swinging = swings


## Враг в бою рядом — все по домам, и смелые тоже.
func _watch_foes() -> void:
	for foe in get_tree().get_nodes_in_group(&"enemy"):
		if foe is Dummy and foe.state not in QUIET:
			for one: Villager in crowd.values():
				if one.global_position.distance_to(foe.global_position) < FOE_RANGE:
					_scared = _time
					one.flee()


func is_calm() -> bool:
	return _time - _scared >= CALM_AFTER


func _on_noise(at: Vector3, radius: float) -> void:
	for one: Villager in crowd.values():
		if one.global_position.distance_to(at) < radius:
			one.prick_up(at)


# --- Болтовня --------------------------------------------------------------

func _match_chats() -> void:
	if not is_quiet():
		return
	var free := crowd.values().filter(func(one: Villager) -> bool: return one.can_chat())
	for i in free.size():
		for j in range(i + 1, free.size()):
			var a: Villager = free[i]
			var b: Villager = free[j]
			if a.can_chat() and b.can_chat() and a.global_position.distance_to(b.global_position) < CHAT_RANGE \
					and rng.randf() < CHAT_CHANCE * a.data.sociable * b.data.sociable * 2.0:
				start_chat(a, b)


func start_chat(a: Villager, b: Villager) -> void:
	var talk := VillageTalk.pick(a.data.id, b.data.id, rng)
	if talk.is_empty():
		return
	# Первую реплику говорит тот, чья она.
	if talk.has("who") and talk.who[0] != a.data.id:
		var swap := a
		a = b
		b = swap
	a.start_chat(b)
	b.start_chat(a)
	_chats.append({"pair": [a, b], "lines": talk.lines, "at": 0, "left": CHAT_GAP})


func _run_chats(delta: float) -> void:
	for chat: Dictionary in _chats.duplicate():
		chat.left -= delta
		if chat.left > 0.0:
			continue
		if chat.at >= chat.lines.size():
			_end_chat(chat)
			continue
		var text: String = chat.lines[chat.at]
		for i in 2:
			(chat.pair[i] as Villager).speaking = i == chat.at % 2
		(chat.pair[chat.at % 2] as Villager).say(text)
		chat.left = VillagerBody.say_time(text) + CHAT_GAP
		chat.at += 1


func break_chat(one: Villager) -> void:
	for chat: Dictionary in _chats.duplicate():
		if one in chat.pair:
			_end_chat(chat)


func _end_chat(chat: Dictionary) -> void:
	_chats.erase(chat)
	for one: Villager in chat.pair:
		one.end_chat()


func _unhandled_key_input(event: InputEvent) -> void:
	if OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_F6:
		VillagerBody.show_clips = not VillagerBody.show_clips
