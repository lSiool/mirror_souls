extends Node
## Сюжет (§9): диалоги, выбор и катсцены одним инструментом. Как пользоваться — docs/STORY_TOOLKIT.md.
##
## - Диалог: Story.talk(&"имя") играет таймлайн Dialogic data/story/timelines/<имя>.dtl; герой на это
##   время стоит (Player.in_menu). NPC с Npc.timeline зовёт это сам.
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

## Идёт диалог или катсцена.
var busy := false
## Что сейчас идёт (имя таймлайна или катсцены).
var current: StringName
var box: DialogueBox
## Текущая катсцена (Cutscene), если идёт.
var cutscene: Node

var _quiet_until := 0.0
## Что сделать, когда идущий диалог кончится (лавка, сцена «деревня отстроилась»): по порядку.
var _after_talk: Array[Callable] = []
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
func talk(timeline: StringName) -> bool:
	if not can_talk() or not has_timeline(timeline):
		if not has_timeline(timeline):
			push_warning("Story: нет таймлайна %s" % (TIMELINES % timeline))
		return false
	var inside := cutscene != null
	if not inside:
		_begin(timeline)
	_hold_hero(true)
	_open_box()
	# Плашка имени с прошлого диалога: рассказчик без имени сам её не очистит.
	Dialogic.Text.update_name_label(null, true)
	Dialogic.start_timeline(TIMELINES % timeline)
	await Dialogic.timeline_ended
	# Отложенное таймлайном (лавка, сцена): диалог кончен, герой всё ещё не действует.
	var later := _after_talk.duplicate()
	_after_talk.clear()
	if not inside:
		_end(timeline)
	for action: Callable in later:
		await action.call()
	_hold_hero(false)
	return true


## Можно ли начать диалог сейчас.
func can_talk() -> bool:
	return Dialogic.current_timeline == null and _now() >= _quiet_until and (not busy or cutscene != null)


## Оборвать идущий диалог (катсцену пропустили, герой погиб).
func stop_talk() -> void:
	_after_talk.clear()
	if shop_menu != null and shop_menu.is_open:
		shop_menu.close()
	if Dialogic.current_timeline != null:
		Dialogic.end_timeline()


## Освободить сюжет немедленно: оборвать диалог и завершить идущую катсцену (срочная сцена, гибель).
func interrupt() -> void:
	stop_talk()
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
	Events.item_found.emit(item)


## Оружие в руки героя (и в его арсенал).
func give_weapon(id: StringName) -> void:
	var hero := _hero()
	if hero:
		hero.equip(id)
	else:
		GameState.own_weapon(id)
	Events.item_found.emit(id)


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
	await _run_shop(id)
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
	var rooms := get_tree().get_first_node_in_group(&"room_manager") as RoomManager
	var cut := Cutscene.begin(self, &"village_grows")
	if cut == null:
		say(STAGE_LINES[stage])
		return
	cut.freeze()
	await cut.fade(1.0, 0.8)
	await cut.cards(PackedStringArray(["Прошло время…"]))
	if rooms:
		rooms.refresh_room()
	await cut.fade(0.0, 1.0)
	cut.say(STAGE_LINES[clampi(stage, 0, STAGE_LINES.size() - 1)])
	cut.end()
	if rooms:
		rooms.save_now()


# --- Внутреннее --------------------------------------------------------------

func _begin(what: StringName) -> void:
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


func _hold_hero(on: bool) -> void:
	var hero := _hero()
	if hero:
		hero.in_menu = on
	# Подсказка «[E] Поговорить» под окном диалога или лавки не нужна.
	var hud := get_tree().get_first_node_in_group(&"hud") as Hud
	if hud:
		hud.prompt_label.visible = not on


func _hero() -> Player:
	return get_tree().get_first_node_in_group(&"player") as Player


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
