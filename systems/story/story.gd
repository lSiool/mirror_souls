extends Node
## Сюжет (§9): диалоги, выбор и катсцены одним инструментом. Как пользоваться — docs/STORY_TOOLKIT.md.
##
## - Диалог: Story.talk(&"имя") играет таймлайн Dialogic data/story/timelines/<имя>.dtl; герой на это
##   время стоит (Player.in_menu). NPC с Npc.timeline зовёт это сам. Обычные реплики жителя — Story.tell().
## - Подача (вариант A, автор, 2026-12-27): субтитры внизу, камера подходит к говорящим, полосы HUD прячутся.
##   Мир не замирает: ударили — разговор обрывается; «перекат» или Esc — уйти, не дослушав (leave).
## - Память сюжета — только флаги GameState (их же пишет сохранение): таймлайны читают и ставят их
##   напрямую — «if GameState.has_flag("…")», «do GameState.set_flag("…")». Переменные и сохранения
##   самого Dialogic не используются.
## - Ключевой выбор: Story.choose(&"ilva", &"spare") — навсегда, флагом choice_ilva_spare;
##   мир читает его как любой флаг (FlagShown, Npc.appear_flag, RoomDoor) или через Story.chose().
## - Катсцена: Cutscene.begin(...) — шаги (полосы, камера, пауза, реплика, диалог) и пропуск.
## - busy — идёт диалог или катсцена: меню паузы не открывается, второй диалог не начинается.

signal started(what: StringName)
signal finished(what: StringName)

const TIMELINES := "res://data/story/timelines/%s.dtl"
const CHOICE_FLAG := "choice_%s_%s"
## После диалога та же кнопка «взаимодействие» не начинает его заново.
const REPEAT_GUARD := 0.35
## Разговор с жителем: во сколько раз ближе камера, за сколько подходит и сколько ждёт, прежде чем отойти:
## игрок часто сразу говорит дальше, и кадр не должен дёргаться.
const CLOSE_UP := 0.6
const CLOSE_TIME := 0.5
const CLOSE_LINGER := 0.7
## Важный выбор нельзя сделать случайно, пролистывая реплики: столько секунд варианты не нажимаются.
const ASK_GUARD := 0.7
const CHOICE_GUARD := 0.2

## Идёт диалог или катсцена.
var busy := false
## Что сейчас идёт (имя таймлайна или катсцены).
var current: StringName
var box: DialogueBox
## Текущая катсцена (Cutscene), если идёт.
var cutscene: Node
## Герой рассматривает хижину (HutView): фразы о вещах звучат поверх, камеру и героя ведёт просмотр.
var viewing: HutView

var _quiet_until := 0.0
var _clock := 0.0
## Что сделать, когда идущий диалог кончится (лавка, сцена «деревня отстроилась»): по порядку.
var _after_talk: Array[Callable] = []
## Разговор дослушан: не ушли и не оборвали.
var _heard := true
## Камера подошла к говорящим; номер подхода — чтобы запоздалый отход не сорвал новый разговор.
var _close := false
var _close_id := 0
## Героя остановили или отпустили — номер раза: запоздалая подсказка не зажжётся поверх нового разговора.
var _hold_id := 0
var shop_menu: ShopMenu


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Вариант ответа подтверждает та же кнопка, что листает реплики.
	Dialogic.Choices.use_input_action = true


## Говорящих без своего файла (.dch) Dialogic создаёт на лету и кладёт сами ресурсы в настройки
## проекта; с ними Godot падает при выходе (настройки умирают позже скриптов). Убираем за ним.
func _exit_tree() -> void:
	const KEY := "dialogic/directories/dch_directory"
	var known: Dictionary = ProjectSettings.get_setting(KEY, {})
	for id: Variant in known.keys():
		if not known[id] is String:
			known.erase(id)
	ProjectSettings.set_setting(KEY, known)


# --- Диалоги ---------------------------------------------------------------

func has_timeline(timeline: StringName) -> bool:
	return ResourceLoader.exists(TIMELINES % timeline)


## Сыграть диалог. Ждётся: await Story.talk(&"smith"). Занято или таймлайна нет — сразу возврат (false).
## who — житель, с которым говорят: камера подходит к нему. Возвращает, дослушан ли разговор до конца.
func talk(timeline: StringName, who: Npc = null) -> bool:
	if not has_timeline(timeline):
		push_warning("Story: нет таймлайна %s" % (TIMELINES % timeline))
		return false
	return await _play(timeline, load(TIMELINES % timeline), who)


## Житель говорит сам, герой молчит (§9): длинное делится на страницы (DialogueBox.pages).
## Возвращает, дослушан ли до конца.
func tell(who: Npc, text: String) -> bool:
	var script := DialogicTimeline.new()
	script.from_text("\n".join(Array(DialogueBox.pages(text)).map(
		func(page: String) -> String: return "\"%s\": %s" % [who.npc_name, page])))
	return await _play(&"tell", script, who)


func _play(what: StringName, script: DialogicTimeline, who: Npc) -> bool:
	if not can_talk():
		return false
	var inside := _is_led()
	if not inside:
		_begin(what)
		_come_close(who)
	_heard = true
	_hold_hero(true)
	_open_box()
	box.ask("")
	Dialogic.Choices.block_delay = CHOICE_GUARD
	# Плашка имени с прошлого диалога: рассказчик без имени сам её не очистит.
	Dialogic.Text.update_name_label(null, true)
	Dialogic.start_timeline(script)
	await Dialogic.timeline_ended
	var heard := _heard
	# Отложенное таймлайном (лавка, сцена): диалог кончен, герой всё ещё не действует.
	var later := _after_talk.duplicate()
	_after_talk.clear()
	if not inside:
		_end(what)
	for action: Callable in later:
		await action.call()
	if viewing == null:
		_hold_hero(false)
	if not inside:
		_step_back()
	return heard


## Можно ли начать диалог сейчас.
func can_talk() -> bool:
	return Dialogic.current_timeline == null and _now() >= _quiet_until and (not busy or _is_led())


## Камеру и героя уже ведёт другой: катсцена или просмотр хижины.
func _is_led() -> bool:
	return cutscene != null or viewing != null


## Герой думает про себя: строка без имени (HutView). Возвращает, дочитана ли.
func think(text: String) -> bool:
	var script := DialogicTimeline.new()
	script.from_text("\n".join(DialogueBox.pages(text.replace(":", "\\:"))))
	return await _play(&"think", script, null)


## Герой рассматривает хижину: стоит, полосы и подсказки спрятаны, меню паузы не открыть.
func begin_view(view: HutView) -> void:
	viewing = view
	_begin(&"hut_view")
	_show_hud(false)
	_hold_hero(true)


## Отошёл. Та же кнопка («перекат») не должна сразу сработать в игре — герой свободен чуть позже.
func end_view(at_once := false) -> void:
	viewing = null
	_end(&"hut_view")
	_show_hud(true)
	if not at_once:
		await get_tree().create_timer(REPEAT_GUARD).timeout
	if not busy:
		_hold_hero(false)


## О чём герой решает — строка над вариантами ответа; пишется в таймлайне перед репликой с выбором.
## Такой выбор не нажать случайно, пролистывая реплики (ASK_GUARD).
func ask(about: String) -> void:
	box.ask(about)
	Dialogic.Choices.block_delay = ASK_GUARD


## Игрок уходит, не дослушав. false — уйти нельзя: разговор ведёт катсцена (у неё свой пропуск).
func leave() -> bool:
	if cutscene != null or Dialogic.current_timeline == null:
		return false
	_heard = false
	Dialogic.end_timeline()
	return true


## Оборвать идущий диалог (катсцену пропустили, героя ударили или он погиб).
func stop_talk() -> void:
	_heard = false
	_after_talk.clear()
	if shop_menu != null and shop_menu.is_open:
		shop_menu.close()
	if Dialogic.current_timeline != null:
		Dialogic.end_timeline()


## Освободить сюжет немедленно: оборвать диалог и завершить идущую катсцену (срочная сцена, гибель).
func interrupt() -> void:
	stop_talk()
	if viewing != null:
		viewing.close(true)
	if cutscene != null and is_instance_valid(cutscene):
		cutscene.end()


# --- Выбор и флаги ---------------------------------------------------------

## Ключевой выбор сюжета: навсегда и один раз. Повторный выбор того же id ничего не меняет.
func choose(id: StringName, option: StringName) -> void:
	if choice_of(id) == &"":
		GameState.set_flag(StringName(CHOICE_FLAG % [id, option]))


func chose(id: StringName, option: StringName) -> bool:
	return GameState.has_flag(StringName(CHOICE_FLAG % [id, option]))


## Сделан ли выбор id (любой вариант).
func made(id: StringName) -> bool:
	return choice_of(id) != &""


## Что выбрано по id; пусто — выбора ещё не было.
func choice_of(id: StringName) -> StringName:
	var prefix := CHOICE_FLAG % [id, ""]
	for flag: StringName in GameState.flags:
		if String(flag).begins_with(prefix) and GameState.flags[flag]:
			return StringName(String(flag).trim_prefix(prefix))
	return &""


# --- Помощники для таймлайнов («do Story.give("flask")») ---------------------

func give(item: StringName, count := 1) -> void:
	GameState.add_item(item, count)


## Оружие герою: в пустые руки или в сумку.
func give_weapon(id: StringName) -> void:
	GameState.take_weapon(id, _hero())


func can_pay(echoes: int) -> bool:
	return GameState.echoes >= echoes


## Заплатить отзвуками. false — не хватило, ничего не списано.
func pay(echoes: int) -> bool:
	if not can_pay(echoes):
		return false
	GameState.add_echoes(-echoes)
	return true


## Открыть лавку (data/shops/<id>.tres). Из таймлайна — откроется, когда реплики кончатся;
## ждётся: await Story.shop(&"smith"). Герой на это время стоит, сюжет занят.
func shop(id: StringName) -> void:
	if Dialogic.current_timeline != null:
		_after_talk.append(_shop_session.bind(id))
		return
	await _shop_session(id)
	_hold_hero(false)


func _shop_session(id: StringName) -> void:
	if busy:
		return
	_begin(id)
	_hold_hero(true)
	# Окно торговца — на весь экран, как меню осколка: полосы и подсказки под ним не нужны.
	_show_hud(false)
	await _run_shop(id)
	_show_hud(true)
	_end(id)


## Пожертвовать на восстановление деревни (§8.3). Новая стадия — после диалога короткая сцена:
## затемнение, «прошло время», комната перестраивается на глазах. Возвращает, сколько ушло.
func donate(amount: int) -> int:
	var given := mini(amount, GameState.echoes)
	var stage := GameState.donate(given)
	if stage > 0:
		_after_talk.append(_village_grows.bind(stage))
	return given


## Строка-реплика вне окна диалога (как бормотание жителей): всплывает над HUD.
func say(text: String) -> void:
	Events.message.emit(text)


func _run_shop(id: StringName) -> void:
	var data := ShopData.by_id(id)
	if data == null:
		push_warning("Story: нет лавки %s" % id)
		return
	if shop_menu == null or not is_instance_valid(shop_menu):
		shop_menu = ShopMenu.new()
		add_child(shop_menu)
	shop_menu.open(data)
	await shop_menu.closed


const STAGE_LINES := ["", "Во дворе поднялись леса: часовню латают.", "Над двором новая кровля.",
	"В кузне снова стучит молот.", "Во двор вернулись люди. Деревня живёт."]


func _village_grows(stage: int) -> void:
	var cut := Cutscene.begin(self, &"village_grows")
	if cut == null:
		say(STAGE_LINES[stage])
		return
	cut.freeze()
	await cut.fade(1.0, 0.8)
	await cut.cards(PackedStringArray(["Прошло время…"]))
	Events.room_refresh_requested.emit()
	await cut.fade(0.0, 1.0)
	cut.say(STAGE_LINES[clampi(stage, 0, STAGE_LINES.size() - 1)])
	cut.end()
	Events.save_requested.emit()


# --- Внутреннее --------------------------------------------------------------

func _begin(what: StringName) -> void:
	# Катсцена и просмотр ведут камеру сами.
	if _is_led():
		_let_go(0.3)
	busy = true
	current = what
	started.emit(what)


func _end(what: StringName) -> void:
	busy = false
	current = &""
	_quiet_until = _now() + REPEAT_GUARD
	finished.emit(what)


func _open_box() -> void:
	if box == null or not is_instance_valid(box):
		box = DialogueBox.new()
		add_child(box)


## Разговор с человеком: герой поворачивается к нему, камера подходит, полосы HUD прячутся.
func _come_close(who: Npc) -> void:
	var hero := _hero()
	var rig := get_tree().get_first_node_in_group(&"camera_rig") as CameraRig
	if who == null or not who.is_figure() or hero == null or rig == null:
		return
	var at := who.reach_point()
	if absf(at.x - hero.global_position.x) > 0.15:
		hero.facing = signf(at.x - hero.global_position.x)
	_close = true
	_close_id += 1
	_show_hud(false)
	rig.hold(Vector3((hero.global_position.x + at.x) * 0.5, at.y - 0.35 + rig.height_offset, 0.0), CLOSE_TIME)
	rig.zoom(CLOSE_UP, CLOSE_TIME)


func _step_back() -> void:
	var mine := _close_id
	if _close:
		await get_tree().create_timer(CLOSE_LINGER).timeout
		if mine == _close_id:
			_let_go(CLOSE_TIME)


func _let_go(time: float) -> void:
	if not _close:
		return
	_close = false
	var rig := get_tree().get_first_node_in_group(&"camera_rig") as CameraRig
	if rig:
		rig.release_hold(time)
		rig.zoom(1.0, time)
	_show_hud(true)


func _show_hud(on: bool) -> void:
	var hud := get_tree().get_first_node_in_group(&"hud") as Hud
	if hud:
		hud.show_gameplay(on)


## Мир не стоит: ударили посреди разговора или у прилавка — герой снова действует.
func _on_hero_hurt(_amount: float) -> void:
	if cutscene == null:
		stop_talk()
		if viewing != null:
			viewing.close(true)


func _hold_hero(on: bool) -> void:
	var hero := _hero()
	if hero:
		hero.in_menu = on
		if on and not hero.health.damaged.is_connected(_on_hero_hurt):
			hero.health.damaged.connect(_on_hero_hurt)
		elif not on and hero.health.damaged.is_connected(_on_hero_hurt):
			hero.health.damaged.disconnect(_on_hero_hurt)
	# Подсказка «[E] Поговорить» под окном диалога или лавки не нужна, а после — ждёт, пока реплика погаснет.
	_hold_id += 1
	var mine := _hold_id
	if not on:
		await get_tree().create_timer(REPEAT_GUARD).timeout
	if mine == _hold_id:
		Events.prompt_hidden.emit(on)


func _hero() -> Player:
	return get_tree().get_first_node_in_group(&"player") as Player


## Часы игры, а не компьютера: те же, что у таймеров и анимаций. На медленной машине они расходились — кнопка
## не начинала разговор, хотя реплика уже погасла.
func _now() -> float:
	return _clock


func _process(delta: float) -> void:
	_clock += delta
