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
	Dialogic.start_timeline(TIMELINES % timeline)
	await Dialogic.timeline_ended
	_hold_hero(false)
	if not inside:
		_end(timeline)
	return true


## Можно ли начать диалог сейчас.
func can_talk() -> bool:
	return Dialogic.current_timeline == null and _now() >= _quiet_until and (not busy or cutscene != null)


## Оборвать идущий диалог (катсцену пропустили, герой погиб).
func stop_talk() -> void:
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


## Строка-реплика вне окна диалога (как бормотание жителей): всплывает над HUD.
func say(text: String) -> void:
	Events.message.emit(text)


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
	Events.interact_prompt_changed.emit("")


func _hero() -> Player:
	return get_tree().get_first_node_in_group(&"player") as Player


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
