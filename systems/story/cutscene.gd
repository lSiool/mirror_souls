class_name Cutscene
extends Node
## Катсцена на движке (§9): общий набор шагов вместо своей цепочки await в каждой комнате.
##
##     var cut := Cutscene.begin(self, &"smith_wakes", true)   # true — можно пропустить
##     if cut == null: return                                   # идёт другая сцена
##     cut.bars(true)
##     cut.freeze()
##     await cut.cam(boss.global_position, 1.25, 0.6)
##     cut.say("Кузнец поднимает голову.")
##     await cut.wait(1.5)
##     await cut.talk(&"smith_intro")
##     cut.end()                                                # вернёт героя, камеру, полосы
##
## Пропуск — удержать «взаимодействие» SKIP_HOLD секунд: все ждущие шаги (wait, cam, fade, cards,
## talk) с этого мига возвращаются сразу, а обычные строки сценария по-прежнему выполняются. Поэтому
## всё, что сцена меняет в мире (флаги, враги, двери), пишется обычными строками между шагами —
## после пропуска мир окажется в том же состоянии, что и после просмотра.
## Свои ожидания (анимация врага) оборачивать: await cut.until(enemy.done, 3.0).
## Узел живёт у Story, пока сцена идёт; Story.busy на это время выставлен.

signal skip_requested
signal ended

const SKIP_HOLD := 1.0

var id: StringName
var skippable := false
var skipped := false
## Флаг «сыграна»: ставится в end(). Пусто — сцену можно сыграть снова.
var played_flag: StringName

var _held := 0.0
var _bars := false
var _froze := false
var _cam := false
var _zoomed := false
var _faded := false
var _done := false


## Начать катсцену. null — уже идёт диалог или другая сцена (или эта уже сыграна, если дан played).
## urgent — сцена, которую нельзя отложить (вступление босса, конец боя): идущий диалог обрывается,
## прежняя сцена завершается. Узел from — хозяин: ушёл из дерева (комната выгружена) — сцена кончается.
static func begin(from: Node, scene_id: StringName, can_skip := false, played: StringName = &"",
		urgent := false) -> Cutscene:
	if not from.is_inside_tree():
		return null
	if played != &"" and GameState.has_flag(played):
		return null
	if Story.busy and urgent:
		Story.interrupt()
	if Story.busy:
		return null
	var cut := Cutscene.new()
	cut.id = scene_id
	cut.skippable = can_skip
	cut.played_flag = played
	cut.name = "Cutscene_%s" % scene_id
	cut.process_mode = Node.PROCESS_MODE_ALWAYS
	Story.add_child(cut)
	from.tree_exiting.connect(cut.end, CONNECT_ONE_SHOT)
	Story.cutscene = cut
	Story._begin(scene_id)
	return cut


func _process(delta: float) -> void:
	if not skippable or skipped or _done:
		return
	_held = _held + delta if Input.is_action_pressed("interact") else 0.0
	if _held >= SKIP_HOLD:
		skip()


## Пропустить: ждущие шаги больше не ждут.
func skip() -> void:
	if skipped or _done:
		return
	skipped = true
	Story.stop_talk()
	skip_requested.emit()


# --- Шаги без ожидания -------------------------------------------------------

## Кинополосы сверху и снизу.
func bars(on: bool, time := 0.5) -> void:
	_bars = on
	var hud := _hud()
	if hud:
		hud.cinematic(on, 0.0 if skipped else time)


## Герой в руках сцены: стоит (по умолчанию), лежит или сидит. Обратно — end() или release().
## settle = false — только отнять управление, не трогая состояние и место героя (сцена с первого
## кадра комнаты, когда он ещё не встал на пол).
func freeze(lie := false, sit := false, settle := true) -> void:
	var hero := _hero()
	if hero == null or hero.is_dead():
		return
	_froze = true
	if settle:
		hero.knock_down(lie, sit)
	else:
		hero.frozen = true
		hero.lying = lie and not sit
		hero.sitting = sit


## Увеличение камеры без смены точки (камера по-прежнему идёт за героем).
func zoom(factor: float, time := 0.6) -> void:
	var rig := _camera()
	if rig:
		_zoomed = true
		rig.zoom(factor, 0.0 if skipped else time)


func release() -> void:
	var hero := _hero()
	if _froze and hero and not hero.is_dead():
		hero.stand_up()
	_froze = false


## Герой смотрит на точку.
func face(at: Vector3) -> void:
	var hero := _hero()
	if hero and at.x != hero.global_position.x:
		hero.facing = signf(at.x - hero.global_position.x)


## Строка над HUD (не окно диалога): ремарка, выкрик.
func say(text: String) -> void:
	Events.message.emit(text)


# --- Шаги с ожиданием (await) --------------------------------------------------

func wait(time: float) -> void:
	var left := time
	while left > 0.0 and not skipped and is_inside_tree():
		await get_tree().process_frame
		left -= get_process_delta_time()


## Камера держит точку at (мир) с увеличением factor; ждёт, пока доедет.
func cam(at: Vector3, factor := 1.0, time := 0.6) -> void:
	var rig := _camera()
	if rig == null:
		return
	_cam = true
	var blend := 0.0 if skipped else time
	rig.hold(at + Vector3(0.0, rig.height_offset, 0.0), blend)
	rig.zoom(factor, blend)
	await wait(time)


## Камера возвращается к герою.
func cam_back(time := 0.6) -> void:
	var rig := _camera()
	if rig and _cam:
		rig.release_hold(0.0 if skipped else time)
		rig.zoom(1.0, 0.0 if skipped else time)
	_cam = false
	await wait(time)


## Затемнение экрана: alpha 1 — чёрный, 0 — светло.
func fade(alpha: float, time := 0.6) -> void:
	var hud := _hud()
	if hud == null:
		return
	_faded = alpha > 0.0
	hud.fade_to(alpha, 0.0 if skipped else time)
	await wait(time)


## Строки на чёрном, по одной (заставка, «прошло время»).
func cards(lines: PackedStringArray) -> void:
	var hud := _hud()
	if hud and not skipped:
		await hud.play_cards(lines)


## Диалог внутри сцены.
func talk(timeline: StringName) -> void:
	if not skipped:
		await Story.talk(timeline)


## Своё ожидание: сигнал или пропуск, не дольше limit секунд (страховка от зависшей сцены).
func until(what: Signal, limit := 10.0) -> void:
	var state := {"done": false}
	var mark := func(_a: Variant = null, _b: Variant = null) -> void: state.done = true
	what.connect(mark, CONNECT_ONE_SHOT)
	var left := limit
	while not state.done and not skipped and left > 0.0 and is_inside_tree():
		await get_tree().process_frame
		left -= get_process_delta_time()
	if what.is_connected(mark):
		what.disconnect(mark)


# --- Конец -------------------------------------------------------------------

## Вернуть мир игроку: полосы, герой, камера, затемнение; поставить флаг «сыграна».
## restore = false — мир не трогать: сцену подхватывает другой код (RoomManager.wake_up уводит в
## затемнение и сам вернёт героя и кадр). blend — за сколько возвращается камера.
func end(restore := true, blend := 0.6) -> void:
	if _done:
		return
	_done = true
	if restore and is_inside_tree():
		if _bars:
			bars(false)
		release()
		var rig := _camera()
		if rig and _cam:
			rig.release_hold(0.0 if skipped else blend)
		if rig and (_cam or _zoomed):
			rig.zoom(1.0, 0.0 if skipped else blend)
		var hud := _hud()
		if hud and _faded:
			hud.fade_to(0.0, 0.4)
	if played_flag != &"":
		GameState.set_flag(played_flag)
	if Story.cutscene == self:
		Story.cutscene = null
		Story._end(id)
	ended.emit()
	queue_free()


func _hero() -> Player:
	return get_tree().get_first_node_in_group(&"player") as Player


func _camera() -> CameraRig:
	return get_tree().get_first_node_in_group(&"camera_rig") as CameraRig


func _hud() -> Hud:
	return get_tree().get_first_node_in_group(&"hud") as Hud
