extends "res://tests/smoke_test.gd"
## Каркас наборов тестов: один набор — одна механика, свой процесс Godot и секунды-минуты вместо
## сквозного смоук-теста. Помощники (put, walk_to, press, check, room_node…) — от смоук-теста;
## сам он не меняется. Набор — скрипт tests/suites/<имя>_suite.gd, наследник этого каркаса:
## задаёт start_room / time_limit в _init() и пишет проверки в body().
## Запуск: python tools/run_tests.py [--only имя]  или
## godot --headless --path . res://tests/run_suite.tscn -- suite=<имя>
## В конце — «RESULT: PASS|FAIL|ERROR|TIMEOUT», коды выхода 0 / 1 / 2 / 3.
##
## Что каркас делает сам:
## - сторож по времени: набор не висит после ошибки скрипта (корутина не вернулась — quit не вызван);
## - ловец ошибок скриптов: первая же SCRIPT ERROR кончает набор с кодом 2;
## - инварианты каждый физический кадр: позиции конечны, никто не провалился сквозь мир;
## - детектор зависания: герой или враг сидит в состоянии дольше STATE_LIMITS — провал набора.

## Сколько секунд герой может провести в состоянии подряд. Нет в таблице — без предела
## (MOVE, DEAD и те, что держат кнопкой: блок, лук, вис, лестница, лазание).
const PLAYER_LIMITS := {
	Player.State.ROLL: 3.0, Player.State.ATTACK: 6.0, Player.State.PLUNGE: 8.0, Player.State.SLIDE: 30.0,
	Player.State.HURT: 4.0, Player.State.GUARD_BROKEN: 4.0, Player.State.CRITICAL: 8.0,
	Player.State.LEDGE_CLIMB: 4.0, Player.State.DRINK: 5.0, Player.State.CHARGE: 20.0,
	Player.State.THROW: 5.0, Player.State.CAST: 8.0, Player.State.HOOK: 10.0,
}
## То же для врагов. Без предела — DORMANT, PATROL, CHASE, INVESTIGATE, DEAD.
const ENEMY_LIMITS := {
	Dummy.State.WINDUP: 8.0, Dummy.State.ATTACK: 6.0, Dummy.State.RECOVER: 8.0, Dummy.State.STAGGER: 5.0,
	Dummy.State.OFF_BALANCE: 10.0, Dummy.State.CRITICAL_HIT: 8.0, Dummy.State.KNOCKDOWN: 10.0,
	Dummy.State.FLINCH: 4.0, Dummy.State.BLINDED: 20.0,
}
## Ниже этой высоты живых не бывает: герой гибнет на Player.KILL_Y, враги — не глубже своих ям.
const WORLD_FLOOR := -200.0
const MAX_VIOLATIONS := 20

## Комната, в которой набор начинает (пусто — комната-прототип, как у смоук-теста).
var start_room: StringName = &"room_001"
## Сторож: столько секунд настоящего времени на весь набор.
var time_limit := 240.0
## Оружие героя на старте (пусто — безоружен, как деревенский парень).
var start_weapon: StringName = &"sword"
## Наборы, где враги стоят подолгу нарочно, выключают детектор зависания.
var watch_stuck := true

var violations: Array[String] = []
var _began_ms := 0
var _done := false
var _catcher: ErrorCatcher
## узел → [состояние, кадр входа]
var _since := {}


## Ловит ошибки движка: тест после ошибки скрипта не дойдёт до quit сам.
class ErrorCatcher extends Logger:
	var hit := ""
	var _lock := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_SCRIPT:
			return
		_lock.lock()
		if hit == "":
			hit = "%s:%d %s — %s %s" % [file, line, function, code, rationale]
		_lock.unlock()

	func taken() -> String:
		_lock.lock()
		var text := hit
		_lock.unlock()
		return text


func run() -> void:
	_began_ms = Time.get_ticks_msec()
	_catcher = ErrorCatcher.new()
	OS.add_logger(_catcher)
	print("== Набор: ", name)
	await setup()
	await body()
	finish()


## Проверки набора.
func body() -> void:
	pass


## Как у смоук-теста, но комната и оружие — свои.
func setup() -> void:
	main = load("res://main.tscn").instantiate()
	GameState.saves_enabled = false
	if start_weapon != &"":
		GameState.weapon_id = start_weapon
		GameState.own_weapon(start_weapon)
		GameState.set_flag(&"got_sword")
	main.get_node("RoomManager").start_room = start_room
	get_tree().root.add_child.call_deferred(main)
	await get_tree().process_frame
	_bind()
	await seconds(0.5)


func _bind() -> void:
	player = main.get_node("Player")
	rooms = main.get_node("RoomManager")
	game_state = GameState
	sfx = Sfx
	player.attack_step_started.connect(func(st: AttackStep, i: int, _t: int) -> void:
		steps_seen.append(i)
		last_step = st)
	Events.message.connect(_on_message)
	rooms.hud.popup.blocks_interact = false
	player.arrow_fired.connect(func(a: Arrow) -> void:
		last_arrow = a
		last_arrow_speed = a.velocity.length())


func _on_message(text: String) -> void:
	messages.append(text)


## Чистая игра в комнате room: мир и герой — как в начале, прежняя сцена убрана.
func fresh(room: StringName, weapon: StringName = &"sword") -> void:
	release_all()
	Story.interrupt()
	if Events.message.is_connected(_on_message):
		Events.message.disconnect(_on_message)
	if main != null and is_instance_valid(main):
		main.queue_free()
		await frames(2)
	_since.clear()
	messages.clear()
	Engine.time_scale = 1.0
	GameState.reset()
	start_room = room
	start_weapon = weapon
	await setup()
	player.stats.reset_progress()
	player.restore()


func finish() -> void:
	if _done:
		return
	if _failed_on_error():
		return
	_done = true
	release_all()
	for text in violations:
		failures += 1
		print("  FAIL инвариант: ", text)
	_end("PASS" if failures == 0 else "FAIL", 1 if failures else 0)


func _end(result: String, code: int) -> void:
	_done = true
	print("RESULT: %s (%d failures, %.0f s)" % [result, failures, (Time.get_ticks_msec() - _began_ms) / 1000.0])
	get_tree().quit(code)


func _process(_delta: float) -> void:
	if _done or _catcher == null:
		return
	if _failed_on_error():
		return
	if (Time.get_ticks_msec() - _began_ms) / 1000.0 > time_limit:
		print("  TIMEOUT набор идёт дольше %.0f с" % time_limit)
		failures += 1
		_end("TIMEOUT", 3)


## Ошибка скрипта обрывает функцию, но не набор: body() «вернулась» — проверяем и перед итогом.
func _failed_on_error() -> bool:
	var error := _catcher.taken() if _catcher != null else ""
	if error == "":
		return false
	print("  ERROR скрипт: ", error)
	failures += 1
	_end("ERROR", 2)
	return true


func _physics_process(delta: float) -> void:
	super(delta)
	if _done or player == null or not is_instance_valid(player):
		return
	_watch(player, player.global_position, player.state, PLAYER_LIMITS, Player.State.keys(), player.is_dead())
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Dummy
		if enemy != null and enemy.is_inside_tree():
			_watch(enemy, enemy.global_position, enemy.state, ENEMY_LIMITS, Dummy.State.keys(),
				enemy.state == Dummy.State.DEAD)


func _watch(who: Node, at: Vector3, state: int, limits: Dictionary, names: Array, dead: bool) -> void:
	if not at.is_finite():
		_violate("%s: позиция не число (%s)" % [who.name, names[state]])
	elif not dead and at.y < WORLD_FLOOR:
		_violate("%s: провалился сквозь мир, y = %.0f" % [who.name, at.y])
	if not watch_stuck:
		return
	var frame := Engine.get_physics_frames()
	var seen: Array = _since.get(who, [])
	if seen.is_empty() or seen[0] != state:
		_since[who] = [state, frame]
		return
	if limits.has(state) and (frame - int(seen[1])) / 60.0 > float(limits[state]):
		_violate("%s завис в %s дольше %.0f с" % [who.name, names[state], limits[state]])
		_since[who] = [state, frame]


func _violate(text: String) -> void:
	if violations.size() < MAX_VIOLATIONS and not violations.has(text):
		violations.append(text)
